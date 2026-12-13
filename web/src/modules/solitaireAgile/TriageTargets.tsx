import type { KeyboardEvent, ReactNode, Ref } from "react";
import {
  Body1,
  Body1Strong,
  Button,
  Caption1,
  Link,
  Tooltip,
  makeStyles,
  mergeClasses,
  tokens,
} from "@fluentui/react-components";
import { useDropTarget, useDropTargetStyles } from "../../shared/DropTarget";
import { RefinedPortrait } from "../../shared/refinedFaces";
import type { PoolChoice, Target } from "./triageSeats";

// Triage's targets (design "Triage as a deck", revised to the canvas): a seat of
// the org chart, the builder pool and its question, Skip, and Close and its line.
// Each is a real button and a drop target for the card (shared/DropTarget), and
// reads as one at rest: a 2px dashed neutral outline over a faint wash. While the
// card is dragged every target that can take it lights up -- 2px dashed brand,
// the wash a step stronger -- and the one under it turns solid brand with the
// brand tint, a seat's portrait ringed in brand and a little larger, and the
// seat's hint added as a third line. Seats show their keys; Skip and Close say
// what they do and their key in words. What a press or a drop does is the page's.

/** The zone's border at rest, while the card is dragged, and under it. */
const REST_BORDER = `${tokens.strokeWidthThick} dashed ${tokens.colorNeutralStroke1Pressed}`;
// The brand foreground, not the brand stroke: the stroke measures under 3:1 against the
// panel in some themes (the spinner tail's move), and a lit zone must not be dimmer than at rest.
const LIT_BORDER = `${tokens.strokeWidthThick} dashed ${tokens.colorBrandForeground1}`;
const OVER_BORDER = `${tokens.strokeWidthThick} solid ${tokens.colorBrandForeground1}`;
const LOCKED_BORDER = `${tokens.strokeWidthThick} dashed ${tokens.colorNeutralStrokeDisabled}`;

