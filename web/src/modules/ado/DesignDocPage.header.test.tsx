import { fireEvent, render, screen } from "@testing-library/react";
import { MemoryRouter, Route, Routes } from "react-router";
import { fileLineInMeta, fileLineValue } from "../../shared/fileLineValue.testHelper";
import { DesignDocPage } from "./DesignDocPage";
import type { DesignDocDetail } from "./api.ado";

// A repo's design document: the folder badge, then the shared File line, then the
// rest (the short id, the repository). Read from the Space's ready checkout, the
// line holds the file's path on this machine; read from GitHub, its link.
const copyText = jest.fn().mockResolvedValue(undefined);
jest.mock("../../shared/copyText", () => ({ copyText: (t: string) => copyText(t) }));
jest.mock("../../shared/MarkdownViewer", () => ({
  MarkdownViewer: ({ content }: { content: string }) => <pre>{content}</pre>,
}));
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
    const button = fileLineInMeta(
      screen.getByText("design"),
      screen.getByText("b0a4d1de"),
      "Copy the file path",
    );
    expect(screen.getByText("owner/repo")).toBeTruthy();
    // The control holds the path; no raw path is drawn beside it.
    expect(screen.queryByText("design/x.md")).toBeNull();
    expect(await fileLineValue()).toBe("/clones/repo/design/x.md");
    fireEvent.click(button);
    expect(copyText).toHaveBeenCalledWith("/clones/repo/design/x.md");
    expect(await screen.findByRole("button", { name: "Copied!" })).toBe(button);
  });

  it("holds the GitHub link when it was read from GitHub", async () => {
    open();
    fileLineInMeta(screen.getByText("design"), screen.getByText("b0a4d1de"), "Copy the file link");
    expect(await fileLineValue()).toBe(URL);
  });
});
