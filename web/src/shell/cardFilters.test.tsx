import { act, renderHook } from "@testing-library/react";
import type { ReactNode } from "react";
import { MemoryRouter, useLocation } from "react-router";
import {
  CARD_URL_AXES,
  cardChoicesOf,
  cardFilterProjects,
  cardFiltersInAddress,
  cardFiltersOf,
  useCardFilters,
} from "./cardFilters";
import { initialFilters } from "./filterDefaults";

// The shell's card filters are the ADDRESS's on every Space, once /env has answered,
// so a choice survives a reload; the store's defaults until then.

// What the Space can name: its configured types and projects, and its cards.
const SOURCES = {
  cardTypes: ["Bug", "Task"],
  projects: [{ name: "web" }, { name: "api" }],
  cards: [
    { status: "Active", type: "Bug", sprint: "Sprint 9", milestone: "M2", tags: ["UI"] },
    { status: "Waiting on design", type: "Spike", sprint: "--", tags: ["all"] },
    { status: "Active", type: null, sprint: "(not linked)" },
  ],
};

const stored = {
  typeFilter: "Task",
  linkFilter: "Custom",
  stateFilter: "In Progress",
  activeRepo: "api",
};

function setup(path: string, env: { tracker?: string } | undefined) {
  const setters = {
    setTypeFilter: jest.fn(),
    setLinkFilter: jest.fn(),
    setStateFilter: jest.fn(),
    setActiveRepo: jest.fn(),
  };
  const wrapper = ({ children }: { children: ReactNode }) => (
    <MemoryRouter initialEntries={[path]}>{children}</MemoryRouter>
  );
  const r = renderHook(
    () => ({ filters: useCardFilters(env, stored, setters, SOURCES), where: useLocation() }),
    { wrapper },
  );
  return {
    ...r,
    setters,
    where: () => r.result.current.where.pathname + r.result.current.where.search,
  };
}

describe("the card filters' home", () => {
  it.each<[{ tracker?: string } | undefined, boolean]>([
    [{ tracker: "ado" }, true],
    [{ tracker: "none" }, true],
    [{}, true],
    [{ tracker: "github" }, true],
    // Until /env answers nothing is read from the address.
    [undefined, false],
  ])("%j: in the address is %s", (env, want) => {
    expect(cardFiltersInAddress(env)).toBe(want);
  });

  it.each<[string, Parameters<typeof cardFilterProjects>[0], string[]]>([
    ["ado", { tracker: "ado", config: { projects: [{ name: "web" }] } }, ["web"]],
    ["local", { tracker: "none", config: { projects: [{ name: "web" }] } }, ["web"]],
    // Project matches a card's ADO link: no axis, and nothing it can name, on GitHub.
    ["github", { tracker: "github", config: { projects: [{ name: "web" }] } }, []],
    ["before /env", undefined, []],
  ])("the Project axis can name, on %s: %j", (_n, env, want) => {
    expect(cardFilterProjects(env).map((p) => p.name)).toEqual(want);
  });

  it("a bare address is the store's defaults", () => {
    const values = Object.fromEntries(CARD_URL_AXES.map((a) => [a.key, a.default]));
    expect(cardFiltersOf(values)).toEqual({
      typeFilter: initialFilters.typeFilter,
      linkFilter: initialFilters.linkFilter,
      stateFilter: initialFilters.stateFilter,
      activeRepo: initialFilters.activeRepo,
    });
  });
});

