import type { PromptInfo } from "./api.ado";
import { laneFor } from "./legalMoves";
import { sortMilestoneTitles } from "./milestones";

// Which cards are SHOWN, decided once. The list (PromptStatus) and the board
// (Board) are two pictures of the same cards under the same filters; if each
// kept its own predicates, the day they disagreed the board would be showing a
// different set of cards than the list beside it and nobody could say which was
// right. They were inline in PromptStatus.tsx until the board needed them too.

export interface PromptFilter {
  /** A repo tag from the filter drawer, or null. Matched against the ADO link; a card with no ADO link is never hidden by it. */
  activeRepo: string | null;
  /** A lane, or "All". Kept is every card the Board DRAWS in that lane (laneFor), so
   *  on an Azure DevOps Space, which draws no Backlog lane, Active keeps a Backlog-state card. */
  status: string;
  /** The Space's tracker (`/env`'s), which decides the lane a card is drawn in. */
  tracker?: string;
  /** Free text: file, title, the ADO link -- or an exact card id. Several
   *  words match in any order. */
  text: string;
  /** A sprint name, or "All". The Board's Sprint axis. */
  sprint?: string;
  /** A milestone, WHOLE (the card model's `milestone`), or "All". The Board's Release axis. */
  milestone?: string;
  /** One tag (the card model's `tags`, compared ignoring case), or "All". The Board's Tag axis. */
  tag?: string;
  /** A card type as the heading names it ("Bug", "User Story"), UNTYPED for a
   *  card whose heading names no configured type, or "All". */
  type?: string;
  /** Linked, Custom, or "All" -- the filter drawer's linkedness row. */
  link?: string;
}

/** Does this card have a tracker's ledger behind it? The question a MIXED
 *  Space raises. The words are the drawer's; the fact is the card model's
 *  `linked`, which the agent derives from the one tracker-link rule -- an
 *  `https://` `**ADO Link:**`, while a `(not linked ...)` placeholder is custom
 *  (agent/core/parsers.py). Nothing here reads the link itself, and the filter
 *  never cares WHICH tracker: that is the badge's question. */
export type LinkFilter = "All" | "Linked" | "Custom";

/** The bucket for a card whose heading names no configured type. It is a
 *  badge of its own on the type row, and it is inside "All": a type filter
 *  shows and hides, and only an active badge ever hides a card. */
export const UNTYPED = "Untyped";

/** The Azure DevOps project a work item link names: the path segment before
 *  `_workitems` -- `https://dev.azure.com/<org>/<project>/_workitems/edit/<id>`, the
 *  older `https://<org>.visualstudio.com/<project>/_workitems/...`, and either with a
 *  collection before the project. Percent-decoded, so `Acme%20Project` is
 *  `Acme Project`. `null` for a link that is not a work item address. */
export function adoLinkProject(url: string): string | null {
  let path: string;
  try {
    path = new URL(url).pathname;
  } catch {
    return null;
  }
  const parts = path.split("/").filter(Boolean);
  const at = parts.indexOf("_workitems");
  if (at < 1) return null;
  try {
    return decodeURIComponent(parts[at - 1]);
  } catch {
    return parts[at - 1];
  }
}

/** Whether choosing project `repo` keeps this card. A card matches a project when its
 *  work item link names THAT project as the project part of the address
 *  (adoLinkProject) -- never when the name merely appears somewhere in the link, so a
 *  card linked to AppX is not App's. Compared ignoring case, because Azure DevOps
 *  project names are: `AppX` and `appx` cannot both exist in one organisation.
 *  A card that names no Azure DevOps project -- no link at all, a link to another
 *  tracker, or a link that is not a work item address -- belongs to none of the
 *  row's projects, and choosing a project is no reason to hide it. It stays in view
 *  under every project; only a card whose link names a DIFFERENT project is filtered
 *  out. (A `Repo:` line to place such a card would be a card-contract change,
 *  docs/hub/cards.md, and is not built.) The Project row's counts are this rule too
 *  (focusFilterAxes.ts), so a project's count is the cards choosing it shows. */
export function matchesRepo(p: PromptInfo, repo: string): boolean {
  if (!p.ado_url || p.tracker === "github") return true;
  const project = adoLinkProject(p.ado_url);
  return project === null || project.toLowerCase() === repo.toLowerCase();
}

