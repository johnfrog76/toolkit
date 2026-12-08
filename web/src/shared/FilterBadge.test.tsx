import { useState } from "react";
import { act, fireEvent, render, screen, within } from "@testing-library/react";
import { ArrowDown, ArrowLeft, ArrowRight, ArrowUp, Enter, Space } from "@fluentui/keyboard-keys";
import { CHIP_APPEARANCES, THEMES, chipToken, themeById } from "../shell/themeList";
import { fluentThemeFor } from "../shell/theme";
import { FilterBadge, FilterBadgeGroup } from "./FilterBadge";
import { pressKey, pressTab, tabStops } from "./keyboardPath.testHelper";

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

/** A row of chips held the way a page holds one: one choice, and a click picks it. */
function Row({
  initial,
  onPick,
  toggle = false,
}: {
  initial: string;
  onPick?: (v: string) => void;
  toggle?: boolean;
}) {
  const [value, setValue] = useState(initial);
  return (
    <>
      <button type="button">before</button>
      <FilterBadgeGroup aria-label="Status">
        {["all", "open", "closed"].map((v) => (
          <FilterBadge
            key={v}
            label={v}
            count={null}
            active={value === v}
            onClick={() => {
              const next = toggle && value === v ? "" : v;
              onPick?.(next);
              setValue(next);
            }}
          />
        ))}
      </FilterBadgeGroup>
      <button type="button">after</button>
    </>
  );
}

const radio = (name: string) => screen.getByRole("radio", { name });
const focused = () => document.activeElement?.textContent;

// The WAI-ARIA radio group pattern: one tab stop per group, on the selected chip (the first
// when none is); the arrow keys move within the group, wrapping, and select as they move;
// Space and Enter select the focused chip.
describe("FilterBadgeGroup", () => {
  it("is one tab stop, on the selected chip: Tab walks past the rest of the group", () => {
    render(<Row initial="open" />);
    expect(
      within(screen.getByRole("radiogroup", { name: "Status" })).getAllByRole("radio"),
    ).toHaveLength(3);
    act(() => screen.getByRole("button", { name: "before" }).focus());
    expect(pressTab()).toBe(radio("open"));
    expect(pressTab()).toBe(screen.getByRole("button", { name: "after" }));
    expect(pressTab(true)).toBe(radio("open"));
    expect(radio("all").tabIndex).toBe(-1);
    expect(radio("closed").tabIndex).toBe(-1);
  });

  it("with nothing selected, the first chip is the tab stop", () => {
    render(<Row initial="" />);
    act(() => screen.getByRole("button", { name: "before" }).focus());
    expect(pressTab()).toBe(radio("all"));
    expect(tabStops().filter((el) => el.getAttribute("role") === "radio")).toEqual([radio("all")]);
  });

  it("the arrow keys move within the group and select what they land on, wrapping at the ends", () => {
    const onPick = jest.fn();
    render(<Row initial="open" onPick={onPick} />);
    act(() => radio("open").focus());
    pressKey(ArrowRight);
    expect(focused()).toBe("closed");
    expect(radio("closed").getAttribute("aria-checked")).toBe("true");
    pressKey(ArrowDown);
    expect(focused()).toBe("all");
    expect(radio("all").getAttribute("aria-checked")).toBe("true");
    pressKey(ArrowLeft);
    expect(focused()).toBe("closed");
    pressKey(ArrowUp);
    expect(focused()).toBe("open");
    expect(onPick.mock.calls.map(([v]) => v)).toEqual(["closed", "all", "closed", "open"]);
    // The tab stop moved with the choice: still one, on the chip now selected.
    expect(tabStops().filter((el) => el.getAttribute("role") === "radio")).toEqual([radio("open")]);
  });

  it("Space and Enter select the focused chip; an arrow onto a chip already selected does not toggle it", () => {
    const onPick = jest.fn();
    render(<Row initial="" onPick={onPick} toggle />);
    act(() => radio("all").focus());
    pressKey(Space);
    expect(onPick).toHaveBeenLastCalledWith("all");
    pressKey(ArrowRight);
    expect(onPick).toHaveBeenLastCalledWith("open");
    pressKey(Enter);
    // Enter on the selected chip is its click: this row's click toggles back to none.
    expect(onPick).toHaveBeenLastCalledWith("");
    expect(onPick).toHaveBeenCalledTimes(3);
  });

  // A run of arrows is one first choice and its continuations; a press, or the focus leaving
  // the group, ends the run. An address-backed row pushes the first and replaces with the rest.
  it("says how each chip was chosen: a run of arrows continues until a press or the focus leaves", () => {
    const how = jest.fn();
    render(
      <>
        <button type="button">before</button>
        <FilterBadgeGroup aria-label="Status">
          {["all", "open", "closed"].map((v) => (
            <FilterBadge key={v} label={v} count={null} active={false} onClick={how} />
          ))}
        </FilterBadgeGroup>
      </>,
    );
    const arrow = (continues: boolean) => ({ via: "arrow", continues });
    act(() => radio("all").focus());
    pressKey(ArrowRight);
    pressKey(ArrowRight);
    pressKey(ArrowRight);
    pressKey(Space);
    pressKey(ArrowLeft);
    pressKey(ArrowLeft);
    act(() => screen.getByRole("button", { name: "before" }).focus());
    act(() => radio("open").focus());
    pressKey(ArrowRight);
    fireEvent.click(radio("all"));
    expect(how.mock.calls.map(([c]) => c)).toEqual([
      arrow(false),
      arrow(true),
      arrow(true),
      { via: "press", continues: false },
      arrow(false),
      arrow(true),
      arrow(false),
      { via: "press", continues: false },
    ]);
  });

  it("a modified arrow is not the group's: the browser keeps it", () => {
    const onPick = jest.fn();
    render(<Row initial="open" onPick={onPick} />);
    act(() => radio("open").focus());
    fireEvent.keyDown(radio("open"), { key: ArrowRight, altKey: true });
    expect(focused()).toBe("open");
    expect(onPick).not.toHaveBeenCalled();
  });

  it("a chip outside a group keeps its own tab stop", () => {
    render(<FilterBadge label="x" count={null} active={false} onClick={() => {}} />);
    expect(screen.getByRole("radio").tabIndex).toBe(0);
  });
});
