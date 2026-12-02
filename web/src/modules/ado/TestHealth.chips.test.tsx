import { render, screen } from "@testing-library/react";
import { TestHealth } from "./TestHealth";

// The card's verdicts: one chip per half and for the run, the last run as a
// tag under the header, failing suites first, and the badge first in each row.

const half = (name: string, passed: number, failed = 0) => ({
  half: name,
  result: failed ? "fail" : "pass",
  passed,
  failed,
  skipped: 0,
  total: passed + failed,
  seconds: 1,
  reason: "",
  timestamp: "",
});

const suite = (name: string, result: string, passed: number, total: number) => ({
  suite: name,
  result,
  passed,
  total,
  detail: "",
  description: "",
});

let response: unknown;

const build = (failing: boolean) => ({
  machine: "PC",
  active_space: "toolkit",
  days: [
    {
      date: "2026-11-08",
      passed: failing ? 98 : 100,
      total: 100,
      suites: [
        suite("Alpha", "pass", 50, 50),
        suite("Beta", failing ? "fail" : "pass", failing ? 48 : 50, 50),
        suite("Gamma", "pass", 0, 0),
      ],
    },
  ],
  last_run: "2026-11-08T12:00:00",
  streak: 3,
  machines: [
    {
      machine: "PC",
      timestamp: "2026-11-08T12:00:00",
      suites: {},
      halves: {
        agent: half("agent", 10),
        cli: half("cli", 80),
        web: failing ? half("web", 8, 2) : half("web", 10),
      },
    },
  ],
});

jest.mock("recharts", () => {
  const passthrough = ({ children }: { children?: unknown }) => <div>{children as never}</div>;
  return {
    BarChart: passthrough,
    Bar: () => null,
    XAxis: () => null,
    YAxis: () => null,
    Tooltip: () => null,
    ResponsiveContainer: passthrough,
  };
});
jest.mock("../../hooks/chartPalette", () => ({
  useChartColors: () => ({
    pass: "#0a0",
    fail: "#a00",
    warn: "#aa0",
    skip: "#888",
    grid: "#ccc",
    text: "#000",
  }),
}));
jest.mock("../../hooks/useWornTheme", () => ({ useWornTheme: () => ({ theme: "light" }) }));
jest.mock("./api.ado", () => ({
  useGetTestHistoryQuery: () => ({
    data: response,
    isLoading: false,
    isError: false,
    isFetching: false,
    refetch: jest.fn(),
  }),
  useRunCommandMutation: () => [jest.fn(), { isLoading: false }],
}));

describe("Test Health's chips, tag and rows", () => {
  it("reads a percentage on each chip when everything passes", () => {
    response = build(false);
    render(<TestHealth />);
    for (const text of ["Passed 100%", "Agent 100%", "CLI 100%", "Web UI 100%", "Day streak 3"]) {
      expect(screen.getByText(text)).toBeTruthy();
    }
    expect(document.querySelectorAll("[data-failed]")).toHaveLength(0);
  });

  it("says the failures in the failure colour, and a failed run ends the streak", () => {
    response = build(true);
    render(<TestHealth />);
    const web = screen.getByText("Web UI · 2 failures");
    expect(web.hasAttribute("data-failed")).toBe(true);
    expect(screen.getByText(/^Passed · \d+ failures?$/).hasAttribute("data-failed")).toBe(true);
    expect(screen.getByText("Agent 100%")).toBeTruthy();
    expect(screen.getByText("Day streak 0")).toBeTruthy();
  });

  it("leads with the last run as a tag, and leaves the foot to the pager", () => {
    response = build(false);
    render(<TestHealth />);
    const tag = document.querySelector("[data-panel-tag]")!;
    expect(tag.textContent).toMatch(/^Last run · PC \| .*, in the toolkit Space$/);
    expect(document.querySelector("[data-panel-footer]")?.textContent ?? "").not.toMatch(
      /Last run/,
    );
  });

  it("lists a failing suite first", () => {
    response = build(true);
    render(<TestHealth />);
    const rows = Array.from(document.querySelectorAll("[data-card-item]"));
    expect(rows.map((r) => r.querySelector("[data-row-text] strong")?.textContent)).toEqual([
      "Beta",
      "Alpha",
      "Gamma",
    ]);
  });

  it("draws the badge as each row's first element, then the count", () => {
    response = build(true);
    render(<TestHealth />);
    for (const row of Array.from(document.querySelectorAll("[data-card-item]"))) {
      const first = row.firstElementChild!;
      expect(first.querySelector(".fui-Badge")).not.toBeNull();
      expect(first.textContent).toMatch(/^(Pass|Fail|Skip)$/);
      expect(row.querySelector("[data-row-meta]")).not.toBeNull();
    }
  });
});
