/**
 * The type row's table (fixtures/type-row-panels.json), drawn: My Work and PR
 * Comments rendered under every chip, against the table's work items, review
 * rows and cards. A chip that empties a panel leaves it in its "filtered" empty
 * state, never the "nothing here" one -- Meeting, which no work item can be,
 * among them. typeRowPanels.test.tsx holds the predicates and the wiring.
 */
import { render, screen } from "@testing-library/react";
import { MemoryRouter } from "react-router";
import table from "./fixtures/type-row-panels.json";
import { MyWork } from "./MyWork";
import { PRCommentsList } from "./PRCommentsList";
import type { PRCommentSummary, PromptInfo, WorkItemInfo } from "./api.ado";

jest.mock("./ActionDialog", () => ({ ActionDialog: () => null }));
jest.mock("../../shell/api", () => ({
  useGetEnvQuery: () => ({ data: { tracker: "ado", tier: 1, cardTypes: table.cardTypes } }),
}));

const workItems: WorkItemInfo[] = table.workItems.map((w) => ({
  id: w.id,
  title: `Work item ${w.id}`,
  type: w.type,
  state: "Active",
  project: "toolkit",
  sprint: "",
  updated: "2026-12-01",
  url: `https://dev.azure.com/org/toolkit/_workitems/edit/${w.id}`,
}));
const reviewRows: PRCommentSummary[] = table.reviewRows.map((r, i) => ({
  file: r.file,
  title: `Review on ${r.file}`,
  pr_id: 700 + i,
  open_count: 1,
  total_count: 2,
}));
const prompts = table.cards.map((c) => ({ file: c.file, type: c.type }) as unknown as PromptInfo);

const query = (data: unknown) => ({
  data,
  isLoading: false,
  isFetching: false,
  isError: false,
  error: undefined,
  refetch: jest.fn(),
});
jest.mock("./api.ado", () => ({
  useEditWorkItemMutation: () => [jest.fn(), { isLoading: false }],
  useGetWorkItemsQuery: () => query({ count: workItems.length, items: workItems, ok: true }),
  useGetPrCommentsQuery: () => query({ count: reviewRows.length, items: reviewRows }),
  useGetPrsQuery: () => query({ prs: [] }),
  useGetStatusQuery: () => query({ prompts }),
}));

const titles = (prefix: string) =>
  screen
    .queryAllByText(new RegExp(`^${prefix}`))
    .map((e) => e.textContent ?? "")
    .sort();

describe("the type row, drawn in My Work and PR Comments", () => {
  it.each(table.rows)("$chip", (row) => {
    const { unmount } = render(
      <MemoryRouter>
        <MyWork typeFilter={row.chip} />
      </MemoryRouter>,
    );
    expect(titles("Work item ")).toEqual(row.work.map((id) => `Work item ${id}`).sort());
    if (row.work.length === 0) {
      expect(screen.getByText(`${table.workItems.length} hidden by the filter.`)).toBeTruthy();
    }
    unmount();

    render(
      <MemoryRouter>
        <PRCommentsList typeFilter={row.chip} />
      </MemoryRouter>,
    );
    expect(titles("Review on ")).toEqual(row.comments.map((f) => `Review on ${f}`).sort());
    if (row.comments.length === 0) {
      expect(screen.getByText("No PR comments match the filters")).toBeTruthy();
      expect(screen.getByText(`${table.reviewRows.length} hidden by the filter.`)).toBeTruthy();
    }
  });

  it("Meeting, which no work item can be, leaves My Work in its filtered state", () => {
    render(
      <MemoryRouter>
        <MyWork typeFilter="Meeting" />
      </MemoryRouter>,
    );
    expect(screen.getByText("No Meeting work items")).toBeTruthy();
    expect(screen.queryByText("No ADO work items assigned to you")).toBeNull();
  });

  it("a review row whose card is not in the card list shows under All and no chip", () => {
    const orphan = "Review on Task200-left-current.prompt.md";
    const { unmount } = render(
      <MemoryRouter>
        <PRCommentsList typeFilter="All" />
      </MemoryRouter>,
    );
    expect(screen.getByText(orphan)).toBeTruthy();
    unmount();
    for (const chip of ["Task", "Untyped"]) {
      const view = render(
        <MemoryRouter>
          <PRCommentsList typeFilter={chip} />
        </MemoryRouter>,
      );
      expect(screen.queryByText(orphan)).toBeNull();
      view.unmount();
    }
  });
});
