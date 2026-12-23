import { useEffect } from "react";
import { fireEvent, render, screen, within } from "@testing-library/react";
import { MemoryRouter, useLocation } from "react-router";
import { ShellProvider } from "../../shell/cards";
import type { ShellValue } from "../../shell/cards";
import type { HomeTabId } from "../../shell/registry";
import { AdoHome } from "./routes";
import { NO_FILTERS } from "../../shared/filterAxes";
import { drawerSections } from "./homeTabs";
import { rulesOf } from "../../shell/kinds/panelShapeAssert";
import { controlRowsSpace } from "../../shell/layoutTokens";

// The strip's toolbar slot is drawn on EVERY tab of a GitHub Space, so
// nothing moves between tabs. A tab with filters has the control enabled; one
// without has the SAME control, disabled, carrying a tooltip. react-markdown is
// ESM (the registry tests' rule), so the heavy neighbours are stand-ins.
jest.mock("react-markdown", () => ({ __esModule: true, default: () => null }));
jest.mock("remark-gfm", () => ({ __esModule: true, default: () => null }));
// routes.tsx reads one function of the registry, and the registry imports every
// module -- so it is a stand-in here, with homeTabFor's own rule.
jest.mock("../../shell/registry", () => ({
  homeTabFor: (p: string, tabs: { path: string }[]) =>
    p === "/" || p === "" ? tabs[0] : tabs.find((t) => t.path === p),
}));
jest.mock("./Board", () => ({ Board: () => <div data-testid="board" /> }));
jest.mock("./ActionDialog", () => ({ ActionDialog: () => null }));
jest.mock("../../shared/Tips", () => ({ Tips: () => null, tipsReady: () => false }));

const ENV = {
  tier: 1,
  spaceStatus: "active",
  tracker: "github",
  features: {},
  cardTypes: [],
  config: { projects: [], activeSpace: "x", spaces: [{ slug: "x", name: "X", status: "active" }] },
};
// While /env has not answered, the page cannot know its tracker, so it draws no control.
const mockEnvState = { loading: false };
jest.mock("../../shell/api", () => ({
  useGetEnvQuery: () => ({ data: mockEnvState.loading ? undefined : ENV, isFetching: false }),
  useGetSurfacesQuery: () => ({ data: undefined, isFetching: false }),
}));
// The cards the status read answers with: none, unless a test puts some here.
const mockCards: { status: string; type: string | null; linked: boolean }[] = [];
jest.mock("./api.ado", () => ({
  useGetStatusQuery: () => ({ data: { count: mockCards.length, prompts: mockCards } }),
  useGetWorkItemsQuery: () => ({ data: { count: 0, items: [] }, isFetching: false }),
  useGetPrsQuery: () => ({ data: { count: 0, prs: [] }, isFetching: false }),
  useGetDesignQuery: () => ({ data: undefined }),
  useGetDocsQuery: () => ({ data: { supported: true, repo: "o/r", readme: null, items: [] } }),
  useGetEngagementSummaryQuery: () => ({ isLoading: false }),
  useGetEngagementWorkBreakdownQuery: () => ({ isLoading: false }),
}));

// The GitHub strip, as the registry orders it (registry.test.tsx pins that
// order; importing the registry here would pull every module in).
const GH_STRIP: [HomeTabId, string, string][] = [
  ["backlog", "Issues", "/backlog"],
  ["board", "Board", "/board"],
  ["sprint", "Stats", "/sprint"],
  ["design", "Design", "/design"],
  ["docs", "Docs", "/docs"],
];
const pathOf = (id: string) => GH_STRIP.find((t) => t[0] === id)![2];
const tabsValue = (strip = GH_STRIP): ShellValue => ({
  cards: { home: [], system: [] },
  homeTabs: strip.map(([id, label, path]) => ({ id, label, path, cards: [] })),
  systemTabs: [],
  slot: () => [],
  openSettings: () => {},
  pager: { page: 0, totalPages: 1, onPageChange: () => {} },
  filters: {
    filterValue: "",
    setFilterValue: () => {},
    activeRepo: null,
    setActiveRepo: () => {},
    stateFilter: "All",
    setStateFilter: () => {},
    stateOptions: ["All"],
    typeFilter: "All",
    setTypeFilter: () => {},
    linkFilter: "All",
    setLinkFilter: () => {},
  },
});

