import { useEffect } from "react";
import { fireEvent, render, screen, within } from "@testing-library/react";
import { MemoryRouter, useLocation } from "react-router";
import { AdoHome } from "./routes";
import { ShellProvider } from "../../shell/cards";
import type { ShellValue } from "../../shell/cards";
import type { HomeTabId } from "../../shell/registry";
import { cardFilterProjects, useCardFilters } from "../../shell/cardFilters";
import { initialFilters } from "../../shell/filterDefaults";
import type { PromptInfo } from "./api.ado";

// The Board's sprint, release and tag are axes of the shared search-and-filters bar,
// held in the address like every other card choice: the real Home page, its bar and the
// real Board under the shell's own hook (useCardFilters, as App.tsx calls it). A choice
// survives a reload, draws a chip, and Clear all and a Space switch take it out. No
// filter control on the Board lives outside the bar.

jest.mock("react-markdown", () => ({ __esModule: true, default: () => null }));
jest.mock("remark-gfm", () => ({ __esModule: true, default: () => null }));
jest.mock("../../shell/registry", () => ({
  homeTabFor: (p: string, tabs: { path: string }[]) =>
    p === "/" || p === "" ? tabs[0] : tabs.find((t) => t.path === p),
}));
jest.mock("./ActionDialog", () => ({ ActionDialog: () => null }));
jest.mock("../../shared/Tips", () => ({ Tips: () => null, tipsReady: () => false }));

const ENV = {
  tier: 1,
  spaceStatus: "active",
  tracker: "ado",
  ado: { enabled: true, explicit: false },
  features: {},
  cardTypes: ["Bug", "Task"],
  config: { projects: [], activeSpace: "x", spaces: [{ slug: "x", name: "X", status: "active" }] },
};
jest.mock("../../shell/api", () => ({
  useGetEnvQuery: () => ({ data: ENV, isFetching: false }),
  useGetSurfacesQuery: () => ({ data: undefined, isFetching: false }),
  useGetSpaceVisibilityQuery: () => ({ data: undefined }),
  useRefreshSpaceVisibilityMutation: () => [jest.fn(), { isLoading: false }],
}));

const card = (
  file: string,
  title: string,
  plan: { sprint?: string; milestone?: string; tags?: string[] },
): PromptInfo => ({
  file,
  id: null,
  type: "Task",
  name: title,
  linked: false,
  billable: true,
  title,
  sprint: plan.sprint ?? "--",
  milestone: plan.milestone ?? "",
  tags: plan.tags ?? [],
  progress: "--",
  checked: 0,
  total: 0,
  modified: "",
  ado_url: null,
  pr_url: null,
  status: "Active",
});
const CARDS: PromptInfo[] = [
  card("Task1-a.prompt.md", "Crash on upload", { sprint: "Sprint 9", tags: ["UI"] }),
  card("Task2-b.prompt.md", "Add retry", { sprint: "Sprint 10", milestone: "M2", tags: ["api"] }),
  card("Task3-c.prompt.md", "Slow search", { milestone: "M2" }),
];
const TITLES = CARDS.map((c) => c.title);

jest.mock("./api.ado", () => {
  const mutation = () => [jest.fn(), { isLoading: false }];
  return {
    useGetStatusQuery: () => ({
      data: { count: CARDS.length, prompts: CARDS },
      isLoading: false,
      isFetching: false,
      isError: false,
      refetch: jest.fn(),
    }),
    useGetWorkItemsQuery: () => ({ data: { count: 0, items: [] }, isFetching: false }),
    useGetPrsQuery: () => ({ data: { count: 0, prs: [] }, isFetching: false }),
    useGetEngagementSummaryQuery: () => ({ isLoading: false }),
    useGetEngagementWorkBreakdownQuery: () => ({ isLoading: false }),
    useArchivePromptMutation: mutation,
    useMoveCardMutation: mutation,
    useSetBillableMutation: mutation,
    useWriteConfigMutation: mutation,
    useCreatePromptMutation: mutation,
    useUploadAssetMutation: mutation,
    useCreatePRMutation: mutation,
    useResolveBugMutation: mutation,
    useCreateAdoItemMutation: mutation,
    usePlanCardMutation: mutation,
    useTagCardMutation: mutation,
  };
});

