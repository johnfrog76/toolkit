import type { ReactNode } from "react";
import { RE } from "../../shell/consts";
import type { PromptInfo } from "./api.ado";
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

type LinkedCard = Pick<PromptInfo, "linked" | "id" | "ado_url"> & { tracker?: string };

/** The tracker's own word for a card's item: "issue" on GitHub, "work item" otherwise. */
export function itemWord(tracker?: string): string {
  return tracker === "github" ? "issue" : "work item";
}

/** The item's number: the link's, by the rule Land reads (Azure DevOps `/edit/<n>`, else a
 *  trailing `/<n>`, which is GitHub's `/issues/<n>`) -- a card made offline and published
 *  keeps its short id and gains a link. Else the card's id, only when that id is a work item
 *  number. A short id is never a number. */
export function itemNumber(card: Pick<PromptInfo, "id" | "ado_url">): string | null {
  const url = card.ado_url ?? "";
  const m = /\/edit\/(\d+)/.exec(url) ?? /\/(\d+)\/?$/.exec(url);
  if (m) return m[1];
  if (card.id && RE.cardId.test(card.id) && Number.isInteger(Number(card.id))) return card.id;
  return null;
}

/** What a linked card's tracker item is called in a sentence: "Issue" and its number on GitHub,
 *  "Work item" and its number otherwise, the bare word when no number can be found. A card with
 *  no item (not linked) has none. */
export function linkedItemName(card: LinkedCard): string | null {
  if (!card.linked) return null;
  const word = itemWord(card.tracker);
  const label = word.charAt(0).toUpperCase() + word.slice(1);
  const n = itemNumber(card);
  return n ? `${label} #${n}` : label;
}

/** The sentence an Archive says when the card's item stays open. */
export function staysOpenSentence(name: string, tracker?: string): string {
  return `${name} stays open on ${trackerName(tracker) || "the tracker"}.`;
}
