import { fireEvent, render, screen } from "@testing-library/react";
import { MemoryRouter } from "react-router";
import { NewMeetingDialog } from "./NewMeetingDialog";

// The New 1:1 dialog's primary button names its act: Create 1:1, or Create
// meeting for another meeting, whose title still names it. Never Submit.

jest.mock("./api.communication", () => ({
  useCreateManagerSessionMutation: () => [jest.fn(), { isLoading: false }],
}));

function draw() {
  render(
    <MemoryRouter>
      <NewMeetingDialog onClose={jest.fn()} />
    </MemoryRouter>,
  );
}

describe("the New 1:1 dialog's primary button", () => {
  it("reads Create 1:1 for the 1:1", () => {
    draw();
    expect(screen.getByRole("button", { name: "Create 1:1" })).toBeTruthy();
    expect(screen.queryByRole("button", { name: "Submit" })).toBeNull();
  });

  it("reads Create meeting for another meeting, the title naming it", () => {
    draw();
    fireEvent.click(screen.getByRole("button", { name: "Another meeting than the 1:1?" }));
    fireEvent.change(screen.getByRole("textbox", { name: "Which meeting" }), {
      target: { value: "Client Weekly" },
    });
    expect(screen.getByText("New client-weekly")).toBeTruthy();
    expect(screen.getByRole("button", { name: "Create meeting" })).toBeTruthy();
  });
});
