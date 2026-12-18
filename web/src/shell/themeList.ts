// The themes, as data. A theme here is like a Face: not a setting to get right
// but a mood to pick -- "sometimes I want something different". So there is a
// flat list of NAMED themes, each one either dark or light, and no "Auto": you
// choose by where you are sitting (the basement, the office), not by what the
// operating system says.
//
// Two KINDS, because both are wanted:
//   glass -- translucent cards over a gradient and paper grain. The look the
//            Toolkit has had from the start.
//   flat  -- opaque cards on a plain page. Functional, classic, and the right
//            answer on a projector or a bad monitor.
//
// No import from Fluent here, on purpose. useCurrentTheme reads this file, and
// that hook is pulled into vite-node by the deck voice-bake, outside a browser.
// shell/theme.ts turns one of these records into a Fluent theme.
//
// ADDING A THEME is adding a record. Check three things by eye: white text on
// `brand.background` (the primary button), `brand.foreground1` on the card
// (links), and the logo's word over `logo` (the face blob). `brand.hover` is not picked:
// it is the midpoint of `background` and `pressed`, so hover is darker than rest in
// every theme and white on it holds AA. A dark theme also states `brand.compoundHover`,
// the hover of a checked switch, checkbox or slider, which keeps Fluent's dark-ramp
// direction and steps LIGHTER: their glyph is dark, so a darker hover would lose it.
// A light theme leaves it out, and those controls take `hover`. And one by number:
// `brand.foreground2` is a tint badge's text, on the ramp's palest step in a
// light theme and its darkest in a dark one -- 4.5:1 at the badge's 10px, which
// themeList.test.ts holds for every record. Fluent's own order is the
// safe one: foreground2 a step DARKER than foreground1 in a light theme, a
// step LIGHTER in a dark one. And `chips`, the filter chips' four named colours, which
// the same test holds to 4.5:1 on the page and the card, and well apart from each other.
//
// A LINK is Fluent's colorBrandForegroundLink, drawn straight on the page and on a card face
// (colorNeutralBackground1: an agenda tile, a popover), and the ramp's step for it is a
// lightness, not a contrast: on a gradient it can sit far under AA where the page is darkest
// (or, in a dark theme, lightest). themeList.test.ts measures every link state on every point of
// the page -- its colour, each gradient stop painted over it, an opaque card -- and on the card
// face, and where a state fails, `link` overrides it. The value is found, not chosen: the ramp step's
// own hue and saturation, its HSL lightness moved one point at a time away from the page
// (darker on a light theme, lighter on a dark one) until the worst point clears 4.5:1, and no
// further -- except that hover and pressed keep their order around rest (on light, rest lighter
// than hover lighter than pressed; on dark, hover lighter than rest lighter than pressed), each a
// point past its neighbour where the smallest pass would meet it. A state that passes is left alone.
//
// A WARNING mark -- the System page's Environment panel draws a tracker that did not answer, or
// refused the sign-in, as a warning, not an error: its card's dot and the summary's round mark
// are Fluent's colorStatusWarningForeground1 -- is a non-text mark, so its bar is 3:1 against the
// TILE at its worst point: the tile's own fill (colorNeutralBackgroundAlpha, translucent on glass)
// painted over the page colour and each gradient stop at its alpha. themeList.test.ts holds every
// theme to it. Measured, with Fluent's token in every theme and no override needed:
//   Seaglass   #bc4b09  3.36:1, worst on the 50% white tile over the lilac stop (#d9cdf1)
//   Office     #bc4b09  5.06:1 on the white card (#ffffff)
//   Basement   #faa06b  7.69:1 on the card (#232326)
//   Aurora     #faa06b  7.13:1 on the tile over the blue stop (#182b3a)
//   Zen Temple #faa06b  8.33:1 on the lacquer card over the page (#261a0e)
// The summary's `!` is colorNeutralForegroundInverted on that fill: white, 5.06:1, on light; #242424,
// 7.62:1, on dark. Were a theme to fall short, the fix is the LINK's: the token's hue and saturation,
// its HSL lightness walked away from the tile until the worst point clears 3:1, set as a per-theme
// field that feeds colorStatusWarningForeground1 in theme.ts -- and not before a theme needs it.
//
// A CHECKED SWITCH or checkbox in a dark theme is Fluent's colorCompoundBrandBackground (on hover,
// `brand.compoundHover`; pressed, `brand.compoundPressed`) with a dark thumb or mark on it,
// colorNeutralForegroundInverted (#242424). WCAG asks 3:1 of a control's parts, twice over: the
// thumb on the track, and the track on what it sits on -- a card at every point of the page (the
// card painted over the page colour and over each gradient stop), and Fluent's opaque surface,
// colorNeutralBackground1 (#292929), which a dialog is drawn on. themeList.test.ts measures both,
// at rest, on hover and pressed, in every dark theme; where `brand.background` fails,
// `brand.compound` overrides the rest. Found the way a link is: `background`'s own hue and
// saturation, its HSL lightness raised one point at a time until both pairs clear 3:1, and no
// further -- lighter helps both, because the thumb is dark and so is the card. Where rest moves,
// hover keeps the step it had above rest: its own hue and saturation, at the new rest's HSL
// lightness plus the points the old hover stood above the old rest (themeList.test.ts holds those
// offsets as they were) -- so a hover never collapses onto rest or turns darker. Pressed is a
// moment under the pointer, but a control that disappears there is still hard to see, so
// `brand.compoundPressed` is found from `pressed` the same way: its own hue and saturation, at the
// HSL lightness offset it stood from rest (themeList.test.ts holds those offsets as they were),
// raised one point at a time until both pairs clear 3:1, and no further. Rest sits close to 3:1, so
// a pressed that clears it lands near rest's own lightness. colorBrandBackground and
// colorBrandBackgroundPressed (the primary button) keep their colours.
//
// THE BRAND STROKE in a dark theme -- a selected tab's indicator, a checked radio's ring, a mixed
// checkbox's border, a focused input's underline (Fluent's colorCompoundBrandStroke and its hover
// and pressed) -- takes the compound colours, so "on" is the same accent everywhere. It stands on
// the same backdrops as the track, and on the page itself: a tab strip is drawn on the page
// colour with each gradient stop over it, with no card between. Where compound misses 3:1 there,
// `brand.stroke` and `brand.strokePressed` override it, found the same way -- the compound
// colour's own hue and saturation, its HSL lightness raised until the darkest stop clears 3:1,
// and no further. Hover is left on compoundHover where that already passes, so hover stays
// lightest and pressed darkest. themeList.test.ts measures every state on every backdrop.

