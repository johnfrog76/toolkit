import { useId, type KeyboardEvent, type ReactNode, type Ref } from "react";
import { Button, Tooltip, makeStyles, mergeClasses, tokens } from "@fluentui/react-components";
import { useDropTarget } from "../../shared/DropTarget";
import { roleTokens } from "../../shell/themeRoles";
import { TINT } from "./triageTint";
import type { PoolChoice, Target } from "./triageSeats";

// Triage's targets (the Theme vocabulary board's Triage): a seat of the org chart, the
// builder pool and its question, Skip, and Close and its line. Each is a real button and
// a drop target for the card (shared/DropTarget's behaviour), and reads as one at rest: a
// 1.5px dashed `zoneRest` outline on no fill. While the card is dragged every target that
// can take it is outlined in `zoneArmed`, and the one under it turns solid `zoneHot` on
// the hot fill, a seat's initials disc on the paper and a little larger, and the seat's
// hint added as a third line. Seats show their keys; Skip and Close say what they do and
// their key in words. What a press or a drop does is the page's.

/** The zones' corners, and their outline's width. */
const ZONE_RADIUS = "10px";
const ZONE_STROKE = "1.5px";
const REST_BORDER = `${ZONE_STROKE} dashed ${roleTokens.zoneRest}`;
const LIT_BORDER = `${ZONE_STROKE} dashed ${roleTokens.zoneArmed}`;
const OVER_BORDER = `${ZONE_STROKE} solid ${roleTokens.zoneHot}`;
const LOCKED_BORDER = `${ZONE_STROKE} dashed ${tokens.colorNeutralStrokeDisabled}`;

/** One look, held over Fluent's hover and pressed states: a zone changes only with a drag. */
const held = (look: Record<string, string>) => ({
  ...look,
  ":hover": look,
  ":hover:active": look,
  ":disabled": look,
});

