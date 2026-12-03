import type { BrandVariants, Theme } from "@fluentui/react-components";
import type { ThemeMode } from "./themeList";

// The surface vocabulary (#701): what a page NAMES when it draws an index card,
// a pressed stamp, a drop target, an undo countdown or a trophy -- never a colour.
// A role means the same thing, and carries the same visual weight, in every
// theme; only the hue and the tonal scale change. So no theme states a role:
// each is DERIVED from what a theme already has (a Fluent neutral token, the
// theme's `brand.foreground1`, or a step of the brand ramp `brandRamp` makes of
// its accent), and adding a theme stays "add a record". theme.ts resolves the
// roles where a record becomes a Fluent theme and writes each one as a token of
// that theme, the way the filter chips' are; a component reads it through
// `roleTokens` (a CSS variable) and never through a hex value or a ramp step.
//
// Type imports only: nothing here runs Fluent.

/** Every role, by name. The list is the vocabulary; `ROLE_SOURCES` says where each comes from. */
export const THEME_ROLES = [
  // paper -- an index card and the stack behind it
  "paperFace",
  "paperLine",
  "paperEdge",
  "paperShadow",
  // stamp -- a verdict stamp, idle and pressed
  "stampIdle",
  "stampInk",
  "stampInkTint",
  // drop zone -- a target for a dragged card: at rest, armed by a drag, hot under the pointer
  "zoneRest",
  "zoneArmed",
  "zoneHot",
  "zoneHotFill",
  // hold -- an action held for undo, and its countdown
  "holdSurface",
  "holdCountdown",
  // mark -- a thing new since you last looked
  "markNew",
  "markNewFill",
  // trophy -- a release, locked or reached, and the progress toward it
  "trophyLocked",
  "trophyReached",
  "progressTrack",
  "progressFill",
] as const;
export type ThemeRole = (typeof THEME_ROLES)[number];

/** The name a role has on the Fluent theme, and so the CSS custom property Fluent's provider writes. */
export type RoleToken = `toolkitRole${Capitalize<ThemeRole>}`;

/** A role's token name (`toolkitRoleStampInk`). Takes the typed union, so a misspelt role fails to compile. */
export function roleToken(r: ThemeRole): RoleToken {
  return `toolkitRole${r[0].toUpperCase()}${r.slice(1)}` as RoleToken;
}

/** What a component reads, as Fluent's own `tokens` is read: `roleTokens.stampInk` is
 *  `var(--toolkitRoleStampInk)`, the colour of whichever theme it is drawn under. */
export const roleTokens = Object.fromEntries(
  THEME_ROLES.map((r) => [r, `var(--${roleToken(r)})`]),
) as Record<ThemeRole, string>;

/** The built theme: Fluent's own, plus every role. A theme missing one does not compile. */
export type ToolkitFluentTheme = Theme & Record<RoleToken, string>;

/** A ramp step, by mode. A tint takes 150 or 140 in a light theme and 70 or 80 in a dark one, so
 *  it sits about as far from its surface in both. */
export type RoleStep = Record<ThemeMode, keyof BrandVariants>;

/** Where a role comes from. `token`: a token of the built Fluent theme -- one of Fluent's neutrals,
 *  which are already the mode's own, or `colorBrandForeground1`, the theme's `brand.foreground1`.
 *  `ramp`: a step of the theme's brand ramp. `gold`: a step of the one shared gold's ramp. */
export type RoleSource =
  | { token: Extract<keyof Theme, `colorNeutral${string}`> | "colorBrandForeground1" }
  | { ramp: RoleStep }
  | { gold: RoleStep };

const TINT: RoleStep = { light: 150, dark: 70 };
const HOT_FILL: RoleStep = { light: 140, dark: 80 };
const INK = { token: "colorBrandForeground1" } as const;

/** Every role's source. A `Record` over the union, so a role with no source fails to compile. */
export const ROLE_SOURCES: Record<ThemeRole, RoleSource> = {
  paperFace: { token: "colorNeutralBackground1" },
  paperLine: { token: "colorNeutralStroke2" },
  paperEdge: { token: "colorNeutralBackground2" },
  // Not in the issue's table: Fluent's key shadow, the one its own cards cast (an alpha black,
  // deeper in a dark theme), so the stack's shadow is the shadow everything else has.
  paperShadow: { token: "colorNeutralShadowKey" },
  stampIdle: { token: "colorNeutralForeground3" },
  stampInk: INK,
  stampInkTint: { ramp: TINT },
  zoneRest: { token: "colorNeutralStroke1" },
  zoneArmed: INK,
  zoneHot: INK,
  zoneHotFill: { ramp: HOT_FILL },
  // Not in the issue's table: Fluent's third neutral background, a step below the paper face in
  // both modes (lighter grey under white, deeper grey under charcoal), so a held action reads as
  // set aside and the countdown -- the one brand colour on it -- carries the meaning. Not the brand
  // tint: in a dark theme the tint's step does not hold its weight across hues
  // (themeRoles.test.ts, KNOWN_STRAYS), and a neutral does.
  holdSurface: { token: "colorNeutralBackground3" },
  holdCountdown: INK,
  markNew: INK,
  markNewFill: { ramp: TINT },
  trophyLocked: { token: "colorNeutralForeground3" },
  trophyReached: { gold: { light: 80, dark: 140 } },
  progressTrack: { ramp: TINT },
  progressFill: INK,
};
