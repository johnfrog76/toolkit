import { render } from "@testing-library/react";
import { MemoryRouter } from "react-router";
import { Board } from "./Board";
import { ShellProvider } from "../../shell/cards";
import type { ShellValue } from "../../shell/cards";
import { cardFilterProjects, useCardFilters } from "../../shell/cardFilters";
import { initialFilters } from "../../shell/filterDefaults";
import type { PromptInfo } from "./api.ado";

// The address reaches the cards: the shell's own hook (useCardFilters, as App.tsx calls
// it) reads the card filters from the address and hands them to the Board through the
// shell's provider, and the Board draws only the cards they keep.

const ENV: {
  tier: number;
  tracker: string;
  ado: { enabled: boolean; explicit: boolean };
  cardTypes: string[];
  config: { projects: { name: string; repo: string }[] };
} = {
  tier: 1,
  tracker: "ado",
  ado: { enabled: true, explicit: false },
  cardTypes: ["Bug", "Task"],
  config: { projects: [{ name: "web", repo: "web" }] },
};
jest.mock("../../shell/api", () => ({
  useGetSpaceVisibilityQuery: () => ({ data: undefined }),
  useRefreshSpaceVisibilityMutation: () => [jest.fn(), { isLoading: false }],
  useGetEnvQuery: () => ({ data: ENV }),
}));

const card = (file: string, title: string, type: string, status: string): PromptInfo => ({
  file,
  id: null,
  type,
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
const CARDS = [
  card("Bug1-a.prompt.md", "Crash on upload", "Bug", "Active"),
  // Linked to a work item in another project, so a Project choice of "web" hides it.
  {
    ...card("Task2-b.prompt.md", "Add retry", "Task", "Active"),
    linked: true,
    ado_url: "https://dev.azure.com/o/api/_workitems/edit/2",
  },
  card("Bug3-c.prompt.md", "Slow search", "Bug", "Code Review"),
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
      <Board />
    </ShellProvider>
  );
}

const shown = (path: string) => {
  const { container } = render(
    <MemoryRouter initialEntries={[path]}>
      <Shell />
    </MemoryRouter>,
  );
  const drawn = Array.from(container.querySelectorAll("[draggable]")).map(
    (el) => el.textContent ?? "",
  );
  return ["Crash on upload", "Add retry", "Slow search"].filter((t) =>
    drawn.some((d) => d.includes(t)),
  );
};

describe("the address reaches the Board's cards", () => {
  it.each<[string, string[]]>([
    ["/board", ["Crash on upload", "Add retry", "Slow search"]],
    ["/board?type=Bug", ["Crash on upload", "Slow search"]],
    ["/board?lane=Active", ["Crash on upload", "Add retry"]],
    ["/board?type=Bug&lane=Active", ["Crash on upload"]],
    // A value the Space cannot name hides nothing.
    ["/board?type=Bogus&lane=Bogus&project=Nope", ["Crash on upload", "Add retry", "Slow search"]],
    ["/board?project=web", ["Crash on upload", "Slow search"]],
  ])("%s draws %j", (path, want) => {
    expect(shown(path)).toEqual(want);
  });

  // Project is an Azure DevOps axis: a GitHub Space that declares the same project offers
  // no Project axis, so the address's project reads as All and hides no card.
  it("on a GitHub Space a declared project in the address hides no card", () => {
    ENV.tracker = "github";
    try {
      expect(shown("/board?project=web")).toEqual(["Crash on upload", "Add retry", "Slow search"]);
    } finally {
      ENV.tracker = "ado";
    }
  });
});
