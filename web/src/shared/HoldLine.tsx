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
  // Undo: a full-size outlined button, 32 high, 13px words after a 14px icon.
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
    border: `${tokens.strokeWidthThin} solid ${tokens.colorNeutralStroke2}`,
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
  /** What the live region says after an undo. */
  undone: (item: T) => string;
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
}

/** The pill's words, for the eye: the newest held, its countdown, how many more. */
export function holdLineText<T extends HeldSend>(
  holds: Pick<HeldSends<T>, "held" | "now">,
): string {
  const parts = holdLineParts(holds);
  return parts ? `${parts.label} · ${parts.countdown}${parts.tail}` : "";
}

/** The pill's words in their three parts: what is held, its countdown, how many more. */
export function holdLineParts<T extends HeldSend>(
  holds: Pick<HeldSends<T>, "held" | "now">,
): { label: string; countdown: string; tail: string } | null {
  const newest = holds.held[holds.held.length - 1];
  if (!newest) return null;
  const more = holds.held.length - 1;
  return {
    label: newest.item.label,
    countdown: `sends in ${secondsLeft(newest.until, holds.now)}s`,
    tail: more > 0 ? ` · ${more} more held` : "",
  };
}

/** What the live region says for the last event. */
export function holdAnnouncement<T extends HeldSend>(
  event: HoldEvent<T> | null,
  spoken: (item: T) => string,
  undone: (item: T) => string,
  keySpoken: string,
  refused: (item: T, reason: string) => string,
  late: (item: T) => string,
): string {
  if (!event) return "";
  switch (event.kind) {
    case "held":
      return `${spoken(event.item)}, sends in ${HOLD_MS / 1000} seconds. Undo with ${keySpoken}.`;
    case "sent":
      return "Sent.";
    case "undone":
      return undone(event.item);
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
  after,
}: HoldLineProps<T>) {
  const styles = useStyles();
  const keys = undoKeys();

  // A refusal holds the pill until it is dismissed or something new happens.
  const [dismissed, setDismissed] = useState<number | null>(null);
  const refusal =
    holds.event?.kind === "refused" && holds.event.seq !== dismissed ? holds.event : null;
  const refusedText = refusal ? refused(refusal.item, refusal.reason) : "";

  const text = holdLineText(holds);
  const parts = holdLineParts(holds);
  const undoRef = useRef<HTMLButtonElement | null>(null);
  const said = holdAnnouncement(holds.event, spoken, undone, keys.spoken, refused, late);
  // The same words twice in a row are announced twice: the region's text must change.
  const announcement = said && holds.event && holds.event.seq % 2 ? `${said}\u00a0` : said;

  const newest = holds.held[holds.held.length - 1]?.item;
  const gone = holds.lastSent?.item;
  const tip = !newest && gone ? goneTip(gone) : undoTip;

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
      <span className={styles.srOnly} role="status" aria-live="polite">
        {announcement}
      </span>
      <span className={styles.actions}>
        <Tooltip content={tip} relationship="description">
          <Button
            ref={undoRef}
            className={styles.undo}
            appearance="secondary"
            icon={{ children: <ArrowUndoRegular />, className: styles.undoIcon }}
            aria-keyshortcuts={keys.aria}
            disabledFocusable={!newest}
            onClick={onUndo}
          >
            Undo
          </Button>
        </Tooltip>
        {after}
      </span>
    </span>
  );
}
