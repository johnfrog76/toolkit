import type { ReactNode } from "react";
import { makeStyles, mergeClasses, tokens } from "@fluentui/react-components";
import { roleTokens } from "../shell/themeRoles";

// A verdict stamp: a pressed/unpressed button with the inked look. Pressed, it
// reads as inked -- a solid border in the stamp's ink, the ink's tint behind
// it and a slight tilt, the way a rubber stamp lands. Unpressed, it is a dashed
// outline in the idle stamp colour. Every colour is a theme role (themeRoles.ts),
// so a stamp carries the same weight in every theme. It says it is pressed with
// `aria-pressed`; what a press does is the caller's.

const useStyles = makeStyles({
  stamp: {
    appearance: "none",
    cursor: "pointer",
    minWidth: "56px",
    paddingBlock: tokens.spacingVerticalXS,
    paddingInline: tokens.spacingHorizontalM,
    borderRadius: tokens.borderRadiusMedium,
    border: `${tokens.strokeWidthThick} dashed ${roleTokens.stampIdle}`,
    backgroundColor: "transparent",
    color: roleTokens.stampIdle,
    fontFamily: tokens.fontFamilyMonospace,
    fontSize: tokens.fontSizeBase200,
    fontWeight: tokens.fontWeightSemibold,
    letterSpacing: "0.08em",
    textTransform: "uppercase",
    lineHeight: tokens.lineHeightBase200,
    transitionProperty: "transform, background-color, border-color, color",
    transitionDuration: tokens.durationFaster,
    "@media (prefers-reduced-motion: reduce)": { transitionDuration: "0.01ms" },
    ":hover:enabled": {
      border: `${tokens.strokeWidthThick} dashed ${roleTokens.stampInk}`,
      color: roleTokens.stampInk,
    },
    ":disabled": { cursor: "not-allowed", opacity: 0.6 },
  },
  pressed: {
    border: `${tokens.strokeWidthThick} solid ${roleTokens.stampInk}`,
    ":hover:enabled": { border: `${tokens.strokeWidthThick} solid ${roleTokens.stampInk}` },
    backgroundColor: roleTokens.stampInkTint,
    color: roleTokens.stampInk,
    transform: "rotate(-2deg)",
    "@media (prefers-reduced-motion: reduce)": { transform: "none" },
  },
});

export interface StampToggleProps {
  pressed: boolean;
  onClick: () => void;
  disabled?: boolean;
  /** The accessible name, where the visible stamp is not enough. */
  "aria-label"?: string;
  title?: string;
  children: ReactNode;
}

export function StampToggle({
  pressed,
  onClick,
  disabled,
  title,
  children,
  ...rest
}: StampToggleProps) {
  const styles = useStyles();
  return (
    <button
      type="button"
      className={mergeClasses(styles.stamp, pressed && styles.pressed)}
      aria-pressed={pressed}
      aria-label={rest["aria-label"]}
      disabled={disabled}
      title={title}
      onClick={onClick}
    >
      {children}
    </button>
  );
}
