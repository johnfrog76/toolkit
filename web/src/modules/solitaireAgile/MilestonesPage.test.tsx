import fs from "node:fs";
import path from "node:path";
import {
  act,
  fireEvent,
  render as rtlRender,
  screen,
  waitFor,
  within,
} from "@testing-library/react";
import type { ReactElement } from "react";
import type { Milestone } from "../ado/api.ado";
import type { MilestonesResponse } from "./api.solitaireAgile";
import {
  AWARD_SEEN_KEY,
  awardKey,
  awardStage,
  awardTitle,
  dayWords,
  pendingAwards,
  tookLine,
} from "./award";
import { resetCelebrateMemory } from "./celebrate";
import { ConfettiProvider } from "../../shell/ConfettiProvider";
import { TROPHY_NAME } from "./Trophy";
import { RELEASE_READS } from "./releaseFixture";
import { MilestonesPage, STAGE_WORDS } from "./MilestonesPage";
import { countWords, orderMilestones } from "../ado/milestones";

// Every render is under the app's one confetti mount, as the page is in the app: the
// dialog throws through useConfetti() and the burst is drawn at that root.
const render = (ui: ReactElement) => rtlRender(ui, { wrapper: ConfettiProvider });

// The Releases tab (docs/modules/solitaire-agile.md, "Milestones: the tab and the
// award"): one row per milestone with the tracker's own numbers on its bar, and the
// award dialog -- once per Space and milestone per browser -- the one place the
// module throws confetti. The rows are the SHARED fixture's `expected`
// (Tests/fixtures/rituals/milestones.json), the bytes Tests/test_ritual_milestones.py
// holds the agent to.
//
// The dialog is Fluent's, and every query that finds it or a node in it is AWAITED
// and by role, as a screen reader would reach it. A query that says there is NO
// dialog passes `hidden: true`, so it means none in the tree at all, not merely
// none a screen reader can see.

const FIXTURE = path.resolve(__dirname, "../../../../Tests/fixtures/rituals/milestones.json");
const table = JSON.parse(fs.readFileSync(FIXTURE, "utf8")) as { expected: Milestone[] };

const bursts: unknown[] = [];
jest.mock("react-confetti", () => ({
  __esModule: true,
  default: (props: { onConfettiComplete?: () => void }) => {
    bursts.push(props);
    return (
      <button type="button" data-testid="confetti" onClick={() => props.onConfettiComplete?.()}>
        burst
      </button>
    );
  },
}));

let response: { data?: MilestonesResponse; isLoading: boolean; error?: unknown } = {
  isLoading: false,
};
let releasesAnswer: { data?: unknown; isLoading: boolean; error?: unknown } = { isLoading: true };
let asked: string[] = [];
const refreshed: string[] = [];
// What the tab's latest Refresh answered: nothing yet, by default.
let refreshAnswer: { isLoading: boolean; data?: MilestonesResponse; error?: unknown } = {
  isLoading: false,
};
jest.mock("./api.solitaireAgile", () => ({
  useGetRitualMilestonesQuery: (space: string) => {
    asked.push(space);
    return response;
  },
  useRefreshRitualMilestonesMutation: () => [
    (space: string) => refreshed.push(space),
    refreshAnswer,
  ],
  // The releases above the panel (ReleasesPager.test.tsx holds them): still reading here.
  useGetReleasesQuery: () => releasesAnswer,
}));
jest.mock("../../shell/api", () => ({
  useGetEnvQuery: () => ({ isLoading: false, data: { config: { activeSpace: "widgets" } } }),
}));

const SPACE = "widgets";
const ok = (milestones: Milestone[], space = SPACE): MilestonesResponse => ({
  ceremony: "milestones",
  space,
  tracker: { ok: true, reason: "" },
  milestones,
});
const byTitle = (title: string) => table.expected.find((m) => m.title === title)!;
const REACHED_OPEN = "M4b -- 1.5.0"; // every issue closed, GitHub still shows it open
const REACHED_CLOSED = "M2 -- 1.3.0"; // every issue closed, closed on GitHub
const BOTH = () => [byTitle(REACHED_CLOSED), byTitle(REACHED_OPEN)]; // oldest reached first

