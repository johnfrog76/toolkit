import { fireEvent, render, screen } from "@testing-library/react";
import { MemoryRouter, Route, Routes } from "react-router";
import { fileLineValue } from "../../shared/fileLineValue.testHelper";
import {
  expectBareHeader,
  fileLineUnderTitle,
  tableRows,
} from "../../shared/markdownPage.testHelper";
import { DesignDocPage } from "./DesignDocPage";
import type { DesignDocDetail } from "./api.ado";

// A repo's design document: the header is the title, the shared File line and the
// controls; the folder, the id and the repository are rows of the table at the
// top of the body. Read from the Space's ready checkout, the line holds the file's
// path on this machine; read from GitHub, its link.
const copyText = jest.fn().mockResolvedValue(undefined);
jest.mock("../../shared/copyText", () => ({ copyText: (t: string) => copyText(t) }));
jest.mock("../../shared/MarkdownViewer", () =>
  jest.requireActual("../../shared/markdownPage.testHelper"),
);
const URL = "https://github.com/owner/repo/blob/main/design/x.md";
const doc = {
  data: {
    supported: true,
    repo: "owner/repo",
    folder: "design",
    name: "x.md",
    path: "design/x.md",
    url: URL,
    title: "The board",
    description: "",
    thread: "",
    thread_number: null,
    thread_repo: "",
    id: "b0a4d1de-5c3e-4f7a-8b21-9d0e6f3a2c11",
    body: "# The board",
  } as unknown as DesignDocDetail,
};
jest.mock("./api.ado", () => ({
  useGetDesignDocQuery: () => ({
    data: doc.data,
    isLoading: false,
    isFetching: false,
    error: undefined,
    refetch: jest.fn(),
  }),
  useGetIssueDetailQuery: () => ({ data: undefined }),
}));

const open = () =>
  render(
    <MemoryRouter initialEntries={["/design/design/x.md"]}>
      <Routes>
        <Route path="/design/:folder/:name" element={<DesignDocPage />} />
      </Routes>
    </MemoryRouter>,
  );

afterEach(() => {
  delete doc.data.file_path;
  copyText.mockClear();
});

describe("the design document page header", () => {
  it("holds the file's path on this machine when it was read from the checkout", async () => {
    doc.data.file_path = "/clones/repo/design/x.md";
    open();
    expectBareHeader(doc.data.title);
    const button = fileLineUnderTitle("Copy the file path");
    const rows = Object.fromEntries(tableRows());
    expect(rows.folder).toBe("design");
    expect(rows.repository).toBe("owner/repo");
    // The control holds the path; no raw path is drawn beside it.
    expect(screen.queryByText("design/x.md")).toBeNull();
    expect(await fileLineValue()).toBe("/clones/repo/design/x.md");
    fireEvent.click(button);
    expect(copyText).toHaveBeenCalledWith("/clones/repo/design/x.md");
    expect(await screen.findByRole("button", { name: "Copied!" })).toBe(button);
  });

  it("holds the GitHub link when it was read from GitHub", async () => {
    open();
    expectBareHeader(doc.data.title);
    fileLineUnderTitle("Copy the file link");
    expect(await fileLineValue()).toBe(URL);
  });
});
