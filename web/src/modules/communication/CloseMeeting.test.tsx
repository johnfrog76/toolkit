import { act, fireEvent, render, screen } from "@testing-library/react";
import { BRIDGE } from "../../shell/consts";
import { CloseMeetingDialog } from "./CloseMeeting";

// Archiving a meeting asks the house question -- "Are you sure?", then "Archive
// meeting "<title>"?", Cancel and Archive -- runs `MeetingAgenda -Close` through
// the bridge, and says what happened in the question's words.
let answer: {
  status: string;
  exit_code?: number;
  error?: string | null;
  output?: string | null;
} = {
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

// The dialog's dismiss top right is named "Close"; the act's button is
// Archive, so the two never share a name.
const archiveButton = () => screen.getByRole("button", { name: "Archive" });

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

describe("archiving a meeting", () => {
  it('asks Are you sure?, then Archive meeting "<title>"?, with Cancel and Archive', () => {
    mount();
    const dialog = screen.getByRole("dialog");
    expect(dialog.textContent).toMatch(/^Are you sure\?/);
    expect(dialog.textContent).toMatch(/Archive meeting "1:1 — Friday, December 4"\?/);
    expect(screen.getByRole("button", { name: "Cancel" })).toBeTruthy();
    expect(archiveButton().textContent).toBe("Archive");
    expect(screen.getByRole("button", { name: "Close" }).textContent).toBe("");
    expect(run).not.toHaveBeenCalled();
  });

  it("Archive runs MeetingAgenda -Close, and says what happened in the question's words", async () => {
    const { onClosed } = mount();
    await act(async () => {
      fireEvent.click(archiveButton());
    });
    expect(run).toHaveBeenCalledTimes(1);
    expect(JSON.stringify(run.mock.calls[0][0])).toContain("-Close");
    expect(onClosed).toHaveBeenCalledWith(`Archived meeting "1:1 — Friday, December 4".`);
  });

  it("a stated refusal stays in the dialog, in the verb's words, plainly", async () => {
    answer = {
      status: "error",
      exit_code: BRIDGE.refusalExitCode,
      error: "Already in archive/.",
      output: "Error: Already in archive/.\nHint:  Nothing to do.\n",
    };
    const { onClosed } = mount();
    await act(async () => {
      fireEvent.click(archiveButton());
    });
    expect(screen.queryByRole("alert")).toBeNull();
    expect(screen.getByRole("status").textContent).toBe(
      "Already in archive/.\nHint: Nothing to do.",
    );
    expect(onClosed).not.toHaveBeenCalled();
  });

  it("a failure stays in the dialog as an alert", async () => {
    answer = { status: "error", exit_code: 1, error: "Boom.", output: null };
    mount();
    await act(async () => {
      fireEvent.click(archiveButton());
    });
    expect(screen.getByRole("alert").textContent).toBe("✗ Failed: Boom.");
    expect(screen.getByRole("status").textContent).toBe("");
  });
});