export type ThemeMode = "dark" | "light";

/** The named appearances of a filter chip (shared/FilterBadge.tsx), by SLOT and not by hue.
 *  A call site names a slot; each theme says what colour it is. `tabColorOne` is the theme's
 *  interactive colour -- its links, selected nav item and in-page tab strip -- and the default,
 *  so a row of one colour reads as the same kind of control. `tabColorTwo` to `tabColorFour`
 *  are for rows that group by colour, where several appear together. */
export const CHIP_APPEARANCES = [
  "tabColorOne",
  "tabColorTwo",
  "tabColorThree",
  "tabColorFour",
] as const;
export type ChipAppearance = (typeof CHIP_APPEARANCES)[number];
export type ChipColours = Record<ChipAppearance, string>;

/** The name a chip appearance has on the Fluent theme (`toolkitChipTabColorOne`), which Fluent's
 *  provider writes out as a CSS custom property of the same name, so a chip reads its
 *  colour from whichever theme it is drawn under. */
export function chipToken(a: ChipAppearance): string {
  return `toolkitChip${a[0].toUpperCase()}${a.slice(1)}`;
}

/** What a theme declares for its chips: the three grouping colours, once, in its own palette.
 *  Slot one is not here -- `defineTheme` takes it from `brand.foreground1`, so it cannot drift
 *  from the colour the theme's links and tab strip use. Each is held to 4.5:1 on the theme's page
 *  and card and well apart from the others by themeList.test.ts: light tones on a dark page,
 *  deep tones on a light one. */
