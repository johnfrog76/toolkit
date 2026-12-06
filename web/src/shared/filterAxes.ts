// The search-and-filters frame's rules, pure, so each is pinned by a table without a
// render. A page passes its filters as AXES -- data, not markup -- and the frame works
// out everything else from them: the radio groups in the panel, the active chips on
// the toolbar, and the count on the Filters button. Nothing here is stored: the chips
// and the count are derived from the choices every time.

/** One choice on an axis: the value the page filters by, and the words on its chip. */
export interface FilterChoice {
  value: string;
  label: string;
}

/** One axis of a page's filters: a radio group in the panel, one chip on the toolbar
 *  while it is off its default. */
export interface FilterAxis {
  /** The axis's name, and its query parameter in the address. */
  key: string;
  /** The panel's muted group label, and the radio group's name. */
  label: string;
  choices: FilterChoice[];
  /** The choice before anyone chooses. Never counted, never a chip, never in the address. */
  default: string;
  /** How many rows a choice would show. Left out where a count would mislead (an axis the
   *  agent answers, where only the answer to the one asked is held): no count is drawn. */
  count?: (value: string) => number;
}

/** A chip on the toolbar: one axis off its default, named by its value. */
export interface ActiveChip {
  key: string;
  value: string;
  label: string;
}

/** What the Filters button says, and what it is called on a tab with nothing to filter. */
export const FILTERS_LABEL = "Filters";
/** Read after the count, for a screen reader only: "Filters 2 active". */
export const FILTERS_ACTIVE = "active";
/** The disabled button's tooltip, on a tab with nothing to filter. */
export const NO_FILTERS = "No filters on this tab";

/** The value an axis is at: what was chosen, or its default. */
export function axisValue(axis: FilterAxis, values: Readonly<Record<string, string>>): string {
  return values[axis.key] ?? axis.default;
}

/** One chip per axis off its default, in the axes' order, named by the choice's own words
 *  (a value no choice carries is named by itself). */
export function activeChips(
  axes: readonly FilterAxis[],
  values: Readonly<Record<string, string>>,
): ActiveChip[] {
  const out: ActiveChip[] = [];
  for (const axis of axes) {
    const value = axisValue(axis, values);
    if (value === axis.default) continue;
    const label = axis.choices.find((c) => c.value === value)?.label ?? value;
    out.push({ key: axis.key, value, label });
  }
  return out;
}

/** The count on the Filters button: each axis off its default, and the search when it
 *  holds words -- the same rule as the Focus drawer's count (filterCount.ts). */
export function filtersInForce(
  axes: readonly FilterAxis[],
  values: Readonly<Record<string, string>>,
  text: string,
): number {
  return activeChips(axes, values).length + (text.trim() !== "" ? 1 : 0);
}

/** The list header's count: "11 of 154" while the list is narrowed, else the number alone.
 *  `total` is what the agent's query returned; `shown` is what the browser kept of it. */
export function narrowedCount(shown: number, total: number, narrowed: boolean): number | string {
  return narrowed ? `${shown} of ${total}` : shown;
}