let reduced = false;
beforeEach(() => {
  localStorage.clear();
  resetCelebrateMemory();
  bursts.length = 0;
  asked = [];
  reduced = false;
  response = { isLoading: false, data: ok(table.expected) };
  releasesAnswer = { isLoading: true };
  window.matchMedia = ((q: string) => ({
    matches: reduced && q.includes("prefers-reduced-motion"),
    media: q,
    addEventListener: () => undefined,
    removeEventListener: () => undefined,
  })) as unknown as typeof window.matchMedia;
});

/** The award dialog as it is now. */
const dialog = () => screen.findByRole("dialog");

async function closeDialog() {
  const d = await dialog();
  // Two buttons close it -- the title's X and the action row's Close; this is the latter.
  const buttons = await within(d).findAllByRole("button", { name: "Close" });
  fireEvent.click(buttons.find((b) => b.textContent === "Close")!);
}

/** The panel's card items on the page drawn now. */
const rows = () => Array.from(document.querySelectorAll<HTMLElement>("[data-card-item]"));
const titleOf = (row: HTMLElement) => row.querySelector("strong")?.textContent ?? "";
/** Every card item, page by page: the panel is a list panel, and pages its rows. */
const pagerButton = (name: string) => {
  // hidden: a modal award dialog hides the page from a screen reader, not from the test.
  const b = screen.queryByRole("button", { name, hidden: true });
  return b && !b.hasAttribute("disabled") ? b : null;
};
function allRows(): HTMLElement[] {
  for (let back = pagerButton("Previous page"); back; back = pagerButton("Previous page")) {
    fireEvent.click(back);
  }
  const seen: HTMLElement[] = [];
  for (;;) {
    seen.push(...rows().map((r) => r.cloneNode(true) as HTMLElement));
    const next = pagerButton("Next page");
    if (!next) return seen;
    fireEvent.click(next);
  }
}
/** A row's state badge: the first badge in its title line. */
const stateOf = (title: string) =>
  allRows()
    .find((r) => titleOf(r) === title)!
    .querySelector(".fui-Badge")?.textContent;

describe("the award's rule (award.ts), over the shared table", () => {
  it("a reached milestone is pending until its dialog has been seen, then awarded", () => {
    expect(pendingAwards(SPACE, table.expected).map((m) => m.title)).toEqual([
      REACHED_OPEN,
      REACHED_CLOSED,
    ]);
    localStorage.setItem(AWARD_SEEN_KEY, JSON.stringify([`${SPACE}:${REACHED_OPEN}`]));
    expect(pendingAwards(SPACE, table.expected).map((m) => m.title)).toEqual([REACHED_CLOSED]);
    expect(awardStage(SPACE, byTitle(REACHED_OPEN))).toBe("awarded");
    // Another Space's milestone of the same title is its own.
    expect(pendingAwards("toolkit", table.expected)).toHaveLength(2);
  });

  // The zero-issue decision, one row a shape: an empty milestone is never reached,
  // so never pending and never awarded -- open or closed on the tracker.
  it.each([
    ["Someday", "in flight"],
    ["M4c -- 1.6.0", "in flight"],
    [REACHED_OPEN, "reached"],
    [REACHED_CLOSED, "reached"],
    ["M3 -- the spike", "not reached"],
    ["Parking lot", "empty"],
    ["Abandoned", "empty"],
  ])("%s reads %s", (title, stage) => {
    localStorage.setItem(
      AWARD_SEEN_KEY,
      JSON.stringify(table.expected.map((m) => awardKey(SPACE, m))),
    );
    // Even with every mark set, only a reached one reads awarded.
    const m = byTitle(title);
    expect(awardStage(SPACE, m)).toBe(stage === "reached" ? "awarded" : stage);
    localStorage.clear();
    resetCelebrateMemory();
    expect(awardStage(SPACE, m)).toBe(stage);
  });

  it("says what it took: the issues, then the tracker's dates", () => {
    expect(awardTitle([byTitle(REACHED_OPEN)])).toBe("Congratulations: M4b -- 1.5.0 reached!");
    const named = (...t: string[]) =>
      awardTitle(t.map((title) => ({ ...byTitle(REACHED_OPEN), title })));
    expect(named("A", "B")).toBe("Congratulations: A and B reached!");
    expect(named("A", "B", "C")).toBe("Congratulations: A, B and C reached!");
    expect(tookLine(byTitle(REACHED_OPEN))).toBe(
      "12 issues closed, 1 October 2026 to 24 October 2026.",
    );
    expect(tookLine(byTitle(REACHED_CLOSED))).toBe(
      "9 issues closed, 20 August 2026 to 12 September 2026.",
    );
    expect(tookLine({ ...byTitle(REACHED_OPEN), closed: 1, created_at: undefined })).toBe(
      "1 issue closed, reached 24 October 2026.",
    );
    expect(dayWords("2026-11-15")).toBe("15 November 2026");
    expect(dayWords("")).toBe("");
  });
});

