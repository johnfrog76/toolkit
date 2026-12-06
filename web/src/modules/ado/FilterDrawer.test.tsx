import { fireEvent, render, screen, within } from "@testing-library/react";
import { FilterDrawer } from "./FilterDrawer";
import type { PromptInfo } from "./api.ado";
import type { DrawerSection } from "./homeTabs";
import { ISSUE_WORKER_KEY } from "./issueAxes";

// The drawer's linkedness row. The rule (which card is linked, when the
// row is drawn) is pinned as a table in promptFilters.test.ts; this holds the
// control: drawn in a mixed Space and absent in an all-custom one, counted from
// the cards, and each badge a toggle back to All.

let prompts: PromptInfo[] = [];

jest.mock("../../shell/api", () => ({
  useGetEnvQuery: () => ({ data: { cardTypes: [], config: { projects: [] } } }),
}));
jest.mock("./api.ado", () => ({
  useGetStatusQuery: () => ({ data: { count: prompts.length, prompts } }),
  useGetWorkItemsQuery: () => ({
    data: {
      count: 1,
      items: [
        {
          id: 1,
          title: "t",
          type: "Bug",
          state: "open",
          project: "p",
          sprint: "M1",
          updated: "",
          url: "",
          worker: "opus",
        },
      ],
    },
    isFetching: false,
  }),
}));

function card(file: string, ado_url: string | null): PromptInfo {
  return {
    file,
    id: null,
    type: null,
    name: file,
    linked: ado_url !== null,
    billable: true,
    title: file,
    sprint: "--",
    progress: "--",
    checked: 0,
    total: 0,
    modified: "",
    ado_url,
    pr_url: null,
    status: "Active",
  };
}

const LINKED_GH = card("Task4-filter.prompt.md", "https://github.com/johnfrog76/toolkit/issues/4");
const LINKED_ADO = card("141-search.prompt.md", "https://dev.azure.com/o/p/_workitems/edit/141");
const CUSTOM = card("Spike-K7M2-wallet.prompt.md", null);

function drawer(
  linkFilter: string,
  onLinkChange = jest.fn(),
  sections?: DrawerSection[],
  type: { filter: string; onChange: jest.Mock } = { filter: "All", onChange: jest.fn() },
) {
  render(
    <FilterDrawer
      sections={sections}
      value=""
      onChange={() => {}}
      activeRepo={null}
      onRepoChange={() => {}}
      stateFilter="All"
      onStateChange={() => {}}
      stateOptions={["All"]}
      typeFilter={type.filter}
      onTypeChange={type.onChange}
      linkFilter={linkFilter}
      onLinkChange={onLinkChange}
    />,
  );
  return onLinkChange;
}

describe("the filter drawer's linkedness row", () => {
  it("is drawn in a mixed Space, counted from the cards", () => {
    prompts = [LINKED_GH, LINKED_ADO, CUSTOM];
    drawer("All");
    const row = screen.getByRole("radiogroup", { name: "Tracker link" });
    const radios = within(row).getAllByRole("radio");
    expect(radios.map((r) => r.textContent)).toEqual(["All3", "Linked2", "Custom1"]);
    expect(radios.map((r) => r.getAttribute("aria-checked"))).toEqual(["true", "false", "false"]);
  });

  it("sets a filter, and the active badge sets it back to All", () => {
    prompts = [LINKED_GH, CUSTOM];
    const set = drawer("All");
    const row = screen.getByRole("radiogroup", { name: "Tracker link" });
    fireEvent.click(within(row).getByRole("radio", { name: /Custom/ }));
    expect(set).toHaveBeenLastCalledWith("Custom");
  });

  it("clears an active badge back to All", () => {
    prompts = [LINKED_GH, CUSTOM];
    const set = drawer("Linked");
    const row = screen.getByRole("radiogroup", { name: "Tracker link" });
    fireEvent.click(within(row).getByRole("radio", { name: /Linked/ }));
    expect(set).toHaveBeenLastCalledWith("All");
  });

  it("grows no control in a Space where every card is custom", () => {
    prompts = [CUSTOM, card("Task-W3X7-bench.prompt.md", null)];
    drawer("All");
    expect(screen.queryByRole("radiogroup", { name: "Tracker link" })).toBeNull();
  });

  // The drawer's sections follow the tab. On a GitHub Space's Issues tab
  // it holds search and the issue filters, and none of the card rows.
  it("on the Issues it holds the issue filters and searches the issues, not the cards", () => {
    prompts = [LINKED_GH, LINKED_ADO, CUSTOM];
    window.localStorage.clear();
    drawer("All", jest.fn(), ["search", "issues"]);
    for (const g of ["Issue state", "Assigned to", "Worked by", "Kind", "Severity", "Milestone"]) {
      expect(screen.getByRole("radiogroup", { name: g })).toBeTruthy();
    }
    expect(screen.queryByRole("radiogroup", { name: "Tracker link" })).toBeNull();
    expect(screen.queryByRole("radiogroup", { name: "Card type" })).toBeNull();
    expect(screen.getByPlaceholderText("Issue number, title or label")).toBeTruthy();
  });

  it("with no sections named it is the card drawer it always was", () => {
    prompts = [LINKED_GH, LINKED_ADO, CUSTOM];
    drawer("All");
    expect(screen.queryByRole("radiogroup", { name: "Issue state" })).toBeNull();
    expect(screen.getByPlaceholderText("Card id, title or file")).toBeTruthy();
  });

  it("keeps the row while a filter is active, so the way back stays", () => {
    prompts = [CUSTOM];
    drawer("Custom");
    const row = screen.getByRole("radiogroup", { name: "Tracker link" });
    expect(
      within(row)
        .getByRole("radio", { name: /Custom/ })
        .getAttribute("aria-checked"),
    ).toBe("true");
  });
});

