import { useCallback, useEffect, useMemo, useRef, useState } from "react";

// A write that waits before it goes, with an Undo: the undo-send of a mail
// client. A page hands `hold()` an item -- what the write says, how to send
// it, how to put the page back -- and the item waits HOLD_MS before its
// `send()` runs. Until then `undo()` takes the newest held item back, calls its
// `restore()`, and nothing is sent. A verb with no reverse can then be offered
// at speed, because a misdrop is taken back before it leaves.
//
// Leaving sends what is held, so nothing is lost: on unmount (a route change,
// where the page's script keeps running) every held item is sent at once, and
// on `pagehide` (a tab closed or reloaded) or `visibilitychange` to hidden (a
// tablet's browser may discard a background tab without a pagehide) the same,
// with `keepalive: true` passed to `send()`, because a normal request is
// cancelled when the page goes away and a keepalive one is not. The item
// decides how it honours it. An item leaves the queue as its send starts, so
// both events firing send it once.
//
// A send that is refused puts the page back -- `restore("refused")` -- and
// hands the stated reason to `onRefused`, for the page to say where it says
// refusals. One refused after the page has gone has no page to put back: it
// goes to `onRefusedAway` instead, for something that outlives the page.
// Undo pressed a moment too late -- the newest item already on its way or
// just sent -- is a `late` event, so the page can say so. The hook has no
// markup of its own (HoldLine draws the line and its Undo).

/** How long a held write waits before it is sent. */
export const HOLD_MS = 5000;
/** How often the countdown is redrawn while something is held. */
const TICK_MS = 250;

/** Why an item is put back. */
export type RestoreReason = "undone" | "refused";

/** What a send answered: done, or refused with the sentence that says why. */
export type SendOutcome = { ok: true } | { ok: false; reason: string };

export interface SendOptions {
  /** The page is going away: the request must outlive it (`fetch` keepalive). */
  keepalive: boolean;
}

/** One held write. */
export interface HeldSend {
  /** What the write is about: one held at a time per id is the page's rule. */
  id: string;
  /** The line's words for it, before the countdown. */
  label: string;
  send: (options: SendOptions) => Promise<SendOutcome>;
  /** Put the page back as it was before the write was held: after an undo the
   *  person asked for it, after a refusal they may be busy with something else. */
  restore: (why: RestoreReason) => void;
}

/** A held item and the moment it is sent. */
export interface Held<T extends HeldSend> {
  item: T;
  until: number;
}

/** The last thing that happened to a held item: what a live region says. */
export type HoldEvent<T extends HeldSend> =
  | { kind: "held"; item: T; seq: number }
  | { kind: "sent"; item: T; seq: number }
  | {
      kind: "undone";
      item: T;
      /** How many are still held or on their way once this one was taken back: an
       *  older write may still be sent, so "nothing was written" is true only at 0. */
      pending: number;
      seq: number;
    }
  | { kind: "refused"; item: T; reason: string; seq: number }
  | { kind: "late"; item: T; seq: number };

export interface HeldSendsOptions<T extends HeldSend> {
  onSent?: (item: T) => void;
  onRefused?: (item: T, reason: string) => void;
  /** A send refused after the page unmounted: nothing on the page can say it. */
  onRefusedAway?: (item: T, reason: string) => void;
}

export interface HeldSends<T extends HeldSend> {
  /** Held, oldest first: the newest is last. */
  held: readonly Held<T>[];
  /** Sent and not yet answered. */
  sending: readonly T[];
  /** The last item whose send was done, and when. */
  lastSent: { item: T; at: number } | null;
  event: HoldEvent<T> | null;
  /** Whether anything has been held since the page mounted. */
  everHeld: boolean;
  /** The clock the countdown reads, redrawn while something is held. */
  now: number;
  hold: (item: T) => void;
  /** Take the newest held item back and restore it; null when nothing is held
   *  (and a `late` event when the newest has just gone). */
  undo: () => T | null;
  /** Send everything held, now. */
  flush: (options?: SendOptions) => void;
  /** Is this id held or on its way? */
  isPending: (id: string) => boolean;
}

/** The whole seconds left on a hold, as a countdown says them: never below 1. */
export function secondsLeft(until: number, now: number): number {
  return Math.max(1, Math.ceil((until - now) / 1000));
}

