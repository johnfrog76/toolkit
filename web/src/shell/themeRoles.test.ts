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
import { webLightTheme } from "@fluentui/react-components";
import { THEMES } from "./themeList";
import { REACHED_GOLD, brandRamp, fluentThemeFor } from "./theme";
import { ROLE_SOURCES, THEME_ROLES, roleToken, roleTokens } from "./themeRoles";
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

/** What each role is measured against: the surface it is drawn on. Most sit on the paper face;
 *  an ink sits on its own fill. `paperFace` is the surface, and is not measured. */
const SURFACE: Record<Exclude<ThemeRole, "paperFace">, ThemeRole> = {
  paperLine: "paperFace",
  paperEdge: "paperFace",
  paperShadow: "paperFace",
  stampIdle: "paperFace",
  stampInk: "stampInkTint",
  stampInkTint: "paperFace",
  zoneRest: "paperFace",
  zoneArmed: "paperFace",
  zoneHot: "zoneHotFill",
  zoneHotFill: "paperFace",
  holdSurface: "paperFace",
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
 *  log-contrast, either way. */
const PARITY_FACTOR = 2;

/**
 * The roles that stray today, as `role in theme`, with the issue's steps. Every one is a brand-ramp
 * tint in a DARK theme: the ramp (theme.ts, `brandRamp`) gives each step one HSL lightness, and an
 * HSL lightness is not a luminance -- cyan at 31% is bright, indigo at 31% is near black. So no one
 * dark step holds: ramp 70 is 2.63:1 on the face in Atlantis, 2.15:1 in Basement and 1.06:1 in
 * Aurora, against 1.26-1.58:1 for 150 in the light themes. Which step, or which ramp, is a design
 * call; until it is made the strays are listed here, and this list only shrinks.
 */
const KNOWN_STRAYS = [
  "stampInkTint in atlantis",
  "stampInkTint in aurora",
  "stampInkTint in basement",
  "zoneHotFill in atlantis",
  "zoneHotFill in aurora",
  "markNewFill in atlantis",
  "markNewFill in aurora",
  "markNewFill in basement",
  "progressTrack in atlantis",
  "progressTrack in aurora",
  "progressTrack in basement",
];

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
      const ramp = brandRamp(t.brand.background);
      const gold = brandRamp(REACHED_GOLD);
      for (const r of THEME_ROLES) {
        const s = ROLE_SOURCES[r];
        const want =
          "token" in s
            ? fluent[s.token]
            : "ramp" in s
              ? ramp[s.ramp[t.mode]]
              : gold[s.gold[t.mode]];
        expect({ r, value: fluent[roleToken(r)] }).toEqual({ r, value: want });
        expect(() => parse(fluent[roleToken(r)])).not.toThrow();
      }
    },
  );

  it("the issue's steps: a tint at 150 light and 70 dark, a hot fill at 140 and 80, gold at 80 and 140", () => {
    expect(ROLE_SOURCES.stampInkTint).toEqual({ ramp: { light: 150, dark: 70 } });
    expect(ROLE_SOURCES.markNewFill).toEqual({ ramp: { light: 150, dark: 70 } });
    expect(ROLE_SOURCES.progressTrack).toEqual({ ramp: { light: 150, dark: 70 } });
    expect(ROLE_SOURCES.zoneHotFill).toEqual({ ramp: { light: 140, dark: 80 } });
    expect(ROLE_SOURCES.trophyReached).toEqual({ gold: { light: 80, dark: 140 } });
    for (const r of [
      "stampInk",
      "zoneArmed",
      "zoneHot",
      "holdCountdown",
      "markNew",
      "progressFill",
    ] as const)
      expect({ r, s: ROLE_SOURCES[r] }).toEqual({ r, s: { token: "colorBrandForeground1" } });
  });

  it("the reached gold is one gold: the same in every theme of a mode", () => {
    for (const mode of ["light", "dark"] as const) {
      const golds = new Set(
        THEMES.filter((t) => t.mode === mode).map((t) => tokenOf(t, "trophyReached")),
      );
      expect({ mode, golds: golds.size }).toEqual({ mode, golds: 1 });
    }
  });

  it("every measured role has a surface, and every surface is a role", () => {
    expect([...MEASURED, "paperFace"].sort()).toEqual([...THEME_ROLES].sort());
  });

  // The parity check itself. A role that strays fails here, naming the role, the theme and its
  // numbers -- unless it is in KNOWN_STRAYS, and a known stray that stops straying fails too, so
  // the list only shrinks.
  it("every role carries the same weight in every theme, within PARITY_FACTOR of the median", () => {
    const found = strays();
    const unexpected = found.filter((s) => !KNOWN_STRAYS.includes(s.split(":")[0]));
    const healed = KNOWN_STRAYS.filter((k) => !found.some((s) => s.startsWith(`${k}:`)));
    expect({ unexpected, healed }).toEqual({ unexpected: [], healed: [] });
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
