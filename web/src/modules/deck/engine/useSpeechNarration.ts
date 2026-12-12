import { useCallback, useEffect, useRef, useState } from "react";
import { NARRATION_CHARS_PER_SEC, SLIDE_DWELL_SECONDS } from "./deckDuration";
import { failureName, type SlideNarration } from "./useSlideNarration";

// The browser's own voice, for an AUDIOBOOK deck's slide that has no baked
// clip (decks/types.ts `audiobook`; D-TA7, D-SA7: "browser speech is the
// fallback with no key"). A ritual deck is written this morning by the tracker,
// so no clip can exist for it; this reads the slide's Say text instead.
//
// The same SlideNarration shape as useSlideNarration, so DeckPlayer and the
// chrome cannot tell which one is speaking: enabled / paused / playing mean the
// same three things, onEnded fires SLIDE_DWELL_SECONDS after the voice stops
// (Audiobook mode's advance), and getSlideProgress reports the slide's life as
// read time + dwell -- deckDuration's model, so the ring and the deck's length
// estimate agree.
//
// No voice (no speechSynthesis, as in jsdom or a locked-down browser, or one
// that offers no voices): the slide still LIVES for its estimated read time and
// then advances -- missing audio never stops the deck -- and the player SAYS
// so. Two facts, kept apart: `voices` is THIS engine's (useSpeechVoices below),
// and decides how a slide runs -- spoken, on its silent clock, or waiting for
// the list to settle; `configured` is the deck's, decided by the player (no
// recorded clip AND no browser voice), and only says what `status` reads. A
// deck with clips on some slides and a voiceless engine reads "ok", and its
// clipless slides run on their clock without calling speak().
//
// While the engine's list is still arriving ("unknown"), nothing is handed to
// it: the slide waits to start. Speaking on a guess is how a voiceless engine
// errors, shows "Didn't play" and then, a moment later, "No audio".
//
// A voice that exists but fails mid-slide (the utterance's error event) is a
// different thing: status "failed", the slide holds without starting its dwell,
// and retry() reads it again. The one error that is not a failure is our own
// cancel(), and stop() detaches the handlers before it calls one.
//
// INERT when `text` is null. A deck that is not an audiobook passes null on
// every slide and this hook then never touches speechSynthesis at all -- not
// even cancel() -- so the shipped decks are exactly as they were.

function synth(): SpeechSynthesis | null {
  if (typeof window === "undefined") return null;
  if (!("speechSynthesis" in window) || typeof SpeechSynthesisUtterance === "undefined")
    return null;
  return window.speechSynthesis;
}

/**
 * Whether this browser can read aloud: "some" voice, "none", or "unknown" while
 * the list is still arriving. getVoices() can be empty at first and fill on
 * `voiceschanged`, so an empty list is only believed after VOICES_WAIT_MS with
 * no event. Unknown counts as having a voice: the deck is not declared silent
 * on a guess. Inert while `active` is false -- not even getVoices() is asked.
 */
export type SpeechVoices = "some" | "none" | "unknown";

/** How long an empty voice list is given to fill before it is believed. */
export const VOICES_WAIT_MS = 1500;

export function useSpeechVoices(active: boolean): SpeechVoices {
  // Only what an event or the wait settled; everything else is read live.
  const [settled, setSettled] = useState<"some" | "none" | null>(null);
  useEffect(() => {
    if (!active) return;
    const s = synth();
    if (!s || typeof s.getVoices !== "function") return;
    const check = () => {
      if (s.getVoices().length > 0) setSettled("some");
    };
    s.addEventListener?.("voiceschanged", check);
    const wait = setTimeout(
      () => setSettled(s.getVoices().length > 0 ? "some" : "none"),
      VOICES_WAIT_MS,
    );
    return () => {
      s.removeEventListener?.("voiceschanged", check);
      clearTimeout(wait);
    };
  }, [active]);
  if (!active) return "unknown";
  const s = synth();
  if (!s) return "none";
  // An engine that cannot be asked is taken at its word.
  if (typeof s.getVoices !== "function") return "some";
  if (s.getVoices().length > 0) return "some";
  return settled ?? "unknown";
}

/** Seconds the voice is expected to take over `text`: deckDuration's rate. */
export function speechSeconds(text: string): number {
  return Math.max(1, text.length / NARRATION_CHARS_PER_SEC);
}

