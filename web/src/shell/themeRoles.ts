import type { BrandVariants, Theme } from "@fluentui/react-components";
import type { ThemeMode } from "./themeList";

// The surface vocabulary (#701): what a page NAMES when it draws an index card,
// a pressed stamp, a drop target, an undo countdown or a trophy -- never a colour.
// A role means the same thing, and carries the same visual weight, in every
// theme; only the hue and the tonal scale change. So no theme states a role:
// each is DERIVED from what a theme already has (a Fluent neutral token, the
// theme's `brand.foreground1`, or a step of the tonal ramp theme.ts makes of its
// accent), and adding a theme stays "add a record". theme.ts resolves the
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
  // on a tint -- text or a border drawn on a tinted fill (Material's on-container colour)
  "onTint",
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

/** The tonal ramp's steps: OKLCH lightness, in percent, every two from 10 to 98. A step is a
 *  perceived lightness, so one step is about one contrast whatever the theme's hue -- which a
 *  brand-ramp step, an HSL lightness, is not (cyan at 31% is bright, indigo at 31% near black). */
export const TONES = [
  10, 12, 14, 16, 18, 20, 22, 24, 26, 28, 30, 32, 34, 36, 38, 40, 42, 44, 46, 48, 50, 52, 54, 56,
  58, 60, 62, 64, 66, 68, 70, 72, 74, 76, 78, 80, 82, 84, 86, 88, 90, 92, 94, 96, 98,
] as const;
export type Tone = (typeof TONES)[number];
export type TonalRamp = Record<Tone, string>;

/** A tone by mode. Chosen by the contrast it lands at on the paper face, and the same step for
 *  every theme of a mode: no theme has a step of its own. */
export type RoleTone = Record<ThemeMode, Tone>;

/** Where a role comes from. `token`: a token of the built Fluent theme -- one of Fluent's neutrals,
 *  which are already the mode's own, or `colorBrandForeground1`, the theme's `brand.foreground1`.
 *  `tone`: a step of the theme's tonal ramp (theme.ts, `tonalRamp`), its accent's hue at a fixed
 *  perceived lightness. `gold`: a step of the reached gold's ramp (theme.ts, `REACHED_GOLD`), one
 *  step per mode. */
export type RoleSource =
  | { token: Extract<keyof Theme, `colorNeutral${string}`> | "colorBrandForeground1" }
  | { tone: RoleTone }
  | { gold: Record<ThemeMode, keyof BrandVariants> };

/** About 1.4:1 on the paper face: a tint, a progress track, a new mark's fill. */
const TINT: RoleTone = { light: 88, dark: 38 };
/** About 1.8:1 on the paper face: the drop target under the pointer. */
const HOT_FILL: RoleTone = { light: 80, dark: 44 };
/** On a tint: at least 4.5:1 on it, and about the same in both modes (about 9:1). */
const ON_TINT: RoleTone = { light: 32, dark: 94 };
/** The ink on paper: the theme's own link colour. */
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
  // A pressed stamp's text and border sit on its tint, so they are the tint's own ink.
  stampInk: { tone: ON_TINT },
  stampInkTint: { tone: TINT },
  onTint: { tone: ON_TINT },
  zoneRest: { token: "colorNeutralStroke1" },
  zoneArmed: INK,
  zoneHot: INK,
  zoneHotFill: { tone: HOT_FILL },
  // The paper face itself: a held action is a card set aside, and its countdown -- the one brand
  // colour on it -- carries the meaning.
  holdSurface: { token: "colorNeutralBackground1" },
  holdCountdown: INK,
  markNew: { tone: ON_TINT },
  markNewFill: { tone: TINT },
  trophyLocked: { token: "colorNeutralForeground3" },
  // A deeper gold on a light face (step 80, about 3.4:1, over the 3:1 floor) and a pale gold on a
  // dark one (step 140, about 10:1): the owner's pick, so the modes differ in contrast on purpose.
  trophyReached: { gold: { light: 80, dark: 140 } },
  progressTrack: { tone: TINT },
  progressFill: INK,
};
