import { fireEvent, render, screen, within } from "@testing-library/react";
import { MemoryRouter, useLocation, useNavigate } from "react-router";
import { PageFilterBar } from "./PageFilterBar";
import type { DrawerSection } from "./homeTabs";
import type { PromptInfo, WorkItemInfo } from "./api.ado";
import { activeFilterCount } from "./filterCount";
import { activeChips } from "../../shared/filterAxes";
import { issueFilterAxes } from "./issueFilterAxes";
import { ISSUE_DEFAULTS } from "./issueAxes";
import type { IssueFilterChoice } from "./issueAxes";
import { initialFilters } from "../../shell/filterDefaults";
import { CARD_SEARCH_HINT } from "./axisOptions";

// The GitHub Space's bar: Issues gets the whole design, its choices in the address; the
// Board its card filters as axes, in the address too; Design and Docs keep their one row
// in the panel's slot.

const ITEM = (id: number, over: Partial<WorkItemInfo> = {}): WorkItemInfo => ({
  id,
  title: `issue ${id}`,
  type: "Bug",
  state: "open",
  project: "toolkit",
  sprint: "",
  updated: "",
  url: "",
  labels: [],
  ...over,
});
const ITEMS: WorkItemInfo[] = [
  ITEM(1, { labels: ["bug", "p2"], worker: "opus", sprint: "M1" }),
  ITEM(2, { type: "Feature", labels: ["enhancement"], worker: "sonnet" }),
  ITEM(3, { type: "Issue" }),
];

const queryArgs: unknown[] = [];
const fetching = { now: false };
// /env's triageSeverities: absent is an older agent, which reads as the shipped names.
const env: { triageSeverities?: string[] } = {};
let prompts: PromptInfo[] = [];
jest.mock("../../shell/api", () => ({
  // A GitHub Space may declare projects (its repository list); the Board offers no Project
  // axis for them all the same.
  useGetEnvQuery: () => ({
    data: {
      tracker: "github",
      cardTypes: [],
      config: { projects: [{ name: "web" }] },
      ...env,
    },
  }),
}));
jest.mock("./api.ado", () => ({
  useGetWorkItemsQuery: (arg: unknown) => {
    queryArgs.push(arg);
    return { data: { count: ITEMS.length, items: ITEMS }, isFetching: fetching.now };
  },
  useGetStatusQuery: () => ({ data: { count: prompts.length, prompts } }),
  useGetDesignQuery: () => ({ data: undefined }),
  useGetDocsQuery: () => ({ data: undefined }),
}));

// Where the address is, and back and forward, as a person would press them.
function Where() {
  const loc = useLocation();
  const navigate = useNavigate();
  return (
    <>
      <output data-testid="where">{loc.search}</output>
      <button type="button" onClick={() => navigate(-1)}>
        history back
      </button>
      <button type="button" onClick={() => navigate(1)}>
        history forward
      </button>
    </>
  );
}
const whereNow = () => screen.getByTestId("where").textContent;

function mount(
  path: string,
  sections: DrawerSection[] = ["search", "issues"],
  filter = "",
  onChange: (v: string) => void = () => {},
) {
  return render(
    <MemoryRouter initialEntries={[path]}>
      <PageFilterBar value={filter} onChange={onChange} sections={sections} />
      <Where />
    </MemoryRouter>,
  );
}

const filtersButton = () => screen.getByRole("button", { name: /^Filters\b/ });
const chipGroup = () => screen.queryByRole("toolbar", { name: "Filters in force" });
const chips = () =>
  chipGroup()
    ? within(chipGroup()!)
        .getAllByRole("button")
        .map((b) => b.textContent)
    : [];
const open = () => fireEvent.click(filtersButton());
const radio = (group: string, name: string) =>
  within(screen.getByRole("radiogroup", { name: group })).getByRole("radio", {
    name: new RegExp(`^${name}\\s*\\d*$`),
  });

beforeEach(() => {
  fetching.now = false;
  queryArgs.length = 0;
  env.triageSeverities = undefined;
  prompts = [];
  window.localStorage.clear();
});

