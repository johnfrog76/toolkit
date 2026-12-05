import { dayWords } from "../ado/milestones";
import type {
  ReleaseCardRef,
  ReleaseCheckpoint,
  ReleaseLaterPlan,
  ReleaseNoteGroup,
  ReleasePlanCard,
  ReleaseReachedMilestone,
  ReleasesResponse,
} from "./api.solitaireAgile";

// The Releases tab's pages (docs/modules/solitaire-agile.md, "The Releases tab: one
// release per page"): the CLI's `Releases -AsJson` read, turned into a timeline, one
// page per release -- every shipped release tag, oldest first, then the release in
// progress after the newest tag, which the tab opens on -- named for its plan's tag
// where a plan is titled with one, and holding the plan's cards -- then each plan
// after it, in version order. Every count and every sentence on a page is the verb's
// (`entriesLine`, `commitsLine`, `closing`, `progressLine`, `planLine`, `carriedLine`,
// `shippedLine`, each note's `heading`); this file adds only the words the browser
// draws around them.

/** A release's state, as its legend's pill says it. */
export type ReleaseState = "inProgress" | "shipped" | "planned";

/** The pill's words. */
export const RELEASE_STATE_WORDS: Record<ReleaseState, string> = {
  inProgress: "In progress",
  shipped: "Shipped",
  planned: "Planned",
};

/** The frame inside a release that holds its GitHub milestones, labelled as GitHub's. */
export const RELEASE_MILESTONES_LABEL = "GitHub milestones";

/** The empty frame on the release in progress: its plan names no GitHub milestone yet
 *  (an order file's `**GitHub milestone:**` line is what attaches one). */
export const NO_RELEASE_MILESTONE = "No GitHub milestone is attached to this release yet.";
/** The empty frame on a shipped release: no GitHub milestone's last issue closed in its
 *  window -- after the release before it was cut, and by its own tag. */
export const NO_SHIPPED_RELEASE_MILESTONE = "No GitHub milestone was reached in this release.";

/** The tab's sentences where the read did not answer. */
export const RELEASES_UNREAD = "Could not read the releases";
export const RELEASES_AGENT_AWAY = "The agent did not answer. Nothing was read.";

/** Why the read failed, when the agent answered: its detail, else its status. */
export function releasesFailure(error: unknown): { answered: boolean; detail: string } {
  const e = error as { status?: unknown; data?: { detail?: unknown } } | undefined;
  // A number is an HTTP status: the agent answered, and the read failed (502, 503).
  // Anything else -- a fetch that never reached it, a timeout -- is losing the agent.
  if (typeof e?.status !== "number") return { answered: false, detail: RELEASES_AGENT_AWAY };
  const said = e.data?.detail;
  return {
    answered: true,
    detail:
      typeof said === "string" && said.trim()
        ? said
        : `The agent answered ${e.status}, and nothing was read.`,
  };
}
export const RELEASES_LOADING = "Reading the releases...";

/** The pager's landmark name. */
export const RELEASES_PAGER = "Releases, one per page";

/**
 * A GitHub milestone inside a release: what its row draws -- the verb's read of a
 * milestone a plan wraps (its order file's `**GitHub milestone:**` lines), or of one a
 * shipped release reached in its window: its issues closed of all of them, reached when
 * every one is, its page, and `line`, the verb's words for its progress or for a title the
 * repository does not have; on a shipped release, `reachedLine` says when.
 */
export type ReleaseMilestone = ReleaseReachedMilestone;

/** A shipped release's cards by what was planned for it, each group the verb's rows. */
export interface ShippedGroups {
  plannedShipped: ReleasePlanCard[];
  carried: ReleasePlanCard[];
  unplanned: ReleasePlanCard[];
}

/** The groups' names, in the order a shipped release draws them -- the verb's own words
 *  in the terminal. */
export const SHIPPED_GROUP_WORDS: Record<keyof ShippedGroups, string> = {
  plannedShipped: "Planned and shipped",
  carried: "Planned and carried forward",
  unplanned: "Shipped without being planned",
};
export const SHIPPED_GROUP_ORDER: (keyof ShippedGroups)[] = [
  "plannedShipped",
  "carried",
  "unplanned",
];
/** A group's list name: "Planned and shipped in v1.10.0". */
export const shippedGroupName = (key: keyof ShippedGroups, label: string): string =>
  `${SHIPPED_GROUP_WORDS[key]} in ${label}`;

