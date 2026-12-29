import { fireEvent, render, screen } from "@testing-library/react";
import { MilestonesCard } from "./MilestonesCard";
import {
  MILESTONE_STAGE_WORDS,
  milestoneStage,
  milestoneStateWords,
  milestoneTally,
  orderMilestones,
} from "./milestones";
import type { Milestone } from "./api.ado";

// The Milestones card on a GitHub Space's Stats tab. The example is this
// repo's own milestones at the time, as the issue gave them -- two reached
// and never closed, which is the second thing the card is for.
function ms(
  number: number,
  title: string,
  closed: number,
  open: number,
  extra: Partial<Milestone> = {},
): Milestone {
  return {
    number,
    title,
    repo: "toolkit",
    url: `https://github.com/johnfrog76/toolkit/milestone/${number}`,
    state: "open",
    open,
    closed,
    due: "",
    closed_at: "",
    reached: closed > 0 && open === 0,
    ...extra,
  };
}

const REPO: Milestone[] = [
  ms(1, "Next three: GitHub tracker", 7, 0),
  ms(2, "Next three: the Lounge", 1, 1),
  ms(3, "Next three: workflow settings", 3, 2),
  ms(4, "Phase 5: the first run", 1, 3),
  ms(5, "Phase 6: ledgers", 0, 1),
  ms(6, "Phase 8: the rename", 1, 0),
  ms(7, "Going public", 0, 1),
];

const useGetMilestonesQuery = jest.fn();
const refreshMilestones = jest.fn();
// What the card's latest Refresh answered: nothing yet, by default.
let refreshState: { isLoading: boolean; data?: unknown; error?: unknown } = { isLoading: false };
jest.mock("./api.ado", () => ({
  useGetMilestonesQuery: () => useGetMilestonesQuery(),
  useRefreshMilestonesMutation: () => [refreshMilestones, refreshState],
}));

/** The card items' titles, in the order drawn. */
const titles = (container: HTMLElement) =>
  Array.from(container.querySelectorAll("[data-card-item] strong")).map((t) => t.textContent);

function answer(milestones: Milestone[], extra: object = {}) {
  useGetMilestonesQuery.mockReturnValue({
    data: { supported: true, milestones, reason: null },
    isLoading: false,
    isFetching: false,
    error: undefined,
    refetch: jest.fn(),
    ...extra,
  });
}

describe("orderMilestones: in flight (most complete first), reached, not reached, empty", () => {
  it("orders the repo's own milestones", () => {
    expect(orderMilestones(REPO).map((m) => m.title)).toEqual([
      "Next three: workflow settings", // 3 of 5
      "Next three: the Lounge", // 1 of 2
      "Phase 5: the first run", // 1 of 4
      "Going public", // 0 of 1 -- title breaks the tie
      "Phase 6: ledgers", // 0 of 1
      "Next three: GitHub tracker", // reached, not closed
      "Phase 8: the rename", // reached, not closed
    ]);
  });

  it("puts a reached milestone still open on GitHub before the closed ones, then newest closed first; empty last", () => {
    const list = [
      ms(10, "empty", 0, 0),
      ms(11, "closed long ago", 2, 0, { state: "closed", closed_at: "2026-08-01" }),
      ms(12, "closed lately", 2, 0, { state: "closed", closed_at: "2026-09-20" }),
      ms(13, "reached, open", 2, 0),
      ms(14, "half", 1, 1),
    ];
    expect(orderMilestones(list).map((m) => m.title)).toEqual([
      "half",
      "reached, open",
      "closed lately",
      "closed long ago",
      "empty",
    ]);
  });

  const closedOn = (day: string) => ({ state: "closed" as const, closed_at: day });
  // One row for each of open/closed x reached/not x empty/not. A reached milestone
  // has issues, so the empty rows are never reached.
  it.each([
    ["open, every issue closed", ms(1, "a", 2, 0), "reached"],
    ["closed, every issue closed", ms(1, "a", 2, 0, closedOn("2026-09-01")), "reached"],
    ["open, issues open", ms(1, "a", 1, 1), "in flight"],
    ["open, none closed yet", ms(1, "a", 0, 2), "in flight"],
    ["closed, issues open", ms(1, "a", 1, 1, closedOn("2026-09-01")), "not reached"],
    ["closed, none closed", ms(1, "a", 0, 2, closedOn("2026-09-01")), "not reached"],
    ["open, no issues", ms(1, "a", 0, 0), "empty"],
    ["closed, no issues", ms(1, "a", 0, 0, closedOn("2026-09-01")), "empty"],
  ])("%s reads %s", (_shape, m, stage) => {
    expect(milestoneStage(m)).toBe(stage);
  });

  it("puts not reached after reached and before empty, newest closed first, then title", () => {
    const list = [
      ms(10, "empty", 0, 0),
      ms(11, "left long ago", 1, 1, closedOn("2026-08-01")),
      ms(12, "b left lately", 0, 1, closedOn("2026-09-20")),
      ms(13, "a left lately", 3, 1, closedOn("2026-09-20")),
      ms(14, "reached, closed", 2, 0, closedOn("2026-07-01")),
      ms(15, "half", 1, 1),
    ];
    expect(orderMilestones(list).map((m) => m.title)).toEqual([
      "half",
      "reached, closed",
      "a left lately",
      "b left lately",
      "left long ago",
      "empty",
    ]);
  });

  // [reached, in flight, issues left]
  it.each([
    [
      "a not-reached one counts in neither tile",
      [ms(1, "a", 1, 3, closedOn("2026-09-01"))],
      [0, 0, 3],
    ],
    [
      "its open issues are still left",
      [ms(1, "a", 1, 3, closedOn("2026-09-01")), ms(2, "b", 2, 0), ms(3, "c", 1, 2)],
      [1, 1, 5],
    ],
  ])("%s", (_name, list, [reached, inFlight, left]) => {
    expect(milestoneTally(list)).toEqual({ reached, inFlight, left });
  });

  it("the badge says not reached", () => {
    expect(MILESTONE_STAGE_WORDS["not reached"]).toBe("not reached");
  });

  it("names what is left: reached-not-closed, a closed date, or nothing", () => {
    expect(milestoneStateWords(ms(1, "a", 7, 0))).toBe("reached, not closed");
    expect(
      milestoneStateWords(ms(1, "a", 7, 0, { state: "closed", closed_at: "2026-09-03" })),
    ).toBe("closed 3 September 2026");
    expect(milestoneStateWords(ms(1, "a", 1, 1))).toBe("");
  });
});

