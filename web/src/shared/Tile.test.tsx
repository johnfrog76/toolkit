/**
 * The shared tile and its grid (#688, #689): the one control the Modules and
 * Environment panels draw, so an improvement lands in both. jsdom has no
 * layout, so the grid is held to its style contract -- two columns at most,
 * the minimum tile width, rows of one height, judged from the panel's own
 * width with no viewport query -- and the tile to its structure: the body is
 * one button, and a corner control or anything under the body is its sibling.
 */
import { fireEvent, render, screen } from "@testing-library/react";
import { FluentProvider, Switch } from "@fluentui/react-components";
import { rulesOf } from "../shell/kinds/panelShapeAssert";
import { fluentThemeFor } from "../shell/theme";
import { FIRST_LIGHT, themeById } from "../shell/themeList";
import type { ToolkitTheme } from "../shell/themeList";
import { TILE_GRID_COLUMNS, TILE_MIN_WIDTH_PX, Tile, TileGrid, tileSubId } from "./Tile";

const theme = themeById(FIRST_LIGHT) as ToolkitTheme;

function draw(node: React.ReactNode) {
  return render(<FluentProvider theme={fluentThemeFor(theme)}>{node}</FluentProvider>);
}

describe("the tile grid", () => {
  it("states at most two equal columns, the minimum tile width, and rows of one height", () => {
    // The rule as written: two while half the width keeps a tile's minimum, one when it would not.
    expect(TILE_GRID_COLUMNS).toBe(
      `repeat(auto-fit, minmax(max(${TILE_MIN_WIDTH_PX}px, calc((100% - var(--spacingVerticalM)) / 2 - 0.5px)), 1fr))`,
    );
    // The half-width term carries slack, so sub-pixel rounding cannot drop it to one column.
    expect(TILE_GRID_COLUMNS).toMatch(/\/ 2 - 0\.5px\)/);
    draw(
      <TileGrid>
        <span>a</span>
      </TileGrid>,
    );
    const grid = document.querySelector("[data-tile-grid]")!;
    const rules = rulesOf(grid);
    expect(rules).toMatch(/display:\s*grid/);
    expect(rules).toMatch(/grid-auto-rows:\s*1fr/);
    // Fit decides the columns, not the viewport: no media query on the grid.
    expect(rules).not.toMatch(/@media/);
  });

  it("lays every child out in order", () => {
    draw(
      <TileGrid>
        {["one", "two", "three"].map((t) => (
          <Tile key={t} id={t} title={t} nameBefore="Open " onOpen={() => undefined} />
        ))}
      </TileGrid>,
    );
    const grid = document.querySelector("[data-tile-grid]")!;
    expect(Array.from(grid.children).map((c) => c.getAttribute("data-tile"))).toEqual([
      "one",
      "two",
      "three",
    ]);
  });
});

