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
