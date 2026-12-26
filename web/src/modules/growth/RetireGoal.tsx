/**
 * Archive a growth item from the browser (a goal's Archive, on its row and its
 * page -- it said Retire before the row vocabulary): `NewGrowth -Close <file>` through the
 * bridge, behind a confirm because it moves a file. The module closes its own
 * data -- Archive is org-scoped and cannot see growth/ -- and the CLI verb is
 * the one implementation; this dialog only asks.
 * The asking is the house's one
 * confirm, `shared/ConfirmDialog`: "Are you sure?", `Archive goal "<title>"?` --
 * the item named by its own kind -- Cancel and Archive. The caller says what
 * happened, with the sentence `onRetired` hands it.
 */
import { useState } from "react";
import { ConfirmDialog } from "../../shared/ConfirmDialog";
import { noticeFor, unreachableNotice } from "../../shared/refusal";
import type { ConfirmNotice } from "../../shared/refusal";
import { buildGrowthCloseParams, commandResultMessage } from "../ado/cliBridge";
import { useRunNewGrowthMutation } from "./api.growth";

interface Props {
  filename: string;
  title: string;
  /** "goal" | "training" | "presentation": the word the question names it by. */
  type: string;
  open: boolean;
  onOpenChange: (open: boolean) => void;
  /** Archived: the result line, in the question's words. */
  onRetired?: (said: string) => void;
}

export function RetireGoalDialog({ filename, title, type, open, onOpenChange, onRetired }: Props) {
  const [message, setMessage] = useState<ConfirmNotice | null>(null);
  const [run, { isLoading }] = useRunNewGrowthMutation();

  const confirm = async () => {
    setMessage(null);
    try {
      const result = await run({ params: buildGrowthCloseParams({ file: filename }) }).unwrap();
      if (result.status === "success") {
        onOpenChange(false);
        onRetired?.(`Archived ${type} "${title}".`);
        return;
      }
      // A refusal is the dialog's message, in the verb's own words.
      setMessage(noticeFor(result, commandResultMessage(result, "Archived.")));
    } catch {
      setMessage(unreachableNotice("Could not reach the agent. Nothing was moved."));
    }
  };

  return (
    <ConfirmDialog
      open={open}
      what={`Archive ${type} "${title}"?`}
      confirmLabel="Archive"
      busy={isLoading}
      message={message}
      onCancel={() => {
        setMessage(null);
        onOpenChange(false);
      }}
      onConfirm={confirm}
    />
  );
}
