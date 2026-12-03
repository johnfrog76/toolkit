import { fireEvent, render, screen } from "@testing-library/react";
import { ToolkitLog } from "./ToolkitLog";
import { expectListPanelShape, rulesOf } from "../../shell/kinds/panelShapeAssert";

// The Log card's two filters are native <select>s with no visible label,
// and axe's select-name (critical) found them nameless on the System page. A
// screen reader announces each by its aria-label, so the names are a contract.

jest.mock("recharts", () => {
  const passthrough = ({ children }: { children?: unknown }) => <div>{children as never}</div>;
  return {
    AreaChart: passthrough,
    Area: () => null,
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
  LOG_LATEST: 500,
  useGetLogEntriesQuery: () => ({
    data: {
      count: 1,
      entries: [
        {
          timestamp: "2026-10-07 09:00:00",
          type: "CMD",
          machine: "PC",
          source: "Status",
          detail: "ok",
        },
      ],
    },
    isLoading: false,
    isFetching: false,
    error: undefined,
    refetch: jest.fn(),
  }),
  useRunCommandMutation: () => [jest.fn()],
}));

describe("ToolkitLog's filters", () => {
  it("names the type and period selects", () => {
    render(<ToolkitLog />);
    expect(screen.getByRole("combobox", { name: "Entry type" })).toBeTruthy();
    expect(screen.getByRole("combobox", { name: "Period" })).toBeTruthy();
  });

  it("is a list panel of line items: one band each, the text whole and no tooltip", () => {
    const { container } = render(<ToolkitLog />);
    // The entry is older than the default week.
    fireEvent.change(screen.getByRole("combobox", { name: "Period" }), { target: { value: "0" } });
    const items = expectListPanelShape(container.querySelector<HTMLElement>("[data-panel-kind]")!, {
      titles: ["Status"],
      total: 1,
    });
    expect(items[0].textContent).toContain("09:00:00");
    expect(items[0].textContent).toContain("CMD");
    expect(items[0].textContent).toContain("Status ok");
    expect(items[0].querySelector("[title]")).toBeNull();
  });

  it("draws no divider under its last row, and a row that fits is not a button", () => {
    const { container } = render(<ToolkitLog />);
    fireEvent.change(screen.getByRole("combobox", { name: "Period" }), { target: { value: "0" } });
    expect(rulesOf(container.querySelector("[data-card-list]")!)).toMatch(
      /:last-child[^{]*\{[^}]*border-bottom-style:\s*none/,
    );
    expect(screen.queryByRole("button", { name: /Status/ })).toBeNull();
  });
});
