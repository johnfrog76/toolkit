import { useSyncExternalStore } from "react";
import { PANEL_GRID_MIN_WIDTH_PX } from "./panelHeight";

/** The media query the page grid's two columns start at: the one breakpoint the
 *  CSS and this hook read, from the same constant. */
const WIDE_GRID_QUERY = `(min-width: ${PANEL_GRID_MIN_WIDTH_PX}px)`;

function subscribe(onChange: () => void): () => void {
  const list = window.matchMedia?.(WIDE_GRID_QUERY);
  list?.addEventListener?.("change", onChange);
  return () => list?.removeEventListener?.("change", onChange);
}

function snapshot(): boolean {
  return !!window.matchMedia?.(WIDE_GRID_QUERY).matches;
}

/** Whether the page is wide enough for the grid's two columns. With no
 *  matchMedia it reads as narrow: the order a page was handed. */
export function useWideGrid(): boolean {
  return useSyncExternalStore(subscribe, snapshot, () => false);
}