// Severity names are the ceremony's list (/env's triageSeverities); an older agent sends
// none and the shipped names stand.
describe("the Issues bar's severity names", () => {
  // The choices the group offers, in order: each name found as a radio, and no other.
  const offers = (names: string[]) => {
    const group = within(screen.getByRole("radiogroup", { name: "Priority" }));
    expect(group.getAllByRole("radio")).toHaveLength(names.length + 1);
    const found = ["any priority", ...names].map((n) => radio("Priority", n));
    const all = group.getAllByRole("radio");
    expect(found).toEqual(all);
  };

  it.each<[string, string[] | undefined]>([
    ["the shipped ceremony", ["p1", "p2", "p3", "p4"]],
    ["an older agent", undefined],
  ])("%s: any priority, p1, p2, p3, p4, and the default is any priority", (_name, sent) => {
    env.triageSeverities = sent;
    mount("/backlog");
    open();
    offers(["p1", "p2", "p3", "p4"]);
    expect(radio("Priority", "any priority").getAttribute("aria-checked")).toBe("true");
  });

  it("a ceremony naming crit to low offers them and takes ?sev=crit", () => {
    env.triageSeverities = ["crit", "high", "med", "low"];
    mount("/backlog?sev=crit");
    expect(chips()).toEqual(["crit"]);
    open();
    offers(["crit", "high", "med", "low"]);
    expect(radio("Priority", "crit").getAttribute("aria-checked")).toBe("true");
    fireEvent.click(radio("Priority", "med"));
    expect(whereNow()).toBe("?sev=med");
  });

  // The address does not keep a severity that is not a choice: once /env is read it is
  // written back to the default in place, so the next click's address has no sev.
  it("?sev=bogus on the shipped list is dropped from the address, and the next click leaves it out", () => {
    env.triageSeverities = ["p1", "p2", "p3", "p4"];
    mount("/backlog?sev=bogus");
    expect(whereNow()).toBe("");
    open();
    fireEvent.click(radio("Type", "bug"));
    expect(whereNow()).toBe("?kind=bug");
  });

  it("a custom list keeps ?sev=crit in the address through the next click", () => {
    env.triageSeverities = ["crit", "high", "med", "low"];
    mount("/backlog?sev=crit");
    expect(whereNow()).toBe("?sev=crit");
    open();
    fireEvent.click(radio("Type", "bug"));
    expect(whereNow()).toBe("?sev=crit&kind=bug");
  });

  it("?sev=p1 on a list naming crit to low is removed from the address", () => {
    env.triageSeverities = ["crit", "high", "med", "low"];
    mount("/backlog?sev=p1");
    expect(whereNow()).toBe("");
  });

  it("a name the list does not carry reads as any priority, on either list", () => {
    env.triageSeverities = ["crit", "high"];
    mount("/backlog?sev=p1");
    expect(chips()).toEqual([]);
    open();
    expect(radio("Priority", "any priority").getAttribute("aria-checked")).toBe("true");
  });
});

