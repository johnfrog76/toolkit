/**
 * Complete a goal from the browser: `NewGrowth -Complete <file>` through the
 * bridge, behind the house's one confirm, `shared/ConfirmDialog`. The verb
 * writes the goal's Outcome Status line as `Achieved` and nothing else, so the
 * derived status reads complete exactly as it does when a person writes the
 * line by hand. The CLI verb is the one writer; this dialog only asks:
 * "Are you sure?", `Complete goal "<title>"?`, Cancel and Complete. The caller
 * says what happened, with the sentence `onCompleted` hands it.
 */
import { useState } from "react";
import { ConfirmDialog } from "../../shared/ConfirmDialog";
import { noticeFor, unreachableNotice } from "../../shared/refusal";
import type { ConfirmNotice } from "../../shared/refusal";
import { buildGrowthCompleteParams, commandResultMessage } from "../ado/cliBridge";
import { useRunNewGrowthMutation } from "./api.growth";

interface Props {
  filename: string;
  title: string;
  open: boolean;
  onOpenChange: (open: boolean) => void;
  /** Completed: the result line, in the question's words. */
  onCompleted?: (said: string) => void;
}

export function CompleteGoalDialog({ filename, title, open, onOpenChange, onCompleted }: Props) {
  const [message, setMessage] = useState<ConfirmNotice | null>(null);
  const [run, { isLoading }] = useRunNewGrowthMutation();

  const confirm = async () => {
    setMessage(null);
    try {
      const result = await run({ params: buildGrowthCompleteParams({ file: filename }) }).unwrap();
      if (result.status === "success") {
        onOpenChange(false);
        onCompleted?.(`Completed goal "${title}".`);
        return;
      }
      // A refusal is the dialog's message, in the verb's own words.
      setMessage(noticeFor(result, commandResultMessage(result, "Completed.")));
    } catch {
      setMessage(unreachableNotice("Could not reach the agent. Nothing was written."));
    }
  };

  return (
    <ConfirmDialog
      open={open}
      what={`Complete goal "${title}"?`}
      confirmLabel="Complete"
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
