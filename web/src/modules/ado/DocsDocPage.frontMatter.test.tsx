import { render } from "@testing-library/react";
import { MemoryRouter, Route, Routes } from "react-router";
import { DocsDocPage } from "./DocsDocPage";
import {
  expectBareHeader,
  expectBodyOpensWith,
  tableRows,
} from "../../shared/markdownPage.testHelper";

// The docs viewer reads its document's front matter the way the record pages do:
// the tags and the repository lead the table at the top of the body, every other
// key follows them, the document keeps its own H1, and a document with blank lines
// before its front matter keeps it.
jest.mock("./api.ado", () => ({
  useGetDocQuery: () => ({
    data: {
      supported: true,
      repo: "owner/repo",
      path: "docs/GUIDE.md",
      name: "GUIDE.md",
      folder: "docs",
      url: "https://github.com/owner/repo/blob/main/docs/GUIDE.md",
      title: "Guide",
      body: "\n\n---\ntitle: The guide\ndescription: How it goes\ntags: [a, b]\nstatus: ok\n---\n\n# Guide\n\n## One\nText.\n",
    },
    isLoading: false,
    isFetching: false,
    error: undefined,
    refetch: jest.fn(),
  }),
}));

beforeAll(() => {
  Element.prototype.scrollIntoView = jest.fn();
  window.CSS = window.CSS ?? ({} as typeof CSS);
  window.CSS.escape = window.CSS.escape ?? ((v: string) => v);
});

it("draws the tags, the repository, then the other keys, title and description included, in the table", () => {
  render(
    <MemoryRouter initialEntries={["/docs/docs/GUIDE.md"]}>
      <Routes>
        <Route path="/docs/*" element={<DocsDocPage />} />
      </Routes>
    </MemoryRouter>,
  );
  expectBareHeader("Guide");
  expect(tableRows()).toEqual([
    ["tags", "a, b"],
    ["repository", "owner/repo"],
    ["title", "The guide"],
    ["description", "How it goes"],
    ["status", "ok"],
  ]);
  expectBodyOpensWith("Guide");
});
