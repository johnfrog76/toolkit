import type { ReactNode } from "react";
import { RE } from "../../shell/consts";
import type { PromptInfo } from "./api.ado";

// What the archive confirm says, once. The list's row and the board's card
// both archive a card, and each wrote its own question -- "Archive Prompt /
// Are you sure? Archive card X" on one, "Archive this card? X moves to the
// archive..." on the other. One act, one sentence: the act named, then
// what follows it.

/** `what` for the shared ConfirmDialog when a card is archived. */
export function archiveWhat(name: string): ReactNode {
  return (
    <>
      Archive card <strong>{name}</strong>. It moves to the archive, stamped closed today -- a card
      travels one way.
    </>
  );
}

/** `what` for the board's drop on Done: the one question, whatever the card. Whether the
 *  pull request merged is asked after Archive is pressed, not before. */
export function doneWhat(name: string): string {
  return `Archive card "${name}"?`;
}

type LinkedCard = Pick<PromptInfo, "linked" | "id" | "ado_url"> & { tracker?: string };

/** The tracker's own word for a card's item: "issue" on GitHub, "work item" otherwise. */
function itemWord(tracker?: string): string {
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

/** What became of a card's item once the card was archived, said after the result:
 *  "Work item #<n> closed." when Land closed it, "Work item #<n> stays open." when the card
 *  was only archived. In the tracker's own word, "issue" on GitHub. A card with no item says
 *  nothing (null). */
export function itemOutcome(card: LinkedCard, closed: boolean): string | null {
  if (!card.linked) return null;
  const word = itemWord(card.tracker);
  const n = itemNumber(card);
  const item = n ? `${word.charAt(0).toUpperCase()}${word.slice(1)} #${n}` : `The ${word}`;
  return `${item} ${closed ? "closed" : "stays open"}.`;
}
