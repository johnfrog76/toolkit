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

/** The numbers of the issues Triage routed that now sit in a release on the list. */
export function landedNumbers(groups: BacklogGroup[], routed: number[]): number[] {
  const inRelease = new Set<number>();
  for (const g of groups) {
    if (g.kind !== "release") continue;
    for (const item of g.items) {
      const n = itemNumber(item);
      if (n !== null) inRelease.add(n);
    }
  }
  return routed.filter((n) => inRelease.has(n));
}

/**
 * The quiet line back from Triage: `routed` issues routed, `landed` of them in a
 * release. Nothing routed, no line ("").
 */
export function backFromTriageLine(routed: number, landed: number): string {
  if (routed <= 0) return "";
  if (routed === 1)
    return `Back from Triage: 1 issue routed, ${landed > 0 ? "in a release" : "not in a release"}.`;
  const where = landed >= routed ? "all" : landed > 0 ? String(landed) : "none";
  return `Back from Triage: ${routed} issues routed, ${where} in a release.`;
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