// A closed drawer is collapsed to nothing, not removed, so it has to be made
// unreachable: inert takes its controls out of the tab order and the
// accessibility tree. jsdom does not implement inert (userEvent.tab() would
// still land on the search box), so this holds the attribute that browsers act
// on; the tab order itself is walked in a real browser.
describe("the filter drawer's panel when it is closed", () => {
  it("is inert while collapsed and not once opened", () => {
    prompts = [LINKED_GH, CUSTOM];
    drawer("All");
    const panel = document.getElementById("filter-panel") as HTMLElement;
    const search = screen.getByPlaceholderText("Card id, title or file");
    expect(panel.hasAttribute("inert")).toBe(true);
    expect(panel.contains(search)).toBe(true);

    fireEvent.click(screen.getByRole("button", { name: "Filters" }));
    expect(panel.hasAttribute("inert")).toBe(false);

    fireEvent.click(screen.getByRole("button", { name: "Filters" }));
    expect(panel.hasAttribute("inert")).toBe(true);
  });

  it("stays inert on a tab with no filters, where the control is disabled", () => {
    prompts = [CUSTOM];
    drawer("All", jest.fn(), []);
    fireEvent.click(screen.getByRole("button", { name: "Filters" }));
    expect(document.getElementById("filter-panel")?.hasAttribute("inert")).toBe(true);
  });
});

// The type row reaches My Work and PR Comments as well as the cards, so a row
// that vanished under an active chip would leave those panels filtered with no
// control to clear it. Like the linkedness row, it stays while a type is active.
describe("the filter drawer's type row", () => {
  const typeRow = () => screen.getByRole("radiogroup", { name: "Card type" });

  it("is absent with no cards and no type chosen", () => {
    prompts = [];
    drawer("All");
    expect(screen.queryByRole("radiogroup", { name: "Card type" })).toBeNull();
  });

  it("stays, with the active chip at 0, after the last card of that type is gone", () => {
    prompts = [];
    const onChange = jest.fn();
    drawer("All", jest.fn(), undefined, { filter: "Bug", onChange });
    const bug = within(typeRow()).getByRole("radio", { name: /^Bug/ });
    expect(bug.getAttribute("aria-checked")).toBe("true");
    expect(bug.textContent).toBe("Bug0");
    fireEvent.click(bug);
    expect(onChange).toHaveBeenLastCalledWith("All");
  });

  it("keeps an active Untyped chip once no card is untyped", () => {
    prompts = [{ ...CUSTOM, type: "Spike" }];
    const onChange = jest.fn();
    drawer("All", jest.fn(), undefined, { filter: "Untyped", onChange });
    const untyped = within(typeRow()).getByRole("radio", { name: /^Untyped/ });
    expect(untyped.getAttribute("aria-checked")).toBe("true");
    fireEvent.click(within(typeRow()).getByRole("radio", { name: /^All/ }));
    expect(onChange).toHaveBeenLastCalledWith("All");
  });
});

// The page toggle says it is a filter, and how many filters are in force:
// the word beside the icon, and a count only when one is chosen
// (activeFilterCount, pinned as a table in filterCount.test.ts).
describe("the filter drawer's toggle", () => {
  it("reads Filters, with no count while nothing is chosen", () => {
    prompts = [CUSTOM];
    drawer("All");
    const toggle = screen.getByRole("button", { name: "Filters" });
    expect(toggle.hasAttribute("aria-label")).toBe(false);
    expect(toggle.textContent).toBe("Filters");
    expect(toggle.querySelector("[data-filter-count-badge]")).toBeNull();
  });

  it("carries the count of the choices off their default", () => {
    prompts = [LINKED_GH, CUSTOM];
    drawer("Custom", jest.fn(), undefined, { filter: "Bug", onChange: jest.fn() });
    // The name is the content: the word, the count, and "active" for a screen
    // reader only -- so it holds the visible text "Filters 2" (WCAG 2.5.3).
    const toggle = screen.getByRole("button", { name: "Filters 2 active" });
    expect(toggle.hasAttribute("aria-label")).toBe(false);
    expect(toggle.textContent).toBe("Filters 2 active");
    expect(toggle.querySelector("[data-filter-count-badge]")?.textContent).toBe("2");
  });

  it("draws no count on a tab with no filters", () => {
    prompts = [CUSTOM];
    drawer("Custom", jest.fn(), [], { filter: "Bug", onChange: jest.fn() });
    const toggle = screen.getByRole("button", { name: "Filters" });
    expect(toggle.querySelector("[data-filter-count-badge]")).toBeNull();
  });
});

// On the Issues tab the count reads the choices IN EFFECT, not the stored
// ones: a remembered worker the list no longer carries reads as all, so it
// is not a filter in force and must not be counted.
describe("the filter drawer's count on the Issues tab", () => {
  beforeEach(() => window.localStorage.clear());

  it("counts a stored worker the list still carries", () => {
    prompts = [];
    window.localStorage.setItem(ISSUE_WORKER_KEY, "opus");
    drawer("All", jest.fn(), ["search", "issues"]);
    expect(screen.getByRole("button", { name: "Filters 1 active" })).toBeTruthy();
  });

  it("does not count a stored worker the list no longer carries", () => {
    prompts = [];
    window.localStorage.setItem(ISSUE_WORKER_KEY, "ghost");
    drawer("All", jest.fn(), ["search", "issues"]);
    const toggle = screen.getByRole("button", { name: "Filters" });
    expect(toggle.querySelector("[data-filter-count-badge]")).toBeNull();
  });
});
