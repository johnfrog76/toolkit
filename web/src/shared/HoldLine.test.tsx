import { act, fireEvent, render, renderHook, screen } from "@testing-library/react";
import { FluentProvider, webLightTheme } from "@fluentui/react-components";
import { HoldLine, holdLineText, undoKeys } from "./HoldLine";
import { HOLD_MS, useHeldSends } from "./useHeldSends";
import type { HeldSend, HeldSends, SendOutcome } from "./useHeldSends";

// The pending pill a held write is said on: the newest and its countdown, how many
// more, drawn only while something is held; a refusal in the error form with
// Dismiss; and Undo, always drawn, enabled only while something is held. The live
// region speaks at the hold's start and at its end, never every second.

const item = (id: string, outcome: SendOutcome = { ok: true }): HeldSend => ({
  id,
  label: `#${id} → Somewhere`,
  send: () => Promise.resolve(outcome),
  restore: () => {},
});

const idleFocus = jest.fn();

function Line({ holds }: { holds: HeldSends<HeldSend> }) {
  return (
    <FluentProvider theme={webLightTheme}>
      <HoldLine
        holds={holds}
        onUndo={() => holds.undo()}
        spoken={(c) => `${c.id} to somewhere`}
        undone={(c) => `Undone. ${c.id} is back.`}
        undoTip="Undo the last one"
        goneTip={(c) => `${c.id} has gone.`}
        refused={(c, reason) => `${c.id} not sent: ${reason}`}
        late={(c) => `Too late: ${c.id} has gone.`}
        focusAfterDismiss={idleFocus}
      />
    </FluentProvider>
  );
}

function setup() {
  const hook = renderHook(() => useHeldSends<HeldSend>());
  const view = render(<Line holds={hook.result.current} />);
  const redraw = () => view.rerender(<Line holds={hook.result.current} />);
  return { hook, redraw };
}

const visible = () => screen.queryByTestId("hold-line-pill")?.textContent ?? "";
const spoken = () =>
  screen.getByTestId("hold-line").querySelector('[role="status"]')?.textContent?.trim() ?? "";

beforeEach(() => {
  jest.useFakeTimers();
  idleFocus.mockClear();
});
afterEach(() => jest.useRealTimers());

it("Undo is drawn before the first hold, disabled but focusable, and no pill", () => {
  setup();
  const undo = screen.getByRole("button", { name: "Undo" });
  expect(undo.getAttribute("aria-disabled")).toBe("true");
  expect(screen.queryByTestId("hold-line-pill")).toBeNull();
});

it("counts down the newest, says how many more, and speaks only at the start", () => {
  const { hook, redraw } = setup();
  act(() => hook.result.current.hold(item("1")));
  act(() => hook.result.current.hold(item("2")));
  redraw();
  expect(visible()).toBe("#2 → Somewhere · sends in 5s · 1 more held");
  expect(spoken()).toBe(`2 to somewhere, sends in 5 seconds. Undo with ${undoKeys().spoken}.`);
  act(() => jest.advanceTimersByTime(2100));
  redraw();
  expect(visible()).toBe("#2 → Somewhere · sends in 3s · 1 more held");
  // Not announced again as the seconds pass.
  expect(spoken()).toBe(`2 to somewhere, sends in 5 seconds. Undo with ${undoKeys().spoken}.`);
  const undo = screen.getByRole("button", { name: "Undo" });
  expect(undo.getAttribute("aria-disabled")).toBeNull();
  expect(undo.getAttribute("aria-keyshortcuts")).toBe(undoKeys().aria);
});

it("after a send: the pill goes, Sent is heard, Undo is disabled but focusable", async () => {
  const { hook, redraw } = setup();
  act(() => hook.result.current.hold(item("1")));
  await act(async () => {
    jest.advanceTimersByTime(HOLD_MS);
  });
  await act(async () => {
    await Promise.resolve();
  });
  redraw();
  expect(screen.queryByTestId("hold-line-pill")).toBeNull();
  expect(spoken()).toBe("Sent.");
  const undo = screen.getByRole("button", { name: "Undo" });
  expect(undo.getAttribute("aria-disabled")).toBe("true");
});

it("an undo is spoken in the page's words", () => {
  const { hook, redraw } = setup();
  act(() => hook.result.current.hold(item("1")));
  redraw();
  fireEvent.click(screen.getByRole("button", { name: "Undo" }));
  redraw();
  expect(spoken()).toBe("Undone. 1 is back.");
  expect(visible()).toBe("");
});

it("a refusal is said on the line in the error tone, once, until Dismiss", async () => {
  const { hook, redraw } = setup();
  act(() => hook.result.current.hold(item("1", { ok: false, reason: "No." })));
  await act(async () => {
    jest.advanceTimersByTime(HOLD_MS);
  });
  await act(async () => {
    await Promise.resolve();
  });
  redraw();
  expect(screen.getByTestId("hold-line-refused").textContent).toBe("1 not sent: No.");
  expect(spoken()).toBe("1 not sent: No.");
  fireEvent.click(screen.getByRole("button", { name: "Dismiss" }));
  expect(screen.queryByTestId("hold-line-refused")).toBeNull();
  // Nothing else is held, so Undo has nothing to take back: the page says where the focus goes.
  expect(idleFocus).toHaveBeenCalledTimes(1);
});

