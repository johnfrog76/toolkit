import { act, fireEvent, render, screen } from "@testing-library/react";
import { BRIDGE } from "../../shell/consts";
import { CompleteGoalDialog } from "./CompleteGoal";

// Completing a goal asks through the house's one confirm; what the verb says
// when it will not stays in the dialog -- a stated refusal plainly, a failure
// as an alert.
let answer: {
  status: string;
  exit_code?: number;
  error?: string | null;
  output?: string | null;
} = { status: "success" };
const run = jest.fn(() => ({ unwrap: () => Promise.resolve(answer) }));
jest.mock("./api.growth", () => ({
  useRunNewGrowthMutation: () => [run, { isLoading: false }],
}));

beforeEach(() => run.mockClear());

const complete = async () => {
  render(
    <CompleteGoalDialog filename="goal-rust.md" title="Learn Rust" open onOpenChange={jest.fn()} />,
  );
  await act(async () => {
    fireEvent.click(screen.getByRole("button", { name: "Complete" }));
  });
};

describe("completing a goal", () => {
  it("a stated refusal is told plainly, as a status, with its hint", async () => {
    answer = {
      status: "error",
      exit_code: BRIDGE.refusalExitCode,
      error: "Already completed.",
      output: "Error: Already completed.\nHint:  Nothing to do.\n",
    };
    await complete();
    expect(screen.queryByRole("alert")).toBeNull();
    expect(screen.getByRole("status").textContent).toBe("Already completed.\nHint: Nothing to do.");
  });

  it("a failure is an alert", async () => {
    answer = { status: "error", exit_code: 1, error: "Boom.", output: null };
    await complete();
    expect(screen.getByRole("alert").textContent).toBe("✗ Failed: Boom.");
  });
});
