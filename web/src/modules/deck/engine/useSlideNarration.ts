import { useCallback, useEffect, useRef, useState } from "react";
import { SLIDE_DWELL_SECONDS } from "./deckDuration";

// Static-asset narration for CSS Wasteland: play a slide's baked mp3 when one
// exists, silent otherwise. Unlike web's PresenterNotes (live /api/narrate with
// abortable in-flight requests), the source here is a resolved URL string, so
// there's no fetch race to guard — just one <audio> element we retarget on
// slide/voice change.
//
// ONE element, literally — created on first use and reused for every clip.
// This matters on iOS: Safari blesses an element for programmatic playback
// once a user gesture has played it, and the blessing sticks to THAT element.
// A fresh `new Audio()` per slide (what this hook briefly did) starts each
// slide unblessed and at the mercy of the autoplay policy; retargeting the
// blessed element's src keeps sofa-mode narration flowing across slides.
//
// "Playing" is a session mode, like web's narrationOn: while enabled, arriving
// on a slide auto-plays its audio; paging cuts the current clip and starts the
// new slide's. Missing audio for a slide is a no-op (stays silent, stays
// enabled), so a partially-baked deck still advances cleanly.
//
// A clip that EXISTS but will not play is not that. The browser refusing
// play() (the autoplay policy, before any gesture) or the file failing to load
// is a FAILURE: the reason is kept, `status` reads "failed", and the slide is
// held -- no "ended" fires, so Audiobook mode does not advance past a slide
// nobody heard. `retry()` is the press that answers it: called from a click,
// its play() carries the gesture the autoplay policy was waiting for.

/**
 * Whether this deck's narration can be heard, said the same way by both hooks:
 *
 * - `ok` -- nothing to report (playing, held, muted, or simply off).
 * - `unconfigured` -- the deck has no voice at all on this host: no recorded
 *   clip, and no browser voice to read it. Known when the deck opens, and the
 *   deck still runs on its read-time clock. An absence, not an error.
 * - `failed` -- a voice exists but refused to play this slide. The slide waits
 *   on `retry()`.
 */
export type NarrationStatus = "ok" | "unconfigured" | "failed";

export interface SlideNarration {
  /** True if the current slide has a playable clip in the current voice. */
  available: boolean;
  /** Whether narration mode is on (auto-play as slides arrive). */
  enabled: boolean;
  /** True while a clip is actually sounding. */
  playing: boolean;
  toggle: () => void;
  /**
   * Transport hold: the listener pressed pause. Narration stays ON — the
   * sheet's Narration switch still reads on, and Audiobook mode keeps
   * its play ring — playback is simply held until togglePause resumes it.
   *
   * This is a THIRD state, deliberately distinct from the other two ways
   * narration goes quiet: `enabled` off means "this viewing is silent" (a mode
   * change — Audiobook mode loses its parent and the bar returns to the paging
   * counter), and `suspended` means "the sheet is open over the deck" (the
   * player's own hold, invisible to the listener). Folding pause into either
   * one is how the pause button ends up deleting itself mid-tap, or the sheet
   * lying about the state it reports.
   */
  paused: boolean;
  togglePause: () => void;
  /**
   * Progress through the slide's audible LIFE, 0..1 — the clip plus the
   * post-clip dwell, the same model deckDuration.ts prices a slide at. So in
   * Audiobook mode the ring completes exactly when the deck advances, rather
   * than sitting full through five silent seconds looking stuck. Read from
   * the live element on demand — a getter, not state, so a caller sampling
   * it (AudiobookTransport's ring) doesn't force this hook's owner to
   * re-render at the audio clock's rate. 0 with nothing loaded.
   */
  getSlideProgress: () => number;
  /** See NarrationStatus. A host's mute is a choice and reads `ok`. */
  status: NarrationStatus;
  /**
   * Why the current slide failed, while `status` is "failed": the refused
   * play's error name (NotAllowedError is the autoplay policy) or the speech
   * engine's error code. Null otherwise.
   */
  failure: string | null;
  /** Play the failed slide again, from the press that called it. */
  retry: () => void;
}

