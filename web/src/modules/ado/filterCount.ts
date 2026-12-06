// How many of the filter drawer's choices are in force: the number the page's
// Filters toggle wears. ONE rule, here, so the badge and its test read the same
// thing. A choice counts when it differs from its default -- the "All" of the
// type, link, state and repo rows, an empty search, the Issues tab's open
// issues assigned to anyone -- and only on a row this tab's drawer draws
// (`drawerSections` in homeTabs.ts), so the count never names a filter the
// open drawer would not show. The search counts only where it sits inside the
// drawer (Focus): on a GitHub Space's search-and-filters bar it is on the
// toolbar, showing its own words, and `searchOnToolbar` leaves it out.
import { initialFilters } from "../../shell/filterDefaults";
import { ALL } from "./docFilters";
import { ISSUE_DEFAULTS } from "./issueAxes";
import type { IssueFilterChoice } from "./issueAxes";
import type { DrawerSection } from "./homeTabs";

export interface FilterCountInput {
  sections: DrawerSection[];
  /** The words in the drawer's search box, whichever list it searches. */
  text: string;
  typeFilter: string;
  linkFilter: string;
  stateFilter: string;
  activeRepo: string | null;
  /** The Issues tab's choices in effect. */
  issues?: IssueFilterChoice;
  /** Design's kind row. */
  designKind?: string;
  /** Docs' folder row. */
  docsFolder?: string;
  /** The search sits on a toolbar, not inside the drawer: it shows its own words and is not
   *  counted. Left out, it is counted, as the Focus drawer counts it. */
  searchOnToolbar?: boolean;
}

const ISSUE_AXES = Object.keys(ISSUE_DEFAULTS) as (keyof IssueFilterChoice)[];

export function activeFilterCount(input: FilterCountInput): number {
  const has = (s: DrawerSection) => input.sections.includes(s);
  let n = 0;
  if (has("search") && !input.searchOnToolbar && input.text.trim() !== "") n += 1;
  if (has("cards")) {
    if (input.typeFilter !== initialFilters.typeFilter) n += 1;
    if (input.linkFilter !== initialFilters.linkFilter) n += 1;
    if (input.stateFilter !== initialFilters.stateFilter) n += 1;
  }
  if (has("ado") && input.activeRepo !== initialFilters.activeRepo) n += 1;
  if (has("issues") && input.issues) {
    for (const axis of ISSUE_AXES) if (input.issues[axis] !== ISSUE_DEFAULTS[axis]) n += 1;
  }
  if (has("kind") && (input.designKind ?? ALL) !== ALL) n += 1;
  if (has("folder") && (input.docsFolder ?? ALL) !== ALL) n += 1;
  return n;
}