describe("a tile", () => {
  it("is one button named by what it shows, with no aria-label, and described from beside it (#731)", () => {
    const onOpen = jest.fn();
    draw(
      <Tile
        id="hub"
        title="Hub folder"
        nameBefore="Open "
        nameAfter=" settings"
        subtitle="~/hub · readable"
        described="/srv/people/u/hub -- readable"
        onOpen={onOpen}
      />,
    );
    const button = screen.getByRole("button", { name: "Open Hub folder settings" });
    // WCAG 2.5.3: the name holds the visible title, so no aria-label overrides it.
    expect(button.hasAttribute("aria-label")).toBe(false);
    expect(button.getAttribute("aria-describedby")).toBe(tileSubId("hub"));
    // The description is a sibling of the button, so it is not part of its name.
    const sub = document.getElementById(tileSubId("hub"))!;
    expect(button.contains(sub)).toBe(false);
    expect(sub.getAttribute("aria-live")).toBe("polite");
    expect(document.getElementById(tileSubId("hub"))?.textContent).toBe(
      "/srv/people/u/hub -- readable",
    );
    fireEvent.click(button);
    expect(onOpen).toHaveBeenCalledTimes(1);
  });

  it("puts the corner control and what sits under it beside the body button, never inside", () => {
    draw(
      <Tile
        id="growth"
        title="Growth"
        nameBefore="Open "
        nameAfter=" settings"
        subtitle="Growth tab"
        onOpen={() => undefined}
        corner={<Switch aria-label="Growth" />}
      >
        <button type="button">Sync the hub</button>
      </Tile>,
    );
    const body = screen.getByRole("button", { name: "Open Growth settings" });
    const corner = screen.getByRole("switch", { name: "Growth" });
    const under = screen.getByRole("button", { name: "Sync the hub" });
    expect(body.contains(corner)).toBe(false);
    expect(body.contains(under)).toBe(false);
    expect(body.querySelector("button, input")).toBeNull();
    const tile = document.querySelector('[data-tile="growth"]')!;
    expect(tile.contains(corner) && tile.contains(under)).toBe(true);
  });

  it("with nowhere to go, is not a button and draws no chevron", () => {
    draw(<Tile id="still" title="Bridge host" subtitle="No pwsh · install PowerShell 7" />);
    expect(document.querySelector('[data-tile="still"] button')).toBeNull();
    expect(document.querySelector('[data-tile="still"] [data-tile-chevron]')).toBeNull();
    expect(document.querySelector('[data-tile="still"]')?.textContent).toContain("Bridge host");
  });

  it("draws a danger line only when asked, and says an expanding body is open", () => {
    draw(
      <Tile
        id="sum"
        title="All 7 checks pass"
        nameAfter=". Show the checks"
        onOpen={() => undefined}
        expanded
        controls="list"
      />,
    );
    const button = screen.getByRole("button", { name: "All 7 checks pass. Show the checks" });
    expect(button.getAttribute("aria-expanded")).toBe("true");
    expect(button.getAttribute("aria-controls")).toBe("list");
    // No subtitle, nothing to describe it by.
    expect(button.getAttribute("aria-describedby")).toBeNull();
  });

  it("shows keyboard focus with Fluent's own ring, the one the switch beside it draws", () => {
    draw(
      <>
        <Tile id="hub" title="Hub folder" nameBefore="Open " onOpen={() => undefined} />
        <Switch label="Beside it" />
      </>,
    );
    const body = screen.getByRole("button", { name: "Open Hub folder" });
    const beside = document.querySelector(".fui-Switch")!;
    // Fluent's createFocusOutlineStyle: a 2px ring in the focus stroke, drawn on ::after while
    // tabster marks the element as keyboard-focused.
    const ring =
      /\[data-fui-focus-(visible|within)\][^{]*::after\s*\{[^}]*border:\s*2px solid var\(--colorStrokeFocus2\)/;
    expect(rulesOf(beside)).toMatch(ring);
    expect(rulesOf(body)).toMatch(ring);
    // The ring is placed from the box it surrounds, so the box is its positioning context.
    expect(rulesOf(body)).toMatch(/position:\s*relative/);
    // The browser's own outline is put away, as createFocusOutlineStyle does, and no
    // hand-drawn outline in another colour stands in for the ring.
    expect(rulesOf(body)).toMatch(/:focus-visible\s*\{[^}]*outline-style:\s*none/);
    expect(rulesOf(body)).not.toMatch(/outline:[^;]*solid/);
    expect(rulesOf(body)).not.toMatch(/colorBrandStroke1/);
  });

  it("colours the line with the error colour on a danger tile, and only there", () => {
    draw(
      <>
        <Tile id="ok" title="Identity" subtitle="fine" onOpen={() => undefined} />
        <Tile
          id="bad"
          title="Hub folder"
          subtitle="read-only"
          tone="danger"
          onOpen={() => undefined}
        />
      </>,
    );
    const line = (id: string) => document.querySelector(`[data-tile="${id}"] [title]`)!;
    expect(rulesOf(line("bad"))).toMatch(/colorPaletteRedForeground1/);
    expect(rulesOf(line("ok"))).not.toMatch(/colorPaletteRed/);
  });
});
