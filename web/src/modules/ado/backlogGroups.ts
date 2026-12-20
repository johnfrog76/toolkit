import { isReleaseState, RELEASE_STATE_WORDS } from "../../shell/releaseStates";
import type { BacklogIssue, BacklogResponse, BacklogRow } from "./api.ado";

// The Backlog list's rules, as data: which group an item is in, in what order,
// what the count line says and how a sort reorders a group. The agent decides
// every item's release (agent/core/parsers.py backlog_issues); this only
// arranges what it was given, so the page and its tests read one rule.

/** One line of the list: a card (ranked or not), or an open issue no card holds. */
export type BacklogItem =
  | { kind: "card"; key: string; row: BacklogRow }
  | { kind: "issue"; key: string; issue: BacklogIssue };

export type BacklogGroupKind = "release" | "cards" | "issues";

export interface BacklogGroup {
  key: string;
  kind: BacklogGroupKind;
  /** The release's title, or the group's name. */
  title: string;
  /** The short muted hint after the title: a release's state word, when the agent
   *  knows one, then whether it is ranked, joined by HINT_SEPARATOR. */
  hint: string;
  items: BacklogItem[];
  /** How many of `items`, from the first, are the release's ranked cards: the rows
   *  Reorder moves. 0 for a group that is not a release. */
  ranked: number;
}

export const NO_RELEASE_TITLE = "Cards with no release";
export const NO_CARD_TITLE = "Issues with no card";
export const NOTHING_RANKED = "nothing ranked yet";
/** What joins the parts of a group's hint. */
export const HINT_SEPARATOR = " · ";

/** A release group's state word, lowercased as the line writes it -- the Releases tab's
 *  own name for it -- or "" where the agent sent none (an older agent, no clone to read,
 *  or a release the Releases read does not know). */
export function releaseStateWord(data: BacklogResponse, title: string): string {
  const state = data.releases?.[title];
  return isReleaseState(state) ? RELEASE_STATE_WORDS[state].toLowerCase() : "";
}

const cardItem = (row: BacklogRow): BacklogItem => ({ kind: "card", key: `card:${row.id}`, row });
const issueItem = (issue: BacklogIssue): BacklogItem => ({
  kind: "issue",
  key: `issue:${issue.url || issue.number}`,
  issue,
});

/**
 * The groups, in the list's order: each release by its title, in the order the
 * agent gave the rows (a release with an order file first, by its day, as the
 * CLI's Backlog prints), a release the wrap alone names after them; inside one,
 * its ranked cards in rank order, then its unranked cards, then the issues its
 * GitHub milestone placed there. Then the cards with no release, oldest first,
 * and the issues with no card, newest first -- each as the agent ordered them.
 * A group with nothing in it is not drawn; when the tracker did not answer
 * there are no issues to group, and the page says why at its foot.
 */
