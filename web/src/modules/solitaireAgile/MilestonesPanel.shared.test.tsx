import fs from "node:fs";
import path from "node:path";
import { fireEvent, render as rtlRender, screen } from "@testing-library/react";
import type { ReactElement } from "react";
import type { Milestone } from "../ado/api.ado";
import { MilestonesCard } from "../ado/MilestonesCard";
import { milestoneItem } from "../ado/MilestonesPanel";
import { GITHUB_MILESTONE, orderMilestones } from "../ado/milestones";
import { ConfettiProvider } from "../../shell/ConfettiProvider";
import type { MilestonesResponse } from "./api.solitaireAgile";
import { AWARD_SEEN_KEY, awardKey } from "./award";
import { resetCelebrateMemory } from "./celebrate";
import { MilestonesPage } from "./MilestonesPage";

// One panel, drawn in two places (#321): the Stats tab's Milestones card (core,
// GET /api/milestones) and Team Agile's Releases tab (GET /api/ritual/milestones).
// Both routes serve the SHARED table's `expected` (Tests/fixtures/rituals/milestones.json,
// which Tests/test_ritual_milestones.py holds both routes to), so here both pages are
// fed those rows and must draw the same panel: the same title, the same tally, and the
// same card item for every milestone, page by page. The one mapping is pinned too,
// one row a shape.
//
// That both routes serve these rows from ONE kept read -- one gh call answering both
// inside the minute, a refresh on either seen by the other, the bridge forgetting it for
// both -- is proven on the agent's side, by Tests/test_ritual_milestones.py; here the
// rows are handed to each page, and what is held is the drawing.
//
// This test lives in the module because it draws the module's page; the core's card
// and panel import nothing from here.

const FIXTURE = path.resolve(__dirname, "../../../../Tests/fixtures/rituals/milestones.json");
const table = JSON.parse(fs.readFileSync(FIXTURE, "utf8")) as { expected: Milestone[] };

jest.mock("react-confetti", () => ({ __esModule: true, default: () => null }));

jest.mock("../ado/api.ado", () => ({
  useGetMilestonesQuery: () => ({
    data: { supported: true, milestones: mockRows(), reason: null },
    isLoading: false,
    isFetching: false,
    error: undefined,
  }),
  useRefreshMilestonesMutation: () => [() => undefined, { isLoading: false }],
}));
jest.mock("./api.solitaireAgile", () => ({
  useGetRitualMilestonesQuery: (): { data: MilestonesResponse; isLoading: boolean } => ({
    data: {
      ceremony: "milestones",
      space: "widgets",
      tracker: { ok: true, reason: "" },
      milestones: mockRows(),
    },
    isLoading: false,
  }),
  useRefreshRitualMilestonesMutation: () => [() => undefined, { isLoading: false }],
  useGetReleasesQuery: () => ({ isLoading: true }),
}));
jest.mock("../../shell/api", () => ({
  useGetEnvQuery: () => ({ isLoading: false, data: { config: { activeSpace: "widgets" } } }),
}));

// Read lazily by the mocks (a jest.mock factory runs before this module's consts).
function mockRows(): Milestone[] {
  return table.expected;
}

const render = (ui: ReactElement) => rtlRender(ui, { wrapper: ConfettiProvider });

beforeEach(() => {
  localStorage.clear();
  resetCelebrateMemory();
  window.matchMedia = ((q: string) => ({
    matches: false,
    media: q,
    addEventListener: () => undefined,
    removeEventListener: () => undefined,
  })) as unknown as typeof window.matchMedia;
});

/** The panel as a reader meets it: its markup, page by page, with the ids a render
 *  mints (Fluent's useId) taken out -- the only thing two draws may differ in. */
function panelPages(root: HTMLElement): string[] {
  const panel = root.querySelector<HTMLElement>("[data-panel-kind='list']");
  if (!panel) throw new Error("no list panel drawn");
  const button = (name: string) =>
    Array.from(panel.querySelectorAll<HTMLButtonElement>("button")).find(
      (b) => b.getAttribute("aria-label") === name && !b.disabled,
    );
  const pages: string[] = [];
  // A bound: a pager that never ends is a failure, not a hang.
  for (let i = 0; i < 20; i++) {
    pages.push(
      panel.outerHTML.replace(
        /\s(id|for|aria-labelledby|aria-describedby|aria-controls)="[^"]*"/g,
        "",
      ),
    );
    const next = button("Next page");
    if (!next) return pages;
    fireEvent.click(next);
  }
  throw new Error("the pager never reached its last page");
}

