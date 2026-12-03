// The product's accent: ONE key colour, and everything else read from it. This
// file is the one place it is typed, and two places read it: the landing page
// (landing/Landing.tsx) and the wordmark's DEFAULT blob (shared/Wordmark.tsx),
// so changing ACCENT_KEY changes the landing page's face, call to action and
// dots, and the default mark, together. The app's named themes do NOT read it:
// each keeps its own accent (shell/themeList.ts), and the app's logo wears the
// theme's blob, not this one. accent.test.ts holds the rest of src/ to that:
// no ramp hex typed anywhere else, and no theme reading this file.
//
// No import from Fluent, on purpose: the landing page and the wordmark are
// drawn without Fluent, and this file keeps them that way.

import { hexToRgb, oklchToHex, toOklch } from "./oklch";

/** The key: rose. It is the ramp's 80, the step Fluent's Theme Designer puts a key colour at. */
export const ACCENT_KEY = "#c0285e";

export const RAMP_STEPS = [
  10, 20, 30, 40, 50, 60, 70, 80, 90, 100, 110, 120, 130, 140, 150, 160,
] as const;
export type RampStep = (typeof RAMP_STEPS)[number];
/** Fluent's BrandVariants, by shape: sixteen steps, dark at 10 and light at 160. */
export type Ramp = Record<RampStep, string>;

// ---------------------------------------------------------------------------
// The ramp, GENERATED from the key -- never a step edited by hand. The method
// is the Theme Designer's in outline: the key sits at 80, the steps below it
// walk down to a near-black and the steps above it up to a near-white, the
// colour easing off toward both ends and its hue turning a little as it goes.
// It is worked in OKLCH, where a step of lightness looks like a step, and a
// colour outside sRGB loses chroma until it fits rather than being clipped.
// Wine is not a second key: it is this ramp's deep end.

/** OKLab lightness at 10 and at 160. */
const DEEP_L = 0.25;
const PALE_L = 0.985;
/** Above the key the lightness rises fast and then settles (1 is a straight line). */
const PALE_EASE = 1.25;
/** The share of the key's chroma both ends keep, and how fast each side gives the rest up. */
const CHROMA_FLOOR = 0.15;
const DEEP_FADE = 0.8;
const PALE_FADE = 0.4;
/** How far the hue turns by either end, in degrees: the ends lean cooler. */
const HUE_TURN = -18;

const KEY_STEP = 80;

/** The sixteen-step ramp for a key colour, the key itself at 80. */
export function accentRamp(key: string): Ramp {
  const [keyL, keyC, keyH] = toOklch(key);
  const ramp = {} as Ramp;
  for (const step of RAMP_STEPS) {
    if (step === KEY_STEP) {
      ramp[step] = key.toLowerCase();
      continue;
    }
    const deep = step < KEY_STEP;
    // How far from the key toward this side's end, 0..1.
    const t = deep ? (KEY_STEP - step) / (KEY_STEP - 10) : (step - KEY_STEP) / (160 - KEY_STEP);
    const L = deep
      ? keyL + (DEEP_L - keyL) * t
      : keyL + (PALE_L - keyL) * (1 - (1 - t) ** PALE_EASE);
    const C =
      keyC * (CHROMA_FLOOR + (1 - CHROMA_FLOOR) * (1 - t) ** (deep ? DEEP_FADE : PALE_FADE));
    ramp[step] = oklchToHex(L, C, keyH + HUE_TURN * Math.sqrt(t));
  }
  return ramp;
}

/** The product's ramp. */
export const ACCENT: Ramp = accentRamp(ACCENT_KEY);

// ---------------------------------------------------------------------------
// Where the accent shows, as steps of the ramp, per mode.
//   face    -- the blob behind the wordmark's o's. Wine on dark: the ramp's 40.
//              On light it is the deepest step under which a light theme's
//              dark ink still reads at AA (accent.test.ts computes it).
//   dot     -- the way-of-working dot, and the links beside it: the key on
//              light, 110 on dark.
//   button  -- the call to action: the key in both modes; hover and pressed
//              go deeper, so the text chosen for the key holds on all three.
//   tint    -- a tint's text, the palest (dark) or deepest (light) of them.
// The landing page is dark and wears the dark steps, as does the wordmark's
// default blob. The light steps are kept, held by accent.test.ts, for a light
// page that wears the accent; none does today.
export type AccentMode = "light" | "dark";

export const ACCENT_STEPS: Record<
  AccentMode,
  Record<"face" | "dot" | "button" | "hover" | "pressed" | "tint", RampStep>
> = {
  light: { face: 100, dot: 80, button: 80, hover: 70, pressed: 60, tint: 70 },
  dark: { face: 40, dot: 110, button: 80, hover: 70, pressed: 60, tint: 120 },
};

export interface AccentColors {
  face: string;
  dot: string;
  button: string;
  hover: string;
  pressed: string;
  tint: string;
}

export function accentFor(mode: AccentMode, ramp: Ramp = ACCENT): AccentColors {
  const s = ACCENT_STEPS[mode];
  return {
    face: ramp[s.face],
    dot: ramp[s.dot],
    button: ramp[s.button],
    hover: ramp[s.hover],
    pressed: ramp[s.pressed],
    tint: ramp[s.tint],
  };
}

/** The key with an alpha, for a wash of it (`#rrggbbaa`). */
export function accentWash(alpha: number, color: string = ACCENT_KEY): string {
  return `${color}${Math.round(alpha * 255)
    .toString(16)
    .padStart(2, "0")}`;
}

// ---------------------------------------------------------------------------
// Contrast, by WCAG 2's formula -- so a text colour on the accent is chosen
// by number and never assumed.

/** The text contrast WCAG AA asks of body text. */
export const AA_TEXT = 4.5;

export function relativeLuminance(hex: string): number {
  const [r, g, b] = hexToRgb(hex).map((v) => {
    const c = v / 255;
    return c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
  });
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

export function contrastRatio(a: string, b: string): number {
  const [hi, lo] = [relativeLuminance(a), relativeLuminance(b)].sort((x, y) => y - x);
  return (hi + 0.05) / (lo + 0.05);
}

/** Of a theme's text colours, the one that reads best on `fill`. */
export function readableOn(fill: string, candidates: readonly string[]): string {
  return candidates.reduce((best, c) =>
    contrastRatio(c, fill) > contrastRatio(best, fill) ? c : best,
  );
}