// Every location the router passes through, in order: a navigation adds one.
const visited: string[] = [];
function Where() {
  const loc = useLocation();
  useEffect(() => {
    visited.push(loc.pathname + loc.search);
  }, [loc.key, loc.pathname, loc.search]);
  return <output data-testid="where">{loc.pathname + loc.search}</output>;
}
const whereNow = () => screen.getByTestId("where").textContent;

beforeEach(() => {
  visited.length = 0;
  mockEnvState.loading = false;
  mockCards.length = 0;
});

function at(path: string, strip = GH_STRIP) {
  return render(
    <MemoryRouter initialEntries={[path]}>
      <ShellProvider value={tabsValue(strip)}>
        <AdoHome />
      </ShellProvider>
      <Where />
    </MemoryRouter>,
  );
}

describe("the strip's toolbar slot", () => {
  it.each(GH_STRIP.map(([id, label]) => [label, id] as const))(
    "is drawn on %s, above the strip, and disabled exactly where the tab has nothing to filter",
    (_label, id) => {
      // The Board's filters are axes counted from its cards: with a card there is one.
      mockCards.push({ status: "Active", type: "Bug", linked: false });
      at(pathOf(id));
      const slot = screen.getByRole("button", { name: "Filters" });
      const filterable = drawerSections(ENV as never, id).length > 0;
      expect(slot.getAttribute("aria-disabled") === "true").toBe(!filterable);
      // The slot is before the strip in the page: its top edge is the same on
      // every tab because it is always the same element in the same place.
      const strip = screen.getByRole("tablist", { name: "Home" });
      expect(slot.compareDocumentPosition(strip) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
      expect(screen.getAllByRole("button", { name: /^Filters\b/ }).length).toBe(1);
    },
  );

  it("says why on a tab with nothing to filter, reachable by keyboard", async () => {
    at("/sprint");
    const slot = screen.getByRole("button", { name: "Filters" });
    // disabledFocusable: still a tab stop, so the tooltip opens on focus.
    expect(slot.hasAttribute("disabled")).toBe(false);
    expect(slot.getAttribute("aria-disabled")).toBe("true");
    slot.focus();
    expect(document.activeElement).toBe(slot);
    fireEvent.focus(slot);
    expect((await screen.findByText(NO_FILTERS)).textContent).toBe("No filters on this tab");
  });

  it("does nothing when clicked while disabled", () => {
    at("/sprint");
    const slot = screen.getByRole("button", { name: "Filters" });
    fireEvent.click(slot);
    expect(slot.getAttribute("aria-expanded")).toBeNull();
  });
});

describe("Home's head: the bar and what follows it", () => {
  it("has no margin under the bar; the tab strip's wrapper owns the space below", () => {
    const { container } = at(pathOf("backlog"));
    const head = container.querySelector<HTMLElement>("[data-home-head]")!;
    expect(head).not.toBeNull();
    for (const el of [head, ...Array.from(head.children)] as HTMLElement[]) {
      expect(rulesOf(el)).not.toMatch(/margin/);
    }
    expect(rulesOf(head)).toContain(`row-gap: ${controlRowsSpace}`);
    expect(rulesOf(head)).not.toMatch(/padding-bottom/);
    expect(head.nextElementSibling?.hasAttribute("data-tab-rows")).toBe(true);
  });

  it("owns the space below itself when no strip follows", () => {
    const one = tabsValue();
    one.homeTabs = one.homeTabs.slice(0, 1);
    const { container } = render(
      <MemoryRouter initialEntries={["/backlog"]}>
        <ShellProvider value={one}>
          <AdoHome />
        </ShellProvider>
      </MemoryRouter>,
    );
    expect(container.querySelector("[data-tab-rows]")).toBeNull();
    const head = container.querySelector<HTMLElement>("[data-home-head]")!;
    expect(head).not.toBeNull();
    expect(rulesOf(head)).toContain(`padding-bottom: ${controlRowsSpace}`);
    expect(rulesOf(head)).not.toMatch(/margin/);
  });
});

// The bar belongs to the PAGE on a GitHub Space: search and Filters above the strip,
// on every tab, in place of the top-right toggle. An Azure DevOps Space's tabs lead with
// the same bar (below).
describe("the GitHub Space's search-and-filters bar", () => {
  it.each(GH_STRIP.map(([id, label]) => [label, id] as const))(
    "leads %s with the search, before the Filters button and the strip",
    (_label, id) => {
      const { container } = at(pathOf(id));
      const bar = container.querySelector("[data-filter-bar]");
      expect(bar).not.toBeNull();
      const search = screen.getByRole("searchbox");
      expect(bar!.contains(search)).toBe(true);
      const button = screen.getByRole("button", { name: /^Filters\b/ });
      expect(
        search.compareDocumentPosition(button) & Node.DOCUMENT_POSITION_FOLLOWING,
      ).toBeTruthy();
    },
  );

  it("carries the choices in the address from tab to tab", () => {
    at("/backlog?kind=bug");
    fireEvent.click(screen.getByRole("tab", { name: "Board" }));
    expect(whereNow()).toBe("/board?kind=bug");
    fireEvent.click(screen.getByRole("tab", { name: "Issues" }));
    expect(whereNow()).toBe("/backlog?kind=bug");
  });

  it("a Space switch resets the choices in place, so one Space never narrows the next", () => {
    const r = at("/backlog?kind=bug&q=auth");
    const was = ENV.config.activeSpace;
    ENV.config.activeSpace = "y";
    try {
      r.rerender(
        <MemoryRouter initialEntries={["/backlog?kind=bug&q=auth"]}>
          <ShellProvider value={tabsValue()}>
            <AdoHome />
          </ShellProvider>
          <Where />
        </MemoryRouter>,
      );
      expect(whereNow()).toBe("/backlog");
      expect((screen.getByRole("searchbox") as HTMLInputElement).value).toBe("");
    } finally {
      ENV.config.activeSpace = was;
    }
  });

  it("a Space switch onto a tab the new Space lacks goes home once, not reset and then redirected", () => {
    const r = at("/backlog?state=closed");
    const was = ENV.config.activeSpace;
    ENV.config.activeSpace = "y";
    try {
      visited.length = 0;
      r.rerender(
        <MemoryRouter initialEntries={["/backlog?state=closed"]}>
          <ShellProvider value={tabsValue(GH_STRIP.filter(([id]) => id !== "backlog"))}>
            <AdoHome />
          </ShellProvider>
          <Where />
        </MemoryRouter>,
      );
      expect(whereNow()).toBe("/");
      expect(visited).toEqual(["/"]);
    } finally {
      ENV.config.activeSpace = was;
    }
  });

  // The Board's card filters are the bar's axes on a GitHub Space too, held in the
  // address: a choice survives a reload, draws a chip, and a Space switch takes it out.
  const pickOnBoard = (group: string, label: string) => {
    fireEvent.click(screen.getByRole("button", { name: /^Filters\b/ }));
    const radios = within(screen.getByRole("radiogroup", { name: group })).getAllByRole("radio");
    fireEvent.click(
      radios.find((r) => r.querySelector("[data-chip-label]")?.textContent === label)!,
    );
  };
  const boardCards = () =>
    mockCards.push(
      { status: "Active", type: "Bug", linked: true },
      { status: "In Progress", type: "Task", linked: false },
    );

  it("a choice on the Board goes to the address and survives a reload", () => {
    boardCards();
    const r = at("/board");
    pickOnBoard("Type", "Bug");
    expect(whereNow()).toBe("/board?type=Bug");
    r.unmount();
    at("/board?type=Bug");
    expect(screen.getByRole("button", { name: "Filters 1 active" })).toBeTruthy();
  });

  it("a choice on the Board shows as a chip, and its × takes it out of the address", () => {
    boardCards();
    at("/board?type=Bug&lane=Active");
    const chips = screen.getByRole("toolbar", { name: "Filters in force" });
    expect(chips.textContent).toContain("Bug");
    expect(chips.textContent).toContain("Active");
    expect(screen.getByRole("button", { name: "Filters 2 active" })).toBeTruthy();
    fireEvent.click(within(chips).getByRole("button", { name: /^Bug/ }));
    expect(whereNow()).toBe("/board?lane=Active");
  });

  it("a Space switch resets a choice made on the Board", () => {
    boardCards();
    const r = at("/board");
    pickOnBoard("Card lane", "Active");
    expect(whereNow()).toBe("/board?lane=Active");
    const was = ENV.config.activeSpace;
    ENV.config.activeSpace = "y";
    try {
      r.rerender(
        <MemoryRouter initialEntries={["/board"]}>
          <ShellProvider value={tabsValue()}>
            <AdoHome />
          </ShellProvider>
          <Where />
        </MemoryRouter>,
      );
      expect(whereNow()).toBe("/board");
      expect(screen.queryByRole("toolbar", { name: "Filters in force" })).toBeNull();
    } finally {
      ENV.config.activeSpace = was;
    }
  });

  it("draws no filter control while /env loads, so nothing is drawn and then replaced", () => {
    mockEnvState.loading = true;
    const { container } = at("/backlog?kind=bug");
    expect(screen.queryByRole("button", { name: /^Filters\b/ })).toBeNull();
    expect(screen.queryByRole("searchbox")).toBeNull();
    expect(container.querySelector("[data-filter-bar]")).toBeNull();
  });
});

// On an Azure DevOps Space every tab leads with the bar: Focus with Focus's axes, the
// other tabs with the card filters. The top-right drawer is gone.
const ADO_STRIP: [HomeTabId, string, string][] = [
  ["cards", "Focus", "/"],
  ["board", "Board", "/board"],
];
const ADO_STRIP_ALL: [HomeTabId, string, string][] = [
  ...ADO_STRIP,
  ["sprint", "Sprint", "/sprint"],
  ["actions", "Actions", "/actions"],
];
describe("the Azure DevOps Space's filter control", () => {
  const asAdo = (run: () => void) => {
    const tracker = ENV.tracker;
    ENV.tracker = "ado";
    try {
      run();
    } finally {
      ENV.tracker = tracker;
    }
  };

  it("Focus leads with the bar, its one filter control", () =>
    asAdo(() => {
      const { container } = at("/", ADO_STRIP);
      expect(container.querySelector("[data-filter-bar]")).not.toBeNull();
      // One filter control on the page: the bar's Filters, never a second toggle.
      expect(screen.getAllByRole("button", { name: /^Filters\b/ }).length).toBe(1);
    }));

  it.each(["/board", "/sprint", "/actions"])(
    "%s leads with the shared bar, its one filter control",
    (path) =>
      asAdo(() => {
        const { container } = at(path, ADO_STRIP_ALL);
        expect(container.querySelector("[data-filter-bar]")).not.toBeNull();
        // One filter control on the page: the bar's Filters, never a second toggle.
        expect(screen.getAllByRole("button", { name: /^Filters\b/ }).length).toBe(1);
        expect(screen.getAllByRole("button", { name: /^Filters\b/ }).length).toBe(1);
      }),
  );

  it("a local Space's Board leads with the shared bar too", () => {
    const status = ENV.spaceStatus;
    const tracker = ENV.tracker;
    ENV.spaceStatus = "local";
    ENV.tracker = "none";
    try {
      const { container } = at("/board", [["board", "Board", "/board"]]);
      expect(container.querySelector("[data-filter-bar]")).not.toBeNull();
      // One filter control on the page: the bar's Filters, never a second toggle.
      expect(screen.getAllByRole("button", { name: /^Filters\b/ }).length).toBe(1);
    } finally {
      ENV.spaceStatus = status;
      ENV.tracker = tracker;
    }
  });

  // A choice lives in the address, so a reload -- a fresh mount on the same address --
  // opens on it: the chips on the toolbar and the count on Filters.
  it("a choice on the Board survives a reload through the address", () =>
    asAdo(() => {
      mockCards.push(
        { status: "Active", type: "Bug", linked: true },
        { status: "In Progress", type: "Task", linked: false },
      );
      at("/board?type=Bug&lane=Active", ADO_STRIP);
      expect(screen.getByRole("button", { name: "Filters 2 active" })).toBeTruthy();
      const chips = screen.getByRole("toolbar", { name: "Filters in force" });
      expect(chips.textContent).toContain("Bug");
      expect(chips.textContent).toContain("Active");
    }));

  it("a choice made on the Board goes to the address, never its default", () =>
    asAdo(() => {
      mockCards.push(
        { status: "Active", type: "Bug", linked: true },
        { status: "In Progress", type: "Task", linked: false },
      );
      at("/board", ADO_STRIP);
      fireEvent.click(screen.getByRole("button", { name: /^Filters\b/ }));
      const type = screen.getByRole("radiogroup", { name: "Type" });
      const bug = within(type)
        .getAllByRole("radio")
        .find((r) => r.querySelector("[data-chip-label]")?.textContent === "Bug")!;
      fireEvent.click(bug);
      expect(whereNow()).toBe("/board?type=Bug");
      const all = within(type)
        .getAllByRole("radio")
        .find((r) => r.querySelector("[data-chip-label]")?.textContent === "All")!;
      fireEvent.click(all);
      expect(whereNow()).toBe("/board");
    }));

  it("a Space switch takes the Board's choices out of the address in place", () =>
    asAdo(() => {
      const r = at("/board?type=Bug&lane=Active&project=web", ADO_STRIP);
      const was = ENV.config.activeSpace;
      ENV.config.activeSpace = "y";
      try {
        r.rerender(
          <MemoryRouter initialEntries={["/board?type=Bug&lane=Active&project=web"]}>
            <ShellProvider value={tabsValue(ADO_STRIP)}>
              <AdoHome />
            </ShellProvider>
            <Where />
          </MemoryRouter>,
        );
        expect(whereNow()).toBe("/board");
      } finally {
        ENV.config.activeSpace = was;
      }
    }));

  it("keeps the Board's choices through a visit to Focus and back", () =>
    asAdo(() => {
      at("/board?type=Bug", ADO_STRIP);
      fireEvent.click(screen.getByRole("tab", { name: "Focus" }));
      expect(whereNow()).toBe("/?type=Bug");
      fireEvent.click(screen.getByRole("tab", { name: "Board" }));
      expect(whereNow()).toBe("/board?type=Bug");
    }));

  // The address's choices travel with you on every Space: a tab ignores the keys it does
  // not read, and they are still there on the way back.
  it("keeps Focus's PR role through a visit to the Board and back", () =>
    asAdo(() => {
      at("/?prRole=Author", ADO_STRIP);
      fireEvent.click(screen.getByRole("tab", { name: "Board" }));
      expect(whereNow()).toBe("/board?prRole=Author");
      // Board ignores the Focus-only key: it does not count it as one of its own choices.
      expect(screen.getByRole("button", { name: "Filters" })).toBeTruthy();
      fireEvent.click(screen.getByRole("tab", { name: "Focus" }));
      expect(whereNow()).toBe("/?prRole=Author");
      fireEvent.click(screen.getByRole("button", { name: /^Filters\b/ }));
      const role = screen.getByRole("radiogroup", { name: "PR role" });
      const on = within(role)
        .getAllByRole("radio")
        .filter((r) => r.getAttribute("aria-checked") === "true");
      expect(on.map((r) => r.querySelector("[data-chip-label]")?.textContent)).toEqual(["Author"]);
    }));

  it("keeps Focus's work state and the search words through the same trip", () =>
    asAdo(() => {
      at("/?workState=All&prRole=Author&q=auth", ADO_STRIP);
      fireEvent.click(screen.getByRole("tab", { name: "Board" }));
      fireEvent.click(screen.getByRole("tab", { name: "Focus" }));
      expect(whereNow()).toBe("/?workState=All&prRole=Author&q=auth");
    }));
});