describe("one panel, two places", () => {
  it("the Stats card and the Releases tab draw the same panel for the same rows", async () => {
    const stats = render(<MilestonesCard />);
    const statsPages = panelPages(stats.container);
    stats.unmount();
    localStorage.clear();
    resetCelebrateMemory();
    // No award seen yet: every reached milestone is being awarded this visit, and reads
    // "reached" on the tab, as on the card. (Once its dialog is seen it reads "awarded",
    // the one badge only the tab draws.)
    const tab = render(<MilestonesPage />);
    const tabPages = panelPages(tab.container);
    expect(statsPages.length).toBeGreaterThan(1);
    expect(tabPages).toEqual(statsPages);
    // Beside each bar, the count in words: "5 of 8", the accepted mock's "n of m".
    expect(statsPages[0]).toContain(">5 of 8<");
    expect(statsPages.join("")).not.toMatch(/>\d+\/\d+</);
    // The award this visit owes opens beside the panel, never inside it.
    await screen.findByRole("dialog");
  });

  it("an award already seen is the one difference: the tab reads awarded where the card reads reached", () => {
    // The two reached milestones' dialogs were seen on an earlier visit.
    const reached = table.expected.filter((m) => m.reached);
    localStorage.setItem(
      AWARD_SEEN_KEY,
      JSON.stringify(reached.map((m) => awardKey("widgets", m))),
    );
    const stats = render(<MilestonesCard />);
    const statsPages = panelPages(stats.container);
    stats.unmount();
    const tab = render(<MilestonesPage />);
    const tabPages = panelPages(tab.container);
    // Nothing is waiting, so no dialog opens.
    expect(screen.queryByRole("dialog", { hidden: true })).toBeNull();
    expect(tabPages).not.toEqual(statsPages);
    // The badge, and only the badge: with "awarded" read as "reached" and its trophy
    // taken out, the tab's pages are the card's.
    const asReached = (html: string) =>
      html
        .replace(/<span[^>]*class="[^"]*fui-Badge__icon[^"]*"[^>]*>[\s\S]*?<\/span>/g, "")
        .replace(/>awarded</g, ">reached<");
    const badgeless = (html: string) =>
      html.replace(/class="[^"]*fui-Badge[^"]*"/g, 'class="badge"');
    expect(tabPages.map((p) => badgeless(asReached(p)))).toEqual(statsPages.map(badgeless));
    expect(tabPages.join("").match(/>awarded</g)).toHaveLength(reached.length);
    expect(statsPages.join("")).not.toContain(">awarded<");
  });

  it("both are labelled as GitHub's milestones", () => {
    const { container } = render(<MilestonesCard />);
    expect(container.textContent).toContain("GitHub milestones");
    expect(container.textContent).not.toMatch(/\bReleases?\b/);
  });
});

describe("the one mapping, over the shared table", () => {
  // One row a shape: (title) -> the badge, the bar, the meta band.
  it.each([
    ["Someday", "in flight", "0 of 2 closed", [GITHUB_MILESTONE]],
    [
      "M4b -- 1.5.0",
      "reached",
      "12 of 12 closed",
      [GITHUB_MILESTONE, "due 25 October 2026", "reached, not closed"],
    ],
    ["M4c -- 1.6.0", "in flight", "5 of 8 closed", [GITHUB_MILESTONE, "due 15 November 2026"]],
    ["M2 -- 1.3.0", "reached", "9 of 9 closed", [GITHUB_MILESTONE, "closed 12 September 2026"]],
    [
      "M3 -- the spike",
      "not reached",
      "4 of 5 closed",
      [GITHUB_MILESTONE, "due 30 September 2026", "closed 30 September 2026"],
    ],
    ["Parking lot", "no issues yet", "0 of 0 closed", [GITHUB_MILESTONE]],
    [
      "Abandoned",
      "no issues yet",
      "0 of 0 closed",
      [GITHUB_MILESTONE, "due 1 October 2026", "closed 15 August 2026"],
    ],
  ])("%s", (title, badge, bar, meta) => {
    const m = table.expected.find((x) => x.title === title)!;
    const item = milestoneItem(m);
    expect(item.title).toBe(title);
    expect(item.id).toBe(`${m.repo}#${m.number}`);
    expect(item.badges?.map((b) => b.label)).toEqual([badge]);
    expect(item.progress).toEqual({
      done: m.closed,
      total: m.open + m.closed,
      label: bar,
      tone: "release",
    });
    expect(item.meta?.map((x) => ("text" in x ? x.text : x.badge.label))).toEqual(meta);
    expect(item.primary.href).toBe(m.url);
    expect(item.primary.label).toBe("Open on GitHub");
    expect(item.primary.subject).toBe(title);
  });

  it("an awarded row wears the trophy; no other does", () => {
    const m = table.expected.find((x) => x.reached)!;
    expect(milestoneItem(m, "awarded").badges?.[0].glyph).toBeTruthy();
    for (const x of table.expected) expect(milestoneItem(x).badges?.[0].glyph).toBeUndefined();
  });

  it("a not-reached row is plain: a neutral tint, no trophy", () => {
    const badge = milestoneItem(table.expected.find((x) => x.title === "M3 -- the spike")!)
      .badges?.[0];
    expect(badge).toEqual({ label: "not reached", color: "informative", appearance: "tint" });
  });

  it("the order is the shared one", () => {
    expect(orderMilestones(table.expected).map((m) => m.title)).toEqual([
      "M4c -- 1.6.0",
      "Someday",
      "M4b -- 1.5.0",
      "M2 -- 1.3.0",
      "M3 -- the spike",
      "Abandoned",
      "Parking lot",
    ]);
  });
});
