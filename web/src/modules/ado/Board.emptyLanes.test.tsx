import { render, screen, within } from "@testing-library/react";
import { MemoryRouter } from "react-router";
import { Board } from "./Board";
import { ShellProvider } from "../../shell/cards";
import type { ShellValue } from "../../shell/cards";
import type { PromptInfo } from "./api.ado";

// An empty lane's title names the lane as the Board draws it. A lane that is
// really empty reads "No cards in <lane>", in every lane; while a search or a
// filter keeps cards back, an empty lane reads "No matches in <lane>", with no
// detail line and no way out of its own -- the bar above holds that.

const ENV: {
  tier: number;
  tracker: string;
  ado: { enabled: boolean; explicit: boolean };
  config: { laneNames: Record<string, string> };
} = {
  tier: 1,
  tracker: "github",
  ado: { enabled: false, explicit: false },
  config: { laneNames: {} },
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
let CARDS: PromptInfo[] = [];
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
type Narrowing = { search?: string; type?: string };
function draw(narrowing: Narrowing = {}) {
  const value: ShellValue = {
    cards: { home: [], system: [] },
    homeTabs: [],
    systemTabs: [],
    slot: () => [],
    openSettings: noop,
    pager: { page: 0, totalPages: 1, onPageChange: noop },
    filters: {
      filterValue: narrowing.search ?? "",
      setFilterValue: noop,
      activeRepo: null,
      setActiveRepo: noop,
      stateFilter: "All",
      setStateFilter: noop,
      stateOptions: ["All"],
      typeFilter: narrowing.type ?? "All",
      setTypeFilter: noop,
      linkFilter: "All",
      setLinkFilter: noop,
    },
  };
  render(
    <MemoryRouter>
      <ShellProvider value={value}>
        <Board />
      </ShellProvider>
    </MemoryRouter>,
  );
}

// Each empty lane's title, by the lane's label as the Board draws it. Done is a
// drop target and never draws an empty lane.
const titles = (labels: string[]) => {
  const board = screen.getByRole("region", { name: "Board" });
  return labels.map((label) => {
    const lane = within(board).getByRole("group", { name: new RegExp(`^${label},`) });
    return within(lane).getByText(/^No (cards|matches) in /).textContent;
  });
};

const DEMO_NAMES = {
  Active: "To do",
  "In Progress": "Doing",
  "Code Review": "Waiting",
};

describe.each<[string, string, Record<string, string>, string[]]>([
  ["a GitHub Space", "github", {}, ["Backlog", "Active", "In Progress", "Code Review"]],
  ["an Azure DevOps Space", "ado", {}, ["Active", "In Progress", "Code Review"]],
  [
    "a Space that renamed its lanes",
    "github",
    DEMO_NAMES,
    ["Backlog", "To do", "Doing", "Waiting"],
  ],
])("an empty lane's title on %s's Board", (_where, tracker, names, labels) => {
  beforeEach(() => {
    ENV.tracker = tracker;
    ENV.ado.enabled = tracker === "ado";
    ENV.config.laneNames = names;
  });

  it("reads No cards in <lane> in every lane that is really empty", () => {
    CARDS = [];
    draw();
    expect(titles(labels)).toEqual(labels.map((l) => `No cards in ${l}`));
  });

  it("reads No matches in <lane> in every lane a search empties", () => {
    CARDS = [card("Task1-a.prompt.md", "Task", "Active")];
    draw({ search: "nothing matches this" });
    expect(titles(labels)).toEqual(labels.map((l) => `No matches in ${l}`));
  });

  it("reads No matches in <lane> in every lane a card filter empties", () => {
    CARDS = [card("Task1-a.prompt.md", "Task", "Active")];
    draw({ type: "Bug" });
    expect(titles(labels)).toEqual(labels.map((l) => `No matches in ${l}`));
  });

  it("offers no clear action of its own in a filtered empty lane", () => {
    CARDS = [card("Task1-a.prompt.md", "Task", "Active")];
    draw({ search: "nothing matches this" });
    const board = screen.getByRole("region", { name: "Board" });
    const lane = within(board).getByRole("group", { name: new RegExp(`^${labels[0]},`) });
    expect(within(lane).queryByRole("button", { name: /clear/i })).toBeNull();
  });
});

describe("the room above an empty lane's title", () => {
  it("every lane keeps its sentence's room, Done's empty and hidden, so their empty states start level", () => {
    draw({});
    const lanes = Array.from(document.querySelectorAll('[role="group"]'));
    expect(lanes).toHaveLength(5);
    for (const lane of lanes) {
      const hints = lane.querySelectorAll("[data-lane-hint]");
      expect(hints).toHaveLength(1);
      const hint = hints[0] as HTMLElement;
      const isDone = (lane.getAttribute("aria-label") ?? "").startsWith("Done");
      if (isDone) {
        expect(hint.textContent).toBe("");
        expect(hint.getAttribute("aria-hidden")).toBe("true");
      } else {
        // Clamped or not, the whole sentence is the element's title.
        expect(hint.textContent).not.toBe("");
        expect(hint.getAttribute("title")).toBe(hint.textContent);
      }
      // The sentence's room comes before the lane's empty state or its cards.
      expect(hint.nextElementSibling).not.toBeNull();
    }
  });
});
