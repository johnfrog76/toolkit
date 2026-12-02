import { render } from "@testing-library/react";
import { MemoryRouter, Route, Routes } from "react-router";
import { DesignNotePage } from "./DesignNotePage";
import {
  expectBareHeader,
  expectBodyOpensWith,
  tableRows,
} from "../../shared/markdownPage.testHelper";

// The header is the title and the controls; the rest is the table at the top of
// the body, and the body keeps its own H1 after a note.
jest.mock("./api.studio", () => ({
  useGetDesignNoteQuery: () => ({
    data: {
      name: "board-ideas.md",
      title: "Board ideas",
      description: "What the board could show next",
      space: "",
      thread: "",
      thread_number: null,
      thread_repo: "",
      thread_space: "",
      path: "design/board-ideas.md",
      kind: "note",
      archived: false,
      body: "---\nid: b0a4d1de-5c3e-4f7a-8b21-9d0e6f3a2c11\nstatus: draft\ntags: [board, review]\n---\n\n> A note first.\n\n# Board ideas\n\n## A\nx\n",
    },
    isLoading: false,
    isFetching: false,
    error: undefined,
    refetch: jest.fn(),
  }),
  useRunPromoteDesignMutation: () => [jest.fn(), { isLoading: false }],
}));
jest.mock("../ado/api.ado", () => ({ useGetIssueDetailQuery: () => ({ data: undefined }) }));
jest.mock("../../shell/api", () => ({ useGetEnvQuery: () => ({ data: {} }) }));

const open = () =>
  render(
    <MemoryRouter initialEntries={["/studio/design/board-ideas.md"]}>
      <Routes>
        <Route path="/studio/design/*" element={<DesignNotePage />} />
      </Routes>
    </MemoryRouter>,
  );

it("a design note's header is its title; what it said is the table's first rows, in order", () => {
  open();
  expectBareHeader("Board ideas");
  // The description, the tags, the kind, the hub path (no File line here), the
  // whole id; then what is left of the front matter.
  expect(tableRows()).toEqual([
    ["description", "What the board could show next"],
    ["tags", "board, review"],
    ["kind", "design note"],
    ["path", "design/board-ideas.md"],
    ["id", "b0a4d1de-5c3e-4f7a-8b21-9d0e6f3a2c11"],
    ["status", "draft"],
  ]);
});

it("a design note keeps its own H1, read as a level-2 heading under the page's one h1", () => {
  open();
  expectBodyOpensWith("Board ideas");
});
