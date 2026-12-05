import type { PromptInfo } from "./api.ado";
import { RE, STATUS } from "../../shell/consts";

/**
 * Which tracker row already has a card: the Issues tab and My Work ask this of
 * the card list the app already holds (`GET /api/status`, the cached read Active
 * Cards uses), so a row can say "card" and open it rather than offer to make one.
 *
 * The match is BY ID and by nothing else. A card's id is the agent's `id` field,
 * which it reads out of the card's FILENAME with the one card-id rule (consts.json
 * `regex.cardId`, an optional type prefix such as `Task139-`), so a title, a
 * substring or a number inside the slug never matches: card 1410 is not row 141,
 * and card 141 is not row 1410. An id this half would not read as a card id is
 * left out rather than guessed at.
 *
 * Which cards count: the ones `/api/status` serves, which are the Space's
 * `current/` (in play) and `backlog/` (planned) -- a card the Space has not
 * archived. A planned card is still the item's record, and on a GitHub Space it
 * is where a new card lands. An archived card is not served, and a Done status is
 * refused here as well, so finished work offers a fresh card as `NewPrompt` would.
 * `fixtures/card-for-item.json` is the table.
 */
export type CardsById = ReadonlyMap<string, PromptInfo>;

/** The Space's open cards, keyed by id; the first card listed wins an id two share. */
export function cardsById(prompts: readonly PromptInfo[] | undefined): CardsById {
  const out = new Map<string, PromptInfo>();
  for (const p of prompts ?? []) {
    if (!p.id || !RE.cardId.test(p.id) || p.status === STATUS.done) continue;
    if (!out.has(p.id)) out.set(p.id, p);
  }
  return out;
}

/** The card a tracker row's item already has, or undefined. */
export function cardForItem(cards: CardsById, itemId: number | string): PromptInfo | undefined {
  return cards.get(String(itemId));
}
