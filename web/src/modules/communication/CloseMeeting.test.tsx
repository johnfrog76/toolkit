import { act, fireEvent, render, screen } from "@testing-library/react";
import { CloseMeetingDialog } from "./CloseMeeting";

// Closing a meeting asks the house question -- "Are you sure?", then "Close
// meeting "<title>"?", Cancel and Close -- runs `MeetingAgenda -Close` through
// the bridge, and says what happened in the question's words.
let answer: { status: string; error?: string | null; output?: string | null } = {
  status: "success",
};
const run = jest.fn((_arg: { params: string[] }) => ({ unwrap: () => Promise.resolve(answer) }));
jest.mock("./api.communication", () => ({
  useRunMeetingAgendaMutation: () => [run, { isLoading: false }],
}));

beforeEach(() => {
  run.mockClear();
  answer = { status: "success" };
});

// The dialog's dismiss top right is named "Close"; the act's button shows
// "Close" and is read as "Close meeting", so the two never share a name.
const closeButton = () => screen.getByRole("button", { name: "Close meeting" });

function mount(onClose = jest.fn(), onClosed = jest.fn()) {
  render(
    <CloseMeetingDialog
      filename="2026-12-04.md"
      date="2026-12-04"
      title="1:1 — Friday, December 4"
      onClose={onClose}
      onClosed={onClosed}
    />,
  );
  return { onClose, onClosed };
}

describe("closing a meeting", () => {
  it('asks Are you sure?, then Close meeting "<title>"?, with Cancel and Close', () => {
    mount();
    const dialog = screen.getByRole("dialog");
    expect(dialog.textContent).toMatch(/^Are you sure\?/);
    expect(dialog.textContent).toMatch(/Close meeting "1:1 — Friday, December 4"\?/);
    expect(screen.getByRole("button", { name: "Cancel" })).toBeTruthy();
    expect(closeButton().textContent).toBe("Close");
    expect(screen.getByRole("button", { name: "Close" }).textContent).toBe("");
    expect(run).not.toHaveBeenCalled();
  });

  it("Close runs the verb, and says what happened in the question's words", async () => {
    const { onClosed } = mount();
    await act(async () => {
      fireEvent.click(closeButton());
    });
    expect(run).toHaveBeenCalledTimes(1);
    // Opened from no card's menu: the line is read where it is shown.
    expect(onClosed).toHaveBeenCalledWith(`Closed meeting "1:1 — Friday, December 4".`, false);
  });

  it("a refusal stays in the dialog, in the verb's words", async () => {
    answer = { status: "error", error: "Already in archive/.", output: null };
    const { onClosed } = mount();
    await act(async () => {
      fireEvent.click(closeButton());
    });
    expect(screen.getByRole("alert").textContent).toContain("Already in archive/.");
    expect(onClosed).not.toHaveBeenCalled();
  });
});