export type TabColors = [two: string, three: string, four: string];

type ThemeInput = Omit<ToolkitTheme, "chips"> & { tabColors: TabColors };

function defineTheme({ tabColors, ...t }: ThemeInput): ToolkitTheme {
  const [two, three, four] = tabColors;
  return {
    ...t,
    chips: {
      tabColorOne: t.brand.foreground1,
      tabColorTwo: two,
      tabColorThree: three,
      tabColorFour: four,
    },
  };
}

export interface ToolkitTheme {
  id: string;
  name: string;
  mode: ThemeMode;
  kind: "glass" | "flat";
  /** One line for the picker: what it is like, not what it is made of. */
  blurb: string;
  /** The document's background. `image` is "none" for a flat theme. */
  page: { color: string; image: string };
  /** Opacity of the paper grain over the page. 0 is none. */
  grain: number;
  /** The blob behind the logo's face. */
  logo: string;
  /** What a card is made of. Absent: Fluent's own translucent alpha. */
  card?: string;
  brand: {
    background: string;
    hover: string;
    /** A dark theme's checked switch and checkbox at rest, where `background` misses 3:1 (Fluent's
     *  colorCompoundBrandBackground). Absent: `background`, which already passes. See "A CHECKED
     *  SWITCH" above. */
    compound?: string;
    /** A dark theme's checked switch, checkbox and slider on hover. Absent: `hover`. */
    compoundHover?: string;
    /** A dark theme's checked switch, checkbox and slider while pressed (Fluent's
     *  colorCompoundBrandBackgroundPressed). Absent: `pressed`. See "A CHECKED SWITCH" above. */
    compoundPressed?: string;
    /** A dark theme's brand stroke at rest where `compound` misses 3:1 on the page (Fluent's
     *  colorCompoundBrandStroke). Absent: `compound`. See "THE BRAND STROKE" above. */
    stroke?: string;
    /** The same, pressed (colorCompoundBrandStrokePressed). Absent: `compoundPressed`. */
    strokePressed?: string;
    pressed: string;
    foreground1: string;
    foreground2: string;
  };
  /** A link's colour where the brand ramp's own step misses AA on this theme's page (Fluent's
   *  colorBrandForegroundLink and its hover and pressed; selected follows rest). Absent, or a
   *  state left out: the ramp's step, which already passes. See "A LINK" above. */
  link?: { rest?: string; hover?: string; pressed?: string };
  /** A subtle button's icon -- a row menu's three dots -- while hovered or held open, where the
   *  brand ramp's own step sits on the button's fill (Fluent's colorNeutralForeground2BrandHover
   *  and colorNeutralForeground2BrandPressed). Absent, or a state left out: the ramp's step.
   *  themeList.test.ts holds every theme to 3:1 against the fill. */
  icon?: { hover?: string; pressed?: string };
  /** What each chip slot is, in this theme: the selected chip's border. Built by `defineTheme`. */
  chips: ChipColours;
}

