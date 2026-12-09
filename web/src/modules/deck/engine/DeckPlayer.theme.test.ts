import { webDarkTheme } from "@fluentui/react-components";
import { AA_TEXT, contrastRatio } from "../../../shared/accent";
import { DECK_PLAYER_THEME } from "../../../shell/theme";

// A link the deck draws -- an issue number and its popover's "Open on GitHub"
// -- sits on the player theme's colorNeutralBackground1. Every state of it
// reads at 4.5:1 there, in the dark-theme order, and the one state the player
// moves keeps the hue and saturation of the value it replaced.

/** A #rrggbb colour as HSL: hue in degrees, saturation and lightness 0 to 100. */
function hsl(hex: string): [number, number, number] {
  const [r, g, b] = [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16) / 255);
  const max = Math.max(r, g, b);
  const min = Math.min(r, g, b);
  const l = (max + min) / 2;
  const d = max - min;
  if (d === 0) return [0, 0, l * 100];
  const s = d / (1 - Math.abs(2 * l - 1));
  let h = max === r ? ((g - b) / d) % 6 : max === g ? (b - r) / d + 2 : (r - g) / d + 4;
  h *= 60;
  if (h < 0) h += 360;
  return [h, s * 100, l * 100];
}

const t = DECK_PLAYER_THEME;
const surface = t.colorNeutralBackground1;

describe("the deck player's theme", () => {
  it("draws its popovers on webDarkTheme's card surface", () => {
    expect(surface).toBe("#292929");
    expect(surface).toBe(webDarkTheme.colorNeutralBackground1);
  });

  it.each([
    ["rest", "colorBrandForegroundLink"],
    ["hover", "colorBrandForegroundLinkHover"],
    ["pressed", "colorBrandForegroundLinkPressed"],
  ] as const)("a link %s reads at 4.5:1 on the popover's surface", (state, token) => {
    const ratio = contrastRatio(t[token], surface);
    expect({ state, colour: t[token], ok: ratio >= AA_TEXT }).toEqual({
      state,
      colour: t[token],
      ok: true,
    });
  });

  it("keeps the dark-theme order: hover lightest, then rest, then pressed", () => {
    const [, , hover] = hsl(t.colorBrandForegroundLinkHover);
    const [, , rest] = hsl(t.colorBrandForegroundLink);
    const [, , pressed] = hsl(t.colorBrandForegroundLinkPressed);
    expect(hover).toBeGreaterThan(rest);
    expect(rest).toBeGreaterThan(pressed);
  });

  it("moves pressed in lightness only, keeping webDarkTheme's hue and saturation", () => {
    const [h0, s0] = hsl(webDarkTheme.colorBrandForegroundLinkPressed);
    const [h1, s1] = hsl(t.colorBrandForegroundLinkPressed);
    // Within a channel's rounding: a hex step moves hue and saturation by a fraction of a unit.
    expect(Math.abs(h1 - h0)).toBeLessThan(1);
    expect(Math.abs(s1 - s0)).toBeLessThan(1);
  });

  it("is webDarkTheme everywhere else", () => {
    const { colorBrandForegroundLinkPressed: _moved, ...rest } = t;
    const { colorBrandForegroundLinkPressed: _was, ...fluent } = webDarkTheme;
    expect(rest).toEqual(fluent);
  });
});
