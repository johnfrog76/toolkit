import { fireEvent, render, screen, within } from "@testing-library/react";
import { FilterRows } from "./FilterRows";
import type { PromptInfo } from "./api.ado";
import type { DrawerSection } from "./homeTabs";

// The rows a GitHub Space's Board draws in the search-and-filters bar's slot
// (PageFilterBar.test.tsx has the bar around them). The linkedness row first. The rule (which card is linked, when the
// row is drawn) is pinned as a table in promptFilters.test.ts; this holds the
// control: drawn in a mixed Space and absent in an all-custom one, counted from
// the cards, and each badge a toggle back to All.

let prompts: PromptInfo[] = [];

jest.mock("../../shell/api", () => ({
  useGetEnvQuery: () => ({ data: { cardTypes: [], config: { projects: [] } } }),
}));
jest.mock("./api.ado", () => ({
  useGetStatusQuery: () => ({ data: { count: prompts.length, prompts } }),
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

function rows(
  linkFilter: string,
  onLinkChange = jest.fn(),
  sections?: DrawerSection[],
  type: { filter: string; onChange: jest.Mock } = { filter: "All", onChange: jest.fn() },
) {
  render(
    <FilterRows
      sections={sections}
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

describe("the linkedness row", () => {
  it("is drawn in a mixed Space, counted from the cards", () => {
    prompts = [LINKED_GH, LINKED_ADO, CUSTOM];
    rows("All");
    const row = screen.getByRole("radiogroup", { name: "Tracker link" });
    const radios = within(row).getAllByRole("radio");
    expect(radios.map((r) => r.textContent)).toEqual(["All3", "Linked2", "Custom1"]);
    expect(radios.map((r) => r.getAttribute("aria-checked"))).toEqual(["true", "false", "false"]);
  });

  it("sets a filter, and the active badge sets it back to All", () => {
    prompts = [LINKED_GH, CUSTOM];
    const set = rows("All");
    const row = screen.getByRole("radiogroup", { name: "Tracker link" });
    fireEvent.click(within(row).getByRole("radio", { name: /Custom/ }));
    expect(set).toHaveBeenLastCalledWith("Custom");
  });

  it("clears an active badge back to All", () => {
    prompts = [LINKED_GH, CUSTOM];
    const set = rows("Linked");
    const row = screen.getByRole("radiogroup", { name: "Tracker link" });
    fireEvent.click(within(row).getByRole("radio", { name: /Linked/ }));
    expect(set).toHaveBeenLastCalledWith("All");
  });

  it("grows no control in a Space where every card is custom", () => {
    prompts = [CUSTOM, card("Task-W3X7-bench.prompt.md", null)];
    rows("All");
    expect(screen.queryByRole("radiogroup", { name: "Tracker link" })).toBeNull();
  });

  it("with no sections named it is the card rows", () => {
    prompts = [LINKED_GH, LINKED_ADO, CUSTOM];
    rows("All");
    expect(screen.queryByRole("radiogroup", { name: "Issue state" })).toBeNull();
    expect(screen.getByRole("radiogroup", { name: "Card type" })).toBeTruthy();
  });

  it("keeps the row while a filter is active, so the way back stays", () => {
    prompts = [CUSTOM];
    rows("Custom");
    const row = screen.getByRole("radiogroup", { name: "Tracker link" });
    expect(
      within(row)
        .getByRole("radio", { name: /Custom/ })
        .getAttribute("aria-checked"),
    ).toBe("true");
  });
});

// The type row reaches My Work and PR Comments as well as the cards, so a row
// that vanished under an active chip would leave those panels filtered with no
// control to clear it. Like the linkedness row, it stays while a type is active.
describe("the type row", () => {
  const typeRow = () => screen.getByRole("radiogroup", { name: "Card type" });

  it("is absent with no cards and no type chosen", () => {
    prompts = [];
    rows("All");
    expect(screen.queryByRole("radiogroup", { name: "Card type" })).toBeNull();
  });

  it("stays, with the active chip at 0, after the last card of that type is gone", () => {
    prompts = [];
    const onChange = jest.fn();
    rows("All", jest.fn(), undefined, { filter: "Bug", onChange });
    const bug = within(typeRow()).getByRole("radio", { name: /^Bug/ });
    expect(bug.getAttribute("aria-checked")).toBe("true");
    expect(bug.textContent).toBe("Bug0");
    fireEvent.click(bug);
    expect(onChange).toHaveBeenLastCalledWith("All");
  });

  it("keeps an active Untyped chip once no card is untyped", () => {
    prompts = [{ ...CUSTOM, type: "Spike" }];
    const onChange = jest.fn();
    rows("All", jest.fn(), undefined, { filter: "Untyped", onChange });
    const untyped = within(typeRow()).getByRole("radio", { name: /^Untyped/ });
    expect(untyped.getAttribute("aria-checked")).toBe("true");
    fireEvent.click(within(typeRow()).getByRole("radio", { name: /^All/ }));
    expect(onChange).toHaveBeenLastCalledWith("All");
  });
});
