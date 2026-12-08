import { createContext, useContext, useLayoutEffect, useRef } from "react";
import type { KeyboardEvent, ReactNode } from "react";
import { CounterBadge, makeStyles, mergeClasses, tokens } from "@fluentui/react-components";
import { ArrowDown, ArrowLeft, ArrowRight, ArrowUp, Enter, Space } from "@fluentui/keyboard-keys";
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

/** Inside a FilterBadgeGroup the group owns every chip's tab index (one tab stop per
 *  group), so a chip there renders none of its own. */
const InChipGroup = createContext(false);

export function FilterBadge({
  label,
  count,
  active,
  onClick,
  children,
  multi = false,
}: FilterBadgeProps) {
  const styles = useStyles();
  const inGroup = useContext(InChipGroup);

  return (
    <div
      className={mergeClasses(
        styles.root,
        active ? styles.selected : count === 0 ? styles.zero : undefined,
      )}
      onClick={onClick}
      role={multi ? "checkbox" : "radio"}
      aria-checked={active}
      tabIndex={inGroup ? undefined : 0}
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

const RADIO = '[role="radio"]';
const NEXT = new Set<string>([ArrowRight, ArrowDown]);
const PREVIOUS = new Set<string>([ArrowLeft, ArrowUp]);

export interface FilterBadgeGroupProps {
  children: ReactNode;
  className?: string;
  /** `radiogroup` by default; a list panel's rows keep the `group` they have always been named by. */
  role?: "radiogroup" | "group";
  "aria-label"?: string;
  "aria-labelledby"?: string;
}

/**
 * A row of single-select chips as one radio group (the WAI-ARIA radio group pattern): one tab
 * stop, on the selected chip or the first when none is; the arrow keys move within the row,
 * wrapping at either end, and select the chip they land on; Space and Enter select the one
 * focused. Every row of FilterBadge radios is drawn through this, so the behaviour is here
 * once.
 *
 * Not Fluent's `useArrowNavigationGroup`: a tabster mover moves the focus without selecting
 * and leaves every chip a tab stop to the browser, and the radio pattern needs both. The
 * focus is moved with a plain `focus()`, so the ring is still `:focus-visible`'s.
 */
export function FilterBadgeGroup({
  children,
  role = "radiogroup",
  ...rest
}: FilterBadgeGroupProps) {
  const ref = useRef<HTMLDivElement>(null);
  // After every render, before paint: the selected chip (else the first) is the group's one
  // tab stop. The chips render no tab index of their own in a group, so React never writes
  // over this.
  useLayoutEffect(() => {
    const chips = radios(ref.current);
    const stop = chips.find((c) => c.getAttribute("aria-checked") === "true") ?? chips[0];
    for (const c of chips) c.tabIndex = c === stop ? 0 : -1;
  });

  const onKeyDown = (e: KeyboardEvent<HTMLDivElement>) => {
    if (e.altKey || e.ctrlKey || e.metaKey) return;
    const step = NEXT.has(e.key) ? 1 : PREVIOUS.has(e.key) ? -1 : 0;
    if (step === 0) return;
    const chips = radios(ref.current);
    const at = chips.indexOf(e.target as HTMLElement);
    if (at < 0) return;
    e.preventDefault();
    const next = chips[(at + step + chips.length) % chips.length];
    next.focus();
    // Selection follows the focus, as a native radio's does. A chip already selected is left
    // alone: its click may be a toggle back to All.
    if (next.getAttribute("aria-checked") !== "true") next.click();
  };

  return (
    <InChipGroup.Provider value={true}>
      <div ref={ref} role={role} onKeyDown={onKeyDown} {...rest}>
        {children}
      </div>
    </InChipGroup.Provider>
  );
}

function radios(root: HTMLElement | null): HTMLElement[] {
  return root ? Array.from(root.querySelectorAll<HTMLElement>(RADIO)) : [];
}
