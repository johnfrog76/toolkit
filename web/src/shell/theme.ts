import { createDarkTheme, createLightTheme, webDarkTheme } from "@fluentui/react-components";
import type { BrandVariants, Theme } from "@fluentui/react-components";
import { CHIP_APPEARANCES, chipToken, themeById } from "./themeList";
import type { ToolkitTheme } from "./themeList";
import { ROLE_SOURCES, THEME_ROLES, TONES, roleToken } from "./themeRoles";
import type { RoleSource, RoleToken, TonalRamp, ToolkitFluentTheme } from "./themeRoles";
import { oklchToHex, toOklch } from "../shared/oklch";

// A named theme (themeList.ts, plain data) made into a Fluent theme. Fluent's
// own web themes carry everything; a Toolkit theme changes the accent and, for
// a FLAT theme, what a card is made of. Every card in the app is
// `colorNeutralBackgroundAlpha` (shared/PanelFrame.tsx), so one token is the
// whole difference between glass and flat -- no component knows which it is.

// Fluent derives some forty tokens from a sixteen-step brand ramp -- tinted
// badges, focus rings, links, a switch that is on. Overriding the five obvious
// ones left the rest Fluent's own blue, which is how a teal page grew a blue
// "demo" badge. So the ramp is GENERATED from the theme's one accent: same hue,
// sixteen lightnesses. The five named colours are then set on top, because a
// primary button's contrast is chosen by eye and not by a formula.
const LIGHTNESS = [5, 9, 13, 17, 21, 26, 31, 37, 43, 49, 55, 62, 69, 77, 85, 93];
const STEPS = [10, 20, 30, 40, 50, 60, 70, 80, 90, 100, 110, 120, 130, 140, 150, 160] as const;

function hexToHsl(hex: string): [number, number, number] {
  const n = parseInt(hex.slice(1, 7), 16);
  const r = ((n >> 16) & 255) / 255;
  const g = ((n >> 8) & 255) / 255;
  const b = (n & 255) / 255;
  const max = Math.max(r, g, b);
  const min = Math.min(r, g, b);
  const l = (max + min) / 2;
  if (max === min) return [0, 0, l * 100];
  const d = max - min;
  const sat = l > 0.5 ? d / (2 - max - min) : d / (max + min);
  let h = max === r ? (g - b) / d + (g < b ? 6 : 0) : max === g ? (b - r) / d + 2 : (r - g) / d + 4;
  h *= 60;
  return [h, sat * 100, l * 100];
}

export function brandRamp(accent: string): BrandVariants {
  const [h, sat] = hexToHsl(accent);
  const ramp = {} as Record<(typeof STEPS)[number], string>;
  STEPS.forEach((step, i) => {
    // The ends of the ramp are nearly black and nearly white; full saturation
    // there reads as neon, so it eases off.
    const edge = Math.abs(i - 7.5) / 7.5;
    ramp[step] = `hsl(${h.toFixed(0)} ${(sat * (1 - 0.35 * edge)).toFixed(0)}% ${LIGHTNESS[i]}%)`;
  });
  return ramp;
}

// The award trophy's cup gold (modules/solitaireAgile/Trophy.tsx reads it from here): the picture's
// own gold, the same in every theme.
export const TROPHY_CUP_GOLD = "#e2b44a";

// The gold a reached release wears (themeRoles.ts, `trophyReached`): a step of the ramp built from
// this gold the way a theme's is from its accent, so the prize is the same gold in every theme of a
// mode. The step is the mode's own -- a deeper gold on a light face, a pale one on a dark face --
// so it is NOT the cup's gold, and the two modes do not match in contrast on purpose.
export const REACHED_GOLD = "#ca8a04";
const goldRamp = brandRamp(REACHED_GOLD);

// The TONAL ramp: a second ramp from the same accent, for the surface roles. The brand ramp
// above fixes each step's HSL lightness, which is not a perceived lightness -- one step of it is
// bright in cyan and near black in indigo -- so it stays as it is for Fluent's brand tokens, and
// the roles draw from this one instead: the accent's hue and chroma at fixed OKLCH lightnesses
// (themeRoles.ts, TONES), a colour outside sRGB losing chroma until it fits. One tone is then
// about one contrast on the paper face in every theme of a mode.
export function tonalRamp(accent: string): TonalRamp {
  const [, chroma, hue] = toOklch(accent);
  return Object.fromEntries(
    TONES.map((tone) => [tone, oklchToHex(tone / 100, chroma, hue)]),
  ) as TonalRamp;
}

/** Every role, resolved against one built Fluent theme and its tonal ramp (themeRoles.ts). */
function resolveRoles(t: ToolkitTheme, fluent: Theme, tones: TonalRamp): Record<RoleToken, string> {
  const value = (s: RoleSource): string =>
    "token" in s ? fluent[s.token] : "tone" in s ? tones[s.tone[t.mode]] : goldRamp[s.gold[t.mode]];
  // Complete because ROLE_SOURCES is a Record over every role, which the compiler holds.
  return Object.fromEntries(
    THEME_ROLES.map((r) => [roleToken(r), value(ROLE_SOURCES[r])]),
  ) as Record<RoleToken, string>;
}

