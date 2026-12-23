/**
 * The played standup is a room like the deck player: while its chunk arrives it shows the
 * shell's page-level loading state on the room's dark ground, not the card-sized spinner.
 */
import { render, screen } from "@testing-library/react";
import { MemoryRouter } from "react-router";
import { solitaireAgileModule } from "./index";
import { ROUTES } from "./paths";

// The played view's chunk never arrives here, so the route draws its fallback and only that.
jest.mock("./stage/StandupPlay", () => ({ then: () => undefined }));

describe("the played standup while its chunk arrives", () => {
  it("draws the room's loading state with the deck's words", () => {
    const route = solitaireAgileModule.routes!.find((r) => r.path === ROUTES.play)!;
    const { container } = render(<MemoryRouter>{route.element}</MemoryRouter>);
    expect(screen.getByRole("status").textContent).toBe("Loading the deck...");
    expect(container.querySelector(".fui-Spinner")).not.toBeNull();
    // The room carries its own main landmark, as the deck player's does.
    expect(container.querySelector("main")).not.toBeNull();
  });
});
