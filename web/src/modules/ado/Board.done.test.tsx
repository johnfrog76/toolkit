import { fireEvent, render, screen, waitFor } from "@testing-library/react";
import { MemoryRouter } from "react-router";
import { Board } from "./Board";
import type { PromptInfo } from "./api.ado";

// Dropping a card on Done: one question for every card -- "Are you sure?
// Archive card "<title>"?", Cancel or Archive. On Archive, a card with a pull
// request asks Land -WhatIf whether it merged: merged, Land runs (the merge
// recorded, the item closed, the archive); otherwise Archive runs. The board's
// result line says what became of the item. Every path runs an existing verb
// through the bridge.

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
const preview = jest.fn();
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
    usePreviewLandMutation: () => [preview, { isLoading: false }],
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
  preview.mockReset();
});

const pressArchive = async () =>
  fireEvent.click(await screen.findByRole("button", { name: "Archive" }));

describe("the question a drop on Done asks", () => {
  it.each(["Active", "In Progress", "Code Review"])(
    "is the same for a %s card, and runs nothing yet",
    async (status) => {
      dropOnDone(
        make({ status, pr_url: status === "Code Review" ? "https://example.test/pr/1" : null }),
      );
      const dialog = await screen.findByRole("dialog");
      expect(dialog.textContent).toMatch(/Are you sure\?/);
      expect(dialog.textContent).toMatch(/Archive card "The work"\?/);
      expect(screen.getAllByRole("button").map((b) => b.textContent)).toEqual(
        expect.arrayContaining(["Cancel", "Archive"]),
      );
      expect(screen.queryByRole("button", { name: /^Land$|Archive only|and archive/ })).toBeNull();
      expect(preview).not.toHaveBeenCalled();
      expect(land).not.toHaveBeenCalled();
      expect(archive).not.toHaveBeenCalled();
    },
  );

  it("Cancel runs nothing", async () => {
    dropOnDone(inReview);
    fireEvent.click(await screen.findByRole("button", { name: "Cancel" }));
    await waitFor(() => expect(screen.queryByRole("dialog")).toBeNull());
    expect(preview).not.toHaveBeenCalled();
    expect(land).not.toHaveBeenCalled();
    expect(archive).not.toHaveBeenCalled();
  });
});

describe("Archive on a card with a pull request", () => {
  it("merged: asks Land -WhatIf, then Land runs, never Archive, and the item is said closed", async () => {
    preview.mockReturnValue(answer("success", { command: "Land" }));
    land.mockReturnValue(answer("success", { command: "Land", output: "[RESULT] close=closed\n" }));
    dropOnDone(inReview);
    await pressArchive();
    await waitFor(() => expect(land).toHaveBeenCalledWith({ file: inReview.file }));
    expect(preview).toHaveBeenCalledWith({ file: inReview.file });
    expect(archive).not.toHaveBeenCalled();
    expect(await screen.findByText(`Archived "The work". Work item #141 closed.`)).toBeTruthy();
    await waitFor(() => expect(screen.queryByRole("dialog")).toBeNull());
  });

  it("not merged: Archive runs, never Land, and the item is said to stay open", async () => {
    preview.mockReturnValue(
      answer("error", {
        command: "Land",
        exit_code: 2,
        error: "Pull request #1 is open, not merged.",
      }),
    );
    archive.mockReturnValue(answer("success", { command: "Archive" }));
    dropOnDone(inReview);
    await pressArchive();
    await waitFor(() => expect(archive).toHaveBeenCalledWith({ file: inReview.file }));
    expect(land).not.toHaveBeenCalled();
    expect(await screen.findByText(`Archived "The work". Work item #141 stays open.`)).toBeTruthy();
  });

  it("a tracker that cannot be asked: Archive runs, never Land", async () => {
    preview.mockReturnValue({ unwrap: () => Promise.reject(new Error("no answer")) });
    archive.mockReturnValue(answer("success", { command: "Archive" }));
    dropOnDone(inReview);
    await pressArchive();
    await waitFor(() => expect(archive).toHaveBeenCalledWith({ file: inReview.file }));
    expect(land).not.toHaveBeenCalled();
  });

  it("a refusal from Land itself, after a merged answer, is shown and nothing else runs", async () => {
    preview.mockReturnValue(answer("success", { command: "Land" }));
    land.mockReturnValue(
      answer("error", {
        command: "Land",
        exit_code: 2,
        error: "The work item could not be closed.",
      }),
    );
    dropOnDone(inReview);
    await pressArchive();
    expect(await screen.findByText(/The work item could not be closed\./)).toBeTruthy();
    expect(archive).not.toHaveBeenCalled();
  });

  // Land can run and still skip the close. The result line then says so, in
  // Land's own words from its [RESULT] line, and never that the item closed.
  const landed = (closeLine: string, skipped: string) =>
    answer("success", {
      command: "Land",
      output: [
        "[1/3] Recorded in Task141-the-work.prompt.md: - abc1234 #1 squash-merged to main 2026-12-08",
        skipped,
        "[3/3] Archiving Task141-the-work.prompt.md through tkArchive...",
        "",
        "[+] Landed Task141-the-work.prompt.md -- abc1234, pull request 1.",
        closeLine,
        "",
      ].join("\n"),
    });

  it("a Space with no tracker: the item is not said closed, Land says why", async () => {
    preview.mockReturnValue(answer("success", { command: "Land" }));
    land.mockReturnValue(
      landed(
        "[RESULT] close=skipped reason=this Space has no tracker, so there is no issue to close",
        "[2/3] Skipped: this Space has no tracker, so there is no issue to close.",
      ),
    );
    dropOnDone(inReview);
    await pressArchive();
    expect(
      await screen.findByText(
        `Archived "The work". This Space has no tracker, so there is no issue to close.`,
      ),
    ).toBeTruthy();
    expect(screen.queryByText(/closed\.$/)).toBeNull();
  });

  it("an item already closed: the item is not said closed again, Land says it already was", async () => {
    preview.mockReturnValue(answer("success", { command: "Land" }));
    land.mockReturnValue(
      landed(
        "[RESULT] close=skipped reason=work item #141 is already closed",
        "[2/3] Skipped: work item #141 is already closed.",
      ),
    );
    dropOnDone(inReview);
    await pressArchive();
    expect(
      await screen.findByText(`Archived "The work". Work item #141 is already closed.`),
    ).toBeTruthy();
    expect(screen.queryByText(`Archived "The work". Work item #141 closed.`)).toBeNull();
  });

  it("says issue, in GitHub's own word", async () => {
    preview.mockReturnValue(answer("success", { command: "Land" }));
    land.mockReturnValue(answer("success", { command: "Land", output: "[RESULT] close=closed\n" }));
    const gh = make({
      status: "Code Review",
      pr_url: "https://example.test/pr/1",
      id: "88",
      tracker: "github",
      ado_url: "https://github.com/o/r/issues/88",
    });
    dropOnDone(gh);
    await pressArchive();
    expect(await screen.findByText(`Archived "The work". Issue #88 closed.`)).toBeTruthy();
  });
});