const built = new Map<string, ToolkitFluentTheme>();

export function fluentThemeFor(t: ToolkitTheme): ToolkitFluentTheme {
  const hit = built.get(t.id);
  if (hit) return hit;
  const ramp = brandRamp(t.brand.background);
  const base = t.mode === "dark" ? createDarkTheme(ramp) : createLightTheme(ramp);
  // A link state the theme overrides (themeList.ts, "A LINK"); selected is rest, as in Fluent.
  const fluent: Theme = {
    ...base,
    colorBrandForegroundLink: t.link?.rest ?? base.colorBrandForegroundLink,
    colorBrandForegroundLinkHover: t.link?.hover ?? base.colorBrandForegroundLinkHover,
    colorBrandForegroundLinkPressed: t.link?.pressed ?? base.colorBrandForegroundLinkPressed,
    colorBrandForegroundLinkSelected: t.link?.rest ?? base.colorBrandForegroundLinkSelected,
    colorNeutralForeground2BrandHover: t.icon?.hover ?? base.colorNeutralForeground2BrandHover,
    colorNeutralForeground2BrandPressed:
      t.icon?.pressed ?? base.colorNeutralForeground2BrandPressed,
    colorBrandBackground: t.brand.background,
    colorBrandBackgroundHover: t.brand.hover,
    colorBrandBackgroundPressed: t.brand.pressed,
    colorBrandForeground1: t.brand.foreground1,
    colorBrandForeground2: t.brand.foreground2,
    // A dark theme's checked switch and checkbox where `background` misses 3:1 (themeList.ts, "A
    // CHECKED SWITCH"), and its brand stroke (themeList.ts, "THE BRAND STROKE"): the same colours,
    // unless the theme states a stroke of its own; a theme with neither (every light one) keeps
    // its own.
    colorCompoundBrandBackground: t.brand.compound ?? t.brand.background,
    colorCompoundBrandBackgroundHover: t.brand.compoundHover ?? t.brand.hover,
    colorCompoundBrandBackgroundPressed: t.brand.compoundPressed ?? t.brand.pressed,
    colorCompoundBrandStroke: t.brand.stroke ?? t.brand.compound ?? t.brand.background,
    colorCompoundBrandStrokeHover: t.brand.compoundHover ?? base.colorCompoundBrandStrokeHover,
    colorCompoundBrandStrokePressed:
      t.brand.strokePressed ?? t.brand.compoundPressed ?? base.colorCompoundBrandStrokePressed,
    colorCompoundBrandForeground1: t.brand.foreground1,
    // The filter chips' named appearances, as tokens of the same theme (see chipToken).
    ...Object.fromEntries(CHIP_APPEARANCES.map((a) => [chipToken(a), t.chips[a]])),
    ...(t.card
      ? { colorNeutralBackgroundAlpha: t.card, colorNeutralBackgroundAlpha2: t.card }
      : {}),
  };
  // The surface roles, as tokens of the same theme (see roleToken), read from what is above.
  const theme: ToolkitFluentTheme = {
    ...fluent,
    ...resolveRoles(t, fluent, tonalRamp(t.brand.background)),
  };
  built.set(t.id, theme);
  return theme;
}

// A deck is a room of its own and its stage is always dark, whatever the page
// is wearing -- so it asks for a theme by name, not for "the current one".
export const darkTheme: ToolkitFluentTheme = fluentThemeFor(themeById("aurora")!);

// The deck PLAYER's theme (modules/deck/engine: DeckPlayer's default, and the notes popout's):
// Fluent's plain webDarkTheme, because the player is the one application shared between hosts and
// no host's brand follows a deck in -- with one link state moved. A link the player draws outside
// the bubbles (an issue popover's "Open on GitHub") sits on colorNeutralBackground1, #292929; an
// issue number inside a bubble takes the bubble's light-theme tokens instead (stage/cast.tsx).
// Rest (#479ef5, 5.18:1) and hover (#62abf5, 6.00:1) pass there as Fluent ships them; pressed
// (#2886de) is 3.85:1. The value is found as a theme's `link` is (themeList.ts, "A LINK"): its
// hue and saturation, HSL lightness raised until it clears 4.5:1, still darker than rest, so the
// dark order holds -- hover lighter than rest, rest lighter than pressed.
// DeckPlayer.theme.test.ts measures all three states.
export const DECK_PLAYER_THEME: Theme = {
  ...webDarkTheme,
  // #4395e2 on #292929: 4.60:1 (webDarkTheme's #2886de: 3.85:1).
  colorBrandForegroundLinkPressed: "#4395e2",
};

export const noiseSvgUrl =
  `data:image/svg+xml,` +
  encodeURIComponent(
    `<svg viewBox='0 0 50 50' xmlns='http://www.w3.org/2000/svg'>` +
      `<filter id='noiseFilter'>` +
      `<feTurbulence type='fractalNoise' baseFrequency='0.65' numOctaves='3' stitchTiles='stitch'/>` +
      `</filter>` +
      `<rect width='100%' height='100%' filter='url(#noiseFilter)'/>` +
      `</svg>`,
  );
