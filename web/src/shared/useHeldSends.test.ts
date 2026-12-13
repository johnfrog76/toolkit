import { act, renderHook } from "@testing-library/react";
import { HOLD_MS, secondsLeft, useHeldSends } from "./useHeldSends";
import type { HeldSend, RestoreReason, SendOptions, SendOutcome } from "./useHeldSends";

// The hold: a write waits HOLD_MS before it is sent, Undo takes the newest back
// and sends nothing, leaving sends what is held (pagehide with keepalive), and a
// refusal puts the item back and hands on its reason.

interface Sent {
  id: string;
  keepalive: boolean;
}

function harness(outcome: (id: string) => SendOutcome = () => ({ ok: true })) {
  const sent: Sent[] = [];
  const restored: string[] = [];
  const item = (id: string): HeldSend => ({
    id,
    label: `#${id}`,
    send: (o: SendOptions) => {
      sent.push({ id, keepalive: o.keepalive });
      return Promise.resolve(outcome(id));
    },
    restore: (why: RestoreReason) => restored.push(why === "undone" ? id : `${id} refused`),
  });
  return { sent, restored, item };
}

async function settle() {
  await act(async () => {
    await Promise.resolve();
  });
}

beforeEach(() => jest.useFakeTimers());
afterEach(() => jest.useRealTimers());

it("holds a write for HOLD_MS, then sends it once", async () => {
  const h = harness();
  const { result } = renderHook(() => useHeldSends<HeldSend>());
  act(() => result.current.hold(h.item("217")));
  expect(result.current.held).toHaveLength(1);
  expect(result.current.isPending("217")).toBe(true);
  act(() => jest.advanceTimersByTime(HOLD_MS - 1));
  expect(h.sent).toEqual([]);
  act(() => jest.advanceTimersByTime(1));
  await settle();
  expect(h.sent).toEqual([{ id: "217", keepalive: false }]);
  expect(result.current.held).toHaveLength(0);
  expect(result.current.lastSent?.item.id).toBe("217");
  expect(result.current.event?.kind).toBe("sent");
  expect(result.current.isPending("217")).toBe(false);
});

it("an undo inside the hold restores the item and sends nothing", async () => {
  const h = harness();
  const { result } = renderHook(() => useHeldSends<HeldSend>());
  act(() => result.current.hold(h.item("217")));
  act(() => jest.advanceTimersByTime(HOLD_MS - 1000));
  let undone: HeldSend | null = null;
  act(() => {
    undone = result.current.undo();
  });
  expect(undone!.id).toBe("217");
  expect(h.restored).toEqual(["217"]);
  expect(result.current.event?.kind).toBe("undone");
  act(() => jest.advanceTimersByTime(HOLD_MS * 2));
  await settle();
  expect(h.sent).toEqual([]);
  // Nothing left to take back.
  let again: HeldSend | null = null;
  act(() => {
    again = result.current.undo();
  });
  expect(again).toBeNull();
});

it("undo takes the newest first", async () => {
  const h = harness();
  const { result } = renderHook(() => useHeldSends<HeldSend>());
  act(() => result.current.hold(h.item("1")));
  act(() => result.current.hold(h.item("2")));
  act(() => result.current.hold(h.item("3")));
  act(() => {
    result.current.undo();
  });
  act(() => {
    result.current.undo();
  });
  expect(h.restored).toEqual(["3", "2"]);
  act(() => jest.advanceTimersByTime(HOLD_MS));
  await settle();
  expect(h.sent.map((s) => s.id)).toEqual(["1"]);
});

it("unmounting sends what is held, at once", async () => {
  const h = harness();
  const { result, unmount } = renderHook(() => useHeldSends<HeldSend>());
  act(() => result.current.hold(h.item("1")));
  act(() => result.current.hold(h.item("2")));
  unmount();
  expect(h.sent).toEqual([
    { id: "1", keepalive: false },
    { id: "2", keepalive: false },
  ]);
  // The timers are gone with them: nothing is sent twice.
  act(() => jest.advanceTimersByTime(HOLD_MS));
  await settle();
  expect(h.sent).toHaveLength(2);
});

it("pagehide sends what is held, with keepalive", async () => {
  const h = harness();
  const { result } = renderHook(() => useHeldSends<HeldSend>());
  act(() => result.current.hold(h.item("217")));
  act(() => {
    window.dispatchEvent(new Event("pagehide"));
  });
  expect(h.sent).toEqual([{ id: "217", keepalive: true }]);
  act(() => jest.advanceTimersByTime(HOLD_MS));
  await settle();
  expect(h.sent).toHaveLength(1);
});

