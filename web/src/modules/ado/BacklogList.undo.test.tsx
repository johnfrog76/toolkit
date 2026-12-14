import { act, fireEvent, render, screen } from "@testing-library/react";
import { MemoryRouter } from "react-router";
import { BacklogList } from "./BacklogList";
import type { BacklogResponse, BacklogRow, CommandResponse } from "./api.ado";

// Undo with several moves held: Undo takes back the newest alone. The strip names the
// newest held move and how many more are held; the live region names the move undone
// while anything is still held, and says nothing was written only once nothing is.
// A refused older move puts back its own change, and a newer move held in the same
// release stays in view and is still sent.

const GH = "https://github.com/example-org/example-repo/issues/";

function row(id: string, number: number, extra: Partial<BacklogRow> = {}): BacklogRow {
  return {
    rank: null,
    id,
    title: `Card ${id}`,
    type: "Task",
    milestone: "",
    tags: [],
    age: 1,
    created: "2026-10-01",
    file: `Task${id}-x.prompt.md`,
    in_play: false,
    number,
    url: `${GH}${number}`,
    severity: "",
    opened: "2026-10-01",
    state: "Backlog",
    release: "",
    from_milestone: false,
    ...extra,
  };
}

const DATA: BacklogResponse = {
  space: "product",
  count: 6,
  rows: [
    row("K7M2", 7, { rank: 1, release: "v1.1.0" }),
    row("Q4R9", 8, { rank: 2, release: "v1.1.0" }),
    row("X1Y2", 9, { rank: 3, release: "v1.1.0" }),
    row("P7NX", 10, { release: "v1.1.0", from_milestone: true }),
    row("A2B3", 30, { rank: 1, release: "v1.2.0" }),
    row("M4T2", 11, { title: "A card with no release" }),
  ],
  issues: [],
  severities: [],
  tracker: { ok: true, reason: "" },
};

const rankCard = jest.fn();
jest.mock("./api.ado", () => ({
  useGetBacklogQuery: () => ({ data: DATA, isLoading: false, isFetching: false, error: undefined }),
  useRefreshBacklogMutation: () => [jest.fn(), { isLoading: false }],
  useGetTriageWaitingQuery: () => ({ data: undefined }),
  useCreatePromptMutation: () => [jest.fn()],
  usePlanCardMutation: () => [jest.fn()],
  useRankCardMutation: () => [rankCard],
}));
jest.mock("../../shell/api", () => ({
  useGetEnvQuery: () => ({ data: { features: {} } }),
}));

function ok(): CommandResponse {
  return { command: "Plan", status: "success", exit_code: 0, output: "", error: null, duration: 0 };
}
const answers = (r: CommandResponse) => ({ unwrap: () => Promise.resolve(r) });

const page = () =>
  render(
    <MemoryRouter>
      <BacklogList />
    </MemoryRouter>,
  );

/** A release's rows, as the table draws them: their numbers, top to bottom. */
const order = (release: string) => {
  const table = Array.from(document.querySelectorAll("table")).find(
    (t) => t.querySelector("caption span span")?.textContent === release,
  )!;
  return Array.from(table.querySelectorAll("tbody tr[data-item]")).map((r) =>
    r.getAttribute("data-item"),
  );
};
const strip = () => screen.queryByTestId("hold-line-pill")?.textContent ?? "";
/** What the hold's live region says now. */
const said = () =>
  document.querySelector('[role="status"][aria-live="polite"]')?.textContent?.trim() ?? "";
const reorder = () => fireEvent.click(screen.getByRole("button", { name: /^(Reorder|Done)$/ }));
async function holdEnds() {
  await act(async () => {
    jest.advanceTimersByTime(5000);
  });
  await act(async () => {});
}

function refused(): CommandResponse {
  return {
    command: "Plan",
    status: "error",
    exit_code: 2,
    output: "",
    error: "Error: The hub's order file is locked.",
    duration: 0,
  };
}

beforeEach(() => {
  jest.useFakeTimers();
  rankCard.mockReset();
  rankCard.mockReturnValue(answers(ok()));
});
afterEach(() => jest.useRealTimers());

