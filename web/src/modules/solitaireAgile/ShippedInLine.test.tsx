import { render, screen } from "@testing-library/react";
import type { ReleasesResponse } from "./api.solitaireAgile";
import { ShippedInLine } from "./ShippedInLine";

// A card's "Shipped in" line (docs/modules/solitaire-agile.md, "Releases: what
// shipped, read from git"): the verb's own `line` for the card the page is about,
// drawn as given -- and nothing at all while the read runs, where it could not
// happen, or for a card it does not know.

let response: { data?: ReleasesResponse } = {};
jest.mock("./api.solitaireAgile", () => ({
  ...jest.requireActual("./api.solitaireAgile"),
  useGetReleasesQuery: () => response,
}));

const card = (file: string, state: string, line: string, shippedIn: string | null = null) => ({
  id: file.split("-")[0],
  file,
  title: file,
  folder: "archive",
  state,
  shippedIn,
  hash: null,
  hashSource: null,
  line,
});

const read = (over: Partial<ReleasesResponse> = {}): ReleasesResponse => ({
  space: "widgets",
  repo: "acme/widgets",
  ok: true,
  reason: "",
  hint: "",
  checkout: "/clones/widgets",
  checkoutSource: "configured",
  fetchedAt: null,
  stale: "Tags are this clone's own and may be behind the remote: never fetched.",
  tags: [],
  cards: [
    card("K7M2-landed.prompt.md", "shipped", "Shipped in v1.7.0", "v1.7.0"),
    card("P4Q7-not-yet.prompt.md", "unreleased", "Not in a release yet"),
    card("104-gone.prompt.md", "notInClone", "Its commits are not in this clone"),
    card("Task103-no-commit.prompt.md", "noCommit", "No commit"),
  ],
  text: "",
  ...over,
});

describe("ShippedInLine", () => {
  // One row per state the verb gives a card: each draws the verb's own line.
  it.each([
    ["shipped", "K7M2-landed.prompt.md", "Shipped in v1.7.0"],
    ["unreleased", "P4Q7-not-yet.prompt.md", "Not in a release yet"],
    ["notInClone", "104-gone.prompt.md", "Its commits are not in this clone"],
    ["noCommit", "Task103-no-commit.prompt.md", "No commit"],
  ])("%s: draws the verb's line, never dropping the card", (_state, filename, line) => {
    response = { data: read() };
    render(<ShippedInLine filename={filename} />);
    expect(screen.getByTestId("shipped-in").textContent).toBe(line);
  });

  it("draws nothing for a card the read does not know", () => {
    response = { data: read() };
    const { container } = render(<ShippedInLine filename="Z9Z9-in-the-backlog.prompt.md" />);
    expect(container.textContent).toBe("");
  });

  it("draws nothing where the read could not happen, or has not answered", () => {
    response = { data: read({ ok: false, reason: "No release can be read here: ...", cards: [] }) };
    const first = render(<ShippedInLine filename="K7M2-landed.prompt.md" />);
    expect(first.container.textContent).toBe("");
    first.unmount();
    response = {};
    const second = render(<ShippedInLine filename="K7M2-landed.prompt.md" />);
    expect(second.container.textContent).toBe("");
  });
});
