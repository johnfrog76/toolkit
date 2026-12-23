import { fireEvent, render, screen, within } from "@testing-library/react";
import { MemoryRouter, useLocation } from "react-router";
import { Board } from "./Board";
import { CardFilterBar } from "./CardFilterBar";
import { ShellProvider } from "../../shell/cards";
import type { ShellValue } from "../../shell/cards";
import { cardFilterProjects, useCardFilters } from "../../shell/cardFilters";
import { initialFilters } from "../../shell/filterDefaults";
import type { PromptInfo } from "./api.ado";

// The Card lane row offers every lane the Board draws, in the Board's order, at zero where
// no card is in it -- as the Type row offers every type the Space has. So an empty Backlog
// lane is "Backlog 0" on a GitHub Space, and choosing it shows the empty lane; an Azure
// DevOps Space draws no Backlog, so offers none, and its empty Code Review lane is offered
// at 0. Done is drawn but is a drop target, never a lane a loaded card is in: not offered.

const ENV: {
  tier: number;
  tracker: string;
  ado: { enabled: boolean; explicit: boolean };
  cardTypes: string[];
  config: { projects: { name: string; repo: string }[] };
} = {
  tier: 1,
  tracker: "github",
  ado: { enabled: false, explicit: false },
  cardTypes: ["Bug", "Task"],
  config: { projects: [] },
};
jest.mock("../../shell/api", () => ({
  useGetSpaceVisibilityQuery: () => ({ data: undefined }),
  useRefreshSpaceVisibilityMutation: () => [jest.fn(), { isLoading: false }],
  useGetEnvQuery: () => ({ data: ENV }),
}));

const card = (file: string, title: string, status: string): PromptInfo => ({
  file,
  id: null,
  type: "Bug",
  name: title,
  linked: false,
  billable: true,
  title,
  sprint: "--",
  progress: "--",
  checked: 0,
  total: 0,
  modified: "",
  ado_url: null,
  pr_url: null,
  status,
});
// Cards in play, none planned and none in review.
const IN_PLAY = [
  card("Bug1-a.prompt.md", "Crash on upload", "Active"),
  card("Bug2-b.prompt.md", "Add retry", "Active"),
  card("Bug3-c.prompt.md", "Slow search", "In Progress"),
];
// One card in play, one planned (a Backlog-state file), one in progress.
const PLANNED = [
  card("Bug1-a.prompt.md", "Crash on upload", "Active"),
  card("Bug4-d.prompt.md", "Old plan", "Backlog"),
  card("Bug3-c.prompt.md", "Slow search", "In Progress"),
];
const CARDS: PromptInfo[] = [...IN_PLAY];
const useCards = (cards: PromptInfo[]) => CARDS.splice(0, CARDS.length, ...cards);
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
    useArchivePromptMutation: mutation,
    useMoveCardMutation: mutation,
    useSetBillableMutation: mutation,
    useWriteConfigMutation: mutation,
    useCreatePromptMutation: mutation,
    useUploadAssetMutation: mutation,
    useCreatePRMutation: mutation,
    useResolveBugMutation: mutation,
    useCreateAdoItemMutation: mutation,
  };
});

const noop = () => {};
function Where() {
  return <output data-testid="where">{useLocation().search}</output>;
}
const where = () => screen.getByTestId("where").textContent ?? "";
function Shell() {
  const f = useCardFilters(
    ENV,
    initialFilters,
    { setTypeFilter: noop, setLinkFilter: noop, setStateFilter: noop, setActiveRepo: noop },
    { cardTypes: ENV.cardTypes, projects: cardFilterProjects(ENV), cards: CARDS },
  );
  const value: ShellValue = {
    cards: { home: [], system: [] },
    homeTabs: [],
    systemTabs: [],
    slot: () => [],
    openSettings: noop,
    pager: { page: 0, totalPages: 1, onPageChange: noop },
    filters: { ...f, filterValue: "", setFilterValue: noop, stateOptions: ["All"] },
  };
  return (
    <ShellProvider value={value}>
      <CardFilterBar value="" onChange={noop} sections={["search", "cards"]} />
      <Board />
      <Where />
    </ShellProvider>
  );
}

const mount = (path: string) =>
  render(
    <MemoryRouter initialEntries={[path]}>
      <Shell />
    </MemoryRouter>,
  );
const openPanel = () => fireEvent.click(screen.getByRole("button", { name: /^Filters\b/ }));
// The row's choices, in order, each as "<label> <count>".
const laneRow = () =>
  within(screen.getByRole("radiogroup", { name: "Card lane" }))
    .getAllByRole("radio")
    .map((r) => {
      const name = r.querySelector("[data-chip-label]")?.textContent ?? "";
      const count = (r.textContent ?? "").slice(name.length);
      return count ? `${name} ${count}` : name;
    });
const drawnCards = (container: HTMLElement) => container.querySelectorAll("[draggable]").length;
// A lane's region names its card count: "<lane>, N cards", or "<lane>, N of M cards" while
// the Board is narrowed.
const laneRegion = (lane: string) =>
  screen.getByLabelText(new RegExp(`^${lane}, \\d+( of \\d+)? cards$`));

