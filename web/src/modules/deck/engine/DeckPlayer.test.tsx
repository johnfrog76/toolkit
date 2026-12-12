import { useState } from "react";
import { act, fireEvent, render, screen, within } from "@testing-library/react";
import { MemoryRouter } from "react-router";
import { webDarkTheme } from "@fluentui/react-components";
import { DeckPlayer, type DeckMode } from "./DeckPlayer";
import { DECK_PLAYER_THEME, darkTheme } from "../../../shell/theme";
import { SLIDE_DWELL_SECONDS } from "./deckDuration";
import {
  AUDIO_FAILED_ANNOUNCEMENT,
  AUDIO_FAILED_LABEL,
  AUDIO_NOT_CONFIGURED_LABEL,
  NARRATION_VOICES,
  NO_AUDIO_LABEL,
  NO_NARRATION_TITLE,
  TRY_AGAIN_LABEL,
  VOICE_PICKER_TITLE,
} from "./narrationConstants";
import type { Slide } from "../decks/types";
import { COMPACT_MAX_WIDTH } from "./useCompactLayout";
import {
  BAR_AUDIOBOOK_TRANSPORT_WIDTH,
  BAR_EXIT_WIDTH,
  BAR_FULLSCREEN_WIDTH,
  BAR_GEAR_WIDTH,
  BAR_PAGING_TRANSPORT_WIDTH,
  CLASSIC_SCROLLBAR_WIDTH,
  NOTICE_WIDE_FAILURE_WIDTH,
  NOTICE_WIDE_WORDS_WIDTH,
  NOTICE_NARROW_HEIGHT,
  NOTICE_NARROW_WIDTH,
  NOTICE_WIDE_MIN_WIDTH,
  RING_SIZE,
  TOUCH_ARROW_WIDTH,
  TOUCH_TARGET,
  counterWidth,
  resolveViewerBar,
  viewerBarGap,
} from "./viewerBarLayout";

// The mode contract, pinned at the component seam. DeckPlayer is the one
// player every surface mounts; what a window IS comes from `mode` and the
// host's `offeredModes`, never from which props happen to be wired:
//
//   presenter — the podium, and the presenter's bar: everything inline (Exit,
//     previous, the counter, next, the sound, the voice, the notes,
//     fullscreen). Only where the host offers it, never at the phone width,
//     and it opens silent.
//   audience — Sofa, or Audiobook mode, on the viewer's bar: Exit | the
//     transport | settings, fullscreen, the sound, at every width. No notes
//     surface exists AT ALL (absent, not hidden — nothing to escalate to on a
//     link someone shared with you).
//
// These tests are what keeps the two from bleeding into each other. The theme
// test pins a third shared fact: the player's chrome defaults to plain
// webDarkTheme (DECK_PLAYER_THEME, shell/theme.ts) — no host's brand follows a deck in.
//
// Carried with Connected Deck 0.2.0's engine (docs/modules/deck.md); the
// differences from that suite are this product's: stepNext/stepPrev, no
// launch-page providers, the sheet's own form (../SettingsForm.tsx) and the
// host-kept mute.

// jsdom has no BroadcastChannel (useDeckController's cross-window sync); a
// silent stub is enough — cross-window behavior is Playwright's job.
class BroadcastChannelStub {
  onmessage: ((e: MessageEvent) => void) | null = null;
  constructor(public name: string) {}
  postMessage() {}
  close() {}
}

