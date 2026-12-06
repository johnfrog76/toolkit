import { fireEvent, render, screen } from "@testing-library/react";
import { ConfirmDialog } from "./ConfirmDialog";

// The one confirm: every act worth a second thought asks the same way --
// "Are you sure?", the act named, Cancel and Submit -- and a caller whose verb
// can refuse shows the refusal in place and holds the buttons while it runs.
describe("ConfirmDialog", () => {
  it("asks the house question, names the act, and runs nothing until Submit", () => {
    const onConfirm = jest.fn();
    const onCancel = jest.fn();
    render(
      <ConfirmDialog
        open
        what="Archive card Wallet ticket."
        onConfirm={onConfirm}
        onCancel={onCancel}
      />,
    );
    expect(screen.getByText("Are you sure?")).toBeTruthy();
    expect(screen.getByText("Archive card Wallet ticket.")).toBeTruthy();
    fireEvent.click(screen.getByRole("button", { name: "Cancel" }));
    expect(onCancel).toHaveBeenCalledTimes(1);
    expect(onConfirm).not.toHaveBeenCalled();
    fireEvent.click(screen.getByRole("button", { name: "Submit" }));
    expect(onConfirm).toHaveBeenCalledTimes(1);
  });

  it("holds both buttons while the act runs", () => {
    const onConfirm = jest.fn();
    render(<ConfirmDialog open busy what="Retire it." onConfirm={onConfirm} onCancel={() => {}} />);
    const cancel = screen.getByRole("button", { name: "Cancel" }) as HTMLButtonElement;
    expect(cancel.disabled).toBe(true);
    expect(screen.queryByRole("button", { name: "Submit" })).toBeNull();
    expect(screen.getByLabelText("Working...")).toBeTruthy();
  });

  it("shows a stated refusal in place, as an alert, and stays open", () => {
    render(
      <ConfirmDialog
        open
        what="Close this meeting."
        message="A closed record for that date is already in archive/."
        onConfirm={() => {}}
        onCancel={() => {}}
      />,
    );
    expect(screen.getByRole("alert").textContent).toBe(
      "A closed record for that date is already in archive/.",
    );
    expect(screen.getByRole("button", { name: "Submit" })).toBeTruthy();
  });

  it("says nothing extra when there is no refusal", () => {
    render(<ConfirmDialog open what="Retire it." onConfirm={() => {}} onCancel={() => {}} />);
    expect(screen.queryByRole("alert")).toBeNull();
  });

  it("draws the alternative between Cancel and the primary action, and runs it on click", () => {
    const onAlt = jest.fn();
    render(
      <ConfirmDialog
        open
        what="Land it."
        confirmLabel="Land"
        alternative={{ label: "Archive only", onClick: onAlt }}
        onConfirm={() => {}}
        onCancel={() => {}}
      />,
    );
    const names = screen.getAllByRole("button").map((b) => b.textContent);
    expect(names.indexOf("Cancel")).toBeLessThan(names.indexOf("Archive only"));
    expect(names.indexOf("Archive only")).toBeLessThan(names.indexOf("Land"));
    fireEvent.click(screen.getByRole("button", { name: "Archive only" }));
    expect(onAlt).toHaveBeenCalledTimes(1);
  });

  it("keeps the alternative's label on one line, so the button sizes to it", () => {
    render(
      <ConfirmDialog
        open
        what="Land it."
        confirmLabel="Land"
        alternative={{ label: "Archive only", onClick: () => {} }}
        onConfirm={() => {}}
        onCancel={() => {}}
      />,
    );
    expect(screen.getByRole("button", { name: "Archive only" }).style.whiteSpace).toBe("nowrap");
  });

  it("holds the alternative while busy", () => {
    render(
      <ConfirmDialog
        open
        busy
        what="Land it."
        alternative={{ label: "Archive only", onClick: () => {} }}
        onConfirm={() => {}}
        onCancel={() => {}}
      />,
    );
    expect(
      (screen.getByRole("button", { name: "Archive only" }) as HTMLButtonElement).disabled,
    ).toBe(true);
  });

  it("Escape cancels and never fires the alternative", () => {
    const onAlt = jest.fn();
    const onCancel = jest.fn();
    render(
      <ConfirmDialog
        open
        what="Land it."
        alternative={{ label: "Archive only", onClick: onAlt }}
        onConfirm={() => {}}
        onCancel={onCancel}
      />,
    );
    fireEvent.keyDown(screen.getByRole("dialog"), { key: "Escape" });
    expect(onAlt).not.toHaveBeenCalled();
    expect(onCancel).toHaveBeenCalled();
  });
});
