/**
 * The surface roles (themeRoles.ts, #701): every role resolves in every named theme, from what
 * the theme already has, and carries the same weight in each.
 *
 * WEIGHT is measured as log-contrast: ln of the WCAG 2 contrast ratio between a role and the
 * surface it sits on. It is 0 when the role cannot be told from its surface and grows with every
 * step it stands off it, so "the same weight" is "about the same log-contrast". A role strays in
 * a theme when its log-contrast there is more than TWICE, or less than HALF, the median across the
 * six themes (PARITY_FACTOR). A ratio of log-contrasts rather than a difference, because the
 * roles run from a hairline (1.3:1) to ink (10:1): a difference wide enough for ink lets a tint
 * vanish, and a ratio holds a faint role and a loud one to the same proportion. A factor of two
 * is about the gap between a hairline (1.3:1) and a border a person looks for (1.7:1), or between
 * WCAG's 3:1 and 9:1; past it a role reads as a different thing.
 */
import { createDarkTheme, createLightTheme, webLightTheme } from "@fluentui/react-components";
import { THEMES } from "./themeList";
import { REACHED_GOLD, TROPHY_CUP_GOLD, brandRamp, fluentThemeFor, tonalRamp } from "./theme";
import { ROLE_SOURCES, THEME_ROLES, TONES, roleToken, roleTokens } from "./themeRoles";
import type { RoleSource, ThemeRole, ToolkitFluentTheme } from "./themeRoles";

type Rgba = [r: number, g: number, b: number, a: number];

/** A colour as the theme writes one: `#rrggbb(aa)`, `rgb(a)(...)` or the ramp's `hsl(h s% l%)`. */
function parse(c: string): Rgba {
  let m = /^#([0-9a-f]{6})([0-9a-f]{2})?$/i.exec(c);
  if (m) {
    const n = parseInt(m[1], 16);
    return [(n >> 16) & 255, (n >> 8) & 255, n & 255, m[2] ? parseInt(m[2], 16) / 255 : 1];
  }
  m = /^rgba?\(([\d.]+),\s*([\d.]+),\s*([\d.]+)(?:,\s*([\d.]+))?\)$/.exec(c);
  if (m) return [+m[1], +m[2], +m[3], m[4] === undefined ? 1 : +m[4]];
  m = /^hsl\(([\d.]+) ([\d.]+)% ([\d.]+)%\)$/.exec(c);
  if (m) {
    const [h, s, l] = [+m[1], +m[2] / 100, +m[3] / 100];
    const a = s * Math.min(l, 1 - l);
    const f = (n: number) => {
      const k = (n + h / 30) % 12;
      return 255 * (l - a * Math.max(-1, Math.min(k - 3, 9 - k, 1)));
    };
    return [f(0), f(8), f(4), 1];
  }
  throw new Error(`not a colour this test reads: ${c}`);
}

/** WCAG 2 relative luminance of an opaque colour. */
function luminance([r, g, b]: Rgba): number {
  const [lr, lg, lb] = [r, g, b].map((v) => {
    const c = v / 255;
    return c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
  });
  return 0.2126 * lr + 0.7152 * lg + 0.0722 * lb;
}

/** WCAG 2 contrast of `fg` on an opaque `bg`; a translucent `fg` (a shadow) is laid over it first. */
function contrast(fg: string, bg: string): number {
  const [f, b] = [parse(fg), parse(bg)];
  const laid: Rgba = [0, 1, 2].map((i) => f[i] * f[3] + b[i] * (1 - f[3])) as Rgba;
  const [hi, lo] = [luminance(laid), luminance(b)].sort((x, y) => y - x);
  return (hi + 0.05) / (lo + 0.05);
}

/** Fluent's own theme from a record's brand ramp, before anything is set on top. */
const createLightOrDark = (t: (typeof THEMES)[number]) =>
  (t.mode === "dark" ? createDarkTheme : createLightTheme)(brandRamp(t.brand.background));

/** What each role is measured against: the surface it is drawn on. Most sit on the paper face;
 *  an ink sits on its own fill. `paperFace` is the surface, and `holdSurface` IS the paper face,
 *  so neither is measured; the countdown is measured on the hold. */
