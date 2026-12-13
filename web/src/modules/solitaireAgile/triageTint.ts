import { makeStyles, tokens } from "@fluentui/react-components";
import { roleTokens } from "../../shell/themeRoles";

// Triage's one open colour question, kept in one place (the design note "Triage as a
// deck", finding F-4): the fill under a hovered zone and under a pressed stamp. The
// theme's roles for exactly those jobs are strong fills -- `zoneHotFill`, `stampInkTint`
// -- where the canvas drew a pale tint; the pale token near it is
// `colorBrandBackground2`. The page draws the roles until the owner picks: the pick is
// the one line below, and every ink drawn on the fill follows it.

/** "role": the theme's strong roles, as the mocks draw them. "pale": the brand's pale background. */
export type TintPick = "role" | "pale";
export const TINT_PICK: TintPick = "role";

/** The fill and the inks on it, by pick. */
export const TINTS: Record<
  TintPick,
  {
    /** A zone under the dragged card: its fill. */
    hotFill: string;
    /** The hovered seat's hint, on that fill. */
    hotHint: string;
    /** The hovered seat's second line, on that fill. */
    hotLine: string;
    /** A pressed stamp: its fill. */
    stampFill: string;
    /** A pressed stamp: its text and border, on its fill. */
    stampInk: string;
  }
> = {
  role: {
    hotFill: roleTokens.zoneHotFill,
    hotHint: roleTokens.onTint,
    hotLine: tokens.colorNeutralForeground2,
    stampFill: roleTokens.stampInkTint,
    stampInk: roleTokens.stampInk,
  },
  pale: {
    hotFill: tokens.colorBrandBackground2,
    hotHint: tokens.colorBrandForeground2,
    hotLine: tokens.colorNeutralForeground3,
    stampFill: tokens.colorBrandBackground2,
    stampInk: tokens.colorBrandForeground1,
  },
};

/** The pick in force. */
export const TINT = TINTS[TINT_PICK];

/** A pressed stamp in the pick's fill and ink: StampToggle's `className`. */
export const useStampTint = makeStyles({
  stamp: {
    '&[aria-pressed="true"]': {
      backgroundColor: TINT.stampFill,
      color: TINT.stampInk,
      borderTopColor: TINT.stampInk,
      borderRightColor: TINT.stampInk,
      borderBottomColor: TINT.stampInk,
      borderLeftColor: TINT.stampInk,
    },
  },
});
