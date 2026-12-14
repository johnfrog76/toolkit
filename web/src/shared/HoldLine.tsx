import { useRef, useState } from "react";
import type { ReactNode } from "react";
import {
  Button,
  Caption1,
  Tooltip,
  makeStyles,
  mergeClasses,
  tokens,
} from "@fluentui/react-components";
import { ArrowUndoRegular, DismissRegular, ErrorCircleRegular } from "@fluentui/react-icons";
import { roleTokens } from "../shell/themeRoles";
import { HOLD_MS, secondsLeft } from "./useHeldSends";
import type { HeldSend, HeldSends, HoldEvent } from "./useHeldSends";

// The pending pill a held write is said on, and its Undo (useHeldSends owns the
// hold). The pill is information, not an alarm: one quiet caption in a small
// rounded box, the newest held item and its countdown, then how many more are
// held, drawn only while something is held. It is for the eye only; a screen
// reader hears the hold from a polite live region of its own -- when it starts
// ("..., sends in 5 seconds. Undo with Command Z.") and when it ends ("Sent." or
// the page's own words for an undo) -- never every second. A refused send turns
// the pill to the error form -- its icon and the stated sentence in the danger
// colour, a write that did not happen being where the error tone belongs --
// until Dismiss or the next event, and the live region says it once; Dismiss
// hands the focus to Undo, or to the page's own place for it when Undo has
// nothing to take back. An undo a moment too late is said in the live region
// in the page's words ("Too late: ..."). Undo is
// always drawn: enabled while something is held, disabled (still focusable, so
// its tooltip says why) when nothing is. What an item is called -- its label,
// the spoken, refused and tooltip words -- is the page's, so the pill knows no
// page's nouns.
//
// Two forms. The header form (the default, Triage's) is the pill with Undo after
// it, an outlined 32-high button with its icon and the undo key. The strip form
// (`variant="strip"`, the Backlog's) is one full-width rounded strip with Undo
// inside its round end, a 26-high pill of its own, and no undo key; it keeps its
// last words after the hold ends -- saving, saved, undone, too late -- until the
// next event, so the line can say what happened rather than go blank.

/** Is this a Mac, where the undo key is Command rather than Control? */
export function isMacPlatform(): boolean {
  if (typeof navigator === "undefined") return false;
  const nav = navigator as Navigator & { userAgentData?: { platform?: string } };
  const platform = nav.userAgentData?.platform || nav.platform || nav.userAgent || "";
  return /mac|iphone|ipad/i.test(platform);
}

/** The undo key, as a cap draws it, as a sentence says it, and as aria-keyshortcuts names it. */
export function undoKeys(mac: boolean = isMacPlatform()): {
  cap: string;
  spoken: string;
  aria: string;
} {
  return mac
    ? { cap: "⌘Z", spoken: "Command Z", aria: "Meta+Z" }
    : { cap: "Ctrl+Z", spoken: "Ctrl Z", aria: "Control+Z" };
}

