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

const card = (
  file: string,
  state: string,
  line: string,
  shippedIn: string | null = null,
  folder = "archive",
) => ({
  id: file.split("-")[0],
  file,
  title: file,
  folder,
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
    // A fresh card NewPrompt put in current/ under the archived round's name.
    card("K7M2-landed.prompt.md", "noCommit", "No commit", null, "current"),
    card("P4Q7-not-yet.prompt.md", "unreleased", "Not in a release yet"),
    card("104-gone.prompt.md", "notInClone", "Commits not in this clone"),
    card("Task103-no-commit.prompt.md", "noCommit", "No commit"),
    // A fix on main and its backport: the release that holds the latest of its commits, and the
    // other release that first holds a commit it misses.
    {
      ...card(
        "Task81-fix-and-backport.prompt.md",
        "shipped",
        "Shipped in v2.0.0, also v1.9.1",
        "v2.0.0",
      ),
      alsoIn: ["v1.9.1"],
    },
    {
      ...card(
        "Task84-three-lines.prompt.md",
        "shipped",
        "Shipped in v2.0.0, also v1.8.4, v1.9.1",
        "v2.0.0",
      ),
      alsoIn: ["v1.8.4", "v1.9.1"],
    },
  ],
  text: "",
  ...over,
});

describe("ShippedInLine", () => {
  // One row per state the verb gives a card: each draws the verb's own line.
  it.each([
    ["shipped", "K7M2-landed.prompt.md", "Shipped in v1.7.0"],
    ["unreleased", "P4Q7-not-yet.prompt.md", "Not in a release yet"],
    ["notInClone", "104-gone.prompt.md", "Commits not in this clone"],
    ["noCommit", "Task103-no-commit.prompt.md", "No commit"],
    [
      "shipped, and also on a maintenance line",
      "Task81-fix-and-backport.prompt.md",
      "Shipped in v2.0.0, also v1.9.1",
    ],
    [
      "shipped, and also on two more",
      "Task84-three-lines.prompt.md",
      "Shipped in v2.0.0, also v1.8.4, v1.9.1",
    ],
  ])("%s: draws the verb's line, never dropping the card", (_state, filename, line) => {
    response = { data: read() };
    render(<ShippedInLine filename={filename} folder="archive" />);
    expect(screen.getByTestId("shipped-in-text").textContent).toBe(line);
  });

  it("brings its own separator and icon, both hidden from a screen reader", () => {
    response = { data: read() };
    render(<ShippedInLine filename="K7M2-landed.prompt.md" folder="archive" />);
    const line = screen.getByTestId("shipped-in");
    expect(line.textContent).toBe("·Shipped in v1.7.0");
    const hidden = Array.from(line.querySelectorAll('[aria-hidden="true"]'));
    expect(hidden.some((el) => el.textContent === "·")).toBe(true);
    expect(line.querySelector("svg")?.getAttribute("aria-hidden")).toBe("true");
  });

  it("tells a fresh current/ card from the archived round of its name, by folder", () => {
    response = { data: read() };
    const archived = render(<ShippedInLine filename="K7M2-landed.prompt.md" folder="archive" />);
    expect(archived.getByTestId("shipped-in-text").textContent).toBe("Shipped in v1.7.0");
    archived.unmount();
    render(<ShippedInLine filename="K7M2-landed.prompt.md" folder="current" />);
    expect(screen.getByTestId("shipped-in-text").textContent).toBe("No commit");
  });

  it("draws nothing without the card's folder (an older agent)", () => {
    response = { data: read() };
    const { container } = render(<ShippedInLine filename="K7M2-landed.prompt.md" />);
    expect(container.textContent).toBe("");
  });

  it("draws nothing for a card the read does not know", () => {
    response = { data: read() };
    const { container } = render(
      <ShippedInLine filename="Z9Z9-in-the-backlog.prompt.md" folder="backlog" />,
    );
    expect(container.textContent).toBe("");
  });

  it("draws nothing where the read could not happen, or has not answered", () => {
    response = { data: read({ ok: false, reason: "No release can be read here: ...", cards: [] }) };
    const first = render(<ShippedInLine filename="K7M2-landed.prompt.md" folder="archive" />);
    expect(first.container.textContent).toBe("");
    first.unmount();
    response = {};
    const second = render(<ShippedInLine filename="K7M2-landed.prompt.md" folder="archive" />);
    expect(second.container.textContent).toBe("");
  });
});
