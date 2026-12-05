import type { PromptInfo } from "./api.ado";
import { RE, STATUS } from "../../shell/consts";

/**
 * Which tracker row already has a card: the Issues tab and My Work ask this of
 * the card list the app already holds (`GET /api/status`, the cached read Active
 * Cards uses), so a row can say "card" and open it rather than offer to make one.
 *
 * The match is BY ID. A card's id is the agent's `id` field, which it reads out of
 * the card's FILENAME with the one card-id rule (consts.json `regex.cardId`), so a
 * title, a substring or a number inside the slug never matches: card 1410 is not
 * row 141, and card 141 is not row 1410. An id this half would not read as a card
 * id is left out rather than guessed at.
 *
 * On a GitHub Space the id is not enough: one Space may read several repos
 * (`tracker_repos`, agent/core/config.py), and owner/a#12 and owner/b#12 are two
 * issues. So a GitHub row also wants the card's issue URL (its `ado_url`, the
 * card's own link) to name the row's owner/repo. A GitHub card with no issue URL
 * matches nothing: NewPrompt always writes the URL, so only a hand-written card
 * misses the chip, and its row's "Make a card" still returns it. Azure DevOps
 * matches by id alone, as before.
 *
 * Which cards count: the ones `/api/status` serves, which are the Space's
 * `current/` (in play) and `backlog/` (planned, served with status Backlog by its
 * folder) -- a card the Space has not archived. A planned card is still the
 * item's record, and on a GitHub Space it is where a new card lands. An archived
 * card is not served, and a Done status is refused here as well. Where two cards
 * share an id, the one in `current/` wins over a backlog duplicate.
 * `fixtures/card-for-item.json` is the table.
 */
export type CardsById = ReadonlyMap<string, readonly PromptInfo[]>;

/** The Space's open cards, keyed by id: each id's cards in play first, then planned. */
export function cardsById(prompts: readonly PromptInfo[] | undefined): CardsById {
  const out = new Map<string, PromptInfo[]>();
  for (const p of prompts ?? []) {
    if (!p.id || !RE.cardId.test(p.id) || p.status === STATUS.done) continue;
    const list = out.get(p.id) ?? [];
    list.push(p);
    out.set(p.id, list);
  }
  for (const list of out.values()) {
    // Stable: within each folder, /api/status's own order.
    list.sort((a, b) => Number(a.status === STATUS.backlog) - Number(b.status === STATUS.backlog));
  }
  return out;
}

// A GitHub issue URL's owner/repo, the shape the agent reads a card's link with
// (agent/ado/status.py, _GH_ISSUE_URL).
const GH_ISSUE = /github\.com\/([^/\s]+)\/([^/\s]+)\/issues\/[0-9]+/i;

/** `owner/repo`, lowercased, from a GitHub issue URL; null for anything else. */
export function githubIssueRepo(url: string | null | undefined): string | null {
  const m = GH_ISSUE.exec(url ?? "");
  return m ? `${m[1]}/${m[2]}`.toLowerCase() : null;
}

/** Where a GitHub row's item lives, for the match; leave it out on Azure DevOps. */
export interface GithubScope {
  /** The item's own issue URL. */
  url: string;
}

/** The card a tracker row's item already has, or undefined. */
export function cardForItem(
  cards: CardsById,
  itemId: number | string,
  github?: GithubScope,
): PromptInfo | undefined {
  const list = cards.get(String(itemId)) ?? [];
  if (!github) return list[0];
  const repo = githubIssueRepo(github.url);
  return list.find((c) => {
    const own = githubIssueRepo(c.ado_url);
    return own !== null && own === repo;
  });
}