const useStyles = makeStyles({
  // The pill, then Undo and what the page puts after it, which never part: when the
  // row is too narrow the pill takes its own row above them, right-aligned.
  root: {
    display: "flex",
    alignItems: "center",
    justifyContent: "flex-end",
    flexWrap: "wrap",
    gap: "10px",
    minWidth: 0,
  },
  actions: {
    display: "inline-flex",
    alignItems: "center",
    gap: "10px",
    flexShrink: 0,
  },
  // Undo: an outlined button on no fill, 32 high, 13px words after a 14px icon.
  undo: {
    minWidth: "auto",
    height: "32px",
    paddingBlock: 0,
    paddingInline: "12px",
    columnGap: "6px",
    borderRadius: tokens.borderRadiusLarge,
    fontSize: "13px",
    fontWeight: tokens.fontWeightRegular,
  },
  undoIcon: { width: "14px", height: "14px", fontSize: "14px", marginRight: 0 },
  // The pending pill: drawn only while something is held, or a send was refused.
  pill: {
    display: "inline-flex",
    alignItems: "center",
    gap: tokens.spacingHorizontalXS,
    minWidth: 0,
    maxWidth: "30rem",
    boxSizing: "border-box",
    padding: "4px 10px",
    backgroundColor: roleTokens.holdSurface,
    border: `${tokens.strokeWidthThin} solid ${roleTokens.paperLine}`,
    borderRadius: tokens.borderRadiusCircular,
    "@media (max-width: 1024px)": { maxWidth: "18rem" },
  },
  line: {
    color: tokens.colorNeutralForeground1,
    fontVariantNumeric: "tabular-nums",
    whiteSpace: "nowrap",
    overflow: "hidden",
    textOverflow: "ellipsis",
    minWidth: 0,
  },
  // The countdown, the one coloured thing on the pill.
  countdown: { color: roleTokens.holdCountdown, fontWeight: tokens.fontWeightSemibold },
  refusedIcon: {
    fontSize: "16px",
    flexShrink: 0,
    color: tokens.colorStatusDangerForeground1,
  },
  refusedText: {
    color: tokens.colorStatusDangerForeground1,
    // At tablet width the refusal is read in full: it wraps rather than cutting off.
    "@media (max-width: 1024px)": { whiteSpace: "normal", overflow: "visible" },
  },
  // At tablet width a refused pill takes its own row of the header, under Undo and Refresh.
  refusedPill: {
    "@media (max-width: 1024px)": {
      order: 1,
      flexBasis: "100%",
      maxWidth: "none",
      borderRadius: tokens.borderRadiusLarge,
    },
  },
  dismiss: { minWidth: "auto", height: "20px", padding: 0, flexShrink: 0 },
  // The strip: the whole width of its slot, 13px, the round end holding Undo concentric
  // (4px all round it, 14px before the words).
  strip: {
    display: "flex",
    alignItems: "center",
    gap: "6px",
    minWidth: 0,
    boxSizing: "border-box",
    padding: "4px 4px 4px 14px",
    fontSize: "13px",
    color: tokens.colorNeutralForeground1,
    backgroundColor: roleTokens.holdSurface,
    border: `${tokens.strokeWidthThin} solid ${roleTokens.paperLine}`,
    borderRadius: tokens.borderRadiusCircular,
  },
  stripText: {
    display: "inline-flex",
    alignItems: "center",
    gap: "6px",
    minWidth: 0,
    flexGrow: 1,
    fontSize: "13px",
    fontVariantNumeric: "tabular-nums",
    whiteSpace: "nowrap",
    overflow: "hidden",
    textOverflow: "ellipsis",
  },
  // Undo in the strip: a pill, 26 high, nested in the strip's round end.
  stripUndo: {
    minWidth: "auto",
    height: "26px",
    marginLeft: "auto",
    flexShrink: 0,
    paddingBlock: 0,
    paddingInline: "12px",
    borderRadius: tokens.borderRadiusCircular,
    fontSize: "13px",
    fontWeight: tokens.fontWeightRegular,
  },
  srOnly: {
    position: "absolute",
    width: "1px",
    height: "1px",
    margin: "-1px",
    padding: 0,
    overflow: "hidden",
    clipPath: "inset(50%)",
    whiteSpace: "nowrap",
  },
});

export interface HoldLineProps<T extends HeldSend> {
  holds: HeldSends<T>;
  /** Take the newest back: the page's, so it can move the focus after. */
  onUndo: () => void;
  /** What the live region says as a hold starts, before ", sends in 5 seconds." */
  spoken: (item: T) => string;
  /** What the live region says after an undo; `pending` is how many writes are still
   *  held or on their way, so the words can say an older one will still be sent. */
  undone: (item: T, pending: number) => string;
  /** Undo's tooltip, while something is held and before anything has been sent. */
  undoTip: string;
  /** Undo's tooltip once the newest item has been sent and nothing is held. */
  goneTip: (item: T) => string;
  /** The pill's words for a refused send: "#<n> not sent: <reason>". */
  refused: (item: T, reason: string) => string;
  /** What the live region says for an undo a moment too late: "Too late: ...". */
  late: (item: T) => string;
  /** Where the focus goes after Dismiss when Undo has nothing to take back. */
  focusAfterDismiss: () => void;
  /** What sits after Undo on its row, such as the page's Refresh. */
  after?: ReactNode;
  /** `header` (the default): the pill, then Undo with its key. `strip`: one rounded
   *  strip the width of its slot, Undo a pill inside its round end, and no undo key. */
  variant?: "header" | "strip";
  /** The countdown's words for the eye; "sends in 4s" when absent. */
  countdown?: (seconds: number) => string;
  /** The live region's words as a hold starts; "<spoken>, sends in 5 seconds. Undo with
   *  <key>." when absent (the strip leaves the key out: it has none). */
  heldSpoken?: (item: T, seconds: number) => string;
  /** The words once a send is done, heard and, in the strip, shown; "Sent." when absent. */
  sent?: (item: T) => string;
  /** The strip's words while a send is on its way; "<label> · Sending…" when absent. */
  saving?: (item: T) => string;
}

