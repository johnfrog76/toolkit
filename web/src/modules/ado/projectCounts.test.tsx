import { fireEvent, render, screen, within } from "@testing-library/react";
import type { ReactElement } from "react";
import { MemoryRouter } from "react-router";
import { CardFilterBar } from "./CardFilterBar";
import { FocusFilterBar } from "./FocusFilterBar";
import type { PromptInfo } from "./api.ado";
import { filterPrompts } from "./promptFilters";

// Project's counts, on Focus and on the Board, are CARDS -- the rows a choice would show,
// as every other row's are -- never the configured repositories. Project's All is every
// card, and a project's count is what choosing it shows: the Board's own filter
// (filterPrompts), so the number and the view cannot disagree. Type's chips are counted
// on the Board alone: on Focus a type narrows three panels that count different things,
// so no chip on its Type row carries a number, All included.

const PROJECTS = [{ name: "Alpha" }, { name: "Alpha" }, { name: "Beta" }, { name: "Gamma" }];
const card = (n: number, over: Partial<PromptInfo>): PromptInfo =>
  ({
    file: `${n}-card.md`,
    title: `card ${n}`,
    status: "Active",
    type: "Bug",
    linked: true,
    tracker: "ado",
    ado_url: null,
    ...over,
  }) as PromptInfo;
const ado = (project: string, id: number) =>
  `https://dev.azure.com/org/${encodeURIComponent(project)}/_workitems/edit/${id}`;
const CARDS: PromptInfo[] = [
  card(1, { ado_url: ado("Alpha", 1) }),
  card(2, { ado_url: ado("Alpha", 2), type: "Task" }),
  card(3, { ado_url: ado("Alpha", 3), status: "In Progress" }),
  card(4, { ado_url: ado("Beta", 4), type: "Task" }),
  // No tracker link: it belongs to no project, and no project's filter hides it.
  card(5, { linked: false, tracker: "none" }),
  card(6, { linked: false, tracker: "none", type: "Task" }),
];

jest.mock("../../shell/api", () => ({
  useGetEnvQuery: () => ({
    data: { tracker: "ado", cardTypes: ["Bug", "Task"], config: { projects: PROJECTS } },
  }),
}));
jest.mock("./homeTabs", () => ({ homeTabPlan: () => ({ cards: ["status"] }) }));
jest.mock("./api.ado", () => ({
  useGetStatusQuery: () => ({ data: { count: CARDS.length, prompts: CARDS } }),
  useGetWorkItemsQuery: () => ({ data: undefined }),
  useGetPrsQuery: () => ({ data: undefined }),
}));

const shows = (project: string) =>
  filterPrompts(CARDS, { activeRepo: project, status: "All", text: "" }).length;

const openPanel = () => fireEvent.click(screen.getByRole("button", { name: /^Filters\b/ }));
// Each choice's count, by its words: a radio reads its label, then its count.
const counts = (label: string) => {
  const out: Record<string, string> = {};
  for (const r of within(screen.getByRole("radiogroup", { name: label })).getAllByRole("radio")) {
    const name = r.querySelector("[data-chip-label]")?.textContent ?? "";
    out[name] = (r.textContent ?? "").slice(name.length);
  }
  return out;
};

const BARS: Array<[string, () => ReactElement, Record<string, string>]> = [
  ["Focus", () => <FocusFilterBar value="" onChange={() => {}} />, { All: "", Bug: "", Task: "" }],
  [
    "the Board",
    () => <CardFilterBar value="" onChange={() => {}} sections={["search", "cards", "ado"]} />,
    { All: "6", Bug: "3", Task: "3" },
  ],
];

describe.each(BARS)("Project's counts on %s", (_where, bar, typeCounts) => {
  const mount = () => render(<MemoryRouter>{bar()}</MemoryRouter>);

  it("count cards, and Type's chips carry a count on the Board only", () => {
    mount();
    openPanel();
    const project = counts("Project");
    expect(counts("Type")).toEqual(typeCounts);
    // All is every card; each project once, however many repositories.
    expect(project.All).toBe(String(CARDS.length));
    expect(Object.keys(project)).toEqual(["All", "Alpha", "Beta", "Gamma"]);
    // A project counts what choosing it shows: its own cards, and the cards no project's
    // filter hides (no tracker link).
    expect(project).toEqual({
      All: "6",
      Alpha: String(shows("Alpha")),
      Beta: String(shows("Beta")),
      Gamma: String(shows("Gamma")),
    });
    expect(project).toEqual({ All: "6", Alpha: "5", Beta: "3", Gamma: "2" });
  });
});
