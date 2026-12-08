import { useId } from "react";
import type { ReactNode } from "react";
import {
  Body1,
  Button,
  Caption1,
  Dialog,
  DialogActions,
  DialogBody,
  DialogContent,
  DialogSurface,
  DialogTitle,
  Spinner,
  tokens,
} from "@fluentui/react-components";
import { DialogDismiss } from "./DialogDismiss";
import { dropCardAction } from "./cardActionOutcome";

/** The one question every confirm asks. */
const CONFIRM_TITLE = "Are you sure?";

export interface ConfirmDialogProps {
  open: boolean;
  /** The act as a question naming the thing: `Archive card "<title>"?` -- with one
   *  sentence after it only when the act reaches outside the thing named, or
   *  cannot be undone and that is not obvious. */
  what: ReactNode;
  onConfirm: () => void;
  onCancel: () => void;
  /** The act's own verb, repeating the question's: "Archive", "Delete",
   *  "Close". Required, with no default: a confirm without its verb does not
   *  compile, and no confirm says Submit, OK, Yes or Confirm. */
  confirmLabel: string;
  /** The act button's accessible name, where the verb alone would share a name
   *  with another control in the dialog -- the dismiss top right is "Close", so a
   *  close names its thing: "Close meeting", "Close issue". It starts with the
   *  visible verb, so what is read and what is seen agree. Default: the verb. */
  confirmName?: string;
  /** The act is running: its button spins and neither button can be pressed. */
  busy?: boolean;
  /** The act's button cannot be pressed yet -- or at all, after a refused
   *  preview -- while Cancel still can. Unlike `busy`, nothing spins. */
  confirmDisabled?: boolean;
  /** A stated refusal, in the verb's own words -- shown under the act. */
  message?: ReactNode;
}

/**
 * "Are you sure?" -- the one step between a person and an act they may regret.
 *
 * Every confirm reads the same way: the title "Are you sure?", the act as a
 * question naming the thing (`Delete review "2026 Q3"?`), then Cancel
 * (secondary) and the act's own verb (primary) -- the button repeats the
 * question's verb, so a person knows what it does before pressing it. The
 * house dismiss sits top right. Nothing runs until the verb is pressed; Cancel,
 * the dismiss, Escape and the scrim all leave everything as it was. The act
 * itself stays with the caller -- this only asks -- and so does the result line
 * afterwards, which says what happened in the question's words
 * (`Deleted review "2026 Q3".`).
 *
 * The title is not a prop: every confirm asks the same question. A caller
 * that runs the verb and can be REFUSED passes `busy` while it runs and
 * `message` with the verb's own sentence; the dialog stays open showing it, as
 * a refusal should.
 */
export function ConfirmDialog({
  open,
  what,
  onConfirm,
  onCancel,
  confirmLabel,
  confirmName,
  busy = false,
  confirmDisabled = false,
  message,
}: ConfirmDialogProps) {
  // The dialog's name is the one question; its description is the act asked
  // about, so a screen reader announces both.
  const whatId = useId();
  // A cancel leaves everything as it was: an act a card's menu began is not
  // waiting any more, so nothing later is said in its name.
  const cancel = () => {
    dropCardAction();
    onCancel();
  };
  return (
    <Dialog
      open={open}
      onOpenChange={(_e, d) => {
        if (!d.open) cancel();
      }}
    >
      <DialogSurface style={{ maxWidth: "400px" }} aria-describedby={whatId}>
        <DialogBody>
          <DialogTitle action={<DialogDismiss />}>{CONFIRM_TITLE}</DialogTitle>
          <DialogContent>
            <Body1 id={whatId}>{what}</Body1>
            {message ? (
              <Caption1
                role="alert"
                style={{
                  display: "block",
                  marginTop: tokens.spacingVerticalS,
                  color: tokens.colorPaletteRedForeground1,
                  whiteSpace: "pre-wrap",
                }}
              >
                {message}
              </Caption1>
            ) : null}
          </DialogContent>
          <DialogActions>
            <Button appearance="secondary" onClick={cancel} disabled={busy}>
              Cancel
            </Button>
            <Button
              appearance="primary"
              aria-label={busy ? undefined : confirmName}
              onClick={onConfirm}
              disabled={busy || confirmDisabled}
            >
              {busy ? <Spinner size="tiny" aria-label="Working..." /> : confirmLabel}
            </Button>
          </DialogActions>
        </DialogBody>
      </DialogSurface>
    </Dialog>
  );
}