const STRIP: [HomeTabId, string, string][] = [
  ["cards", "Focus", "/"],
  ["board", "Board", "/board"],
];

const noop = () => {};
// The shell's search words, for a test that needs some.
const mockSearch = { text: "" };
function Shell() {
  const f = useCardFilters(
    ENV,
    initialFilters,
    { setTypeFilter: noop, setLinkFilter: noop, setStateFilter: noop, setActiveRepo: noop },
    { cardTypes: ENV.cardTypes, projects: cardFilterProjects(ENV), cards: CARDS },
  );
  const value: ShellValue = {
    cards: { home: [], system: [] },
    homeTabs: STRIP.map(([id, label, path]) => ({ id, label, path, cards: [] })),
    systemTabs: [],
    slot: () => [],
    openSettings: noop,
    pager: { page: 0, totalPages: 1, onPageChange: noop },
    filters: {
      ...f,
      filterValue: mockSearch.text,
      setFilterValue: noop,
      stateOptions: ["All"],
    },
  };
  return (
    <ShellProvider value={value}>
      <AdoHome />
    </ShellProvider>
  );
}

function Where() {
  const loc = useLocation();
  useEffect(() => {}, [loc.key]);
  return <output data-testid="where">{loc.pathname + loc.search}</output>;
}
const whereNow = () => screen.getByTestId("where").textContent;

const page = (path: string) => (
  <MemoryRouter initialEntries={[path]}>
    <Shell />
    <Where />
  </MemoryRouter>
);
const at = (path: string) => render(page(path));

const drawn = () => {
  const board = screen.getByRole("region", { name: "Board" });
  const texts = Array.from(board.querySelectorAll("[draggable]")).map((el) => el.textContent ?? "");
  return TITLES.filter((t) => texts.some((d) => d.includes(t)));
};

const pick = (group: string, label: string) => {
  fireEvent.click(screen.getByRole("button", { name: /^Filters\b/ }));
  const radios = within(screen.getByRole("radiogroup", { name: group })).getAllByRole("radio");
  fireEvent.click(radios.find((r) => r.querySelector("[data-chip-label]")?.textContent === label)!);
};

afterEach(() => {
  ENV.config.activeSpace = "x";
  mockSearch.text = "";
});

// [axis label, address, the chip it draws, the cards it keeps]
const CASES: [string, string, string, string[]][] = [
  ["Sprint", "sprint=Sprint+9", "Sprint 9", ["Crash on upload"]],
  ["Release", "release=M2", "M2", ["Add retry", "Slow search"]],
  ["Tag", "tag=api", "api", ["Add retry"]],
];

