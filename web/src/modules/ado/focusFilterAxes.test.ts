import { activeChips } from "../../shared/filterAxes";
import type { PromptInfo, PRInfo, WorkItemInfo } from "./api.ado";
import {
  FOCUS_AXIS,
  boardPlanAxes,
  focusFilterAxes,
  workStateValues,
  type FocusAxesInput,
} from "./focusFilterAxes";

// The Focus tab's axes as the frame takes them: data, in the panel's order, each with its
// default and a count per choice. The frame draws them (shared/FilterBar.test.tsx).
const card = (status: string, type = "Bug"): PromptInfo =>
  ({ status, type, linked: true }) as unknown as PromptInfo;
const item = (state: string): WorkItemInfo => ({ state }) as unknown as WorkItemInfo;
const pr = (p: Partial<PRInfo>): PRInfo => ({ role: "Author", ...p }) as unknown as PRInfo;

const input = (over: Partial<FocusAxesInput> = {}): FocusAxesInput => ({
  cards: [card("Active"), card("In Progress", "Task"), card("Active")],
  cardTypes: ["Bug", "Task"],
  projects: [{ name: "Alpha" }, { name: "Alpha" }, { name: "Beta" }],
  workItems: [item("Active"), item("New"), item("Closed"), item("Active")],
  prs: [
    pr({ role: "Reviewer", my_vote: 0 }), // needs you
    pr({
      role: "Author",
      reviewers: [{ name: "r", unique_name: "r", vote: -5, has_declined: false }],
    }), // needs you
    pr({ role: "Author", reviewers: [] }),
  ],
  hasWork: true,
  hasPrs: true,
  typeFilter: "All",
  linkFilter: "All",
  laneFilter: "All",
  workState: "Active",
  // An Azure DevOps Space's board: no Backlog lane (filterLanesFor).
  lanes: ["Active", "In Progress", "Code Review"],
  laneLabel: (s) => s,
  countTypes: false,
  ...over,
});

const keys = (i = input()) => focusFilterAxes(i).map((a) => a.key);
const axis = (key: string, i = input()) => focusFilterAxes(i).find((a) => a.key === key)!;