it("Dismiss hands the focus to Undo while something else is held", async () => {
  const { hook, redraw } = setup();
  act(() => hook.result.current.hold(item("1", { ok: false, reason: "No." })));
  await act(async () => {
    jest.advanceTimersByTime(HOLD_MS - 1000);
  });
  act(() => hook.result.current.hold(item("2")));
  await act(async () => {
    jest.advanceTimersByTime(1000);
  });
  await act(async () => {
    await Promise.resolve();
  });
  redraw();
  expect(screen.getByTestId("hold-line-refused").textContent).toBe("1 not sent: No.");
  fireEvent.click(screen.getByRole("button", { name: "Dismiss" }));
  expect(document.activeElement).toBe(screen.getByRole("button", { name: "Undo" }));
  expect(idleFocus).not.toHaveBeenCalled();
});

it("an undo a moment too late is told so, in the page's words", async () => {
  const { hook, redraw } = setup();
  act(() => hook.result.current.hold(item("1")));
  await act(async () => {
    jest.advanceTimersByTime(HOLD_MS);
  });
  await act(async () => {
    await Promise.resolve();
  });
  let undone: HeldSend | null = null;
  act(() => {
    undone = hook.result.current.undo();
  });
  redraw();
  expect(undone).toBeNull();
  expect(spoken()).toBe("Too late: 1 has gone.");
});

it("the pill's words, from the state alone", () => {
  expect(holdLineText({ held: [], now: 0 })).toBe("");
  expect(holdLineText({ held: [{ item: item("4"), until: 5000 }], now: 1500 })).toBe(
    "#4 → Somewhere · sends in 4s",
  );
});

it("the undo key is Command on a Mac and Ctrl elsewhere", () => {
  expect(undoKeys(true)).toEqual({ cap: "⌘Z", spoken: "Command Z", aria: "Meta+Z" });
  expect(undoKeys(false)).toEqual({ cap: "Ctrl+Z", spoken: "Ctrl Z", aria: "Control+Z" });
});

describe("the strip form: the Backlog's", () => {
  function Strip({ holds }: { holds: HeldSends<HeldSend> }) {
    return (
      <FluentProvider theme={webLightTheme}>
        <HoldLine
          variant="strip"
          holds={holds}
          onUndo={() => holds.undo()}
          countdown={(s) => `saves in ${s}s`}
          spoken={(c) => c.label}
          heldSpoken={(c, s) => `${c.label} Saves in ${s} seconds.`}
          sent={(c) => `${c.label} Saved.`}
          saving={(c) => `${c.label} · Saving…`}
          undone={() => "Undone. Nothing was written."}
          undoTip="Put it back"
          goneTip={(c) => `${c.id} is saved.`}
          refused={(c, reason) => `${c.id} not moved: ${reason}`}
          late={(c) => `Too late: ${c.id} is saved.`}
          focusAfterDismiss={idleFocus}
        />
      </FluentProvider>
    );
  }
  function setupStrip() {
    const hook = renderHook(() => useHeldSends<HeldSend>());
    const view = render(<Strip holds={hook.result.current} />);
    const redraw = () => view.rerender(<Strip holds={hook.result.current} />);
    return { hook, redraw };
  }
  const live = () => document.querySelector('[role="status"]')?.textContent?.trim() ?? "";

  it("draws nothing before the first hold but its live region, so it takes no room", () => {
    setupStrip();
    expect(screen.queryByRole("button", { name: "Undo" })).toBeNull();
    expect(document.querySelector('[data-variant="strip"]')).toBeNull();
    expect(document.querySelector('[role="status"]')).toBeTruthy();
  });

  it("holds Undo inside the strip, with no undo key, and its own countdown words", () => {
    const { hook, redraw } = setupStrip();
    const region = document.querySelector('[role="status"]');
    act(() => hook.result.current.hold(item("1")));
    redraw();
    const strip = document.querySelector('[data-variant="strip"]')!;
    const undo = screen.getByRole("button", { name: "Undo" });
    expect(strip.contains(undo)).toBe(true);
    expect(undo.getAttribute("aria-keyshortcuts")).toBeNull();
    expect(visible()).toBe("#1 → Somewhere · saves in 5s");
    expect(live()).toBe("#1 → Somewhere Saves in 5 seconds.");
    // The live region is the one that was there before the hold: it is heard.
    expect(document.querySelector('[role="status"]')).toBe(region);
  });

  it("keeps its last words after the hold: saving, then saved; or undone", async () => {
    const { hook, redraw } = setupStrip();
    let answer!: (o: SendOutcome) => void;
    const slow: HeldSend = {
      ...item("2"),
      send: () => new Promise<SendOutcome>((r) => (answer = r)),
    };
    act(() => hook.result.current.hold(slow));
    await act(async () => {
      jest.advanceTimersByTime(HOLD_MS);
    });
    redraw();
    expect(visible()).toBe("#2 → Somewhere · Saving…");
    await act(async () => answer({ ok: true }));
    redraw();
    expect(visible()).toBe("#2 → Somewhere Saved.");
    expect(live()).toBe("#2 → Somewhere Saved.");
    act(() => hook.result.current.hold(item("3")));
    redraw();
    fireEvent.click(screen.getByRole("button", { name: "Undo" }));
    redraw();
    expect(visible()).toBe("Undone. Nothing was written.");
  });

  it("the header form is unchanged: Undo after the pill, with its key", () => {
    const { hook, redraw } = setup();
    act(() => hook.result.current.hold(item("1")));
    redraw();
    expect(document.querySelector('[data-variant="strip"]')).toBeNull();
    expect(screen.getByRole("button", { name: "Undo" }).getAttribute("aria-keyshortcuts")).toBe(
      undoKeys().aria,
    );
    expect(visible()).toBe("#1 → Somewhere · sends in 5s");
  });
});
