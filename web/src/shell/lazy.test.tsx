/**
 * shell/lazy.tsx: a lazy part draws its fallback first and the real component
 * once the chunk arrives, props intact; a null fallback draws nothing while
 * waiting (the header bell's case).
 */
import fs from "fs";
import path from "path";
import { render, screen } from "@testing-library/react";
import { PANEL_GRID_MIN_WIDTH_PX, PANEL_HEIGHT_PX, SHORT_PANEL_HEIGHT_PX } from "./panelHeight";
import { PageLoading, lazyPart } from "./lazy";

function Greeting({ name }: { name: string }) {
  return <p>hello {name}</p>;
}

describe("lazyPart", () => {
  it("shows the house fallback, then the picked export with its props", async () => {
    const Part = lazyPart(
      () => Promise.resolve({ Greeting }),
      (m) => m.Greeting,
    );
    render(<Part name="someone" />);
    expect(document.querySelector('[role="progressbar"]')).not.toBeNull();
    expect(await screen.findByText("hello someone")).toBeTruthy();
    expect(document.querySelector('[role="progressbar"]')).toBeNull();
  });

  it("draws nothing while waiting when the fallback is null", async () => {
    const Part = lazyPart(
      () => Promise.resolve({ Greeting }),
      (m) => m.Greeting,
      null,
    );
    const { container } = render(<Part name="quiet" />);
    expect(container.textContent).toBe("");
    expect(await screen.findByText("hello quiet")).toBeTruthy();
  });
});

describe("PageLoading", () => {
  it("is a status with a medium spinner and the default label", () => {
    const { container } = render(<PageLoading />);
    const status = screen.getByRole("status");
    expect(status.textContent).toBe("Loading...");
    expect(container.querySelector(".fui-Spinner")).not.toBeNull();
    expect(container.querySelector("main")).toBeNull();
  });

  it("takes a label, and draws the room in a main landmark of its own", () => {
    const { container } = render(<PageLoading label="Loading the deck..." ground="room" />);
    expect(screen.getByRole("status").textContent).toBe("Loading the deck...");
    expect(container.querySelector("main")).not.toBeNull();
  });

  it("draws the short panel height where panels stack, and the page height from the grid's breakpoint", () => {
    // Griffel's rules are not computed in jsdom, so the source is read, as the grid's own breakpoint is.
    const text = fs.readFileSync(path.join(__dirname, "lazy.tsx"), "utf8");
    const code = text.replace(/\/\*[\s\S]*?\*\//g, "").replace(/\/\/.*$/gm, "");
    // Only the panel style's own block counts, so a rule moved to another style does not pass.
    const panel = /\n {2}panel: \{([\s\S]*?)\n {2}\},/.exec(code)?.[1] ?? "";
    expect(SHORT_PANEL_HEIGHT_PX).toBeLessThan(PANEL_HEIGHT_PX);
    expect(panel.match(/height:/g)).toHaveLength(2);
    expect(panel).toContain("height: `${SHORT_PANEL_HEIGHT_PX}px`");
    expect(panel).toMatch(
      /\[`@media \(min-width: \$\{PANEL_GRID_MIN_WIDTH_PX\}px\)`\]: \{ height: `\$\{PANEL_HEIGHT_PX\}px` \}/,
    );
    expect(PANEL_GRID_MIN_WIDTH_PX).toBe(900);
  });
});