/** The name a refused play() carries, or a plain word when it has none. */
export function failureName(reason: unknown): string {
  if (reason && typeof reason === "object" && "name" in reason) {
    const name = (reason as { name: unknown }).name;
    if (typeof name === "string" && name) return name;
  }
  return "error";
}

export function useSlideNarration({
  url,
  enabledDefault = false,
  onEnded,
  suspended = false,
  configured = true,
}: {
  /** Resolved clip URL for the current slide+voice, or null if none baked. */
  url: string | null;
  /**
   * False when the deck has no voice on this host at all (the player decides,
   * once, when the deck opens). Only `status` reads it: nothing here plays
   * differently for it.
   */
  configured?: boolean;
  enabledDefault?: boolean;
  /**
   * Called SLIDE_DWELL_SECONDS after the current clip finishes playing (not
   * on pause/stop, only a real end). Audiobook mode's whole mechanic:
   * DeckPlayer passes stepNext here so the deck advances the way a podcast
   * moves to its next track — after the same dwell the deck's own length
   * estimate (deckDuration.ts) already bakes in for a slide with no
   * narration, so a slide doesn't vanish the instant the voice stops. Read
   * via a ref, not a dependency — the caller's closure changes every render
   * (stepNext is stable but wrapped fresh), and re-running this effect on that
   * would restart the current clip for no reason.
   */
  onEnded?: () => void;
  /**
   * Hold playback without changing whether narration is ON. The mobile
   * settings sheet sets this while it's open: a voice reading over you while
   * you're trying to read a switch is rude, and the deck may auto-advance out
   * from under the sheet in Audiobook mode.
   *
   * Deliberately NOT `toggle()`. That flips `enabled`, which would make the
   * sheet's own Narration switch turn itself off as the sheet opened — a
   * control lying about the state it reports.
   */
  suspended?: boolean;
}): SlideNarration {
  const [enabled, setEnabled] = useState(enabledDefault);
  // The transport hold. Composes with `suspended` rather than replacing it —
  // either one held means the element stays quiet — but they belong to
  // different owners: `suspended` to the player (sheet open), `paused` to the
  // listener (the transport button).
  const [paused, setPaused] = useState(false);
  const [playing, setPlaying] = useState(false);
  // The current slide's refused play, by its reason. Cleared by stop() (a new
  // slide, narration off) and by any play that starts.
  const [failure, setFailure] = useState<string | null>(null);
  const audioRef = useRef<HTMLAudioElement | null>(null);
  // Which clip is current. The main effect moves it on as it loads one, and
  // stop() as it leaves one -- for a slide with no clip, narration turned off,
  // or the player gone. A play() promise or an error event settles later than
  // the call, so a failure from a clip the deck has already left is that
  // slide's, not this one's, and is dropped: kept, it would show a failure on
  // a slide with nothing to retry.
  const clipRef = useRef(0);
  const playClip = useCallback((audio: HTMLAudioElement) => {
    const clip = clipRef.current;
    audio.play().catch((reason: unknown) => {
      setPlaying(false);
      const name = failureName(reason);
      // AbortError is our own pause() interrupting the play: not a refusal.
      if (clip !== clipRef.current || name === "AbortError") return;
      setFailure(name);
    });
  }, []);
  const onEndedRef = useRef(onEnded);
  // In an effect, not the render body, for the same reason as heldRef below: a
  // render React discards (StrictMode's double render, a concurrent render it
  // throws away) would otherwise leave the ref holding a callback from a render
  // that never committed. Declared before the main effect, which is the only
  // reader, so declaration order has updated it by the time a clip ends.
  useEffect(() => {
    onEndedRef.current = onEnded;
  }, [onEnded]);
  const dwellTimerRef = useRef<ReturnType<typeof setTimeout> | null>(null);
  // This slide's clip already finished at a moment when no onEnded was armed.
  // Cleared whenever a new clip starts, and acted on if onEnded arrives late.
  const endedWhileUnarmedRef = useRef(false);
  // Wall-clock moment the current clip ended — the dwell's own clock, read by
  // getSlideProgress so the ring keeps filling through the post-clip silence.
  // Wall clock rather than a counter because nothing re-renders during the
  // dwell; the poller computes elapsed on demand.
  const dwellStartedAtRef = useRef<number | null>(null);
  // Read by the main effect via a ref, NOT a dependency: making the hold a
  // dep there would tear down and restart the clip from the beginning every
  // time the sheet opened or closed (or pause was pressed), which is the
  // opposite of holding it.
  const heldRef = useRef(suspended || paused);
  // In an effect, not the render body — the react-compiler lint rejects
  // render-body ref writes. Ordering is safe: the effects below read this ref,
  // and effects run in declaration order, so this one has already updated it
  // by the time they run.
  useEffect(() => {
    heldRef.current = suspended || paused;
  }, [suspended, paused]);

  // Hold / resume (sheet-suspend OR transport pause), kept OUT of the main
  // effect below on purpose: that one is keyed on slide and voice and starts a
  // clip from the beginning. This pauses and resumes the same element
  // mid-clip, and never touches `enabled` — the sheet's Narration switch keeps
  // reading on while it's held.
  //
  // A dwell timer already running is left alone: it's counting down to an
  // advance the visitor asked for, and cancelling it here would silently
  // strand an Audiobook mode deck on the slide it had just finished. Pausing in
  // that 5-second gap therefore lets the queued slide change complete and then
  // holds on the new slide — one flip, then stillness until Play.
  useEffect(() => {
    const audio = audioRef.current;
    if (!audio || !enabled || !url) return;
    if (suspended || paused) {
      audio.pause();
    } else if (!audio.ended) {
      // Play from wherever the element is: mid-clip if it was held part-way
      // through, or from the start if the clip changed while held. Switching
      // VOICE with the sheet open does exactly that — the main effect loads a
      // fresh src at currentTime 0 but won't start it, so a resume that only
      // handled `currentTime > 0` left the deck silently paused on a clip that
      // never played. `ended` is the one case to skip: that clip is spent, and
      // the dwell timer already owns what happens next.
      playClip(audio);
    }
  }, [suspended, paused, enabled, url, playClip]);

  // Re-armed after the current slide's clip already finished — the window was
  // widened into Podium mid-slide (which un-arms Audiobook mode)
  // and narrowed back, so the "ended" that should have advanced the deck fired
  // into nothing. Catch up rather than waiting for an event that has already
  // been and gone: without this the deck sits on a finished slide showing a
  // Pause button, playing nothing, advancing never.
  useEffect(() => {
    if (onEnded && endedWhileUnarmedRef.current) {
      endedWhileUnarmedRef.current = false;
      onEnded();
    }
  }, [onEnded]);

  const stop = useCallback(() => {
    // Whatever was loaded is no longer current: its late failures are stale.
    clipRef.current += 1;
    // Pause, never discard — the element carries the iOS gesture blessing.
    audioRef.current?.pause();
    setPlaying(false);
    setFailure(null);
    // A manual slide change (or unmount) mid-dwell should cancel the queued
    // advance — otherwise a stale timer fires stepNext a second time on
    // whatever slide the visitor already moved to by hand.
    if (dwellTimerRef.current !== null) {
      clearTimeout(dwellTimerRef.current);
      dwellTimerRef.current = null;
    }
    dwellStartedAtRef.current = null;
  }, []);

  // On every change of enabled / url (slide or voice change), sync audio to
  // match: if on and there's a clip, (re)start it; otherwise stop. This single
  // effect is the whole state machine — no imperative play calls elsewhere.
  // `playing` is driven by the element's own events (play/pause/ended), not set
  // synchronously here, so the effect only ever talks to the external system.
  useEffect(() => {
    if (!enabled || !url) {
      stop(); // eslint-disable-line react-hooks/set-state-in-effect
      return;
    }
    const audio = (audioRef.current ??= new Audio());
    const clip = ++clipRef.current;
    audio.pause(); // cut any current clip before starting the new slide's
    // A fresh clip is about to play, so nothing is spent any more. Without
    // this, paging by hand off a finished slide would leave the flag set and
    // the next re-arm would advance a slide the visitor had just arrived at.
    endedWhileUnarmedRef.current = false;
    dwellStartedAtRef.current = null;
    audio.onplay = () => {
      setPlaying(true);
      setFailure(null);
    };
    audio.onpause = () => setPlaying(false);
    audio.onended = () => {
      setPlaying(false);
      dwellStartedAtRef.current = Date.now();
      dwellTimerRef.current = setTimeout(() => {
        dwellTimerRef.current = null;
        if (onEndedRef.current) {
          onEndedRef.current();
        } else {
          // The clip finished while nothing wanted to hear about it — Audiobook
          // mode was off, or the window had been widened into Podium, which
          // un-arms it. Remember that this slide is SPENT so
          // that re-arming can act on it: without this the deck sits on a
          // finished slide showing a Pause button, playing nothing, advancing
          // never, because the "ended" event it needed is long gone.
          endedWhileUnarmedRef.current = true;
        }
      }, SLIDE_DWELL_SECONDS * 1000);
    };
    // The file would not load: the same failure as a refused play, held on
    // the notice rather than skipped.
    audio.onerror = () => {
      setPlaying(false);
      if (clip === clipRef.current) setFailure("MediaError");
    };
    audio.src = url;
    // Don't start while held. This effect runs on slide/voice changes AND
    // whenever `stop` is re-created, so without the guard a re-render during
    // an open settings sheet (or a transport pause) would start the clip
    // playing underneath it — the hold effect above has already run by then
    // and won't run again. Audiobook mode makes this reachable on its own: the
    // deck can auto-advance to a new slide while the sheet is open, which is
    // exactly a url change.
    if (!heldRef.current) {
      playClip(audio);
    }
    return stop;
  }, [enabled, url, stop, playClip]);

  // Belt-and-suspenders: stop on unmount (exiting the deck).
  useEffect(() => stop, [stop]);

  // Changing the MODE clears any transport hold: flipping Narration back on
  // is a request to hear the deck, and honoring a pause pressed in some
  // earlier narrated stretch would leave it silently stopped with a switch on
  // screen claiming it's reading aloud.
  const toggle = useCallback(() => {
    setEnabled((on) => !on);
    setPaused(false);
  }, []);
  const togglePause = useCallback(() => setPaused((p) => !p), []);

  // Called from the notice's button, so the play() below runs inside the
  // press: the gesture an autoplay refusal was waiting for. A load failure is
  // reloaded first. A transport hold is released, since asking to hear the
  // slide is asking for it to play.
  const retry = useCallback(() => {
    const audio = audioRef.current;
    if (!audio || !enabled || !url) return;
    setFailure(null);
    setPaused(false);
    if (audio.error) audio.load();
    playClip(audio);
  }, [enabled, url, playClip]);

  const getSlideProgress = useCallback(() => {
    const audio = audioRef.current;
    // duration is NaN until metadata loads (and Infinity for streams) —
    // both read as "no clock yet", not as progress.
    if (!audio || !Number.isFinite(audio.duration) || audio.duration <= 0) {
      return 0;
    }
    // The slide's audible life is clip + dwell (deckDuration's model), so the
    // fraction keeps moving through the post-clip silence and lands on 1 at
    // the moment the dwell timer advances the deck.
    const total = audio.duration + SLIDE_DWELL_SECONDS;
    if (audio.ended) {
      const started = dwellStartedAtRef.current;
      const dwellElapsed =
        started === null ? 0 : Math.min((Date.now() - started) / 1000, SLIDE_DWELL_SECONDS);
      return Math.min(1, (audio.duration + dwellElapsed) / total);
    }
    return Math.min(audio.currentTime, audio.duration) / total;
  }, []);

  return {
    available: !!url,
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