describe("the Milestones card", () => {
  it("is the GitHub milestones panel: the tally in the shared tile, then the rows in order", () => {
    answer(REPO);
    const { container } = render(<MilestonesCard />);
    expect(screen.getByText("GitHub milestones")).toBeTruthy();
    const tiles = Array.from(container.querySelectorAll("[data-stat-tile]")).map(
      (t) => t.textContent,
    );
    expect(tiles).toEqual(["2reached", "5in flight", "8issues left"]);
    // A list panel: the first page of the shared order (orderMilestones).
    const drawn = titles(container);
    expect(drawn.length).toBeGreaterThan(0);
    expect(drawn).toEqual(
      orderMilestones(REPO)
        .slice(0, drawn.length)
        .map((m) => m.title),
    );
  });

  it("a reached milestone still open on GitHub says the one thing left", () => {
    answer([ms(1, "Next three: GitHub tracker", 7, 0), ms(6, "Phase 8: the rename", 1, 0)]);
    render(<MilestonesCard />);
    expect(screen.getAllByText("reached, not closed")).toHaveLength(2);
  });

  it("links each milestone to GitHub, its one action, named for the milestone", () => {
    answer([ms(1, "Next three: GitHub tracker", 7, 0)]);
    render(<MilestonesCard />);
    // Visible "Open on GitHub"; its name carries the milestone, so a list of them is told apart.
    const link = screen.getByRole("link", { name: "Open on GitHub: Next three: GitHub tracker" });
    expect(link.getAttribute("aria-label")).toBe("Open on GitHub: Next three: GitHub tracker");
    expect(link.getAttribute("href")).toBe("https://github.com/johnfrog76/toolkit/milestone/1");
  });

  it("Refresh reads past the agent's kept read", () => {
    answer(REPO);
    refreshMilestones.mockClear();
    render(<MilestonesCard />);
    fireEvent.click(screen.getByRole("button", { name: /refresh/i }));
    expect(refreshMilestones).toHaveBeenCalledTimes(1);
  });

  it("a Refresh that could not read says so, rather than the kept rows looking refreshed", () => {
    answer(REPO);
    for (const [state, sentence] of [
      [
        {
          isLoading: false,
          data: { supported: true, milestones: [], reason: "gh: Not logged in" },
        },
        "gh: Not logged in",
      ],
      [{ isLoading: false, error: { status: 500 } }, "GitHub did not answer. Nothing was read."],
    ] as const) {
      refreshState = state;
      const { container, unmount } = render(<MilestonesCard />);
      expect(screen.getByText("Could not read the GitHub milestones")).toBeTruthy();
      expect(screen.getByText(sentence)).toBeTruthy();
      expect(titles(container)).toEqual([]);
      unmount();
    }
    // A Refresh that read: the rows.
    refreshState = { isLoading: false, data: { supported: true, milestones: REPO, reason: null } };
    const { container } = render(<MilestonesCard />);
    expect(titles(container).length).toBeGreaterThan(0);
    refreshState = { isLoading: false };
  });

  it("says where milestones are made when there are none", () => {
    answer([]);
    render(<MilestonesCard />);
    expect(screen.getByText("No GitHub milestones yet")).toBeTruthy();
    expect(screen.getByText(/GitHub milestones are made on GitHub/)).toBeTruthy();
  });

  it("a reason with no rows is the error, never an empty list", () => {
    answer([], { data: { supported: true, milestones: [], reason: "gh: Not logged in" } });
    render(<MilestonesCard />);
    expect(screen.getByText("Could not read the GitHub milestones")).toBeTruthy();
    expect(screen.getByText("gh: Not logged in")).toBeTruthy();
  });

  it("is absent where the route says unsupported", () => {
    useGetMilestonesQuery.mockReturnValue({
      data: { supported: false, milestones: [] },
      isLoading: false,
      isFetching: false,
      refetch: jest.fn(),
    });
    const { container } = render(<MilestonesCard />);
    expect(container.innerHTML).toBe("");
  });
});