it("the page going hidden sends what is held with keepalive, and pagehide after it sends nothing twice", async () => {
  const h = harness();
  const { result } = renderHook(() => useHeldSends<HeldSend>());
  act(() => result.current.hold(h.item("217")));
  const visibility = jest.spyOn(document, "visibilityState", "get");
  // Visible again is not leaving: nothing goes.
  visibility.mockReturnValue("visible");
  act(() => {
    document.dispatchEvent(new Event("visibilitychange"));
  });
  expect(h.sent).toEqual([]);
  visibility.mockReturnValue("hidden");
  act(() => {
    document.dispatchEvent(new Event("visibilitychange"));
    window.dispatchEvent(new Event("pagehide"));
  });
  visibility.mockRestore();
  expect(h.sent).toEqual([{ id: "217", keepalive: true }]);
  act(() => jest.advanceTimersByTime(HOLD_MS));
  await settle();
  expect(h.sent).toHaveLength(1);
});

it("a refusal after the page has gone is handed to onRefusedAway, not put back", async () => {
  let answer: (o: SendOutcome) => void = () => {};
  const restored: string[] = [];
  const away: string[] = [];
  const refused: string[] = [];
  const { result, unmount } = renderHook(() =>
    useHeldSends<HeldSend>({
      onRefused: (item) => refused.push(item.id),
      onRefusedAway: (item, reason) => away.push(`${item.id}: ${reason}`),
    }),
  );
  act(() =>
    result.current.hold({
      id: "217",
      label: "#217",
      send: () =>
        new Promise<SendOutcome>((resolve) => {
          answer = resolve;
        }),
      restore: () => restored.push("217"),
    }),
  );
  unmount();
  await act(async () => {
    answer({ ok: false, reason: "No such seat." });
    await Promise.resolve();
  });
  expect(away).toEqual(["217: No such seat."]);
  expect(restored).toEqual([]);
  expect(refused).toEqual([]);
});

it("an undo just after the hold ended takes nothing back and is a late event", async () => {
  const h = harness();
  const { result } = renderHook(() => useHeldSends<HeldSend>());
  // Nothing ever held: no event at all.
  act(() => {
    result.current.undo();
  });
  expect(result.current.event).toBeNull();
  act(() => result.current.hold(h.item("217")));
  act(() => jest.advanceTimersByTime(HOLD_MS));
  let undone: HeldSend | null = null;
  act(() => {
    undone = result.current.undo();
  });
  // On its way: too late.
  expect(undone).toBeNull();
  expect(result.current.event).toMatchObject({ kind: "late", item: { id: "217" } });
  await settle();
  act(() => {
    undone = result.current.undo();
  });
  expect(result.current.event).toMatchObject({ kind: "late", item: { id: "217" } });
  expect(h.restored).toEqual([]);
  expect(h.sent).toHaveLength(1);
  // Long after, an undo says nothing new.
  act(() => jest.advanceTimersByTime(HOLD_MS + 1));
  const before = result.current.event;
  act(() => {
    result.current.undo();
  });
  expect(result.current.event).toBe(before);
});

it("a refusal restores the item and surfaces the stated reason", async () => {
  const h = harness(() => ({ ok: false, reason: "No such seat." }));
  const refused: string[] = [];
  const { result } = renderHook(() =>
    useHeldSends<HeldSend>({ onRefused: (item, reason) => refused.push(`${item.id}: ${reason}`) }),
  );
  act(() => result.current.hold(h.item("217")));
  act(() => jest.advanceTimersByTime(HOLD_MS));
  await settle();
  expect(h.restored).toEqual(["217 refused"]);
  expect(refused).toEqual(["217: No such seat."]);
  expect(result.current.event).toMatchObject({ kind: "refused", reason: "No such seat." });
  expect(result.current.lastSent).toBeNull();
});

it("a send that throws is a refusal too", async () => {
  const restored: string[] = [];
  const { result } = renderHook(() => useHeldSends<HeldSend>());
  act(() =>
    result.current.hold({
      id: "9",
      label: "#9",
      send: () => Promise.reject(new Error("The agent did not answer.")),
      restore: () => restored.push("9"),
    }),
  );
  act(() => jest.advanceTimersByTime(HOLD_MS));
  await settle();
  await settle();
  expect(restored).toEqual(["9"]);
  expect(result.current.event).toMatchObject({ reason: "The agent did not answer." });
});

it("the countdown is whole seconds, never below one", () => {
  expect(secondsLeft(5000, 0)).toBe(5);
  expect(secondsLeft(5000, 1)).toBe(5);
  expect(secondsLeft(5000, 1001)).toBe(4);
  expect(secondsLeft(5000, 5000)).toBe(1);
});
