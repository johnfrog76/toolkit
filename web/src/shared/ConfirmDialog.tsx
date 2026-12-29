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
import type { ConfirmNotice } from "./refusal";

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
   *  close names its thing: "Close issue". It starts with the
   *  visible verb, so what is read and what is seen agree. Default: the verb. */
  confirmName?: string;
  /** The act is running: its button spins and neither button can be pressed. */
  busy?: boolean;
  /** The act's button cannot be pressed yet -- or at all, after a refused
   *  preview -- while Cancel still can. Unlike `busy`, nothing spins. */
  confirmDisabled?: boolean;
  /** What came of the act when it did not happen, under the act. A string, or a
   *  notice that says whether the verb stated a refusal (drawn plainly, announced
   *  politely) or failed (drawn in the error colour, announced as an alert). A
   *  bare string is a failure. */
  message?: ReactNode | ConfirmNotice;
}

function isNotice(message: unknown): message is ConfirmNotice {
  return (
    typeof message === "object" &&
    message !== null &&
    "refused" in message &&
    "text" in message &&
    typeof (message as ConfirmNotice).text === "string"
  );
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
  const notice = isNotice(message) ? message : null;
  const stated = notice !== null && notice.refused;
  const failure = stated ? null : notice ? notice.text : message;
  return (
    <Dialog
      open={open}
      onOpenChange={(_e, d) => {
        if (!d.open) onCancel();
      }}
    >
      <DialogSurface style={{ maxWidth: "400px" }} aria-describedby={whatId}>
        <DialogBody>
          <DialogTitle action={<DialogDismiss />}>{CONFIRM_TITLE}</DialogTitle>
          <DialogContent>
            <Body1 id={whatId}>{what}</Body1>
            {/* The polite region is always in the tree, so a refusal put in it is announced. */}
            <Caption1
              role="status"
              style={{
                display: "block",
                marginTop: stated ? tokens.spacingVerticalM : 0,
                marginBottom: stated ? tokens.spacingVerticalS : 0,
                color: tokens.colorNeutralForeground2,
                whiteSpace: "pre-wrap",
              }}
            >
              {stated ? notice.text : null}
            </Caption1>
            {failure ? (
              <Caption1
                role="alert"
                style={{
                  display: "block",
                  marginTop: tokens.spacingVerticalM,
                  marginBottom: tokens.spacingVerticalS,
                  color: tokens.colorPaletteRedForeground1,
                  whiteSpace: "pre-wrap",
                }}
              >
                {failure}
              </Caption1>
            ) : null}
          </DialogContent>
          <DialogActions>
            <Button appearance="secondary" onClick={onCancel} disabled={busy}>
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
