import { act, fireEvent, render, renderHook, screen, waitFor } from "@testing-library/react";
import type { PromptInfo } from "./api.ado";
import { useArchiveCard } from "./useArchiveCard";

// Archive, from Active Cards' row menu, asks the one question the board's drop on
// Done asks: "Are you sure? Archive card "<title>"?", Cancel or Archive. On
// Archive, a card whose pull request merged is landed (the merge recorded, the
// item closed, the archive); otherwise it is archived. The result line says what
// happened, in the question's words. Cancel runs nothing.

const land = jest.fn();
const archive = jest.fn();
const preview = jest.fn();
jest.mock("./api.ado", () => ({
  useLandCardMutation: () => [land, { isLoading: false }],
  useArchivePromptMutation: () => [archive, { isLoading: false }],
  usePreviewLandMutation: () => [preview, { isLoading: false }],
}));

const card = {
  file: "Task146-a-merged-card.prompt.md",
  id: "146",
  name: "A merged card",
  title: "Task 146: A merged card",
  status: "Code Review",
  linked: true,
  tracker: "ado",
  ado_url: "https://dev.azure.com/o/p/_workitems/edit/146",
  pr_url: "https://example.test/pr/1",
} as PromptInfo;

function answer(status: string, extra: Record<string, unknown> = {}) {
  return {
    unwrap: () =>
      Promise.resolve({
        command: "Land",
        status,
        exit_code: status === "success" ? 0 : 2,
        output: null,
        error: null,
        duration: 1,
        ...extra,
      }),
  };
}

function drawn() {
  const hook = renderHook(() => useArchiveCard());
  act(() => hook.result.current.open(card));
  const view = render(<>{hook.result.current.dialog}</>);
  return { hook, view };
}

beforeEach(() => {
  land.mockReset();
  archive.mockReset();
  preview.mockReset();
});

it('asks Are you sure?, then Archive card "<title>"?, with Cancel and Archive', () => {
  drawn();
  // Named by the question, described by the act: a screen reader hears both.
  const dialog = screen.getByRole("dialog", {
    name: "Are you sure?",
    description: `Archive card "A merged card"?`,
  });
  expect(dialog.textContent).toMatch(/Are you sure\?/);
  expect(dialog.textContent).toMatch(/Archive card "A merged card"\?/);
  expect(screen.getByRole("button", { name: "Cancel" })).toBeTruthy();
  expect(screen.getByRole("button", { name: "Archive" })).toBeTruthy();
  expect(screen.queryByRole("button", { name: /^(Land|Submit|OK|Yes|Confirm)$/ })).toBeNull();
  expect(land).not.toHaveBeenCalled();
  expect(archive).not.toHaveBeenCalled();
  expect(preview).not.toHaveBeenCalled();
});

it("merged: Archive lands the card, and the result line says the item closed", async () => {
  preview.mockReturnValue(answer("success"));
  land.mockReturnValue(answer("success", { output: "[RESULT] close=closed\n" }));
  const { hook } = drawn();
  fireEvent.click(screen.getByRole("button", { name: "Archive" }));
  await waitFor(() =>
    expect(hook.result.current.result).toEqual({
      tone: "success",
      text: `Archived "A merged card". Work item #146 closed.`,
    }),
  );
  expect(preview).toHaveBeenCalledWith({ file: card.file });
  expect(land).toHaveBeenCalledWith({ file: card.file });
  expect(archive).not.toHaveBeenCalled();
  expect(hook.result.current.dialog).toBeNull();
});

it("not merged: Archive archives the card, and the item is said to stay open", async () => {
  preview.mockReturnValue(answer("error", { error: "Pull request #1 is open, not merged." }));
  archive.mockReturnValue(answer("success", { command: "Archive" }));
  const { hook } = drawn();
  fireEvent.click(screen.getByRole("button", { name: "Archive" }));
  await waitFor(() =>
    expect(hook.result.current.result).toEqual({
      tone: "success",
      text: `Archived "A merged card". Work item #146 stays open.`,
    }),
  );
  expect(preview).toHaveBeenCalledWith({ file: card.file });
  expect(archive).toHaveBeenCalledWith({ file: card.file });
  expect(land).not.toHaveBeenCalled();
});

it("a tracker that cannot be asked: Archive archives the card, never Land", async () => {
  preview.mockReturnValue({ unwrap: () => Promise.reject(new Error("no answer")) });
  archive.mockReturnValue(answer("success", { command: "Archive" }));
  const { hook } = drawn();
  fireEvent.click(screen.getByRole("button", { name: "Archive" }));
  await waitFor(() =>
    expect(hook.result.current.result).toEqual({
      tone: "success",
      text: `Archived "A merged card". Work item #146 stays open.`,
    }),
  );
  expect(preview).toHaveBeenCalledWith({ file: card.file });
  expect(archive).toHaveBeenCalledWith({ file: card.file });
  expect(land).not.toHaveBeenCalled();
});

it("a card with no pull request is only archived, and the tracker is not asked", async () => {
  archive.mockReturnValue(answer("success", { command: "Archive" }));
  const hook = renderHook(() => useArchiveCard());
  act(() => hook.result.current.open({ ...card, pr_url: null }));
  render(<>{hook.result.current.dialog}</>);
  fireEvent.click(screen.getByRole("button", { name: "Archive" }));
  await waitFor(() => expect(archive).toHaveBeenCalledWith({ file: card.file }));
  expect(preview).not.toHaveBeenCalled();
  expect(land).not.toHaveBeenCalled();
});

it("a refusal from Land is the result line, in the verb's own words", async () => {
  preview.mockReturnValue(answer("success"));
  land.mockReturnValue(answer("error", { error: "The work item could not be closed." }));
  const { hook } = drawn();
  fireEvent.click(screen.getByRole("button", { name: "Archive" }));
  await waitFor(() => expect(hook.result.current.result?.tone).toBe("error"));
  expect(hook.result.current.result?.text).toMatch(/The work item could not be closed\./);
});

it("Cancel runs nothing", () => {
  const { hook } = drawn();
  fireEvent.click(screen.getByRole("button", { name: "Cancel" }));
  expect(land).not.toHaveBeenCalled();
  expect(archive).not.toHaveBeenCalled();
  expect(hook.result.current.result).toBeNull();
});
