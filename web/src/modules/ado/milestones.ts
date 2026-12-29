// The GitHub milestones panel's rules (MilestonesPanel.tsx), pure so a table can
// hold them without a store. "Reached" is the agent's derived word (every issue
// closed, at least one issue); this file says what a row is CALLED and in what
// ORDER rows go. The panel is drawn in two places -- the Stats tab's card (core)
// and Team Agile's Releases tab -- and both read these, so a milestone reads the
// same in each (#321).
import type { Milestone } from "./api.ado";

/** What the panel and each row call their source: the tracker's milestone, never
 *  the toolkit's own release (the releases design, "Two words, never mixed"). */
export const GITHUB_MILESTONE = "GitHub milestone";
/** The panel's title, in both places it is drawn. */
export const GITHUB_MILESTONES = "GitHub milestones";

/** The ONE store tag both milestone reads provide -- the Stats card's GET /api/milestones and
 *  Team Agile's GET /api/ritual/milestones, which the agent serves from one kept read. Either
 *  page's Refresh, and every write that can move an issue between milestones (NewItem,
 *  EditItem, CloseItem, Route), invalidates it, so the two pages refetch together and never
 *  hold different moments. A plain string here, in the core, so the module reads it without
 *  importing anything it should not. */
export const MILESTONES_TAG = "Milestones";

/** Milestone names in the order every picker lists them: A to Z, case ignored, so a
 *  list reads the same wherever it is chosen from. Numbers sort by value, so v1.9.0
 *  comes before v1.10.0 and Sprint 9 before Sprint 10. Names that differ only in case
 *  keep a fixed order (lower case first) rather than the order they arrived in.
 *  Returns a new array and leaves the input alone. */
export function sortMilestoneTitles(titles: readonly string[]): string[] {
  return [...titles].sort(
    (a, b) =>
      a.localeCompare(b, undefined, { sensitivity: "base", numeric: true }) ||
      (a < b ? 1 : a > b ? -1 : 0),
  );
}

/** Where a milestone stands: on its way, arrived, closed on GitHub before it
 *  arrived (issues still open), or holding nothing yet. */
export type MilestoneStage = "in flight" | "reached" | "not reached" | "empty";

/** A row's badge: its stage, or `awarded` -- a reached milestone whose award this
 *  browser has shown. Only Team Agile answers `awarded` (its award.ts); the core's
 *  card never does, so the word is here and the rule is the module's. */
export type MilestoneBadgeStage = MilestoneStage | "awarded";

/** What a row's badge says. */
export const MILESTONE_STAGE_WORDS: Record<MilestoneBadgeStage, string> = {
  "in flight": "in flight",
  reached: "reached",
  awarded: "awarded",
  "not reached": "not reached",
  empty: "no issues yet",
};

const MONTHS = [
  "January",
  "February",
  "March",
  "April",
  "May",
  "June",
  "July",
  "August",
  "September",
  "October",
  "November",
  "December",
];

/** A YYYY-MM-DD day as "D Month YYYY"; "" for anything that is not a day. */
export function dayWords(day: string | undefined): string {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(day ?? "");
  if (!m) return "";
  const month = MONTHS[Number(m[2]) - 1];
  return month ? `${Number(m[3])} ${month} ${m[1]}` : "";
}

/** "5 of 8 closed" -- the tracker's own two numbers. */
export const countWords = (m: Milestone): string => `${m.closed} of ${m.open + m.closed} closed`;

export function milestoneStage(m: Milestone): MilestoneStage {
  if (m.reached) return "reached";
  if (m.open + m.closed === 0) return "empty";
  return m.state === "closed" ? "not reached" : "in flight";
}

/** Closed of total, 0 when there is nothing to close. */
export function milestoneProgress(m: Milestone): number {
  const total = m.open + m.closed;
  return total === 0 ? 0 : m.closed / total;
}

/** The row's one sentence about its state -- what is left to do, if anything.
 *  A reached milestone GitHub still shows open is the one thing left on the
 *  tracker, so it says so; a closed one wears its closed date. */
export function milestoneStateWords(m: Milestone): string {
  if (m.state === "closed") {
    const day = dayWords(m.closed_at);
    return day ? `closed ${day}` : "closed";
  }
  if (m.reached) return "reached, not closed";
  return "";
}

const STAGE_RANK: Record<MilestoneStage, number> = {
  "in flight": 0,
  reached: 1,
  "not reached": 2,
  empty: 3,
};

/** In flight first (most complete at the top), then reached (the ones still
 *  open on GitHub first, then newest closed), then not reached (newest closed
 *  first), then empty. Title breaks a tie. */
export function orderMilestones(list: Milestone[]): Milestone[] {
  return [...list].sort((a, b) => {
    const sa = milestoneStage(a);
    const sb = milestoneStage(b);
    if (sa !== sb) return STAGE_RANK[sa] - STAGE_RANK[sb];
    if (sa === "in flight") {
      const d = milestoneProgress(b) - milestoneProgress(a);
      if (d !== 0) return d;
    }
    if (sa === "reached") {
      const openA = a.state === "closed" ? 1 : 0;
      const openB = b.state === "closed" ? 1 : 0;
      if (openA !== openB) return openA - openB;
    }
    if (sa === "reached" || sa === "not reached") {
      if (a.closed_at !== b.closed_at) return b.closed_at.localeCompare(a.closed_at);
    }
    return a.title.localeCompare(b.title);
  });
}

/** The tile row above the list: reached, in flight, issues left. */
export function milestoneTally(list: Milestone[]): {
  reached: number;
  inFlight: number;
  left: number;
} {
  let reached = 0;
  let inFlight = 0;
  let left = 0;
  for (const m of list) {
    const s = milestoneStage(m);
    if (s === "reached") reached++;
    else if (s === "in flight") inFlight++;
    left += m.open;
  }
  return { reached, inFlight, left };
}
