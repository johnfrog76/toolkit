import { act, fireEvent, render, screen } from "@testing-library/react";
import { MemoryRouter } from "react-router";
import { DeckPlayer } from "./DeckPlayer";
import { Say } from "./PresenterNoteKit";
import { SLIDE_DWELL_SECONDS } from "./deckDuration";
import {
  AUDIO_FAILED_ANNOUNCEMENT,
  AUDIO_NOT_CONFIGURED_LABEL,
  MUTE_NARRATION_LABEL,
  NARRATION_VOICES,
  TRY_AGAIN_LABEL,
} from "./narrationConstants";
import { slideSpokenText } from "./sayText";
import { speechSeconds, VOICES_WAIT_MS } from "./useSpeechNarration";
import type { Deck, Slide } from "../decks/types";

// The audiobook hint (decks/types.ts `audiobook`; docs/modules/solitaire-agile.md,
// "The played view") played the way its host plays it: in Audiobook mode, which
// since Connected Deck 0.2.0 is the player's at every width with prev and next
// either side of the ring, and with the browser's voice reading a slide's Say
// text when it has no clip -- the one thing the hint itself still decides.
// Everything here is about a deck that SETS the hint, plus the assertions that
// the ring is the mode's and the voice the hint's; the shipped decks' own
// behaviour stays pinned by DeckPlayer.test.tsx.

class BroadcastChannelStub {
  onmessage: ((e: MessageEvent) => void) | null = null;
  constructor(public name: string) {}
  postMessage() {}
  close() {}
}

class AudioStub {
  static last: AudioStub | null = null;
  constructor() {
    AudioStub.last = this;
  }
  onplay: (() => void) | null = null;
  onpause: (() => void) | null = null;
  onended: (() => void) | null = null;
  onerror: (() => void) | null = null;
  src = "";
  paused = true;
  currentTime = 0;
  ended = false;
  play() {
    this.paused = false;
    this.onplay?.();
    return Promise.resolve();
  }
  pause() {
    this.paused = true;
    this.onpause?.();
  }
}

/** Desktop width: no media query matches (useCompactLayout reads max-width). */
function installDesktopMatchMedia() {
  (globalThis as unknown as { matchMedia: unknown }).matchMedia = (query: string) => ({
    matches: false,
    media: query,
    addEventListener: () => {},
    removeEventListener: () => {},
  });
}

beforeAll(() => {
  (globalThis as unknown as { BroadcastChannel: unknown }).BroadcastChannel = BroadcastChannelStub;
  (globalThis as unknown as { Audio: unknown }).Audio = AudioStub;
});

beforeEach(() => {
  installDesktopMatchMedia();
  jest.useFakeTimers();
});
afterEach(() => {
  jest.useRealTimers();
  delete (window as unknown as { speechSynthesis?: unknown }).speechSynthesis;
  delete (globalThis as unknown as { SpeechSynthesisUtterance?: unknown }).SpeechSynthesisUtterance;
});

const slides: Slide[] = [
  { id: "a1", title: "One", copy: <p>one</p>, notes: <Say>The first tile speaks.</Say> },
  { id: "a2", title: "Two", copy: <p>two</p>, notes: <Say>The second tile speaks.</Say> },
  { id: "a3", title: "Three", copy: <p>three</p>, notes: <Say>The queue again.</Say> },
];

function deckOf(audiobook: boolean): Deck {
  return { id: "book", title: "Book", summary: "", slides: () => slides, audiobook };
}

/** The ritual host's wiring: one voice, "live" (hasApi), and no clip anywhere. */
function mount(
  hint: boolean,
  audiobookMode = true,
  extra: {
    resolveNarrationUrl?: (slide: Slide, voiceId: string) => string | null;
    muted?: boolean;
  } = {},
) {
  const deck = deckOf(hint);
  return render(
    <MemoryRouter>
      <DeckPlayer
        deckId="book"
        deck={deck}
        slides={slides}
        mode="audience"
        voices={NARRATION_VOICES.slice(0, 1)}
        hasApi
        resolveNarrationUrl={extra.resolveNarrationUrl ?? (() => null)}
        narrateByDefault
        audiobook={audiobookMode}
        mute={extra.muted === undefined ? undefined : { muted: extra.muted, onToggle: () => {} }}
      />
    </MemoryRouter>,
  );
}

const counterless = () => screen.queryByText(/\d+ \/ 3/);
/** The visible state in the sound's slot, or null while there is none. */
const notice = () =>
  document.querySelector("[data-narration-status]")?.getAttribute("data-narration-status") ?? null;
