import { render, screen } from "@testing-library/react";
import { StatChip, StatChips } from "./StatChip";

describe("StatChip", () => {
  it("says the label and the figure for a pass", () => {
    render(
      <StatChips>
        <StatChip label="Passed" value="100%" tone="pass" />
        <StatChip label="Day streak" value="3" />
      </StatChips>,
    );
    expect(screen.getByText("Passed 100%")).toBeTruthy();
    expect(screen.getByText("Day streak 3")).toBeTruthy();
    expect(document.querySelector("[data-stat-chips]")).not.toBeNull();
    expect(document.querySelectorAll("[data-failed]")).toHaveLength(0);
  });

  it("says the failure count instead, in the failure colour", () => {
    render(<StatChip label="Web UI" value="98%" failures={2} />);
    const chip = screen.getByText("Web UI · 2 failures");
    expect(chip.hasAttribute("data-failed")).toBe(true);
    expect(chip.getAttribute("data-tone")).toBe("danger");
    expect(chip.className).toMatch(/fui-Badge/);
    expect(screen.queryByText(/98%/)).toBeNull();
  });

  it("uses the singular for one failure", () => {
    render(<StatChip label="CLI" failures={1} />);
    expect(screen.getByText("CLI · 1 failure")).toBeTruthy();
  });

  it("is named by its visible text", () => {
    render(<StatChip label="Agent" value="100%" tone="pass" />);
    expect(screen.getByText("Agent 100%").textContent).toBe("Agent 100%");
    expect(screen.getByText("Agent 100%").hasAttribute("aria-label")).toBe(false);
  });
});
