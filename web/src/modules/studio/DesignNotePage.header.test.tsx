import { fireEvent, render, screen } from "@testing-library/react";
import { MemoryRouter, Route, Routes } from "react-router";
import { fileLineInMeta, fileLineValue } from "../../shared/fileLineValue.testHelper";
import { DesignNotePage } from "./DesignNotePage";
import type { DesignNoteDetail } from "./api.studio";

// A hub design note's header: the kind badge, then the shared File line holding
// the note's absolute path on this machine, then the rest (the short id, the
// Space). The control replaces the hub-relative path; with no path from the agent
// there is no line, and the hub-relative path is drawn instead.
const copyText = jest.fn().mockResolvedValue(undefined);
jest.mock("../../shared/copyText", () => ({ copyText: (t: string) => copyText(t) }));
jest.mock("../../shared/MarkdownViewer", () => ({
  MarkdownViewer: ({ content }: { content: string }) => <pre>{content}</pre>,
}));
jest.mock("../../shell/api", () => ({
  useGetEnvQuery: () => ({
    data: { config: { spaces: [{ slug: "board", name: "The Board" }] } },
  }),
}));
jest.mock("../ado/api.ado", () => ({
  useGetIssueDetailQuery: () => ({ data: undefined }),
}));
const note: { data: DesignNoteDetail } = {
  data: {
    name: "board-ideas.md",
    title: "Board ideas",
    description: "",
    space: "board",
    thread: "https://github.com/owner/repo/issues/9",
    thread_number: 9,
    thread_repo: "owner/repo",
    thread_space: "",
    path: "design/board-ideas.md",
    kind: "note",
    archived: false,
    body: "# Board ideas",
  },
};
jest.mock("./api.studio", () => ({
  useGetDesignNoteQuery: () => ({
    data: note.data,
    isLoading: false,
    isFetching: false,
    error: undefined,
    refetch: jest.fn(),
  }),
  useRunPromoteDesignMutation: () => [jest.fn(), { isLoading: false }],
}));

const open = () =>
  render(
    <MemoryRouter initialEntries={["/studio/design/board-ideas.md"]}>
      <Routes>
        <Route path="/studio/design/*" element={<DesignNotePage />} />
      </Routes>
    </MemoryRouter>,
  );

afterEach(() => {
  delete note.data.file_path;
  copyText.mockClear();
});

describe("the design note page header", () => {
  it("reads: the kind badge, the shared copy control, then the rest", async () => {
    note.data.file_path = "/hub/design/board-ideas.md";
    open();
    expect(screen.getByRole("heading", { level: 1, name: "Board ideas" })).toBeTruthy();
    const button = fileLineInMeta(
      screen.getByText("design note"),
      screen.getByText("for The Board"),
      "Copy the file path",
    );
    // The control replaces the raw path: no hub-relative path beside it.
    expect(screen.queryByText("design/board-ideas.md")).toBeNull();
    expect(await fileLineValue()).toBe("/hub/design/board-ideas.md");
    fireEvent.click(button);
    expect(copyText).toHaveBeenCalledWith("/hub/design/board-ideas.md");
    expect(await screen.findByRole("button", { name: "Copied!" })).toBe(button);
  });

  it("with no path from the agent: no File line, and the hub-relative path instead", () => {
    open();
    expect(screen.getByText("design/board-ideas.md")).toBeTruthy();
    expect(screen.queryByTestId("file-path")).toBeNull();
    expect(screen.getByText("design note")).toBeTruthy();
  });
});