export const THEMES: ToolkitTheme[] = [
  defineTheme({
    id: "atlantis",
    name: "Atlantis",
    mode: "dark",
    kind: "glass",
    blurb: "Deep water. Blue into teal.",
    page: {
      color: "#0e171f",
      image: "linear-gradient(33deg, #0f766e52 0%, #0f548c8a 55%, #1e3a8a70 100%)",
    },
    grain: 0.45,
    logo: "rgba(34, 211, 238, 0.38)",
    brand: {
      background: "#0e7490",
      hover: "#126982",
      // Rest, thumb on track 3.36, track on the dialog surface 3.15 (#0e7490 was 2.90 and 2.72).
      // Hover L39.4, rest's L33.9 plus the 5.5 it stood above rest before (#0891b2's hue and
      // saturation): thumb on track 4.88, track on the dialog surface 4.57.
      compound: "#0f7f9e",
      compoundHover: "#099dc0",
      // Pressed L36.1, rest's L33.9 less the 6.9 it stood below rest, raised 9 points (#155e75's
      // hue and saturation): thumb on track 3.30, track on the dialog surface 3.09 (#155e75 was
      // 2.14 and 2.00).
      compoundPressed: "#1c7d9c",
      // Stroke, #0f7f9e's hue and saturation at L38.1 (was L33.9): on the page over the
      // #0f548c8a stop 3.23, card 3.97, dialog 3.87 (#0f7f9e was 2.62 there). Pressed, #1c7d9c's
      // at L39.9 (was L36.1): 3.05, 3.76, 3.66 (#1c7d9c was 2.57). Hover stays compoundHover, 3.80.
      stroke: "#118fb2",
      strokePressed: "#1f8aac",
      pressed: "#155e75",
      foreground1: "#67e8f9",
      foreground2: "#22d3ee",
    },
    link: { pressed: "#18aed8" },
    tabColors: ["#f0abfc", "#86efac", "#fcd34d"],
  }),
  defineTheme({
    id: "aurora",
    name: "Aurora",
    mode: "dark",
    kind: "glass",
    blurb: "Violet sky with a green edge. The showy one.",
    page: {
      color: "#1f1f1f",
      image: "linear-gradient(33deg, #5a25c147 0%, #0f548c8a 62%, #10b9812e 100%)",
    },
    grain: 0.45,
    logo: "rgba(129, 140, 248, 0.45)",
    brand: {
      background: "#4F46E5",
      hover: "#493fd8",
      // Rest, thumb on track 3.32, track on the card over the #0f548c8a stop 3.10 (#4F46E5 was 2.47
      // and 2.31). Hover L72.7, rest's L64.7 plus the 8.0 it stood above rest before (#6366F1's
      // hue and saturation): thumb on track 4.73, track on the card over that stop 4.43.
      compound: "#6961e9",
      compoundHover: "#7f82f4",
      // Pressed L61.6, rest's L64.7 less the 14.1 it stood below rest, raised 11 points (#4338CA's
      // hue and saturation): thumb on track 3.29, track on the card over the #0f548c8a stop 3.07
      // (#4338CA was 1.96 and 1.84).
      compoundPressed: "#6d64d6",
      // Stroke, #6961e9's hue and saturation at L70.1 (was L64.7): on the page over the
      // #0f548c8a stop 3.21, card 4.05, dialog 4.06 (#6961e9 was 2.45 there). Pressed, #6d64d6's
      // at L66.6 (was L61.6): 3.08, 3.89, 3.90 (#6d64d6 was 2.43). Hover stays compoundHover, 3.50.
      stroke: "#8079ec",
      strokePressed: "#8078db",
      pressed: "#4338CA",
      foreground1: "#818CF8",
      foreground2: "#A5B4FC",
    },
    link: { rest: "#a4a0ee", hover: "#a9a6ed", pressed: "#9d99f0" },
    icon: { hover: "#a4a0ee", pressed: "#9d99f0" },
    tabColors: ["#34d399", "#f472b6", "#38bdf8"],
  }),
  defineTheme({
    id: "basement",
    name: "Basement",
    mode: "dark",
    kind: "flat",
    blurb: "Plain charcoal and one warm lamp. Easy at night.",
    page: { color: "#19191b", image: "none" },
    grain: 0,
    logo: "rgba(245, 158, 11, 0.50)",
    card: "#232326",
    brand: {
      // Mauve: a brand that is no status colour; the lamp stays amber in the logo alone.
      background: "#94336a",
      hover: "#872e60",
      // The checked control's colours, walked up from the background in HSL lightness with its
      // hue and saturation until 3:1 holds. Rest L50.4: thumb on track 3.22, track on the dialog
      // surface 3.02. Hover L54.3, 3.9 above rest: 3.65 and 3.42.
      compound: "#be4389",
      compoundHover: "#c35292",
      // Pressed L50.2, the pressed colour's (#7a2957's) hue and saturation raised only as far as
      // 3:1 needs: thumb on track 3.20, track on the dialog surface 3.00.
      compoundPressed: "#bf4189",
      pressed: "#7a2957",
      foreground1: "#f2b3d3",
      foreground2: "#e68bb8",
    },
    link: { rest: "#f2b3d3", hover: "#f6cae0", pressed: "#e68bb8" },
    icon: { hover: "#f2b3d3", pressed: "#e68bb8" },
    tabColors: ["#fb7185", "#86efac", "#7dd3fc"],
  }),
  defineTheme({
    id: "seaglass",
    name: "Seaglass",
    mode: "light",
    kind: "glass",
    blurb: "Teal washing into lilac.",
    page: {
      color: "#ffffff",
      image: "linear-gradient(210deg, #34c5b845 0%, #5a25c175 100%)",
    },
    grain: 1,
    logo: "#c4768a",
    brand: {
      background: "#0F766E",
      hover: "#106a64",
      pressed: "#115E59",
      foreground1: "#0F766E",
      foreground2: "#115E59",
    },
    link: { rest: "#0b423d", hover: "#0b3c38", pressed: "#0d3532" },
    icon: { hover: "#0F766E", pressed: "#115E59" },
    tabColors: ["#6d28d9", "#be185d", "#a16207"],
  }),
  defineTheme({
    id: "sunny",
    name: "Sunny",
    mode: "light",
    kind: "glass",
    blurb: "Warm cream, late-afternoon light.",
    page: {
      color: "#fffaf0",
      image: "linear-gradient(200deg, #fde68a70 0%, #fdba7452 50%, #fda4af5c 100%)",
    },
    grain: 1,
    logo: "#f4a533",
    brand: {
      // Plum: a dusk brand that is no status colour; the sun stays amber in the logo alone.
      background: "#86198f",
      hover: "#7b1a82",
      pressed: "#701a75",
      foreground1: "#86198f",
      foreground2: "#701a75",
    },
    tabColors: ["#b45309", "#0f766e", "#4338ca"],
  }),
  defineTheme({
    id: "office",
    name: "Office",
    mode: "light",
    kind: "flat",
    blurb: "Paper and one teal accent. Fine on a shared screen.",
    page: { color: "#f3f2f1", image: "none" },
    grain: 0,
    logo: "#7dd3c8",
    card: "#ffffff",
    brand: {
      background: "#0F766E",
      hover: "#106a64",
      pressed: "#115E59",
      foreground1: "#0F766E",
      foreground2: "#115E59",
    },
    link: { rest: "#147b72" },
    icon: { hover: "#0F766E", pressed: "#115E59" },
    tabColors: ["#1d4ed8", "#6d28d9", "#b43c0b"],
  }),
];

