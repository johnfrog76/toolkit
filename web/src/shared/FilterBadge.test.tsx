import { fireEvent, render, screen } from "@testing-library/react";
import { CHIP_APPEARANCES, THEMES, chipToken, themeById } from "../shell/themeList";
import { fluentThemeFor } from "../shell/theme";
import { FilterBadge } from "./FilterBadge";

function chip(active = true, count: number | null = 3) {
  const { unmount } = render(
    <FilterBadge label="x" count={count} active={active} onClick={() => {}} />,
  );
  const cls = screen.getByRole("radio").className;
  unmount();
  return cls;
}

/** The CSS the page holds for a class: Griffel inserts its rules through the CSSOM. */
function ruleFor(cls: string): string {
  const rules = Array.from(document.styleSheets).flatMap((sheet) =>
    Array.from(sheet.cssRules).map((r) => r.cssText),
  );
  const names = cls.split(" ");
  return rules.filter((r) => names.some((c) => r.includes(`.${c}`))).join("\n");
}

describe("FilterBadge", () => {
  // Selected is semibold, which is wider. A row of chips must not move when the choice
  // changes (smoke:studio holds it in a browser), so the label reserves its semibold width
  // in both states, with generated content that adds no text and no name.
  it("reserves the label's semibold width selected or not, and reads the label once", () => {
    for (const active of [true, false]) {
      const { unmount } = render(
        <FilterBadge label="Products" count={3} active={active} onClick={() => {}} />,
      );
      const radio = screen.getByRole("radio", { name: "Products 3" });
      const label = radio.querySelector<HTMLElement>("[data-chip-label]")!;
      expect(label.getAttribute("data-text")).toBe("Products");
      expect(label.textContent).toBe("Products");
      expect(radio.textContent).toBe("Products3");
      // jsdom drops `content: attr()`, so smoke:studio is what proves the sizer is drawn.
      const css = ruleFor(label.className);
      expect(css).toMatch(/::after\s*\{[^}]*visibility:\s*hidden/);
      expect(css).toMatch(/::after\s*\{[^}]*height:\s*0/);
      expect(css).toMatch(/::after\s*\{[^}]*font-weight:\s*var\(--fontWeightSemibold\)/);
      unmount();
    }
  });

  it("the Fluent theme carries each appearance's colour, per theme", () => {
    for (const t of THEMES) {
      const f = fluentThemeFor(t) as unknown as Record<string, string>;
      for (const a of CHIP_APPEARANCES) expect(f[chipToken(a)]).toBe(t.chips[a]);
    }
  });

  it("a selected chip's colour changes with the theme: dark and light differ", () => {
    const dark = fluentThemeFor(themeById("atlantis")!) as unknown as Record<string, string>;
    const light = fluentThemeFor(themeById("seaglass")!) as unknown as Record<string, string>;
    for (const a of CHIP_APPEARANCES) expect(dark[chipToken(a)]).not.toBe(light[chipToken(a)]);
  });

  // Selected is filled, one colour on every row: the theme's toolkitChipTabColorOne,
  // with the page's own background as the text, in semibold. A per-row fill turned
  // pink-red in the dark themes, and that tone is kept for real failures.
  it("a selected chip fills with toolkitChipTabColorOne, and with no other slot", () => {
    const rule = ruleFor(chip());
    expect(chipToken("tabColorOne")).toBe("toolkitChipTabColorOne");
    expect(rule).toMatch(/background-color:\s*var\(--toolkitChipTabColorOne\)/);
    expect(rule).toContain("var(--colorNeutralBackground1)");
    expect(rule).toContain("var(--fontWeightSemibold)");
    for (const other of CHIP_APPEARANCES.filter((o) => o !== "tabColorOne")) {
      expect(rule).not.toContain(`var(--${chipToken(other)})`);
    }
  });

  it("an unselected chip draws no slot colour", () => {
    expect(ruleFor(chip(false))).not.toContain("toolkitChip");
  });

  // A choice that would show nothing is dimmed, never disabled.
  it("a zero count dims the label and the chip stays clickable and focusable", () => {
    expect(ruleFor(chip(false, 0))).toContain("var(--colorNeutralForeground3)");
    expect(ruleFor(chip(false, 2))).not.toContain("var(--colorNeutralForeground3)");
    const onClick = jest.fn();
    render(<FilterBadge label="sev1" count={0} active={false} onClick={onClick} />);
    const radio = screen.getByRole("radio");
    expect(radio.tabIndex).toBe(0);
    expect(radio.getAttribute("aria-disabled")).toBeNull();
    fireEvent.click(radio);
    fireEvent.keyDown(radio, { key: " " });
    expect(onClick).toHaveBeenCalledTimes(2);
  });

  it("a selected zero chip is drawn selected, not dimmed", () => {
    expect(ruleFor(chip(true, 0))).toMatch(/var\(--toolkitChipTabColorOne\)/);
  });

  it("draws its count, a zero included, and null draws none", () => {
    const { rerender } = render(
      <FilterBadge label="a" count={0} active={false} onClick={() => {}} />,
    );
    expect(screen.getByRole("radio").textContent).toBe("a0");
    rerender(<FilterBadge label="a" count={null} active={false} onClick={() => {}} />);
    expect(screen.getByRole("radio").textContent).toBe("a");
  });
});