describe("the Issues bar", () => {
  it("leads with the search, and the panel's groups are in the design's order", () => {
    mount("/backlog");
    expect(screen.getByRole("searchbox").getAttribute("placeholder")).toBe(
      "Issue number, title or label",
    );
    open();
    const groups = screen
      .getAllByRole("radiogroup")
      .map((g) => document.getElementById(g.getAttribute("aria-labelledby")!)?.textContent);
    expect(groups).toEqual(["Status", "Assignee", "Model", "Type", "Priority", "Milestone"]);
  });

  it("draws its chips and its count from the address", () => {
    mount("/backlog?kind=bug&sev=p2");
    expect(chips()).toEqual(["bug", "p2"]);
    expect(screen.getByRole("button", { name: "Filters 2 active" })).toBeTruthy();
    expect(screen.getByRole("button", { name: "Clear all" })).toBeTruthy();
  });

  // A value in the address that is not a choice is ignored: the default, no chip, no count.
  it.each([
    ["state=bogus", "Status", "open"],
    ["assignee=you", "Assignee", "assigned to all"],
    ["kind=BUG", "Type", "any kind"],
    ["sev=sev9", "Priority", "any priority"],
    ["worker=ghost", "Model", "all"],
    ["milestone=Nowhere", "Milestone", "any milestone"],
    ["state=", "Status", "open"],
  ])("?%s reads as the default", (search, group, checked) => {
    mount(`/backlog?${search}`);
    expect(chips()).toEqual([]);
    expect(filtersButton().textContent).toBe("Filters");
    open();
    expect(radio(group, checked).getAttribute("aria-checked")).toBe("true");
  });

  it("a radio writes its axis to the address, and a default is never written", () => {
    mount("/backlog");
    open();
    fireEvent.click(radio("Type", "feat"));
    expect(whereNow()).toBe("?kind=feat");
    fireEvent.click(radio("Status", "closed"));
    expect(whereNow()).toBe("?kind=feat&state=closed");
    fireEvent.click(radio("Type", "any kind"));
    expect(whereNow()).toBe("?state=closed");
  });

  it("× takes one axis out of the address", () => {
    mount("/backlog?kind=bug&sev=p2&state=closed");
    fireEvent.click(within(chipGroup()!).getByRole("button", { name: /^p2/ }));
    expect(whereNow()).toBe("?kind=bug&state=closed");
    expect(chips()).toEqual(["closed", "bug"]);
  });

  it("Clear all empties the address and the search box", () => {
    mount("/backlog?kind=bug&q=auth");
    expect((screen.getByRole("searchbox") as HTMLInputElement).value).toBe("auth");
    fireEvent.click(screen.getByRole("button", { name: "Clear all" }));
    expect(whereNow()).toBe("");
    expect((screen.getByRole("searchbox") as HTMLInputElement).value).toBe("");
    expect(chipGroup()).toBeNull();
  });

  it("typing writes q in place, so back steps over the words to the last real change", () => {
    mount("/backlog");
    open();
    fireEvent.click(radio("Type", "bug"));
    const box = screen.getByRole("searchbox");
    for (const v of ["a", "au", "auth"]) fireEvent.change(box, { target: { value: v } });
    expect(whereNow()).toBe("?kind=bug&q=auth");
    // The search is on the toolbar, showing its own words: it is not counted.
    expect(screen.getByRole("button", { name: "Filters 1 active" })).toBeTruthy();
    // Back steps through the filter change, not the letters, and the box follows.
    fireEvent.click(screen.getByRole("button", { name: "history back" }));
    expect(whereNow()).toBe("");
    expect((box as HTMLInputElement).value).toBe("");
    fireEvent.click(screen.getByRole("button", { name: "history forward" }));
    expect(whereNow()).toBe("?kind=bug&q=auth");
    expect((box as HTMLInputElement).value).toBe("auth");
  });

  // The address is the one source: a state or assignee change while the list is still
  // fetching changes the query's argument, whether made by a radio, a chip's × or Clear all.
  it("while the list is fetching, status and assignee still change, × included", () => {
    fetching.now = true;
    mount("/backlog?state=closed&assignee=me");
    fireEvent.click(within(chipGroup()!).getByRole("button", { name: /^closed/ }));
    expect(whereNow()).toBe("?assignee=me");
    open();
    fireEvent.click(radio("Assignee", "assigned to all"));
    expect(whereNow()).toBe("");
    expect(queryArgs[queryArgs.length - 1]).toEqual({ all: true, state: "open" });
  });

  it("whether the panel is open is never in the address", () => {
    mount("/backlog?kind=bug");
    open();
    expect(whereNow()).toBe("?kind=bug");
  });

  it("a remembered per-browser choice is ignored", () => {
    window.localStorage.setItem("ado.issues.kind", "bug");
    mount("/backlog");
    expect(chips()).toEqual([]);
    expect(whereNow()).toBe("");
  });

  it("asks the agent with one stable object: only state and assignee change it", () => {
    mount("/backlog");
    open();
    const first = queryArgs[queryArgs.length - 1];
    expect(first).toEqual({ all: true, state: "open" });
    fireEvent.click(radio("Type", "bug"));
    fireEvent.click(radio("Priority", "p2"));
    fireEvent.change(screen.getByRole("searchbox"), { target: { value: "x" } });
    expect(queryArgs[queryArgs.length - 1]).toBe(first);
    fireEvent.click(radio("Status", "closed"));
    const second = queryArgs[queryArgs.length - 1];
    expect(second).not.toBe(first);
    expect(second).toEqual({ all: true, state: "closed" });
    fireEvent.click(radio("Assignee", "me"));
    expect(queryArgs[queryArgs.length - 1]).toEqual({ all: false, state: "closed" });
  });

  it("dims a choice that would show nothing, and it can still be chosen", () => {
    mount("/backlog");
    open();
    const p1 = radio("Priority", "p1");
    expect(p1.hasAttribute("data-zero")).toBe(true);
    fireEvent.click(p1);
    expect(whereNow()).toBe("?sev=p1");
  });
});