// The one box is dual entry (the owner: "the card id filter is absolutely needed
// for list because it functions as dual entry"): an exact id first, then a
// substring of the file, the title or the link -- and the
// words typed in any order, so `angular signals` finds "Signals in Angular".
// No typo tolerance: on a 250-file corpus a loose match mostly produces false
// hits, and a filter that shows the wrong card is worse than one that shows
// none.
function matchesText(p: PromptInfo, text: string): boolean {
  const typed = text.trim();
  const needle = typed.toLowerCase();
  if (!needle) return true;
  if ((p.id ?? "").toLowerCase() === needle) return true;
  const haystack = `${p.file} ${p.title}`.toLowerCase();
  if (haystack.includes(needle)) return true;
  if (p.ado_url && p.ado_url.includes(typed)) return true;
  const words = needle.split(/\s+/).filter(Boolean);
  return words.length > 1 && words.every((w) => haystack.includes(w));
}

function matchesType(p: PromptInfo, type: string): boolean {
  return typeChipShows(p.type, type);
}

// The type row is one question asked of every panel it sits above: does a
// thing of THIS type show under THAT chip? A card answers with its heading's
// type; a tracker work item and a review row answer through the helpers below,
// so there is one rule and one list of type names -- the configured table.

/** Does a thing whose card type is `type` show under the type row's `chip`?
 *  `type` is a configured name, `null` for a thing that names no configured
 *  type (the Untyped chip's), or `undefined` when its type cannot be read at
 *  all -- which shows under All and under no chip, Untyped included: a chip is
 *  a claim about the type, and nothing here can back it. */
export function typeChipShows(type: string | null | undefined, chip: string): boolean {
  if (chip === "All") return true;
  if (type === undefined) return false;
  return chip === UNTYPED ? type === null : type === chip;
}

/** A tracker work item's type, read through the configured type table
 *  (`workItemTypes`, served by /env as `cardTypes`): the configured name it
 *  matches, ignoring case, or `null` -- untyped -- for a type the table does not
 *  name (an Epic, say). The same table names a card's type, so a Bug work item
 *  and a Bug card answer the same chip, and no second list of names exists. */
export function workItemCardType(type: string, configured: string[]): string | null {
  const t = type.trim().toLowerCase();
  return configured.find((name) => name.toLowerCase() === t) ?? null;
}

/** A review row's type is its CARD's: the card list's own `type`, found by the
 *  file the row was read from. `undefined` when the list does not hold that file
 *  (not loaded yet, or the card left `current/` since), so the row shows under
 *  All only. */
export function cardTypeOfFile(file: string, prompts: PromptInfo[]): string | null | undefined {
  const card = prompts.find((p) => p.file === file);
  return card ? card.type : undefined;
}

/** My Work's rows under the type row (MyWork.tsx, an Azure DevOps Space). */
export function filterWorkItemsByType<T extends { type: string }>(
  items: T[],
  chip: string,
  configured: string[],
): T[] {
  if (chip === "All") return items;
  return items.filter((i) => typeChipShows(workItemCardType(i.type, configured), chip));
}

/** PR Comments' rows under the type row (PRCommentsList.tsx): each row is the
 *  review on one card, found in the card list by its file. */
export function filterReviewRowsByType<T extends { file: string }>(
  rows: T[],
  chip: string,
  prompts: PromptInfo[],
): T[] {
  if (chip === "All") return rows;
  return rows.filter((r) => typeChipShows(cardTypeOfFile(r.file, prompts), chip));
}

/** Whether a card carries this tag, compared ignoring case. */
export function hasTag(p: PlannedCard, tag: string): boolean {
  return (p.tags ?? []).some((t) => t.toLowerCase() === tag.toLowerCase());
}

export function filterPrompts(prompts: PromptInfo[], f: PromptFilter): PromptInfo[] {
  const byRepo = f.activeRepo ? prompts.filter((p) => matchesRepo(p, f.activeRepo!)) : prompts;
  const byStatus =
    f.status === "All" ? byRepo : byRepo.filter((p) => laneFor(p.status, f.tracker) === f.status);
  const bySprint =
    !f.sprint || f.sprint === "All" ? byStatus : byStatus.filter((p) => p.sprint === f.sprint);
  const byMilestone =
    !f.milestone || f.milestone === "All"
      ? bySprint
      : bySprint.filter((p) => (p.milestone ?? "") === f.milestone);
  const byTag =
    !f.tag || f.tag === "All" ? byMilestone : byMilestone.filter((p) => hasTag(p, f.tag!));
  const byType = !f.type || f.type === "All" ? byTag : byTag.filter((p) => matchesType(p, f.type!));
  const byLink =
    !f.link || f.link === "All"
      ? byType
      : byType.filter((p) => (f.link === "Linked" ? p.linked : !p.linked));
  return f.text ? byLink.filter((p) => matchesText(p, f.text)) : byLink;
}