export function useSpeechNarration({
  text,
  enabledDefault = false,
  onEnded,
  suspended = false,
  silent = false,
  configured = true,
  voices = "some",
}: {
  /** The current slide's spoken text, or null: nothing to say (and inert). */
  text: string | null;
  enabledDefault?: boolean;
  /** Called a dwell after the voice finishes (Audiobook mode's advance). */
  onEnded?: () => void;
  /** The player's own hold (the compact settings sheet is open). */
  suspended?: boolean;
  /**
   * Muted: the slide keeps its clock -- read time, then the dwell, then
   * onEnded -- and speechSynthesis is handed nothing, not even cancel().
   * The same path a browser with no speech API takes.
   */
  silent?: boolean;
  /**
   * False when the DECK has no voice at all on this host (no recorded clip,
   * no browser voice): `status` reads "unconfigured". Nothing plays
   * differently for it; `voices` decides that.
   */
  configured?: boolean;
  /**
   * What this speech engine offers (useSpeechVoices). "none" runs the slide
   * on its clock as `silent` does; "unknown" holds its start until the list
   * settles. Ignored while `silent`.
   */
  voices?: SpeechVoices;
}): SlideNarration {
  const [enabled, setEnabled] = useState(enabledDefault);
  const [paused, setPaused] = useState(false);
  const [playing, setPlaying] = useState(false);
  // The current slide's failed utterance, by the engine's error code.
  // Cleared by stop() and by an utterance that starts.
  const [failure, setFailure] = useState<string | null>(null);
  // The same fact for the effects, which must not depend on the state.
  const failedRef = useRef(false);

  const onEndedRef = useRef(onEnded);
  useEffect(() => {
    onEndedRef.current = onEnded;
  }, [onEnded]);
  const heldRef = useRef(suspended || paused);
  useEffect(() => {
    heldRef.current = suspended || paused;
  }, [suspended, paused]);

  // The slide's clock. `expected` is the read time; `elapsed` accumulates while
  // the voice runs, so a hold mid-sentence resumes where it stopped.
  const expectedRef = useRef(0);
  const elapsedRef = useRef(0);
  const runningSinceRef = useRef<number | null>(null);
  const startedRef = useRef(false);
  const doneRef = useRef(false);
  const dwellStartedAtRef = useRef<number | null>(null);
  const speakTimerRef = useRef<ReturnType<typeof setTimeout> | null>(null);
  const dwellTimerRef = useRef<ReturnType<typeof setTimeout> | null>(null);
  const utteranceRef = useRef<SpeechSynthesisUtterance | null>(null);
  const textRef = useRef(text);
  useEffect(() => {
    textRef.current = text;
  }, [text]);
  // How this slide runs: spoken, on its silent clock, or waiting on the list.
  const runAs: "speak" | "clock" | "wait" =
    silent || voices === "none" ? "clock" : voices === "unknown" ? "wait" : "speak";
  const silentRef = useRef(runAs !== "speak");
  const waitingRef = useRef(runAs === "wait");
  useEffect(() => {
    silentRef.current = runAs !== "speak";
    waitingRef.current = runAs === "wait";
  }, [runAs]);

  const clearSpeakTimer = () => {
    if (speakTimerRef.current !== null) {
      clearTimeout(speakTimerRef.current);
      speakTimerRef.current = null;
    }
  };

  const finishSpeaking = useCallback(() => {
    clearSpeakTimer();
    if (runningSinceRef.current !== null) {
      elapsedRef.current += (Date.now() - runningSinceRef.current) / 1000;
      runningSinceRef.current = null;
    }
    doneRef.current = true;
    utteranceRef.current = null;
    setPlaying(false);
    dwellStartedAtRef.current = Date.now();
    dwellTimerRef.current = setTimeout(() => {
      dwellTimerRef.current = null;
      onEndedRef.current?.();
    }, SLIDE_DWELL_SECONDS * 1000);
  }, []);

  // The voice exists and could not read this slide. Hold: no dwell, no
  // advance, and the clock stops where it was; retry() starts the slide over.
  const failSpeaking = useCallback((code: string) => {
    clearSpeakTimer();
    if (runningSinceRef.current !== null) {
      elapsedRef.current += (Date.now() - runningSinceRef.current) / 1000;
      runningSinceRef.current = null;
    }
    utteranceRef.current = null;
    failedRef.current = true;
    setPlaying(false);
    setFailure(code);
  }, []);

  /** Start (or, with no speech API, stand in for) the voice from the top. */
  const start = useCallback(() => {
    const said = textRef.current;
    if (!said) return;
    startedRef.current = true;
    runningSinceRef.current = Date.now();
    const s = silentRef.current ? null : synth();
    if (s) {
      const u = new SpeechSynthesisUtterance(said);
      u.onstart = () => {
        failedRef.current = false;
        setPlaying(true);
        setFailure(null);
      };
      u.onend = finishSpeaking;
      // An utterance that cannot be spoken is a failure the player shows, and
      // the slide waits on it. "interrupted" and "canceled" are a cancel(): our
      // own detach their handlers first (stop), so one that still arrives came
      // from outside, and the slide ends as it would have, rather than holding
      // on a notice nobody caused.
      u.onerror = (event: SpeechSynthesisErrorEvent) => {
        const code = event?.error ?? failureName(event);
        if (code === "interrupted" || code === "canceled") finishSpeaking();
        else failSpeaking(code);
      };
      utteranceRef.current = u;
      s.speak(u);
    } else {
      setPlaying(true);
      speakTimerRef.current = setTimeout(finishSpeaking, expectedRef.current * 1000);
    }
  }, [finishSpeaking, failSpeaking]);

  const stop = useCallback(() => {
    clearSpeakTimer();
    if (dwellTimerRef.current !== null) {
      clearTimeout(dwellTimerRef.current);
      dwellTimerRef.current = null;
    }
    // Only an utterance THIS hook started is cancelled, and its handlers are
    // detached first: cancel() fires the old utterance's end/error, which
    // would otherwise start a dwell on the slide just arrived at.
    const u = utteranceRef.current;
    if (u) {
      u.onstart = null;
      u.onend = null;
      u.onerror = null;
      utteranceRef.current = null;
      synth()?.cancel();
    }
    startedRef.current = false;
    doneRef.current = false;
    elapsedRef.current = 0;
    runningSinceRef.current = null;
    dwellStartedAtRef.current = null;
    failedRef.current = false;
    setPlaying(false);
    setFailure(null);
  }, []);

  // The state machine: a new slide (text) or the mode (enabled) changing
  // starts the voice from the top, unless held -- then the hold effect below
  // starts it on release.
  useEffect(() => {
    if (!enabled || !text) {
      stop(); // eslint-disable-line react-hooks/set-state-in-effect
      return;
    }
    stop();
    expectedRef.current = speechSeconds(text);
    // Waiting on the voice list: the slide starts when it settles, which
    // changes runAs and runs this effect again.
    if (!heldRef.current && !waitingRef.current) start();
    return stop;
  }, [enabled, text, runAs, start, stop]);

  // Hold and release, mid-sentence. A dwell already counting is left alone,
  // as useSlideNarration leaves it: the advance it counts down to was asked for.
  useEffect(() => {
    if (!enabled || !text) return;
    const held = suspended || paused;
    if (held) {
      if (!startedRef.current || doneRef.current) return;
      if (runningSinceRef.current !== null) {
        elapsedRef.current += (Date.now() - runningSinceRef.current) / 1000;
        runningSinceRef.current = null;
      }
      const s = synth();
      if (s && utteranceRef.current) s.pause();
      else clearSpeakTimer();
      setPlaying(false);
      return;
    }
    if (!startedRef.current) {
      if (!waitingRef.current) start();
      return;
    }
    // Released on a failed slide: Play is a request to hear it, so it is read
    // again from the top -- never its silent clock resumed, which would advance
    // past a slide nobody heard.
    if (failedRef.current) {
      elapsedRef.current = 0;
      start();
      return;
    }
    if (doneRef.current || runningSinceRef.current !== null) return;
    runningSinceRef.current = Date.now();
    const s = synth();
    if (s && utteranceRef.current) {
      s.resume();
    } else {
      const remaining = Math.max(0, expectedRef.current - elapsedRef.current);
      speakTimerRef.current = setTimeout(finishSpeaking, remaining * 1000);
    }
    setPlaying(true);
  }, [suspended, paused, enabled, text, start, finishSpeaking]);

  useEffect(() => stop, [stop]);

  const toggle = useCallback(() => {
    setEnabled((on) => !on);
    setPaused(false);
  }, []);
  const togglePause = useCallback(() => setPaused((p) => !p), []);

  // The notice's button: read the slide again from the top, inside the press,
  // and release a transport hold, since asking to hear it is asking it to play.
  const retry = useCallback(() => {
    if (!enabled || !textRef.current) return;
    setPaused(false);
    stop();
    expectedRef.current = speechSeconds(textRef.current);
    start();
  }, [enabled, start, stop]);

  const getSlideProgress = useCallback(() => {
    const expected = expectedRef.current;
    if (!startedRef.current || expected <= 0) return 0;
    const total = expected + SLIDE_DWELL_SECONDS;
    if (doneRef.current) {
      const since = dwellStartedAtRef.current;
      const dwell = since === null ? 0 : Math.min((Date.now() - since) / 1000, SLIDE_DWELL_SECONDS);
      return Math.min(1, (expected + dwell) / total);
    }
    const running =
      runningSinceRef.current === null ? 0 : (Date.now() - runningSinceRef.current) / 1000;
    return Math.min(elapsedRef.current + running, expected) / total;
  }, []);

  return {
    available: !!text,
    enabled,
    playing,
    toggle,
    paused,
    togglePause,
    getSlideProgress,
    status: failure !== null ? "failed" : configured ? "ok" : "unconfigured",
    failure,
    retry,
  };
}