// The count on Filters is the one rule (filterCount.ts), with the search left out because
// it sits on the toolbar: n is the choices off their default, one per chip, on every shape.
describe("the Issues count: activeFilterCount on the bar is one per chip", () => {
  const axes = issueFilterAxes(ITEMS, ["opus", "sonnet"], ["M1"]);
  it.each<[string, Partial<IssueFilterChoice>, string]>([
    ["defaults", {}, ""],
    ["state", { state: "closed" }, ""],
    ["assignee", { assignee: "me" }, ""],
    [
      "everything",
      { state: "all", assignee: "me", worker: "opus", kind: "bug", sev: "p2", milestone: "M1" },
      "x",
    ],
    ["search only", {}, "auth"],
  ])("%s", (_n, over, text) => {
    const choice = { ...ISSUE_DEFAULTS, ...over };
    const rule = activeFilterCount({
      sections: ["search", "issues"],
      text,
      typeFilter: initialFilters.typeFilter,
      linkFilter: initialFilters.linkFilter,
      stateFilter: initialFilters.stateFilter,
      activeRepo: initialFilters.activeRepo,
      issues: choice,
      searchOnToolbar: true,
    });
    expect(activeChips(axes, choice).length).toBe(rule);
  });
});

describe("the Board: the card filters as axes, in the address", () => {
  const card = (file: string, status = "Active", over: Partial<PromptInfo> = {}): PromptInfo => ({
    file,
    id: null,
    type: null,
    name: file,
    linked: false,
    billable: true,
    title: file,
    sprint: "--",
    progress: "--",
    checked: 0,
    total: 0,
    modified: "",
    ado_url: null,
    pr_url: null,
    status,
    ...over,
  });
  const LINKED = card("Task4-b.prompt.md", "In Progress", { type: "Task", linked: true });
  const CUSTOM = card("Spike-K7M2-a.prompt.md", "Active", { type: "Spike" });
  const groupNames = () =>
    screen
      .getAllByRole("radiogroup")
      .map((g) => document.getElementById(g.getAttribute("aria-labelledby")!)?.textContent);

  it("the search is the shell's, and with nothing chosen there are no chips", () => {
    prompts = [CUSTOM, LINKED];
    mount("/board", ["search", "cards"], "upload");
    const box = screen.getByRole("searchbox") as HTMLInputElement;
    expect(box.placeholder).toBe(CARD_SEARCH_HINT);
    expect(box.value).toBe("upload");
    // The search is on the toolbar, showing its own words: it is not counted.
    expect(filtersButton().textContent).toBe("Filters");
    expect(chipGroup()).toBeNull();
  });

  it("offers Type, Tracker link and Card lane, and no Project though the Space declares one", () => {
    prompts = [CUSTOM, LINKED];
    mount("/board", ["search", "cards"]);
    open();
    expect(groupNames()).toEqual(["Type", "Tracker link", "Card lane"]);
  });

  it("grows no Tracker link where every card is custom", () => {
    prompts = [CUSTOM, card("Task-W3X7-bench.prompt.md")];
    mount("/board", ["search", "cards"]);
    open();
    expect(groupNames()).not.toContain("Tracker link");
  });

  it("a radio writes its axis to the address, and a default is never written", () => {
    prompts = [CUSTOM, LINKED];
    mount("/board", ["search", "cards"]);
    open();
    fireEvent.click(radio("Type", "Spike"));
    expect(whereNow()).toBe("?type=Spike");
    fireEvent.click(radio("Tracker link", "Custom"));
    expect(whereNow()).toBe("?type=Spike&link=Custom");
    fireEvent.click(radio("Type", "All"));
    expect(whereNow()).toBe("?link=Custom");
  });

  it("draws its chips and its count from the address, and Clear all empties it", () => {
    prompts = [CUSTOM, LINKED];
    mount("/board?type=Task&lane=In%20Progress", ["search", "cards"]);
    expect(chips()).toEqual(["Task", "In Progress"]);
    expect(screen.getByRole("button", { name: "Filters 2 active" })).toBeTruthy();
    fireEvent.click(screen.getByRole("button", { name: "Clear all" }));
    expect(whereNow()).toBe("");
    expect(chipGroup()).toBeNull();
  });

  // A value the Space cannot name reads as All: no chip, no count.
  it("?type=Bogus&lane=Bogus reads as the defaults", () => {
    prompts = [CUSTOM, LINKED];
    mount("/board?type=Bogus&lane=Bogus", ["search", "cards"]);
    expect(chips()).toEqual([]);
    expect(filtersButton().textContent).toBe("Filters");
  });

  // Project is an Azure DevOps axis: a declared project in the address is no choice here.
  it("?project=web, a project the Space declares, reads as the default: no chip, no count", () => {
    prompts = [CUSTOM, LINKED];
    mount("/board?project=web", ["search", "cards"]);
    expect(chips()).toEqual([]);
    expect(filtersButton().textContent).toBe("Filters");
    expect(screen.queryByRole("button", { name: "Clear all" })).toBeNull();
  });

  // A lane in force that no card is in stays a choice, so it can be seen and undone.
  it("keeps a lane in force once no card is in it", () => {
    prompts = [CUSTOM];
    mount("/board?lane=Code%20Review", ["search", "cards"]);
    expect(chips()).toEqual(["Code Review"]);
    open();
    expect(radio("Card lane", "Code Review").getAttribute("aria-checked")).toBe("true");
  });
});

