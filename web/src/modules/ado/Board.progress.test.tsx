import { render, screen } from "@testing-library/react";
import { MemoryRouter } from "react-router";
import { Board } from "./Board";
import type { PromptInfo } from "./api.ado";

// The checklist bar on the board's card face: named after the card it counts, in the
// words a list row's bar uses, so a run of tiles says which card each bar belongs to.
// The tile's visible count stays its terse n/m.

function card(file: string, name: string, checked: number, total: number): PromptInfo {
  return {
    file,
    id: null,
    type: "Task",
    name,
    linked: false,
    tracker: "none",
    billable: true,
    title: name,
    sprint: "--",
    progress: total > 0 ? `${checked}/${total}` : "--",
    checked,
    total,
    modified: "",
    ado_url: null,
    pr_url: null,
    status: "Active",
  };
}

const prompts = [
  card("Task4-filter.prompt.md", "Filter by linkedness", 2, 3),
  card("Task141-search.prompt.md", "Recipe search", 1, 1),
  card("Task-K7M2-wallet.prompt.md", "Wallet ticket", 0, 0),
];

jest.mock("../../shell/api", () => ({
  // The repository's visibility is the write surfaces' subject, not this one's.
  useGetSpaceVisibilityQuery: () => ({ data: undefined }),
  useRefreshSpaceVisibilityMutation: () => [jest.fn(), { isLoading: false }],
  useGetEnvQuery: () => ({
    data: { tier: 3, tracker: "none", ado: { enabled: false, explicit: false }, config: {} },
  }),
}));
jest.mock("./api.ado", () => {
  const mutation = () => [jest.fn(), { isLoading: false }];
  return {
    useGetStatusQuery: () => ({
      data: { count: prompts.length, prompts },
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

describe("the board's checklist bar", () => {
  it("is named after its card, in the list's checklist words, singular for one item", () => {
    render(
      <MemoryRouter>
        <Board />
      </MemoryRouter>,
    );
    const names = screen.getAllByRole("progressbar").map((bar) => bar.getAttribute("aria-label"));
    expect(names).toEqual([
      "Filter by linkedness: 2 of 3 checklist items completed",
      "Recipe search: 1 of 1 checklist item completed",
    ]);
    expect(
      screen.getByRole("progressbar", {
        name: "Filter by linkedness: 2 of 3 checklist items completed",
      }),
    ).toBeTruthy();
  });

  it("keeps the tile's visible count terse", () => {
    const { container } = render(
      <MemoryRouter>
        <Board />
      </MemoryRouter>,
    );
    const tile = screen
      .getByRole("progressbar", { name: /^Filter by linkedness:/ })
      .closest("[draggable]");
    expect(tile?.textContent).toContain("2/3");
    expect(container.textContent).not.toContain("checklist items completed");
  });
});