/** What the status region says once its tick has passed. */
const announced = () => {
  act(() => {
    jest.advanceTimersByTime(1);
  });
  return screen.getByRole("status").textContent;
};
/**
 * Run the clock out in small steps, recording every state the notice shows
 * and every text the status region takes, each once per change, in order.
 */
function runRecording(ms: number, stepMs = 50) {
  const notices: string[] = [];
  const said: string[] = [];
  for (let t = 0; t < ms; t += stepMs) {
    act(() => {
      jest.advanceTimersByTime(stepMs);
    });
    const state = notice();
    if (state && notices[notices.length - 1] !== state) notices.push(state);
    const text = screen.getByRole("status").textContent ?? "";
    if (text && said[said.length - 1] !== text) said.push(text);
  }
  return { notices, said };
}

interface FakeUtterance {
  text: string;
  onstart: (() => void) | null;
  onend: (() => void) | null;
  onerror: ((e: { error: string }) => void) | null;
}

/** A speech engine offering `voices`, recording what it is asked to say. */
function installSpeech(
  voices: unknown[] = [{ name: "Test voice" }],
  { errorOnSpeak = false }: { errorOnSpeak?: boolean } = {},
) {
  const spoken: FakeUtterance[] = [];
  const listeners: (() => void)[] = [];
  class Utterance {
    onstart: (() => void) | null = null;
    onend: (() => void) | null = null;
    onerror: ((e: { error: string }) => void) | null = null;
    constructor(public text: string) {}
  }
  (globalThis as unknown as { SpeechSynthesisUtterance: unknown }).SpeechSynthesisUtterance =
    Utterance;
  const synth = {
    speak: jest.fn((u: FakeUtterance) => {
      spoken.push(u);
      // A voiceless engine handed a line fails it, as Chrome's does.
      if (errorOnSpeak) u.onerror?.({ error: "synthesis-failed" });
    }),
    cancel: jest.fn(),
    pause: jest.fn(),
    resume: jest.fn(),
    getVoices: jest.fn(() => voices),
    addEventListener: (_: string, fn: () => void) => listeners.push(fn),
    removeEventListener: () => {},
  };
  (window as unknown as { speechSynthesis: unknown }).speechSynthesis = synth;
  return {
    spoken,
    synth,
    /** The voice list arrives, as Chrome's does after the first ask. */
    voicesArrive(next: unknown[]) {
      voices = next;
      act(() => listeners.forEach((fn) => fn()));
    },
  };
}
const onSlide = (title: string) => screen.getByText(title.toLowerCase());

describe("an audiobook deck -- Audiobook mode on the desktop", () => {
  it("draws the ring at desktop width, with prev and next either side", () => {
    mount(true);
    expect(screen.getByRole("button", { name: "Pause" })).toBeTruthy();
    expect(screen.getByRole("button", { name: "Previous slide" })).toBeTruthy();
    expect(screen.getByRole("button", { name: "Next slide" })).toBeTruthy();
    // The ring stands where the counter was, as Audiobook mode always does.
    expect(counterless()).toBeNull();
  });

  it("next and prev page by hand without leaving the mode", () => {
    mount(true);
    fireEvent.click(screen.getByRole("button", { name: "Next slide" }));
    expect(onSlide("Two")).toBeTruthy();
    fireEvent.click(screen.getByRole("button", { name: "Previous slide" }));
    expect(onSlide("One")).toBeTruthy();
    expect(screen.getByRole("button", { name: "Pause" })).toBeTruthy();
  });

  it("the ring is the mode's, not the hint's: Sofa draws the counter", () => {
    mount(true, false);
    expect(screen.queryByRole("button", { name: "Pause" })).toBeNull();
    expect(screen.getByText("1 / 3")).toBeTruthy();
  });
});