export function backlogGroups(data: BacklogResponse | undefined): BacklogGroup[] {
  if (!data) return [];
  const releases = new Map<
    string,
    { ranked: BacklogRow[]; rest: BacklogRow[]; issues: BacklogIssue[] }
  >();
  const release = (title: string) => {
    let g = releases.get(title);
    if (!g) {
      g = { ranked: [], rest: [], issues: [] };
      releases.set(title, g);
    }
    return g;
  };
  const loose: BacklogRow[] = [];
  for (const row of data.rows) {
    if (!row.release) loose.push(row);
    else if (row.rank !== null && !row.from_milestone) release(row.release).ranked.push(row);
    else release(row.release).rest.push(row);
  }
  // A card carried from a tagged release leads the group's UNRANKED rows, after the ranked ones so
  // ranks read 1..n from the top. Releases lists the carried before every other card: the one
  // difference from its order.
  for (const g of releases.values()) {
    g.rest = [...g.rest.filter((r) => r.carried_from), ...g.rest.filter((r) => !r.carried_from)];
  }
  const noCard: BacklogIssue[] = [];
  for (const issue of data.issues ?? []) {
    if (issue.release) release(issue.release).issues.push(issue);
    else noCard.push(issue);
  }

  const groups: BacklogGroup[] = [];
  for (const [title, g] of releases) {
    groups.push({
      key: `release:${title}`,
      kind: "release",
      title,
      hint: [releaseStateWord(data, title), g.ranked.length > 0 ? "ranked" : NOTHING_RANKED]
        .filter(Boolean)
        .join(HINT_SEPARATOR),
      ranked: g.ranked.length,
      items: [
        ...[...g.ranked].sort((a, b) => (a.rank ?? 0) - (b.rank ?? 0)).map(cardItem),
        ...g.rest.map(cardItem),
        ...g.issues.map(issueItem),
      ],
    });
  }
  if (loose.length > 0) {
    groups.push({
      key: "cards",
      kind: "cards",
      title: NO_RELEASE_TITLE,
      hint: "not ranked · oldest first · ⋯ chooses its release",
      ranked: 0,
      items: loose.map(cardItem),
    });
  }
  if (noCard.length > 0) {
    groups.push({
      key: "issues",
      kind: "issues",
      title: NO_CARD_TITLE,
      hint: "not ranked · newest first",
      ranked: 0,
      items: noCard.map(issueItem),
    });
  }
  return groups;
}

const plural = (n: number, one: string, many: string) => `${n} ${n === 1 ? one : many}`;

/** The header's muted count line: ranked, waiting for a release, issues with no card. */
export function backlogCountLine(data: BacklogResponse | undefined): string {
  if (!data) return "";
  const ranked = data.rows.filter((r) => r.rank !== null && !r.from_milestone).length;
  const waiting = data.rows.filter((r) => !r.release).length;
  const parts = [`${ranked} ranked`, `${waiting} waiting for a release`];
  if (data.tracker?.ok) {
    parts.push(plural((data.issues ?? []).length, "issue with no card", "issues with no card"));
  }
  return parts.join(" · ");
}

/** The Sort select's choices, Rank first: the list's own order. */
export const BACKLOG_SORTS = [
  { value: "rank", label: "Rank" },
  { value: "opened", label: "Opened newest" },
  { value: "type", label: "Type" },
  { value: "severity", label: "Severity" },
  { value: "title", label: "Title" },
] as const;

export type BacklogSort = (typeof BACKLOG_SORTS)[number]["value"];

export function sortLabel(sort: BacklogSort): string {
  return BACKLOG_SORTS.find((s) => s.value === sort)?.label ?? sort;
}

/** What a row shows, card or issue alike. */
export function itemFields(item: BacklogItem): {
  title: string;
  type: string;
  severity: string;
  opened: string;
} {
  return item.kind === "card"
    ? {
        title: item.row.title,
        type: item.row.type,
        severity: item.row.severity,
        opened: item.row.opened,
      }
    : {
        title: item.issue.title,
        type: "",
        severity: item.issue.severity,
        opened: item.issue.opened,
      };
}

// "" sorts last whichever way a column goes: an item with no value has not
// earned a place among the ones that have one.
function byText(a: string, b: string, descending = false): number {
  if (!a !== !b) return a ? -1 : 1;
  const c = a.localeCompare(b, undefined, { sensitivity: "base" });
  return descending ? -c : c;
}

/**
 * A group's items under a sort. Rank is the group as given. Every other sort is
 * a view: it reorders inside the group and writes nothing, a tie keeping the
 * group's own order. Severity follows Triage's labels in the ceremony's order
 * (Config/ceremonies.json, served as the read's `severities`); a label it does
 * not list after those, by name; none last.
 */
export function sortItems(
  items: BacklogItem[],
  sort: BacklogSort,
  severities: string[] = [],
): BacklogItem[] {
  if (sort === "rank") return items;
  const sevRank = (s: string) => {
    if (!s) return Number.MAX_SAFE_INTEGER;
    const i = severities.indexOf(s);
    return i === -1 ? severities.length : i;
  };
  return [...items].sort((x, y) => {
    const a = itemFields(x);
    const b = itemFields(y);
    switch (sort) {
      case "opened":
        return byText(a.opened, b.opened, true);
      case "type":
        return byText(a.type, b.type);
      case "severity":
        return sevRank(a.severity) - sevRank(b.severity) || byText(a.severity, b.severity);
      case "title":
        return byText(a.title, b.title);
    }
    return 0;
  });
}

