import type { KeyboardEvent, ReactNode, Ref } from "react";
import {
  Body1,
  Body1Strong,
  Button,
  Caption1,
  Link,
  Spinner,
  Tooltip,
  makeStyles,
  mergeClasses,
  tokens,
} from "@fluentui/react-components";
import { InfoTip } from "../../shared/InfoTip";
import { RefinedPortrait } from "../../shared/refinedFaces";
import type { PoolChoice, Target } from "./triageSeats";

// Triage's targets (design "Triage as a deck", the spec for the board half): a
// seat of the org chart, the builder pool and its question, Skip, and Close and
// its line. Each is a real button in the drop zone's look at rest -- a dashed
// outline that turns solid brand on hover -- so the drag that comes later adds
// only its own states. Each shows its key; while a choice is sending, the
// pressed target spins in its key's place. What a press does is the page's.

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
    borderRadius: tokens.borderRadiusMedium,
    border: `${tokens.strokeWidthThin} dashed ${tokens.colorNeutralStroke1}`,
    backgroundColor: "transparent",
    color: tokens.colorNeutralForeground1,
    textAlign: "start",
    fontWeight: tokens.fontWeightRegular,
    ":hover": {
      border: `${tokens.strokeWidthThin} solid ${tokens.colorCompoundBrandStroke}`,
      backgroundColor: tokens.colorSubtleBackgroundHover,
      color: tokens.colorNeutralForeground1,
    },
    ":hover:active": {
      border: `${tokens.strokeWidthThin} solid ${tokens.colorCompoundBrandStrokePressed}`,
      backgroundColor: tokens.colorSubtleBackgroundPressed,
      color: tokens.colorNeutralForeground1,
    },
  },
  // A target that cannot be pressed keeps its dashed look: the reason is in its tooltip.
  off: {
    backgroundColor: "transparent",
    border: `${tokens.strokeWidthThin} dashed ${tokens.colorNeutralStroke1}`,
    color: tokens.colorNeutralForeground1,
    ":hover": {
      backgroundColor: "transparent",
      border: `${tokens.strokeWidthThin} dashed ${tokens.colorNeutralStroke1}`,
      color: tokens.colorNeutralForeground1,
    },
    ":hover:active": {
      backgroundColor: "transparent",
      border: `${tokens.strokeWidthThin} dashed ${tokens.colorNeutralStroke1}`,
      color: tokens.colorNeutralForeground1,
    },
  },
  // Another target's choice is sending: drawn disabled, its key cap still shown.
  locked: {
    backgroundColor: "transparent",
    border: `${tokens.strokeWidthThin} dashed ${tokens.colorNeutralStrokeDisabled}`,
    color: tokens.colorNeutralForegroundDisabled,
    cursor: "not-allowed",
    ":hover": {
      backgroundColor: "transparent",
      border: `${tokens.strokeWidthThin} dashed ${tokens.colorNeutralStrokeDisabled}`,
      color: tokens.colorNeutralForegroundDisabled,
    },
    ":hover:active": {
      backgroundColor: "transparent",
      border: `${tokens.strokeWidthThin} dashed ${tokens.colorNeutralStrokeDisabled}`,
      color: tokens.colorNeutralForegroundDisabled,
    },
  },
  portrait: {
    display: "block",
    width: "40px",
    height: "40px",
    borderRadius: tokens.borderRadiusMedium,
    overflow: "hidden",
  },
  picture: { width: "100%", height: "100%", display: "block" },
  lines: { display: "flex", flexDirection: "column", minWidth: 0 },
  line: { overflow: "hidden", whiteSpace: "nowrap", textOverflow: "ellipsis" },
  who: { color: tokens.colorNeutralForeground2 },
  whyNot: { color: tokens.colorNeutralForeground3 },
  lockedWho: { color: tokens.colorNeutralForegroundDisabled },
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
  capSlot: { display: "inline-flex", minWidth: "20px", justifyContent: "center" },
  // The question that takes a target's box: the same outline, solid, growing downward.
  question: {
    display: "flex",
    flexDirection: "column",
    gap: tokens.spacingVerticalXS,
    minHeight: "56px",
    boxSizing: "border-box",
    padding: `${tokens.spacingVerticalS} ${tokens.spacingHorizontalM}`,
    borderRadius: tokens.borderRadiusMedium,
    border: `${tokens.strokeWidthThin} solid ${tokens.colorCompoundBrandStroke}`,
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
  },
  // Skip and Close: the word and its key, centred in the box; the InfoTip sits
  // in the box's corner, beside the button rather than inside it.
  zone: { position: "relative", height: "100%" },
  wide: {
    display: "flex",
    flexDirection: "row",
    alignItems: "center",
    justifyContent: "center",
    gap: tokens.spacingHorizontalS,
    height: "100%",
    // The InfoTip's corner (a 16px icon, S in from the edge) is kept clear on
    // both sides, so the centred word and key never run under it.
    paddingLeft: `calc(16px + 2 * ${tokens.spacingHorizontalS})`,
    paddingRight: `calc(16px + 2 * ${tokens.spacingHorizontalS})`,
  },
  // Skip's tall column at desktop; at the tablet width it sits beside Close, the same height.
  tall: {
    flexDirection: "column",
    minHeight: "120px",
    "@media (max-width: 1024px)": { flexDirection: "row", minHeight: "56px" },
  },
  tip: {
    position: "absolute",
    top: tokens.spacingVerticalS,
    right: tokens.spacingHorizontalS,
    display: "inline-flex",
    color: tokens.colorNeutralForeground2,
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

/** The key cap's place: the cap, or the spinner while this target is sending. */
function CapSlot({ keyHint, sending }: { keyHint: string; sending: boolean }) {
  const styles = useStyles();
  if (sending)
    return (
      <span className={styles.capSlot}>
        <Spinner size="extra-tiny" aria-hidden="true" data-testid="triage-sending" />
      </span>
    );
  return keyHint ? <KeyCap>{keyHint}</KeyCap> : <span />;
}

export interface TargetButtonProps {
  target: Target;
  /** "1" to "6", or "" for a target past the sixth. */
  keyHint: string;
  /** This target's choice is being sent: it spins and keeps the focus. */
  sending: boolean;
  /** Another target's choice is being sent: this one is disabled. */
  locked: boolean;
  onPick: () => void;
  buttonRef?: Ref<HTMLButtonElement>;
}

/** A seat, or the builder pool at rest: portrait, title, who sits there, the key. */
export function TargetButton({
  target,
  keyHint,
  sending,
  locked,
  onPick,
  buttonRef,
}: TargetButtonProps) {
  const styles = useStyles();
  const whyNot = target.kind === "seat" ? target.whyNot : "";
  const button = (
    <Button
      ref={buttonRef}
      className={mergeClasses(
        styles.target,
        locked && !sending ? styles.locked : whyNot && styles.off,
      )}
      appearance="secondary"
      aria-keyshortcuts={keyHint || undefined}
      data-testid={`triage-target-${target.id}`}
      // disabledFocusable where it says why, or where it keeps the focus while it sends;
      // disabled where another target is sending.
      disabledFocusable={!!whyNot || sending}
      disabled={!whyNot && !sending && locked}
      onClick={onPick}
    >
      <span className={styles.portrait} aria-hidden="true">
        <RefinedPortrait face={target.face} className={styles.picture} />
      </span>
      <span className={styles.lines}>
        <Body1Strong className={styles.line}>{target.title}</Body1Strong>
        <span className={styles.srOnly}>, </span>
        <Caption1
          className={mergeClasses(
            styles.line,
            locked && !sending ? styles.lockedWho : whyNot ? styles.whyNot : styles.who,
          )}
        >
          {target.who}
        </Caption1>
      </span>
      <CapSlot keyHint={keyHint} sending={sending} />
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
  /** The size being sent, or "". */
  sending: string;
  onChoose: (choice: PoolChoice) => void;
  onCancel: () => void;
  choiceRef: (size: string) => Ref<HTMLButtonElement>;
}

/** The builder pool's question, in its own box: Build with one of the pool's sizes. */
export function PoolQuestion({
  choices,
  whyNot,
  sending,
  onChoose,
  onCancel,
  choiceRef,
}: PoolQuestionProps) {
  const styles = useStyles();
  const onKeyDown = (e: KeyboardEvent) => {
    if (e.key === "Escape" && !sending) {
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
          const mine = sending === c.size;
          const button = (
            <Button
              key={c.size}
              ref={choiceRef(c.size)}
              size="small"
              appearance={i === 0 ? "primary" : "secondary"}
              icon={
                mine ? (
                  <Spinner size="extra-tiny" aria-hidden="true" data-testid="triage-sending" />
                ) : undefined
              }
              disabledFocusable={!!why || mine}
              disabled={!why && !mine && !!sending}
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
      <Link as="button" onClick={onCancel} disabled={!!sending}>
        Cancel
      </Link>
    </div>
  );
}

export interface ZoneButtonProps {
  word: string;
  keyHint: string;
  /** The key's name for aria-keyshortcuts: ArrowLeft, ArrowDown. */
  shortcut: string;
  /** What the InfoTip says about the zone. */
  about: string;
  tall?: boolean;
  locked: boolean;
  onPick: () => void;
  buttonRef?: Ref<HTMLButtonElement>;
  testId: string;
}

/** Skip or Close at rest: the word and its key cap, its sentence in an InfoTip. */
export function ZoneButton({
  word,
  keyHint,
  shortcut,
  about,
  tall,
  locked,
  onPick,
  buttonRef,
  testId,
}: ZoneButtonProps) {
  const styles = useStyles();
  return (
    <div className={styles.zone}>
      <Button
        ref={buttonRef}
        className={mergeClasses(
          styles.target,
          styles.wide,
          tall && styles.tall,
          locked && styles.locked,
        )}
        appearance="secondary"
        aria-keyshortcuts={shortcut}
        disabled={locked}
        onClick={onPick}
        data-testid={testId}
      >
        <Body1Strong>{word}</Body1Strong>
        <KeyCap>{keyHint}</KeyCap>
      </Button>
      <span className={styles.tip} data-testid={`${testId}-tip`}>
        <InfoTip content={about} label={`About ${word}`} />
      </span>
    </div>
  );
}

export interface CloseQuestionProps {
  number: number;
  choices: readonly { id: string; label: string }[];
  /** The choice being sent, or "". */
  sending: string;
  onChoose: (id: string) => void;
  onCancel: () => void;
  choiceRef: (id: string) => Ref<HTMLButtonElement>;
}

/** Close's line: Close #n as Duplicate, Won't do, or Cancel. */
export function CloseQuestion({
  number,
  choices,
  sending,
  onChoose,
  onCancel,
  choiceRef,
}: CloseQuestionProps) {
  const styles = useStyles();
  const onKeyDown = (e: KeyboardEvent) => {
    if (e.key === "Escape" && !sending) {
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
      {choices.map((c) => {
        const mine = sending === c.id;
        return (
          <Button
            key={c.id}
            ref={choiceRef(c.id)}
            size="small"
            appearance="secondary"
            icon={
              mine ? (
                <Spinner size="extra-tiny" aria-hidden="true" data-testid="triage-sending" />
              ) : undefined
            }
            disabledFocusable={mine}
            disabled={!mine && !!sending}
            onClick={() => onChoose(c.id)}
          >
            {c.label}
          </Button>
        );
      })}
      <Link as="button" onClick={onCancel} disabled={!!sending}>
        Cancel
      </Link>
    </div>
  );
}