describe("an audiobook deck -- the voice", () => {
  it("with no speech API, it opens saying No audio, and a slide still lives for its read time plus the dwell, then advances", () => {
    mount(true);
    // Known before the first slide plays, not found out one slide at a time.
    expect(notice()).toBe("unconfigured");
    expect(announced()).toBe(AUDIO_NOT_CONFIGURED_LABEL);
    const seconds = speechSeconds(slideSpokenText(slides[0]));
    act(() => {
      jest.advanceTimersByTime(seconds * 1000);
    });
    expect(onSlide("One")).toBeTruthy();
    act(() => {
      jest.advanceTimersByTime(SLIDE_DWELL_SECONDS * 1000);
    });
    expect(onSlide("Two")).toBeTruthy();
    // The meeting goes on, and still says so on the next slide.
    expect(notice()).toBe("unconfigured");
  });

  it("pause holds the slide; play resumes it", () => {
    mount(true);
    fireEvent.click(screen.getByRole("button", { name: "Pause" }));
    act(() => {
      jest.advanceTimersByTime(120 * 1000);
    });
    expect(onSlide("One")).toBeTruthy();
    fireEvent.click(screen.getByRole("button", { name: "Play" }));
    act(() => {
      jest.advanceTimersByTime(
        (speechSeconds(slideSpokenText(slides[0])) + SLIDE_DWELL_SECONDS) * 1000,
      );
    });
    expect(onSlide("Two")).toBeTruthy();
  });

  it("with speechSynthesis, reads the slide's title and Say text, and advances on its end", () => {
    const { spoken } = installSpeech();
    mount(true);
    expect(notice()).toBeNull();
    expect(spoken.map((u) => u.text)).toEqual(["One. The first tile speaks."]);
    act(() => {
      spoken[0].onend?.();
    });
    act(() => {
      jest.advanceTimersByTime(SLIDE_DWELL_SECONDS * 1000);
    });
    expect(onSlide("Two")).toBeTruthy();
    expect(spoken.map((u) => u.text)).toEqual([
      "One. The first tile speaks.",
      "Two. The second tile speaks.",
    ]);
  });

  it("a deck without the hint never reaches speechSynthesis", () => {
    const synth = {
      speak: jest.fn(),
      cancel: jest.fn(),
      pause: jest.fn(),
      resume: jest.fn(),
      getVoices: jest.fn(() => []),
    };
    (globalThis as unknown as { SpeechSynthesisUtterance: unknown }).SpeechSynthesisUtterance =
      class {};
    (window as unknown as { speechSynthesis: unknown }).speechSynthesis = synth;
    const { unmount } = mount(false);
    fireEvent.click(screen.getByRole("button", { name: "Next slide" }));
    unmount();
    expect(synth.speak).not.toHaveBeenCalled();
    expect(synth.cancel).not.toHaveBeenCalled();
    expect(synth.getVoices).not.toHaveBeenCalled();
  });
});