/** The item's issue number: a card's joined issue, or the open issue itself; null for a card with none. */
export function itemNumber(item: BacklogItem): number | null {
  return item.kind === "card" ? item.row.number : item.issue.number;
}

/** The item's release, "" for none: what decides whether its row offers to choose one. */
export function itemRelease(item: BacklogItem): string {
  return item.kind === "card" ? item.row.release : item.issue.release;
}

/**
 * What the row picker follows an item by. An issue and the card made for it are
 * one item, so the key is the issue's number where there is one -- the picker
 * stays on the row when Make the card has written the card and the list reads it
 * back as a card -- else the card's id.
 */
export function pickKey(item: BacklogItem): string {
  const n = itemNumber(item);
  if (n !== null) return `#${n}`;
  return `card:${item.kind === "card" ? item.row.id : ""}`;
}

/** The releases a row with none may be planned into: the list's release groups, in its order. */
export function releaseTitles(groups: BacklogGroup[]): string[] {
  return groups.filter((g) => g.kind === "release").map((g) => g.title);
}

/** An issue Triage routed that now sits in a release on the list, and that release. */
export interface Landed {
  number: number;
  release: string;
}

/** The issues Triage routed that now sit in a release on the list, each with its release. */
export function landedIssues(groups: BacklogGroup[], routed: number[]): Landed[] {
  const releaseOf = new Map<number, string>();
  for (const g of groups) {
    if (g.kind !== "release") continue;
    for (const item of g.items) {
      const n = itemNumber(item);
      if (n !== null && !releaseOf.has(n)) releaseOf.set(n, g.title);
    }
  }
  return routed
    .filter((n) => releaseOf.has(n))
    .map((n) => ({ number: n, release: releaseOf.get(n)! }));
}

/** The numbers of the issues Triage routed that now sit in a release on the list. */
export function landedNumbers(groups: BacklogGroup[], routed: number[]): number[] {
  return landedIssues(groups, routed).map((l) => l.number);
}

/**
 * The line back from Triage: how many issues were routed, and where those that are in
 * a release now sit -- the release by name when they share one. They arrive placed by
 * their milestone, not ranked, so the line says "in", never where in the order. Every
 * landed row wears `new` while the line is up, so the line says so. Nothing routed, no
 * line ("").
 */
export function backFromTriageLine(routed: number, landed: Landed[]): string {
  if (routed <= 0) return "";
  const head = `Back from Triage: ${routed === 1 ? "1 issue" : `${routed} issues`} routed`;
  const m = landed.length;
  if (m === 0) return `${head}, ${routed === 1 ? "not in a release" : "none in a release"}.`;
  const releases = new Set(landed.map((l) => l.release));
  const where = releases.size === 1 ? `in ${landed[0].release}` : "in a release";
  const which =
    m < routed
      ? `${m} of them ${where}`
      : routed === 1
        ? where
        : routed === 2
          ? `both ${where}`
          : `all ${routed} ${where}`;
  return `${head}, ${which}, marked new.`;
}

/** How many open issues wait for Team Agile's triage: nobody has them yet (unrouted). */
export function triageWaiting(groups: { unrouted: number }[] | undefined): number {
  return (groups ?? []).reduce((n, g) => n + (g.unrouted || 0), 0);
}

const DAY = /^(\d{4})-(\d{2})-(\d{2})$/;
const DAY_FORMAT = new Intl.DateTimeFormat("en-US", {
  month: "short",
  day: "numeric",
  year: "numeric",
  timeZone: "UTC",
});

