/**
 * The filter drawer's type row, by panel -- the shared table
 * (fixtures/type-row-panels.json) asserted twice: once through the one set of
 * predicates each panel filters with (promptFilters.ts), and once through the
 * ado module's own Focus tab, so a panel cannot hold the predicate and miss the
 * chip. typeRowPanels.render.test.tsx draws the same table in the two panels
 * that read it newly, My Work and PR Comments, and in My Pull Requests, which
 * it leaves alone.
 */
(globalThis as unknown as { matchMedia: unknown }).matchMedia = (query: string) => ({
  matches: false,
  media: query,
  addEventListener: () => {},
  removeEventListener: () => {},
});
jest.mock("react-markdown", () => ({ __esModule: true, default: () => null }));
jest.mock("remark-gfm", () => ({ __esModule: true, default: () => null }));

import type { ReactElement } from "react";
import table from "./fixtures/type-row-panels.json";
import {
  filterPrompts,
  filterReviewRowsByType,
  filterWorkItemsByType,
  typeRowOf,
  UNTYPED,
} from "./promptFilters";
import type { PromptInfo } from "./api.ado";
import { adoModule } from "./index";
import type { CardContext } from "../../shell/registry";
import type { EnvStatus } from "../../shell/api";

const cards = table.cards.map(
  (c) => ({ file: c.file, type: c.type, title: c.file, status: "Active" }) as unknown as PromptInfo,
);

describe("the type row, by panel (fixtures/type-row-panels.json)", () => {
  it("has a row for every chip the drawer draws over these cards, All first", () => {
    const chips = ["All", ...typeRowOf(cards, table.cardTypes).map((t) => t.label)];
    expect(table.rows.map((r) => r.chip)).toEqual(chips);
    // The two kinds of chip the issue names: a type the tracker has no work
    // item of, and the untyped one.
    expect(chips).toContain("Meeting");
    expect(chips).toContain(UNTYPED);
  });

  it.each(table.rows)("$chip: each panel's predicate keeps what the table says", (row) => {
    const status = filterPrompts(cards, {
      activeRepo: null,
      status: "All",
      text: "",
      type: row.chip,
    }).map((p) => p.file);
    expect(status).toEqual(row.status);

    const work = filterWorkItemsByType(table.workItems, row.chip, table.cardTypes).map((w) => w.id);
    expect(work).toEqual(row.work);

    const comments = filterReviewRowsByType(table.reviewRows, row.chip, cards).map((r) => r.file);
    expect(comments).toEqual(row.comments);

    // My Pull Requests has no type predicate to run: the Focus tab test below
    // shows it is never handed the chip, and typeRowPanels.render.test.tsx
    // draws it under every chip with every pull request in it.
  });

  it.each(table.rows)("$chip: the Focus tab hands the chip to every panel but My PRs", (row) => {
    const env = {
      tier: 1,
      tracker: "ado",
      spaceStatus: "active",
      cardTypes: table.cardTypes,
      config: { projects: [], spaces: [] },
    } as unknown as EnvStatus;
    const ctx: CardContext = {
      env,
      filterValue: "",
      stateFilter: "All",
      stateOptions: ["All"],
      activeRepo: null,
      typeFilter: row.chip,
      linkFilter: "All",
      activeSkillTag: null,
      setActiveSkillTag: () => {},
    };
    const focus = adoModule.homeTabs!(ctx).cards ?? [];
    const props = (key: string) =>
      (focus.find((c) => c.key === key) as ReactElement<Record<string, unknown>> | undefined)
        ?.props;
    expect(focus.map((c) => c.key)).toEqual(["comments", "prs", "status", "work"]);
    expect(props("status")?.typeFilter).toBe(row.chip);
    expect(props("work")?.typeFilter).toBe(row.chip);
    expect(props("comments")?.typeFilter).toBe(row.chip);
    // A pull request has no type, so the panel is never handed one.
    expect(props("prs")).not.toHaveProperty("typeFilter");
  });

  it("reads a work item's type through the configured table, ignoring case", () => {
    const items = [
      { id: 1, type: "bug" },
      { id: 2, type: "Epic" },
    ];
    expect(filterWorkItemsByType(items, "Bug", table.cardTypes).map((i) => i.id)).toEqual([1]);
    expect(filterWorkItemsByType(items, UNTYPED, table.cardTypes).map((i) => i.id)).toEqual([2]);
    // No configured table yet (/env not answered): every type reads untyped.
    expect(filterWorkItemsByType(items, "Bug", []).map((i) => i.id)).toEqual([]);
  });
});
