import {
  act,
  createEvent,
  fireEvent,
  render,
  screen,
  waitFor,
  within,
} from "@testing-library/react";
import { MemoryRouter } from "react-router";
import { BACKLOG_ROW_DRAG, BacklogList } from "./BacklogList";
import type { BacklogResponse, BacklogRow, CommandResponse } from "./api.ado";

// Reorder (design "Backlog: a stack-ranked list", "Reorder mode" and "Safe moves"):
// the list is read-only until Reorder is pressed; then each ranked row's number is a
// select of its release's places, its grip drags it inside its release (Alt+Up and
// Alt+Down on the grip), and its menu moves it to the top, up, down or the bottom.
// Every move is held five seconds with Undo, then written as Plan -Rank <n>.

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
const rowOf = (n: number) => document.querySelector<HTMLElement>(`[data-item="#${n}"]`)!;
const strip = () => screen.queryByTestId("hold-line-pill")?.textContent ?? "";
const reorder = () => fireEvent.click(screen.getByRole("button", { name: /^(Reorder|Done)$/ }));
async function holdEnds() {
  await act(async () => {
    jest.advanceTimersByTime(5000);
  });
  await act(async () => {});
}

beforeEach(() => {
  jest.useFakeTimers();
  rankCard.mockReset();
  rankCard.mockReturnValue(answers(ok()));
});
afterEach(() => jest.useRealTimers());