describe("the Board's sprint, release and tag are the bar's", () => {
  it("draws no filter control on the Board outside the bar", () => {
    at("/board");
    const board = screen.getByRole("region", { name: "Board" });
    expect(within(board).queryAllByRole("combobox")).toEqual([]);
    expect(screen.queryByRole("combobox", { name: "Sprint" })).toBeNull();
    expect(screen.queryByRole("combobox", { name: "Release" })).toBeNull();
    expect(screen.queryByRole("combobox", { name: "Tag" })).toBeNull();
  });

  it.each(CASES)("a %s chosen in the bar goes to the address", (axis, query, label, want) => {
    at("/board");
    pick(axis, label);
    expect(whereNow()).toBe(`/board?${query}`);
    expect(drawn()).toEqual(want);
  });

  it.each(CASES)(
    "a %s in the address filters the Board and survives a reload",
    (_a, query, label, want) => {
      const r = at(`/board?${query}`);
      expect(drawn()).toEqual(want);
      r.unmount();
      at(`/board?${query}`);
      expect(drawn()).toEqual(want);
      const chips = screen.getByRole("toolbar", { name: "Filters in force" });
      expect(chips.textContent).toContain(label);
      expect(screen.getByRole("button", { name: "Filters 1 active" })).toBeTruthy();
    },
  );

  it.each(CASES)("Clear all takes a %s out", (_a, query) => {
    at(`/board?${query}`);
    fireEvent.click(screen.getByRole("button", { name: "Clear all" }));
    expect(whereNow()).toBe("/board");
    expect(drawn()).toEqual(TITLES);
  });

  it.each(CASES)("a Space switch takes a %s out", (_a, query) => {
    const r = at(`/board?${query}`);
    ENV.config.activeSpace = "y";
    r.rerender(page(`/board?${query}`));
    expect(whereNow()).toBe("/board");
    expect(drawn()).toEqual(TITLES);
  });

  it("a value no card carries reads as All", () => {
    at("/board?sprint=Nope&release=Nope&tag=nope");
    expect(drawn()).toEqual(TITLES);
    expect(screen.getByRole("button", { name: "Filters" })).toBeTruthy();
  });

  it("a tag matches ignoring case, and its chip names the card's tag", () => {
    at("/board?tag=ui");
    expect(drawn()).toEqual(["Crash on upload"]);
    expect(screen.getByRole("toolbar", { name: "Filters in force" }).textContent).toContain("UI");
  });

  it("counts each choice over all the cards", () => {
    at("/board?sprint=Sprint+9");
    fireEvent.click(screen.getByRole("button", { name: /^Filters\b/ }));
    // A radio reads its label, then its count: the count is what follows the label.
    const counts = (group: string) => {
      const out: Record<string, string> = {};
      for (const r of within(screen.getByRole("radiogroup", { name: group })).getAllByRole(
        "radio",
      )) {
        const name = r.querySelector("[data-chip-label]")?.textContent ?? "";
        out[name] = (r.textContent ?? "").slice(name.length);
      }
      return out;
    };
    // Over all three cards, not the one Sprint 9 leaves.
    expect(counts("Release")).toEqual({ All: "3", M2: "2" });
    expect(counts("Sprint")).toEqual({ All: "3", "Sprint 10": "1", "Sprint 9": "1" });
    expect(counts("Tag")).toEqual({ All: "3", api: "1", UI: "1" });
  });

  it("carried to Focus, a Board choice is ignored there and kept for the way back", () => {
    at("/board?sprint=Sprint+9");
    fireEvent.click(screen.getByRole("tab", { name: "Focus" }));
    expect(whereNow()).toBe("/?sprint=Sprint+9");
    expect(screen.getByRole("button", { name: "Filters" })).toBeTruthy();
    fireEvent.click(screen.getByRole("tab", { name: "Board" }));
    expect(whereNow()).toBe("/board?sprint=Sprint+9");
    expect(drawn()).toEqual(["Crash on upload"]);
  });

  // Focus never shows the Board's three, so its Clear all leaves them in the address and
  // its count never names them: a tab ignores the keys it does not read.
  it("Focus's Clear all leaves the Board's sprint for the way back", () => {
    at("/board");
    pick("Sprint", "Sprint 9");
    expect(whereNow()).toBe("/board?sprint=Sprint+9");
    fireEvent.click(screen.getByRole("tab", { name: "Focus" }));
    pick("Card lane", "Active");
    expect(whereNow()).toBe("/?sprint=Sprint+9&lane=Active");
    expect(screen.getByRole("button", { name: "Filters 1 active" })).toBeTruthy();
    fireEvent.click(screen.getByRole("button", { name: "Clear all" }));
    expect(whereNow()).toBe("/?sprint=Sprint+9");
    fireEvent.click(screen.getByRole("tab", { name: "Board" }));
    expect(whereNow()).toBe("/board?sprint=Sprint+9");
    expect(drawn()).toEqual(["Crash on upload"]);
  });

  it("on Focus a Board key is no choice: not counted, and not cleared with the search", () => {
    mockSearch.text = "retry";
    at("/?sprint=Sprint+9&release=M2&tag=api");
    expect(screen.getByRole("button", { name: "Filters" })).toBeTruthy();
    // Clear all is offered for the search words alone, and writes no address of its own.
    fireEvent.click(screen.getByRole("button", { name: "Clear all" }));
    expect(whereNow()).toBe("/?sprint=Sprint+9&release=M2&tag=api");
  });
});
