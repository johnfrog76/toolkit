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
        what={'Close issue "#12"?'}
        confirmLabel="Close"
        confirmName="Close issue"
        message="The issue is already closed."
        onConfirm={() => {}}
        onCancel={() => {}}
      />,
    );
    expect(screen.getByRole("alert").textContent).toBe("The issue is already closed.");
    expect(screen.getByRole("button", { name: "Close" }).textContent).toBe("");
  });

  it("draws a stated refusal plainly, in the dialog's secondary text colour, announced politely", () => {
    render(
      <ConfirmDialog
        open
        what={'Archive card "Wallet ticket"?'}
        confirmLabel="Archive"
        message={{ text: "The pull request has not merged yet.", refused: true }}
        onConfirm={() => {}}
        onCancel={() => {}}
      />,
    );
    expect(screen.queryByRole("alert")).toBeNull();
    const line = screen.getByRole("status");
    expect(line.textContent).toBe("The pull request has not merged yet.");
    expect(line.style.color).not.toContain("Red");
    expect(line.style.color).toContain("colorNeutralForeground2");
  });

  it("keeps the error colour and the alert for a failure notice", () => {
    render(
      <ConfirmDialog
        open
        what="Retire it."
        confirmLabel="Retire"
        message={{ text: "Could not reach the agent.", refused: false }}
        onConfirm={() => {}}
        onCancel={() => {}}
      />,
    );
    const line = screen.getByRole("alert");
    expect(line.textContent).toBe("Could not reach the agent.");
    expect(line.style.color).toContain("Red");
    expect(screen.getByRole("status").textContent).toBe("");
  });

  it("sets the note off from the question and the buttons, and an empty status region takes no room", () => {
    const { rerender } = render(
      <ConfirmDialog
        open
        what="Retire it."
        confirmLabel="Retire"
        onConfirm={() => {}}
        onCancel={() => {}}
      />,
    );
    const empty = screen.getByRole("status");
    expect(empty.style.marginTop).toBe("0px");
    expect(empty.style.marginBottom).toBe("0px");
    rerender(
      <ConfirmDialog
        open
        what="Retire it."
        confirmLabel="Retire"
        message={{ text: "No.", refused: true }}
        onConfirm={() => {}}
        onCancel={() => {}}
      />,
    );
    const stated = screen.getByRole("status");
    expect(stated.style.marginTop).toContain("spacingVerticalM");
    expect(stated.style.marginBottom).toContain("spacingVerticalS");
    rerender(
      <ConfirmDialog
        open
        what="Retire it."
        confirmLabel="Retire"
        message="Failed."
        onConfirm={() => {}}
        onCancel={() => {}}
      />,
    );
    expect(screen.getByRole("alert").style.marginTop).toContain("spacingVerticalM");
    expect(screen.getByRole("alert").style.marginBottom).toContain("spacingVerticalS");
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

  it("a verb that is also the dismiss's name gets its own: Close, read as Close issue", () => {
    render(
      <ConfirmDialog
        open
        what={'Close issue "#12"?'}
        confirmLabel="Close"
        confirmName="Close issue"
        onConfirm={() => {}}
        onCancel={() => {}}
      />,
    );
    const act = screen.getByRole("button", { name: "Close issue" });
    const dismiss = screen.getByRole("button", { name: "Close" });
    expect(act.textContent).toBe("Close");
    expect(act).not.toBe(dismiss);
    // The visible word starts the name, so what is seen and what is read agree.
    expect("Close issue".startsWith(act.textContent ?? "-")).toBe(true);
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
