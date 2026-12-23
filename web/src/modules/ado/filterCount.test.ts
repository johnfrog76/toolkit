import { activeFilterCount } from "./filterCount";
import type { FilterCountInput } from "./filterCount";
import { ISSUE_DEFAULTS } from "./issueAxes";
import type { DrawerSection } from "./homeTabs";

// The number the page's Filters toggle wears, as a table: one row per input the
// rule tells apart. A choice counts only when it is off its default, and only
// on a row this tab's drawer draws.

const FOCUS: DrawerSection[] = ["search", "cards", "ado"];
const ISSUES: DrawerSection[] = ["search", "issues"];
const DESIGN: DrawerSection[] = ["search", "kind"];
const DOCS: DrawerSection[] = ["search", "folder"];

const base: FilterCountInput = {
  sections: FOCUS,
  text: "",
  typeFilter: "All",
  linkFilter: "All",
  stateFilter: "All",
  activeRepo: null,
};

const rows: [string, Partial<FilterCountInput>, number][] = [
  ["nothing chosen", {}, 0],
  ["search words", { text: "recipe" }, 1],
  ["spaces alone are not a search", { text: "   " }, 0],
  ["a type", { typeFilter: "Bug" }, 1],
  ["a link choice", { linkFilter: "Custom" }, 1],
  ["a state", { stateFilter: "InProgress" }, 1],
  ["a repo", { activeRepo: "RecipeApp" }, 1],
  [
    "all five card choices",
    {
      text: "x",
      typeFilter: "Bug",
      linkFilter: "Linked",
      stateFilter: "Active",
      activeRepo: "R",
    },
    5,
  ],
  [
    "card choices on a tab whose drawer draws none of their rows",
    { sections: [], text: "x", typeFilter: "Bug", activeRepo: "R" },
    0,
  ],
  ["a repo on a tab with only the repo row", { sections: ["search", "ado"], activeRepo: "R" }, 1],
  ["a type on a tab with only the repo row", { sections: ["search", "ado"], typeFilter: "Bug" }, 0],
  ["the Issues defaults", { sections: ISSUES, issues: ISSUE_DEFAULTS }, 0],
  [
    "the Issues: closed, mine, sev1",
    {
      sections: ISSUES,
      issues: { ...ISSUE_DEFAULTS, state: "closed", assignee: "me", sev: "sev1" },
    },
    3,
  ],
  [
    "the Issues: every axis and a search",
    {
      sections: ISSUES,
      text: "pin",
      issues: {
        state: "all",
        assignee: "me",
        worker: "opus",
        kind: "bug",
        sev: "sev2",
        milestone: "M1",
      },
    },
    7,
  ],
  [
    "the card rows are not counted on the Issues",
    { sections: ISSUES, issues: ISSUE_DEFAULTS, typeFilter: "Bug", activeRepo: "R" },
    0,
  ],
  ["Design's kind", { sections: DESIGN, designKind: "spec" }, 1],
  ["Design's kind at all", { sections: DESIGN, designKind: "all" }, 0],
  ["Docs' folder", { sections: DOCS, docsFolder: "hub", text: "cards" }, 2],
  ["Docs' folder off Docs", { docsFolder: "hub" }, 0],
  // On a GitHub Space's search-and-filters bar the search is on the toolbar, showing its
  // own words: it is not counted, and n is the choices off their default.
  ["the bar: search words alone", { searchOnToolbar: true, text: "recipe" }, 0],
  [
    "the bar: the Issues, every axis and a search",
    {
      sections: ISSUES,
      searchOnToolbar: true,
      text: "pin",
      issues: {
        state: "all",
        assignee: "me",
        worker: "opus",
        kind: "bug",
        sev: "sev2",
        milestone: "M1",
      },
    },
    6,
  ],
  [
    "the bar: Board's type and a search",
    { sections: ["search", "cards"], searchOnToolbar: true, typeFilter: "Bug", text: "x" },
    1,
  ],
  [
    "the bar: Docs' folder and a search",
    { sections: DOCS, searchOnToolbar: true, docsFolder: "hub", text: "cards" },
    1,
  ],
  ["the drawer still counts its search", { searchOnToolbar: false, text: "recipe" }, 1],
];

describe("activeFilterCount", () => {
  it.each(rows)("%s", (_name, over, expected) => {
    expect(activeFilterCount({ ...base, ...over })).toBe(expected);
  });
});
