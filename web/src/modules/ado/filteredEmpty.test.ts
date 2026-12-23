import {
  filteredEmptyDetail,
  filteredEmptyMessage,
  filteredEmptyTitle,
  filtersHiding,
  inForce,
  NBSP,
} from "./filteredEmpty";
import type { FilterInForce, NamedFilter } from "./filteredEmpty";
import { FOCUS_AXIS_LABEL } from "./focusFilterAxes";

// The words a Focus panel's filtered empty state says, one row per combination of
// filters in force: the title, and the line under it over five hidden rows. The first row
// is the search alone, as every panel said it before; the line turns plural only once the
// title names more than one filter.
const TYPE: NamedFilter = { label: FOCUS_AXIS_LABEL.type, value: "Bug" };
const PROJECT: NamedFilter = { label: FOCUS_AXIS_LABEL.project, value: "Web" };
const STATE: NamedFilter = { label: FOCUS_AXIS_LABEL.workState, value: "Resolved" };
// A named pair as the title holds it: its spaces never break a line.
const held = (pair: string) => pair.replace(/ /g, NBSP);
const ONE = "5 hidden by the filter.";
const MANY = "5 hidden by the filters.";

const TABLE: { search: string; named: NamedFilter[]; title: string; detail: string }[] = [
  { search: "login", named: [], title: 'No work items matching "login"', detail: ONE },
  {
    search: "login",
    named: [STATE],
    title: `No work items matching "login" with ${held('Work state "Resolved"')}`,
    detail: ONE,
  },
  {
    search: "login",
    named: [TYPE, STATE],
    title: `No work items matching "login" with ${held('Type "Bug"')} and ${held('Work state "Resolved"')}`,
    detail: MANY,
  },
  {
    search: "login",
    named: [TYPE, PROJECT, STATE],
    title: `No work items matching "login" with ${held('Type "Bug"')}, ${held('Project "Web"')} and ${held('Work state "Resolved"')}`,
    detail: MANY,
  },
  {
    search: "",
    named: [STATE],
    title: `No work items with ${held('Work state "Resolved"')}`,
    detail: ONE,
  },
  {
    search: "",
    named: [TYPE, STATE],
    title: `No work items with ${held('Type "Bug"')} and ${held('Work state "Resolved"')}`,
    detail: MANY,
  },
  {
    search: "",
    named: [TYPE, PROJECT, STATE],
    title: `No work items with ${held('Type "Bug"')}, ${held('Project "Web"')} and ${held('Work state "Resolved"')}`,
    detail: MANY,
  },
  { search: "", named: [], title: "No work items match the filters", detail: ONE },
  // The search is the reader's own text: its spaces stay as typed.
  {
    search: "log in",
    named: [STATE],
    title: `No work items matching "log in" with ${held('Work state "Resolved"')}`,
    detail: ONE,
  },
];

describe("the filtered empty state, by the filters in force", () => {
  it.each(TABLE)("$title / $detail", ({ search, named, title, detail }) => {
    expect(filteredEmptyTitle("work items", search, named)).toBe(title);
    expect(filteredEmptyDetail(5, named.length)).toBe(detail);
  });

  it.each(TABLE.filter((r) => r.named.length > 0))(
    "each named pair holds no plain space: $title",
    ({ search, named }) => {
      const title = filteredEmptyTitle("work items", search, named);
      for (const f of named) {
        const pair = `${f.label}${NBSP}"${f.value}"`.replace(/ /g, NBSP);
        expect(title).toContain(pair);
        expect(pair).not.toContain(" ");
      }
    },
  );

  it("a pair of several words, label and value, is held whole", () => {
    const title = filteredEmptyTitle("cards", "", [
      { label: FOCUS_AXIS_LABEL.link, value: "Linked" },
      { label: FOCUS_AXIS_LABEL.lane, value: "Code Review" },
    ]);
    expect(title).toBe(
      `No cards with Tracker${NBSP}link${NBSP}"Linked" and Card${NBSP}lane${NBSP}"Code${NBSP}Review"`,
    );
    const pairs = title.slice("No cards with ".length).split(" and ");
    expect(pairs).toHaveLength(2);
    for (const pair of pairs) expect(pair).not.toMatch(/ /);
  });

  it("with no count of filters given, the line is the singular it always was", () => {
    expect(filteredEmptyDetail(5)).toBe(ONE);
  });
});

// Which filters are named: each that hides a row the search shows.
interface Row {
  title: string;
  type: string;
  state: string;
}
const ROWS: Row[] = [
  { title: "login fails", type: "Bug", state: "Active" },
  { title: "login page", type: "Task", state: "Resolved" },
  { title: "sign out", type: "Bug", state: "Resolved" },
];
const matches = (search: string) => (r: Row) => r.title.includes(search);
const typeIs = (v: string): FilterInForce<Row> => ({
  label: FOCUS_AXIS_LABEL.type,
  value: v,
  keeps: (r) => r.type === v,
});
const stateIs = (v: string): FilterInForce<Row> => ({
  label: FOCUS_AXIS_LABEL.workState,
  value: v,
  keeps: (r) => r.state === v,
});

const NAMED: { case: string; search: string; filters: FilterInForce<Row>[]; named: string[] }[] = [
  {
    case: "a search that matches nothing names nothing else",
    search: "xyz",
    filters: [stateIs("Resolved")],
    named: [],
  },
  {
    case: "a state hiding a match is named",
    search: "login fails",
    filters: [stateIs("Resolved")],
    named: ["Work state"],
  },
  {
    case: "a filter that hides no match is not named",
    search: "login fails",
    filters: [typeIs("Bug"), stateIs("Resolved")],
    named: ["Work state"],
  },
  {
    case: "both, when each hides a match",
    search: "login",
    filters: [typeIs("Task"), stateIs("Active")],
    named: ["Type", "Work state"],
  },
  {
    case: "with no search, every row counts",
    search: "",
    filters: [typeIs("Epic"), stateIs("Resolved")],
    named: ["Type", "Work state"],
  },
];

describe("the filters named", () => {
  it.each(NAMED)("$case", ({ search, filters, named }) => {
    expect(filtersHiding(ROWS, matches(search), filters).map((f) => f.label)).toEqual(named);
  });
});

describe("a panel's filtered empty message", () => {
  it("names the search and each filter hiding a row, over the count of every row", () => {
    expect(
      filteredEmptyMessage({
        noun: "work items",
        search: "login",
        rows: ROWS,
        matchesSearch: matches("login"),
        filters: inForce<Row>(typeIs("Bug"), false, null, stateIs("Resolved")),
      }),
    ).toEqual({
      title: `No work items matching "login" with ${held('Type "Bug"')} and ${held('Work state "Resolved"')}`,
      detail: "3 hidden by the filters.",
    });
  });

  it("with no search, the search rule is not asked", () => {
    expect(
      filteredEmptyMessage({
        noun: "cards",
        search: "",
        rows: ROWS,
        matchesSearch: () => false,
        filters: [stateIs("Done")],
      }).title,
    ).toBe(`No cards with ${held('Work state "Done"')}`);
  });
});