/** The strip's spoken countdown, where no page words were given: "sends in 5 seconds". */
const countdownSpoken = (seconds: number) => `sends in ${seconds} seconds`;

/** The header form's countdown: "sends in 4s". */
const sendsIn = (seconds: number) => `sends in ${seconds}s`;

/** The pill's words, for the eye: the newest held, its countdown, how many more. */
export function holdLineText<T extends HeldSend>(
  holds: Pick<HeldSends<T>, "held" | "now">,
  countdown: (seconds: number) => string = sendsIn,
): string {
  const parts = holdLineParts(holds, countdown);
  return parts ? `${parts.label} · ${parts.countdown}${parts.tail}` : "";
}

/** The pill's words in their three parts: what is held, its countdown, how many more. */
export function holdLineParts<T extends HeldSend>(
  holds: Pick<HeldSends<T>, "held" | "now">,
  countdown: (seconds: number) => string = sendsIn,
): { label: string; countdown: string; tail: string } | null {
  const newest = holds.held[holds.held.length - 1];
  if (!newest) return null;
  const more = holds.held.length - 1;
  return {
    label: newest.item.label,
    countdown: countdown(secondsLeft(newest.until, holds.now)),
    tail: more > 0 ? ` · ${more} more held` : "",
  };
}

/** What the live region says for the last event. */
export function holdAnnouncement<T extends HeldSend>(
  event: HoldEvent<T> | null,
  spoken: (item: T) => string,
  undone: (item: T, pending: number) => string,
  keySpoken: string,
  refused: (item: T, reason: string) => string,
  late: (item: T) => string,
  heldSpoken?: (item: T, seconds: number) => string,
  sent?: (item: T) => string,
): string {
  if (!event) return "";
  switch (event.kind) {
    case "held":
      return heldSpoken
        ? heldSpoken(event.item, HOLD_MS / 1000)
        : `${spoken(event.item)}, sends in ${HOLD_MS / 1000} seconds. Undo with ${keySpoken}.`;
    case "sent":
      return sent ? sent(event.item) : "Sent.";
    case "undone":
      return undone(event.item, event.pending);
    case "refused":
      return refused(event.item, event.reason);
    case "late":
      return late(event.item);
  }
}