/** Move a row to a place in v1.1.0 through its rank select. */
const move = (n: number, to: number) =>
  fireEvent.change(screen.getByRole("combobox", { name: `Rank of #${n}` }), {
    target: { value: String(to) },
  });
const undo = () => fireEvent.click(screen.getByRole("button", { name: "Undo" }));

const MOVES: [number, number][] = [
  [9, 1],
  [7, 3],
  [8, 1],
];

describe("Undo with moves held takes back the newest and says what is still held", () => {
  it.each([
    {
      name: "a lone held move undone",
      held: 1,
      steps: [{ strip: "Undone. Nothing was written.", said: "Undone. Nothing was written." }],
      order: ["#7", "#8", "#9", "#10"],
    },
    {
      name: "two held, the newest undone: the older is still held, with no tail",
      held: 2,
      steps: [
        {
          strip: "Moved #9 to 1 in v1.1.0. · saves in 3s",
          said: "Undone. #7 is back where it was.",
        },
      ],
      order: ["#9", "#7", "#8", "#10"],
    },
    {
      name: "three held: the tail reads 2 more, then 1 more after an undo",
      held: 3,
      tail: "Moved #8 to 1 in v1.1.0. · saves in 4s · 2 more held",
      steps: [
        {
          strip: "Moved #7 to 3 in v1.1.0. · saves in 3s · 1 more held",
          said: "Undone. #8 is back where it was.",
        },
      ],
      order: ["#9", "#8", "#7", "#10"],
    },
    {
      name: "every move undone in turn: the last says nothing was written",
      held: 3,
      steps: [
        {
          strip: "Moved #7 to 3 in v1.1.0. · saves in 3s · 1 more held",
          said: "Undone. #8 is back where it was.",
        },
        {
          strip: "Moved #9 to 1 in v1.1.0. · saves in 2s",
          said: "Undone. #7 is back where it was.",
        },
        { strip: "Undone. Nothing was written.", said: "Undone. Nothing was written." },
      ],
      order: ["#7", "#8", "#9", "#10"],
    },
  ])("$name", async ({ held, tail, steps, order: after }) => {
    page();
    reorder();
    // A second apart, so each held move has a countdown of its own.
    for (const [n, to] of MOVES.slice(0, held)) {
      move(n, to);
      await act(async () => {
        jest.advanceTimersByTime(1000);
      });
    }
    if (tail) expect(strip()).toBe(tail);
    for (const step of steps) {
      undo();
      expect(strip()).toBe(step.strip);
      expect(said()).toBe(step.said);
    }
    expect(order("v1.1.0")).toEqual(after);
    await holdEnds();
    // What is still held is sent; what was undone is not.
    expect(rankCard).toHaveBeenCalledTimes(held - steps.length);
  });
});

describe("a refused move puts back its own change alone", () => {
  it("an older move refused while a newer one in its release is held: the newer stays and is sent", async () => {
    rankCard.mockReturnValueOnce(answers(refused()));
    page();
    reorder();
    move(9, 1);
    expect(order("v1.1.0")).toEqual(["#9", "#7", "#8", "#10"]);
    await act(async () => {
      jest.advanceTimersByTime(2000);
    });
    move(7, 3);
    expect(order("v1.1.0")).toEqual(["#9", "#8", "#7", "#10"]);
    // The older hold ends and is refused: its row goes back, the newer stays where it was moved.
    await act(async () => {
      jest.advanceTimersByTime(3000);
    });
    await act(async () => {});
    expect(rankCard).toHaveBeenCalledWith({ file: "TaskX1Y2-x.prompt.md", rank: 1 });
    expect(order("v1.1.0")).toEqual(["#8", "#9", "#7", "#10"]);
    expect(screen.getByTestId("hold-line-refused").textContent).toBe(
      "#9 not moved: The hub's order file is locked.",
    );
    // The newer hold ends and is sent, and its row is still where it was moved.
    await holdEnds();
    expect(rankCard).toHaveBeenLastCalledWith({ file: "TaskK7M2-x.prompt.md", rank: 3 });
    expect(rankCard).toHaveBeenCalledTimes(2);
    expect(order("v1.1.0")).toEqual(["#8", "#9", "#7", "#10"]);
  });
});
