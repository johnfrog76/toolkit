import type { ReactNode } from "react";
import { trackerName } from "./TrackerBadge";

// What the archive confirm says, once. The list's row and the board's card
// both archive a card, and each wrote its own question -- "Archive Prompt /
// Are you sure? Archive card X" on one, "Archive this card? X moves to the
// archive..." on the other. One act, one sentence: the act named, then
// what follows it.

/** `what` for the shared ConfirmDialog when a card is archived. */
export function archiveWhat(name: string, staysOpen?: string): ReactNode {
  return (
    <>
      Archive card <strong>{name}</strong>. It moves to the archive, stamped closed today -- a card
      travels one way.
      {staysOpen ? <> {staysOpen}</> : null}
    </>
  );
}

/** What a linked card's tracker item is called in a sentence: "Issue" on GitHub,
 *  "Work item" otherwise, with its number when the card has one. A card with no
 *  item (not linked) has none. */
export function linkedItemName(card: {
  linked: boolean;
  id: string | null;
  tracker?: string;
}): string | null {
  if (!card.linked) return null;
  const word = card.tracker === "github" ? "Issue" : "Work item";
  return card.id ? `${word} #${card.id}` : word;
}

/** The sentence an Archive says when the card's item stays open. */
export function staysOpenSentence(name: string, tracker?: string): string {
  return `${name} stays open on ${trackerName(tracker) || "the tracker"}.`;
}