describe("Reorder: read-only until pressed", () => {
  it("reads Reorder, not pressed, with no rank control, grip or row menu on a ranked row", () => {
    page();
    const button = screen.getByRole("button", { name: "Reorder" });
    expect(button.getAttribute("aria-pressed")).toBe("false");
    expect(screen.queryByRole("combobox", { name: /^Rank of/ })).toBeNull();
    expect(screen.queryByRole("button", { name: /^Move #/ })).toBeNull();
    expect(within(rowOf(7)).queryByRole("button", { name: /^Actions for/ })).toBeNull();
  });

  it("pressed, it reads Done and draws a select, a grip and a menu on each ranked row alone", () => {
    page();
    reorder();
    const done = screen.getByRole("button", { name: "Done" });
    expect(done.getAttribute("aria-pressed")).toBe("true");
    expect(
      screen
        .getAllByRole("combobox", { name: /^Rank of/ })
        .map((s) => s.getAttribute("aria-label")),
    ).toEqual(["Rank of #7", "Rank of #8", "Rank of #9", "Rank of #30"]);
    const places = within(rowOf(8)).getByRole("combobox", { name: "Rank of #8" });
    expect(Array.from((places as HTMLSelectElement).options).map((o) => o.value)).toEqual([
      "1",
      "2",
      "3",
    ]);
    expect((places as HTMLSelectElement).value).toBe("2");
    expect(
      screen.getAllByRole("button", { name: /^Move #/ }).map((b) => b.getAttribute("aria-label")),
    ).toEqual(["Move #7", "Move #8", "Move #9", "Move #30"]);
    // The row its milestone placed, and a row in no release, have no grip.
    expect(within(rowOf(10)).queryByRole("button", { name: /^Move #/ })).toBeNull();
    expect(within(rowOf(11)).queryByRole("button", { name: /^Move #/ })).toBeNull();
    // Nine columns: rank, grip, issue, type, sev, card, opened, the menu, the link.
    expect(rowOf(7).closest("table")!.querySelectorAll("thead th")).toHaveLength(9);
    fireEvent.click(done);
    expect(screen.getByRole("button", { name: "Reorder" })).toBeTruthy();
    expect(screen.queryByRole("combobox", { name: /^Rank of/ })).toBeNull();
  });

  it("under any sort but Rank the rank controls go, and Reorder cannot be pressed", () => {
    page();
    reorder();
    fireEvent.change(screen.getByRole("combobox", { name: "Sort" }), {
      target: { value: "title" },
    });
    expect(screen.queryByRole("combobox", { name: /^Rank of/ })).toBeNull();
    expect(screen.queryByRole("button", { name: /^Move #/ })).toBeNull();
    const button = screen.getByRole("button", { name: "Reorder" });
    expect(button.getAttribute("aria-pressed")).toBe("false");
    expect(button.getAttribute("aria-disabled")).toBe("true");
    fireEvent.click(button);
    expect(screen.queryByRole("button", { name: "Done" })).toBeNull();
  });
});

describe("the rank dropdown", () => {
  it("moves the row there at once, holds it, and writes Plan -Rank when the hold ends", async () => {
    page();
    reorder();
    fireEvent.change(screen.getByRole("combobox", { name: "Rank of #9" }), {
      target: { value: "1" },
    });
    expect(order("v1.1.0")).toEqual(["#9", "#7", "#8", "#10"]);
    expect(rowOf(9).getAttribute("data-held")).toBe("");
    expect(strip()).toBe("Moved #9 to 1 in v1.1.0. · saves in 5s");
    expect(rankCard).not.toHaveBeenCalled();
    await waitFor(() =>
      expect(document.activeElement).toBe(screen.getByRole("combobox", { name: "Rank of #9" })),
    );
    await holdEnds();
    expect(rankCard).toHaveBeenCalledWith({ file: "TaskX1Y2-x.prompt.md", rank: 1 });
    expect(strip()).toBe("Moved #9 to 1 in v1.1.0. Saved.");
    expect(rowOf(9).getAttribute("data-held")).toBeNull();
  });

  it("Undo inside the hold takes back the newest move; pressed again, the one before", async () => {
    page();
    reorder();
    fireEvent.change(screen.getByRole("combobox", { name: "Rank of #9" }), {
      target: { value: "1" },
    });
    fireEvent.change(screen.getByRole("combobox", { name: "Rank of #7" }), {
      target: { value: "3" },
    });
    expect(order("v1.1.0")).toEqual(["#9", "#8", "#7", "#10"]);
    expect(strip()).toBe("Moved #7 to 3 in v1.1.0. · saves in 5s · 1 more held");
    fireEvent.click(screen.getByRole("button", { name: "Undo" }));
    expect(order("v1.1.0")).toEqual(["#9", "#7", "#8", "#10"]);
    expect(strip()).toBe("Moved #9 to 1 in v1.1.0. · saves in 5s");
    fireEvent.click(screen.getByRole("button", { name: "Undo" }));
    expect(order("v1.1.0")).toEqual(["#7", "#8", "#9", "#10"]);
    expect(strip()).toBe("Undone. Nothing was written.");
    await holdEnds();
    expect(rankCard).not.toHaveBeenCalled();
  });

  it("a refused write puts the row back and says the stated sentence", async () => {
    rankCard.mockReturnValue(
      answers({
        command: "Plan",
        status: "error",
        exit_code: 2,
        output: "",
        error: "Error: No card with id 'X1Y2' in current/ or backlog/.",
        duration: 0,
      }),
    );
    page();
    reorder();
    fireEvent.change(screen.getByRole("combobox", { name: "Rank of #9" }), {
      target: { value: "2" },
    });
    await holdEnds();
    expect(order("v1.1.0")).toEqual(["#7", "#8", "#9", "#10"]);
    expect(screen.getByTestId("hold-line-refused").textContent).toBe(
      "#9 not moved: No card with id 'X1Y2' in current/ or backlog/.",
    );
  });
});

describe("the row menu, the keys and the drag: each moves a row within its release", () => {
  async function menuOf(n: number) {
    fireEvent.click(within(rowOf(n)).getByRole("button", { name: /^Actions for/ }));
    return screen.findByRole("menu");
  }

  it("the menu: Move to top, Move up, Move down, Move to bottom, the ends disabled", async () => {
    page();
    reorder();
    const first = await menuOf(7);
    const items = within(first).getAllByRole("menuitem");
    expect(items.map((i) => i.textContent)).toEqual([
      "Move to top",
      "Move up",
      "Move down",
      "Move to bottom",
    ]);
    expect(items.map((i) => i.getAttribute("aria-disabled"))).toEqual(["true", "true", null, null]);
    fireEvent.click(items[3]);
    expect(order("v1.1.0")).toEqual(["#8", "#9", "#7", "#10"]);
    expect(strip()).toBe("Moved #7 to 3 in v1.1.0. · saves in 5s");
    const second = await menuOf(9);
    fireEvent.click(within(second).getByRole("menuitem", { name: "Move up" }));
    expect(order("v1.1.0")).toEqual(["#9", "#8", "#7", "#10"]);
    await holdEnds();
    expect(rankCard.mock.calls).toEqual([
      [{ file: "TaskK7M2-x.prompt.md", rank: 3 }],
      [{ file: "TaskX1Y2-x.prompt.md", rank: 1 }],
    ]);
  });

  it("Alt+Up and Alt+Down on the grip move it a place, and the focus stays on its grip", async () => {
    page();
    reorder();
    const grip = screen.getByRole("button", { name: "Move #8" });
    expect(grip.getAttribute("aria-keyshortcuts")).toBe("Alt+ArrowUp Alt+ArrowDown");
    fireEvent.keyDown(grip, { key: "ArrowUp", altKey: true });
    expect(order("v1.1.0")).toEqual(["#8", "#7", "#9", "#10"]);
    await waitFor(() =>
      expect(document.activeElement).toBe(screen.getByRole("button", { name: "Move #8" })),
    );
    // At the top there is no place up: nothing moves, nothing more is held.
    fireEvent.keyDown(screen.getByRole("button", { name: "Move #8" }), {
      key: "ArrowUp",
      altKey: true,
    });
    expect(order("v1.1.0")).toEqual(["#8", "#7", "#9", "#10"]);
    // An arrow with no Alt is the page's, not a move.
    fireEvent.keyDown(screen.getByRole("button", { name: "Move #8" }), { key: "ArrowDown" });
    expect(order("v1.1.0")).toEqual(["#8", "#7", "#9", "#10"]);
    fireEvent.keyDown(screen.getByRole("button", { name: "Move #8" }), {
      key: "ArrowDown",
      altKey: true,
    });
    expect(order("v1.1.0")).toEqual(["#7", "#8", "#9", "#10"]);
  });

  function dataTransfer() {
    const store = new Map<string, string>();
    return {
      get types() {
        return Array.from(store.keys());
      },
      setData: (t: string, v: string) => store.set(t, v),
      getData: (t: string) => store.get(t) ?? "",
      effectAllowed: "all",
      dropEffect: "none",
    };
  }
  /** A drag event at a height on the page (jsdom's drag events carry no pointer). */
  function at(
    type: "dragEnter" | "dragOver" | "drop",
    el: HTMLElement,
    dt: ReturnType<typeof dataTransfer>,
    clientY: number,
  ) {
    const e = createEvent[type](el, { dataTransfer: dt });
    Object.defineProperty(e, "clientY", { value: clientY });
    fireEvent(el, e);
  }
  /** Each row 40 high, top to bottom, so a pointer's place on a row can be read. */
  function lay(release: string) {
    const table = rowOf(7).closest("table")!;
    if (release !== "v1.1.0") return;
    Array.from(table.querySelectorAll<HTMLElement>("tbody tr[data-item]")).forEach((r, i) => {
      r.getBoundingClientRect = () =>
        ({ top: i * 40, height: 40, bottom: i * 40 + 40, left: 0, right: 0, width: 0 }) as DOMRect;
    });
  }

  it("a drag by the grip draws the line where it will land, and the drop holds the move", async () => {
    page();
    reorder();
    lay("v1.1.0");
    const dt = dataTransfer();
    fireEvent.dragStart(screen.getByRole("button", { name: "Move #7" }), { dataTransfer: dt });
    expect(dt.getData(BACKLOG_ROW_DRAG)).toBe("#7");
    // Over the lower half of the third row: it lands after it, the last ranked row.
    at("dragEnter", rowOf(9), dt, 110);
    at("dragOver", rowOf(9), dt, 110);
    expect(rowOf(9).getAttribute("data-line")).toBe("after");
    // Over the upper half of the second row, the line is above it: where the dragged row already is, so no line.
    at("dragOver", rowOf(8), dt, 45);
    expect(document.querySelector("tr[data-line]")).toBeNull();
    // Over the upper half of the third row: it lands above it.
    at("dragOver", rowOf(9), dt, 81);
    expect(rowOf(9).getAttribute("data-line")).toBe("before");
    at("drop", rowOf(9), dt, 81);
    expect(order("v1.1.0")).toEqual(["#8", "#7", "#9", "#10"]);
    expect(document.querySelector("tr[data-line]")).toBeNull();
    expect(strip()).toBe("Moved #7 to 2 in v1.1.0. · saves in 5s");
    await holdEnds();
    expect(rankCard).toHaveBeenCalledWith({ file: "TaskK7M2-x.prompt.md", rank: 2 });
  });

  it("another release takes no drop: no line, and nothing moves", () => {
    page();
    reorder();
    const dt = dataTransfer();
    fireEvent.dragStart(screen.getByRole("button", { name: "Move #7" }), { dataTransfer: dt });
    at("dragEnter", rowOf(30), dt, 0);
    at("dragOver", rowOf(30), dt, 0);
    expect(rowOf(30).getAttribute("data-line")).toBeNull();
    at("drop", rowOf(30), dt, 0);
    expect(order("v1.1.0")).toEqual(["#7", "#8", "#9", "#10"]);
    expect(order("v1.2.0")).toEqual(["#30"]);
    expect(strip()).toBe("");
  });
});