const SURFACE: Record<Exclude<ThemeRole, "paperFace" | "holdSurface">, ThemeRole> = {
  paperLine: "paperFace",
  paperEdge: "paperFace",
  stampIdle: "paperFace",
  stampInk: "stampInkTint",
  stampInkTint: "paperFace",
  onTint: "stampInkTint",
  zoneRest: "paperFace",
  zoneArmed: "paperFace",
  zoneHot: "zoneHotFill",
  zoneHotFill: "paperFace",
  holdCountdown: "holdSurface",
  markNew: "markNewFill",
  markNewFill: "paperFace",
  trophyLocked: "paperFace",
  trophyReached: "paperFace",
  progressTrack: "paperFace",
  progressFill: "progressTrack",
};
const MEASURED = Object.keys(SURFACE) as (keyof typeof SURFACE)[];

/** A theme may stand a role off its surface by up to this factor of the median theme's
 *  log-contrast, either way.
 *
 *  Two things to know when it fails. With three light themes and three dark ones the median sits
 *  BETWEEN the modes, so where a role is one token in each mode (the Fluent neutrals) the check is
 *  in effect light against dark, within about 3x of each other (2 either side of a middle). The
 *  closest today is `paperEdge`, Fluent's own Background2 on Background1, whose light themes sit at
 *  0.511 of the median against the 0.5 line: a Fluent upgrade that moves those two tokens could
 *  trip it, and the answer is then a design call on the role, not a wider factor. */
const PARITY_FACTOR = 2;

/** The floors, beside parity: parity holds a role's weight level across themes, a floor holds the
 *  level itself. Text on its surface at WCAG AA for text; a shape a person must see -- a border,
 *  an icon, a bar -- at WCAG's 3:1 for non-text (1.4.11). */
const TEXT_FLOOR = 4.5;
const NON_TEXT_FLOOR = 3;
const FLOORS: Partial<Record<keyof typeof SURFACE, number>> = {
  onTint: TEXT_FLOOR,
  stampInk: TEXT_FLOOR,
  markNew: TEXT_FLOOR,
  holdCountdown: TEXT_FLOOR,
  zoneArmed: NON_TEXT_FLOOR,
  trophyReached: NON_TEXT_FLOOR,
  progressFill: NON_TEXT_FLOOR,
  stampIdle: NON_TEXT_FLOOR,
};

const tokenOf = (t: (typeof THEMES)[number], r: ThemeRole): string =>
  (fluentThemeFor(t) as unknown as Record<string, string>)[roleToken(r)];

/** role -> theme id -> its contrast on its surface. */
function contrasts(): Record<string, Record<string, number>> {
  return Object.fromEntries(
    MEASURED.map((r) => [
      r,
      Object.fromEntries(
        THEMES.map((t) => [t.id, contrast(tokenOf(t, r), tokenOf(t, SURFACE[r]))]),
      ),
    ]),
  );
}

function median(xs: number[]): number {
  const s = [...xs].sort((a, b) => a - b);
  const mid = s.length / 2;
  return s.length % 2 ? s[Math.floor(mid)] : (s[mid - 1] + s[mid]) / 2;
}

/** Every `role in theme` below its floor, with its numbers. */
function underFloor(): string[] {
  const out: string[] = [];
  for (const [role, byTheme] of Object.entries(contrasts())) {
    const floor = FLOORS[role as keyof typeof SURFACE];
    if (floor === undefined) continue;
    for (const [theme, ratio] of Object.entries(byTheme))
      if (ratio < floor) out.push(`${role} in ${theme}: ${ratio.toFixed(2)}:1, under ${floor}:1`);
  }
  return out;
}

/** Every `role in theme` whose log-contrast strays past PARITY_FACTOR, with its numbers. */
function strays(): string[] {
  const out: string[] = [];
  for (const [role, byTheme] of Object.entries(contrasts())) {
    const mid = median(Object.values(byTheme).map(Math.log));
    for (const [theme, ratio] of Object.entries(byTheme)) {
      const weight = Math.log(ratio) / mid;
      if (weight > PARITY_FACTOR || weight < 1 / PARITY_FACTOR)
        out.push(`${role} in ${theme}: ${ratio.toFixed(2)}:1, ${weight.toFixed(2)}x the median`);
    }
  }
  return out;
}