describe("the Releases tab", () => {
  it("asks about the Space you are in", () => {
    localStorage.setItem(
      AWARD_SEEN_KEY,
      JSON.stringify(table.expected.map((m) => awardKey(SPACE, m))),
    );
    render(<MilestonesPage />);
    expect(asked[0]).toBe(SPACE);
  });

  it("the panel is GitHub's milestones, and every row says GitHub milestone", () => {
    localStorage.setItem(
      AWARD_SEEN_KEY,
      JSON.stringify(table.expected.map((m) => awardKey(SPACE, m))),
    );
    render(<MilestonesPage />);
    expect(screen.getByText("GitHub milestones")).toBeTruthy();
    const all = allRows();
    expect(all).toHaveLength(table.expected.length);
    expect(all.every((r) => r.textContent?.includes("GitHub milestone"))).toBe(true);
  });

  it("one row per milestone, in the Stats card's order, each bar the tracker's own numbers", () => {
    localStorage.setItem(
      AWARD_SEEN_KEY,
      JSON.stringify(table.expected.map((m) => awardKey(SPACE, m))),
    );
    render(<MilestonesPage />);
    const all = allRows();
    // In flight, most complete first; then reached, the one GitHub still shows open
    // first; then not reached; then empty -- ado/milestones.ts's orderMilestones.
    expect(all.map(titleOf)).toEqual([
      "M4c -- 1.6.0",
      "Someday",
      REACHED_OPEN,
      REACHED_CLOSED,
      "M3 -- the spike",
      "Abandoned",
      "Parking lot",
    ]);
    expect(all.map(titleOf)).toEqual(orderMilestones(table.expected).map((m) => m.title));
    for (const m of table.expected) {
      const row = all.find((r) => titleOf(r) === m.title)!;
      const bar = row.querySelector("[role='progressbar']");
      const total = m.open + m.closed;
      // An empty milestone has nothing to count, and draws no bar.
      if (total === 0) {
        expect(bar).toBeNull();
        continue;
      }
      expect(bar?.getAttribute("aria-label")).toBe(`${m.title}: ${countWords(m)}`);
      expect(Number(bar?.getAttribute("aria-valuenow"))).toBeCloseTo(m.closed / total);
    }
    expect(countWords(byTitle("M4c -- 1.6.0"))).toBe("5 of 8 closed");
    // The due date where there is one, and none where there is not.
    const row = (t: string) => all.find((r) => titleOf(r) === t)!;
    expect(row("M4c -- 1.6.0").textContent).toContain("due 15 November 2026");
    expect(row("Someday").textContent).not.toContain("due");
    // The states: in flight, awarded (its dialog seen), not reached, no issues yet.
    expect(stateOf("M4c -- 1.6.0")).toBe(STAGE_WORDS["in flight"]);
    expect(stateOf(REACHED_OPEN)).toBe(STAGE_WORDS.awarded);
    expect(stateOf("M3 -- the spike")).toBe(STAGE_WORDS["not reached"]);
    expect(stateOf("Parking lot")).toBe(STAGE_WORDS.empty);
    // Nothing waiting: no dialog, no confetti.
    expect(screen.queryByRole("dialog", { hidden: true })).toBeNull();
    expect(bursts).toHaveLength(0);
  });

  it("the page owns its h1, Releases, drawn nowhere; the panel's visible title is GitHub's", () => {
    localStorage.setItem(
      AWARD_SEEN_KEY,
      JSON.stringify(table.expected.map((m) => awardKey(SPACE, m))),
    );
    render(<MilestonesPage />);
    const h1 = screen.getByRole("heading", { level: 1, name: "Releases" });
    expect(h1.tagName).toBe("H1");
    expect(h1.className).not.toBe("");
    expect(screen.getAllByRole("heading", { level: 1 })).toHaveLength(1);
  });

  it("a Refresh that could not read says so, rather than the kept rows looking refreshed", () => {
    localStorage.setItem(
      AWARD_SEEN_KEY,
      JSON.stringify(table.expected.map((m) => awardKey(SPACE, m))),
    );
    for (const [answer, sentence] of [
      [
        {
          isLoading: false,
          data: {
            ceremony: "milestones",
            space: SPACE,
            tracker: { ok: false, reason: "p20-fixture/widgets: gh: Not logged in" },
            milestones: [],
          },
        },
        "p20-fixture/widgets: gh: Not logged in",
      ],
      [{ isLoading: false, error: { status: 500 } }, "The agent did not answer. Nothing was read."],
    ] as const) {
      refreshAnswer = answer as typeof refreshAnswer;
      const { unmount } = render(<MilestonesPage />);
      expect(screen.getByText("Could not read the GitHub milestones")).toBeTruthy();
      expect(screen.getByText(sentence)).toBeTruthy();
      expect(rows()).toHaveLength(0);
      unmount();
    }
    refreshAnswer = { isLoading: false };
  });

  it("Refresh asks the agent for this Space past its kept read", () => {
    localStorage.setItem(
      AWARD_SEEN_KEY,
      JSON.stringify(table.expected.map((m) => awardKey(SPACE, m))),
    );
    refreshed.length = 0;
    render(<MilestonesPage />);
    fireEvent.click(screen.getByRole("button", { name: /refresh/i }));
    expect(refreshed).toEqual([SPACE]);
  });

  it("the award fires once per visit, naming every reached milestone, inside its dialog; closing it lands on the tab with them awarded", async () => {
    const { unmount } = render(<MilestonesPage />);
    // One dialog naming every reached milestone with no mark, oldest first, each with its
    // own line, its picture, one burst.
    const d = await dialog();
    expect(within(d).getByText(awardTitle(BOTH()))).toBeTruthy();
    const lines = within(d).getAllByTestId("award-line");
    expect(lines.map((l) => l.textContent)).toEqual(
      BOTH().map((m) => `${m.title}: ${tookLine(m)}`),
    );
    // The picture is the gold trophy, by its accessible name, and the wordmark is gone.
    const picture = within(d).getByTestId("award-picture");
    const trophy = within(picture).getByRole("img", { name: TROPHY_NAME });
    // ...and it is the ONLY drawing in the box: the wordmark stand-in is gone.
    expect(Array.from(picture.querySelectorAll("svg"))).toEqual([trophy]);
    // The confetti is the app's: one burst, drawn at the root over the viewport, so it is
    // NOT inside the dialog's surface.
    await waitFor(() => expect(screen.getAllByTestId("confetti")).toHaveLength(1));
    expect(within(d).queryByTestId("confetti")).toBeNull();
    expect(stateOf(REACHED_OPEN)).toBe(STAGE_WORDS.reached);
    // The burst ends itself and is not thrown again while the dialog stays.
    fireEvent.click(screen.getByTestId("confetti"));
    await waitFor(() => expect(screen.queryByTestId("confetti")).toBeNull());
    expect(bursts).toHaveLength(1);

    // Close: the backlog behind it was marked with it, so no second dialog follows.
    await closeDialog();
    await waitFor(() => expect(screen.queryByRole("dialog", { hidden: true })).toBeNull());
    expect(bursts).toHaveLength(1);
    expect(stateOf(REACHED_OPEN)).toBe(STAGE_WORDS.awarded);
    expect(stateOf(REACHED_CLOSED)).toBe(STAGE_WORDS.awarded);
    expect(JSON.parse(localStorage.getItem(AWARD_SEEN_KEY) ?? "[]")).toEqual([
      awardKey(SPACE, byTitle(REACHED_CLOSED)),
      awardKey(SPACE, byTitle(REACHED_OPEN)),
    ]);
    unmount();

    // The next visit: never again for the same Space and milestone.
    render(<MilestonesPage />);
    await act(async () => {
      await new Promise((r) => setTimeout(r, 0));
    });
    expect(screen.queryByRole("dialog", { hidden: true })).toBeNull();
    expect(bursts).toHaveLength(1);
    expect(stateOf(REACHED_OPEN)).toBe(STAGE_WORDS.awarded);
  });

  it("the mark is set when the dialog is shown: leaving mid-award never shows it again", async () => {
    const { unmount } = render(<MilestonesPage />);
    await dialog();
    unmount();
    render(<MilestonesPage />);
    await act(async () => {
      await new Promise((r) => setTimeout(r, 0));
    });
    expect(screen.queryByRole("dialog", { hidden: true })).toBeNull();
  });

  it("another Space's milestone of the same title is awarded on its own", async () => {
    localStorage.setItem(
      AWARD_SEEN_KEY,
      JSON.stringify([`${SPACE}:${REACHED_OPEN}`, `${SPACE}:${REACHED_CLOSED}`]),
    );
    response = { isLoading: false, data: ok(table.expected, "toolkit") };
    render(<MilestonesPage />);
    const d = await dialog();
    await within(d).findByText(awardTitle(BOTH()));
  });

  it("a milestone closed with issues open is never awarded", async () => {
    response = { isLoading: false, data: ok([byTitle("M3 -- the spike")]) };
    render(<MilestonesPage />);
    await act(async () => {
      await new Promise((r) => setTimeout(r, 0));
    });
    expect(screen.queryByRole("dialog", { hidden: true })).toBeNull();
    expect(bursts).toHaveLength(0);
    expect(localStorage.getItem(AWARD_SEEN_KEY)).toBeNull();
    expect(stateOf("M3 -- the spike")).toBe(STAGE_WORDS["not reached"]);
  });

  it("an empty milestone is never awarded", async () => {
    response = {
      isLoading: false,
      data: ok([byTitle("Parking lot"), byTitle("Abandoned"), byTitle("Someday")]),
    };
    render(<MilestonesPage />);
    await act(async () => {
      await new Promise((r) => setTimeout(r, 0));
    });
    expect(screen.queryByRole("dialog", { hidden: true })).toBeNull();
    expect(bursts).toHaveLength(0);
    expect(localStorage.getItem(AWARD_SEEN_KEY)).toBeNull();
  });

  it("under prefers-reduced-motion: the dialog says it, and nothing rains", async () => {
    reduced = true;
    render(<MilestonesPage />);
    const d = await dialog();
    await within(d).findByText(awardTitle(BOTH()));
    expect(screen.queryByTestId("confetti")).toBeNull();
    expect(bursts).toHaveLength(0);
  });

  it("no tracker: the reason, and no rows", () => {
    response = {
      isLoading: false,
      data: {
        ceremony: "milestones",
        space: SPACE,
        tracker: { ok: false, reason: "This Space's tracker is not GitHub." },
        milestones: [],
      },
    };
    render(<MilestonesPage />);
    expect(screen.getByText("Could not read the GitHub milestones")).toBeTruthy();
    expect(screen.getByText("This Space's tracker is not GitHub.")).toBeTruthy();
    expect(rows()).toHaveLength(0);
  });

  it("no milestones, releases not drawn (loading, errored, not ok): the panel is drawn", () => {
    response = { isLoading: false, data: ok([]) };
    for (const answer of [
      { isLoading: true },
      { isLoading: false, error: { status: 500 } },
      { isLoading: false, data: RELEASE_READS.noClone },
    ]) {
      releasesAnswer = answer;
      const { unmount } = render(<MilestonesPage />);
      expect(screen.getByText("No GitHub milestones yet")).toBeTruthy();
      unmount();
    }
  });

  it("no milestones and a failed Refresh: the panel is drawn", () => {
    response = { isLoading: false, data: ok([]) };
    releasesAnswer = { isLoading: false, data: RELEASE_READS.shipped };
    refreshAnswer = { isLoading: false, error: { status: 500 } };
    render(<MilestonesPage />);
    expect(screen.getByText("Could not read the GitHub milestones")).toBeTruthy();
    refreshAnswer = { isLoading: false };
  });

  it("no milestones, a release frame on the page: the full panel is not drawn, and leaves no gap", () => {
    response = { isLoading: false, data: ok([]) };
    releasesAnswer = { isLoading: false, data: RELEASE_READS.shipped };
    render(<MilestonesPage />);
    expect(screen.queryByText("No GitHub milestones yet")).toBeNull();
    // Only the release frame's own label remains; the panel's title is not drawn.
    expect(screen.getAllByText("GitHub milestones")).toHaveLength(1);
    expect(screen.queryByRole("button", { name: /refresh/i })).toBeNull();
  });

  it("loading: the panel is drawn, reading", () => {
    response = { isLoading: true };
    render(<MilestonesPage />);
    // One line: the title and the reading words, with no list body and no panel height.
    expect(screen.getByText("GitHub milestones")).toBeTruthy();
    expect(screen.getByText("Reading the GitHub milestones...")).toBeTruthy();
    expect(screen.queryByText("No GitHub milestones yet")).toBeNull();
    expect(document.querySelector("[data-panel-kind]")).toBeNull();
    expect(rows()).toHaveLength(0);
  });

  it("milestones: the panel is drawn", () => {
    response = { isLoading: false, data: ok(table.expected) };
    render(<MilestonesPage />);
    expect(screen.getByText("GitHub milestones")).toBeTruthy();
    expect(rows().length).toBeGreaterThan(0);
  });

  it("the agent away: an error, never an empty list", () => {
    response = { isLoading: false, error: { status: 500 } };
    render(<MilestonesPage />);
    expect(screen.getByText("Could not read the GitHub milestones")).toBeTruthy();
  });
});