/** One page of the tab: one release. */
export interface ReleasePage {
  /** The tag, or "next" for the release in progress. */
  key: string;
  /** What the legend names: the tag, or the verb's "Unreleased". */
  label: string;
  state: ReleaseState;
  /** The line under the legend, part by part: when (or how far), then its entries. */
  parts: string[];
  /** The release in progress's suggested version, the verb's line ("Suggested version:
   *  v1.3.0 (minor, from 2 added entries)", or why there is none); "" on a shipped
   *  release, and where the read already says why. */
  suggested: string;
  /** Open on GitHub: the tag's GitHub Release, or the compare view; "" where there is none. */
  url: string;
  /** The release in progress's last line: where it runs from and what ends it. */
  closing: string;
  milestones: ReleaseMilestone[];
  /** Whether the read said which milestones there are: false on a shipped release from an
   *  agent that predates them, where the frame claims nothing rather than "none reached". */
  milestonesKnown: boolean;
  /** That the GitHub milestones were not read, the verb's sentence; "" otherwise. */
  milestonesLine: string;
  /** Why not, in gh's own words, on a line of their own under that sentence; "" otherwise. */
  milestonesWhy: string;
  /** The plan's theme ("" unset) -- on a shipped release, the theme of the plan it had --
   *  and, on the release in progress and a plan alone, its cards in order (the carried
   *  first), its progress (null with no card) and why it lists no planned card ("" when
   *  it does). */
  theme: string;
  cards: ReleasePlanCard[];
  progress: { done: number; total: number; line: string } | null;
  planLine: string;
  /** The notes, grouped by kind in the fold's order: the waiting entries on the release in
   *  progress, a shipped release's own from its CHANGELOG.md section; none on a plan. */
  notes: ReleaseNoteGroup[];
  /** A shipped release's cards, by the shipped rule: one flat list. None on any other page. */
  shippedCards: ReleaseCardRef[];
  /** A shipped release no card was planned for: its cards as the verb's rows (the groups'
   *  row, with the state), one flat list with no heading; null where it had a plan, on any
   *  other page, and from an agent that predates the rows (shippedCards then stands). */
  shippedRows: ReleasePlanCard[] | null;
  /** A shipped release's cards by what was planned for it; null on any other page, on a
   *  release no card was planned for, and from an agent that predates them (the flat
   *  list then stands). */
  shippedGroups: ShippedGroups | null;
  /** Why neither planned group holds a card where cards were planned, the verb's; "". */
  plannedLine: string;
  /** Its checkpoints, the -rc tags inside it, oldest first, each with the cards first
   *  shipped at it; none on a plan. */
  checkpoints: ReleaseCheckpoint[];
}

/** The plan's words around the verb's: the theme's label, and the list's name. */
export const themeWords = (theme: string): string => `Theme: ${theme}`;
export const planCardsName = (label: string): string => `Cards in ${label}`;

/** The notes' label, the verb's own words in the terminal: "Release notes so far" on the
 *  release in progress, "Release notes" on a shipped release. */
export const RELEASE_NOTES_LABEL = "Release notes so far";
export const SHIPPED_NOTES_LABEL = "Release notes";

/** A shipped release's cards: the list's name, and the sentence where it shipped none. */
export const shippedCardsName = (label: string): string => `Cards shipped in ${label}`;
export const noShippedCards = (label: string): string => `No card shipped in ${label}.`;

/** The checkpoints: their region's name, and each one's words. */
export const CHECKPOINTS_LABEL = "Checkpoints";
export const checkpointCardsWords = (n: number): string =>
  n === 0 ? "no cards" : n === 1 ? "1 card" : `${n} cards`;

/** The key of the release in progress's page. */
export const NEXT_RELEASE_KEY = "next";

/** "Tagged 30 November 2026", or "" for a day that does not read. */
export function taggedWords(date: string): string {
  const day = dayWords(date);
  return day ? `Tagged ${day}` : "";
}

/** "3 of 5": where the pager stands. */
export const pageWords = (index: number, count: number): string => `${index + 1} of ${count}`;

/** A pager button's name: the way and the neighbouring release. */
export const previousName = (label: string): string => `Previous: ${label}`;
export const nextName = (label: string): string => `Next: ${label}`;