describe.each<[string, string, string[], string]>([
  [
    "a GitHub Space",
    "github",
    ["All 3", "Backlog 0", "Active 2", "In Progress 1", "Code Review 0"],
    "Backlog",
  ],
  [
    "an Azure DevOps Space",
    "ado",
    ["All 3", "Active 2", "In Progress 1", "Code Review 0"],
    "Code Review",
  ],
])("the Card lane row on %s's Board", (_where, tracker, row, empty) => {
  beforeEach(() => {
    ENV.tracker = tracker;
    ENV.ado.enabled = tracker === "ado";
    useCards(IN_PLAY);
  });

  it("offers every lane the Board draws but Done, in the Board's order, a zero included", () => {
    mount("/board");
    openPanel();
    expect(laneRow()).toEqual(row);
  });

  it(`choosing ${empty}, a lane no card is in, writes it and shows the empty lane`, () => {
    const { container } = mount("/board");
    openPanel();
    const radio = within(screen.getByRole("radiogroup", { name: "Card lane" }))
      .getAllByRole("radio")
      .find((r) => r.querySelector("[data-chip-label]")?.textContent === empty)!;
    fireEvent.click(radio);
    expect(new URLSearchParams(where()).get("lane")).toBe(empty);
    expect(laneRegion(empty).getAttribute("aria-label")).toBe(`${empty}, 0 of 0 cards`);
    expect(drawnCards(container)).toBe(0);
  });

  it(`?lane=${empty} in the address keeps it chosen, counted at 0, with the lane empty`, () => {
    const { container } = mount(`/board?lane=${encodeURIComponent(empty)}`);
    openPanel();
    expect(laneRow()).toEqual(row);
    const chosen = within(screen.getByRole("radiogroup", { name: "Card lane" }))
      .getAllByRole("radio")
      .find((r) => r.getAttribute("aria-checked") === "true");
    expect(chosen?.querySelector("[data-chip-label]")?.textContent).toBe(empty);
    expect(laneRegion(empty).getAttribute("aria-label")).toBe(`${empty}, 0 of 0 cards`);
    expect(drawnCards(container)).toBe(0);
  });
});

// Choosing a lane keeps the cards the Board draws in it, by the Board's own placement rule
// (laneFor). An Azure DevOps Space draws a Backlog-state card in Active, so choosing Active
// keeps it there and the row counts it under Active; a GitHub Space draws its own Backlog
// lane, so choosing Active leaves the planned card out, as it always did.
describe.each<[string, string, string[], string]>([
  [
    "a GitHub Space",
    "github",
    ["All 3", "Backlog 1", "Active 1", "In Progress 1", "Code Review 0"],
    "Active, 1 cards",
  ],
  [
    "an Azure DevOps Space",
    "ado",
    ["All 3", "Active 2", "In Progress 1", "Code Review 0"],
    "Active, 2 cards",
  ],
])("choosing Active on %s, with a Backlog-state card", (_where, tracker, row, active) => {
  beforeEach(() => {
    ENV.tracker = tracker;
    ENV.ado.enabled = tracker === "ado";
    useCards(PLANNED);
  });
  afterAll(() => useCards(IN_PLAY));

  it("the Card lane row counts each card in the lane the Board draws it in", () => {
    mount("/board?lane=Active");
    openPanel();
    expect(laneRow()).toEqual(row);
  });

  it("the Active lane draws what it draws with nothing chosen", () => {
    const unfiltered = mount("/board");
    expect(laneRegion("Active").getAttribute("aria-label")).toBe(active);
    unfiltered.unmount();
    // Chosen, the lane is narrowed, so it counts "<shown> of <total>": the same cards.
    const n = active.match(/\d+/)![0];
    const { container } = mount("/board?lane=Active");
    expect(laneRegion("Active").getAttribute("aria-label")).toBe(`Active, ${n} of ${n} cards`);
    expect(drawnCards(container)).toBe(Number(n));
  });
});

// `?lane=` names a lane the Board draws, or nothing. An Azure DevOps Space draws no Backlog
// lane, so an old link's `?lane=Backlog` reads as All there: no chip, no count on Filters, and
// the Active lane draws the Backlog-state card as it does with nothing chosen. A GitHub Space
// draws Backlog, so the same address chooses it.
describe("?lane=Backlog, with a Backlog-state card", () => {
  const chipGroup = () => screen.queryByRole("toolbar", { name: "Filters in force" });
  beforeEach(() => useCards(PLANNED));
  afterAll(() => useCards(IN_PLAY));

  it("reads as All on an Azure DevOps Space, which draws no Backlog lane", () => {
    ENV.tracker = "ado";
    ENV.ado.enabled = true;
    const { container } = mount("/board?lane=Backlog");
    expect(chipGroup()).toBeNull();
    expect(screen.getByRole("button", { name: /^Filters\b/ }).textContent).toBe("Filters");
    expect(laneRegion("Active").getAttribute("aria-label")).toBe("Active, 2 cards");
    expect(drawnCards(container)).toBe(3);
    openPanel();
    expect(laneRow()).toEqual(["All 3", "Active 2", "In Progress 1", "Code Review 0"]);
  });

  it("chooses Backlog on a GitHub Space, which draws it", () => {
    ENV.tracker = "github";
    ENV.ado.enabled = false;
    const { container } = mount("/board?lane=Backlog");
    expect(chipGroup()).not.toBeNull();
    expect(laneRegion("Backlog").getAttribute("aria-label")).toBe("Backlog, 1 of 1 cards");
    expect(laneRegion("Active").getAttribute("aria-label")).toBe("Active, 0 of 1 cards");
    expect(drawnCards(container)).toBe(1);
  });
});
