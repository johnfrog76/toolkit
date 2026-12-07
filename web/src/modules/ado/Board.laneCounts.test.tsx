import { render, screen, within } from "@testing-library/react";
import { MemoryRouter } from "react-router";
import { Board } from "./Board";
import { CardFilterBar } from "./CardFilterBar";
import { ShellProvider } from "../../shell/cards";
import type { ShellValue } from "../../shell/cards";
import { cardFilterProjects, useCardFilters } from "../../shell/cardFilters";
import { initialFilters } from "../../shell/filterDefaults";
import type { PromptInfo } from "./api.ado";

// A narrowed Board never passes for the whole one: while a choice or a search keeps some
// cards back, each lane's head count reads "<shown> of <total>", as Focus's panels do
// (narrowedCount, shared/filterAxes.ts), and the lane's name for a screen reader says the
// same. With nothing in force it is the number alone. Done keeps no count either way.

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

const card = (file: string, type: string, status: string): PromptInfo => ({
  file,
  id: null,
  type,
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
});
const CARDS = [
  card("Task1-a.prompt.md", "Task", "Active"),
  card("Bug2-b.prompt.md", "Bug", "Active"),
  card("Bug3-c.prompt.md", "Bug", "Active"),
  card("Task4-d.prompt.md", "Task", "In Progress"),
  card("Bug5-e.prompt.md", "Bug", "Code Review"),
  // A planned card: the Backlog lane's on a GitHub Space, drawn in Active on an Azure
  // DevOps Space, which has no Backlog lane -- and counted where it is drawn.
  card("Bug6-f.prompt.md", "Bug", "Backlog"),
];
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
const search = { text: "" };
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
    filters: { ...f, filterValue: search.text, setFilterValue: noop, stateOptions: ["All"] },
  };
  return (
    <ShellProvider value={value}>
      <CardFilterBar value={search.text} onChange={noop} sections={["search", "cards"]} />
      <Board />
    </ShellProvider>
  );
}

const mount = (path: string) =>
  render(
    <MemoryRouter initialEntries={[path]}>
      <Shell />
    </MemoryRouter>,
  );

const board = () => screen.getByRole("region", { name: "Board" });
// Each lane's accessible name, in the Board's order.
const laneNames = () =>
  within(board())
    .getAllByRole("group")
    .map((g) => g.getAttribute("aria-label"));
// The count a lane's head draws, by the lane's label.
const headCount = (lane: string) => {
  const group = within(board()).getByRole("group", { name: new RegExp(`^${lane},`) });
  return within(group).getByText(/^\d+( of \d+)?$/).textContent;
};

afterEach(() => {
  search.text = "";
});

type Counts = Record<string, string>;
describe.each<[string, string, string[], Counts, Counts]>([
  [
    "a GitHub Space",
    "github",
    ["Backlog", "Active", "In Progress", "Code Review"],
    { Backlog: "1", Active: "3", "In Progress": "1", "Code Review": "1" },
    { Backlog: "0 of 1", Active: "1 of 3", "In Progress": "1 of 1", "Code Review": "0 of 1" },
  ],
  [
    "an Azure DevOps Space",
    "ado",
    ["Active", "In Progress", "Code Review"],
    { Active: "4", "In Progress": "1", "Code Review": "1" },
    { Active: "1 of 4", "In Progress": "1 of 1", "Code Review": "0 of 1" },
  ],
])("the lane counts on %s's Board", (_where, tracker, lanes, plain, narrowed) => {
  beforeEach(() => {
    ENV.tracker = tracker;
    ENV.ado.enabled = tracker === "ado";
  });
  const DONE = "Done, drop a card here to archive it";

  it("read the number alone with nothing in force", () => {
    mount("/board");
    expect(laneNames()).toEqual([...lanes.map((l) => `${l}, ${plain[l]} cards`), DONE]);
    for (const l of lanes) expect(headCount(l)).toBe(plain[l]);
  });

  it("read '<shown> of <total>' while a choice narrows the Board", () => {
    mount("/board?type=Task");
    expect(laneNames()).toEqual([...lanes.map((l) => `${l}, ${narrowed[l]} cards`), DONE]);
    for (const l of lanes) expect(headCount(l)).toBe(narrowed[l]);
  });

  it("read '<shown> of <total>' while the search narrows the Board", () => {
    search.text = "Task";
    mount("/board");
    for (const l of lanes) expect(headCount(l)).toBe(narrowed[l]);
  });

  it("draw no count on Done, narrowed or not", () => {
    mount("/board?type=Task");
    const done = within(board()).getByRole("group", { name: DONE });
    expect(within(done).queryByText(/^\d+( of \d+)?$/)).toBeNull();
  });
});