/**
 * The SKIN themes -- what a granted skin dresses the whole product in
 * (docs/modules/lounge.md, "The Skins dialog, and the grant"). Not in THEMES on purpose:
 * they are not pickable, they are WORN -- the Lounge grants one and the
 * shell wears it, theme included, until the room takes it back. Each is the
 * house theme shape derived from its scene's own palette, dark by nature (a
 * lamp over dark water, a temple at dusk), with a night-glass `card` so the
 * scene glows through at full strength and the SURFACES carry legibility --
 * no scrim dials the background back.
 */
export const SKIN_THEMES: Record<"temple" | "tank", ToolkitTheme> = {
  temple: defineTheme({
    id: "skin-temple",
    name: "Zen Temple",
    mode: "dark",
    kind: "glass",
    blurb: "Worn by the Lounge. Lacquer, gilt and incense jade.",
    page: { color: "#251c10", image: "none" },
    grain: 0.35,
    logo: "rgba(233, 200, 122, 0.4)",
    // Dark lacquered wood -- the altar's own material, same rule as the
    // tank's cabinet below.
    card: "rgba(38, 25, 13, 0.72)",
    brand: {
      background: "#a53030",
      hover: "#902a2a",
      // Rest, thumb on track 3.25, track on the dialog surface 3.04 (#a53030 was 2.27 and 2.12).
      // Hover L58.8, rest's L52.7 plus the 6.1 it stood above rest before (#b84a3c's hue and
      // saturation): thumb on track 4.36, track on the dialog surface 4.09 (#b84a3c was 3.02 and
      // 2.83).
      compound: "#c94444",
      compoundHover: "#cb6d61",
      // Pressed L52.4, rest's L52.7 less the 21.4 it stood below rest, raised 21 points (#7c2424's
      // hue and saturation): thumb on track 3.21, track on the dialog surface 3.01 (#7c2424 was
      // 1.58 and 1.48).
      compoundPressed: "#c84343",
      pressed: "#7c2424",
      foreground1: "#e9c87a",
      foreground2: "#e8d9b0",
    },
    link: { rest: "#d37777", hover: "#d37d7d", pressed: "#d57474" },
    // The gilt, and a step deeper: 7.26:1 on the hover surface, 6.88:1 pressed.
    icon: { hover: "#e9c87a", pressed: "#d9b45e" },
    tabColors: ["#e8786a", "#6fcf97", "#8fb4e8"],
  }),
  tank: defineTheme({
    id: "skin-tank",
    name: "Fish Tank",
    mode: "dark",
    kind: "glass",
    blurb: "Worn by the Lounge. A night room lit by its own lamp.",
    page: { color: "#0d0b16", image: "none" },
    grain: 0.35,
    logo: "rgba(127, 212, 192, 0.4)",
    // Nordic WOOD, not night glass (the owner: "containers pick up nordic wood
    // panels") -- the tank stands on a cabinet, and the cards are its
    // furniture. This token carries the TONE; the panel treatment itself
    // (grain, bevel) needs a backgroundImage the card token cannot hold, and
    // is the first item of the hand-tuning pass with the owner.
    card: "rgba(46, 33, 21, 0.72)",
    brand: {
      background: "#147d70",
      hover: "#126e63",
      // Rest, thumb on track 3.27, track on the dialog surface 3.06 (#147d70 was 3.10 and 2.91).
      // Hover L34.1, rest's L29.4 plus the 4.7 it stood above rest before (#189183's hue and
      // saturation): thumb on track 4.21, track on the dialog surface 3.94.
      compound: "#158174",
      compoundHover: "#199587",
      // Pressed L29.6, rest's L29.4 less the 7.8 it stood below rest, raised 8 points (#0f5f56's
      // hue and saturation): thumb on track 3.32, track on the dialog surface 3.11 (#0f5f56 was
      // 2.06 and 1.93).
      compoundPressed: "#158276",
      pressed: "#0f5f56",
      foreground1: "#7fd4c0",
      foreground2: "#8fe8cc",
    },
    tabColors: ["#f0a35e", "#b79cf0", "#f08aa8"],
  }),
};

/** What a browser that has never chosen shows: by the system, once. */
export const FIRST_DARK = "atlantis";
export const FIRST_LIGHT = "seaglass";

// What the key held before themes had names.
const LEGACY: Record<string, string> = { dark: "aurora", light: "seaglass" };

export function themeById(id: string | null | undefined): ToolkitTheme | undefined {
  if (!id) return undefined;
  return THEMES.find((t) => t.id === (LEGACY[id] ?? id));
}
