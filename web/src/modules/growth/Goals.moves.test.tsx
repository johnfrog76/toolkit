import { useState } from "react";
import { act, fireEvent, render, screen } from "@testing-library/react";
import { MemoryRouter } from "react-router";
import { Goals } from "./Goals";
import type { GrowthItem } from "./api.growth";
import { GROWTH_SAID_STATE } from "./growthLabels";

// Complete and Archive from a goal's row: each asks the house question, and the
// panel says what happened afterwards, in the question's words. An item's page
// that archived its item comes back here, and the panel says it too.

const run = jest.fn((_arg: { params: string[] }) => ({
  unwrap: () => Promise.resolve({ status: "success" }),
}));
const items: GrowthItem[] = [
  {
    filename: "goal-2026-learn-rust.prompt.md",
    type: "goal",
    title: "Learn Rust",
    date: "",
    due_date: "",
    status: "active",
    provider: null,
    hours: null,
  } as unknown as GrowthItem,
];
jest.mock("./api.growth", () => ({
  useGetGrowthQuery: () => ({
    data: { items },
    isLoading: false,
    isFetching: false,
    isError: false,
    refetch: jest.fn(),
  }),
  useRunNewGrowthMutation: () => [run, { isLoading: false }],
}));

beforeEach(() => run.mockClear());

function draw(state?: unknown) {
  render(
    <MemoryRouter initialEntries={[{ pathname: "/growth", state }]}>
      <Goals />
    </MemoryRouter>,
  );
}

const panelStatus = () => document.querySelector("[data-panel-status]")?.textContent ?? "";

async function choose(move: string) {
  fireEvent.click(screen.getByRole("button", { name: "Actions for Learn Rust" }));
  fireEvent.click(await screen.findByRole("menuitem", { name: move }));
  await act(async () => {
    fireEvent.click(screen.getByRole("button", { name: move }));
  });
}

describe("a goal's moves from its row", () => {
  it("Complete says what happened on the panel", async () => {
    draw();
    await choose("Complete");
    expect(run).toHaveBeenCalledWith({ params: ["-Complete", "goal-2026-learn-rust.prompt.md"] });
    expect(panelStatus()).toContain(`Completed goal "Learn Rust".`);
  });

  it("Archive says what happened on the panel", async () => {
    draw();
    await choose("Archive");
    expect(run).toHaveBeenCalledWith({ params: ["-Close", "goal-2026-learn-rust.prompt.md"] });
    expect(panelStatus()).toContain(`Archived goal "Learn Rust".`);
  });

  it("an item's page that archived it hands the sentence back, and the panel says it once", () => {
    // Remount stands for Back or a reload landing on the same history entry.
    function Remount() {
      const [n, setN] = useState(0);
      return (
        <>
          <button onClick={() => setN((k) => k + 1)}>remount</button>
          <Goals key={n} />
        </>
      );
    }
    render(
      <MemoryRouter
        initialEntries={[
          { pathname: "/growth", state: { [GROWTH_SAID_STATE]: `Archived goal "Learn Rust".` } },
        ]}
      >
        <Remount />
      </MemoryRouter>,
    );
    expect(panelStatus()).toContain(`Archived goal "Learn Rust".`);
    fireEvent.click(screen.getByRole("button", { name: "remount" }));
    expect(panelStatus()).not.toContain(`Archived goal "Learn Rust".`);
  });
});