// One mount, one hook (docs/modules/solitaire-agile.md, "Milestones: the tab and the
// award"): the wrapper (shared/Confetti.tsx) is the one importer of the package, the
// shell's ConfettiProvider is the one place that mounts the wrapper, and the award
// dialog is the one caller of useConfetti() -- confetti with no dialog around it to say
// why read as a glitch.
describe("the confetti: one mount, one hook, one caller", () => {
  const SRC = path.resolve(__dirname, "../..");
  const files = (dir: string): string[] =>
    fs.readdirSync(dir, { withFileTypes: true }).flatMap((e) => {
      const p = path.join(dir, e.name);
      if (e.isDirectory()) return files(p);
      return /\.tsx?$/.test(e.name) && !/\.test\.tsx?$/.test(e.name) ? [p] : [];
    });
  const rel = (p: string) => path.relative(SRC, p).split(path.sep).join("/");
  const reading = (re: RegExp) =>
    files(SRC)
      .filter((p) => re.test(fs.readFileSync(p, "utf8")))
      .map(rel);
  it("the package is the wrapper's alone", () => {
    expect(reading(/from\s+["']react-confetti["']/)).toEqual(["shared/Confetti.tsx"]);
  });
  it("the wrapper is mounted in one place, the shell's root, and only as a lazy part", () => {
    // A static import or a dynamic import() of the wrapper, from anywhere in the tree.
    expect(reading(/(?:from\s+|import\()["'](?:\.{1,2}\/)+(?:[\w/]*\/)?Confetti["']/)).toEqual([
      "shell/ConfettiProvider.tsx",
    ]);
    expect(reading(/from\s+["'](?:\.{1,2}\/)+(?:[\w/]*\/)?Confetti["']/)).toEqual([]);
  });
  it("the provider is mounted once, at the root, and the award dialog is the one caller", () => {
    expect(reading(/<ConfettiProvider>/)).toEqual(["shell/main.tsx"]);
    // A CALL of the hook -- `= useConfetti()` --, not a comment that names it.
    expect(reading(/=\s*useConfetti\(\)/)).toEqual(["modules/solitaireAgile/AwardDialog.tsx"]);
  });
});
