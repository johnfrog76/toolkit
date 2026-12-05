import { dayWords } from "../ado/milestones";
import type {
  ReleaseNoteGroup,
  ReleasePlanCard,
  ReleasePlanMilestone,
  ReleasesResponse,
} from "./api.solitaireAgile";

// The Releases tab's pages (docs/modules/solitaire-agile.md, "The Releases tab: one
// release per page"): the CLI's `Releases -AsJson` read, turned into one page per
// release -- every shipped release tag, oldest first, then the release in progress
// after the newest tag, which the tab opens on -- named for its plan's tag where a
// plan is titled with one, and holding the plan's cards. Every count and every
// sentence on a page is the verb's (`entriesLine`, `commitsLine`, `closing`,
// `progressLine`, `planLine`, `carriedLine`, `shippedLine`, each note's `heading`); this file adds only the words the
// browser draws around them.

/** A release's state, as its legend's pill says it. */
export type ReleaseState = "inProgress" | "shipped";

/** The pill's words. */
export const RELEASE_STATE_WORDS: Record<ReleaseState, string> = {
  inProgress: "In progress",
  shipped: "Shipped",
};

/** The frame inside a release that holds its GitHub milestones, labelled as GitHub's. */
export const RELEASE_MILESTONES_LABEL = "GitHub milestones";

/** The empty frame on the release in progress: its plan names no GitHub milestone yet
 *  (an order file's `**GitHub milestone:**` line is what attaches one). */
export const NO_RELEASE_MILESTONE = "No GitHub milestone is attached to this release yet.";
/** The empty frame on a shipped release: it is over, so nothing "yet". */
export const NO_SHIPPED_RELEASE_MILESTONE = "No GitHub milestone was attached to this release.";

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
 * milestone the release in progress's plan wraps (its order file's
 * `**GitHub milestone:**` lines): its issues closed of all of them, reached when every
 * one is, its page, and `line`, the verb's words for its progress or for a title the
 * repository does not have. A shipped release's frame has none yet.
 */
export type ReleaseMilestone = ReleasePlanMilestone;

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
  /** Why the plan's GitHub milestones were not read, the verb's sentence; "" otherwise. */
  milestonesLine: string;
  /** The plan, on the release in progress alone: its theme ("" unset), its cards in
   *  order (the carried first), its progress (null with no card) and why it lists no
   *  planned card ("" when it does). A shipped release has none of it. */
  theme: string;
  cards: ReleasePlanCard[];
  progress: { done: number; total: number; line: string } | null;
  planLine: string;
  /** The waiting changelog entries, grouped by kind in the fold's order; none on a shipped release. */
  notes: ReleaseNoteGroup[];
}

/** The plan's words around the verb's: the theme's label, and the list's name. */
export const themeWords = (theme: string): string => `Theme: ${theme}`;
export const planCardsName = (label: string): string => `Cards in ${label}`;

/** The notes' label, the verb's own words in the terminal ("Release notes so far"). */
export const RELEASE_NOTES_LABEL = "Release notes so far";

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

/** The read as pages: every release tag, oldest first, then the release in progress.
 *  None where the read could not happen. */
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
    milestones: [],
    milestonesLine: "",
    theme: "",
    cards: [],
    progress: null,
    planLine: "",
    notes: [],
  }));
  const next = read.next;
  if (!next) return shipped;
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
      milestonesLine: next.milestonesLine ?? "",
      theme: next.theme ?? "",
      cards: next.cards ?? [],
      progress:
        next.total && next.total > 0
          ? { done: next.done ?? 0, total: next.total, line: next.progressLine ?? "" }
          : null,
      planLine: next.planLine ?? "",
      notes: next.notes ?? [],
    },
  ];
}

/** Which page shows: the chosen one while it is still in the read, else the last --
 *  the release in progress (or, from an agent that predates it, the newest tag). */
export function pageIndex(pages: ReleasePage[], chosen: string | null): number {
  const at = chosen === null ? -1 : pages.findIndex((p) => p.key === chosen);
  return at >= 0 ? at : pages.length - 1;
}
