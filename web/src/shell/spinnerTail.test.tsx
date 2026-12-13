import fs from "node:fs";
import path from "node:path";
import { render } from "@testing-library/react";
import { FluentProvider, Spinner, webLightTheme } from "@fluentui/react-components";
import { SKIN_THEMES, THEMES } from "./themeList";
import type { ToolkitTheme } from "./themeList";
import { fluentThemeFor } from "./theme";
import { contrastRatio } from "../shared/accent";
import { SPINNER_TAIL_TOKEN, shellStyleHooks } from "./spinnerTail";

/** The non-text minimum (WCAG 1.4.11): the spinner's tail is the only sign, for a sighted
 *  reader, that something is happening, so it needs 3:1 on what it spins over. */
const NON_TEXT = 3;

/** Points of the glass panel the design read sampled where the gradient is at its worst for the
 *  tail (design/spinner-tail-contrast.md in the hub): what the computed stops below miss. */
const SAMPLED_PANEL: Record<string, string[]> = {
  atlantis: ["#0f385a"],
  aurora: ["#1e3039"],
  seaglass: ["#d8d3ee"],
};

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

/** The surfaces the design read measured a spinner on: the page colour, the panel (the theme's
 *  card, or Fluent's translucent alpha) over the page colour and over each gradient stop painted
 *  on it, Fluent's opaque surface (a dialog), and the panel points it sampled. A bare gradient
 *  stop is not one: a spinner sits in a panel, a dialog or a button, or centred on the page. */
function panelBackdrops(t: ToolkitTheme): { at: string; hex: string }[] {
  const f = fluentThemeFor(t);
  const page = [
    { at: `page ${t.page.color}`, hex: t.page.color },
    ...[...t.page.image.matchAll(/#[0-9a-f]{6}(?:[0-9a-f]{2})?/gi)].map(([stop]) => ({
      at: `stop ${stop}`,
      hex: paintedOver(stop, t.page.color),
    })),
  ];
  const panel = t.card ?? f.colorNeutralBackgroundAlpha;
  return [
    page[0],
    ...page.map((bg) => ({ at: `panel over ${bg.at}`, hex: paintedOver(panel, bg.hex) })),
    { at: "surface colorNeutralBackground1", hex: f.colorNeutralBackground1 },
    ...(SAMPLED_PANEL[t.id] ?? []).map((hex) => ({ at: `sampled panel ${hex}`, hex })),
  ];
}

describe("a spinner's tail", () => {
  it.each([...THEMES, ...Object.values(SKIN_THEMES)].map((t) => [t.id, t] as const))(
    "%s: the tail clears 3:1 on the worst point of its panel",
    (_id, t) => {
      const tail = fluentThemeFor(t)[SPINNER_TAIL_TOKEN].slice(0, 7);
      const worst = panelBackdrops(t)
        .map((bg) => ({ at: bg.at, ratio: contrastRatio(tail, bg.hex) }))
        .sort((x, y) => x.ratio - y.ratio)[0];
      expect({ tail, ...worst, ok: worst.ratio >= NON_TEXT }).toEqual({
        tail,
        ...worst,
        ok: true,
      });
    },
  );

  it("the design read's sampled points name themes that exist", () => {
    const ids = THEMES.map((t) => t.id);
    for (const id of Object.keys(SAMPLED_PANEL)) expect(ids).toContain(id);
  });
});

/** The CSS rules that name any of these classes, from every stylesheet Griffel wrote. */
function rulesFor(classes: string[]): string[] {
  const out: string[] = [];
  document.querySelectorAll("style").forEach((el) => {
    for (const rule of Array.from((el as HTMLStyleElement).sheet?.cssRules ?? [])) {
      if (classes.some((c) => c && rule.cssText.includes(`.${c}`))) out.push(rule.cssText);
    }
  });
  return out;
}

describe("the shell's style hook", () => {
  const tailRule = new RegExp(`color:\\s*var\\(--${SPINNER_TAIL_TOKEN}\\)`);

  function spinnerSlot(appearance: "primary" | "inverted" | undefined) {
    const { container } = render(
      <FluentProvider theme={webLightTheme} customStyleHooks_unstable={shellStyleHooks}>
        <Spinner appearance={appearance} aria-label="Working" />
      </FluentProvider>,
    );
    return container.querySelector(".fui-Spinner__spinner") as HTMLElement;
  }

  it.each([undefined, "primary"] as const)(
    "a %s Spinner under the provider draws its tail in the brand's foreground",
    (appearance) => {
      const el = spinnerSlot(appearance);
      expect(el).not.toBeNull();
      expect(rulesFor(el.className.split(/\s+/)).some((r) => tailRule.test(r))).toBe(true);
    },
  );

  it("an inverted Spinner keeps Fluent's colours", () => {
    const el = spinnerSlot("inverted");
    expect(rulesFor(el.className.split(/\s+/)).some((r) => tailRule.test(r))).toBe(false);
  });

  it("a forced-colors screen still draws the tail in Highlight", () => {
    const el = spinnerSlot(undefined);
    const rules = rulesFor(el.className.split(/\s+/));
    expect(rules.some((r) => /forced-colors/.test(r) && /color:\s*Highlight/i.test(r))).toBe(true);
  });

  it("without the hook, Fluent's own tail colour is what a Spinner wears", () => {
    const { container } = render(
      <FluentProvider theme={webLightTheme}>
        <Spinner aria-label="Working" />
      </FluentProvider>,
    );
    const el = container.querySelector(".fui-Spinner__spinner") as HTMLElement;
    expect(rulesFor(el.className.split(/\s+/)).some((r) => tailRule.test(r))).toBe(false);
  });

  it("every FluentProvider in the shell carries the hook", () => {
    const src = fs.readFileSync(path.join(__dirname, "App.tsx"), "utf8");
    const providers = src.match(/<FluentProvider\b[^>]*>/g) ?? [];
    expect(providers.length).toBeGreaterThan(0);
    for (const p of providers) expect(p).toContain("customStyleHooks_unstable={shellStyleHooks}");
  });
});
