import { fireEvent, render, screen } from "@testing-library/react";
import { fileLineInMeta, fileLineValue } from "../../shared/fileLineValue.testHelper";
import { MemoryRouter, Route, Routes } from "react-router";
import { DocsDocPage } from "./DocsDocPage";

// The docs viewer wears the house header: back, the title as the h1, then the
// meta row -- the repository where a kind badge would stand, then the shared File
// line (the path on this machine where the Space's checkout holds the document,
// else its link) in place of the repo-relative path -- and refresh then github.com last.
jest.mock("../../shared/MarkdownViewer", () => ({
  MarkdownViewer: ({ content }: { content: string }) => <pre>{content}</pre>,
}));
const copyText = jest.fn().mockResolvedValue(undefined);
jest.mock("../../shared/copyText", () => ({ copyText: (t: string) => copyText(t) }));
// The agent answers `file_path` only where the Space's checkout is ready here
// and holds the document; a test sets it to see the File line take it.
const local: { file_path?: string; url?: string } = {};
jest.mock("./api.ado", () => ({
  useGetDocQuery: () => ({
    data: {
      supported: true,
      repo: "owner/repo",
      path: "docs/CONFIGURATION.md",
      name: "CONFIGURATION.md",
      folder: "docs",
      url: "https://github.com/owner/repo/blob/main/docs/CONFIGURATION.md",
      title: "Configuration",
      body: "# Configuration",
      ...local,
    },
    isLoading: false,
    isFetching: false,
    error: undefined,
    refetch: jest.fn(),
  }),
}));

const open = () =>
  render(
    <MemoryRouter initialEntries={["/docs/docs/CONFIGURATION.md"]}>
      <Routes>
        <Route path="/docs/*" element={<DocsDocPage />} />
      </Routes>
    </MemoryRouter>,
  );

beforeEach(() => {
  delete local.file_path;
  delete local.url;
  copyText.mockClear();
});

describe("the docs page header", () => {
  it("with no checkout here: the repository, then the shared control holding the link", async () => {
    open();
    expect(screen.getByRole("heading", { level: 1, name: "Configuration" })).toBeTruthy();
    fileLineInMeta(screen.getByText("owner/repo"), null, "Copy the file link");
    expect(screen.queryByText("docs/CONFIGURATION.md")).toBeNull();
    expect(await fileLineValue()).toBe(
      "https://github.com/owner/repo/blob/main/docs/CONFIGURATION.md",
    );
    fireEvent.click(screen.getByRole("button", { name: "Copy the file link" }));
    expect(copyText).toHaveBeenCalledWith(
      "https://github.com/owner/repo/blob/main/docs/CONFIGURATION.md",
    );
  });

  it("with the checkout here: the repository, then the shared control holding the path", async () => {
    local.file_path = "/clones/repo/docs/CONFIGURATION.md";
    open();
    const button = fileLineInMeta(screen.getByText("owner/repo"), null, "Copy the file path");
    expect(screen.queryByText("docs/CONFIGURATION.md")).toBeNull();
    expect(await fileLineValue()).toBe("/clones/repo/docs/CONFIGURATION.md");
    fireEvent.click(button);
    expect(copyText).toHaveBeenCalledWith("/clones/repo/docs/CONFIGURATION.md");
    expect(await screen.findByRole("button", { name: "Copied!" })).toBe(button);
  });

  it("with no address at all: no File line, and the repo-relative path instead", () => {
    local.url = "";
    open();
    expect(screen.queryByTestId("file-path")).toBeNull();
    expect(screen.getByText("docs/CONFIGURATION.md")).toBeTruthy();
  });

  it("puts refresh before the github.com link, which is last", () => {
    open();
    const refresh = screen.getByTitle("Refresh");
    const github = screen.getByTitle("Open on GitHub");
    expect(refresh.compareDocumentPosition(github) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
  });
});
