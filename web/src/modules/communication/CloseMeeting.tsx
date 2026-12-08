/**
 * Close a meeting from the browser: `MeetingAgenda -Close`, through the bridge.
 *
 * It moves a file -- the record leaves `manager/current/` for `manager/archive/`
 * and gains its `**Closed:**` stamp -- so it is the one action on these pages
 * that sits behind a confirm. Everything else here is a save. The confirm is
 * the house's one, `shared/ConfirmDialog`: "Are you sure?", `Close meeting
 * "<title>"?`, Cancel and Close. The caller says what happened, with the
 * sentence `onClosed` hands it.
 *
 * Nothing in this component decides how a session closes. The verb does, in a
 * child pwsh; this asks, and shows what it said. A stated refusal (exit 2 --
 * a duplicate of the record already in archive/) comes back as `status: error`
 * with the sentence in `error`, and the dialog stays open showing it.
 */
import { useState } from "react";
import { Button } from "@fluentui/react-components";
import { ArchiveRegular } from "@fluentui/react-icons";
import { ConfirmDialog } from "../../shared/ConfirmDialog";
import { buildMeetingAgendaParams, commandResultMessage } from "../ado/cliBridge";
import { useRunMeetingAgendaMutation } from "./api.communication";
import { settleCardAction } from "../../shared/cardActionOutcome";

interface Props {
  filename: string;
  /** The record's date, as the agent serves it. */
  date: string;
  /** "" for the 1:1. */
  series?: string;
  /** What the meeting is called where it is shown: the question names it so. */
  title: string;
  /** After a successful close -- the list is already invalidated -- with the
   *  result line, in the question's words. */
  onClosed?: (said: string) => void;
}

interface DialogProps {
  filename: string;
  date: string;
  series?: string;
  title: string;
  /** Cancel, the dismiss, or a successful close. */
  onClose: () => void;
  /** `silent`: a list's menu began it and the one live region already said it
   *  (shared/cardActionOutcome). */
  onClosed?: (said: string, silent?: boolean) => void;
}

/** The confirm itself, mounted while it is asking: a list's menu opens it. */
export function CloseMeetingDialog({ date, series, title, onClose, onClosed }: DialogProps) {
  const [message, setMessage] = useState<string | null>(null);
  const [run, { isLoading }] = useRunMeetingAgendaMutation();

  const confirm = async () => {
    setMessage(null);
    try {
      const result = await run({
        params: buildMeetingAgendaParams({ date, series, action: "Close" }),
      }).unwrap();
      if (result.status === "success") {
        onClose();
        onClosed?.(`Closed meeting "${title}".`, settleCardAction(true));
        return;
      }
      // A refusal is the dialog's message, in the verb's own words.
      setMessage(commandResultMessage(result, "Closed."));
    } catch {
      setMessage("Could not reach the agent. Nothing was moved.");
    }
  };

  return (
    <ConfirmDialog
      open
      what={`Close meeting "${title}"?`}
      confirmLabel="Close"
      confirmName="Close meeting"
      busy={isLoading}
      message={message}
      onCancel={onClose}
      onConfirm={confirm}
    />
  );
}

export function CloseMeetingButton({ filename, date, series, title, onClosed }: Props) {
  const [open, setOpen] = useState(false);

  return (
    <>
      <Button
        icon={<ArchiveRegular />}
        size="small"
        appearance="secondary"
        title="Close this meeting"
        onClick={() => setOpen(true)}
      >
        Close
      </Button>
      {open && (
        <CloseMeetingDialog
          filename={filename}
          date={date}
          series={series}
          title={title}
          onClose={() => setOpen(false)}
          onClosed={onClosed}
        />
      )}
    </>
  );
}
