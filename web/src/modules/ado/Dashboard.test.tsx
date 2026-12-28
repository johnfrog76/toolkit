import { render, screen, within } from "@testing-library/react";
import { Dashboard } from "./Dashboard";
import type { DashboardResponse, ProjectPipelines } from "./api.ado";

// The Build panel reads /dashboard/pipelines/{project} as My Work reads
// /work-items: `ok` false is a read that failed, drawn as its own state with
// the agent's one sentence -- plainly, not in the error tone, which is kept for
// a serious failure; an answer with nothing in it is the plain empty state.
jest.mock("../../hooks/chartPalette", () => ({ useChartColors: () => ({}) }));
jest.mock("../../hooks/useWornTheme", () => ({ useWornTheme: () => ({ theme: "light" }) }));
jest.mock("recharts", () => ({
  PieChart: ({ children }: { children?: unknown }) => <div>{children as never}</div>,
  Pie: () => null,
  Cell: () => null,
  Tooltip: () => null,
  ResponsiveContainer: ({ children }: { children?: unknown }) => <div>{children as never}</div>,
}));
jest.mock("../../shell/api", () => ({ useGetEnvQuery: () => ({ data: undefined }) }));

const DASHBOARD: DashboardResponse = {
  tier: 1,
  projects: [{ project: "Demo", repo: "WebApp" }],
  repo: { last_commit: null, unpushed: 0, uncommitted: 0, recent_errors: 0 },
  pr_count: 0,
  work_item_count: 0,
};
let pipelines: ProjectPipelines = { project: "Demo", repo: "WebApp", runs: [] };
jest.mock("./api.ado", () => ({
  useGetDashboardQuery: () => ({
    data: DASHBOARD,
    isLoading: false,
    isFetching: false,
    refetch: jest.fn(),
  }),
  useGetDashboardPipelinesQuery: () => ({
    data: pipelines,
    isLoading: false,
    isFetching: false,
  }),
}));

// The agent's sentence is the agent's; the panel draws whatever it says.
const SIGN_IN = "The tracker did not answer: a stand-in sentence, then `some-tool --flag`.";

describe("Build: a failed pipelines read is a failure, an empty answer is empty", () => {
  it("ok false: the failed state, plainly, the agent's sentence, no tool output", () => {
    pipelines = { project: "Demo", repo: "WebApp", runs: [], reason: SIGN_IN, ok: false };
    render(<Dashboard />);
    // A degraded panel, not a serious failure: a status, no alert, no error tone.
    expect(screen.queryByRole("alert")).toBeNull();
    expect(within(screen.getByRole("status")).getByText("Could not load the builds")).toBeTruthy();
    // The backtick span is inline code: the words are there, the backticks are not.
    expect(document.body.querySelector("code")?.textContent).toBe("some-tool --flag");
    expect(document.body.textContent).toContain("a stand-in sentence, then some-tool --flag.");
    expect(document.body.textContent).not.toContain("`");
    // Nothing was read, so no chart claims "0 runs".
    expect(screen.queryByText(/runs$/)).toBeNull();
    expect(document.body.textContent).not.toMatch(/pipelines runs list|exit code/);
  });

  it("ok false with no sentence still draws the failure", () => {
    pipelines = { project: "Demo", repo: "WebApp", runs: [], ok: false };
    render(<Dashboard />);
    expect(screen.getByText("Could not load the builds")).toBeTruthy();
    expect(screen.getByText("Azure DevOps did not answer. Nothing was read.")).toBeTruthy();
    expect(screen.queryByRole("alert")).toBeNull();
    expect(screen.getByRole("status")).toBeTruthy();
  });

  it("an empty answer is the plain empty state, not the failed one", () => {
    pipelines = { project: "Demo", repo: "WebApp", runs: [], ok: true };
    render(<Dashboard />);
    expect(screen.queryByRole("alert")).toBeNull();
    expect(screen.getByText("No builds yet")).toBeTruthy();
    expect(screen.queryByText(/runs$/)).toBeNull();
  });

  it("an answer with runs draws them", () => {
    pipelines = {
      project: "Demo",
      repo: "WebApp",
      ok: true,
      runs: [
        {
          pipeline_name: "CI",
          result: "succeeded",
          branch: "main",
          finished: null,
          url: "https://example.invalid/build/7",
          build_id: 7,
        },
      ],
    };
    render(<Dashboard />);
    expect(screen.queryByRole("alert")).toBeNull();
    expect(screen.queryByText("No builds yet")).toBeNull();
    expect(screen.getByText("1 runs")).toBeTruthy();
    expect(screen.getByText("CI")).toBeTruthy();
  });
});

describe("Build: a run's open action is a single control", () => {
  it("each run opens from one tab stop, a link with a name, holding no button", () => {
    pipelines = {
      project: "Demo",
      repo: "WebApp",
      runs: [
        {
          pipeline_name: "CI",
          result: "succeeded",
          branch: "main",
          finished: null,
          url: "https://example.test/build/7",
          build_id: 7,
        },
      ],
    };
    render(<Dashboard />);
    const open = screen.getByRole("link", { name: "Open build" });
    expect(open.getAttribute("href")).toBe("https://example.test/build/7");
    expect(open.getAttribute("target")).toBe("_blank");
    // Not a link wrapped round a button: nothing focusable inside it, and no
    // button of the same name beside it.
    expect(open.querySelector("a, button")).toBeNull();
    expect(open.closest("a")).toBe(open);
    expect(open.parentElement?.closest("a")).toBeNull();
    expect(screen.queryByRole("button", { name: "Open build" })).toBeNull();
  });
});
