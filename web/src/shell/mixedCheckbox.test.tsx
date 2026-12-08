import { render } from "@testing-library/react";
import { Checkbox, FluentProvider } from "@fluentui/react-components";
import type { CheckboxProps } from "@fluentui/react-components";
import { CUSTOM_STYLE_HOOKS } from "./mixedCheckbox";
import { MIXED_HOVER_TOKEN, fluentThemeFor } from "./theme";
import { themeById } from "./themeList";

// mixedCheckbox.ts restyles a mixed checkbox and nothing else. Griffel writes one rule per class,
// so a checkbox's colours are read as the declarations of the rules its root's classes carry.
const aurora = fluentThemeFor(themeById("aurora")!);

function root(props: CheckboxProps, hooks: boolean): HTMLElement {
  const { container } = render(
    <FluentProvider theme={aurora} customStyleHooks_unstable={hooks ? CUSTOM_STYLE_HOOKS : {}}>
      <Checkbox label="Example" {...props} />
    </FluentProvider>,
  );
  return container.querySelector(".fui-Checkbox") as HTMLElement;
}

/** Every declaration the root's classes set, as `selector-suffix|property: value`. */
function declarations(el: HTMLElement): string[] {
  const classes = new Set(el.className.split(/\s+/));
  const out: string[] = [];
  for (const sheet of Array.from(document.styleSheets)) {
    for (const rule of Array.from(sheet.cssRules) as CSSStyleRule[]) {
      const m = /^\.([\w-]+)(:hover|:active)?$/.exec(rule.selectorText ?? "");
      if (!m || !classes.has(m[1])) continue;
      for (const prop of Array.from(rule.style)) {
        out.push(`${m[2] ?? ""}|${prop}: ${rule.style.getPropertyValue(prop).trim()}`);
      }
    }
  }
  return out.sort();
}

const BORDER = "--fui-Checkbox__indicator--borderColor";
const MARK = "--fui-Checkbox__indicator--color";

describe("a mixed checkbox's colours", () => {
  it("at rest its border is the checked box's colour, on hover its border and mark the mixed hover", () => {
    const d = declarations(root({ checked: "mixed" }, true));
    expect(d).toEqual(
      expect.arrayContaining([
        `|${BORDER}: var(--colorCompoundBrandBackground)`,
        `:hover|${BORDER}: var(--${MIXED_HOVER_TOKEN})`,
        `:hover|${MARK}: var(--${MIXED_HOVER_TOKEN})`,
        `|${MARK}: var(--colorCompoundBrandForeground1)`,
        `:active|${BORDER}: var(--colorCompoundBrandStrokePressed)`,
      ]),
    );
    // Fluent's own rest and hover border for the state are replaced, not stacked under it.
    expect(d.filter((x) => x.startsWith(`|${BORDER}`))).toHaveLength(1);
    expect(d.filter((x) => x.startsWith(`:hover|${BORDER}`))).toHaveLength(1);
  });

  it("without the hook, Fluent draws it in the shared stroke", () => {
    expect(declarations(root({ checked: "mixed" }, false))).toEqual(
      expect.arrayContaining([`|${BORDER}: var(--colorCompoundBrandStroke)`]),
    );
  });

  it.each<[string, CheckboxProps]>([
    ["unchecked", {}],
    ["checked", { checked: true }],
    ["mixed and disabled", { checked: "mixed", disabled: true }],
  ])("a checkbox %s is drawn exactly as Fluent draws it", (_state, props) => {
    expect(root(props, true).className).toBe(root(props, false).className);
  });

  it("the theme writes the mixed hover where the provider writes its tokens", () => {
    root({ checked: "mixed" }, true);
    const written = Array.from(document.styleSheets)
      .flatMap((sheet) => Array.from(sheet.cssRules) as CSSStyleRule[])
      .map((rule) => rule.style?.getPropertyValue(`--${MIXED_HOVER_TOKEN}`).trim())
      .filter(Boolean);
    expect(written).toContain("#6861e0");
  });
});
