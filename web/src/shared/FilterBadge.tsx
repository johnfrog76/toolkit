import type { ReactNode } from "react";
import { CounterBadge, makeStyles, mergeClasses, tokens } from "@fluentui/react-components";
import { Enter, Space } from "@fluentui/keyboard-keys";
import { chipToken } from "../shell/themeList";

/** The one colour "selected" has on every chip row: the theme's `toolkitChipTabColorOne`, read
 *  from the theme in force. Every axis fills with it -- a per-row fill turned pink-red in the
 *  dark themes, and that tone is kept for real failures. */
const SELECTED_CHIP = `var(--${chipToken("tabColorOne")})`;

const useStyles = makeStyles({
  root: {
    display: "flex",
    alignItems: "center",
    gap: tokens.spacingHorizontalS,
    padding: `${tokens.spacingVerticalXS} ${tokens.spacingHorizontalM}`,
    borderRadius: tokens.borderRadiusMedium,
    backgroundColor: tokens.colorNeutralBackgroundAlpha,
    border: `1px solid ${tokens.colorNeutralStroke2}`,
    borderLeftWidth: "4px",
    borderLeftColor: tokens.colorNeutralStroke2,
    cursor: "pointer",
    fontSize: tokens.fontSizeBase200,
    lineHeight: tokens.lineHeightBase200,
    transitionProperty: "background-color, border-color",
    transitionTimingFunction: tokens.curveEasyEase,
    transitionDuration: tokens.durationFast,
    "&:hover": {
      backgroundColor: tokens.colorNeutralBackground1Hover,
    },
  },
  // Selected is filled: the brand slot, with the page's own background as the text.
  selected: {
    backgroundColor: SELECTED_CHIP,
    color: tokens.colorNeutralBackground1,
    fontWeight: tokens.fontWeightSemibold,
    borderTopColor: SELECTED_CHIP,
    borderRightColor: SELECTED_CHIP,
    borderBottomColor: SELECTED_CHIP,
    borderLeftColor: SELECTED_CHIP,
    "&:hover": {
      backgroundColor: SELECTED_CHIP,
    },
  },
  // The label is as wide as its semibold self whether selected or not: a hidden, zero-height
  // semibold copy (generated content, so it is neither text nor name) holds the width, and
  // choosing a chip never moves its neighbours.
  label: {
    display: "inline-flex",
    flexDirection: "column",
    "::after": {
      content: "attr(data-text)",
      fontWeight: tokens.fontWeightSemibold,
      height: 0,
      overflow: "hidden",
      visibility: "hidden",
      userSelect: "none",
      pointerEvents: "none",
    },
  },
  // A choice that would show nothing is dimmed, never disabled: a remembered zero
  // choice can always be undone, and its count is still read out.
  zero: {
    color: tokens.colorNeutralForeground3,
  },
});

export interface FilterBadgeProps {
  label: string;
  /** Required, so a missing count is a compile error. A number is drawn, zero included;
   *  `null` says "no count" on purpose, for a chip that is a tab and not a filter. */
  count: number | null;
  active: boolean;
  onClick: () => void;
  children?: ReactNode;
  // Single-select chip rows are radios (one active at a time); multi-select
  // rows (several tags AND'd together) are checkboxes. Defaults to radio to
  // match every existing call site.
  multi?: boolean;
}

export function FilterBadge({
  label,
  count,
  active,
  onClick,
  children,
  multi = false,
}: FilterBadgeProps) {
  const styles = useStyles();

  return (
    <div
      className={mergeClasses(
        styles.root,
        active ? styles.selected : count === 0 ? styles.zero : undefined,
      )}
      onClick={onClick}
      role={multi ? "checkbox" : "radio"}
      aria-checked={active}
      tabIndex={0}
      data-zero={count === 0 ? "" : undefined}
      // Space is the canonical key for a checkbox/radio (Enter kept as a
      // courtesy); preventDefault stops Space from also scrolling the page.
      onKeyDown={(e) => {
        if (e.key === Enter || e.key === Space) {
          e.preventDefault();
          onClick();
        }
      }}
    >
      <span className={styles.label} data-text={label} data-chip-label="">
        {label}
      </span>
      {children}
      {count !== null && (
        <CounterBadge count={count} showZero appearance="filled" color="informative" size="small" />
      )}
    </div>
  );
}