const useStyles = makeStyles({
  // Every zone: Fluent's Button, with its own look taken off.
  zone: {
    boxSizing: "border-box",
    width: "100%",
    maxWidth: "none",
    minWidth: 0,
    borderRadius: ZONE_RADIUS,
    fontWeight: tokens.fontWeightRegular,
    transitionProperty: "background-color, border-color",
    transitionDuration: "120ms",
    ...held({
      border: REST_BORDER,
      backgroundColor: "transparent",
      color: tokens.colorNeutralForeground3,
    }),
  },
  // While the card is dragged, every target that can take it is outlined.
  lit: held({ border: LIT_BORDER, backgroundColor: "transparent" }),
  // Under the card: solid, on the hot fill.
  over: held({ border: OVER_BORDER, backgroundColor: TINT.hotFill }),
  // A stamp or a release is sending, or the seat cannot take a card: the disabled stroke.
  locked: {
    cursor: "not-allowed",
    ...held({ border: LOCKED_BORDER, backgroundColor: "transparent" }),
  },
  // A seat: the disc, its lines, its key.
  seat: {
    display: "flex",
    alignItems: "center",
    justifyContent: "flex-start",
    columnGap: "10px",
    minHeight: "56px",
    padding: "8px 10px",
    textAlign: "start",
  },
  face: {
    flex: "0 0 auto",
    boxSizing: "content-box",
    width: "40px",
    height: "40px",
    borderRadius: "50%",
    display: "inline-flex",
    alignItems: "center",
    justifyContent: "center",
    fontSize: tokens.fontSizeBase200,
    fontWeight: tokens.fontWeightBold,
    color: tokens.colorNeutralForeground1,
    backgroundColor: roleTokens.paperEdge,
    border: `${tokens.strokeWidthThin} solid ${roleTokens.paperLine}`,
    transitionProperty: "transform, background-color",
    transitionDuration: "120ms",
    "@media (prefers-reduced-motion: reduce)": { transitionDuration: "0.01ms" },
  },
  faceOver: {
    backgroundColor: roleTokens.paperFace,
    transform: "scale(1.08)",
    "@media (prefers-reduced-motion: reduce)": { transform: "none" },
  },
  // A seat that cannot take a card keeps its locked disc.
  faceLocked: {
    backgroundColor: tokens.colorNeutralBackground3,
    color: tokens.colorNeutralForegroundDisabled,
  },
  lines: {
    flex: "1 1 auto",
    minWidth: 0,
    display: "flex",
    flexDirection: "column",
    rowGap: "1px",
  },
  title: {
    fontSize: "13px",
    lineHeight: tokens.lineHeightBase200,
    fontWeight: tokens.fontWeightSemibold,
    color: tokens.colorNeutralForeground1,
    overflow: "hidden",
    whiteSpace: "nowrap",
    textOverflow: "ellipsis",
  },
  sub: {
    fontSize: tokens.fontSizeBase200,
    lineHeight: tokens.lineHeightBase200,
    color: tokens.colorNeutralForeground2,
    overflow: "hidden",
    whiteSpace: "nowrap",
    textOverflow: "ellipsis",
  },
  lockedLine: { color: tokens.colorNeutralForegroundDisabled },
  // The seat's hint, under the card: a third line that wraps to two lines at most,
  // with an ellipsis, so the box grows by two lines at most. The whole text is the
  // button's aria-description.
  hint: {
    marginTop: "3px",
    fontSize: tokens.fontSizeBase200,
    lineHeight: tokens.lineHeightBase200,
    color: TINT.hotHint,
    overflowWrap: "anywhere",
    display: "-webkit-box",
    WebkitBoxOrient: "vertical",
    WebkitLineClamp: 2,
    overflow: "hidden",
  },
  cap: {
    flexShrink: 0,
    padding: "0 5px",
    border: `${tokens.strokeWidthThin} solid ${tokens.colorNeutralStroke1}`,
    borderRadius: tokens.borderRadiusMedium,
    fontSize: "11px",
    lineHeight: tokens.lineHeightBase100,
    color: tokens.colorNeutralForeground3,
    fontVariantNumeric: "tabular-nums",
  },
  // Read by a screen reader between the two lines, drawn nowhere: the name is
  // "<title>, <who sits there>".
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
  // The builder pool's question, inline under the pool.
  pool: {
    display: "flex",
    flexWrap: "wrap",
    alignItems: "center",
    gap: "6px",
    padding: "8px 10px 2px",
  },
  ask: {
    fontSize: tokens.fontSizeBase200,
    lineHeight: tokens.lineHeightBase200,
    color: tokens.colorNeutralForeground2,
  },
  pill: {
    minWidth: "auto",
    height: "28px",
    padding: "0 12px",
    borderRadius: tokens.borderRadiusCircular,
    fontSize: tokens.fontSizeBase200,
    fontWeight: tokens.fontWeightRegular,
  },
  pillCancel: { color: tokens.colorNeutralForeground3 },
  // Close's line, under Close: Close #n as Duplicate, Won't do, Cancel.
  closeLine: {
    display: "flex",
    flexWrap: "wrap",
    justifyContent: "center",
    alignItems: "center",
    gap: "8px",
    paddingTop: "10px",
  },
  reason: {
    minWidth: "auto",
    height: "32px",
    padding: "0 12px",
    borderRadius: tokens.borderRadiusLarge,
    fontSize: "13px",
    fontWeight: tokens.fontWeightRegular,
  },
  // Skip: its chevron, its word, what it does and its key, stacked and centred.
  skip: {
    display: "block",
    minHeight: "240px",
    padding: "16px",
    textAlign: "center",
  },
  // Close: one row, centred.
  close: {
    display: "flex",
    flexWrap: "wrap",
    alignItems: "center",
    justifyContent: "center",
    columnGap: "10px",
    minHeight: "60px",
    padding: "10px 16px",
    textAlign: "center",
  },
  skipIcon: { display: "inline-block", width: "20px", height: "20px" },
  closeIcon: { display: "block", width: "18px", height: "18px", flexShrink: 0 },
  word: {
    fontSize: tokens.fontSizeBase300,
    lineHeight: tokens.lineHeightBase300,
    fontWeight: tokens.fontWeightSemibold,
    color: tokens.colorNeutralForeground1,
  },
  wordSkip: { display: "block", marginTop: "6px" },
  about: {
    fontSize: tokens.fontSizeBase200,
    lineHeight: tokens.lineHeightBase200,
    color: tokens.colorNeutralForeground2,
  },
  aboutSkip: { display: "block", marginTop: "4px" },
  keySkip: {
    display: "block",
    marginTop: "8px",
    fontSize: tokens.fontSizeBase200,
    lineHeight: tokens.lineHeightBase200,
    color: tokens.colorNeutralForeground3,
  },
});

/** Skip's chevron, as the board draws it. */
function Chevron({ className }: { className: string }) {
  return (
    <svg
      className={className}
      viewBox="0 0 20 20"
      fill="none"
      stroke="currentColor"
      strokeWidth="1.5"
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden="true"
      focusable="false"
    >
      <path d="M12 4l-6 6 6 6" />
    </svg>
  );
}

/** Close's cross, as the board draws it. */
function Cross({ className }: { className: string }) {
  return (
    <svg
      className={className}
      viewBox="0 0 20 20"
      fill="none"
      stroke="currentColor"
      strokeWidth="1.5"
      strokeLinecap="round"
      aria-hidden="true"
      focusable="false"
    >
      <path d="M5 5l10 10M15 5L5 15" />
    </svg>
  );
}

