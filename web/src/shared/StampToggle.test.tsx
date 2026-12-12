import fs from "node:fs";
import path from "node:path";
import { fireEvent, render, screen } from "@testing-library/react";
import { StampToggle } from "./StampToggle";

// A verdict stamp: a real button that says whether it is pressed, and leaves
// what a press does to its caller. Its colours are theme roles, never a colour.

describe("StampToggle", () => {
  it("is a button that says whether it is pressed", () => {
    const { rerender } = render(
      <StampToggle pressed={false} onClick={() => {}}>
        sev1
      </StampToggle>,
    );
    const stamp = screen.getByRole("button", { name: "sev1" });
    expect(stamp.getAttribute("aria-pressed")).toBe("false");
    expect(stamp.getAttribute("type")).toBe("button");
    rerender(
      <StampToggle pressed onClick={() => {}}>
        sev1
      </StampToggle>,
    );
    expect(screen.getByRole("button", { name: "sev1" }).getAttribute("aria-pressed")).toBe("true");
  });

  it("a press is the caller's, and a disabled stamp takes none", () => {
    const pressed: string[] = [];
    const { rerender } = render(
      <StampToggle pressed={false} onClick={() => pressed.push("sev2")}>
        sev2
      </StampToggle>,
    );
    fireEvent.click(screen.getByRole("button", { name: "sev2" }));
    expect(pressed).toEqual(["sev2"]);
    rerender(
      <StampToggle pressed={false} disabled onClick={() => pressed.push("again")}>
        sev2
      </StampToggle>,
    );
    fireEvent.click(screen.getByRole("button", { name: "sev2" }));
    expect(pressed).toEqual(["sev2"]);
  });

  it("names theme roles for its colours, and no colour of its own", () => {
    const source = fs.readFileSync(path.join(__dirname, "StampToggle.tsx"), "utf8");
    expect(source).toMatch(/roleTokens\.stampInk\b/);
    expect(source).toMatch(/roleTokens\.stampInkTint\b/);
    expect(source).toMatch(/roleTokens\.stampIdle\b/);
    expect(source).not.toMatch(/#[0-9a-fA-F]{3,8}\b|rgba?\(|hsla?\(/);
  });
});