// One row per axis and value: a value the Space can name is kept, anything else reads as
// All, so an address that names nothing never hides a card.
describe("cardChoicesOf: what the Space cannot name reads as All", () => {
  it.each<[string, string, string]>([
    ["type", "Bug", "Bug"],
    ["type", "Spike", "Spike"], // a type only a card names
    ["type", "Untyped", "Untyped"],
    ["type", "Bogus", "All"],
    ["type", "", "All"],
    ["link", "Linked", "Linked"],
    ["link", "Bogus", "All"],
    ["link", "", "All"],
    ["project", "web", "web"],
    ["project", "Nope", "All"],
    ["project", "", "All"],
    ["lane", "Code Review", "Code Review"], // the shared vocabulary, no card in it
    ["lane", "Waiting on design", "Waiting on design"], // a lane only a card is in
    ["lane", "Bogus", "All"],
    ["lane", "", "All"],
    // The Board's own three: a value a card carries, and nothing else.
    ["release", "M2", "M2"],
    ["release", "M9", "All"],
    ["release", "", "All"],
    ["sprint", "Sprint 9", "Sprint 9"],
    ["sprint", "--", "All"], // what a card with no sprint reads as
    ["sprint", "(not linked)", "All"],
    ["sprint", "Sprint 10", "All"],
    ["tag", "UI", "UI"],
    ["tag", "ui", "UI"], // ignoring case, read as the card's spelling
    ["tag", "all", "all"], // a tag spelled like All is still a tag
    ["tag", "All", "All"],
    ["tag", "nope", "All"],
    ["tag", "", "All"],
  ])("%s=%j reads as %j", (key, value, want) => {
    expect(cardChoicesOf({ [key]: value }, SOURCES)[key as "type"]).toBe(want);
  });

  // A lane is one the Space's Board draws a card in (laneFor): an Azure DevOps Board draws a
  // Backlog-state card in Active, so `?lane=Backlog` names nothing there.
  it.each<[string | undefined, string, string]>([
    ["github", "Backlog", "Backlog"],
    [undefined, "Backlog", "Backlog"],
    ["ado", "Backlog", "All"],
    ["ado", "Active", "Active"],
  ])("on tracker %j, lane=%j reads as %j", (tracker, value, want) => {
    expect(cardChoicesOf({ lane: value }, { ...SOURCES, tracker }).lane).toBe(want);
  });

  it("on a Space that declares no projects, any project reads as All", () => {
    expect(cardChoicesOf({ project: "web" }, { ...SOURCES, projects: [] }).project).toBe("All");
    expect(cardChoicesOf({ project: "web" }, {}).project).toBe("All");
  });
});

describe("useCardFilters", () => {
  it("on Azure DevOps reads every value from the address -- a reload opens on it", () => {
    const { result } = setup("/board?type=Bug&link=Linked&lane=Active&project=web", {
      tracker: "ado",
    });
    expect(result.current.filters).toMatchObject({
      typeFilter: "Bug",
      linkFilter: "Linked",
      stateFilter: "Active",
      activeRepo: "web",
    });
  });

  it("on Azure DevOps a bare address is the defaults, not the store's values", () => {
    const { result } = setup("/board", { tracker: "ado" });
    expect(result.current.filters).toMatchObject({
      typeFilter: "All",
      linkFilter: "All",
      stateFilter: "All",
      activeRepo: null,
    });
  });

  it("a value the Space cannot name reads as All on every axis", () => {
    const { result } = setup("/board?type=Bogus&link=Maybe&lane=Bogus&project=Nope", {
      tracker: "ado",
    });
    expect(result.current.filters).toMatchObject({
      typeFilter: "All",
      linkFilter: "All",
      stateFilter: "All",
      activeRepo: null,
    });
  });

  // The shell's value is built from these setters, so a setter that changed with every
  // address change would rebuild it -- and every card -- on each keystroke of a search.
  it("the setters keep their identity while the address changes", () => {
    const { result } = setup("/board", { tracker: "ado" });
    const before = result.current.filters;
    act(() => before.setTypeFilter("Bug"));
    act(() => before.setStateFilter("Active"));
    const after = result.current.filters;
    expect(after.typeFilter).toBe("Bug");
    expect(after.stateFilter).toBe("Active");
    expect(after.setTypeFilter).toBe(before.setTypeFilter);
    expect(after.setLinkFilter).toBe(before.setLinkFilter);
    expect(after.setStateFilter).toBe(before.setStateFilter);
    expect(after.setActiveRepo).toBe(before.setActiveRepo);
  });

  it("on Azure DevOps the setters write the address, and a default is never written", () => {
    const { result, setters, where } = setup("/board", { tracker: "ado" });
    act(() => result.current.filters.setTypeFilter("Bug"));
    expect(where()).toBe("/board?type=Bug");
    act(() => result.current.filters.setActiveRepo("web"));
    expect(where()).toBe("/board?type=Bug&project=web");
    act(() => result.current.filters.setActiveRepo(null));
    act(() => result.current.filters.setTypeFilter("All"));
    expect(where()).toBe("/board");
    expect(setters.setTypeFilter).not.toHaveBeenCalled();
    expect(setters.setActiveRepo).not.toHaveBeenCalled();
  });

  it("on GitHub reads them from the address too -- a reload opens on them", () => {
    const { result, setters, where } = setup("/board?type=Bug&lane=Active", { tracker: "github" });
    expect(result.current.filters).toMatchObject({
      typeFilter: "Bug",
      linkFilter: "All",
      stateFilter: "Active",
    });
    act(() => result.current.filters.setLinkFilter("Custom"));
    expect(where()).toBe("/board?type=Bug&lane=Active&link=Custom");
    expect(setters.setLinkFilter).not.toHaveBeenCalled();
  });
});
