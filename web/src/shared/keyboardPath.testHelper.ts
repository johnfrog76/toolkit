import { act, fireEvent } from "@testing-library/react";

/** The tests' keyboard, without a browser: the elements Tab stops on, in document order,
 *  as a browser walks them -- a tab index of 0 or more, not disabled, not inside a hidden or
 *  aria-hidden subtree (Fluent's focus trappers are aria-hidden). */
export function tabStops(root: ParentNode = document): HTMLElement[] {
  return Array.from(
    root.querySelectorAll<HTMLElement>(
      "a[href], button, input, select, textarea, [tabindex], [contenteditable]",
    ),
  ).filter(
    (el) =>
      el.tabIndex >= 0 &&
      !(el as HTMLButtonElement).disabled &&
      !el.closest("[hidden]") &&
      !el.closest('[aria-hidden="true"]'),
  );
}

/** Tab (or Shift+Tab) from the focused element to the next stop, as a browser moves it. */
export function pressTab(shift = false): HTMLElement {
  const stops = tabStops();
  const at = stops.indexOf(document.activeElement as HTMLElement);
  const next = stops[at < 0 ? 0 : (at + (shift ? -1 : 1) + stops.length) % stops.length];
  act(() => next.focus());
  return next;
}

/** A key on the focused element, as a keyboard sends it. */
export function pressKey(key: string): void {
  fireEvent.keyDown(document.activeElement ?? document.body, { key });
}