/** A key cap: the key that picks a target, decoration beside the button's own name. */
export function KeyCap({ children }: { children: ReactNode }) {
  const styles = useStyles();
  return (
    <span className={styles.cap} aria-hidden="true">
      {children}
    </span>
  );
}

/** What a target needs to take the dragged card. */
export interface CardDrop {
  /** The card's drag type. */
  accepts: string;
  /** Whether the card is being dragged now: every target that can take it is outlined. */
  dragging: boolean;
  onDrop: () => void;
}

/** A target's drop behaviour and the classes it draws with: none without `drop`. */
function useCardDrop(drop: CardDrop | undefined, refused: boolean) {
  const styles = useStyles();
  const { over, dropProps } = useDropTarget({
    accepts: drop?.accepts ?? "",
    onDrop: () => drop?.onDrop(),
    disabled: !drop || refused,
    dropEffect: "move",
  });
  const classes = mergeClasses(drop?.dragging && !refused && styles.lit, over && styles.over);
  const lit = !!drop?.dragging && !refused;
  return {
    over,
    dropProps: drop ? { ...dropProps, "data-lit": lit ? "" : undefined } : {},
    classes,
  };
}

export interface TargetButtonProps {
  target: Target;
  /** "1" to "6", or "" for a target past the sixth. */
  keyHint: string;
  /** A stamp or a release is being sent: this one is disabled. */
  locked: boolean;
  onPick: () => void;
  buttonRef?: Ref<HTMLButtonElement>;
  /** The card can be dropped here. */
  drop?: CardDrop;
}

/** A seat, or the builder pool: its initials, title, who sits there, the key. */
export function TargetButton({
  target,
  keyHint,
  locked,
  onPick,
  buttonRef,
  drop,
}: TargetButtonProps) {
  const styles = useStyles();
  const whyNot = target.kind === "seat" ? target.whyNot : "";
  const { over, dropProps, classes } = useCardDrop(drop, !!whyNot || locked);
  // Over a seat, its hint is added as a third line, and the box grows.
  const showHint = over && !!target.hint;
  const closed = locked || !!whyNot;
  // A seat that cannot take a card says why, then its hint: its own description, read
  // from two nodes the page does not draw, so the tooltip's words never outrank the hint.
  const whyId = useId();
  const hintId = useId();
  const describedBy = whyNot
    ? [whyId, target.hint ? hintId : ""].filter(Boolean).join(" ")
    : undefined;
  const button = (
    <Button
      ref={buttonRef}
      {...dropProps}
      className={mergeClasses(styles.zone, styles.seat, closed && styles.locked, classes)}
      appearance="secondary"
      aria-keyshortcuts={keyHint || undefined}
      // The hint a drag shows, for a keyboard without one.
      aria-description={(!whyNot && target.hint) || undefined}
      aria-describedby={describedBy}
      data-testid={`triage-target-${target.id}`}
      // disabledFocusable where it says why; disabled while a stamp is sending.
      disabledFocusable={!!whyNot}
      disabled={!whyNot && locked}
      onClick={onPick}
    >
      <span
        className={mergeClasses(styles.face, closed && styles.faceLocked, over && styles.faceOver)}
        aria-hidden="true"
        data-testid="triage-initials"
      >
        {target.initials}
      </span>
      <span className={styles.lines}>
        <span className={mergeClasses(styles.title, closed && styles.lockedLine)}>
          {target.title}
        </span>
        <span className={styles.srOnly}>, </span>
        <span className={mergeClasses(styles.sub, closed && styles.lockedLine)}>{target.who}</span>
        {showHint && (
          <span className={styles.hint} data-testid="triage-target-hint" aria-hidden="true">
            {target.hint}
          </span>
        )}
      </span>
      {keyHint && <KeyCap>{keyHint}</KeyCap>}
    </Button>
  );
  // The tooltip shows the reason on hover and focus; a screen reader hears it, and the
  // hint after it, through aria-describedby, so the tooltip itself says nothing more.
  return whyNot ? (
    <>
      <Tooltip content={whyNot} relationship="inaccessible">
        {button}
      </Tooltip>
      <span id={whyId} hidden>
        {whyNot}
      </span>
      {target.hint && (
        <span id={hintId} hidden>
          {target.hint}
        </span>
      )}
    </>
  ) : (
    button
  );
}

export interface PoolQuestionProps {
  choices: readonly PoolChoice[];
  /** Why a choice cannot be sent, by its size; absent when it can. */
  whyNot: (choice: PoolChoice) => string;
  onChoose: (choice: PoolChoice) => void;
  onCancel: () => void;
  choiceRef: (size: string) => Ref<HTMLButtonElement>;
}