/** A plan row's id as the tracker names it: an issue no card is joined to by its number. */
export const planRowId = (card: ReleasePlanCard): string =>
  card.kind === "issue" ? `#${card.id}` : card.id;

/** A plan after the next release, as a page: Planned, no dates and no link -- nothing of
 *  it is tagged as a release -- its plan read as the next release's is, no notes, and its
 *  own checkpoints (vX.Y.Z-rc.N for its X.Y.Z). */
function plannedPage(plan: ReleaseLaterPlan): ReleasePage {
  return {
    key: plan.tag,
    label: plan.tag,
    state: "planned",
    parts: [],
    suggested: "",
    url: "",
    closing: "",
    milestones: plan.milestones ?? [],
    milestonesKnown: true,
    milestonesLine: plan.milestonesLine ?? "",
    milestonesWhy: plan.milestonesWhy ?? "",
    theme: plan.theme ?? "",
    cards: plan.cards ?? [],
    progress:
      plan.total && plan.total > 0
        ? { done: plan.done ?? 0, total: plan.total, line: plan.progressLine ?? "" }
        : null,
    planLine: plan.planLine ?? "",
    notes: [],
    shippedCards: [],
    shippedRows: null,
    shippedGroups: null,
    plannedLine: "",
    checkpoints: plan.checkpoints ?? [],
  };
}

/** The read as pages: every release tag, oldest first, then the release in progress, then
 *  each plan after it in version order. None where the read could not happen. */
export function releasePages(read: ReleasesResponse | undefined): ReleasePage[] {
  if (!read || !read.ok) return [];
  const shipped: ReleasePage[] = [...read.tags].reverse().map((t) => ({
    key: t.tag,
    label: t.tag,
    state: "shipped",
    parts: [taggedWords(t.date), t.entriesLine ?? ""].filter(Boolean),
    suggested: "",
    url: t.url ?? "",
    closing: "",
    milestones: t.milestones ?? [],
    milestonesKnown: t.milestones != null,
    milestonesLine: t.milestonesLine ?? "",
    milestonesWhy: t.milestonesWhy ?? "",
    theme: t.theme ?? "",
    cards: [],
    progress: null,
    planLine: "",
    notes: t.notes ?? [],
    shippedCards: t.cards ?? [],
    shippedRows: !t.plannedShipped && t.unplanned ? t.unplanned : null,
    shippedGroups: t.plannedShipped
      ? {
          plannedShipped: t.plannedShipped,
          carried: t.carried ?? [],
          unplanned: t.unplanned ?? [],
        }
      : null,
    plannedLine: t.plannedLine ?? "",
    checkpoints: t.checkpoints ?? [],
  }));
  const next = read.next;
  // A plan after the next release exists only beside a next one: it is above it.
  if (!next) return shipped;
  const later = (read.later ?? []).map(plannedPage);
  return [
    ...shipped,
    {
      key: NEXT_RELEASE_KEY,
      label: next.label,
      state: "inProgress",
      parts: [next.commitsLine, next.entriesLine].filter(Boolean),
      suggested: next.suggested?.line ?? "",
      url: next.url,
      closing: next.closing,
      milestones: next.milestones ?? [],
      milestonesKnown: true,
      milestonesLine: next.milestonesLine ?? "",
      milestonesWhy: next.milestonesWhy ?? "",
      theme: next.theme ?? "",
      cards: next.cards ?? [],
      progress:
        next.total && next.total > 0
          ? { done: next.done ?? 0, total: next.total, line: next.progressLine ?? "" }
          : null,
      planLine: next.planLine ?? "",
      notes: next.notes ?? [],
      shippedCards: [],
      shippedRows: null,
      shippedGroups: null,
      plannedLine: "",
      checkpoints: next.checkpoints ?? [],
    },
    ...later,
  ];
}

/** Which page shows: the chosen one while it is still in the read, else the release in
 *  progress -- the plans after it come later, and the tab never opens on one -- else, from
 *  an agent that predates it, the last page, the newest tag. */
export function pageIndex(pages: ReleasePage[], chosen: string | null): number {
  const at = chosen === null ? -1 : pages.findIndex((p) => p.key === chosen);
  if (at >= 0) return at;
  const next = pages.findIndex((p) => p.key === NEXT_RELEASE_KEY);
  return next >= 0 ? next : pages.length - 1;
}
