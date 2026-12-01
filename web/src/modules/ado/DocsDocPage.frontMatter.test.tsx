import { render, screen, within } from "@testing-library/react";
import { MemoryRouter, Route, Routes } from "react-router";
import { DocsDocPage } from "./DocsDocPage";

// The docs viewer reads its document's front matter the way the record pages do:
// the tags are a row in the header, every other key is a table at the top of the
// body, and a document with blank lines before its front matter keeps it.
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

it("draws the tags in the header and the other keys, title and description included, in the table", () => {
  render(
    <MemoryRouter initialEntries={["/docs/docs/GUIDE.md"]}>
      <Routes>
        <Route path="/docs/*" element={<DocsDocPage />} />
      </Routes>
    </MemoryRouter>,
  );
  const list = within(screen.getByTestId("detail-header")).getByRole("list", { name: "Tags" });
  expect(Array.from(list.querySelectorAll("li")).map((li) => li.textContent)).toEqual(["a", "b"]);
  const rows = within(screen.getByRole("table", { name: "Front matter" })).getAllByRole("row");
  expect(rows.map((r) => r.textContent)).toEqual([
    "titleThe guide",
    "descriptionHow it goes",
    "statusok",
  ]);
  expect(screen.getAllByRole("heading", { level: 1 })).toHaveLength(1);
});
