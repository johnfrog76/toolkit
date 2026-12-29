import { act, fireEvent, render, screen } from "@testing-library/react";
import { MemoryRouter, Route, Routes } from "react-router";
import { BRIDGE } from "../../shell/consts";
import { DesignNotePage, promotedSaid } from "./DesignNotePage";
import type { DesignNoteDetail } from "./api.studio";

// Promote asks the house question: "Are you sure?", then the act as a question
// naming the note, with the one sentence that says it reaches outside the note
// (an issue opens in the Space's repository), and Cancel and Promote. The result
// line afterwards says what happened, in the same words.
jest.mock("../../shared/MarkdownViewer", () =>
  jest.requireActual("../../shared/markdownPage.testHelper"),
);
jest.mock("../../shell/api", () => ({
  useGetEnvQuery: () => ({
    data: {
      tracker: "github",
      config: { activeSpace: "board", spaces: [{ slug: "board", name: "The Board" }] },
    },
  }),
}));
jest.mock("../ado/api.ado", () => ({
  useGetIssueDetailQuery: () => ({ data: undefined }),
}));
const note: DesignNoteDetail = {
  name: "search-bar.md",
  title: "Search bar",
  description: "",
  space: "board",
  thread: "",
  thread_number: 0,
  thread_repo: "",
  thread_space: "",
  path: "design/search-bar.md",
  kind: "note",
  archived: false,
  body: "# Search bar",
};
const promote = jest.fn();
jest.mock("./api.studio", () => ({
  useGetDesignNoteQuery: () => ({
    data: note,
    isLoading: false,
    isFetching: false,
    error: undefined,
    refetch: jest.fn(),
  }),
  useRunPromoteDesignMutation: () => [promote, { isLoading: false }],
}));

const open = () =>
  render(
    <MemoryRouter initialEntries={["/studio/design/search-bar.md"]}>
      <Routes>
        <Route path="/studio/design/*" element={<DesignNotePage />} />
      </Routes>
    </MemoryRouter>,
  );

beforeEach(() => promote.mockReset());

describe("promoting a design note", () => {
  it('asks Are you sure?, Promote note "<title>"?, says where the issue opens, Cancel and Promote', () => {
    open();
    fireEvent.click(screen.getByRole("button", { name: "Promote" }));
    const dialog = screen.getByRole("dialog");
    expect(dialog.textContent).toMatch(/^Are you sure\?/);
    expect(dialog.textContent).toMatch(
      /Promote note "Search bar"\? It opens an issue in The Board\./,
    );
    expect(screen.getByRole("button", { name: "Cancel" })).toBeTruthy();
    expect(screen.getAllByRole("button", { name: "Promote" }).length).toBeGreaterThan(0);
    expect(promote).not.toHaveBeenCalled();
  });

  it("the result line says what happened, in the question's words", async () => {
    promote.mockReturnValue({
      unwrap: () =>
        Promise.resolve({
          command: "NewItem",
          status: "success",
          exit_code: 0,
          output: "Opened https://github.com/o/r/issues/12",
          error: null,
          duration: 1,
        }),
    });
    open();
    fireEvent.click(screen.getByRole("button", { name: "Promote" }));
    const dialog = screen.getByRole("dialog");
    const buttons = Array.from(dialog.querySelectorAll("button")).filter(
      (b) => b.textContent === "Promote",
    );
    await act(async () => {
      fireEvent.click(buttons[0]);
    });
    expect(
      screen.getByText(`Promoted note "Search bar". It opened issue #12 in The Board.`),
    ).toBeTruthy();
  });

  it.each([
    ["a URL", "Opened https://github.com/o/r/issues/12", "issue #12"],
    ["a number", "[+] Created: issue #41 -- Search bar", "issue #41"],
    ["nothing readable", "done", "an issue"],
    ["no output", null, "an issue"],
  ])("names the issue where the verb's line does: %s", (_why, output, said) => {
    expect(promotedSaid("Search bar", "The Board", output)).toBe(
      `Promoted note "Search bar". It opened ${said} in The Board.`,
    );
  });

  it.each([
    ["a stated refusal is told plainly, as a status", BRIDGE.refusalExitCode, "status"],
    ["a failure is an alert", 1, "alert"],
  ])("a Promote that did not happen: %s", async (_why, code, shown) => {
    promote.mockReturnValue({
      unwrap: () =>
        Promise.resolve({
          command: "NewItem",
          status: "error",
          exit_code: code,
          output: "Error: Already promoted.\nHint:  Open the thread.\n",
          error: "Already promoted.",
          duration: 1,
        }),
    });
    open();
    fireEvent.click(screen.getByRole("button", { name: "Promote" }));
    const dialog = screen.getByRole("dialog");
    const buttons = Array.from(dialog.querySelectorAll("button")).filter(
      (b) => b.textContent === "Promote",
    );
    await act(async () => {
      fireEvent.click(buttons[0]);
    });
    expect(screen.getByRole(shown).textContent).toContain("Already promoted.");
    if (shown === "status") expect(screen.queryByRole("alert")).toBeNull();
    else expect(screen.getByRole("status").textContent).toBe("");
  });
});
