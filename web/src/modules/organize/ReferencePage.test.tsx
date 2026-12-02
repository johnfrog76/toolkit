import { render } from "@testing-library/react";
import { MemoryRouter, Route, Routes } from "react-router";
import { ReferencePage } from "./ReferencePage";
import {
  expectBareHeader,
  expectBodyOpensWith,
  tableRows,
} from "../../shared/markdownPage.testHelper";

// A reference document's header is its title, the File line and the refresh; its
// kind, how long it is valid and its source are the first rows of the table at the
// top of the body, each only where the document says it; the body keeps its H1.
const doc = {
  name: "style-guide.md",
  title: "Style guide",
  source: "",
  valid: "",
  added: "2026-10-01",
  original: "",
  line: "",
  excerpt: "",
  body: "# Style guide\n\n**Source:** the team wiki\n\n## Rules\nx\n",
  path: "/hub/reference/current/style-guide.md",
};
let answer = { ...doc };
jest.mock("./api.organize", () => ({
  useGetReferenceDocumentQuery: () => ({
    data: answer,
    isLoading: false,
    isFetching: false,
    error: undefined,
    refetch: jest.fn(),
  }),
}));

const open = () =>
  render(
    <MemoryRouter initialEntries={["/organize/reference/style-guide.md"]}>
      <Routes>
        <Route path="/organize/reference/:name" element={<ReferencePage />} />
      </Routes>
    </MemoryRouter>,
  );

beforeAll(() => {
  Element.prototype.scrollIntoView = jest.fn();
  window.CSS = window.CSS ?? ({} as typeof CSS);
  window.CSS.escape = window.CSS.escape ?? ((v: string) => v);
});

it("a reference's header is its title; its kind, valid and source lead the table", () => {
  answer = { ...doc, valid: "2026-01-01 to 2026-12-31", source: "the team wiki" };
  open();
  expectBareHeader("Style guide");
  expect(tableRows()).toEqual([
    ["kind", "reference"],
    ["valid", "2026-01-01 to 2026-12-31"],
    ["source", "the team wiki"],
  ]);
  expectBodyOpensWith("Style guide");
});

it("draws no row a reference has no value for", () => {
  answer = { ...doc };
  open();
  expect(tableRows()).toEqual([["kind", "reference"]]);
});