export function HoldLine<T extends HeldSend>({
  holds,
  onUndo,
  spoken,
  undone,
  undoTip,
  goneTip,
  refused,
  late,
  focusAfterDismiss,
  after: afterSlot,
  variant = "header",
  countdown = sendsIn,
  heldSpoken,
  sent,
  saving,
}: HoldLineProps<T>) {
  const styles = useStyles();
  const keys = undoKeys();
  const strip = variant === "strip";
  // The strip has no undo key: what it speaks as a hold starts names none.
  const startSpoken =
    heldSpoken ??
    (strip
      ? (item: T, seconds: number) => `${spoken(item)}, ${countdownSpoken(seconds)}.`
      : undefined);

  // A refusal holds the pill until it is dismissed or something new happens.
  const [dismissed, setDismissed] = useState<number | null>(null);
  const refusal =
    holds.event?.kind === "refused" && holds.event.seq !== dismissed ? holds.event : null;
  const refusedText = refusal ? refused(refusal.item, refusal.reason) : "";

  const text = holdLineText(holds, countdown);
  const parts = holdLineParts(holds, countdown);
  const undoRef = useRef<HTMLButtonElement | null>(null);
  const said = holdAnnouncement(
    holds.event,
    spoken,
    undone,
    keys.spoken,
    refused,
    late,
    startSpoken,
    sent,
  );
  // The same words twice in a row are announced twice: the region's text must change.
  const announcement = said && holds.event && holds.event.seq % 2 ? `${said}\u00a0` : said;

  const newest = holds.held[holds.held.length - 1]?.item;
  const gone = holds.lastSent?.item;
  const tip = !newest && gone ? goneTip(gone) : undoTip;

  const live = (
    <span className={styles.srOnly} role="status" aria-live="polite">
      {announcement}
    </span>
  );

  if (strip) {
    const dismissRefusal = () => {
      if (!refusal) return;
      setDismissed(refusal.seq);
      if (newest) undoRef.current?.focus();
      else focusAfterDismiss();
    };
    const onItsWay = holds.sending[holds.sending.length - 1];
    const ev = holds.event;
    // What the strip says when nothing is held: the send on its way, else how the last ended.
    const after = onItsWay
      ? (saving ?? ((i: T) => `${i.label} · Sending…`))(onItsWay)
      : ev?.kind === "sent"
        ? (sent ?? (() => "Sent."))(ev.item)
        : ev?.kind === "undone"
          ? undone(ev.item, ev.pending)
          : ev?.kind === "late"
            ? late(ev.item)
            : "";
    // Nothing held, nothing said yet: no strip. The live region is drawn either way, first,
    // so it is the same element when the strip appears and its first words are heard; it is
    // positioned out of the flow, so it takes no room in a column of the page's.
    const shown = !!refusal || !!parts || !!after;
    return (
      <>
        {live}
        {shown ? (
          <div className={styles.strip} data-testid="hold-line" data-variant="strip">
            {refusal ? (
              <span className={styles.stripText} data-testid="hold-line-refused" aria-hidden="true">
                <ErrorCircleRegular className={styles.refusedIcon} />
                <span className={styles.refusedText} title={refusedText}>
                  {refusedText}
                </span>
              </span>
            ) : (
              <span className={styles.stripText} data-testid="hold-line-pill" aria-hidden="true">
                {parts ? (
                  <>
                    <span>{`${parts.label} ·`}</span>{" "}
                    <b className={styles.countdown} data-testid="hold-line-countdown">
                      {parts.countdown}
                    </b>
                    {parts.tail ? (
                      <>
                        {" "}
                        <span>{parts.tail.replace(/^ · /, "· ")}</span>
                      </>
                    ) : null}
                  </>
                ) : (
                  <span>{after}</span>
                )}
              </span>
            )}
            {refusal ? (
              <Button
                className={styles.dismiss}
                size="small"
                appearance="subtle"
                icon={<DismissRegular />}
                aria-label="Dismiss"
                onClick={dismissRefusal}
              />
            ) : null}
            <Tooltip content={tip} relationship="description">
              <Button
                ref={undoRef}
                className={styles.stripUndo}
                appearance="outline"
                disabledFocusable={!newest}
                onClick={onUndo}
              >
                Undo
              </Button>
            </Tooltip>
            {afterSlot}
          </div>
        ) : null}
      </>
    );
  }

  return (
    <span className={styles.root} data-testid="hold-line">
      {refusal ? (
        <span
          className={mergeClasses(styles.pill, styles.refusedPill)}
          data-testid="hold-line-refused"
        >
          <ErrorCircleRegular className={styles.refusedIcon} aria-hidden="true" />
          <Caption1
            className={mergeClasses(styles.line, styles.refusedText)}
            title={refusedText}
            aria-hidden="true"
          >
            {refusedText}
          </Caption1>
          <Button
            className={styles.dismiss}
            size="small"
            appearance="subtle"
            icon={<DismissRegular />}
            aria-label="Dismiss"
            onClick={() => {
              setDismissed(refusal.seq);
              // The Dismiss button is going: the focus goes to Undo, or where the page says.
              if (newest) undoRef.current?.focus();
              else focusAfterDismiss();
            }}
          />
        </span>
      ) : text ? (
        <span className={styles.pill} aria-hidden="true" data-testid="hold-line-pill">
          <Caption1 className={styles.line} title={text}>
            {parts && (
              <>
                {`${parts.label} · `}
                <span className={styles.countdown} data-testid="hold-line-countdown">
                  {parts.countdown}
                </span>
                {parts.tail}
              </>
            )}
          </Caption1>
        </span>
      ) : null}
      {live}
      <span className={styles.actions}>
        <Tooltip content={tip} relationship="description">
          <Button
            ref={undoRef}
            className={styles.undo}
            appearance="outline"
            icon={{ children: <ArrowUndoRegular />, className: styles.undoIcon }}
            aria-keyshortcuts={keys.aria}
            disabledFocusable={!newest}
            onClick={onUndo}
          >
            Undo
          </Button>
        </Tooltip>
        {afterSlot}
      </span>
    </span>
  );
}
