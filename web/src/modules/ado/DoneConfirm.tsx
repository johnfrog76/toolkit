/**
 * A card dropped on Done: one question, and the right verb behind its one answer.
 *
 * The dialog asks the same thing of every card -- "Are you sure? Archive card
 * "<title>"?", Cancel or Archive -- and decides nothing before the answer. On
 * Archive, a card with a pull request asks the tracker whether it merged, through
 * the CLI's own `Land -WhatIf` (the bridge, nothing written). Merged, the card is
 * landed: the merge recorded on the card, its issue or work item closed with a
 * comment, the card archived -- which is what finishing merged work means. Not
 * merged, no pull request, or a tracker that did not answer, the card is only
 * archived, and keeps its `PR URL:` line, so `Land` can run later.
 *
 * Nothing about the close is silent: the board's result line says what became of
 * the item ("Work item #<n> closed." or "... stays open.").
 *
 * The mutations live here, drawn only while a drop waits for its answer, so a
 * board that is never dropped on never touches them.
 */
import { useState } from "react";
import { ConfirmDialog } from "../../shared/ConfirmDialog";
import { useArchivePromptMutation, useLandCardMutation, usePreviewLandMutation } from "./api.ado";
import type { CommandResponse, PromptInfo } from "./api.ado";
import { archiveResult, archiveWhat, itemOutcome } from "./confirmWords";
import { settleCardAction } from "../../shared/cardActionOutcome";

export interface DoneOutcome {
  file: string;
  /** The card's title, as the question named it: the result answers in the same words. */
  name: string;
  result: CommandResponse;
  /** What became of the card's item, said after the result; null for a card with none. */
  item: string | null;
  /** The act came from a card's menu and was already said (shared/cardActionOutcome):
   *  the result line is shown silent. */
  silent?: boolean;
}

const UNREACHABLE: CommandResponse = {
  command: "Archive",
  status: "error",
  exit_code: -1,
  output: null,
  error: "Could not reach the agent. Nothing was archived.",
  duration: 0,
};

export function DoneConfirm({
  card,
  onCancel,
  onDone,
}: {
  card: PromptInfo;
  onCancel: () => void;
  onDone: (outcome: DoneOutcome) => void;
}) {
  const [archive] = useArchivePromptMutation();
  const [land] = useLandCardMutation();
  const [preview] = usePreviewLandMutation();
  const [busy, setBusy] = useState(false);

  /** Did the pull request merge? Only a merged answer says yes; a refusal, or no
   *  answer at all, is a no -- the card is then archived and Land can run later. */
  const merged = async (): Promise<boolean> => {
    if (!card.pr_url) return false;
    try {
      return (await preview({ file: card.file }).unwrap()).status === "success";
    } catch {
      return false;
    }
  };

  const name = card.name || card.title || card.file;

  /** Say the act once, if it came from a card's menu; the result line is then silent. */
  const said = (done: Pick<DoneOutcome, "name" | "result" | "item">): boolean => {
    const ok = done.result.status === "success";
    return settleCardAction(ok, ok ? null : archiveResult(done).text);
  };

  const confirm = async () => {
    setBusy(true);
    try {
      const landing = await merged();
      const result = landing
        ? await land({ file: card.file }).unwrap()
        : await archive({ file: card.file }).unwrap();
      const item = result.status === "success" ? itemOutcome(card, landing) : null;
      onDone({ file: card.file, name, result, item, silent: said({ name, result, item }) });
    } catch {
      const failed = { name, result: UNREACHABLE, item: null };
      onDone({ file: card.file, ...failed, silent: said(failed) });
    }
  };

  return (
    <ConfirmDialog
      open
      what={archiveWhat(name)}
      confirmLabel="Archive"
      busy={busy}
      onCancel={onCancel}
      onConfirm={() => void confirm()}
    />
  );
}