describe("an audiobook deck -- no audio, and audio that fails", () => {
  it("an engine with no voices: unknown at first, then No audio, and the deck runs without speaking", () => {
    const { synth } = installSpeech([]);
    mount(true);
    // An empty list may only be the list still arriving: not declared yet,
    // and nothing is handed to the engine while it is.
    expect(notice()).toBeNull();
    expect(synth.speak).not.toHaveBeenCalled();
    act(() => {
      jest.advanceTimersByTime(VOICES_WAIT_MS);
    });
    expect(notice()).toBe("unconfigured");
    // From here the slide keeps its clock with nothing handed to the engine.
    act(() => {
      jest.advanceTimersByTime(
        (speechSeconds(slideSpokenText(slides[0])) + SLIDE_DWELL_SECONDS + 1) * 1000,
      );
    });
    expect(onSlide("Two")).toBeTruthy();
    expect(synth.speak).not.toHaveBeenCalled();
  });

  it("a voiceless engine that fails what it is handed never shows Didn't play: one announcement, No audio", () => {
    const { synth } = installSpeech([], { errorOnSpeak: true });
    mount(true);
    const { notices, said } = runRecording(
      VOICES_WAIT_MS + (speechSeconds(slideSpokenText(slides[0])) + SLIDE_DWELL_SECONDS + 1) * 1000,
    );
    expect(synth.speak).not.toHaveBeenCalled();
    expect(notices).toEqual(["unconfigured"]);
    expect(said).toEqual([AUDIO_NOT_CONFIGURED_LABEL]);
    expect(onSlide("Two")).toBeTruthy();
  });

  it("voices that arrive late are believed: the slide is read then, and no notice", () => {
    const speech = installSpeech([]);
    mount(true);
    expect(speech.spoken).toHaveLength(0);
    speech.voicesArrive([{ name: "Late voice" }]);
    expect(speech.spoken.map((u) => u.text)).toEqual(["One. The first tile speaks."]);
    act(() => {
      jest.advanceTimersByTime(VOICES_WAIT_MS);
    });
    expect(notice()).toBeNull();
  });

  it("a mixed deck on a voiceless engine: no notice, and its clipless slides run on their clock", () => {
    const { synth } = installSpeech([], { errorOnSpeak: true });
    mount(true, true, { resolveNarrationUrl: (s) => (s.id === "a1" ? "/a1.mp3" : null) });
    act(() => {
      jest.advanceTimersByTime(VOICES_WAIT_MS);
    });
    // The deck has a voice (its clip), so the bar's rule says nothing.
    expect(notice()).toBeNull();
    fireEvent.click(screen.getByRole("button", { name: "Next slide" }));
    expect(onSlide("Two")).toBeTruthy();
    act(() => {
      jest.advanceTimersByTime(
        (speechSeconds(slideSpokenText(slides[1])) + SLIDE_DWELL_SECONDS + 1) * 1000,
      );
    });
    expect(onSlide("Three")).toBeTruthy();
    expect(synth.speak).not.toHaveBeenCalled();
    expect(notice()).toBeNull();
  });

  it("a mixed deck: Try again on a clip that failed while paused releases the voice's hold too, so the next slide speaks", () => {
    // a1 is read by the browser's voice, a2 is a recorded clip, a3 the voice again.
    const { spoken } = installSpeech();
    mount(true, true, { resolveNarrationUrl: (s) => (s.id === "a2" ? "/a2.mp3" : null) });
    expect(spoken.map((u) => u.text)).toEqual(["One. The first tile speaks."]);

    // 1. Pause on a1.
    fireEvent.click(screen.getByRole("button", { name: "Pause" }));
    // 2. Next to a2; its clip fails while held.
    fireEvent.click(screen.getByRole("button", { name: "Next slide" }));
    expect(onSlide("Two")).toBeTruthy();
    act(() => {
      AudioStub.last?.onerror?.();
    });
    expect(notice()).toBe("failed");
    // 3. Try again: the clip plays and ends.
    fireEvent.click(screen.getByRole("button", { name: TRY_AGAIN_LABEL }));
    expect(AudioStub.last?.paused).toBe(false);
    act(() => {
      AudioStub.last?.onended?.();
    });
    act(() => {
      jest.advanceTimersByTime(SLIDE_DWELL_SECONDS * 1000);
    });
    // 4. On a3 the voice is not still held: it reads, and the ring says Pause.
    expect(onSlide("Three")).toBeTruthy();
    expect(spoken.map((u) => u.text)).toEqual([
      "One. The first tile speaks.",
      "Three. The queue again.",
    ]);
    expect(screen.getByRole("button", { name: "Pause" })).toBeTruthy();
  });

  it("a deck with recorded clips has a voice, even with no speech engine", () => {
    mount(true, true, { resolveNarrationUrl: (s) => (s.id === "a1" ? "/a1.mp3" : null) });
    expect(notice()).toBeNull();
  });

  it("a speech error shows the failure, holds the slide, and Try again reads it again", () => {
    const { spoken } = installSpeech();
    mount(true);
    act(() => {
      spoken[0].onstart?.();
      spoken[0].onerror?.({ error: "synthesis-failed" });
    });
    expect(notice()).toBe("failed");
    expect(announced()).toBe(AUDIO_FAILED_ANNOUNCEMENT);
    act(() => {
      jest.advanceTimersByTime(120 * 1000);
    });
    expect(onSlide("One")).toBeTruthy();

    fireEvent.click(screen.getByRole("button", { name: TRY_AGAIN_LABEL }));
    expect(spoken.map((u) => u.text)).toEqual([
      "One. The first tile speaks.",
      "One. The first tile speaks.",
    ]);
    act(() => {
      spoken[1].onstart?.();
    });
    expect(notice()).toBeNull();
    act(() => {
      spoken[1].onend?.();
    });
    act(() => {
      jest.advanceTimersByTime(SLIDE_DWELL_SECONDS * 1000);
    });
    expect(onSlide("Two")).toBeTruthy();
  });

  it("a cancel from outside is not a failure: the slide ends as before", () => {
    const { spoken } = installSpeech();
    mount(true);
    act(() => {
      spoken[0].onerror?.({ error: "interrupted" });
    });
    expect(notice()).toBeNull();
    act(() => {
      jest.advanceTimersByTime(SLIDE_DWELL_SECONDS * 1000);
    });
    expect(onSlide("Two")).toBeTruthy();
  });

  it("muted is neither state: no notice, the mute shown pressed, with no engine at all", () => {
    mount(true, true, { muted: true });
    expect(notice()).toBeNull();
    expect(announced()).toBe("");
    expect(
      screen.getByRole("button", { name: MUTE_NARRATION_LABEL }).getAttribute("aria-pressed"),
    ).toBe("true");
  });

  it("muted with a working voice: still neither state", () => {
    const { synth } = installSpeech();
    mount(true, true, { muted: true });
    expect(notice()).toBeNull();
    expect(synth.speak).not.toHaveBeenCalled();
  });
});