/** An ISO day as a short date with the month named, in UTC; "" for none, and anything else as it came. */
export function openedLabel(day: string): string {
  const m = DAY.exec(day || "");
  if (!m) return day || "";
  return DAY_FORMAT.format(new Date(Date.UTC(Number(m[1]), Number(m[2]) - 1, Number(m[3]))));
}

/**
 * What the page shows while a write is held, before the hub says it: a release's
 * ranked rows in a new order, and items the picker placed in a release. Undo and a
 * refusal put it back; the next read after the last write is the hub's own answer.
 */
export interface HeldView {
  /** A release's ranked rows, by item key, in the order the page shows. */
  order: Record<string, string[]>;
  /** An item placed in a release by the picker, by its pickKey: the release. */
  placed: Record<string, string>;
}

export const NO_HELD_VIEW: HeldView = { order: {}, placed: {} };

/**
 * The groups as the page shows them while writes are held: each placed item taken
 * out of its group and put at the bottom of its release's ranked rows (where Plan
 * puts it), and each release held in a new order drawn in that order. A group left
 * empty is not drawn; a release that now holds a ranked row says so.
 */
export function heldGroups(groups: BacklogGroup[], view: HeldView): BacklogGroup[] {
  const placed = Object.entries(view.placed);
  if (placed.length === 0 && Object.keys(view.order).length === 0) return groups;
  const moving = new Map<string, BacklogItem>();
  for (const g of groups)
    for (const item of g.items)
      if (view.placed[pickKey(item)] && g.kind !== "release") {
        moving.set(pickKey(item), item);
      }
  const out: BacklogGroup[] = [];
  for (const g of groups) {
    if (g.kind !== "release") {
      const items = g.items.filter((i) => !moving.has(pickKey(i)));
      if (items.length > 0) out.push({ ...g, items });
      continue;
    }
    let ranked = g.items.slice(0, g.ranked);
    const rest = g.items.slice(g.ranked);
    const order = view.order[g.title];
    if (order) {
      const at = new Map(order.map((k, i) => [k, i]));
      ranked = ranked
        .map((item, i) => ({ item, i }))
        .sort(
          (a, b) =>
            (at.get(a.item.key) ?? order.length + a.i) - (at.get(b.item.key) ?? order.length + b.i),
        )
        .map((x) => x.item);
    }
    const landing = placed
      .filter(([key, release]) => release === g.title && moving.has(key))
      .map(([key]) => moving.get(key)!);
    const count = ranked.length + landing.length;
    out.push({
      ...g,
      hint: count > 0 ? "ranked" : NOTHING_RANKED,
      ranked: count,
      items: [...ranked, ...landing, ...rest],
    });
  }
  return out;
}

/** A release's ranked keys with one moved to a place counted from 1 (clamped to the list). */
export function moveKey(keys: string[], key: string, to: number): string[] {
  const from = keys.indexOf(key);
  if (from === -1) return keys;
  const rest = keys.filter((k) => k !== key);
  const at = Math.max(0, Math.min(rest.length, to - 1));
  return [...rest.slice(0, at), key, ...rest.slice(at)];
}

/**
 * Where a drop lands, counted from 1: the dragged row was at `from` (from 0), and
 * the line is drawn before row `slot` (from 0; the row count for after the last).
 * The same place it started from is null, a drop that moves nothing.
 */
export function dropPlace(from: number, slot: number): number | null {
  const to = slot > from ? slot - 1 : slot;
  return to === from ? null : to + 1;
}

/** The hold line's words for a ranked move: "Moved <named> to <place> in <release>." */
export function movedLine(named: string, to: number, release: string): string {
  return `Moved ${named} to ${to} in ${release}.`;
}

/** What is said after Undo while an older move is still held or on its way: the newest
 *  alone was taken back, so the words name it rather than say nothing was written. */
export function undoneLine(named: string): string {
  return `Undone. ${named} is back where it was.`;
}

/** The hold line's words for an item the picker placed: "Planned <named> in <release>." */
export function plannedLine(named: string, release: string): string {
  return `Planned ${named} in ${release}.`;
}
