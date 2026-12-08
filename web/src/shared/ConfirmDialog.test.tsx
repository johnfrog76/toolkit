import { fireEvent, render, screen } from "@testing-library/react";
import { ConfirmDialog } from "./ConfirmDialog";

// The one confirm: every act worth a second thought asks the same way --
// "Are you sure?", the act as a question naming the thing, Cancel and the act's
// own verb -- and a caller whose verb can refuse shows the refusal in place and
// holds the buttons while it runs. The verb is the caller's to name: there is
// no default button word, so a confirm without one does not compile.
describe("ConfirmDialog", () => {
  it("asks the house question, names the act, and runs nothing until its verb", () => {
    const onConfirm = jest.fn();
    const onCancel = jest.fn();
    render(
      <ConfirmDialog
        open
        what={'Archive card "Wallet ticket"?'}
        confirmLabel="Archive"
        onConfirm={onConfirm}
        onCancel={onCancel}
      />,
    );
    expect(screen.getByText("Are you sure?")).toBeTruthy();
    expect(screen.getByText('Archive card "Wallet ticket"?')).toBeTruthy();
    fireEvent.click(screen.getByRole("button", { name: "Cancel" }));
    expect(onCancel).toHaveBeenCalledTimes(1);
    expect(onConfirm).not.toHaveBeenCalled();
    fireEvent.click(screen.getByRole("button", { name: "Archive" }));
    expect(onConfirm).toHaveBeenCalledTimes(1);
  });

  it("holds both buttons while the act runs", () => {
    const onConfirm = jest.fn();
    render(
      <ConfirmDialog
        open
        busy
        what="Retire it."
        confirmLabel="Retire"
        onConfirm={onConfirm}
        onCancel={() => {}}
      />,
    );
    const cancel = screen.getByRole("button", { name: "Cancel" }) as HTMLButtonElement;
    expect(cancel.disabled).toBe(true);
    expect(screen.queryByRole("button", { name: "Retire" })).toBeNull();
    expect(screen.getByLabelText("Working...")).toBeTruthy();
  });

  it("shows a stated refusal in place, as an alert, and stays open", () => {
    render(
      <ConfirmDialog
        open
        what={'Close meeting "2026-12-04"?'}
        confirmLabel="Close"
        confirmName="Close meeting"
        message="A closed record for that date is already in archive/."
        onConfirm={() => {}}
        onCancel={() => {}}
      />,
    );
    expect(screen.getByRole("alert").textContent).toBe(
      "A closed record for that date is already in archive/.",
    );
    expect(screen.getByRole("button", { name: "Close" }).textContent).toBe("");
  });

  it("says nothing extra when there is no refusal", () => {
    render(
      <ConfirmDialog
        open
        what="Retire it."
        confirmLabel="Retire"
        onConfirm={() => {}}
        onCancel={() => {}}
      />,
    );
    expect(screen.queryByRole("alert")).toBeNull();
  });

  it("has no default button word: a confirm without its verb does not compile", () => {
    // tsc holds the type half (`npx tsc --noEmit`): the line below is an error
    // there, because confirmLabel is required. At run time the dialog draws no
    // Submit, OK, Yes or Confirm in its place.
    render(
      // @ts-expect-error -- confirmLabel is required: every caller names its verb.
      <ConfirmDialog open what="Retire it." onConfirm={() => {}} onCancel={() => {}} />,
    );
    for (const word of ["Submit", "OK", "Yes", "Confirm"]) {
      expect(screen.queryByRole("button", { name: word })).toBeNull();
    }
  });

  it("a verb that is also the dismiss's name gets its own: Close, read as Close meeting", () => {
    render(
      <ConfirmDialog
        open
        what={'Close meeting "2026-12-04"?'}
        confirmLabel="Close"
        confirmName="Close meeting"
        onConfirm={() => {}}
        onCancel={() => {}}
      />,
    );
    const act = screen.getByRole("button", { name: "Close meeting" });
    const dismiss = screen.getByRole("button", { name: "Close" });
    expect(act.textContent).toBe("Close");
    expect(act).not.toBe(dismiss);
    // The visible word starts the name, so what is seen and what is read agree.
    expect("Close meeting".startsWith(act.textContent ?? "-")).toBe(true);
  });

  it("is described by its question, so the act is announced with the title", () => {
    render(
      <ConfirmDialog
        open
        what={'Archive card "Wallet ticket"?'}
        confirmLabel="Archive"
        onConfirm={() => {}}
        onCancel={() => {}}
      />,
    );
    expect(
      screen.getByRole("dialog", {
        name: "Are you sure?",
        description: /Archive card "Wallet ticket"\?/,
      }),
    ).toBeTruthy();
  });
});
