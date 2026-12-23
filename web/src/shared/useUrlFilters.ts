// A page's filter choices, held in the ADDRESS and nowhere else: `?state=closed&kind=bug&q=auth`.
// A view survives a refresh and travels with a link, and there is never a second copy that
// can drift from the first. Defaults are never written, so the default view has a clean
// address. On an axis with a `valid` rule, a value in the address that is not a choice is
// ignored -- read as the default -- and dropped the next time the choices are written. An
// axis with no rule (worker, milestone: their choices come from the list itself) keeps any
// value until it is cleared, because a value the list has not loaded yet is not wrong.
//
// History: a change of axis PUSHES, so back and forward step through real filter changes;
// the search box REPLACES the current entry and adds none, so typing never grows the
// history. Whether the panel is open is not a choice and is never here.
import { useCallback, useContext, useLayoutEffect, useMemo, useState } from "react";
// UNSAFE_NavigationContext for its navigator: no public hook gives an identity that is stable
// for the life of one router and differs between two, which the shared last write is keyed on.
// Checked against react-router 8.5.1: <Router> passes the history object it holds in a ref,
// and RouterProvider one navigator memoised on its router.
import {
  UNSAFE_NavigationContext,
  useLocation,
  useNavigationType,
  useSearchParams,
} from "react-router";
import type { Navigator } from "react-router";

/** The search's query parameter. */
export const SEARCH_PARAM = "q";

/** Marks a history entry whose choices were reset from outside the search box (Clear all, a
 *  Space switch), so the box takes the address's words back. */
export const URL_FILTERS_RESET = "urlFiltersReset";

/** One axis as the address holds it. */
export interface UrlAxis {
  key: string;
  default: string;
  /** Whether a value read from the address is a choice. Left out: any non-empty value. */
  valid?: (value: string) => boolean;
}

/** The choices the address holds, one per axis; a missing or invalid value is the default. */
export function readUrlChoices(
  params: URLSearchParams,
  axes: readonly UrlAxis[],
): Record<string, string> {
  const out: Record<string, string> = {};
  for (const a of axes) {
    const raw = params.get(a.key);
    out[a.key] = raw && (a.valid ? a.valid(raw) : true) ? raw : a.default;
  }
  return out;
}

/** The address with these choices: defaults and invalid values left out, the search kept
 *  only while it holds words. Every parameter that is not an axis's is kept as it was. */
export function writeUrlChoices(
  params: URLSearchParams,
  axes: readonly UrlAxis[],
  values: Readonly<Record<string, string>>,
  text: string,
): URLSearchParams {
  const next = new URLSearchParams(params);
  for (const a of axes) {
    const v = values[a.key];
    if (v === undefined || v === a.default || !v || (a.valid && !a.valid(v))) next.delete(a.key);
    else next.set(a.key, v);
  }
  if (text.trim() !== "") next.set(SEARCH_PARAM, text);
  else next.delete(SEARCH_PARAM);
  return next;
}

export interface UrlFilters {
  /** Every axis's value, the default where the address holds none or an invalid one. */
  values: Record<string, string>;
  /** The search text, as the address holds it. */
  text: string;
  /** One axis to a value; pushes a history entry, or with `replace` (an arrow key continuing a run
   *  in a chip group) writes in place of the current one. */
  set: (key: string, value: string, options?: { replace?: boolean }) => void;
  /** The search text; replaces the current entry. */
  setText: (text: string) => void;
  /** Every axis to its default and the search emptied; pushes a history entry. */
  clear: () => void;
  /** The same, in place of the current entry: for a reset nobody chose, a Space switch. */
  reset: () => void;
}

/** The address the next write starts from, and the history entry the page last rendered. */
interface LastWrite {
  live: string;
  rendered: string;
}

/** Where the page is: its history entry's key, and its search. */
interface Rendered {
  entry: string;
  search: string;
}

// One per router, shared by every instance under it, keyed on the router's navigator: the
// router keeps that one object for as long as it is mounted, and a router that goes away
// takes its entry with it.
const lastWrites = new WeakMap<Navigator, LastWrite>();

/** The router's entry, made where the page first renders. */
function lastWriteFor(navigator: Navigator, at: Rendered): LastWrite {
  let entry = lastWrites.get(navigator);
  if (!entry) {
    entry = { live: at.search, rendered: at.entry };
    lastWrites.set(navigator, entry);
  }
  return entry;
}

/** The rendered search, taken back as the next write's start whenever the page moved to
 *  another history entry. The ENTRY decides, not the search: a link to a page whose search is
 *  the one last rendered (none, most often) is still a move, and a write that page never
 *  rendered must not follow it there. */
