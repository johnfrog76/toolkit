import { render } from "@testing-library/react";
import { MemoryRouter, Route, Routes } from "react-router";
import { DesignDocPage } from "./DesignDocPage";
import {
  expectBareHeader,
  expectBodyOpensWith,
  tableRows,
} from "../../shared/markdownPage.testHelper";

// The header is the title and the controls; the rest is the table at the top of
// the body, and the body keeps its own H1 after a note.
jest.mock("./api.ado", () => ({
  useGetDesignDocQuery: () => ({
    data: {
      supported: true,
      reason: "",
      folder: "design",
      name: "scale.md",
      title: "Scale a recipe",
      id: "4c9c2aee-fced-4114-8cb2-e3a8582251c0",
      description: "Change the servings",
      repo: "acme/kit",
      path: "design/scale.md",
      url: "https://github.com/acme/kit/blob/main/design/scale.md",
      thread: "",
      thread_number: null,
      thread_repo: "",
      body: "---\nid: 4c9c2aee\ntags: [recipes, scaling]\n---\n\n> A note first.\n\n# Scale a recipe\n\n## A\nx\n",
    },
    isLoading: false,
    isFetching: false,
    error: undefined,
    refetch: jest.fn(),
  }),
  useGetIssueDetailQuery: () => ({ data: undefined }),
}));

const open = () =>
  render(
    <MemoryRouter initialEntries={["/design/design/scale.md"]}>
      <Routes>
        <Route path="/design/:folder/:name" element={<DesignDocPage />} />
      </Routes>
    </MemoryRouter>,
  );

it("a design document's header is its title; what it said is the table's first rows, in order", () => {
  open();
  expectBareHeader("Scale a recipe");
  expect(tableRows()).toEqual([
    ["description", "Change the servings"],
    ["tags", "recipes, scaling"],
    ["folder", "design"],
    ["id", "4c9c2aee-fced-4114-8cb2-e3a8582251c0"],
    ["repository", "acme/kit"],
  ]);
});

it("a design document keeps its own H1, read as a level-2 heading under the page's one h1", () => {
  open();
  expectBodyOpensWith("Scale a recipe");
});
