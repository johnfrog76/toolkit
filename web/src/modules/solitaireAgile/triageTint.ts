import { roleTokens } from "../../shell/themeRoles";

// Triage's hot seat, in one place (the design note "Triage as a deck", finding F-4, settled
// by the Theme vocabulary board): the zone under the dragged card takes the theme's strong
// hot fill, and the seat's hint on it the fill's own ink -- the brand foreground is only
// about 3:1 there. A pressed stamp is StampToggle's own: `stampInk` on `stampInkTint`.

export const TINT = {
  /** A zone under the dragged card: its fill. */
  hotFill: roleTokens.zoneHotFill,
  /** The hovered seat's hint, on that fill. */
  hotHint: roleTokens.onTint,
} as const;