// jsdom's HTMLMediaElement can't play. The stub mirrors the real element's
// shape closely enough for the hook's state machine: constructed ONCE with no
// src (useSlideNarration reuses one element and retargets .src per slide, to
// keep iOS's gesture blessing), then driven by assigning .src and calling
// play(). `audioInstances` lets a test reach the live element and fire "ended".
const audioInstances: AudioStub[] = [];
// Set to an error name and every play() is refused with it, as the autoplay
// policy refuses one ("NotAllowedError"). Null, play() starts.
let refusePlay: string | null = null;
// Set, every play() stays pending until the test settles it with
// `refuseLate(name)` -- a slow clip whose refusal lands after the deck moved on.
let deferPlay = false;
const pendingPlays: ((name: string) => void)[] = [];
/** Refuse every pending play() now, with `name`, and let the refusals land. */
async function refuseLate(name: string) {
  const all = pendingPlays.splice(0);
  await act(async () => {
    all.forEach((reject) => reject(name));
    await Promise.resolve();
  });
}
class AudioStub {
  onplay: (() => void) | null = null;
  onpause: (() => void) | null = null;
  onended: (() => void) | null = null;
  onerror: (() => void) | null = null;
  // Modelled because suspend/resume depends on them. `src` is a real setter:
  // assigning a new source RESETS currentTime and clears `ended`, exactly as
  // the DOM does. A plain field here would leave a stale currentTime behind
  // and hide the bug where switching voice mid-suspend leaves the deck paused
  // on a clip that never started.
  #src = "";
  get src() {
    return this.#src;
  }
  set src(next: string) {
    if (next === this.#src) return;
    this.#src = next;
    this.currentTime = 0;
    this.ended = false;
  }
  paused = true;
  currentTime = 0;
  ended = false;
  constructor() {
    audioInstances.push(this);
  }
  play() {
    // A refusal the way a browser makes one: the promise rejects with a
    // DOMException-shaped error, and no "play" event fires.
    if (refusePlay) {
      const refusal = refusePlay;
      return Promise.reject(Object.assign(new Error(refusal), { name: refusal }));
    }
    if (deferPlay) {
      return new Promise<void>((_, reject) => {
        pendingPlays.push((name) => reject(Object.assign(new Error(name), { name })));
      });
    }
    this.paused = false;
    this.onplay?.();
    return Promise.resolve();
  }
  pause() {
    this.paused = true;
    this.onpause?.();
  }
}

// jsdom has no matchMedia, which is why useCompactLayout reports desktop in
// tests. This stub lets a test choose a width — and RESIZE mid-mount, which is
// the only way to exercise the phone rules (no Podium, thumb-sized bar).
//
// Listeners are keyed by their query and handed a real event-shaped object when
// fired: useCompactLayout reads `event.matches`, and so does Fluent's own
// useIsReducedMotion, which subscribes from inside the component tree and
// throws on a bare call. The stub has to behave like matchMedia for everything
// in the tree, not just for the code under test.
let viewportIsCompact = false;
// Between a phone and NOTICE_WIDE_MIN_WIDTH: not compact, but narrow for the
// bar's narration notice (useNarrowBar asks a wider max-width).
let viewportIsTablet = false;
type Listener = (event: { matches: boolean; media: string }) => void;
const viewportListeners = new Map<Listener, string>();

/** What a given media query evaluates to at the current stubbed width. */
function queryMatches(query: string): boolean {
  // useCompactLayout asks (max-width: 575px) — true only on a phone.
  if (query.includes("max-width")) {
    if (viewportIsCompact) return true;
    const px = Number(/max-width:\s*(\d+)px/.exec(query)?.[1] ?? 0);
    return viewportIsTablet && px > COMPACT_MAX_WIDTH;
  }
  // Everything else (prefers-reduced-motion, prefers-color-scheme, …) is a
  // question about the environment rather than the width — default false.
  return false;
}

function installMatchMedia() {
  (globalThis as unknown as { matchMedia: unknown }).matchMedia = (query: string) => ({
    matches: queryMatches(query),
    media: query,
    addEventListener: (_: string, fn: Listener) => {
      viewportListeners.set(fn, query);
    },
    removeEventListener: (_: string, fn: Listener) => {
      viewportListeners.delete(fn);
    },
  });
}

function setViewport(kind: "compact" | "tablet" | "desktop") {
  viewportIsCompact = kind === "compact";
  viewportIsTablet = kind === "tablet";
  installMatchMedia();
  // Let anything already mounted observe the change, the way a real resize
  // does. Copied before iterating: a listener that re-subscribes mid-loop
  // would otherwise mutate the map being walked.
  act(() => {
    [...viewportListeners].forEach(([fn, query]) => {
      fn({ matches: queryMatches(query), media: query });
    });
  });
}

// jsdom implements neither PointerEvent nor setPointerCapture, and both gaps
// fail SILENTLY in a way that looks like a working feature: without the
// constructor, fireEvent.pointerDown builds a plain Event whose isPrimary and
// clientX are undefined, so every synthesized swipe is discarded and the "must
// not page" assertions all pass for the wrong reason.
class PointerEventStub extends MouseEvent {
  pointerId: number;
  isPrimary: boolean;
  constructor(type: string, init: PointerEventInit = {}) {
    super(type, init);
    this.pointerId = init.pointerId ?? 0;
    this.isPrimary = init.isPrimary ?? true;
  }
}

beforeAll(() => {
  (globalThis as unknown as { BroadcastChannel: unknown }).BroadcastChannel = BroadcastChannelStub;
  (globalThis as unknown as { Audio: unknown }).Audio = AudioStub;
  if (!("PointerEvent" in globalThis)) {
    (globalThis as unknown as { PointerEvent: unknown }).PointerEvent = PointerEventStub;
    (globalThis as unknown as { window: { PointerEvent: unknown } }).window.PointerEvent =
      PointerEventStub;
  }
  // A no-op is the honest stub: capture only affects WHERE later events are
  // delivered, and these tests fire both ends at the same element anyway.
  Element.prototype.setPointerCapture ??= function setPointerCapture() {};
  Element.prototype.releasePointerCapture ??= function releasePointerCapture() {};
});

beforeEach(() => {
  audioInstances.length = 0;
  refusePlay = null;
  deferPlay = false;
  pendingPlays.length = 0;
  viewportListeners.clear();
  setViewport("desktop");
});

const slides: Slide[] = [
  { id: "s1", copy: null },
  { id: "s2", copy: null },
];

/** Every slide baked in every voice — narration is fully wired and covered. */
const allBaked = (slide: Slide, voiceId: string) => `/voices/fake-deck/${slide.id}-${voiceId}.mp3`;

interface MountExtra {
  narrateByDefault?: boolean;
  audiobook?: boolean;
  offeredModes?: readonly DeckMode[];
  onAudiobookChange?: (next: boolean) => void;
  mute?: { muted: boolean; onToggle: () => void };
  resolveNarrationUrl?: (slide: Slide, voiceId: string) => string | null;
}

/** Mount the shared player exactly as a host would, with narration wired. */
function mountPlayer(mode: DeckMode, extra?: MountExtra) {
  return render(
    <MemoryRouter>
      <DeckPlayer
        deckId="fake-deck"
        slides={slides}
        mode={mode}
        voices={NARRATION_VOICES}
        hasApi={false}
        resolveNarrationUrl={extra?.resolveNarrationUrl ?? allBaked}
        narrateByDefault={extra?.narrateByDefault}
        audiobook={extra?.audiobook}
        offeredModes={extra?.offeredModes}
        onAudiobookChange={extra?.onAudiobookChange}
        mute={extra?.mute}
      />
    </MemoryRouter>,
  );
}

/**
 * A host that keeps the Sofa / Audiobook choice in its own state, the way
 * GeneratedDeckHost does: the sheet's mode row calls back, and the player is
 * handed the new choice.
 */
function HostWithModeChoice({
  startInAudiobook = false,
  onChange,
}: {
  startInAudiobook?: boolean;
  onChange?: (next: boolean) => void;
}) {
  const [audiobook, setAudiobookState] = useState(startInAudiobook);
  const setAudiobook = (next: boolean) => {
    onChange?.(next);
    setAudiobookState(next);
  };
  return (
    <DeckPlayer
      deckId="fake-deck"
      slides={slides}
      mode="audience"
      voices={NARRATION_VOICES}
      hasApi={false}
      resolveNarrationUrl={allBaked}
      audiobook={audiobook}
      onAudiobookChange={setAudiobook}
    />
  );
}

/** Which bar is drawn: "viewer" or "presenter". */
const barKind = () => document.querySelector("[data-bar]")?.getAttribute("data-bar") ?? "";

/** The play ring's button, by its label: Pause while playing, Play while held. */
const ring = () => screen.queryByLabelText(/^(Play|Pause)$/);

/** The visible state in the sound's slot, or null while there is none. */
const notice = () =>
  document.querySelector("[data-narration-status]")?.textContent?.replace(TRY_AGAIN_LABEL, "") ??
  null;

/** The notice's own Try again: Paging only (beside the ring, the ring is it). */
const noticeRetry = () =>
  within(document.querySelector("[data-narration-status]") as HTMLElement).getByRole("button", {
    name: TRY_AGAIN_LABEL,
  });
const hasNoticeRetry = () => !!document.querySelector("[data-narration-status=failed]");

/** What the status region says once its tick has passed (fake timers). */
const announced = () => {
  act(() => {
    jest.advanceTimersByTime(1);
  });
  return screen.getByRole("status").textContent;
};

/** Which slide the deck is on, read from the live element's src. */
const currentSlideId = () => {
  const src = audioInstances[audioInstances.length - 1]?.src ?? "";
  return src.match(/\/(s\d+)-/)?.[1] ?? "";
};

/** Fire the live element's "ended", then run out the post-clip dwell. */
function endCurrentClip() {
  const audio = audioInstances[audioInstances.length - 1];
  act(() => {
    audio.onended?.();
  });
  act(() => {
    jest.advanceTimersByTime(SLIDE_DWELL_SECONDS * 1000);
  });
}

describe("DeckPlayer — two bars, each for its job", () => {
  it("audience: the viewer's bar — sound and gear on the bar, no notes surface", () => {
    mountPlayer("audience");

    expect(barKind()).toBe("viewer");
    expect(screen.getByTitle("Play with narration")).toBeTruthy();
    expect(screen.getByLabelText("Settings")).toBeTruthy();
    // The voice moved into the sheet behind the gear; the bar carries the
    // transport and the sound, nothing more.
    expect(screen.queryByTitle(VOICE_PICKER_TITLE)).toBeNull();
    // Absent, not disabled — an audience window has nothing to escalate to.
    expect(screen.queryByTitle("Open speaker notes")).toBeNull();
  });

  it("presenter: Exit, paging, the counter, the notes — no gear, no sound, no voice", () => {
    // SAME narration wiring as the audience mount above: the deck window in
    // Podium is the room's screen, and narration is the notes window's.
    mountPlayer("presenter");

    expect(barKind()).toBe("presenter");
    expect(screen.getByTitle("Open speaker notes")).toBeTruthy();
    expect(screen.getByText("1 / 2")).toBeTruthy();
    expect(screen.queryByLabelText("Settings")).toBeNull();
    expect(screen.queryByTitle("Play with narration")).toBeNull();
    expect(screen.queryByTitle(VOICE_PICKER_TITLE)).toBeNull();
    expect(screen.queryByTitle(NO_NARRATION_TITLE)).toBeNull();
  });

  it("presenter: Exit and the arrows carry their names", () => {
    mountPlayer("presenter");

    expect(screen.getByRole("button", { name: "Exit deck" }).textContent).toBe("✕ Exit");
    expect(screen.getByRole("button", { name: "Previous slide" }).textContent).toBe("←");
    expect(screen.getByRole("button", { name: "Next slide" }).textContent).toBe("→");
  });

  it("presenter: never narrates in the deck window, whatever was wired", () => {
    mountPlayer("presenter", { narrateByDefault: true, audiobook: true });

    expect(audioInstances.every((a) => a.paused && !a.src)).toBe(true);
  });

  it("a host offering the viewer's mode alone gets no Podium, whatever `mode` says", () => {
    mountPlayer("presenter", { offeredModes: ["audience"] });

    expect(barKind()).toBe("viewer");
    expect(screen.queryByTitle("Open speaker notes")).toBeNull();
  });

  it("the phone never gets Podium, even when the host asks for it", () => {
    setViewport("compact");
    mountPlayer("presenter");

    expect(barKind()).toBe("viewer");
    expect(screen.queryByTitle("Open speaker notes")).toBeNull();
  });

  it("the viewer's bar is three columns, the transport in the middle one", () => {
    mountPlayer("audience");

    const bar = document.querySelector<HTMLElement>('[data-bar="viewer"]')!;
    expect(bar.style.display).toBe("grid");
    expect(bar.style.gridTemplateColumns).toBe("1fr auto 1fr");
    const transport = bar.querySelector('[data-bar-column="transport"]')!;
    expect(transport.contains(screen.getByLabelText("Next slide"))).toBe(true);
    expect(transport.contains(screen.getByText("1 / 2"))).toBe(true);
  });

  it("wide, beside the counter: text arrows; beside the ring and on a phone: chevrons", () => {
    const { unmount } = mountPlayer("audience");
    expect(screen.getByLabelText("Previous slide").textContent).toBe("←");
    expect(screen.getByLabelText("Next slide").textContent).toBe("→");
    unmount();

    mountPlayer("audience", { audiobook: true }).unmount();
    mountPlayer("audience", { audiobook: true });
    expect(ring()).toBeTruthy();
    expect(screen.getByLabelText("Next slide").textContent).toBe("");
    expect(screen.getByLabelText("Next slide").querySelector("svg")).toBeTruthy();
  });

  it("phone: the arrows' glyph is 18px, Exit's 22px, the arrows 48px wide", () => {
    setViewport("compact");
    mountPlayer("audience");

    const next = screen.getByLabelText("Next slide") as HTMLElement;
    expect(next.style.fontSize).toBe("18px");
    expect(next.style.minWidth).toBe(`${TOUCH_ARROW_WIDTH}px`);
    expect(next.textContent).toBe("");
    expect((screen.getByLabelText("Exit deck") as HTMLElement).style.fontSize).toBe("22px");
  });

  it("a host-kept mute IS the viewer's sound: one speaker button, not two", () => {
    const onToggle = jest.fn();
    mountPlayer("audience", { narrateByDefault: true, mute: { muted: false, onToggle } });

    const right = document.querySelector('[data-bar-column="right"]')!;
    const mute = screen.getByRole("button", { name: "Mute narration" });
    expect(right.contains(mute)).toBe(true);
    // The narration speaker gives way to it.
    expect(screen.queryByTitle("Stop narration")).toBeNull();
    fireEvent.click(mute);
    expect(onToggle).toHaveBeenCalledTimes(1);
  });
});

describe("viewerBarLayout — the transport sits on the screen's centre", () => {
  // jsdom cannot lay out a grid, so the rule is held through the grid's own
  // arithmetic over the bar's real sizes (viewerBarLayout.ts).
  const compactSides = {
    left: TOUCH_TARGET, // Exit
    right: TOUCH_TARGET * 2 + viewerBarGap(true), // gear + sound (no fullscreen)
  };
  const compactMiddle = {
    paging: TOUCH_ARROW_WIDTH * 2 + counterWidth(true) + viewerBarGap(true) * 2,
    ring: TOUCH_ARROW_WIDTH * 2 + RING_SIZE + viewerBarGap(true) * 2,
  };
  // Fluent's small buttons, and the ✕ Exit word.
  const wideSides = { left: 64, right: 32 * 3 + viewerBarGap(false) * 2 };
  const wideMiddle = {
    paging: 32 * 2 + counterWidth(false) + viewerBarGap(false) * 2,
    ring: 32 * 2 + RING_SIZE + viewerBarGap(false) * 2,
  };

  for (const width of [390, 430]) {
    for (const form of ["paging", "ring"] as const) {
      it(`phone ${width} wide, ${form}: centred within 2px`, () => {
        const { centre } = resolveViewerBar({
          width,
          compact: true,
          ...compactSides,
          middle: compactMiddle[form],
        });
        expect(Math.abs(centre - width / 2)).toBeLessThanOrEqual(2);
      });
    }
  }

  for (const form of ["paging", "ring"] as const) {
    it(`desktop 1440 wide, ${form}: centred within 2px`, () => {
      const { centre } = resolveViewerBar({
        width: 1440,
        compact: false,
        ...wideSides,
        middle: wideMiddle[form],
      });
      expect(Math.abs(centre - 720)).toBeLessThanOrEqual(2);
    });
  }

  it("the check has teeth: a right group wider than its half pushes the transport off", () => {
    const { centre } = resolveViewerBar({
      width: 390,
      compact: true,
      left: compactSides.left,
      right: 200,
      middle: compactMiddle.ring,
    });
    expect(Math.abs(centre - 195)).toBeGreaterThan(2);
  });
});

describe("DeckPlayer — Audiobook mode advances on narration end", () => {
  beforeEach(() => {
    jest.useFakeTimers();
    setViewport("compact");
  });
  afterEach(() => jest.useRealTimers());

  it("advances to the next slide a dwell after the clip ends", () => {
    mountPlayer("audience", { narrateByDefault: true, audiobook: true });
    expect(currentSlideId()).toBe("s1");

    endCurrentClip();

    expect(currentSlideId()).toBe("s2");
  });

  it("turns narration on with it — no narrate-by-default needed", () => {
    mountPlayer("audience", { audiobook: true });

    expect(audioInstances[0].paused).toBe(false);
    expect(ring()).toBeTruthy();
  });

  it("waits out the dwell — it does not advance the instant audio stops", () => {
    mountPlayer("audience", { narrateByDefault: true, audiobook: true });

    act(() => {
      audioInstances[audioInstances.length - 1].onended?.();
    });
    expect(currentSlideId()).toBe("s1");

    act(() => {
      jest.advanceTimersByTime(SLIDE_DWELL_SECONDS * 1000);
    });
    expect(currentSlideId()).toBe("s2");
  });

  it("stops at the last slide rather than running off the end", () => {
    mountPlayer("audience", { narrateByDefault: true, audiobook: true });

    endCurrentClip(); // 1 -> 2
    expect(currentSlideId()).toBe("s2");

    endCurrentClip(); // stepNext clamps; no third slide to reach
    expect(currentSlideId()).toBe("s2");
  });

  it("off by default: a clip ending does not advance anything", () => {
    mountPlayer("audience", { narrateByDefault: true });

    endCurrentClip();

    expect(currentSlideId()).toBe("s1");
  });

  it("plays through from any slide, not only the first", () => {
    render(
      <MemoryRouter>
        <DeckPlayer
          deckId="fake-deck"
          slides={[...slides, { id: "s3", copy: null }]}
          mode="audience"
          voices={NARRATION_VOICES}
          resolveNarrationUrl={allBaked}
          audiobook
          initialSlideIndex={1}
        />
      </MemoryRouter>,
    );
    expect(currentSlideId()).toBe("s2");

    endCurrentClip();

    expect(currentSlideId()).toBe("s3");
  });

  it("reuses ONE audio element across slides (the iOS gesture blessing)", () => {
    mountPlayer("audience", { narrateByDefault: true, audiobook: true });
    endCurrentClip();

    // Two slides played, one element — a fresh `new Audio()` per slide would
    // start each slide unblessed and get muted by the autoplay policy.
    expect(audioInstances).toHaveLength(1);
    expect(audioInstances[0].src).toContain("s2");
  });

  it("desktop: advances too, with the ring on the bar", () => {
    // The viewer's bar draws the ring at every width, so a deck moving on its
    // own always has something on screen saying why.
    setViewport("desktop");
    mountPlayer("audience", { narrateByDefault: true, audiobook: true });

    expect(ring()).toBeTruthy();
    endCurrentClip();

    expect(currentSlideId()).toBe("s2");
  });

  it("never in Podium: a presenter turns their own slides", () => {
    setViewport("desktop");
    mountPlayer("presenter", { narrateByDefault: true, audiobook: true });

    expect(ring()).toBeNull();
    expect(screen.getByText("1 / 2")).toBeTruthy();
  });

  it("widened into Podium mid-slide and back: catches up instead of stranding", () => {
    // Audiobook mode on a phone with a host that presents, widen the window
    // into Podium (which un-arms auto-advance), the clip finishes while wide,
    // then narrow back. The "ended" that should have advanced the deck fired
    // into nothing and is long gone, so re-arming has to act on the slide
    // being SPENT — otherwise the deck sits on a finished slide showing a
    // Pause button, playing nothing, advancing never.
    mountPlayer("presenter", { narrateByDefault: true, audiobook: true });
    expect(currentSlideId()).toBe("s1");

    setViewport("desktop");
    endCurrentClip();
    expect(currentSlideId()).toBe("s1");

    setViewport("compact");

    expect(currentSlideId()).toBe("s2");
  });

  it("previous and next skip a slide without leaving the mode", () => {
    mountPlayer("audience", { audiobook: true });

    fireEvent.click(screen.getByLabelText("Next slide"));
    expect(currentSlideId()).toBe("s2");
    expect(ring()).toBeTruthy();

    fireEvent.click(screen.getByLabelText("Previous slide"));
    expect(currentSlideId()).toBe("s1");
    expect(ring()).toBeTruthy();
  });

  it("nothing baked: no ring to strand the reader on", () => {
    // A deck with no clips and no synthesizer. Audiobook mode asked for the
    // ring, but with nothing to play it would be a dead button where the
    // counter used to be.
    mountPlayer("audience", {
      narrateByDefault: true,
      audiobook: true,
      resolveNarrationUrl: () => null,
    });

    expect(ring()).toBeNull();
    expect(screen.getByLabelText("Next slide")).toBeTruthy();
    expect(audioInstances).toHaveLength(0);
  });
});

describe("DeckChrome — the viewer's bar and its settings sheet", () => {
  // The suspend tests below advance a dwell timer to force a slide change.
  beforeEach(() => jest.useFakeTimers());
  afterEach(() => jest.useRealTimers());

  for (const width of ["desktop", "compact"] as const) {
    it(`${width}: the gear opens the settings sheet — mode, narration, voice`, () => {
      setViewport(width);
      mountPlayer("audience", { narrateByDefault: true, onAudiobookChange: () => {} });

      // Closed by default — the sheet is over a slide someone is reading.
      expect(screen.queryByRole("radiogroup")).toBeNull();

      fireEvent.click(screen.getByLabelText("Settings"));

      const sheet = screen.getByRole("dialog");
      expect(sheet.textContent).toContain("Voice");
      expect(screen.getByLabelText("Close voice controls")).toBeTruthy();
      expect(screen.getByRole("switch", { name: "Narration" })).toBeTruthy();
      expect(screen.getByRole("radiogroup", { name: "Mode" })).toBeTruthy();
      expect(screen.getByRole("radio", { name: "Paging" })).toBeTruthy();
      expect(screen.getByRole("radio", { name: "Audiobook" })).toBeTruthy();
      expect(screen.getByRole("radiogroup", { name: VOICE_PICKER_TITLE })).toBeTruthy();
      // Podium is chosen before a deck opens, and has its own bar.
      expect(screen.queryByRole("radio", { name: /Podium|Sofa/ })).toBeNull();
    });
  }

  it("the sheet's rows in order: Narration, Mode (Paging, Audiobook side by side), the voice; no hints", () => {
    mountPlayer("audience", { narrateByDefault: true, onAudiobookChange: () => {} });
    fireEvent.click(screen.getByLabelText("Settings"));

    const sheet = screen.getByRole("dialog");
    const order = [
      screen.getByRole("switch", { name: "Narration" }),
      screen.getByRole("radiogroup", { name: "Mode" }),
      screen.getByRole("radiogroup", { name: VOICE_PICKER_TITLE }),
    ];
    for (let i = 1; i < order.length; i++) {
      expect(
        order[i - 1].compareDocumentPosition(order[i]) & Node.DOCUMENT_POSITION_FOLLOWING,
      ).toBeTruthy();
    }
    const modes = screen
      .getAllByRole("radio")
      .filter((r) => screen.getByRole("radiogroup", { name: "Mode" }).contains(r))
      .map((r) => (r as HTMLInputElement).value);
    expect(modes).toEqual(["paging", "audiobook"]);
    // Nothing but the controls' own words: title, Narration, Mode, the two
    // modes, the voices.
    const voices = NARRATION_VOICES.map((v) => v.name).join("");
    expect(sheet.textContent).toBe(`VoiceNarrationModePagingAudiobook${voices}`);
  });

  it("the mode row is dead while narration is off", () => {
    mountPlayer("audience", { onAudiobookChange: () => {} });
    fireEvent.click(screen.getByLabelText("Settings"));

    expect((screen.getByRole("radio", { name: "Audiobook" }) as HTMLInputElement).disabled).toBe(
      true,
    );
    fireEvent.click(screen.getByRole("switch", { name: "Narration" }));
    expect((screen.getByRole("radio", { name: "Audiobook" }) as HTMLInputElement).disabled).toBe(
      false,
    );
  });

  it("no mode row when the host fixes the mode itself", () => {
    mountPlayer("audience", { narrateByDefault: true });

    fireEvent.click(screen.getByLabelText("Settings"));

    expect(screen.queryByRole("radiogroup", { name: "Mode" })).toBeNull();
    expect(screen.getByRole("switch", { name: "Narration" })).toBeTruthy();
  });

  it("no word Suitcase anywhere on the bar or in the sheet", () => {
    mountPlayer("audience", { audiobook: true, onAudiobookChange: () => {} });
    fireEvent.click(screen.getByLabelText("Settings"));

    expect(document.body.textContent).not.toMatch(/suitcase/i);
  });

  it("Audiobook in the sheet turns the counter into the ring; Paging turns it back", () => {
    render(
      <MemoryRouter>
        <HostWithModeChoice />
      </MemoryRouter>,
    );
    expect(ring()).toBeNull();
    expect(screen.getByText("1 / 2")).toBeTruthy();

    fireEvent.click(screen.getByLabelText("Settings"));
    // Narration first: the mode row is dead until it is on.
    fireEvent.click(screen.getByRole("switch", { name: "Narration" }));
    fireEvent.click(screen.getByRole("radio", { name: "Audiobook" }));
    fireEvent.click(screen.getByLabelText("Close voice controls"));

    expect(ring()).toBeTruthy();
    expect(screen.queryByText("1 / 2")).toBeNull();
    expect(screen.getByLabelText("Next slide")).toBeTruthy();

    fireEvent.click(screen.getByLabelText("Settings"));
    fireEvent.click(screen.getByRole("radio", { name: "Paging" }));
    fireEvent.click(screen.getByLabelText("Close voice controls"));

    expect(ring()).toBeNull();
    expect(screen.getByText("1 / 2")).toBeTruthy();
  });

  it("the bar's sound and the sheet's Narration are one setting, both ways", () => {
    mountPlayer("audience", { narrateByDefault: true });
    const narrated = () => screen.getByRole("switch", { name: "Narration" }) as HTMLInputElement;

    // Sound off from the bar → the sheet reads off.
    fireEvent.click(screen.getByTitle("Stop narration"));
    fireEvent.click(screen.getByLabelText("Settings"));
    expect(narrated().checked).toBe(false);

    // Narration on from the sheet → the bar's sound reads on.
    fireEvent.click(narrated());
    fireEvent.click(screen.getByLabelText("Close voice controls"));
    expect(screen.getByTitle("Stop narration")).toBeTruthy();
  });

  it("opening the settings sheet holds playback, closing resumes", () => {
    setViewport("compact");
    mountPlayer("audience", { narrateByDefault: true });
    const audio = audioInstances[audioInstances.length - 1];
    audio.currentTime = 3;
    expect(audio.paused).toBe(false);

    fireEvent.click(screen.getByLabelText("Settings"));
    // A voice reading over you while you're trying to read a switch is rude.
    expect(audio.paused).toBe(true);

    fireEvent.click(screen.getByLabelText("Close voice controls"));
    // Resumed, and from where it left off rather than restarting the sentence.
    expect(audio.paused).toBe(false);
    expect(audio.currentTime).toBe(3);
  });

  it("stays held when the deck re-renders under an open sheet", () => {
    // The main narration effect re-runs on slide/voice changes AND whenever
    // its `stop` callback is re-created, calling play() each time. The suspend
    // effect has already run by then and won't run again, so a re-render while
    // the sheet is open used to start the voice talking underneath it.
    // Audiobook mode reaches this on its own — the deck can auto-advance to a
    // new slide while the sheet sits open.
    setViewport("compact");
    mountPlayer("audience", { narrateByDefault: true, audiobook: true });
    const audio = audioInstances[audioInstances.length - 1];
    audio.currentTime = 3;

    fireEvent.click(screen.getByLabelText("Settings"));
    expect(audio.paused).toBe(true);

    act(() => {
      audio.onended?.();
    });
    act(() => {
      jest.advanceTimersByTime(SLIDE_DWELL_SECONDS * 1000);
    });

    expect(audio.paused).toBe(true);
  });

  it("switching voice while held plays the new one on close", () => {
    // Changing voice mid-suspend swaps the element's src, so it sits at
    // currentTime 0 with the guard blocking play(). A resume that only handled
    // "mid-clip" left the deck silently paused on a clip that never started —
    // recoverable only by toggling narration off and on again.
    setViewport("compact");
    mountPlayer("audience", { narrateByDefault: true });
    const audio = audioInstances[audioInstances.length - 1];
    audio.currentTime = 3;

    fireEvent.click(screen.getByLabelText("Settings"));
    expect(audio.paused).toBe(true);

    const other = NARRATION_VOICES.find((v) => !audio.src.includes(v.id))!;
    fireEvent.click(screen.getByRole("radio", { name: new RegExp(other.name) }));
    expect(audio.src).toContain(other.id);

    fireEvent.click(screen.getByLabelText("Close voice controls"));

    expect(audio.paused).toBe(false);
  });

  it("the counter until Audiobook mode puts the ring in its place", () => {
    setViewport("compact");
    const { unmount } = mountPlayer("audience", { narrateByDefault: true });

    expect(screen.getByText("1 / 2")).toBeTruthy();
    expect(ring()).toBeNull();
    unmount();

    // Same viewport, Audiobook on: previous and next stay, either side of the
    // ring — a slide can be skipped without leaving the mode.
    setViewport("compact");
    mountPlayer("audience", { narrateByDefault: true, audiobook: true });

    expect(screen.queryByText("1 / 2")).toBeNull();
    expect(ring()).toBeTruthy();
    expect(screen.getByLabelText("Previous slide")).toBeTruthy();
    expect(screen.getByLabelText("Next slide")).toBeTruthy();
  });

  it("narration off clears the Audiobook choice: it reads Paging when narration returns", () => {
    const onAudiobookChange = jest.fn();
    render(
      <MemoryRouter>
        <HostWithModeChoice startInAudiobook onChange={onAudiobookChange} />
      </MemoryRouter>,
    );
    expect(ring()).toBeTruthy();

    fireEvent.click(screen.getByLabelText("Settings"));
    fireEvent.click(screen.getByRole("switch", { name: "Narration" })); // off
    expect(onAudiobookChange).toHaveBeenLastCalledWith(false);
    fireEvent.click(screen.getByRole("switch", { name: "Narration" })); // on again
    expect((screen.getByRole("radio", { name: "Paging" }) as HTMLInputElement).checked).toBe(true);
    fireEvent.click(screen.getByLabelText("Close voice controls"));

    expect(ring()).toBeNull();
    expect(screen.getByText("1 / 2")).toBeTruthy();
  });

  it("the bar's sound off clears it too: the two are one setting", () => {
    const onAudiobookChange = jest.fn();
    render(
      <MemoryRouter>
        <HostWithModeChoice startInAudiobook onChange={onAudiobookChange} />
      </MemoryRouter>,
    );
    fireEvent.click(screen.getByTitle("Stop narration"));
    expect(onAudiobookChange).toHaveBeenLastCalledWith(false);
  });

  it("switching Narration off in the sheet hands back the counter", () => {
    // The bus repro this pins: Audiobook on, narrated deck, phone width. Flip
    // the sheet's Narration switch off and close. "Requires narration, both
    // directions" holds at the SESSION layer too — a silent viewing has no
    // clip-ends to advance on, so the ring must give way to the counter.
    setViewport("compact");
    mountPlayer("audience", { narrateByDefault: true, audiobook: true });
    expect(ring()).toBeTruthy();

    fireEvent.click(screen.getByLabelText("Settings"));
    fireEvent.click(screen.getByRole("switch", { name: "Narration" }));
    fireEvent.click(screen.getByLabelText("Close voice controls"));

    expect(ring()).toBeNull();
    expect(screen.getByText("1 / 2")).toBeTruthy();
  });

  it("the ring's pause is a hold — the ring stays, and the slide with it", () => {
    // Pause and silent are different acts on the same quiet. Pause holds
    // playback with narration still ON, so the bar keeps its ring (now showing
    // Play) — if pausing flipped narration off instead, the session gate above
    // would swap the ring for the counter under the thumb that pressed it.
    setViewport("compact");
    mountPlayer("audience", { narrateByDefault: true, audiobook: true });
    const audio = audioInstances[audioInstances.length - 1];
    audio.currentTime = 3;
    expect(audio.paused).toBe(false);

    fireEvent.click(screen.getByLabelText("Pause"));
    expect(audio.paused).toBe(true);
    expect(screen.getByLabelText("Play")).toBeTruthy();
    expect(screen.queryByText("1 / 2")).toBeNull();

    // A clip end can't arrive while held, and time passing doesn't page.
    act(() => {
      jest.advanceTimersByTime(SLIDE_DWELL_SECONDS * 1000 * 3);
    });
    expect(audio.src).toContain("s1");

    fireEvent.click(screen.getByLabelText("Play"));
    // Resumed from where it was held, not restarted.
    expect(audio.paused).toBe(false);
    expect(audio.currentTime).toBe(3);
  });

  it("a paused ring does not survive Narration off → on", () => {
    // Flipping Narration back on is a request to HEAR the deck. A pause
    // pressed during some earlier narrated stretch must not outlive the mode
    // change — honoring it would leave the deck silently stopped behind a
    // switch claiming it reads aloud, with a Play button as the only clue.
    setViewport("compact");
    mountPlayer("audience", { narrateByDefault: true, audiobook: true });
    const audio = audioInstances[audioInstances.length - 1];

    fireEvent.click(screen.getByLabelText("Pause"));
    expect(audio.paused).toBe(true);

    fireEvent.click(screen.getByLabelText("Settings"));
    const narrationSwitch = () => screen.getByRole("switch", { name: "Narration" });
    fireEvent.click(narrationSwitch()); // off
    fireEvent.click(narrationSwitch()); // on again
    fireEvent.click(screen.getByLabelText("Close voice controls"));

    expect(audio.paused).toBe(false);
  });

  it("compact: thumb-sized, with no fullscreen button", () => {
    setViewport("compact");
    mountPlayer("audience");

    expect(screen.queryByTitle(/Fullscreen/)).toBeNull();
    expect(screen.getByLabelText("Exit deck").textContent).toBe("✕");
  });
});

describe("DeckPlayer — a clip that will not play says so, and waits", () => {
  beforeEach(() => jest.useFakeTimers());
  afterEach(() => jest.useRealTimers());

  /** Let the refused play()'s promise settle. */
  async function settle() {
    await act(async () => {
      await Promise.resolve();
    });
  }

  it("Audiobook: a refused play() shows the words, the ring is the one Try again, and the deck holds", async () => {
    refusePlay = "NotAllowedError";
    mountPlayer("audience", { audiobook: true });
    await settle();

    expect(notice()).toBe(AUDIO_FAILED_LABEL);
    expect(announced()).toBe(AUDIO_FAILED_ANNOUNCEMENT);
    // One Try again on the bar: the ring, never reading "Pause" over a silent
    // slide; the notice beside it is the words alone.
    expect(ring()).toBeNull();
    const retries = screen.getAllByRole("button", { name: TRY_AGAIN_LABEL });
    expect(retries).toHaveLength(1);
    expect(retries[0].closest("[data-narration-status]")).toBeNull();
    // The reason is kept, not swallowed.
    expect(
      document.querySelector("[data-narration-status=failed]")?.getAttribute("data-reason"),
    ).toBe("NotAllowedError");
    // Never in the error tone: a subtle button, no danger colour on the bar.
    expect(document.querySelector("[data-bar]")?.innerHTML).not.toMatch(/colorPaletteRed|Danger/);

    act(() => {
      jest.advanceTimersByTime(120 * 1000);
    });
    expect(currentSlideId()).toBe("s1");
  });

  it("Audiobook: the ring's Try again plays the clip from the press, the notice goes, and the deck runs on", async () => {
    refusePlay = "NotAllowedError";
    mountPlayer("audience", { audiobook: true });
    await settle();

    refusePlay = null;
    fireEvent.click(screen.getByRole("button", { name: TRY_AGAIN_LABEL }));
    await settle();

    expect(audioInstances[0].paused).toBe(false);
    expect(notice()).toBeNull();
    expect(announced()).toBe("");
    expect(ring()?.getAttribute("aria-label")).toBe("Pause");

    endCurrentClip();
    expect(currentSlideId()).toBe("s2");
  });

  it("Paging: the words and the notice's own Try again, which plays the clip", async () => {
    refusePlay = "NotAllowedError";
    mountPlayer("audience", { narrateByDefault: true });
    await settle();

    expect(screen.getByText(AUDIO_FAILED_LABEL)).toBeTruthy();
    expect(screen.getAllByRole("button", { name: TRY_AGAIN_LABEL })).toHaveLength(1);
    refusePlay = null;
    fireEvent.click(noticeRetry());
    await settle();

    expect(audioInstances[0].paused).toBe(false);
    expect(notice()).toBeNull();
  });

  it("a file that will not load is the same failure", () => {
    mountPlayer("audience", { audiobook: true });
    act(() => {
      audioInstances[0].onerror?.();
    });

    expect(hasNoticeRetry()).toBe(true);
    act(() => {
      jest.advanceTimersByTime(120 * 1000);
    });
    expect(currentSlideId()).toBe("s1");
  });

  it("paging away clears it: the next slide is a fresh try", async () => {
    refusePlay = "NotAllowedError";
    mountPlayer("audience", { narrateByDefault: true });
    await settle();
    expect(hasNoticeRetry()).toBe(true);

    refusePlay = null;
    fireEvent.click(screen.getByLabelText("Next slide"));
    await settle();

    expect(screen.queryByRole("button", { name: TRY_AGAIN_LABEL })).toBeNull();
    expect(currentSlideId()).toBe("s2");
  });

  it("our own pause() cutting a play short is not a refusal", async () => {
    refusePlay = "AbortError";
    mountPlayer("audience", { narrateByDefault: true });
    await settle();

    expect(screen.queryByRole("button", { name: TRY_AGAIN_LABEL })).toBeNull();
  });

  it("narrow, Paging: the retry alone fills the sound's square, its words announced", async () => {
    setViewport("compact");
    refusePlay = "NotAllowedError";
    mountPlayer("audience", { narrateByDefault: true });
    await settle();

    const retry = noticeRetry();
    expect(retry.style.width).toBe(`${TOUCH_TARGET}px`);
    expect(screen.queryByText(AUDIO_FAILED_LABEL)).toBeNull();
    expect(announced()).toBe(AUDIO_FAILED_ANNOUNCEMENT);
  });

  it('narrow, Audiobook: "Didn\'t play" in the square, and the ring is the retry', async () => {
    setViewport("compact");
    refusePlay = "NotAllowedError";
    mountPlayer("audience", { audiobook: true });
    await settle();

    const box = document.querySelector("[data-narration-status=failed]") as HTMLElement;
    expect(box.textContent).toBe(AUDIO_FAILED_LABEL);
    expect(box.style.width).toBe(`${TOUCH_TARGET}px`);
    expect(screen.getAllByRole("button", { name: TRY_AGAIN_LABEL })).toHaveLength(1);
  });
});

// The notice never moves the transport. Below NOTICE_WIDE_MIN_WIDTH it is one
// small box in the sound's slot. The arithmetic below is the grid's own
// (resolveViewerBar) over the bar's pieces as viewerBarLayout.ts names them.
// Those widths are BROWSER MEASUREMENTS, which jsdom cannot make: this checks
// the derivation from them, and the narration shots (every state, either side
// of the breakpoint) are what prove the measurements themselves.
describe("DeckPlayer — the notice keeps the transport on the bar's centre", () => {
  beforeEach(() => jest.useFakeTimers());
  afterEach(() => jest.useRealTimers());

  const PAGING = BAR_PAGING_TRANSPORT_WIDTH;
  const AUDIOBOOK = BAR_AUDIOBOOK_TRANSPORT_WIDTH;
  // The gear, fullscreen, and the gaps between them and the notice.
  const RIGHT_BESIDE = BAR_GEAR_WIDTH + BAR_FULLSCREEN_WIDTH + 2 * viewerBarGap(false);
  const centreOff = (width: number, middle: number, notice: number) => {
    const { centre } = resolveViewerBar({
      width,
      compact: false,
      left: BAR_EXIT_WIDTH,
      middle,
      right: RIGHT_BESIDE + notice,
    });
    return centre - width / 2;
  };

  it("the wide forms fit from the breakpoint up, in both modes, even under a classic scrollbar", () => {
    for (const width of [
      NOTICE_WIDE_MIN_WIDTH - CLASSIC_SCROLLBAR_WIDTH,
      NOTICE_WIDE_MIN_WIDTH,
      1024,
      1280,
    ]) {
      expect(Math.abs(centreOff(width, PAGING, NOTICE_WIDE_FAILURE_WIDTH))).toBeLessThanOrEqual(
        0.5,
      );
      expect(Math.abs(centreOff(width, AUDIOBOOK, NOTICE_WIDE_WORDS_WIDTH))).toBeLessThanOrEqual(
        0.5,
      );
    }
  });

  it("the narrow forms fit everywhere between a phone and the breakpoint", () => {
    for (const width of [COMPACT_MAX_WIDTH + 1, 600, 768, NOTICE_WIDE_MIN_WIDTH - 1]) {
      expect(Math.abs(centreOff(width, PAGING, NOTICE_NARROW_WIDTH))).toBeLessThanOrEqual(0.5);
      expect(Math.abs(centreOff(width, AUDIOBOOK, TOUCH_TARGET))).toBeLessThanOrEqual(0.5);
    }
  });

  it("the breakpoint is needed: the wide Paging failure would push the transport just below it", () => {
    expect(Math.abs(centreOff(768, PAGING, NOTICE_WIDE_FAILURE_WIDTH))).toBeGreaterThan(2);
  });

  async function settle() {
    await act(async () => {
      await Promise.resolve();
    });
  }

  it("tablet, Paging: the retry alone in one small row", async () => {
    setViewport("tablet");
    refusePlay = "NotAllowedError";
    mountPlayer("audience", { narrateByDefault: true });
    await settle();

    const retry = noticeRetry();
    expect(retry.style.width).toBe(`${NOTICE_NARROW_WIDTH}px`);
    expect(retry.style.height).toBe(`${NOTICE_NARROW_HEIGHT}px`);
    expect(screen.queryByText(AUDIO_FAILED_LABEL)).toBeNull();
  });

  it('tablet, Audiobook: "Didn\'t play" in the touch square beside the ring', async () => {
    setViewport("tablet");
    refusePlay = "NotAllowedError";
    mountPlayer("audience", { audiobook: true });
    await settle();

    const box = document.querySelector("[data-narration-status=failed]") as HTMLElement;
    expect(box.textContent).toBe(AUDIO_FAILED_LABEL);
    expect(box.style.width).toBe(`${TOUCH_TARGET}px`);
  });

  it('tablet, Paging: "No audio" in the small row, with room for its focus ring', () => {
    setViewport("tablet");
    mountPlayer("audience", { resolveNarrationUrl: () => null });

    const label = screen.getByRole("img", { name: AUDIO_NOT_CONFIGURED_LABEL });
    expect(label.style.width).toBe(`${NOTICE_NARROW_WIDTH}px`);
    expect(label.style.paddingInline).toBe("2px");
  });

  it("desktop: the wide forms, on one line", async () => {
    refusePlay = "NotAllowedError";
    mountPlayer("audience", { narrateByDefault: true });
    await settle();

    expect(screen.getByText(AUDIO_FAILED_LABEL)).toBeTruthy();
    expect(noticeRetry().style.width).toBe("");
  });
});

// A clip's failure lands later than its call: a play() promise settles, an
// error event fires. One that lands after the deck has LEFT that clip -- paged
// to a slide with no clip, or narration turned off -- is stale, and must not
// show a failure that Try again could do nothing about.
describe("DeckPlayer — a failure from a clip the deck has left is dropped", () => {
  beforeEach(() => jest.useFakeTimers());
  afterEach(() => jest.useRealTimers());

  /** s1 has a clip, s2 does not ("live" host, so the voice stays offered). */
  const firstOnly = (slide: Slide, voiceId: string) =>
    slide.id === "s1" ? `/voices/fake-deck/s1-${voiceId}.mp3` : null;
  function mountPartial() {
    return render(
      <MemoryRouter>
        <DeckPlayer
          deckId="fake-deck"
          slides={slides}
          mode="audience"
          voices={NARRATION_VOICES}
          hasApi
          resolveNarrationUrl={firstOnly}
          narrateByDefault
        />
      </MemoryRouter>,
    );
  }
  const noFailure = () => expect(document.querySelector("[data-narration-status]")).toBeNull();
  const narrationOff = () => fireEvent.click(screen.getByTitle("Stop narration"));

  it("a refused play() landing after paging to a slide with no clip", async () => {
    deferPlay = true;
    mountPartial();
    fireEvent.click(screen.getByLabelText("Next slide"));
    await refuseLate("NotAllowedError");
    noFailure();
  });

  it("a refused play() landing after narration is turned off", async () => {
    deferPlay = true;
    mountPlayer("audience", { narrateByDefault: true });
    narrationOff();
    await refuseLate("NotAllowedError");
    noFailure();
  });

  it("a load error landing after paging to a slide with no clip", () => {
    mountPartial();
    const audio = audioInstances[0];
    fireEvent.click(screen.getByLabelText("Next slide"));
    act(() => {
      audio.onerror?.();
    });
    noFailure();
  });

  it("a load error landing after narration is turned off", () => {
    mountPlayer("audience", { narrateByDefault: true });
    const audio = audioInstances[0];
    narrationOff();
    act(() => {
      audio.onerror?.();
    });
    noFailure();
  });

  it("the same refusal on the current clip still shows", async () => {
    deferPlay = true;
    mountPartial();
    await refuseLate("NotAllowedError");
    expect(hasNoticeRetry()).toBe(true);
  });
});

describe("DeckPlayer — nothing baked, no API: every surface says so", () => {
  beforeEach(() => jest.useFakeTimers());
  afterEach(() => jest.useRealTimers());
  const nothingBaked = () => null;

  // The sound's slot says so, in words, rather than offering a dead speaker.
  it('the viewer\'s bar: "No audio" where the sound was, and no speaker', () => {
    mountPlayer("audience", { resolveNarrationUrl: nothingBaked });

    expect(notice()).toBe(NO_AUDIO_LABEL);
    expect(screen.queryByTitle(NO_NARRATION_TITLE)).toBeNull();
    expect(screen.queryByRole("button", { name: TRY_AGAIN_LABEL })).toBeNull();
  });

  it("No audio carries its context: a tooltip, its accessible name, reachable by keyboard", () => {
    mountPlayer("audience", { resolveNarrationUrl: nothingBaked });

    const label = screen.getByRole("img", { name: AUDIO_NOT_CONFIGURED_LABEL });
    expect(label.textContent).toBe(NO_AUDIO_LABEL);
    expect(label.getAttribute("tabindex")).toBe("0");
    expect(label.getAttribute("aria-hidden")).toBeNull();
    fireEvent.focus(label);
    act(() => {
      jest.runOnlyPendingTimers();
    });
    expect(screen.getByRole("tooltip").textContent).toBe(AUDIO_NOT_CONFIGURED_LABEL);
  });

  it("announced once, a tick after the bar mounts: the region starts empty", () => {
    mountPlayer("audience", { resolveNarrationUrl: nothingBaked });

    const region = screen.getByRole("status");
    expect(region.textContent).toBe("");
    expect(announced()).toBe(AUDIO_NOT_CONFIGURED_LABEL);
    act(() => {
      jest.advanceTimersByTime(5000);
    });
    expect(region.textContent).toBe(AUDIO_NOT_CONFIGURED_LABEL);
  });

  it("a host's mute gives way to it too", () => {
    mountPlayer("audience", {
      resolveNarrationUrl: nothingBaked,
      mute: { muted: false, onToggle: () => {} },
    });

    expect(notice()).toBe(NO_AUDIO_LABEL);
    expect(screen.queryByRole("button", { name: "Mute narration" })).toBeNull();
  });

  it("a mute already pressed is the choice the bar shows: dead, with the same words", () => {
    mountPlayer("audience", {
      resolveNarrationUrl: nothingBaked,
      mute: { muted: true, onToggle: () => {} },
    });

    const mute = screen.getByRole("button", { name: "Mute narration" });
    expect(mute.hasAttribute("disabled")).toBe(true);
    expect(mute.getAttribute("title")).toBe(NO_NARRATION_TITLE);
    expect(notice()).toBeNull();
  });

  it("the sheet's rows are disabled", () => {
    setViewport("compact");
    mountPlayer("audience", {
      resolveNarrationUrl: nothingBaked,
      narrateByDefault: true,
      audiobook: true,
      onAudiobookChange: () => {},
    });

    fireEvent.click(screen.getByLabelText("Settings"));

    expect(screen.getByRole("switch", { name: "Narration" }).hasAttribute("disabled")).toBe(true);
    expect(screen.getByRole("radio", { name: "Audiobook" }).hasAttribute("disabled")).toBe(true);
  });
});

describe("DeckChrome — a host's mute and the sheet are one setting", () => {
  /** A host that keeps a mute, the way the played standup does. */
  function HostWithMute() {
    const [muted, setMuted] = useState(false);
    const [audiobook, setAudiobook] = useState(true);
    return (
      <DeckPlayer
        deckId="fake-deck"
        slides={slides}
        mode="audience"
        voices={NARRATION_VOICES}
        hasApi={false}
        resolveNarrationUrl={allBaked}
        narrateByDefault
        audiobook={audiobook}
        onAudiobookChange={setAudiobook}
        mute={{ muted, onToggle: () => setMuted((m) => !m) }}
      />
    );
  }
  const mount = () =>
    render(
      <MemoryRouter>
        <HostWithMute />
      </MemoryRouter>,
    );
  const muteButton = () => screen.getByRole("button", { name: "Mute narration" });
  const narrationSwitch = () =>
    screen.getByRole("switch", { name: "Narration" }) as HTMLInputElement;

  it("the bar's mute and the sheet's Narration read and flip one setting", () => {
    mount();
    fireEvent.click(screen.getByLabelText("Settings"));
    expect(narrationSwitch().checked).toBe(true);

    fireEvent.click(narrationSwitch());
    expect(muteButton().getAttribute("aria-pressed")).toBe("true");
    expect(narrationSwitch().checked).toBe(false);

    fireEvent.click(muteButton());
    expect(narrationSwitch().checked).toBe(true);
  });

  it("muted, Audiobook keeps its choice and its ring, and the mode row stays live", () => {
    // A muted slide keeps its clock, so the deck still turns its own slides.
    mount();
    fireEvent.click(muteButton());

    expect(ring()).toBeTruthy();
    fireEvent.click(screen.getByLabelText("Settings"));
    const audiobook = screen.getByRole("radio", { name: "Audiobook" }) as HTMLInputElement;
    expect(audiobook.checked).toBe(true);
    expect(audiobook.disabled).toBe(false);
  });
});

describe("DeckPlayer — swipe paging", () => {
  // What the gesture must never do is disturb Audiobook mode's auto-advance.
  // These pin the seam: a swipe goes through the controller's own stepNext/stepPrev
  // — the same path the arrows and arrow keys use — so the dwell timer, the
  // clip restart and the transport hold all behave exactly as they do for a
  // manual page. If someone reimplements the gesture against narration state
  // directly, these fail.
  const currentSlideId = () => {
    const src = audioInstances[audioInstances.length - 1]?.src ?? "";
    return src.match(/\/(s\d+)-/)?.[1] ?? "";
  };

  /** The slide area — the one swipe target, wrapping SlideRenderer. */
  const slideSurface = () => document.querySelector("[data-swipe-surface]")!;

  /** One gesture, start to finish, in the shape the hook reads. */
  function drag(
    el: Element,
    {
      dx,
      dy = 0,
      ms = 200,
      pointerId = 1,
    }: { dx: number; dy?: number; ms?: number; pointerId?: number },
  ) {
    act(() => {
      fireEvent.pointerDown(el, {
        pointerId,
        isPrimary: true,
        button: 0,
        clientX: 200,
        clientY: 400,
      });
      fireEvent.pointerUp(el, {
        pointerId,
        isPrimary: true,
        button: 0,
        clientX: 200 + dx,
        clientY: 400 + dy,
      });
    });
    // The gesture's clock is event.timeStamp, which jsdom stamps from the real
    // clock — under fake timers both events land at the same instant, so a
    // gesture is instantaneous unless a test says otherwise. `ms` documents the
    // intent; the duration rule is exercised in its own test below.
    void ms;
  }

  beforeEach(() => {
    jest.useFakeTimers();
    setViewport("compact");
  });
  afterEach(() => jest.useRealTimers());

  it("a left swipe pages forward, a right swipe pages back", () => {
    mountPlayer("audience", { narrateByDefault: true, audiobook: true });
    expect(currentSlideId()).toBe("s1");

    drag(slideSurface(), { dx: -120 });
    expect(currentSlideId()).toBe("s2");

    drag(slideSurface(), { dx: 120 });
    expect(currentSlideId()).toBe("s1");
  });

  it("one target reads BOTH directions — travel decides, not which half was touched", () => {
    // The whole reason there's no left-zone/right-zone: direction is the sign
    // of dx. Both gestures below start at the same x; only the travel differs.
    mountPlayer("audience", { narrateByDefault: true, audiobook: true });
    const surface = slideSurface();

    drag(surface, { dx: -120 });
    expect(currentSlideId()).toBe("s2");
    drag(surface, { dx: 120 });
    expect(currentSlideId()).toBe("s1");
  });

  it("ignores a vertical drag — that's a scroll, not a page turn", () => {
    mountPlayer("audience", { narrateByDefault: true, audiobook: true });

    drag(slideSurface(), { dx: -60, dy: 200 });

    expect(currentSlideId()).toBe("s1");
  });

  it("ignores a short drag — that's a tap", () => {
    mountPlayer("audience", { narrateByDefault: true, audiobook: true });

    drag(slideSurface(), { dx: -20 });

    expect(currentSlideId()).toBe("s1");
  });

  it("desktop: no swipe handlers at all", () => {
    setViewport("desktop");
    mountPlayer("audience", { narrateByDefault: true, audiobook: true });

    drag(slideSurface(), { dx: -120 });

    expect(currentSlideId()).toBe("s1");
  });

  it("swiping mid-dwell does not double-advance", () => {
    // THE invariant. The clip ends and a dwell timer is queued to advance the
    // deck; the reader swipes during that gap. Without stop()'s timer cancel
    // the queued stepNext lands on top of the swipe's and the deck jumps two.
    mountPlayer("audience", { narrateByDefault: true, audiobook: true });
    expect(currentSlideId()).toBe("s1");

    act(() => {
      audioInstances[audioInstances.length - 1].onended?.();
    });
    // Mid-dwell: clip spent, advance still pending.
    expect(currentSlideId()).toBe("s1");

    drag(slideSurface(), { dx: -120 });
    expect(currentSlideId()).toBe("s2");

    // Run the dwell out. The queued advance must be gone, not merely late.
    act(() => {
      jest.advanceTimersByTime(SLIDE_DWELL_SECONDS * 1000);
    });
    expect(currentSlideId()).toBe("s2");
  });

  it("auto-advance still works after a swipe", () => {
    // The other half of the invariant: cancelling the queued advance must not
    // leave the mode dead. The swiped-to slide plays, ends, and advances on
    // its own like any other.
    mountPlayer("audience", { narrateByDefault: true, audiobook: true });

    drag(slideSurface(), { dx: 120 }); // clamped at the first slide
    expect(currentSlideId()).toBe("s1");

    endCurrentClipOn(audioInstances);

    expect(currentSlideId()).toBe("s2");
  });

  it("a swipe restarts the new slide's clip from the beginning", () => {
    mountPlayer("audience", { narrateByDefault: true, audiobook: true });
    const audio = audioInstances[0];
    audio.currentTime = 12;

    drag(slideSurface(), { dx: -120 });

    expect(audio.src).toContain("s2");
    expect(audio.currentTime).toBe(0);
  });

  it("a gesture starting on a control INSIDE the slide belongs to the control", () => {
    // Slides carry their own links and buttons (a deck's give-away repo link,
    // for one), and those sit inside the swipe surface. A drag begun on one
    // is that control's gesture, not a page turn.
    //
    // Note the player's own chrome is NOT what this protects: DeckChrome is a
    // SIBLING of the swipe surface, so Audiobook mode's ring is already
    // out of reach structurally. This guard is for controls in slide content.
    mountPlayer("audience", { narrateByDefault: true, audiobook: true });

    const link = document.createElement("button");
    link.textContent = "in-slide control";
    slideSurface().appendChild(link);

    act(() => {
      fireEvent.pointerDown(link, {
        pointerId: 1,
        isPrimary: true,
        button: 0,
        clientX: 200,
        clientY: 400,
      });
      fireEvent.pointerUp(link, {
        pointerId: 1,
        isPrimary: true,
        button: 0,
        clientX: 60,
        clientY: 400,
      });
    });

    expect(currentSlideId()).toBe("s1");
  });

  it("the player's own chrome sits outside the swipe surface", () => {
    // Structural guarantee behind the note above — if a refactor ever moved
    // DeckChrome inside the wrapper, a drag off the transport button would
    // start paging the deck and only the guard above would stand between.
    mountPlayer("audience", { narrateByDefault: true, audiobook: true });

    expect(slideSurface().contains(screen.getByLabelText("Pause"))).toBe(false);
  });
});

/** Fire the live element's "ended", then run out the post-clip dwell. */
function endCurrentClipOn(instances: { onended: (() => void) | null }[]) {
  const audio = instances[instances.length - 1];
  act(() => {
    audio.onended?.();
  });
  act(() => {
    jest.advanceTimersByTime(SLIDE_DWELL_SECONDS * 1000);
  });
}

describe("DeckPlayer — the shared player's chrome is host-neutral", () => {
  // FluentProvider writes its theme as CSS custom properties into injected
  // stylesheets; jsdom exposes them via document.styleSheets/style tags.
  function injectedCss(): string {
    const fromSheets = Array.from(document.styleSheets)
      .flatMap((sheet) => {
        try {
          return Array.from(sheet.cssRules);
        } catch {
          return [];
        }
      })
      .map((rule) => rule.cssText)
      .join("\n");
    const fromTags = Array.from(document.querySelectorAll("style"))
      .map((el) => el.textContent ?? "")
      .join("\n");
    return fromSheets + fromTags;
  }

  it("defaults to plain webDarkTheme, not web's branded presenter theme", () => {
    mountPlayer("presenter");

    const css = injectedCss();
    // The neutral default is actually applied...
    expect(css).toContain(webDarkTheme.colorBrandBackground);
    // ...with the one link state the player moves (DECK_PLAYER_THEME)...
    expect(css).toContain(DECK_PLAYER_THEME.colorBrandForegroundLinkPressed);
    // ...and web's indigo brand did not follow the deck in.
    expect(css).not.toContain(darkTheme.colorBrandBackground);
  });
});

// The host's one seam into navigation. Everything below exists because a
// watch-history feature is built on this callback, and two of the failure
// modes here are silent and permanent rather than loud: a progress bar that
// reads 100% forever, or a deck that never records at all.
describe("DeckPlayer — onAfterSlideNavCallback", () => {
  /** n slides, ids s1..sn. */
  const deckOf = (n: number): Slide[] =>
    Array.from({ length: n }, (_, i) => ({ id: `s${i + 1}`, copy: null }));

  /** The player wired exactly as a host wires it, re-renderable in place. */
  function mountWithCallback(
    deckId: string,
    deckSlides: Slide[],
    onAfterSlideNavCallback?: (slideIndex: number, totalSlides: number) => void,
  ) {
    const ui = (id: string, s: Slide[], cb?: (slideIndex: number, totalSlides: number) => void) => (
      <MemoryRouter>
        <DeckPlayer deckId={id} slides={s} mode="audience" onAfterSlideNavCallback={cb} />
      </MemoryRouter>
    );
    const view = render(ui(deckId, deckSlides, onAfterSlideNavCallback));
    return {
      ...view,
      /** Re-render WITHOUT unmounting — what a route param change does. */
      rerenderWith: (
        id: string,
        s: Slide[],
        cb?: (slideIndex: number, totalSlides: number) => void,
      ) => view.rerender(ui(id, s, cb)),
    };
  }

  it("fires on mount at slide 0, and again on each navigation", () => {
    const onNav = jest.fn();
    mountWithCallback("deck-a", deckOf(3), onNav);

    // Arriving at a deck counts as having started it.
    expect(onNav).toHaveBeenCalledWith(0, 3);

    onNav.mockClear();
    act(() => {
      fireEvent.keyDown(window, { key: "ArrowRight" });
    });
    expect(onNav).toHaveBeenCalledWith(1, 3);

    onNav.mockClear();
    act(() => {
      fireEvent.keyDown(window, { key: "ArrowLeft" });
    });
    // Paging BACKWARD reports too — the engine reports position, and what a
    // high-water mark does with that is the host's business, not this one's.
    expect(onNav).toHaveBeenCalledWith(0, 3);
  });

  it("omitting the prop changes nothing", () => {
    expect(() => {
      mountWithCallback("deck-a", deckOf(3));
      act(() => {
        fireEvent.keyDown(window, { key: "ArrowRight" });
      });
    }).not.toThrow();
  });

  // THE case. WastelandDeck routes at /decks/:deckId and does not remount when
  // only the param changes, so a deck-to-deck navigation commits one render
  // carrying the OUTGOING deck's slideIndex beside the INCOMING deck's slide
  // count. Reporting that pair would attribute deck A's index to deck B, and
  // because a host records a high-water mark, deck B would read as fully
  // watched forever after.
  it("never reports the outgoing deck's index against the incoming deck", () => {
    const onNav = jest.fn();
    const view = mountWithCallback("deck-a", deckOf(8), onNav);

    // Page deep into deck A.
    act(() => {
      fireEvent.keyDown(window, { key: "ArrowRight" });
      fireEvent.keyDown(window, { key: "ArrowRight" });
      fireEvent.keyDown(window, { key: "ArrowRight" });
      fireEvent.keyDown(window, { key: "ArrowRight" });
      fireEvent.keyDown(window, { key: "ArrowRight" });
    });
    expect(onNav).toHaveBeenCalledWith(5, 8);

    onNav.mockClear();
    act(() => {
      view.rerenderWith("deck-b", deckOf(3), onNav);
    });

    // The corrupted pairing: deck A's index 5 against deck B's 3 slides.
    expect(onNav).not.toHaveBeenCalledWith(5, 3);
    // And the correct arrival did happen.
    expect(onNav).toHaveBeenCalledWith(0, 3);
  });

  // The second half of that fix, and the reason the guard FIRES rather than
  // returning early. If the outgoing deck was already on slide 0, the
  // controller's reset effect sets slideIndex to the value it already holds,
  // React bails out of the re-render, and a skip-and-wait guard would never
  // run again — the incoming deck would go unrecorded entirely. Deleting this
  // test is how that hole gets quietly reopened.
  it("reports the incoming deck even when the outgoing deck was on slide 0", () => {
    const onNav = jest.fn();
    const view = mountWithCallback("deck-a", deckOf(8), onNav);
    expect(onNav).toHaveBeenCalledWith(0, 8);

    onNav.mockClear();
    act(() => {
      view.rerenderWith("deck-b", deckOf(3), onNav);
    });

    expect(onNav).toHaveBeenCalledWith(0, 3);
  });

  // The case the naive fix — reusing the existing slide-change broadcast
  // effect, whose deps are [slideIndex, slides.length] — would silently miss:
  // with equal slide counts, neither dep appears to change on the switch.
  it("reports a switch between two decks of the same length", () => {
    const onNav = jest.fn();
    const view = mountWithCallback("deck-a", deckOf(4), onNav);

    act(() => {
      fireEvent.keyDown(window, { key: "ArrowRight" });
    });
    onNav.mockClear();

    act(() => {
      view.rerenderWith("deck-b", deckOf(4), onNav);
    });

    expect(onNav).toHaveBeenCalledWith(0, 4);
  });

  // Not about the callback at all — about the commit the callback exposed.
  // The same render that carries the outgoing deck's slideIndex beside the
  // incoming deck's slides also DRAWS, and slides[5] of a 3-slide deck is
  // undefined. This crashed the player (SlideRenderer dereferences it) before
  // useDeckController began clamping the index it hands back, and it is
  // reachable with no callback in sight — browser back/forward between two
  // deck URLs never remounts the route element.
  it("survives switching to a shorter deck while paged past its end", () => {
    const view = mountWithCallback("deck-a", deckOf(8));
    act(() => {
      fireEvent.keyDown(window, { key: "ArrowRight" });
      fireEvent.keyDown(window, { key: "ArrowRight" });
      fireEvent.keyDown(window, { key: "ArrowRight" });
      fireEvent.keyDown(window, { key: "ArrowRight" });
      fireEvent.keyDown(window, { key: "ArrowRight" });
    });

    expect(() => {
      act(() => {
        view.rerenderWith("deck-b", deckOf(3));
      });
    }).not.toThrow();
  });

  // Hosts pass an inline arrow (WastelandDeck does), so the prop's identity
  // changes every render. With the callback in the effect's deps this would
  // re-fire on each render — and since the host's handler writes state, that
  // is an infinite render loop, not a stray extra call. The controller reads
  // it through a ref for exactly this reason.
  it("does not re-fire when only the callback's identity changes", () => {
    const spy = jest.fn();
    const view = mountWithCallback("deck-a", deckOf(3), (i, t) => spy(i, t));
    expect(spy).toHaveBeenCalledTimes(1);

    spy.mockClear();
    // Three renders, a brand-new arrow each time, nothing else changed.
    act(() => {
      view.rerenderWith("deck-a", deckOf(3), (i, t) => spy(i, t));
    });
    act(() => {
      view.rerenderWith("deck-a", deckOf(3), (i, t) => spy(i, t));
    });
    act(() => {
      view.rerenderWith("deck-a", deckOf(3), (i, t) => spy(i, t));
    });

    expect(spy).not.toHaveBeenCalled();
  });
});

// Opening somewhere other than slide 0 — the engine half of "continue where
// you left off". The host supplies the number; the engine holds no opinion
// about where it came from.
describe("DeckPlayer — initialSlideIndex", () => {
  const deckOf = (n: number): Slide[] =>
    Array.from({ length: n }, (_, i) => ({ id: `s${i + 1}`, copy: null }));

  function mountAt(
    deckId: string,
    deckSlides: Slide[],
    initialSlideIndex: number,
    onNav?: (slideIndex: number, totalSlides: number) => void,
  ) {
    const ui = (id: string, s: Slide[], initial: number) => (
      <MemoryRouter>
        <DeckPlayer
          deckId={id}
          slides={s}
          mode="audience"
          initialSlideIndex={initial}
          onAfterSlideNavCallback={onNav}
        />
      </MemoryRouter>
    );
    const view = render(ui(deckId, deckSlides, initialSlideIndex));
    return {
      ...view,
      rerenderWith: (id: string, s: Slide[], initial: number) => view.rerender(ui(id, s, initial)),
    };
  }

  it("opens on the slide the host asks for", () => {
    const onNav = jest.fn();
    mountAt("deck-a", deckOf(10), 4, onNav);
    expect(onNav).toHaveBeenCalledWith(4, 10);
  });

  it("defaults to slide 0 when the host says nothing", () => {
    const onNav = jest.fn();
    render(
      <MemoryRouter>
        <DeckPlayer
          deckId="deck-a"
          slides={deckOf(10)}
          mode="audience"
          onAfterSlideNavCallback={onNav}
        />
      </MemoryRouter>,
    );
    expect(onNav).toHaveBeenCalledWith(0, 10);
  });

  it("pages forward from where it opened, not from the start", () => {
    const onNav = jest.fn();
    mountAt("deck-a", deckOf(10), 4, onNav);
    onNav.mockClear();
    act(() => {
      fireEvent.keyDown(window, { key: "ArrowRight" });
    });
    expect(onNav).toHaveBeenCalledWith(5, 10);
  });

  // THE trap. A host computes this from its own stored progress, so recording
  // a slide change hands back a NEW initialSlideIndex on the very next render.
  // If the engine treated it as live rather than as an input at mount, every
  // step forward would snap the visitor back and the deck could not be paged
  // at all. The engine reads it through a ref for exactly this reason.
  it("ignores a changing initialSlideIndex while staying on the same deck", () => {
    const onNav = jest.fn();
    const view = mountAt("deck-a", deckOf(10), 4, onNav);

    act(() => {
      fireEvent.keyDown(window, { key: "ArrowRight" });
    });
    onNav.mockClear();

    // The host now says "resume at 5" because it just recorded slide 5.
    act(() => {
      view.rerenderWith("deck-a", deckOf(10), 5);
    });
    act(() => {
      view.rerenderWith("deck-a", deckOf(10), 6);
    });

    // No snap-back, and no phantom navigation reported.
    expect(onNav).not.toHaveBeenCalled();

    // Still paging from where the visitor actually is.
    act(() => {
      fireEvent.keyDown(window, { key: "ArrowRight" });
    });
    expect(onNav).toHaveBeenCalledWith(6, 10);
  });

  it("clamps a resume point past the end of a deck edited shorter", () => {
    const onNav = jest.fn();
    mountAt("deck-a", deckOf(3), 19, onNav);
    // Last real slide, not a crash and not an index nothing can render.
    expect(onNav).toHaveBeenCalledWith(2, 3);
  });

  it("clamps a negative resume point to the start", () => {
    const onNav = jest.fn();
    mountAt("deck-a", deckOf(5), -3, onNav);
    expect(onNav).toHaveBeenCalledWith(0, 5);
  });

  // Deck-to-deck without a remount still lands where the host wants the NEW
  // deck opened — the arrival is reported as the resume point, not a
  // hardcoded 0, or a host would record the wrong position for it.
  it("resumes the incoming deck on a deck switch", () => {
    const onNav = jest.fn();
    const view = mountAt("deck-a", deckOf(10), 4, onNav);
    onNav.mockClear();

    act(() => {
      view.rerenderWith("deck-b", deckOf(8), 3);
    });

    expect(onNav).toHaveBeenCalledWith(3, 8);
    expect(onNav).not.toHaveBeenCalledWith(4, 8);
  });
});
