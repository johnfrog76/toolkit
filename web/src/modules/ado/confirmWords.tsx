import { RE } from "../../shell/consts";
import type { PromptInfo } from "./api.ado";
import { commandResultMessage } from "./cliBridge";
import type { DoneOutcome } from "./DoneConfirm";

// What the archive confirm says, once. Active Cards' Archive, a card's Land and
// the board's drop on Done all archive a card, and all ask the one question --
// "Are you sure?", then `Archive card "<title>"?`, Cancel and Archive -- and the
// result line answers in the same words: `Archived "<title>".`, then what became
// of the card's item.

/** `what` for the shared ConfirmDialog when a card is archived -- the list's
 *  Archive, a card's Land, the board's drop on Done. Whether a pull request
 *  merged is asked after Archive is pressed, not before. */
export function archiveWhat(name: string): string {
  return `Archive card "${name}"?`;
}

/** The result line once a card is archived, in the question's words, then what
 *  became of its item (itemOutcome) where it has one. */
export function archivedSentence(name: string, item: string | null): string {
  return `Archived "${name}".${item ? ` ${item}` : ""}`;
}

/** What a card's Archive came to, as a result line: the sentence above, or the
 *  verb's own refusal. */
export function archiveResult(done: Pick<DoneOutcome, "name" | "result" | "item" | "silent">): {
  tone: "success" | "error";
  text: string;
  silent?: boolean;
} {
  const silent = done.silent ? { silent: true } : {};
  return done.result.status === "success"
    ? { tone: "success", text: archivedSentence(done.name, done.item), ...silent }
    : {
        tone: "error",
        text: commandResultMessage(done.result, `"${done.name}" was not archived`),
        ...silent,
      };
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