describe("the Focus tab's axes", () => {
  it("come in order: Type, Project, Card lane, Work state, PR role", () => {
    expect(keys()).toEqual([
      FOCUS_AXIS.type,
      FOCUS_AXIS.project,
      FOCUS_AXIS.lane,
      FOCUS_AXIS.workState,
      FOCUS_AXIS.prRole,
    ]);
    expect(focusFilterAxes(input()).map((a) => a.label)).toEqual([
      "Type",
      "Project",
      "Card lane",
      "Work state",
      "PR role",
    ]);
  });

  it("hold an axis only for a panel the tab holds", () => {
    expect(keys(input({ hasWork: false, hasPrs: false }))).not.toEqual(
      expect.arrayContaining([FOCUS_AXIS.workState]),
    );
    expect(keys(input({ hasPrs: false }))).not.toContain(FOCUS_AXIS.prRole);
  });

  it("open on their defaults: no chip, and Active and Needs you are the selected choices", () => {
    expect(activeChips(focusFilterAxes(input()), {})).toEqual([]);
    expect(axis(FOCUS_AXIS.workState).default).toBe("Active");
    expect(axis(FOCUS_AXIS.prRole).default).toBe("NeedsYou");
    for (const k of [FOCUS_AXIS.type, FOCUS_AXIS.project, FOCUS_AXIS.lane])
      expect(axis(k).default).toBe("All");
  });

  it("chip only a choice off its default", () => {
    const chips = activeChips(focusFilterAxes(input()), {
      workState: "Active",
      prRole: "All",
      lane: "In Progress",
    });
    expect(chips.map((c) => c.label)).toEqual(["In Progress", "All roles"]);
  });

  it("Work state: Active, then the other states, then All states, counted", () => {
    const a = axis(FOCUS_AXIS.workState);
    expect(a.choices.map((c) => c.label)).toEqual(["Active", "Closed", "New", "All states"]);
    expect(a.choices.map((c) => a.count!(c.value))).toEqual([2, 1, 1, 4]);
    // Active leads even when nothing is in it.
    expect(workStateValues([item("New")])).toEqual(["Active", "New", "All"]);
  });

  it("PR role: Needs you, Author, Reviewer, All roles, counted", () => {
    const a = axis(FOCUS_AXIS.prRole);
    expect(a.choices.map((c) => c.label)).toEqual(["Needs you", "Author", "Reviewer", "All roles"]);
    expect(a.choices.map((c) => a.count!(c.value))).toEqual([2, 2, 1, 3]);
  });

  it("Work state: a state in force that no item carries is still offered, before All states", () => {
    const a = axis(FOCUS_AXIS.workState, input({ workState: "Resolved" }));
    expect(a.choices.map((c) => c.value)).toEqual(["Active", "Closed", "New", "Resolved", "All"]);
    expect(a.count!("Resolved")).toBe(0);
    expect(activeChips([a], { workState: "Resolved" }).map((c) => c.label)).toEqual(["Resolved"]);
    // Before the list loads, the address's state is still a choice.
    expect(workStateValues([], "Closed")).toEqual(["Active", "Closed", "All"]);
    expect(workStateValues([], "All")).toEqual(["Active", "All"]);
  });

  it("Card lane: a lane in force that no card is in is still offered, even with no cards", () => {
    const a = axis(FOCUS_AXIS.lane, input({ laneFilter: "Code Review" }));
    expect(a.choices.map((c) => c.value)).toEqual(["All", "Active", "In Progress", "Code Review"]);
    expect(a.count!("Code Review")).toBe(0);
    const none = axis(FOCUS_AXIS.lane, input({ cards: [], laneFilter: "Active" }));
    expect(none.choices.map((c) => c.value)).toEqual([
      "All",
      "Active",
      "In Progress",
      "Code Review",
    ]);
    const gone = axis(FOCUS_AXIS.lane, input({ cards: [], laneFilter: "Bogus" }));
    expect(gone.choices.map((c) => c.value)).toEqual([
      "All",
      "Active",
      "In Progress",
      "Code Review",
      "Bogus",
    ]);
    expect(keys(input({ cards: [] }))).not.toContain(FOCUS_AXIS.lane);
  });

  it("Card lane: every lane the board draws, in its order, named by the Space, counted", () => {
    const a = axis(FOCUS_AXIS.lane, input({ laneLabel: (s) => `lane ${s}` }));
    expect(a.choices.map((c) => c.value)).toEqual(["All", "Active", "In Progress", "Code Review"]);
    expect(a.choices[1].label).toBe("lane Active");
    expect(a.choices.map((c) => a.count!(c.value))).toEqual([3, 2, 1, 0]);
  });

  it("Card lane: a GitHub board's Backlog comes first, offered at zero", () => {
    const lanes = ["Backlog", "Active", "In Progress", "Code Review"];
    const a = axis(FOCUS_AXIS.lane, input({ lanes }));
    expect(a.choices.map((c) => c.value)).toEqual(["All", ...lanes]);
    expect(a.count!("Backlog")).toBe(0);
  });

  it("Card lane: a lane a card is in that the board does not draw follows the board's", () => {
    const a = axis(FOCUS_AXIS.lane, input({ cards: [card("Blocked"), card("Active")] }));
    expect(a.choices.map((c) => c.value)).toEqual([
      "All",
      "Active",
      "In Progress",
      "Code Review",
      "Blocked",
    ]);
    expect(a.count!("Blocked")).toBe(1);
  });

  it("Card lane: an Azure DevOps board counts a Backlog-state card in Active, where it is drawn", () => {
    const cards = [card("Backlog"), card("Active")];
    const a = axis(FOCUS_AXIS.lane, input({ cards, tracker: "ado" }));
    expect(a.choices.map((c) => c.value)).toEqual(["All", "Active", "In Progress", "Code Review"]);
    expect(a.count!("Active")).toBe(2);
  });

  it("Project: each configured project once, counted from the cards its filter keeps", () => {
    const linked = (project: string) =>
      ({
        ...card("Active"),
        tracker: "ado",
        ado_url: `https://dev.azure.com/org/${project}/_workitems/edit/1`,
      }) as PromptInfo;
    const cards = [linked("Alpha"), linked("Alpha"), linked("Beta"), card("Active")];
    const a = axis(FOCUS_AXIS.project, input({ cards }));
    expect(a.choices.map((c) => c.label)).toEqual(["All", "Alpha", "Beta"]);
    // All is every card; a card with no link is kept under every project, as the filter keeps it.
    expect(a.choices.map((c) => a.count!(c.value))).toEqual([4, 3, 2]);
  });

  it("Type: no chip carries a count on Focus, All included; the Board's are counted", () => {
    expect(axis(FOCUS_AXIS.type).count).toBeUndefined();
    const board = axis(FOCUS_AXIS.type, input({ countTypes: true }));
    expect(board.choices.map((c) => board.count!(c.value))).toEqual([3, 2, 1]);
    // Only the Type row: the others keep their counts on Focus.
    for (const k of [FOCUS_AXIS.project, FOCUS_AXIS.lane, FOCUS_AXIS.workState, FOCUS_AXIS.prRole])
      expect(axis(k).count).toBeDefined();
  });

  it("Project: a project whose name another starts with counts only its own cards", () => {
    const linked = (project: string) =>
      ({
        ...card("Active"),
        tracker: "ado",
        ado_url: `https://dev.azure.com/org/${project}/_workitems/edit/1`,
      }) as PromptInfo;
    const cards = [linked("App"), linked("AppX"), linked("AppX"), linked("Acme%20Project")];
    const a = axis(
      FOCUS_AXIS.project,
      input({ cards, projects: [{ name: "App" }, { name: "AppX" }, { name: "Acme Project" }] }),
    );
    expect(a.choices.map((c) => a.count!(c.value))).toEqual([4, 1, 2, 1]);
  });

  it("a choice with nothing in it counts zero, which the frame dims", () => {
    const a = axis(FOCUS_AXIS.prRole, input({ prs: [pr({ role: "Author", reviewers: [] })] }));
    expect(a.count!("NeedsYou")).toBe(0);
    expect(a.count!("Reviewer")).toBe(0);
  });
});

// The Board's own rows list their choices in the order a person reads them: a number by
// its value, not its first digit, and a word whatever its case.
describe("the Board's release, sprint and tag choices", () => {
  const planned = (sprint: string, milestone: string, tags: string[]): PromptInfo =>
    ({ status: "Active", sprint, milestone, tags }) as unknown as PromptInfo;
  const choicesOf = (label: string) =>
    boardPlanAxes([
      planned("Sprint 10", "M10", ["UI"]),
      planned("Sprint 9", "M2", ["api"]),
      planned("Sprint 11", "M3", ["Beta"]),
    ])
      .find((a) => a.label === label)
      ?.choices.map((c) => c.value);

  it.each([
    ["Sprint", ["All", "Sprint 9", "Sprint 10", "Sprint 11"]],
    ["Release", ["All", "M2", "M3", "M10"]],
    ["Tag", ["All", "api", "Beta", "UI"]],
  ])("%s reads in natural order", (label, expected) => {
    expect(choicesOf(label)).toEqual(expected);
  });
});
