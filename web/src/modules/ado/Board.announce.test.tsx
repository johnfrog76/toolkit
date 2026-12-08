import { act, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import { MemoryRouter } from "react-router";
import { Board } from "./Board";
import type { PromptInfo } from "./api.ado";
import { announced, resetCardActionOutcome } from "../../shared/cardActionOutcome";

// A card's act from its menu on the board is said once, in the move's own word,
// by the one live region -- and the board's own result line, still shown, is not
// read a second time. Focus is kept: the moved card's trigger in its new lane,
// the next card when one was archived, the lane's heading when none is left. A
// drop is not a menu's act: its line is read as before, and nothing more is said.

function make(over: Partial<PromptInfo>): PromptInfo {
  return {
    file: "Task141-the-work.prompt.md",
    id: "141",
    type: "Task",
    name: "The work",
    linked: true,
    tracker: "ado",
    billable: true,
    title: "Task 141: The work",
    sprint: "--",
    progress: "--",
    checked: 0,
    total: 0,
    modified: "",
    ado_url: "https://dev.azure.com/o/p/_workitems/edit/141",
    pr_url: null,
    status: "Active",
    ...over,
  };
}

let cards: PromptInfo[] = [];
const archive = jest.fn();
const move = jest.fn();
const answer = (status: string, extra: Record<string, unknown> = {}) => ({
  unwrap: () =>
    Promise.resolve({
      command: "Move",
      status,
      exit_code: status === "success" ? 0 : 2,
      output: null,
      error: null,
      duration: 1,
      ...extra,
    }),
});

jest.mock("../../shell/api", () => ({
  useGetSpaceVisibilityQuery: () => ({ data: undefined }),
  useRefreshSpaceVisibilityMutation: () => [jest.fn(), { isLoading: false }],
  useGetEnvQuery: () => ({
    data: { tier: 1, tracker: "ado", ado: { enabled: true, explicit: false }, config: {} },
  }),
}));
jest.mock("./api.ado", () => {
  const mutation = () => [jest.fn(), { isLoading: false }];
  return {
    useGetStatusQuery: () => ({
      data: { count: cards.length, prompts: cards },
      isLoading: false,
      isFetching: false,
      isError: false,
      refetch: jest.fn(),
    }),
    useArchivePromptMutation: () => [archive, { isLoading: false }],
    useLandCardMutation: mutation,
    usePreviewLandMutation: mutation,
    useMoveCardMutation: () => [move, { isLoading: false }],
    useSetBillableMutation: mutation,
    useWriteConfigMutation: mutation,
    useCreatePromptMutation: mutation,
    useUploadAssetMutation: mutation,
    useCreatePRMutation: mutation,
    useResolveBugMutation: mutation,
    useCreateAdoItemMutation: mutation,
  };
});

const one = make({});
const two = make({ file: "Task142-more.prompt.md", id: "142", name: "More" });

const board = () => (
  <MemoryRouter>
    <Board />
  </MemoryRouter>
);
const lane = (name: string) => screen.getByRole("group", { name: new RegExp(`^${name},`) });
const trigger = (card: PromptInfo) =>
  screen.getByRole("button", { name: `Actions for ${card.name}` });

async function pick(card: PromptInfo, item: string) {
  fireEvent.click(trigger(card));
  await act(async () => {
    fireEvent.click(await screen.findByRole("menuitem", { name: item }));
  });
}

beforeEach(() => {
  archive.mockReset();
  move.mockReset();
  resetCardActionOutcome();
});

describe("a card's act from its menu, on the board", () => {
  it("Move to: said once in its word, the line shown silent, focus on the card in its new lane", async () => {
    cards = [one, two];
    move.mockReturnValue(answer("success"));
    const { rerender } = render(board());
    await pick(one, "Move to In Progress");
    expect(move).toHaveBeenCalledWith({ file: one.file, to: "In Progress" });
    // The re-read moves the card.
    cards = [{ ...one, status: "In Progress" }, two];
    rerender(board());
    await waitFor(() => expect(announced()).toBe("Moved to In Progress"));
    const line = await screen.findByText(`Moved ${one.file}`);
    expect(line.closest("[role]")).toBeNull();
    await waitFor(() => expect(document.activeElement).toBe(trigger(one)));
    expect(within(lane("In Progress")).getByText("The work")).toBeTruthy();
  });

  it("a refused Move: Not and the verb's sentence, said once; the card stays", async () => {
    cards = [one];
    move.mockReturnValue(answer("error", { error: "The card is locked." }));
    render(board());
    await pick(one, "Move to In Progress");
    // The reason is the sentence the line shows, the verb's own.
    await waitFor(() =>
      expect(announced()).toBe("Not moved to In Progress. ✗ Failed: The card is locked."),
    );
    // Shown on the board, and said by the one live region: no second reading.
    expect(screen.getAllByText(/The card is locked\./)).toHaveLength(2);
    expect(screen.queryByRole("alert")).toBeNull();
    expect(within(lane("Active")).getByText("The work")).toBeTruthy();
  });

  it("Archive: said once, and focus on the next card in the lane, then the lane's heading", async () => {
    cards = [one, two];
    archive.mockReturnValue(answer("success", { command: "Archive" }));
    const { rerender } = render(board());
    await pick(one, "Archive (move to Done)");
    await act(async () => {
      fireEvent.click(await screen.findByRole("button", { name: "Archive" }));
    });
    expect(archive).toHaveBeenCalledWith({ file: one.file });
    cards = [two];
    rerender(board());
    await waitFor(() => expect(announced()).toBe("Archived"));
    await waitFor(() => expect(document.activeElement).toBe(trigger(two)));

    archive.mockReturnValue(answer("success", { command: "Archive" }));
    await pick(two, "Archive (move to Done)");
    await act(async () => {
      fireEvent.click(await screen.findByRole("button", { name: "Archive" }));
    });
    cards = [];
    rerender(board());
    const heading = within(lane("Active")).getByRole("heading", { name: "Active" });
    await waitFor(() => expect(document.activeElement).toBe(heading));
  });

  it("a drop is not a menu's act: its line is read as before, and nothing more is said", async () => {
    cards = [one];
    move.mockReturnValue(answer("success"));
    render(board());
    await act(async () => {
      fireEvent.drop(lane("In Progress"), {
        dataTransfer: { getData: () => one.file, types: ["application/x-toolkit-card"] },
      });
    });
    expect(move).toHaveBeenCalledWith({ file: one.file, to: "In Progress" });
    expect((await screen.findByRole("status")).textContent).toContain(`Moved ${one.file}`);
    expect(announced()).toBe("");
  });
});