describe("Design, Docs and Stats: their own search, and their row in the slot", () => {
  it("Design keeps its own search", () => {
    mount("/design", ["search", "kind"]);
    expect(screen.getByRole("searchbox").getAttribute("placeholder")).toBe("Title");
  });

  it("Stats keeps the bar, with Filters disabled", () => {
    mount("/sprint", []);
    expect(screen.getByRole("searchbox")).toBeTruthy();
    expect(filtersButton().getAttribute("aria-disabled")).toBe("true");
  });

  // Stats has nothing to search. A live box there would write the shell's filter text,
  // which narrows the Board, not Stats, and no count would flag it.
  it("typing on Stats changes nothing: the box is disabled and says why", () => {
    const onChange = jest.fn();
    mount("/sprint", [], "", onChange);
    const box = screen.getByRole("searchbox") as HTMLInputElement;
    expect(box.disabled).toBe(true);
    expect(box.placeholder).toBe("No filters on this tab");
    fireEvent.change(box, { target: { value: "auth" } });
    expect(onChange).not.toHaveBeenCalled();
    expect(whereNow()).toBe("");
    expect(filtersButton().textContent).toBe("Filters");
  });

  it("Stats shows none of the shell's words in its disabled box", () => {
    mount("/sprint", [], "upload");
    expect((screen.getByRole("searchbox") as HTMLInputElement).value).toBe("");
  });
});
