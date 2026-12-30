import { act, render, screen, within } from "@testing-library/react";
import { QuarterLine, quarterLineText, timeLeft } from "./QuarterLine";
import type { GrowthResponse, PastQuarter, TrainingQuarter } from "./api.growth";

// The quarter's training line. The agent answers `trainingQuarter: null`
// when the active Space states no requirement, and the page then says nothing.
let growth: GrowthResponse | undefined;
jest.mock("./api.growth", () => ({
  useGetGrowthQuery: () => ({ data: growth }),
}));

const q = (over: Partial<TrainingQuarter> = {}): TrainingQuarter => ({
  quarter: "Q3 2026",
  hours: 6,
  required: 8,
  daysLeft: 14,
  planned: 0,
  ...over,
});

describe("the quarter line", () => {
  it("reads 'Q3: 6 of 8 hours, two weeks left'", () => {
    growth = { items: [], trainingQuarter: q() };
    render(<QuarterLine />);
    expect(screen.getByTestId("training-quarter").textContent).toBe(
      "Q3: 6 of 8 hours, two weeks left",
    );
  });

  it("adds planned hours only when there are some", () => {
    expect(quarterLineText(q({ planned: 4 }))).toBe("Q3: 6 of 8 hours, 4 planned, two weeks left");
    expect(quarterLineText(q({ planned: 0 }))).not.toContain("planned");
  });

  it("is absent when there is no requirement", () => {
    growth = { items: [], trainingQuarter: null };
    const { container } = render(<QuarterLine />);
    expect(container.textContent).toBe("");
    expect(screen.queryByTestId("training-quarter")).toBeNull();
  });

  it("is absent from an older agent that does not send the field", () => {
    growth = { items: [] };
    const { container } = render(<QuarterLine />);
    expect(container.textContent).toBe("");
  });

  it("says the time left in days inside two weeks and weeks after", () => {
    expect(timeLeft(0)).toBe("last day");
    expect(timeLeft(1)).toBe("1 day left");
    expect(timeLeft(9)).toBe("9 days left");
    expect(timeLeft(14)).toBe("two weeks left");
    expect(timeLeft(45)).toBe("six weeks left");
  });
});

const past: PastQuarter[] = [
  { quarter: "Q2 2026", hours: 13, met: true },
  { quarter: "Q1 2026", hours: 4, met: false },
  { quarter: "Q4 2025", hours: 12, met: true },
  { quarter: "Q3 2025", hours: 0, met: false },
];

describe("the earlier quarters", () => {
  const entries = () =>
    within(screen.getByRole("list", { name: "Earlier quarters" })).getAllByRole("listitem");

  it("lists them in the agent's order, with the year only outside this one", () => {
    growth = { items: [], trainingQuarter: q({ required: 12, past }) };
    render(<QuarterLine />);
    expect(entries().map((li) => li.textContent)).toEqual([
      "Q2: 13 of 12, met",
      "Q1: 4 of 12, not met",
      "Q4 2025: 12 of 12, met",
      "Q3 2025: 0 of 12, not met",
    ]);
    expect(screen.getByTestId("training-quarter").textContent).toBe(
      "Q3: 6 of 12 hours, two weeks left",
    );
  });

  it("draws a hidden check on a met quarter only", () => {
    growth = { items: [], trainingQuarter: q({ required: 12, past }) };
    render(<QuarterLine />);
    const checks = entries().map((li) => li.querySelectorAll('svg[aria-hidden="true"]').length);
    expect(checks).toEqual([1, 0, 1, 0]);
  });

  it.each([
    [8, "8 hours"],
    [12, "12 hours"],
    [1, "1 hour"],
  ])("labels the info icon with the Space's %i hours", (required, amount) => {
    growth = { items: [], trainingQuarter: q({ required, past }) };
    render(<QuarterLine />);
    const icon = screen.getByRole("img", {
      name: `Completed trainings count in the quarter they end in. ${amount} a quarter meets the requirement.`,
    });
    expect(icon.getAttribute("tabindex")).toBe("0");
    expect(entries()[3].contains(icon)).toBe(true);
    act(() => icon.focus());
    expect(document.activeElement).toBe(icon);
  });

  it.each([undefined, []])("draws the line alone when past is %j", (none) => {
    growth = { items: [], trainingQuarter: q({ past: none }) };
    const { container } = render(<QuarterLine />);
    expect(container.textContent).toBe("Q3: 6 of 8 hours, two weeks left");
    expect(container.firstElementChild).toBe(screen.getByTestId("training-quarter"));
    expect(screen.queryByRole("list")).toBeNull();
    expect(screen.queryByRole("img")).toBeNull();
  });
});
