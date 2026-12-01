import { fireEvent, render, screen } from "@testing-library/react";
import { MemoryRouter, Route, Routes } from "react-router";
import { fileLineValue } from "../../shared/fileLineValue.testHelper";
import {
  expectBareHeader,
  fileLineUnderTitle,
  tableRows,
} from "../../shared/markdownPage.testHelper";
import { DesignNotePage } from "./DesignNotePage";
import type { DesignNoteDetail } from "./api.studio";

// A hub design note's header: the title, the shared File line holding the note's
// absolute path on this machine, and the controls. The kind and the Space are rows
// of the table at the top of the body; with no path from the agent there is no
// line, and the hub-relative path is a row instead.
const copyText = jest.fn().mockResolvedValue(undefined);
jest.mock("../../shared/copyText", () => ({ copyText: (t: string) => copyText(t) }));
jest.mock("../../shared/MarkdownViewer", () =>
  jest.requireActual("../../shared/markdownPage.testHelper"),
);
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
  it("reads: the title and the shared copy control; the kind and the Space are rows", async () => {
    note.data.file_path = "/hub/design/board-ideas.md";
    open();
    expectBareHeader("Board ideas");
    const button = fileLineUnderTitle("Copy the file path");
    expect(tableRows()).toEqual([
      ["kind", "design note"],
      ["for", "The Board"],
    ]);
    // The control replaces the raw path: no hub-relative path beside it.
    expect(screen.queryByText("design/board-ideas.md")).toBeNull();
    expect(await fileLineValue()).toBe("/hub/design/board-ideas.md");
    fireEvent.click(button);
    expect(copyText).toHaveBeenCalledWith("/hub/design/board-ideas.md");
    expect(await screen.findByRole("button", { name: "Copied!" })).toBe(button);
  });

  it("with no path from the agent: no File line, and the hub-relative path as a row", () => {
    open();
    expectBareHeader("Board ideas");
    expect(screen.queryByTestId("file-path")).toBeNull();
    expect(tableRows()).toEqual([
      ["kind", "design note"],
      ["path", "design/board-ideas.md"],
      ["for", "The Board"],
    ]);
  });

  it("an archived spec says both in its kind row", () => {
    note.data.kind = "spec";
    note.data.archived = true;
    open();
    expect(tableRows()[0]).toEqual(["kind", "spec, archived"]);
    note.data.kind = "note";
    note.data.archived = false;
  });
});
