import type { ReactNode } from "react";
import { makeStyles, mergeClasses, tokens } from "@fluentui/react-components";
import { roleTokens } from "../shell/themeRoles";

// A verdict stamp: a pressed/unpressed button with the inked look. Pressed, it
// reads as inked -- a solid border in the stamp's ink, the ink's tint behind
// it and a slight tilt, the way a rubber stamp lands. Unpressed, it is a thin
// dashed outline in the idle stamp colour on the paper. A pointer over it lifts
// it a pixel. Every colour is a theme role (themeRoles.ts), so a stamp carries the
// same weight in every theme; a caller may draw the pressed fill and ink from its
// own choice of tint (`className`, merged last). It says it is pressed with
// `aria-pressed`; what a press does is the caller's.

const useStyles = makeStyles({
  stamp: {
    appearance: "none",
    cursor: "pointer",
    boxSizing: "border-box",
    height: "32px",
    minWidth: "56px",
    paddingBlock: 0,
    paddingInline: "10px",
    borderRadius: tokens.borderRadiusMedium,
    border: `${tokens.strokeWidthThin} dashed ${roleTokens.stampIdle}`,
    backgroundColor: roleTokens.paperFace,
    color: roleTokens.stampIdle,
    fontFamily: "inherit",
    fontSize: tokens.fontSizeBase200,
    fontWeight: tokens.fontWeightBold,
    letterSpacing: "0.06em",
    textTransform: "uppercase",
    transitionProperty: "transform",
    transitionDuration: "120ms",
    "@media (prefers-reduced-motion: reduce)": { transitionDuration: "0.01ms" },
    ":hover:enabled": {
      transform: "translateY(-1px)",
      "@media (prefers-reduced-motion: reduce)": { transform: "none" },
    },
    ":disabled": { cursor: "not-allowed", opacity: 0.6 },
  },
  pressed: {
    border: `${tokens.strokeWidthThick} solid ${roleTokens.stampInk}`,
    backgroundColor: roleTokens.stampInkTint,
    color: roleTokens.stampInk,
    transform: "rotate(-2deg)",
    // Inked, the stamp keeps its tilt under the pointer.
    ":hover:enabled": { transform: "rotate(-2deg)" },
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
  /** Merged last: a caller's own pressed fill and ink, under `[aria-pressed="true"]`. */
  className?: string;
  children: ReactNode;
}

export function StampToggle({
  pressed,
  onClick,
  disabled,
  title,
  className,
  children,
  ...rest
}: StampToggleProps) {
  const styles = useStyles();
  return (
    <button
      type="button"
      className={mergeClasses(styles.stamp, pressed && styles.pressed, className)}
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
