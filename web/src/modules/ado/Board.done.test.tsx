import { fireEvent, render, screen, waitFor } from "@testing-library/react";
import { MemoryRouter } from "react-router";
import { Board } from "./Board";
import type { PromptInfo } from "./api.ado";

// Dropping a card on Done. A Code Review card offers Land (the merge, the work
// item, the archive) with Archive only second; a linked card from any other
// lane archives and says its item stays open; an unlinked card confirms as it
// always did. Every path runs an existing verb through the bridge.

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

let current: PromptInfo = make({});
const archive = jest.fn();
const land = jest.fn();
const answer = (status: string, extra: Record<string, unknown> = {}) => ({
  unwrap: () =>
    Promise.resolve({
      command: "x",
      status,
      exit_code: 0,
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
      data: { count: 1, prompts: [current] },
      isLoading: false,
      isFetching: false,
      isError: false,
      refetch: jest.fn(),
    }),
    useArchivePromptMutation: () => [archive, { isLoading: false }],
    useLandCardMutation: () => [land, { isLoading: false }],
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

function dropOnDone(card: PromptInfo) {
  current = card;
  render(
    <MemoryRouter>
      <Board />
    </MemoryRouter>,
  );
  const done = screen.getByRole("group", { name: /Done, drop a card here/ });
  fireEvent.drop(done, {
    dataTransfer: {
      getData: () => card.file,
      types: ["application/x-toolkit-card"],
    },
  });
}

const inReview = make({ status: "Code Review", pr_url: "https://example.test/pr/1" });

beforeEach(() => {
  archive.mockReset();
  land.mockReset();
});

describe("a Code Review card dropped on Done", () => {
  it("offers Land first and Archive only second, and runs nothing yet", async () => {
    dropOnDone(inReview);
    const dialog = await screen.findByRole("dialog");
    expect(dialog.textContent).toMatch(/Land The work/);
    expect(dialog.textContent).toMatch(/Archive only moves the card; Work item #141 stays open/);
    expect(screen.getByRole("button", { name: "Land" })).toBeTruthy();
    expect(screen.getByRole("button", { name: "Archive only" })).toBeTruthy();
    expect(land).not.toHaveBeenCalled();
    expect(archive).not.toHaveBeenCalled();
  });

  it("Land runs the Land verb with the card's file and says it landed", async () => {
    land.mockReturnValue(answer("success", { command: "Land" }));
    dropOnDone(inReview);
    fireEvent.click(await screen.findByRole("button", { name: "Land" }));
    await waitFor(() => expect(land).toHaveBeenCalledWith({ file: inReview.file }));
    expect(await screen.findByText(/Landed The work/)).toBeTruthy();
    expect(archive).not.toHaveBeenCalled();
  });

  it("shows Land's own refusal, keeps the dialog open, and archives nothing", async () => {
    land.mockReturnValue(
      answer("error", { command: "Land", exit_code: 2, error: "PR #1 has not merged yet." }),
    );
    dropOnDone(inReview);
    fireEvent.click(await screen.findByRole("button", { name: "Land" }));
    expect((await screen.findByRole("alert")).textContent).toMatch(/has not merged yet/);
    expect(archive).not.toHaveBeenCalled();
  });

  it("Archive only runs the Archive verb and never Land", async () => {
    archive.mockReturnValue(answer("success", { command: "Archive" }));
    dropOnDone(inReview);
    fireEvent.click(await screen.findByRole("button", { name: "Archive only" }));
    await waitFor(() => expect(archive).toHaveBeenCalledWith({ file: inReview.file }));
    expect(land).not.toHaveBeenCalled();
  });
});

describe("any other card dropped on Done", () => {
  it.each(["Active", "In Progress"])(
    "a linked %s card says its work item stays open",
    async (status) => {
      dropOnDone(make({ status }));
      const dialog = await screen.findByRole("dialog");
      expect(dialog.textContent).toMatch(/Archive card The work/);
      expect(dialog.textContent).toMatch(/Work item #141 stays open on Azure DevOps\./);
      expect(screen.queryByRole("button", { name: "Land" })).toBeNull();
    },
  );

  it("says issue on a GitHub card", async () => {
    dropOnDone(make({ id: "88", tracker: "github", status: "Active" }));
    expect((await screen.findByRole("dialog")).textContent).toMatch(
      /Issue #88 stays open on GitHub\./,
    );
  });

  it("archives on Submit", async () => {
    archive.mockReturnValue(answer("success", { command: "Archive" }));
    dropOnDone(make({ status: "In Progress" }));
    fireEvent.click(await screen.findByRole("button", { name: "Submit" }));
    await waitFor(() => expect(archive).toHaveBeenCalled());
  });

  it("an unlinked card confirms as it always did, with no stays-open line", async () => {
    dropOnDone(make({ id: "K7M2", linked: false, tracker: "none", ado_url: null }));
    const dialog = await screen.findByRole("dialog");
    expect(dialog.textContent).toMatch(/a card travels one way\./);
    expect(dialog.textContent).not.toMatch(/stays open/);
  });

  it("an unlinked Code Review card has nothing to close, so it archives as before", async () => {
    dropOnDone(make({ id: "K7M2", linked: false, tracker: "none", status: "Code Review" }));
    const dialog = await screen.findByRole("dialog");
    expect(dialog.textContent).toMatch(/Archive card The work/);
    expect(screen.queryByRole("button", { name: "Land" })).toBeNull();
  });
});
