import fs from "node:fs";
import path from "node:path";
import { lazy, memo } from "react";
import { render } from "@testing-library/react";
import { PageGrid } from "./cards";
import {
  PANEL_HEIGHT_PX,
  SHORT_PANEL_HEIGHT_PX,
  SHORT_PANEL_PROP,
  isShortPanel,
} from "./panelHeight";
import { panelRowsOf, tokenPx } from "./pageRowsAssert";
import { panelGap } from "./layoutTokens";
import { rulesOf } from "./kinds/panelShapeAssert";

/**
 * The short panels, held as structure: a panel that declares itself short is
 * stacked with the others in one slot at the end of the page, and the tall
 * panels pair first. jsdom lays nothing out, so the order and the rules each
 * element's classes carry are what is asserted.
 */

/** matchMedia as a browser answers it for the grid's one breakpoint. */
function setWide(wide: boolean) {
  (window as unknown as { matchMedia: unknown }).matchMedia = (query: string) => ({
    matches: wide,
    media: query,
    addEventListener: () => {},
    removeEventListener: () => {},
  });
}

beforeEach(() => setWide(true));
afterAll(() => {
  delete (window as unknown as { matchMedia?: unknown }).matchMedia;
});

const Tall = ({ name }: { name: string }) => <section data-stub-panel={name}>{name}</section>;
const Short = ({ name }: { name: string }) => <section data-stub-panel={name}>{name}</section>;
Short.shortPanel = true;

/** The System page's panels in the order the module returns them, the optional
 *  ones left out as the page leaves them out. */
function system({ testHealth, burn }: { testHealth: boolean; burn: boolean }) {
  return (
    <PageGrid>
      <Tall key="env" name="Environment" />
      <Short key="modules" name="Modules" />
      <Tall key="log" name="Log" />
      {testHealth ? <Tall key="th" name="Test Health" /> : null}
      {burn ? <Short key="burn" name="Burn" /> : null}
    </PageGrid>
  );
}

const names = (el: Element) =>
  Array.from(el.querySelectorAll("[data-stub-panel]")).map((e) =>
    e.getAttribute("data-stub-panel"),
  );

/** Each row as its panels, a stack as a nested list. */
function layout(root: ParentNode) {
  return panelRowsOf(root).map((row) =>
    Array.from(row.children).map((child) =>
      child.hasAttribute("data-short-stack") ? names(child) : child.getAttribute("data-stub-panel"),
    ),
  );
}

describe("short panels stack in one slot at the end of the page", () => {
  it("with every panel: Environment with Log, then Test Health beside the stack", () => {
    const { container } = render(system({ testHealth: true, burn: true }));
    expect(layout(container)).toEqual([
      ["Environment", "Log"],
      ["Test Health", ["Modules", "Burn"]],
    ]);
  });

  it("without the burn panel: Modules alone at the top of the slot", () => {
    const { container } = render(system({ testHealth: true, burn: false }));
    expect(layout(container)).toEqual([
      ["Environment", "Log"],
      ["Test Health", ["Modules"]],
    ]);
  });

  it("without Test Health: the slot ends the page alone, at half width", () => {
    const { container } = render(system({ testHealth: false, burn: true }));
    expect(layout(container)).toEqual([["Environment", "Log"], [["Modules", "Burn"]]]);
    const rows = panelRowsOf(container);
    expect(rulesOf(rows[1])).toMatch(/grid-template-columns:\s*1fr 1fr/);
  });

  it("without either: Modules ends the page alone", () => {
    const { container } = render(system({ testHealth: false, burn: false }));
    expect(layout(container)).toEqual([["Environment", "Log"], [["Modules"]]]);
  });

  it("under 900px nothing moves: the panels stay in the order the page gave them", () => {
    setWide(false);
    const { container } = render(system({ testHealth: true, burn: true }));
    expect(layout(container)).toEqual([
      ["Environment", "Modules"],
      ["Log", "Test Health"],
      ["Burn"],
    ]);
    expect(container.querySelector("[data-short-stack]")).toBeNull();
  });

  it("a page with no short panel is paired as it always was", () => {
    const { container } = render(
      <PageGrid>
        <Tall key="a" name="a" />
        <Tall key="b" name="b" />
        <Tall key="c" name="c" />
      </PageGrid>,
    );
    expect(layout(container)).toEqual([["a", "b"], ["c"]]);
    expect(container.querySelector("[data-short-stack]")).toBeNull();
  });

  it("the stack is a column whose gap is the row's, and nothing in it stretches", () => {
    const { container } = render(system({ testHealth: true, burn: true }));
    const rules = rulesOf(container.querySelector("[data-short-stack]") as HTMLElement);
    expect(rules).toMatch(/flex-direction:\s*column/);
    expect(rules).toMatch(/row-gap:\s*var\(--spacingHorizontalL\)/);
    expect(rules).not.toMatch(/margin|flex-grow/);
  });

  it("a one-column page (full) leaves every panel in its own row", () => {
    const { container } = render(
      <PageGrid full>
        <Short key="s" name="s" />
        <Tall key="t" name="t" />
      </PageGrid>,
    );
    expect(layout(container)).toEqual([["s"], ["t"]]);
  });
});

describe("the short panel's height", () => {
  it("two stacked, with the gap between, are exactly one tall panel", () => {
    expect(2 * SHORT_PANEL_HEIGHT_PX + tokenPx(panelGap)).toBe(PANEL_HEIGHT_PX);
  });

  it("is declared on the component and read from it, never from a name", () => {
    expect(isShortPanel(<Short name="x" />)).toBe(true);
    expect(isShortPanel(<Tall name="x" />)).toBe(false);
    expect(isShortPanel(<section />)).toBe(false);
    expect(isShortPanel(null)).toBe(false);
    expect(SHORT_PANEL_PROP).toBe("shortPanel");
  });

  it("a wrapper hides the flag: the component handed to the page must carry it", () => {
    const Wrapped = memo(Short);
    const Lazy = lazy(() => Promise.resolve({ default: Short }));
    expect(isShortPanel(<Wrapped name="x" />)).toBe(false);
    expect(isShortPanel(<Lazy name="x" />)).toBe(false);
    Object.assign(Wrapped, { shortPanel: true });
    expect(isShortPanel(<Wrapped name="x" />)).toBe(true);
  });

  it("Modules and the burn panel declare it, and the grid names neither", () => {
    const ado = path.join(__dirname, "../modules/ado");
    for (const [file, name] of [
      ["ModulesCard.tsx", "ModulesCard"],
      ["BurnCard.tsx", "BurnCard"],
    ]) {
      const text = fs.readFileSync(path.join(ado, file), "utf8");
      expect(text).toContain(`${name}[SHORT_PANEL_PROP] = true;`);
      expect(text).toContain('usePanelMinHeightClass("stat")');
    }
    const grid = fs.readFileSync(path.join(__dirname, "cards.tsx"), "utf8");
    expect(grid).not.toMatch(/ModulesCard|BurnCard/);
  });
});
