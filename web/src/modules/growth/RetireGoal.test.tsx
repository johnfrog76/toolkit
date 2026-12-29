import { act, fireEvent, render, screen } from "@testing-library/react";
import { BRIDGE } from "../../shell/consts";
import { RetireGoalDialog } from "./RetireGoal";

// Archiving a growth item asks through the house's one confirm -- "Are you
// sure?", "Archive goal "<title>"?", Cancel and Archive -- and a refusal from
// `NewGrowth -Close` stays in it, in the verb's own words. Afterwards the
// result is said in the question's words.
let answer: {
  status: string;
  exit_code?: number;
  error?: string | null;
  output?: string | null;
} = {
  status: "success",
};
const run = jest.fn(() => ({ unwrap: () => Promise.resolve(answer) }));
jest.mock("./api.growth", () => ({
  useRunNewGrowthMutation: () => [run, { isLoading: false }],
}));

beforeEach(() => run.mockClear());

function mount(onOpenChange = jest.fn(), onRetired = jest.fn(), type = "goal") {
  render(
    <RetireGoalDialog
      filename="goal-rust.md"
      title="Learn Rust"
      type={type}
      open
      onOpenChange={onOpenChange}
      onRetired={onRetired}
    />,
  );
  return onOpenChange;
}

describe("retiring a growth item", () => {
  it('asks Are you sure?, then Archive goal "<title>"?, with Cancel and Archive', () => {
    mount();
    const dialog = screen.getByRole("dialog");
    expect(dialog.textContent).toMatch(/^Are you sure\?/);
    expect(dialog.textContent).toMatch(/Archive goal "Learn Rust"\?/);
    expect(screen.getByRole("button", { name: "Cancel" })).toBeTruthy();
    expect(screen.getByRole("button", { name: "Archive" })).toBeTruthy();
  });

  it("names a training by its own kind", () => {
    mount(jest.fn(), jest.fn(), "training");
    expect(screen.getByRole("dialog").textContent).toMatch(/Archive training "Learn Rust"\?/);
  });

  it("says what happened, in the question's words", async () => {
    answer = { status: "success" };
    const onRetired = jest.fn();
    mount(jest.fn(), onRetired);
    await act(async () => {
      fireEvent.click(screen.getByRole("button", { name: "Archive" }));
    });
    expect(onRetired).toHaveBeenCalledWith(`Archived goal "Learn Rust".`);
  });

  it("Cancel runs nothing", () => {
    const onOpenChange = mount();
    fireEvent.click(screen.getByRole("button", { name: "Cancel" }));
    expect(run).not.toHaveBeenCalled();
    expect(onOpenChange).toHaveBeenCalledWith(false);
  });

  it("a stated refusal stays in the dialog, in the verb's words, drawn plainly and announced", async () => {
    answer = {
      status: "error",
      exit_code: BRIDGE.refusalExitCode,
      error: "Already retired.",
      output: null,
    };
    const onOpenChange = mount();
    await act(async () => {
      fireEvent.click(screen.getByRole("button", { name: "Archive" }));
    });
    expect(run).toHaveBeenCalledTimes(1);
    expect(screen.queryByRole("alert")).toBeNull();
    expect(screen.getByRole("status").textContent).toContain("Already retired.");
    expect(onOpenChange).not.toHaveBeenCalledWith(false);
  });

  it("a command that failed without saying why is still an alert", async () => {
    answer = { status: "error", exit_code: 1, error: "", output: null };
    mount();
    await act(async () => {
      fireEvent.click(screen.getByRole("button", { name: "Archive" }));
    });
    expect(screen.getByRole("alert").textContent).toContain("Unknown error");
    expect(screen.getByRole("status").textContent).toBe("");
  });

  it("an agent that does not answer is still an alert", async () => {
    run.mockImplementationOnce(() => ({ unwrap: () => Promise.reject(new Error("down")) }));
    mount();
    await act(async () => {
      fireEvent.click(screen.getByRole("button", { name: "Archive" }));
    });
    expect(screen.getByRole("alert").textContent).toContain("Could not reach the agent");
  });
});