describe("Archive on a card with no pull request", () => {
  it("never asks the tracker: Archive runs, and a linked card's item is said to stay open", async () => {
    archive.mockReturnValue(answer("success", { command: "Archive" }));
    const card = make({ status: "In Progress" });
    dropOnDone(card);
    await pressArchive();
    await waitFor(() => expect(archive).toHaveBeenCalledWith({ file: card.file }));
    expect(preview).not.toHaveBeenCalled();
    expect(land).not.toHaveBeenCalled();
    expect(await screen.findByText(`Archived "The work". Work item #141 stays open.`)).toBeTruthy();
  });

  it("an unlinked card says only that it was archived", async () => {
    archive.mockReturnValue(answer("success", { command: "Archive" }));
    const card = make({ id: "K7M2", linked: false, tracker: "none", ado_url: null });
    dropOnDone(card);
    await pressArchive();
    expect(await screen.findByText(`Archived "The work".`)).toBeTruthy();
  });

  it("a linked short-id card names the item by its link's number, never its id", async () => {
    archive.mockReturnValue(answer("success", { command: "Archive" }));
    const card = make({
      id: "K7M2",
      tracker: "github",
      status: "Active",
      ado_url: "https://github.com/o/r/issues/88",
    });
    dropOnDone(card);
    await pressArchive();
    expect(await screen.findByText(`Archived "The work". Issue #88 stays open.`)).toBeTruthy();
  });

  it("an agent that does not answer archives nothing and says so", async () => {
    archive.mockReturnValue({ unwrap: () => Promise.reject(new Error("down")) });
    dropOnDone(make({ status: "Active" }));
    await pressArchive();
    expect(
      await screen.findByText(/Could not reach the agent\. Nothing was archived\./),
    ).toBeTruthy();
  });
});

describe("the lanes, on the shared drop target", () => {
  const drag = (types: string[]) => ({ dataTransfer: { types, getData: () => current.file } });

  it("a card dragged over Done lights it, and moving over its children does not put it out", () => {
    current = inReview;
    render(
      <MemoryRouter>
        <Board />
      </MemoryRouter>,
    );
    const done = screen.getByRole("group", { name: /Done, drop a card here/ });
    const child = done.firstElementChild as HTMLElement;
    fireEvent.dragEnter(done, drag(["application/x-toolkit-card"]));
    fireEvent.dragOver(done, drag(["application/x-toolkit-card"]));
    expect(done.hasAttribute("data-over")).toBe(true);
    // Into a child, then out of the lane's own box: the count keeps it lit.
    fireEvent.dragEnter(child, drag(["application/x-toolkit-card"]));
    fireEvent.dragLeave(done, drag(["application/x-toolkit-card"]));
    expect(done.hasAttribute("data-over")).toBe(true);
    fireEvent.dragLeave(child, drag(["application/x-toolkit-card"]));
    expect(done.hasAttribute("data-over")).toBe(false);
  });

  it("a lane never takes a drag of another kind, such as Triage's issue card", () => {
    current = inReview;
    render(
      <MemoryRouter>
        <Board />
      </MemoryRouter>,
    );
    const done = screen.getByRole("group", { name: /Done, drop a card here/ });
    fireEvent.dragEnter(done, drag(["application/x-toolkit-issue"]));
    fireEvent.dragOver(done, drag(["application/x-toolkit-issue"]));
    expect(done.hasAttribute("data-over")).toBe(false);
    fireEvent.drop(done, drag(["application/x-toolkit-issue"]));
    expect(screen.queryByRole("dialog")).toBeNull();
  });
});