export function useHeldSends<T extends HeldSend>(options: HeldSendsOptions<T> = {}): HeldSends<T> {
  // The queue lives in refs, so an unmount, a pagehide or a timer reads it as
  // it is now; the state beside each is what the page draws.
  const heldRef = useRef<Held<T>[]>([]);
  const timers = useRef(new Map<Held<T>, ReturnType<typeof setTimeout>>());
  const sendingRef = useRef<T[]>([]);
  const seq = useRef(0);
  // The newest send that was done, for an undo pressed a moment too late.
  const lastSentRef = useRef<{ item: T; at: number } | null>(null);
  // False once the page has unmounted: a refusal then has no page to put back.
  const mounted = useRef(true);
  const [held, setHeld] = useState<readonly Held<T>[]>([]);
  const [sending, setSending] = useState<readonly T[]>([]);
  const [lastSent, setLastSent] = useState<{ item: T; at: number } | null>(null);
  const [event, setEvent] = useState<HoldEvent<T> | null>(null);
  const [everHeld, setEverHeld] = useState(false);
  const [now, setNow] = useState(() => Date.now());
  const optionsRef = useRef(options);
  useEffect(() => {
    optionsRef.current = options;
  });

  const publish = useCallback(() => {
    setHeld([...heldRef.current]);
    setSending([...sendingRef.current]);
  }, []);

  const sendOne = useCallback(
    (entry: Held<T>, sendOptions: SendOptions) => {
      const timer = timers.current.get(entry);
      if (timer !== undefined) clearTimeout(timer);
      timers.current.delete(entry);
      heldRef.current = heldRef.current.filter((h) => h !== entry);
      const { item } = entry;
      sendingRef.current = [...sendingRef.current, item];
      publish();
      const settle = (outcome: SendOutcome) => {
        sendingRef.current = sendingRef.current.filter((s) => s !== item);
        publish();
        if (outcome.ok) {
          lastSentRef.current = { item, at: Date.now() };
          setLastSent(lastSentRef.current);
          setEvent({ kind: "sent", item, seq: ++seq.current });
          optionsRef.current.onSent?.(item);
        } else if (!mounted.current) {
          optionsRef.current.onRefusedAway?.(item, outcome.reason);
        } else {
          item.restore("refused");
          setEvent({ kind: "refused", item, reason: outcome.reason, seq: ++seq.current });
          optionsRef.current.onRefused?.(item, outcome.reason);
        }
      };
      let pending: Promise<SendOutcome>;
      try {
        pending = item.send(sendOptions);
      } catch (e) {
        pending = Promise.reject(e);
      }
      void pending.then(settle, (e: unknown) =>
        settle({ ok: false, reason: e instanceof Error ? e.message : String(e) }),
      );
    },
    [publish],
  );

  const hold = useCallback(
    (item: T) => {
      const entry: Held<T> = { item, until: Date.now() + HOLD_MS };
      heldRef.current = [...heldRef.current, entry];
      timers.current.set(
        entry,
        setTimeout(() => sendOne(entry, { keepalive: false }), HOLD_MS),
      );
      setNow(Date.now());
      setEverHeld(true);
      setEvent({ kind: "held", item, seq: ++seq.current });
      publish();
    },
    [publish, sendOne],
  );

  const undo = useCallback((): T | null => {
    const entry = heldRef.current[heldRef.current.length - 1];
    if (!entry) {
      // Nothing held: if the newest has only just gone, the undo was too late, and is said so.
      const onItsWay = sendingRef.current[sendingRef.current.length - 1];
      const recent = lastSentRef.current;
      const late =
        onItsWay ?? (recent && Date.now() - recent.at <= HOLD_MS ? recent.item : undefined);
      if (late) setEvent({ kind: "late", item: late, seq: ++seq.current });
      return null;
    }
    const timer = timers.current.get(entry);
    if (timer !== undefined) clearTimeout(timer);
    timers.current.delete(entry);
    heldRef.current = heldRef.current.slice(0, -1);
    publish();
    const { item } = entry;
    item.restore("undone");
    const pending = heldRef.current.length + sendingRef.current.length;
    setEvent({ kind: "undone", item, pending, seq: ++seq.current });
    return item;
  }, [publish]);

  const flush = useCallback(
    (sendOptions: SendOptions = { keepalive: false }) => {
      // Oldest first, the order they were dropped in.
      for (const entry of [...heldRef.current]) sendOne(entry, sendOptions);
    },
    [sendOne],
  );

  const isPending = useCallback(
    (id: string) =>
      heldRef.current.some((h) => h.item.id === id) || sendingRef.current.some((s) => s.id === id),
    [],
  );

  // The countdown's clock, running only while something is held.
  const holding = held.length > 0;
  useEffect(() => {
    if (!holding) return;
    const tick = setInterval(() => setNow(Date.now()), TICK_MS);
    return () => clearInterval(tick);
  }, [holding]);

  // Leaving sends what is held: the tab going away with keepalive, the page
  // unmounting with a plain request (the app's script is still running).
  useEffect(() => {
    mounted.current = true;
    const onPageHide = () => flush({ keepalive: true });
    const onVisibility = () => {
      if (document.visibilityState === "hidden") flush({ keepalive: true });
    };
    window.addEventListener("pagehide", onPageHide);
    document.addEventListener("visibilitychange", onVisibility);
    return () => {
      window.removeEventListener("pagehide", onPageHide);
      document.removeEventListener("visibilitychange", onVisibility);
      mounted.current = false;
      flush({ keepalive: false });
    };
  }, [flush]);

  return useMemo(
    () => ({ held, sending, lastSent, event, everHeld, now, hold, undo, flush, isPending }),
    [held, sending, lastSent, event, everHeld, now, hold, undo, flush, isPending],
  );
}
