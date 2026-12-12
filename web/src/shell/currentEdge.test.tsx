import { render } from "@testing-library/react";
import { Button, FluentProvider, mergeClasses, webDarkTheme } from "@fluentui/react-components";
import { useCurrentEdgeClass } from "./currentEdge";

/**
 * The current tab's edge, held as behaviour. A primary button writes a transparent
 * border for rest, hover and pressed; the edge replaces each only if no class left
 * on the element still carries `transparent`. Which of two rules wins otherwise is
 * the stylesheet's insertion order, so the page is committed once with the edge's
 * styles and no Button -- the app's first commit is a spinner -- before the Button
 * mounts.
 */

function rulesFor(classes: string[]): string[] {
  const out: string[] = [];
  document.querySelectorAll("style").forEach((sheetEl) => {
    for (const rule of Array.from((sheetEl as HTMLStyleElement).sheet?.cssRules ?? [])) {
      const text = rule.cssText;
      if (classes.some((c) => text.includes(`.${c}`))) out.push(text);
    }
  });
  return out;
}

function Page({ shown }: { shown: boolean }) {
  const edge = useCurrentEdgeClass();
  return shown ? (
    <Button as="a" href="/x" appearance="primary" className={mergeClasses(edge)} data-t="tab">
      x
    </Button>
  ) : null;
}

it("no class left on the current tab sets a border colour to transparent, in any state", () => {
  const tree = (shown: boolean) => (
    <FluentProvider theme={webDarkTheme}>
      <Page shown={shown} />
    </FluentProvider>
  );
  const { container, rerender } = render(tree(false));
  expect(container.querySelector("[data-t=tab]")).toBeNull();
  rerender(tree(true));
  const el = container.querySelector("[data-t=tab]")!;
  const rules = rulesFor(el.className.split(/\s+/));
  const borders = rules.filter((r) => /border-(top|right|bottom|left)-color/.test(r));
  // The three states are drawn by the edge: rest, hover and pressed.
  for (const state of [/:hover:active/, /:hover[^:]*\{/, /^\.[\w-]+\s*\{/]) {
    expect(
      borders.some((r) => state.test(r) && /BrandStroke|--colorCompoundBrandStroke/.test(r)),
    ).toBe(true);
  }
  expect(borders.filter((r) => /:\s*transparent/.test(r))).toEqual([]);
});
