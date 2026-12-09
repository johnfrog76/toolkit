/**
 * The type row's table (fixtures/type-row-panels.json), drawn: My Work, PR
 * Comments and My Pull Requests rendered under every chip, each panel built by
 * the ado module's own Focus tab from the drawer's context -- so what is drawn
 * is what the Focus tab hands each panel, not what a test chose to pass. A chip
 * that empties a panel leaves it in its "filtered" empty state, never the
 * "nothing here" one -- Meeting, which no fixture work item is, among them.
 * typeRowPanels.test.tsx holds the predicates and the wiring.
 */
(globalThis as unknown as { matchMedia: unknown }).matchMedia = (query: string) => ({
  matches: false,
  media: query,
  addEventListener: () => {},
  removeEventListener: () => {},
});
jest.mock("react-markdown", () => ({ __esModule: true, default: () => null }));
jest.mock("remark-gfm", () => ({ __esModule: true, default: () => null }));

import { render, screen } from "@testing-library/react";
import type { ReactElement } from "react";
import { MemoryRouter } from "react-router";
import table from "./fixtures/type-row-panels.json";
import { adoModule } from "./index";
import type { PRCommentSummary, PromptInfo, PRInfo, WorkItemInfo } from "./api.ado";
import type { CardContext } from "../../shell/registry";
import type { EnvStatus } from "../../shell/api";

const env = {
  tier: 1,
  tracker: "ado",
  spaceStatus: "active",
  cardTypes: table.cardTypes,
  config: { projects: [], spaces: [] },
} as unknown as EnvStatus;

jest.mock("./ActionDialog", () => ({ ActionDialog: () => null }));
jest.mock("../../shell/api", () => ({
  ...jest.requireActual("../../shell/api"),
  useGetEnvQuery: () => ({ data: env }),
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
const pullRequests: PRInfo[] = table.pullRequests.map((id) => ({
  pull_request_id: id,
  title: `Pull request ${id}`,
  role: "Author",
  project: "toolkit",
  repo: "toolkit",
  created: "2026-12-01",
  source_branch: `user/${id}-branch`,
  target_branch: "main",
  url: `https://dev.azure.com/org/toolkit/_git/toolkit/pullrequest/${id}`,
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
  ...jest.requireActual("./api.ado"),
  useEditWorkItemMutation: () => [jest.fn(), { isLoading: false }],
  useFetchPrCommentsMutation: () => [jest.fn(), { isLoading: false }],
  useGetWorkItemsQuery: () => query({ count: workItems.length, items: workItems, ok: true }),
  useGetPrCommentsQuery: () => query({ count: reviewRows.length, items: reviewRows }),
  useGetPrsQuery: () => query({ count: pullRequests.length, prs: pullRequests, ok: true }),
  useGetStatusQuery: () => query({ prompts }),
}));

/** One Focus panel, as the ado module's Focus tab builds it under `chip`. */
function focusPanel(key: string, chip: string): ReactElement {
  const ctx: CardContext = {
    env,
    filterValue: "",
    stateFilter: "All",
    stateOptions: ["All"],
    activeRepo: null,
    typeFilter: chip,
    linkFilter: "All",
    activeSkillTag: null,
    setActiveSkillTag: () => {},
  };
  const card = (adoModule.homeTabs!(ctx).cards ?? []).find((c) => c.key === key);
  if (!card) throw new Error(`no ${key} card on the Focus tab`);
  return card;
}

// My Pull Requests opens on Needs you, which is not this table's question: it is
// drawn under All roles, so every pull request is a candidate for the chip.
function draw(key: string, chip: string, path = "/") {
  return render(<MemoryRouter initialEntries={[path]}>{focusPanel(key, chip)}</MemoryRouter>);
}

const titles = (prefix: string) =>
  screen
    .queryAllByText(new RegExp(`^${prefix}`))
    .map((e) => e.textContent ?? "")
    .sort();

describe("the type row, drawn in the Focus panels", () => {
  it.each(table.rows)("$chip", (row) => {
    let view = draw("work", row.chip);
    expect(titles("Work item ")).toEqual(row.work.map((id) => `Work item ${id}`).sort());
    if (row.work.length === 0) {
      expect(screen.getByText(`No work items with Type "${row.chip}"`)).toBeTruthy();
      expect(screen.getByText(`${table.workItems.length} hidden by the filter.`)).toBeTruthy();
    }
    view.unmount();

    view = draw("comments", row.chip);
    expect(titles("Review on ")).toEqual(row.comments.map((f) => `Review on ${f}`).sort());
    if (row.comments.length === 0) {
      expect(screen.getByText(`No PR comments with Type "${row.chip}"`)).toBeTruthy();
      expect(screen.getByText(`${table.reviewRows.length} hidden by the filter.`)).toBeTruthy();
    }
    view.unmount();

    // My Pull Requests is left out of the type row: whatever the chip, every
    // pull request is drawn.
    draw("prs", row.chip, "/?prRole=All");
    expect(titles("Pull request ")).toEqual(row.prs.map((id) => `Pull request ${id}`).sort());
  });

  it("Meeting, which no fixture work item is, leaves My Work in its filtered state", () => {
    draw("work", "Meeting");
    expect(screen.getByText('No work items with Type "Meeting"')).toBeTruthy();
    expect(screen.queryByText("No ADO work items assigned to you")).toBeNull();
  });

  it("a review row whose card is not in the card list shows under All and no chip", () => {
    const orphan = "Review on Task200-left-current.prompt.md";
    const view = draw("comments", "All");
    expect(screen.getByText(orphan)).toBeTruthy();
    view.unmount();
    for (const chip of ["Task", "Untyped"]) {
      const v = draw("comments", chip);
      expect(screen.queryByText(orphan)).toBeNull();
      v.unmount();
    }
  });
});
