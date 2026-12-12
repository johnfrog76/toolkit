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
  /** The short muted hint after the title. */
  hint: string;
  items: BacklogItem[];
}

export const NO_RELEASE_TITLE = "Cards with no release";
export const NO_CARD_TITLE = "Issues with no card";
export const NOTHING_RANKED = "Nothing ranked yet";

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
 * A group with nothing in it is not drawn, except the issues' when the tracker
 * did not answer (the page says why there).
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
      hint: g.ranked.length > 0 ? "ranked" : NOTHING_RANKED,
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
      hint: "not ranked · oldest first",
      items: loose.map(cardItem),
    });
  }
  if (noCard.length > 0) {
    groups.push({
      key: "issues",
      kind: "issues",
      title: NO_CARD_TITLE,
      hint: "not ranked · newest first",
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
 * group's own order. Severity follows the Space's severity labels in order
 * (sev1 before sev2), else by name; none last.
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

/** The severities the list's rows carry, in label order -- the sort's order when the
 *  page has no list of its own (the agent serves the labels, not the vocabulary). */
export function severitiesOf(data: BacklogResponse | undefined): string[] {
  if (!data) return [];
  const seen = new Set<string>();
  for (const r of data.rows) if (r.severity) seen.add(r.severity);
  for (const i of data.issues ?? []) if (i.severity) seen.add(i.severity);
  return [...seen].sort((a, b) => a.localeCompare(b, undefined, { numeric: true }));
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