describe("theme roles", () => {
  it("there are six named themes, three light and three dark", () => {
    expect(THEMES.map((t) => t.id).sort()).toEqual(
      ["atlantis", "aurora", "basement", "office", "seaglass", "sunny"].sort(),
    );
  });

  it("a role's token is its name on the theme, and its CSS variable is that name", () => {
    expect(roleToken("stampInk")).toBe("toolkitRoleStampInk");
    expect(roleTokens.stampInk).toBe("var(--toolkitRoleStampInk)");
    expect(Object.keys(roleTokens)).toEqual([...THEME_ROLES]);
    expect(new Set(THEME_ROLES.map(roleToken)).size).toBe(THEME_ROLES.length);
  });

  it.each(THEMES.map((t) => [t.id, t] as const))(
    "%s: every role resolves to a colour, and is the source the table names",
    (_id, t) => {
      const fluent = fluentThemeFor(t) as unknown as Record<string, string>;
      const tones = tonalRamp(t.brand.background);
      const gold = brandRamp(REACHED_GOLD);
      for (const r of THEME_ROLES) {
        const s = ROLE_SOURCES[r];
        const want =
          "token" in s
            ? fluent[s.token]
            : "tone" in s
              ? tones[s.tone[t.mode]]
              : gold[s.gold[t.mode]];
        expect({ r, value: fluent[roleToken(r)] }).toEqual({ r, value: want });
        expect(() => parse(fluent[roleToken(r)])).not.toThrow();
      }
    },
  );

  it("the tonal ramp is the accent's hue at fixed lightnesses, and the brand ramp is untouched", () => {
    for (const t of THEMES) {
      const tones = tonalRamp(t.brand.background);
      expect(Object.keys(tones).map(Number)).toEqual([...TONES]);
      // Darker to lighter, every step: a perceived lightness rises with its step.
      for (let i = 1; i < TONES.length; i++) {
        const [lo, hi] = [tones[TONES[i - 1]], tones[TONES[i]]];
        expect({
          t: t.id,
          step: TONES[i],
          lighter: contrast(hi, "#000000") > contrast(lo, "#000000"),
        }).toEqual({ t: t.id, step: TONES[i], lighter: true });
      }
      // Fluent's brand tokens still come from brandRamp, as they did.
      expect(fluentThemeFor(t).colorBrandBackground2).toBe(
        (createLightOrDark(t) as unknown as Record<string, string>).colorBrandBackground2,
      );
    }
  });

  it("the steps by target: tints about 1.4:1 and the hot fill about 1.8:1 on the paper face, in every theme", () => {
    expect(ROLE_SOURCES.stampInkTint).toEqual({ tone: { light: 88, dark: 38 } });
    expect(ROLE_SOURCES.markNewFill).toEqual({ tone: { light: 88, dark: 38 } });
    expect(ROLE_SOURCES.progressTrack).toEqual({ tone: { light: 88, dark: 38 } });
    expect(ROLE_SOURCES.zoneHotFill).toEqual({ tone: { light: 80, dark: 44 } });
    const near = (x: number, target: number) => Math.abs(Math.log(x / target)) <= Math.log(1.15);
    const c = contrasts();
    for (const [r, target] of [
      ["stampInkTint", 1.4],
      ["markNewFill", 1.4],
      ["progressTrack", 1.4],
      ["zoneHotFill", 1.8],
    ] as const)
      for (const [theme, ratio] of Object.entries(c[r]))
        expect({ r, theme, ratio: Number(ratio.toFixed(2)), near: near(ratio, target) }).toEqual({
          r,
          theme,
          ratio: Number(ratio.toFixed(2)),
          near: true,
        });
    for (const r of ["zoneArmed", "zoneHot", "holdCountdown", "progressFill"] as const)
      expect({ r, s: ROLE_SOURCES[r] }).toEqual({ r, s: { token: "colorBrandForeground1" } });
  });

  it("the reached gold is one gold per mode: deeper on a light face, pale on a dark one", () => {
    expect(REACHED_GOLD).toBe("#ca8a04");
    expect(ROLE_SOURCES.trophyReached).toEqual({ gold: { light: 80, dark: 140 } });
    // The owner's pick, as colours: rgb(183,127,6) in a light theme, rgb(238,212,154) in a dark one,
    // each channel within one step -- the ramp's hsl lands on a half, which a browser and this
    // parser may round either way.
    for (const t of THEMES) {
      const want = t.mode === "light" ? [183, 127, 6] : [238, 212, 154];
      const got = parse(tokenOf(t, "trophyReached")).slice(0, 3);
      expect({ t: t.id, near: got.every((v, i) => Math.abs(v - want[i]) <= 1) }).toEqual({
        t: t.id,
        near: true,
      });
    }
    // The cup keeps its own gold; the badge no longer shares it.
    expect(TROPHY_CUP_GOLD).toBe("#e2b44a");
  });

  it("a zone at rest is the pressed control stroke, at least 2:1 on the paper face in every theme", () => {
    expect(ROLE_SOURCES.zoneRest).toEqual({ token: "colorNeutralStroke1Pressed" });
    const c = contrasts();
    for (const [theme, ratio] of Object.entries(c.zoneRest))
      expect({ theme, atLeast2: ratio >= 2 }).toEqual({ theme, atLeast2: true });
  });

  it("the hold is the paper face", () => {
    expect(ROLE_SOURCES.holdSurface).toEqual({ token: "colorNeutralBackground1" });
    for (const t of THEMES) expect(tokenOf(t, "holdSurface")).toBe(tokenOf(t, "paperFace"));
  });

  it("every measured role has a surface, and every surface is a role", () => {
    expect([...MEASURED, "paperFace", "holdSurface"].sort()).toEqual([...THEME_ROLES].sort());
  });

  // The parity check itself: a role that strays fails here, naming the role, the theme and its
  // numbers. There is no exception list.
  it("every role carries the same weight in every theme, within PARITY_FACTOR of the median", () => {
    // Not vacuous: a role invisible in every theme has a median of 0 and no weight to compare,
    // so every measured role must stand off its surface somewhere, and none is left unmeasured.
    const c = contrasts();
    expect(Object.keys(c).sort()).toEqual([...MEASURED].sort());
    for (const [role, byTheme] of Object.entries(c)) {
      expect({ role, themes: Object.keys(byTheme).length }).toEqual({
        role,
        themes: THEMES.length,
      });
      const mid = median(Object.values(byTheme).map(Math.log));
      expect({ role, visible: mid > 0 }).toEqual({ role, visible: true });
    }
    expect(strays()).toEqual([]);
  });

  it("every floored role clears its floor in every theme: text 4.5:1, a shape 3:1", () => {
    expect(Object.keys(FLOORS).sort()).toEqual(
      [
        "holdCountdown",
        "markNew",
        "onTint",
        "progressFill",
        "stampIdle",
        "stampInk",
        "trophyReached",
        "zoneArmed",
      ].sort(),
    );
    expect(underFloor()).toEqual([]);
  });

  it("ink on a tint is the tint's own ink; ink on paper is the theme's link colour", () => {
    expect(ROLE_SOURCES.onTint).toEqual({ tone: { light: 32, dark: 94 } });
    expect(ROLE_SOURCES.stampInk).toEqual(ROLE_SOURCES.onTint);
    expect(ROLE_SOURCES.markNew).toEqual(ROLE_SOURCES.onTint);
    // About equal across the modes: the light themes' median and the dark themes' within 10%.
    const c = contrasts().onTint;
    const byMode = (m: string) =>
      Math.exp(median(THEMES.filter((t) => t.mode === m).map((t) => Math.log(c[t.id]))));
    const [light, dark] = [byMode("light"), byMode("dark")];
    expect({
      light: +light.toFixed(2),
      dark: +dark.toFixed(2),
      even: Math.abs(Math.log(light / dark)) <= Math.log(1.1),
    }).toEqual({ light: +light.toFixed(2), dark: +dark.toFixed(2), even: true });
  });

  it("a misspelt role, or a theme or table that leaves one out, does not compile", () => {
    // @ts-expect-error -- not a role
    expect(roleToken("stampInc")).toBe("toolkitRoleStampInc");
    // @ts-expect-error -- not a role
    expect(roleTokens.stampInc).toBeUndefined();
    // @ts-expect-error -- every role needs a source
    const partial: Record<ThemeRole, RoleSource> = {
      paperFace: { token: "colorNeutralBackground1" },
    };
    expect(Object.keys(partial)).toHaveLength(1);
    // @ts-expect-error -- Fluent's theme alone has no roles
    const bare: ToolkitFluentTheme = webLightTheme;
    expect(bare).toBe(webLightTheme);
  });
});
