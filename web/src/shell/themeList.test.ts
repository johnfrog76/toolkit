import fs from "node:fs";
import { createDarkTheme, createLightTheme } from "@fluentui/react-components";
import path from "node:path";
import {
  CHIP_APPEARANCES,
  chipToken,
  FIRST_DARK,
  FIRST_LIGHT,
  SKIN_THEMES,
  THEMES,
  themeById,
} from "./themeList";
import type { ToolkitTheme } from "./themeList";
import { brandRamp, fluentThemeFor } from "./theme";
import { THEME_ROLES, roleToken } from "./themeRoles";
import { AA_TEXT, contrastRatio } from "../shared/accent";
import { hexToRgb } from "../shared/oklch";

const EVERY_THEME: ToolkitTheme[] = [...THEMES, ...Object.values(SKIN_THEMES)];

function luminance(hex: string): number {
  const n = parseInt(hex.slice(1, 7), 16);
  const [r, g, b] = [(n >> 16) & 255, (n >> 8) & 255, n & 255].map((v) => {
    const c = v / 255;
    return c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
  });
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

/** A ramp step (`hsl(h s% l%)`, theme.ts) as the luminance of its RGB. */
function hslLuminance(hsl: string): number {
  const [h, s, l] = (/hsl\((\d+) (\d+)% (\d+)%\)/.exec(hsl) ?? []).slice(1).map(Number);
  const a = (s / 100) * Math.min(l / 100, 1 - l / 100);
  const f = (n: number) => {
    const k = (n + h / 30) % 12;
    return l / 100 - a * Math.max(-1, Math.min(k - 3, 9 - k, 1));
  };
  const hex =
    "#" +
    [f(0), f(8), f(4)]
      .map((v) =>
        Math.round(v * 255)
          .toString(16)
          .padStart(2, "0"),
      )
      .join("");
  return luminance(hex);
}

describe("themes", () => {
  it("is a flat list of named themes, some dark and some light", () => {
    expect(new Set(THEMES.map((t) => t.id)).size).toBe(THEMES.length);
    expect(THEMES.some((t) => t.mode === "dark")).toBe(true);
    expect(THEMES.some((t) => t.mode === "light")).toBe(true);
    // Both kinds are wanted: the translucent look, and functional classic.
    for (const mode of ["dark", "light"] as const) {
      const kinds = THEMES.filter((t) => t.mode === mode).map((t) => t.kind);
      expect(kinds).toEqual(expect.arrayContaining(["glass", "flat"]));
    }
  });

  it("a flat theme is opaque all the way down; a glass theme has a gradient", () => {
    for (const t of THEMES) {
      if (t.kind === "flat") {
        expect(t.page.image).toBe("none");
        expect(t.grain).toBe(0);
        expect(t.card).toMatch(/^#[0-9a-f]{6}$/i);
      } else {
        expect(t.page.image).toMatch(/gradient/);
      }
    }
  });

  // The one number that cannot be left to taste: white on the primary button.
  it("white text on every theme's primary button passes AA", () => {
    for (const t of THEMES) {
      const contrast = 1.05 / (luminance(t.brand.background) + 0.05);
      expect({ theme: t.id, ok: contrast >= 4.5 }).toEqual({ theme: t.id, ok: true });
    }
  });

  // Hover is the step between rest and pressed in every theme: darker than rest, so the white
  // label keeps its contrast at the moment someone is about to press the button.
  it("white text on every theme's hovered primary button passes AA, hover the midpoint of rest and pressed", () => {
    const rows = EVERY_THEME.map((t) => {
      const { background, hover, pressed } = t.brand;
      // Each channel is the mean of rest's and pressed's, to the nearest whole value.
      const [rest, down, mid] = [background, pressed, hover].map(hexToRgb);
      const midpoint = mid.every((v, i) => Math.abs(v - (rest[i] + down[i]) / 2) <= 0.5);
      return {
        theme: t.id,
        aa: contrastRatio("#ffffff", hover) >= AA_TEXT,
        // Rest, hover and pressed step darker in turn.
        steps: luminance(background) > luminance(hover) && luminance(hover) > luminance(pressed),
        midpoint,
      };
    });
    expect(rows).toEqual(
      rows.map(({ theme }) => ({ theme, aa: true, steps: true, midpoint: true })),
    );
  });

  // A tint badge (appearance="tint" color="brand") is colorBrandForeground2
  // on colorBrandBackground2, at 10px -- axe's color-contrast wants 4.5:1. It
  // failed in seaglass (3.35) and aurora (4.32) until their foreground2 moved.
  it("a brand tint badge's text passes AA on its background in every theme", () => {
    for (const t of THEMES) {
      const fluent = fluentThemeFor(t);
      const [hi, lo] = [
        luminance(fluent.colorBrandForeground2),
        hslLuminance(fluent.colorBrandBackground2),
      ].sort((x, y) => y - x);
      const contrast = (hi + 0.05) / (lo + 0.05);
      expect({ theme: t.id, ok: contrast >= 4.5 }).toEqual({ theme: t.id, ok: true });
    }
  });

  it("what the key held before themes had names still means a theme", () => {
    expect(themeById("dark")?.mode).toBe("dark");
    expect(themeById("light")?.mode).toBe("light");
    expect(themeById("no-such-theme")).toBeUndefined();
    expect(themeById(null)).toBeUndefined();
    expect(themeById(FIRST_DARK)?.mode).toBe("dark");
    expect(themeById(FIRST_LIGHT)?.mode).toBe("light");
  });

  it("the whole accent follows the theme, not five tokens of it", () => {
    const ramp = brandRamp("#94336a");
    expect(Object.keys(ramp)).toHaveLength(16);
    const basement = fluentThemeFor(themeById("basement")!);
    // Fluent's own blue is hue 206-212. A tinted badge must not be.
    expect(basement.colorBrandBackground2).not.toMatch(/^#0[0-9a-f]{5}$/i);
    expect(basement.colorBrandBackground2).toMatch(/^hsl\(32\d /); // mauve, hue in the 320s
    expect(basement.colorNeutralBackgroundAlpha).toBe("#232326");
    expect(fluentThemeFor(themeById("basement")!)).toBe(basement); // built once
  });

  // A checked switch, checkbox or slider draws a dark glyph on the compound token. A dark
  // theme keeps that hover LIGHTER than rest, as Fluent's dark ramp does, so the glyph is
  // not lost under the pointer; a light theme gives it the button's darker hover, where a
  // white thumb only gains.
  it("a dark theme's checked-control hover steps lighter than rest, a light theme's is the button's", () => {
    const rows = EVERY_THEME.map((t) => {
      const fluent = fluentThemeFor(t);
      const { background, compound, hover, compoundHover, pressed, compoundPressed } = t.brand;
      const rest = compound ?? background;
      return {
        theme: t.id,
        lighter:
          t.mode === "dark"
            ? compoundHover !== undefined && luminance(compoundHover) > luminance(rest)
            : compoundHover === undefined &&
              compound === undefined &&
              compoundPressed === undefined,
        token:
          fluent.colorCompoundBrandBackgroundHover === (compoundHover ?? hover) &&
          fluent.colorCompoundBrandBackground === rest &&
          fluent.colorCompoundBrandBackgroundPressed === (compoundPressed ?? pressed),
      };
    });
    expect(rows).toEqual(rows.map(({ theme }) => ({ theme, lighter: true, token: true })));
  });

  // Every named theme wears its OWN accent: the product's (shared/accent.ts)
  // is the landing page's and the wordmark's default, never a theme's. So a
  // theme changes only on purpose. fixtures/themes-364.json is the themes as
  // rendered when the filter chips' colours joined them (#364), with the brand
  // hovers since stepped darker than rest, a dark theme's compoundHover and its brand
  // stroke: every theme's record and the whole Fluent theme fluentThemeFor() made of it, the six
  // named themes and the two skins, written by a throwaway jest test that
  // JSON.stringify'd `{ record: t, fluent: fluentThemeFor(t) }` for each. It
  // replaced themes-93d9d88.json (the 1.4.0 themes, before the one-accent
  // change), whose every value it holds, plus `chips` and the four chip tokens.
  // A theme that changes on purpose regenerates the fixture the same way and
  // says so in its commit. The surface roles (themeRoles.ts) are derived tokens
  // added beside the fixture's, so they are compared without, and every token
  // the fixture holds is still exactly as it was.
  it("every theme renders exactly as the fixture says, chips included", () => {
    const before = JSON.parse(
      fs.readFileSync(path.join(__dirname, "fixtures", "themes-364.json"), "utf8"),
    ) as Record<string, { record: unknown; fluent: unknown }>;
    expect(EVERY_THEME.map((t) => t.id)).toEqual(Object.keys(before));
    for (const t of EVERY_THEME) {
      expect({ id: t.id, record: JSON.parse(JSON.stringify(t)) }).toEqual({
        id: t.id,
        record: before[t.id].record,
      });
      // The surface roles (#701) are new tokens beside these and change none of them, so the
      // theme is compared with its role tokens taken off; themeRoles.test.ts holds the roles.
      const roles = new Set<string>(THEME_ROLES.map(roleToken));
      const unchanged = Object.fromEntries(
        Object.entries(fluentThemeFor(t)).filter(([k]) => !roles.has(k)),
      );
      expect({ id: t.id, fluent: JSON.parse(JSON.stringify(unchanged)) }).toEqual({
        id: t.id,
        fluent: before[t.id].fluent,
      });
      // The four appearances, in all eight themes, on the record and on the Fluent theme.
      const fluent = fluentThemeFor(t) as unknown as Record<string, string>;
      for (const a of CHIP_APPEARANCES) expect(fluent[chipToken(a)]).toBe(t.chips[a]);
    }
  });

  it("no named theme reads the product's accent", () => {
    for (const file of ["themeList.ts", "theme.ts"]) {
      const src = fs.readFileSync(path.join(__dirname, file), "utf8");
      expect({ file, imports: /shared\/accent/.test(src) }).toEqual({ file, imports: false });
    }
  });
});

describe("a link on a card face", () => {
  // A link drawn on a card face (colorNeutralBackground1) -- an agenda tile's issue ref, a
  // popover's "Open on GitHub" -- wears the same link tokens as one on the page. The face is
  // opaque, and in a dark theme it is lighter than the page, so it is measured on its own.
  it.each(EVERY_THEME.map((t) => [t.id, t] as const))(
    "%s: rest, hover and pressed clear AA on the card face",
    (_id, t) => {
      const f = fluentThemeFor(t);
      const face = f.colorNeutralBackground1;
      for (const state of [
        "colorBrandForegroundLink",
        "colorBrandForegroundLinkHover",
        "colorBrandForegroundLinkPressed",
      ] as const) {
        const ratio = contrastRatio(asHex(f[state]), face);
        expect({ state, link: f[state], face, ok: ratio >= AA_TEXT }).toEqual({
          state,
          link: f[state],
          face,
          ok: true,
        });
      }
    },
  );
});

/** A colour as `#rrggbb`: a hex as it is, a ramp step (`hsl(h s% l%)`, theme.ts) converted. */
function asHex(colour: string): string {
  const hsl = /hsl\((\d+) (\d+)% (\d+)%\)/.exec(colour);
  if (!hsl) return colour.slice(0, 7);
  const [h, s, l] = hsl.slice(1).map(Number);
  const a = (s / 100) * Math.min(l / 100, 1 - l / 100);
  const f = (n: number) => {
    const k = (n + h / 30) % 12;
    return l / 100 - a * Math.max(-1, Math.min(k - 3, 9 - k, 1));
  };
  return (
    "#" +
    [f(0), f(8), f(4)]
      .map((v) =>
        Math.round(v * 255)
          .toString(16)
          .padStart(2, "0"),
      )
      .join("")
  );
}

/** Every colour a theme's page shows under text: its colour, each stop of its gradient as
 *  painted over that colour (App.tsx puts the image on the page colour), and the card where
 *  it is an opaque hex. The lowest ratio over these is the worst a link can sit on. */
function pageBackdrops(t: ToolkitTheme): { at: string; hex: string }[] {
  const base = parseInt(t.page.color.slice(1, 7), 16);
  const baseRgb = [(base >> 16) & 255, (base >> 8) & 255, base & 255];
  const stops = [...t.page.image.matchAll(/#[0-9a-f]{6}(?:[0-9a-f]{2})?/gi)].map(([stop]) => {
    const n = parseInt(stop.slice(1, 7), 16);
    const alpha = stop.length === 9 ? parseInt(stop.slice(7, 9), 16) / 255 : 1;
    const rgb = [(n >> 16) & 255, (n >> 8) & 255, n & 255].map((v, i) =>
      Math.round(v * alpha + baseRgb[i] * (1 - alpha)),
    );
    return {
      at: `stop ${stop}`,
      hex: "#" + rgb.map((v) => v.toString(16).padStart(2, "0")).join(""),
    };
  });
  return [
    { at: `page ${t.page.color}`, hex: t.page.color },
    ...stops,
    ...(t.card && /^#[0-9a-f]{6}$/i.test(t.card) ? [{ at: `card ${t.card}`, hex: t.card }] : []),
  ];
}

describe("a link on the page", () => {
  // Fluent's Link paints colorBrandForegroundLink, and its hover and pressed steps, straight
  // on the page -- the Home foot's Tips line and "What is ToolKit?" among others. The ramp's own
  // link steps sat under AA there in most themes: Seaglass's teal on its lilac corner, Aurora's
  // indigo on its dark blue. axe cannot see it, because it skips text over a gradient.
  const LINK_STATES = [
    "colorBrandForegroundLink",
    "colorBrandForegroundLinkHover",
    "colorBrandForegroundLinkPressed",
    "colorBrandForegroundLinkSelected",
  ] as const;

  it.each(EVERY_THEME.map((t) => [t.id, t] as const))(
    "%s: every link state clears AA on the worst point of its page",
    (_id, t) => {
      const f = fluentThemeFor(t);
      for (const state of LINK_STATES) {
        const worst = pageBackdrops(t)
          .map((bg) => ({ at: bg.at, ratio: contrastRatio(asHex(f[state]), bg.hex) }))
          .sort((x, y) => x.ratio - y.ratio)[0];
        expect({ state, link: f[state], ...worst, ok: worst.ratio >= AA_TEXT }).toEqual({
          state,
          link: f[state],
          ...worst,
          ok: true,
        });
      }
    },
  );

  // A link still answers the pointer: hover and pressed are not the resting colour.
  it.each(EVERY_THEME.map((t) => [t.id, t] as const))(
    "%s: a link's hover and pressed differ from its rest",
    (_id, t) => {
      const f = fluentThemeFor(t);
      const rest = asHex(f.colorBrandForegroundLink);
      expect(asHex(f.colorBrandForegroundLinkHover)).not.toBe(rest);
      expect(asHex(f.colorBrandForegroundLinkPressed)).not.toBe(rest);
    },
  );
});

/** The non-text minimum (WCAG 1.4.11): a control's parts, a status dot or an icon against
 *  what is around it. */
const NON_TEXT = 3;

/** Every colour a TILE shows under its status mark: the tile's own fill (Fluent's
 *  colorNeutralBackgroundAlpha, translucent on a glass theme, the opaque card on a flat
 *  one) painted over each point of the page -- its colour and each gradient stop as
 *  painted over that colour. The lowest ratio over these is the tile's worst point. */
function tileBackdrops(t: ToolkitTheme): { at: string; hex: string }[] {
  const fill = fluentThemeFor(t).colorNeutralBackgroundAlpha;
  const rgba = /rgba\((\d+), (\d+), (\d+), ([\d.]+)\)/.exec(fill);
  const [top, alpha] = rgba
    ? [[+rgba[1], +rgba[2], +rgba[3]], +rgba[4]]
    : [hexToRgb(fill.slice(0, 7)), 1];
  return pageBackdrops(t)
    .filter((bg) => !bg.at.startsWith("card"))
    .map((bg) => {
      const under = hexToRgb(bg.hex);
      const hex =
        "#" +
        top
          .map((v, i) =>
            Math.round(v * alpha + under[i] * (1 - alpha))
              .toString(16)
              .padStart(2, "0"),
          )
          .join("");
      return { at: bg.at, hex };
    });
}

/** A status mark's worst point on a theme's tiles: where it shows least against the tile. */
function worstOnTile(t: ToolkitTheme, mark: string): { at: string; bg: string; ratio: number } {
  return tileBackdrops(t)
    .map((bg) => ({ at: bg.at, bg: bg.hex, ratio: contrastRatio(asHex(mark), bg.hex) }))
    .sort((x, y) => x.ratio - y.ratio)[0];
}

describe("a warning mark on a tile", () => {
  // The Environment panel's tracker that did not answer, or refused the sign-in, is a warning:
  // its card's dot and the summary's mark are colorStatusWarningForeground1 (modules/ado/
  // EnvCard.tsx). Each is held to 3:1 against the tile at its worst point -- the tile's fill
  // over the page's least favourable stop (themeList.ts, "A WARNING").
  it.each(EVERY_THEME.map((t) => [t.id, t] as const))(
    "%s: the warning colour clears 3:1 on the worst point of a tile",
    (_id, t) => {
      const warning = fluentThemeFor(t).colorStatusWarningForeground1;
      const worst = worstOnTile(t, warning);
      expect({ warning, ...worst, ok: worst.ratio >= NON_TEXT }).toEqual({
        warning,
        ...worst,
        ok: true,
      });
    },
  );

  // The ratios themeList.ts records, as measured: a change to the token or a theme's page
  // moves one of these and says so here.
  it.each([
    ["seaglass", "stop #5a25c175", "#d9cdf1", 3.36],
    ["office", "page #f3f2f1", "#ffffff", 5.06],
    ["basement", "page #19191b", "#232326", 7.69],
    ["aurora", "stop #0f548c8a", "#182b3a", 7.13],
    ["skin-temple", "page #251c10", "#261a0e", 8.33],
  ])("%s: worst at %s, tile %s, %f:1", (id, at, bg, ratio) => {
    const t = EVERY_THEME.find((x) => x.id === id)!;
    const worst = worstOnTile(t, fluentThemeFor(t).colorStatusWarningForeground1);
    expect({ at: worst.at, bg: worst.bg, ratio: Number(worst.ratio.toFixed(2)) }).toEqual({
      at,
      bg,
      ratio,
    });
  });

  // The measure has teeth: Fluent's brighter warning fill (colorStatusWarningBackground3) is
  // under 3:1 on Seaglass's lilac corner, and the same check names it.
  it("a warning colour that falls short is caught", () => {
    const seaglass = themeById("seaglass")!;
    const short = fluentThemeFor(seaglass).colorStatusWarningBackground3;
    const worst = worstOnTile(seaglass, short);
    expect(worst.at).toBe("stop #5a25c175");
    expect(worst.ratio).toBeLessThan(NON_TEXT);
  });

  // The summary's `!` is drawn in colorNeutralForegroundInverted on the warning fill: white on
  // a light theme's deep orange, near-black on a dark theme's pale one.
  it.each(EVERY_THEME.map((t) => [t.id, t] as const))(
    "%s: the summary's ! clears 3:1 on the warning mark",
    (_id, t) => {
      const f = fluentThemeFor(t);
      const ratio = contrastRatio(
        asHex(f.colorNeutralForegroundInverted),
        asHex(f.colorStatusWarningForeground1),
      );
      expect({ ratio, ok: ratio >= NON_TEXT }).toEqual({ ratio, ok: true });
    },
  );
});

/** A colour as its RGB channels and alpha: `#rrggbb`, `#rrggbbaa` or `rgba(r, g, b, a)`. */
function channels(colour: string): [number[], number] {
  const m = /rgba?\((\d+),\s*(\d+),\s*(\d+)(?:,\s*([\d.]+))?\)/.exec(colour);
  if (m) return [[+m[1], +m[2], +m[3]], m[4] === undefined ? 1 : +m[4]];
  const n = parseInt(colour.slice(1, 7), 16);
  const alpha = colour.length === 9 ? parseInt(colour.slice(7, 9), 16) / 255 : 1;
  return [[(n >> 16) & 255, (n >> 8) & 255, n & 255], alpha];
}

/** `top` painted over the opaque `under`, as `#rrggbb`. */
function paintedOver(top: string, under: string): string {
  const [rgb, alpha] = channels(top);
  const [base] = channels(under);
  return (
    "#" +
    rgb
      .map((v, i) =>
        Math.round(v * alpha + base[i] * (1 - alpha))
          .toString(16)
          .padStart(2, "0"),
      )
      .join("")
  );
}

/** Every surface a checked control sits on in a theme: the card (Fluent's translucent alpha, or
 *  the theme's own) painted over each point of the page -- its colour and each gradient stop as
 *  painted over it -- and Fluent's opaque surface, colorNeutralBackground1, which a dialog is. */
function controlBackdrops(t: ToolkitTheme): { at: string; hex: string }[] {
  const f = fluentThemeFor(t);
  return [
    ...pageBackdrops({ ...t, card: undefined }).map((bg) => ({
      at: `card over ${bg.at}`,
      hex: paintedOver(f.colorNeutralBackgroundAlpha, bg.hex),
    })),
    { at: "surface colorNeutralBackground1", hex: f.colorNeutralBackground1 },
  ];
}

describe("a checked switch or checkbox in a dark theme", () => {
  // Fluent draws a checked switch's track and a checked checkbox's box in
  // colorCompoundBrandBackground (Hover on hover, Pressed while pressed), and the thumb or the
  // mark on it in colorNeutralForegroundInverted -- dark, in a dark theme. Both pairs need 3:1:
  // the thumb on the track, and the track on the card or dialog it sits on. Light themes draw a
  // white thumb on a darker track, and are not measured here.
  const DARK = EVERY_THEME.filter((t) => t.mode === "dark");
  const STATES = [
    "colorCompoundBrandBackground",
    "colorCompoundBrandBackgroundHover",
    "colorCompoundBrandBackgroundPressed",
  ] as const;

  /** The worst of the two pairs for one track colour in one theme. */
  function measure(t: ToolkitTheme, track: string) {
    const f = fluentThemeFor(t);
    const worst = controlBackdrops(t)
      .map((bg) => ({ at: bg.at, ratio: contrastRatio(track, bg.hex) }))
      .sort((x, y) => x.ratio - y.ratio)[0];
    return { thumb: contrastRatio(f.colorNeutralForegroundInverted, track), track: worst };
  }

  it.each(DARK.map((t) => [t.id, t] as const))(
    "%s: the thumb on the track and the track on its card clear 3:1, at rest, on hover and pressed",
    (_id, t) => {
      const f = fluentThemeFor(t);
      for (const state of STATES) {
        const { thumb, track } = measure(t, f[state]);
        expect({
          state,
          colour: f[state],
          thumb: thumb >= NON_TEXT,
          ...track,
          ok: track.ratio >= NON_TEXT,
        }).toEqual({
          state,
          colour: f[state],
          thumb: true,
          ...track,
          ok: true,
        });
      }
    },
  );

  // Hover keeps the step it had above rest. Fluent's dark ramp makes a checked control's hover
  // LIGHTER than rest, and each dark theme's hover stood some HSL points above its rest before rest
  // was raised for contrast; raising rest alone collapsed that step in Aurora (2 points) and turned
  // the Zen Temple's hover darker than its rest. So the hover a theme had then is kept here, and
  // the step from `brand.background` to it is the least a hover may stand above today's rest.
  const HOVER_BEFORE: Record<string, string> = {
    atlantis: "#0891b2",
    aurora: "#6366F1",
    // Mauve at the step amber's hover (#c2600c) stood above its rest (#b45309): 3.3 points.
    basement: "#a13773",
    "skin-temple": "#b84a3c",
    "skin-tank": "#189183",
  };

  /** A colour's HSL lightness, 0 to 100. */
  function hslLightness(colour: string): number {
    const [rgb] = channels(colour);
    return ((Math.max(...rgb) + Math.min(...rgb)) / 2 / 255) * 100;
  }

  it("every dark theme has the hover it stood on before rest was raised", () => {
    expect(Object.keys(HOVER_BEFORE).sort()).toEqual(DARK.map((t) => t.id).sort());
  });

  it.each(DARK.map((t) => [t.id, t] as const))(
    "%s: the checked hover stands at least as far above rest as it did before",
    (_id, t) => {
      const f = fluentThemeFor(t);
      const before = hslLightness(HOVER_BEFORE[t.id]) - hslLightness(t.brand.background);
      const now =
        hslLightness(f.colorCompoundBrandBackgroundHover) -
        hslLightness(f.colorCompoundBrandBackground);
      expect({ theme: t.id, before: before.toFixed(2), holds: now >= before - 1e-9 }).toEqual({
        theme: t.id,
        before: before.toFixed(2),
        holds: true,
      });
    },
  );

  // Pressed keeps its own hue and saturation, and the offset it stood from rest, raised only as far
  // as 3:1 needs. Fluent's dark ramp makes a checked control's pressed DARKER than rest; every dark
  // theme's stood well below its rest and missed 3:1. So the pressed and rest a theme had then are
  // kept here: today's pressed stands no further below today's rest than that, and one HSL point
  // darker it would either break that offset or miss 3:1 -- raised as far as needed and no further.
  const PRESSED_BEFORE: Record<string, { pressed: string; rest: string }> = {
    atlantis: { pressed: "#155e75", rest: "#0f7f9e" },
    aurora: { pressed: "#4338CA", rest: "#6961e9" },
    basement: { pressed: "#7a2957", rest: "#be4389" },
    "skin-temple": { pressed: "#7c2424", rest: "#c94444" },
    "skin-tank": { pressed: "#0f5f56", rest: "#158174" },
  };

  /** A colour's HSL hue (degrees) and saturation (0 to 100). */
  function hueAndSaturation(colour: string): [number, number] {
    const [r, g, b] = channels(colour)[0].map((v) => v / 255);
    const max = Math.max(r, g, b);
    const min = Math.min(r, g, b);
    const d = max - min;
    if (d === 0) return [0, 0];
    const l = (max + min) / 2;
    const s = l > 0.5 ? d / (2 - max - min) : d / (max + min);
    const h =
      max === r ? (g - b) / d + (g < b ? 6 : 0) : max === g ? (b - r) / d + 2 : (r - g) / d + 4;
    return [h * 60, s * 100];
  }

  /** HSL (hue in degrees, saturation and lightness 0 to 100) as `#rrggbb`. */
  function fromHsl(h: number, s: number, l: number): string {
    const a = (s / 100) * Math.min(l / 100, 1 - l / 100);
    const f = (n: number) => {
      const k = (n + h / 30) % 12;
      return l / 100 - a * Math.max(-1, Math.min(k - 3, 9 - k, 1));
    };
    return (
      "#" +
      [f(0), f(8), f(4)]
        .map((v) =>
          Math.round(v * 255)
            .toString(16)
            .padStart(2, "0"),
        )
        .join("")
    );
  }

  it("every dark theme has the pressed it stood on before it was raised", () => {
    expect(Object.keys(PRESSED_BEFORE).sort()).toEqual(DARK.map((t) => t.id).sort());
  });

  it.each(DARK.map((t) => [t.id, t] as const))(
    "%s: the checked pressed keeps its hue, saturation and offset, raised only as 3:1 needs",
    (_id, t) => {
      const f = fluentThemeFor(t);
      const now = f.colorCompoundBrandBackgroundPressed;
      const was = PRESSED_BEFORE[t.id];
      const [h, s] = hueAndSaturation(was.pressed);
      const [hNow, sNow] = hueAndSaturation(now);
      const before = hslLightness(was.pressed) - hslLightness(was.rest);
      const offset = hslLightness(now) - hslLightness(f.colorCompoundBrandBackground);
      const darker = fromHsl(h, s, hslLightness(now) - 1);
      const { thumb, track } = measure(t, darker);
      expect({
        theme: t.id,
        before: before.toFixed(2),
        hue: Math.abs(hNow - h) <= 1,
        saturation: Math.abs(sNow - s) <= 1,
        holds: offset >= before - 1e-9,
        noFurther: offset - 1 < before || thumb < NON_TEXT || track.ratio < NON_TEXT,
      }).toEqual({
        theme: t.id,
        before: before.toFixed(2),
        hue: true,
        saturation: true,
        holds: true,
        noFurther: true,
      });
    },
  );

  // Found, not chosen: an override is there only where `brand.background` itself falls short.
  it.each(DARK.map((t) => [t.id, t] as const))(
    "%s: the checked rest overrides the button's colour only where that colour falls short",
    (_id, t) => {
      const { thumb, track } = measure(t, t.brand.background);
      const short = thumb < NON_TEXT || track.ratio < NON_TEXT;
      expect({ theme: t.id, overridden: t.brand.compound !== undefined }).toEqual({
        theme: t.id,
        overridden: short,
      });
    },
  );
});

// The filter chips' named appearances (shared/FilterBadge.tsx): a call site names a slot,
// and each theme says what the slot is. Eight themes: the six pickable and the two skins.
const HEX = /^#[0-9a-f]{6}$/i;

/** A chip's own backdrop in a theme: the page, and the card where it is an opaque hex. */
function chipBackdrops(t: ToolkitTheme): string[] {
  return [t.page.color, ...(t.card && HEX.test(t.card) ? [t.card] : [])];
}

/** How far apart two colours are in sRGB, 0 to about 441. */
function rgbDistance(a: string, b: string): number {
  const [x, y] = [a, b].map((h) => {
    const n = parseInt(h.slice(1, 7), 16);
    return [(n >> 16) & 255, (n >> 8) & 255, n & 255];
  });
  return Math.hypot(x[0] - y[0], x[1] - y[1], x[2] - y[2]);
}

describe("filter chip appearances", () => {
  it("there are eight themes, and the appearances are the four named ones", () => {
    expect(EVERY_THEME).toHaveLength(8);
    expect([...CHIP_APPEARANCES]).toEqual([
      "tabColorOne",
      "tabColorTwo",
      "tabColorThree",
      "tabColorFour",
    ]);
  });

  it.each(EVERY_THEME.map((t) => [t.id, t] as const))(
    "%s defines every appearance, and nothing else",
    (_id, t) => {
      expect(Object.keys(t.chips).sort()).toEqual([...CHIP_APPEARANCES].sort());
      for (const a of CHIP_APPEARANCES)
        expect({ a, hex: t.chips[a] }).toEqual({ a, hex: expect.stringMatching(HEX) });
    },
  );

  it("a theme that leaves an appearance out is caught", () => {
    const { tabColorFour: _four, ...three } = THEMES[0].chips;
    const broken = { ...THEMES[0], chips: three } as unknown as ToolkitTheme;
    expect(Object.keys(broken.chips).sort()).not.toEqual([...CHIP_APPEARANCES].sort());
  });

  // A selected chip's border is its colour against the page (and the card). 4.5:1, the bar
  // brand.foreground2 is held to above, though a border only needs 3:1 (WCAG 1.4.11): the
  // same colour is free to name the chip's text or an icon later and still hold.
  it.each(EVERY_THEME.map((t) => [t.id, t] as const))(
    "%s: every appearance clears 4.5:1 on its page and card",
    (_id, t) => {
      for (const a of CHIP_APPEARANCES) {
        for (const bg of chipBackdrops(t)) {
          expect({ a, bg, ok: contrastRatio(t.chips[a], bg) >= AA_TEXT }).toEqual({
            a,
            bg,
            ok: true,
          });
        }
      }
    },
  );

  it.each(EVERY_THEME.map((t) => [t.id, t] as const))(
    "%s: rows of different appearances still look different",
    (_id, t) => {
      for (const a of CHIP_APPEARANCES) {
        for (const b of CHIP_APPEARANCES) {
          if (a >= b) continue;
          expect({ a, b, far: rgbDistance(t.chips[a], t.chips[b]) >= 60 }).toEqual({
            a,
            b,
            far: true,
          });
        }
      }
    },
  );

  // The issue's first requirement: slot one IS the interactive colour, in every theme, on the
  // Fluent theme as well as the record -- the one its links and tab strip read.
  it.each(EVERY_THEME.map((t) => [t.id, t] as const))(
    "%s: tabColorOne is the theme's link and tab-strip colour",
    (_id, t) => {
      const f = fluentThemeFor(t);
      expect(t.chips.tabColorOne).toBe(t.brand.foreground1);
      expect(t.chips.tabColorOne).toBe(f.colorBrandForeground1);
      expect(t.chips.tabColorOne).toBe(f.colorCompoundBrandForeground1);
    },
  );

  it("a selected chip's colour follows the theme: a dark theme and a light one differ", () => {
    const dark = themeById("atlantis")!;
    const light = themeById("seaglass")!;
    for (const a of CHIP_APPEARANCES) expect(dark.chips[a]).not.toBe(light.chips[a]);
  });
});

describe("the brand stroke in a dark theme", () => {
  // Fluent draws a selected tab's indicator, a checked radio's ring, a mixed checkbox's border and
  // a focused input's underline in colorCompoundBrandStroke (Hover on hover, Pressed while
  // pressed). A dark theme's stroke reads `brand.compound` and its steps, the colours its checked
  // switch already wears, so each needs 3:1 on everything it is drawn on: the card or dialog a
  // radio sits on, and the page itself, every point of it, under a tab strip.
  const DARK = EVERY_THEME.filter((t) => t.mode === "dark");
  const STROKES = [
    "colorCompoundBrandStroke",
    "colorCompoundBrandStrokeHover",
    "colorCompoundBrandStrokePressed",
  ] as const;

  it.each(DARK.map((t) => [t.id, t] as const))(
    "%s: every stroke state clears 3:1 on its card, its dialog and every point of its page",
    (_id, t) => {
      const f = fluentThemeFor(t);
      const backdrops = [
        ...controlBackdrops(t),
        ...pageBackdrops({ ...t, card: undefined }).map((bg) => ({
          at: `page ${bg.at}`,
          hex: bg.hex,
        })),
      ];
      for (const state of STROKES) {
        const worst = backdrops
          .map((bg) => ({ at: bg.at, ratio: contrastRatio(f[state], bg.hex) }))
          .sort((x, y) => x.ratio - y.ratio)[0];
        expect({ state, colour: f[state], ...worst, ok: worst.ratio >= NON_TEXT }).toEqual({
          state,
          colour: f[state],
          ...worst,
          ok: true,
        });
      }
    },
  );

  // The current page's tab and the Space pill draw the stroke as their border -- rest, hover and
  // pressed -- so the three states tested above are the edges a user sees, and a brand change that
  // dropped one below 3:1 fails there.
  it("the current tab and the Space pill take their edge from those three stroke tokens", () => {
    const text = fs.readFileSync(path.join(__dirname, "currentEdge.ts"), "utf8");
    for (const state of STROKES) expect(text).toContain(`tokens.${state}`);
    for (const file of ["App.tsx", "SpaceAnchor.tsx"]) {
      const src = fs.readFileSync(path.join(__dirname, file), "utf8");
      expect(src).toMatch(/here && (currentEdge|edge)/);
    }
  });

  it.each(DARK.map((t) => [t.id, t] as const))(
    "%s: the stroke is the checked switch's colour, unless the theme states a stroke of its own",
    (_id, t) => {
      const f = fluentThemeFor(t);
      expect([
        f.colorCompoundBrandStroke,
        f.colorCompoundBrandStrokeHover,
        f.colorCompoundBrandStrokePressed,
      ]).toEqual([
        t.brand.stroke ?? f.colorCompoundBrandBackground,
        f.colorCompoundBrandBackgroundHover,
        t.brand.strokePressed ?? f.colorCompoundBrandBackgroundPressed,
      ]);
    },
  );

  it("only the themes whose compound misses on their page state a stroke of their own", () => {
    // Atlantis and Aurora share a #0f548c8a gradient stop that compound misses 3:1 on; every other
    // dark theme's stroke is its compound colour, and no light theme has either.
    expect(
      EVERY_THEME.filter((t) => t.brand.stroke || t.brand.strokePressed).map((t) => [
        t.id,
        t.brand.stroke,
        t.brand.strokePressed,
      ]),
    ).toEqual([
      ["atlantis", "#118fb2", "#1f8aac"],
      ["aurora", "#8079ec", "#8078db"],
    ]);
  });

  // A stated stroke is picked inside its hover: rest no lighter than hover, pressed no lighter than
  // rest. Elsewhere the stroke is the switch's colours, whose order "A CHECKED SWITCH" sets.
  it.each(DARK.filter((t) => t.brand.stroke).map((t) => [t.id, t] as const))(
    "%s: a stated stroke keeps its order, hover lightest and pressed darkest",
    (_id, t) => {
      const f = fluentThemeFor(t);
      const light = (hex: string) => contrastRatio(hex, "#000000");
      expect(light(f.colorCompoundBrandStrokeHover)).toBeGreaterThan(
        light(f.colorCompoundBrandStroke),
      );
      expect(light(f.colorCompoundBrandStroke)).toBeGreaterThan(
        light(f.colorCompoundBrandStrokePressed),
      );
    },
  );

  it.each(EVERY_THEME.filter((t) => !t.brand.compound).map((t) => [t.id, t] as const))(
    "%s: a theme with no compound colour keeps the stroke it had",
    (_id, t) => {
      const ramp = brandRamp(t.brand.background);
      const base = t.mode === "dark" ? createDarkTheme(ramp) : createLightTheme(ramp);
      const f = fluentThemeFor(t);
      expect([
        f.colorCompoundBrandStroke,
        f.colorCompoundBrandStrokeHover,
        f.colorCompoundBrandStrokePressed,
      ]).toEqual([
        t.brand.background,
        base.colorCompoundBrandStrokeHover,
        base.colorCompoundBrandStrokePressed,
      ]);
    },
  );
});

// A subtle button's icon -- a row menu's three dots -- is Fluent's colorNeutralForeground2BrandHover
// on colorSubtleBackgroundHover while hovered, and its Pressed pair while held open (the rules on
// Button's `subtle` appearance in @fluentui/react-button). A theme that does not state them gets a
// colour derived from the brand ramp, which can sit on its own fill. A listed state still fails,
// and the table says so: a state that starts passing fails here until its row is taken off.
describe("a subtle button's icon", () => {
  const MIN = 3;
  const STATES = [
    ["hover", "colorNeutralForeground2BrandHover", "colorSubtleBackgroundHover"],
    ["pressed", "colorNeutralForeground2BrandPressed", "colorSubtleBackgroundPressed"],
  ] as const;
  const KNOWN_FAILING: { id: string; state: string; issue: string }[] = [];
  const ratio = (t: ToolkitTheme, state: (typeof STATES)[number]): number => {
    const f = fluentThemeFor(t) as unknown as Record<string, string>;
    const lum = (c: string) => (c.startsWith("hsl") ? hslLuminance(c) : luminance(c));
    const [hi, lo] = [lum(f[state[1]]), lum(f[state[2]])].sort((a, b) => b - a);
    return (hi + 0.05) / (lo + 0.05);
  };

  it("names only themes and states that exist", () => {
    for (const k of KNOWN_FAILING) {
      expect(EVERY_THEME.some((t) => t.id === k.id)).toBe(true);
      expect(STATES.some((s) => s[0] === k.state)).toBe(true);
    }
  });

  for (const t of EVERY_THEME) {
    for (const s of STATES) {
      const known = KNOWN_FAILING.find((k) => k.id === t.id && k.state === s[0]);
      if (known) {
        it(`${t.id} ${s[0]}: below ${MIN}:1, as ${known.issue} says`, () => {
          expect(ratio(t, s)).toBeLessThan(MIN);
        });
      } else {
        it(`${t.id} ${s[0]}: at least ${MIN}:1`, () => {
          expect(ratio(t, s)).toBeGreaterThanOrEqual(MIN);
        });
      }
    }
  }
});

describe("a release row's outline badge", () => {
  // ReleaseFieldset draws "Carried from", "Shipped in" and the source chips as outline badges
  // with one border (its `outlineBadge` class). The border is a mark a person looks for, so it
  // is held to 3:1 against the release's surface at its worst point: the card (Fluent's
  // translucent alpha, or the theme's own) painted over the page and each gradient stop.
  const source = fs.readFileSync(
    path.join(__dirname, "../modules/solitaireAgile/ReleaseFieldset.tsx"),
    "utf8",
  );
  const token = /outlineBadge:\s*\{\s*\.\.\.shorthands\.borderColor\(tokens\.(\w+)\)/.exec(
    source,
  )?.[1] as keyof ReturnType<typeof fluentThemeFor>;

  it("names a Fluent token, not a colour", () => {
    expect(token).toMatch(/^colorNeutralStroke/);
  });

  it.each(EVERY_THEME.map((t) => [t.id, t] as const))(
    "%s: its border clears 3:1 on the worst point of the card",
    (_id, t) => {
      const stroke = fluentThemeFor(t)[token] as string;
      const worst = worstOnTile(t, stroke);
      expect({ stroke, ...worst, ok: worst.ratio >= NON_TEXT }).toEqual({
        stroke,
        ...worst,
        ok: true,
      });
    },
  );
});
