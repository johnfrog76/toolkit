/**
 * Each of the deck module's routes shows the shell's page-level loading state while its chunk
 * arrives, with a label that names what is loading, and the Growth slot's launcher card keeps
 * the card-sized one.
 */
import { render, screen } from "@testing-library/react";
import { MemoryRouter } from "react-router";
import { deckModule } from "./index";

// The deck's chunks never arrive here, so what each route draws is its fallback and only that.
jest.mock("./DeckPickerCard", () => ({ then: () => undefined }));
jest.mock("./DeckHost", () => ({ then: () => undefined }));
jest.mock("./DeckPage", () => ({ then: () => undefined }));

describe("the deck module's routes while their chunk arrives", () => {
  // First: a lazy part that has resolved once never draws its fallback again in this file.
  it("the Growth slot's launcher keeps the card-sized fallback", () => {
    const [card] = deckModule.slotCards!.growth!({} as never);
    const { container } = render(<MemoryRouter>{card}</MemoryRouter>);
    expect(screen.queryByRole("status")).toBeNull();
    expect(container.textContent).toBe("Loading...");
  });

  const cases: [string, string, boolean][] = [
    ["/decks", "Loading decks...", false],
    ["/decks/:deckId", "Loading the deck...", false],
    ["/deck/:deckId", "Loading the deck...", true],
    ["/deck/:deckId/notes", "Loading the speaker notes...", true],
  ];
  it.each(cases)("%s reads %s", (path, label, room) => {
    const route = deckModule.routes!.find((r) => r.path === path)!;
    const { container } = render(<MemoryRouter>{route.element}</MemoryRouter>);
    expect(screen.getByRole("status").textContent).toBe(label);
    // Page-level: the page's status wrapper, and a room carries its own main landmark.
    expect(container.querySelector(".fui-Spinner")).not.toBeNull();
    expect(container.querySelector("main") !== null).toBe(room);
  });
});
