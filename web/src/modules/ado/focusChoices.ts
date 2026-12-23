// Focus's two panel choices, held in the ADDRESS (useUrlFilters), as the Issues'
// are: My Work's state and My Pull Requests' role. Defaults are never written, so
// a bare Focus link -- and arriving from the nav -- opens on Active and Needs you,
// and a changed choice survives a reload and travels with a link. No per-browser
// key. The keys are Focus's own, so they never meet the Issues' parameters
// (focusChoices.test.ts holds that), and a Space switch resets every set in one
// navigation (HOME_URL_AXES, routes.tsx).
import { useUrlFilters } from "../../shared/useUrlFilters";
import type { UrlAxis } from "../../shared/useUrlFilters";
import { ALL_VALUE } from "./axisOptions";
import { NEEDS_YOU, WORK_DEFAULT_STATE } from "./focusWords";
import { PR_ROLE } from "./needsYou";
import { ISSUE_URL_AXES } from "./useIssueChoices";
import { CARD_URL_AXES, SHARED_CARD_URL_AXES } from "../../shell/cardFilters";

/** My Pull Requests' role choices, in the dropdown's order. */
export const PR_ROLE_CHOICES = [NEEDS_YOU.value, PR_ROLE.author, PR_ROLE.reviewer, ALL_VALUE];

export const FOCUS_URL_AXES = [
  // A state is the tracker's word, so any non-empty one is a choice.
  { key: "workState", default: WORK_DEFAULT_STATE },
  { key: "prRole", default: NEEDS_YOU.value, valid: (v) => PR_ROLE_CHOICES.includes(v) },
] as const satisfies readonly UrlAxis[];

/** The Focus bar's choices: the shared card filters (the shell's, in the address --
 *  shell/cardFilters.ts), then Focus's own two. One list, so Clear all is one write. Not
 *  the Board's release, sprint and tag: Focus does not read them, so its Clear all leaves
 *  them for the way back to the Board. */
export const FOCUS_BAR_URL_AXES: readonly UrlAxis[] = [...SHARED_CARD_URL_AXES, ...FOCUS_URL_AXES];

/** Every choice Home's address holds: what a Space switch resets, in one step. */
export const HOME_URL_AXES: readonly UrlAxis[] = [
  ...ISSUE_URL_AXES,
  ...CARD_URL_AXES,
  ...FOCUS_URL_AXES,
];

export type FocusAxis = (typeof FOCUS_URL_AXES)[number]["key"];

/** One Focus choice: its value from the address, and the setter that writes it. */
export function useFocusChoice(key: FocusAxis): [string, (value: string) => void] {
  const url = useUrlFilters(FOCUS_URL_AXES);
  return [url.values[key], (v: string) => url.set(key, v)];
}