/** The builder pool's question, inline under the pool: Build with one of its sizes. */
export function PoolQuestion({
  choices,
  whyNot,
  onChoose,
  onCancel,
  choiceRef,
}: PoolQuestionProps) {
  const styles = useStyles();
  const onKeyDown = (e: KeyboardEvent) => {
    if (e.key === "Escape") {
      e.stopPropagation();
      onCancel();
    }
  };
  return (
    <div
      className={styles.pool}
      role="group"
      aria-labelledby="triage-pool-question"
      data-testid="triage-pool-question"
      onKeyDown={onKeyDown}
    >
      <span className={styles.ask} id="triage-pool-question">
        Build with
      </span>
      {choices.map((c, i) => {
        const why = whyNot(c);
        const button = (
          <Button
            key={c.size}
            ref={choiceRef(c.size)}
            className={styles.pill}
            appearance={i === 0 ? "primary" : "outline"}
            disabledFocusable={!!why}
            onClick={() => onChoose(c)}
          >
            {c.label}
          </Button>
        );
        return why ? (
          <Tooltip key={c.size} content={why} relationship="description">
            {button}
          </Tooltip>
        ) : (
          button
        );
      })}
      <Button
        className={mergeClasses(styles.pill, styles.pillCancel)}
        appearance="transparent"
        onClick={onCancel}
      >
        Cancel
      </Button>
    </div>
  );
}

export interface ZoneButtonProps {
  /** The zone's word, which is the button's name. */
  word: string;
  /** What the zone does, in one line. */
  about: string;
  /** How the key is said: "or press ←". */
  keyLine: string;
  /** The key's name for aria-keyshortcuts: ArrowLeft, ArrowDown. */
  shortcut: string;
  /** Skip's column (the word, its sentence and its key stacked) or Close's row. */
  kind: "skip" | "close";
  locked: boolean;
  onPick: () => void;
  buttonRef?: Ref<HTMLButtonElement>;
  testId: string;
  /** The card can be dropped here. */
  drop?: CardDrop;
}

/** Skip or Close: its icon, its word, what it does and its key, in words. The name is the
 *  word; the sentence is its description, so a screen reader hears it once. */
export function ZoneButton({
  word,
  about,
  keyLine,
  shortcut,
  kind,
  locked,
  onPick,
  buttonRef,
  testId,
  drop,
}: ZoneButtonProps) {
  const styles = useStyles();
  const { dropProps, classes } = useCardDrop(drop, locked);
  const skip = kind === "skip";
  return (
    <Button
      ref={buttonRef}
      {...dropProps}
      className={mergeClasses(
        styles.zone,
        skip ? styles.skip : styles.close,
        locked && styles.locked,
        classes,
      )}
      appearance="secondary"
      aria-keyshortcuts={shortcut}
      aria-description={about}
      disabled={locked}
      onClick={onPick}
      data-testid={testId}
    >
      {skip ? (
        <>
          <Chevron className={styles.skipIcon} />
          <span className={mergeClasses(styles.word, styles.wordSkip)}>{word}</span>
          <span className={mergeClasses(styles.about, styles.aboutSkip)} aria-hidden="true">
            {about}
          </span>
          <span className={styles.keySkip} aria-hidden="true">
            {keyLine}
          </span>
        </>
      ) : (
        <>
          <Cross className={styles.closeIcon} />
          <span className={styles.word}>{word}</span>
          <span className={styles.about} aria-hidden="true">
            {`${about} · ${keyLine}`}
          </span>
        </>
      )}
    </Button>
  );
}

export interface CloseQuestionProps {
  number: number;
  choices: readonly { id: string; label: string }[];
  onChoose: (id: string) => void;
  onCancel: () => void;
  choiceRef: (id: string) => Ref<HTMLButtonElement>;
}

/** Close's line, under Close: Close #n as Duplicate, Won't do, or Cancel. */
export function CloseQuestion({
  number,
  choices,
  onChoose,
  onCancel,
  choiceRef,
}: CloseQuestionProps) {
  const styles = useStyles();
  const onKeyDown = (e: KeyboardEvent) => {
    if (e.key === "Escape") {
      e.stopPropagation();
      onCancel();
    }
  };
  return (
    <div
      className={styles.closeLine}
      role="group"
      aria-labelledby="triage-close-question"
      data-testid="triage-close-question"
      onKeyDown={onKeyDown}
    >
      <span className={styles.ask} id="triage-close-question">
        Close #{number} as
      </span>
      {choices.map((c) => (
        <Button
          key={c.id}
          ref={choiceRef(c.id)}
          className={styles.reason}
          appearance="outline"
          onClick={() => onChoose(c.id)}
        >
          {c.label}
        </Button>
      ))}
      <Button className={styles.reason} appearance="transparent" onClick={onCancel}>
        Cancel
      </Button>
    </div>
  );
}