function syncRendered(navigator: Navigator, at: Rendered): void {
  const entry = lastWriteFor(navigator, at);
  if (entry.rendered === at.entry) return;
  entry.rendered = at.entry;
  entry.live = at.search;
}

/** Where the next write starts. */
function liveAddress(navigator: Navigator, at: Rendered): string {
  return lastWriteFor(navigator, at).live;
}

/** A write, made: the next one starts here. */
function setLiveAddress(navigator: Navigator, at: Rendered, live: string): void {
  lastWriteFor(navigator, at).live = live;
}

/** The axes must be a stable array (a module constant), so the values keep their identity. */
export function useUrlFilters(axes: readonly UrlAxis[]): UrlFilters {
  const [params, setParams] = useSearchParams();
  const key = params.toString();
  // Keyed on the address's text, so a render that did not change it keeps the same object.
  // eslint-disable-next-line react-hooks/exhaustive-deps
  const values = useMemo(() => readUrlChoices(params, axes), [key, axes]);
  const text = params.get(SEARCH_PARAM) ?? "";
  // Every write starts from the address as the LAST WRITE left it, not as the page last
  // rendered it: the router's own `prev` is the rendered address, so two choices made before
  // the page renders again -- a fast second click -- would each start from the same address
  // and the second would undo the first. `live` is updated the moment a write is made, and
  // takes the rendered address back whenever the page moves to another history entry (a write
  // rendered, back, a link -- to another path with the same search included). It is
  // the ROUTER's, not this instance's: a page holds several instances over one address (the
  // shell's card filters, the bar's own, Home's reset), and a write through one followed by a
  // write through another must compose as two writes through one do.
  const { navigator } = useContext(UNSAFE_NavigationContext);
  const entryKey = useLocation().key;
  const at = useMemo(() => ({ entry: entryKey, search: key }), [entryKey, key]);
  useLayoutEffect(() => syncRendered(navigator, at), [navigator, at]);
  const write = useCallback(
    (
      next: (prev: URLSearchParams) => URLSearchParams,
      options?: { replace?: boolean; state?: unknown },
    ) => {
      const params = next(new URLSearchParams(liveAddress(navigator, at)));
      setLiveAddress(navigator, at, params.toString());
      setParams(params, options);
    },
    [navigator, at, setParams],
  );
  const set = useCallback(
    (k: string, v: string, options?: { replace?: boolean }) =>
      write(
        (prev) =>
          writeUrlChoices(
            prev,
            axes,
            { ...readUrlChoices(prev, axes), [k]: v },
            prev.get(SEARCH_PARAM) ?? "",
          ),
        options?.replace ? { replace: true } : undefined,
      ),
    [write, axes],
  );
  const setText = useCallback(
    (t: string) =>
      write((prev) => writeUrlChoices(prev, axes, readUrlChoices(prev, axes), t), {
        replace: true,
      }),
    [write, axes],
  );
  const clear = useCallback(
    () =>
      write((prev) => writeUrlChoices(prev, axes, {}, ""), {
        state: { [URL_FILTERS_RESET]: true },
      }),
    [write, axes],
  );
  // Nothing to reset is no navigation at all, so a page with no choices in its address
  // is left exactly as it was.
  const reset = useCallback(() => {
    const now = new URLSearchParams(liveAddress(navigator, at));
    if (!axes.some((a) => now.has(a.key)) && !now.has(SEARCH_PARAM)) return;
    write((prev) => writeUrlChoices(prev, axes, {}, ""), {
      replace: true,
      state: { [URL_FILTERS_RESET]: true },
    });
  }, [navigator, at, write, axes]);
  return { values, text, set, setText, clear, reset };
}

/**
 * The search box over an address-held search: the box is local state, so typing never
 * waits on the address, and each keystroke writes the address in place (setText
 * replaces). The box takes the address's words back only when something else moved
 * them -- a step back or forward through history, or a reset (URL_FILTERS_RESET) -- so
 * an address that lags behind fast typing never undoes a letter.
 */
export function useSearchInput(
  text: string,
  setText: (text: string) => void,
): [string, (value: string) => void] {
  const [input, setInput] = useState(text);
  const location = useLocation();
  const navigationType = useNavigationType();
  const [seen, setSeen] = useState(location.key);
  if (seen !== location.key) {
    setSeen(location.key);
    const reset = !!(location.state as Record<string, unknown> | null)?.[URL_FILTERS_RESET];
    if ((navigationType === "POP" || reset) && input !== text) setInput(text);
  }
  const change = useCallback(
    (v: string) => {
      setInput(v);
      setText(v);
    },
    [setText],
  );
  return [input, change];
}