/** One badge per type on the filter row, COUNTED FROM THE CARDS -- never from
 *  config, as the Project row's are too (matchesRepo). The
 *  configured types come first in config's order, then any type a card names
 *  that config does not (a team's old vocabulary), then UNTYPED when a card has
 *  no type. A configured type with no card is listed at 0, so the row is the
 *  same shape from one week to the next. An ACTIVE chip the cards no longer
 *  name (the last untyped card archived, a team's old type gone) stays on the
 *  row at 0, so the filter it holds can always be set back -- showLinkRow's
 *  rule, for the type row. */
export function typeRowOf(
  prompts: PromptInfo[],
  configured: string[],
  active = "All",
): Array<{ label: string; count: number }> {
  const counts = new Map<string, number>();
  let untyped = 0;
  for (const p of prompts) {
    if (p.type === null) untyped++;
    else counts.set(p.type, (counts.get(p.type) ?? 0) + 1);
  }
  const row = configured.map((label) => ({ label, count: counts.get(label) ?? 0 }));
  const extra = [...counts.keys()].filter((t) => !configured.includes(t)).sort();
  for (const label of extra) row.push({ label, count: counts.get(label)! });
  if (untyped > 0) row.push({ label: UNTYPED, count: untyped });
  if (active !== "All" && !row.some((t) => t.label === active))
    row.push({ label: active, count: 0 });
  return row;
}

/** Whether the drawer draws the type row: while there are cards to count, and
 *  -- the way out -- while a type is ACTIVE, even with no card left. The chip
 *  reaches My Work and PR Comments as well, so a row that vanished under an
 *  active chip would leave those panels filtered with no control to clear it. */
export function showTypeRow(cardCount: number, active: string): boolean {
  return cardCount > 0 || active !== "All";
}

/** The linkedness row's counts, COUNTED FROM THE CARDS like the type row. */
export function linkRowOf(prompts: PromptInfo[]): { linked: number; custom: number } {
  const linked = prompts.filter((p) => p.linked).length;
  return { linked, custom: prompts.length - linked };
}

/** Whether the drawer draws the linkedness row. Only a MIXED Space asks the
 *  question. Where every card is custom (a local Space, or a tracker Space
 *  nobody has picked work up in yet) or every card is linked, the row would be
 *  one badge equal to All and one at 0 -- a control whose only power is to
 *  hide everything. One exception keeps the way out: while a linkedness
 *  filter is ACTIVE the row stays, so a Space that stopped being mixed under
 *  it (its last custom card archived) can still be set back to All. */
export function showLinkRow(prompts: PromptInfo[], active: string): boolean {
  if (active !== "All") return true;
  const { linked, custom } = linkRowOf(prompts);
  return linked > 0 && custom > 0;
}

/** What a card is planned or tagged by: the three the Board's bar offers as Sprint,
 *  Release and Tag (focusFilterAxes.ts boardPlanAxes), and what a value in the address
 *  is checked against (shell/cardFilters.ts). */
export type PlannedCard = Partial<Pick<PromptInfo, "sprint" | "milestone" | "tags">>;

/** The sprints these cards name, for a filter's options. "--" and "(not linked)"
 *  are what a card with no sprint reads as, and are not sprints. */
export function sprintsOf(prompts: readonly PlannedCard[]): string[] {
  const names = new Set<string>();
  for (const p of prompts) {
    if (p.sprint && p.sprint !== "--" && !p.sprint.startsWith("(")) names.add(p.sprint);
  }
  return [...names].sort();
}

/** The milestones these cards name, whole, for the board's filter -- the card
 *  model's `milestone`: its own line, else an old card's sprint line (one rule,
 *  agent/core/parsers.py card_milestone). "" is no milestone, and not an option. */
export function milestonesOf(prompts: readonly PlannedCard[]): string[] {
  const names = new Set<string>();
  for (const p of prompts) if (p.milestone) names.add(p.milestone);
  return sortMilestoneTitles([...names]);
}

/** The tags these cards carry, for the board's filter: one option per tag, the
 *  first spelling met kept when two cards spell it in different cases. */
export function tagsOf(prompts: readonly PlannedCard[]): string[] {
  const seen = new Map<string, string>();
  for (const p of prompts)
    for (const t of p.tags ?? []) if (!seen.has(t.toLowerCase())) seen.set(t.toLowerCase(), t);
  return [...seen.values()].sort((a, b) => a.localeCompare(b));
}
