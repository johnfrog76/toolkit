import { render, screen } from "@testing-library/react";
import { TestHealth } from "./TestHealth";

// The last-run tag names the machine and the time, never a Space. The suites test
// the package, so a run is the same run in every Space; the route's `active_space`
// is the Space active when the page was drawn, which the run never recorded.

let response: Record<string, unknown> = {
  machine: "PC",
  active_space: "toolkit",
  days: [
    {
      date: "2026-10-06",
      passed: 10,
      total: 10,
      suites: [
        { suite: "Menu", result: "pass", passed: 10, total: 10, detail: "ok", description: "" },
      ],
    },
  ],
  last_run: "2026-10-06T12:00:00",
  streak: 3,
  machines: [
    {
      machine: "PC",
      timestamp: "2026-10-06T12:00:00",
      suites: {},
      halves: {
        cli: {
          half: "cli",
          result: "pass",
          passed: 10,
          failed: 0,
          skipped: 0,
          total: 10,
          seconds: 1,
          reason: "",
          timestamp: "",
        },
      },
    },
  ],
};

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

describe("TestHealth's last run", () => {
  it("names no Space, and reads the same after a Space switch", () => {
    const view = render(<TestHealth />);
    const tag = () => document.querySelector("[data-panel-tag]")?.textContent ?? "";
    const before = tag();
    expect(before).toMatch(/^Last run · PC \| /);
    expect(before).not.toMatch(/Space/);
    expect(before).not.toMatch(/toolkit/);
    response = { ...response, active_space: "another-space" };
    view.rerender(<TestHealth />);
    expect(tag()).toBe(before);
    expect(screen.queryByText(/another-space/)).toBeNull();
  });
});