const useStyles = makeStyles({
  target: {
    display: "grid",
    gridTemplateColumns: "40px minmax(0, 1fr) auto",
    columnGap: tokens.spacingHorizontalS,
    alignItems: "center",
    justifyItems: "stretch",
    width: "100%",
    maxWidth: "none",
    minHeight: "56px",
    padding: `${tokens.spacingVerticalS} ${tokens.spacingHorizontalM}`,
    borderRadius: tokens.borderRadiusXLarge,
    border: REST_BORDER,
    backgroundColor: tokens.colorNeutralBackgroundAlpha,
    color: tokens.colorNeutralForeground1,
    textAlign: "start",
    fontWeight: tokens.fontWeightRegular,
    transitionProperty: "background-color, border-color",
    transitionDuration: tokens.durationFaster,
    // A pointer over it, as T2 drew it: solid brand, the subtle hover wash.
    ":hover": {
      border: `${tokens.strokeWidthThick} solid ${tokens.colorCompoundBrandStroke}`,
      backgroundColor: tokens.colorSubtleBackgroundHover,
      color: tokens.colorNeutralForeground1,
    },
    ":hover:active": {
      border: `${tokens.strokeWidthThick} solid ${tokens.colorCompoundBrandStrokePressed}`,
      backgroundColor: tokens.colorSubtleBackgroundPressed,
      color: tokens.colorNeutralForeground1,
    },
  },
  // A target that cannot take a card keeps its resting look: the reason is in its tooltip.
  off: {
    border: REST_BORDER,
    backgroundColor: tokens.colorNeutralBackgroundAlpha,
    color: tokens.colorNeutralForeground1,
    ":hover": {
      border: REST_BORDER,
      backgroundColor: tokens.colorNeutralBackgroundAlpha,
      color: tokens.colorNeutralForeground1,
    },
    ":hover:active": {
      border: REST_BORDER,
      backgroundColor: tokens.colorNeutralBackgroundAlpha,
      color: tokens.colorNeutralForeground1,
    },
  },
  // A stamp or a release is sending: drawn disabled, its key cap still shown.
  locked: {
    backgroundColor: "transparent",
    border: LOCKED_BORDER,
    color: tokens.colorNeutralForegroundDisabled,
    cursor: "not-allowed",
    ":hover": {
      backgroundColor: "transparent",
      border: LOCKED_BORDER,
      color: tokens.colorNeutralForegroundDisabled,
    },
    ":hover:active": {
      backgroundColor: "transparent",
      border: LOCKED_BORDER,
      color: tokens.colorNeutralForegroundDisabled,
    },
  },
  // While the card is dragged, every target that can take it lights up.
  lit: {
    border: LIT_BORDER,
    backgroundColor: tokens.colorNeutralBackgroundAlpha2,
    ":hover": { border: LIT_BORDER, backgroundColor: tokens.colorNeutralBackgroundAlpha2 },
  },
  // Under the card: the shared drop target's solid brand and tint, held over :hover too.
  over: {
    border: OVER_BORDER,
    backgroundColor: tokens.colorBrandBackground2,
    ":hover": { border: OVER_BORDER, backgroundColor: tokens.colorBrandBackground2 },
  },
  portrait: {
    display: "block",
    width: "40px",
    height: "40px",
    alignSelf: "start",
    borderRadius: tokens.borderRadiusMedium,
    overflow: "hidden",
    transitionProperty: "transform, box-shadow",
    transitionDuration: "120ms",
    "@media (prefers-reduced-motion: reduce)": { transitionDuration: "0.01ms" },
  },
  portraitOver: {
    transform: "scale(1.08)",
    boxShadow: `0 0 0 2px ${tokens.colorBrandForeground1}`,
    "@media (prefers-reduced-motion: reduce)": { transform: "none" },
  },
  picture: { width: "100%", height: "100%", display: "block" },
  lines: { display: "flex", flexDirection: "column", minWidth: 0 },
  line: { overflow: "hidden", whiteSpace: "nowrap", textOverflow: "ellipsis" },
  who: { color: tokens.colorNeutralForeground2 },
  whyNot: { color: tokens.colorNeutralForeground3 },
  lockedWho: { color: tokens.colorNeutralForegroundDisabled },
  // The seat's hint, under the card: a third line that wraps, and the box grows.
  hint: { color: tokens.colorBrandForeground2, overflowWrap: "anywhere" },
  cap: {
    display: "inline-flex",
    alignItems: "center",
    justifyContent: "center",
    boxSizing: "border-box",
    minWidth: "20px",
    height: "20px",
    paddingInline: tokens.spacingHorizontalXXS,
    border: `${tokens.strokeWidthThin} solid ${tokens.colorNeutralStroke1}`,
    borderRadius: tokens.borderRadiusSmall,
    color: tokens.colorNeutralForeground2,
    fontVariantNumeric: "tabular-nums",
    textAlign: "center",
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
  // The question that takes a target's box: the same outline, solid, growing downward.
  question: {
    display: "flex",
    flexDirection: "column",
    gap: tokens.spacingVerticalXS,
    minHeight: "56px",
    boxSizing: "border-box",
    padding: `${tokens.spacingVerticalS} ${tokens.spacingHorizontalM}`,
    borderRadius: tokens.borderRadiusXLarge,
    border: `${tokens.strokeWidthThick} solid ${tokens.colorCompoundBrandStroke}`,
  },
  choices: {
    display: "flex",
    flexWrap: "wrap",
    alignItems: "center",
    gap: tokens.spacingHorizontalXS,
  },
  closeLine: {
    flexDirection: "row",
    flexWrap: "wrap",
    alignItems: "center",
    columnGap: tokens.spacingHorizontalS,
    justifyContent: "center",
    minHeight: "64px",
  },
  // Skip and Close: what the zone does, in words, centred in the box.
  zone: { height: "100%" },
  wide: {
    display: "flex",
    flexDirection: "row",
    flexWrap: "wrap",
    alignItems: "center",
    justifyContent: "center",
    columnGap: tokens.spacingHorizontalS,
    rowGap: tokens.spacingVerticalXXS,
    height: "100%",
    minHeight: "64px",
    textAlign: "center",
  },
  // Skip: a column the stage's full height at desktop; beside Close at the tablet width.
  tall: {
    flexDirection: "column",
    flexWrap: "nowrap",
    minHeight: "240px",
    "@media (max-width: 1024px)": { minHeight: "64px" },
  },
  zoneIcon: { fontSize: "22px", color: tokens.colorNeutralForeground2 },
  closeIcon: { fontSize: "18px", color: tokens.colorNeutralForeground2 },
  zoneWord: {
    fontSize: tokens.fontSizeBase300,
    lineHeight: tokens.lineHeightBase300,
    fontWeight: tokens.fontWeightSemibold,
  },
  zoneAbout: {
    fontSize: tokens.fontSizeBase200,
    lineHeight: tokens.lineHeightBase200,
    color: tokens.colorNeutralForeground3,
  },
  zoneKey: {
    fontSize: "11px",
    lineHeight: tokens.lineHeightBase100,
    color: tokens.colorNeutralForeground3,
  },
  // At the tablet width Skip's words sit on one line, as Close's do.
  aboutLines: {
    display: "flex",
    flexDirection: "column",
    "@media (max-width: 1024px)": { flexDirection: "row", columnGap: "0.25em" },
  },
});

/** A key cap: the key that picks a target, decoration beside the button's own name. */
export function KeyCap({ children }: { children: ReactNode }) {
  const styles = useStyles();
  return (
    <Caption1 className={styles.cap} aria-hidden="true">
      {children}
    </Caption1>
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
  const dropStyles = useDropTargetStyles();
  const styles = useStyles();
  const { over, dropProps } = useDropTarget({
    accepts: drop?.accepts ?? "",
    onDrop: () => drop?.onDrop(),
    disabled: !drop || refused,
    dropEffect: "move",
  });
  const classes = mergeClasses(
    drop?.dragging && !refused && styles.lit,
    over && dropStyles.over,
    over && styles.over,
  );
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

/** A seat, or the builder pool at rest: portrait, title, who sits there, the key. */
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
  const button = (
    <Button
      ref={buttonRef}
      {...dropProps}
      className={mergeClasses(
        styles.target,
        locked ? styles.locked : whyNot && styles.off,
        classes,
      )}
      appearance="secondary"
      aria-keyshortcuts={keyHint || undefined}
      // The hint a drag shows, for a keyboard without one.
      aria-description={target.hint || undefined}
      data-testid={`triage-target-${target.id}`}
      // disabledFocusable where it says why; disabled while a stamp is sending.
      disabledFocusable={!!whyNot}
      disabled={!whyNot && locked}
      onClick={onPick}
    >
      <span
        className={mergeClasses(styles.portrait, over && styles.portraitOver)}
        aria-hidden="true"
      >
        <RefinedPortrait face={target.face} className={styles.picture} />
      </span>
      <span className={styles.lines}>
        <Body1Strong className={styles.line}>{target.title}</Body1Strong>
        <span className={styles.srOnly}>, </span>
        <Caption1
          className={mergeClasses(
            styles.line,
            locked ? styles.lockedWho : whyNot ? styles.whyNot : styles.who,
          )}
        >
          {target.who}
        </Caption1>
        {showHint && (
          <Caption1 className={styles.hint} data-testid="triage-target-hint" aria-hidden="true">
            {target.hint}
          </Caption1>
        )}
      </span>
      {keyHint ? <KeyCap>{keyHint}</KeyCap> : <span />}
    </Button>
  );
  return whyNot ? (
    <Tooltip content={whyNot} relationship="description">
      {button}
    </Tooltip>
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

/** The builder pool's question, in its own box: Build with one of the pool's sizes. */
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
      className={styles.question}
      role="group"
      aria-labelledby="triage-pool-question"
      data-testid="triage-pool-question"
      onKeyDown={onKeyDown}
    >
      <Body1Strong id="triage-pool-question">Build with</Body1Strong>
      <div className={styles.choices}>
        {choices.map((c, i) => {
          const why = whyNot(c);
          const button = (
            <Button
              key={c.size}
              ref={choiceRef(c.size)}
              size="small"
              appearance={i === 0 ? "primary" : "secondary"}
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
      </div>
      <Link as="button" onClick={onCancel}>
        Cancel
      </Link>
    </div>
  );
}

export interface ZoneButtonProps {
  /** The zone's word, which is the button's name. */
  word: string;
  /** What the zone does, drawn under or beside the word: one sentence a line. */
  about: readonly string[];
  /** How the key is said: "or press ←". */
  keyLine: string;
  /** The key's name for aria-keyshortcuts: ArrowLeft, ArrowDown. */
  shortcut: string;
  /** The icon before the word. */
  icon: ReactNode;
  /** Skip's column: the word, its sentences and its key stacked, the stage's full height. */
  tall?: boolean;
  locked: boolean;
  onPick: () => void;
  buttonRef?: Ref<HTMLButtonElement>;
  testId: string;
  /** The card can be dropped here. */
  drop?: CardDrop;
}

/** Skip or Close at rest: its icon, its word, what it does and its key, in words. The name
 *  is the word; the sentences are its description, so a screen reader hears them once. */
export function ZoneButton({
  word,
  about,
  keyLine,
  shortcut,
  icon,
  tall,
  locked,
  onPick,
  buttonRef,
  testId,
  drop,
}: ZoneButtonProps) {
  const styles = useStyles();
  const { dropProps, classes } = useCardDrop(drop, locked);
  return (
    <div className={styles.zone}>
      <Button
        ref={buttonRef}
        {...dropProps}
        className={mergeClasses(
          styles.target,
          styles.wide,
          tall && styles.tall,
          locked && styles.locked,
          classes,
        )}
        appearance="secondary"
        aria-keyshortcuts={shortcut}
        aria-description={about.join(" ")}
        disabled={locked}
        onClick={onPick}
        data-testid={testId}
      >
        <span className={tall ? styles.zoneIcon : styles.closeIcon} aria-hidden="true">
          {icon}
        </span>
        <span className={styles.zoneWord}>{word}</span>
        {tall ? (
          <>
            <span className={mergeClasses(styles.zoneAbout, styles.aboutLines)} aria-hidden="true">
              {about.map((line) => (
                <span key={line}>{line}</span>
              ))}
            </span>
            <span className={styles.zoneKey} aria-hidden="true">
              {keyLine}
            </span>
          </>
        ) : (
          <span className={styles.zoneAbout} aria-hidden="true">
            {`${about.join(" ")} · ${keyLine}`}
          </span>
        )}
      </Button>
    </div>
  );
}

export interface CloseQuestionProps {
  number: number;
  choices: readonly { id: string; label: string }[];
  onChoose: (id: string) => void;
  onCancel: () => void;
  choiceRef: (id: string) => Ref<HTMLButtonElement>;
}

/** Close's line: Close #n as Duplicate, Won't do, or Cancel. */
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
      className={mergeClasses(styles.question, styles.closeLine)}
      role="group"
      aria-labelledby="triage-close-question"
      data-testid="triage-close-question"
      onKeyDown={onKeyDown}
    >
      <Body1 id="triage-close-question">Close #{number} as</Body1>
      {choices.map((c) => (
        <Button
          key={c.id}
          ref={choiceRef(c.id)}
          size="small"
          appearance="secondary"
          onClick={() => onChoose(c.id)}
        >
          {c.label}
        </Button>
      ))}
      <Link as="button" onClick={onCancel}>
        Cancel
      </Link>
    </div>
  );
}
