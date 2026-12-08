import { act, fireEvent, render, screen } from "@testing-library/react";
import { RetireGoalDialog } from "./RetireGoal";

// Archiving a growth item asks through the house's one confirm -- "Are you
// sure?", "Archive goal "<title>"?", Cancel and Archive -- and a refusal from
// `NewGrowth -Close` stays in it, in the verb's own words. Afterwards the
// result is said in the question's words.
let answer: { status: string; error?: string | null; output?: string | null } = {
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
    // Opened from no card's menu: the line is read where it is shown.
    expect(onRetired).toHaveBeenCalledWith(`Archived goal "Learn Rust".`, false);
  });

  it("Cancel runs nothing", () => {
    const onOpenChange = mount();
    fireEvent.click(screen.getByRole("button", { name: "Cancel" }));
    expect(run).not.toHaveBeenCalled();
    expect(onOpenChange).toHaveBeenCalledWith(false);
  });

  it("a refusal stays in the dialog, in the verb's words", async () => {
    answer = { status: "error", error: "Already retired.", output: null };
    const onOpenChange = mount();
    await act(async () => {
      fireEvent.click(screen.getByRole("button", { name: "Archive" }));
    });
    expect(run).toHaveBeenCalledTimes(1);
    expect(screen.getByRole("alert").textContent).toContain("Already retired.");
    expect(onOpenChange).not.toHaveBeenCalledWith(false);
  });
});
