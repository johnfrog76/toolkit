import { act, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import { MemoryRouter } from "react-router";
import {
  BacklogList,
  MAKE_AND_PLAN,
  MAKING,
  NEW_MARK,
  NO_RELEASE_YET,
  PLAN_IT,
  PLANNING,
} from "./BacklogList";
import { backFromTriageLine, landedNumbers, backlogGroups } from "./backlogGroups";
import { markSeen, noteRouted } from "./triageReturn";
import type { BacklogIssue, BacklogResponse, BacklogRow, CommandResponse } from "./api.ado";

// The Backlog list's one write (design "Backlog: a stack-ranked list", step two):
// a row with no release offers to choose one, from a menu that replaces its link;
// the picker opens under the row, and the item lands at the bottom of the release
// chosen -- Plan -Milestone through the bridge, after NewPrompt <n> -ReadOnly for
// an issue with no card. And the quiet line back from Triage, with its `new` marks.

const GH = "https://github.com/someone/product/issues/";

function row(id: string, extra: Partial<BacklogRow> = {}): BacklogRow {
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
    number: null,
    url: "",
    severity: "",
    opened: "2026-10-01",
    state: "Backlog",
    release: "",
    from_milestone: false,
    ...extra,
  };
}

function issue(number: number, extra: Partial<BacklogIssue> = {}): BacklogIssue {
  return {
    number,
    title: `Issue ${number}`,
    url: `${GH}${number}`,
    severity: "",
    opened: "2026-11-01",
    milestone: "",
    release: "",
    from_milestone: false,
    ...extra,
  };
}

const RANKED = [
  row("K7M2", { rank: 1, release: "v1.1.0", number: 7, url: `${GH}7` }),
  row("Q4R9", { rank: 2, release: "v1.1.0", number: 8, url: `${GH}8` }),
];

const DATA: BacklogResponse = {
  space: "product",
  count: 4,
  rows: [
    ...RANKED,
    row("P7NX", { release: "v1.2.0", from_milestone: true, number: 9, url: `${GH}9` }),
    row("M4T2", { title: "A card with no release", number: 11, url: `${GH}11` }),
    row("H3RE", { title: "A card with no issue" }),
  ],
  issues: [issue(22), issue(21, { release: "v1.2.0", from_milestone: true }), issue(20)],
  severities: [],
  tracker: { ok: true, reason: "" },
};

const useGetBacklogQuery = jest.fn();
const refreshBacklog = jest.fn();
const createPrompt = jest.fn();
const planCard = jest.fn();
let env: { features?: Record<string, boolean> } = { features: {} };
jest.mock("./api.ado", () => ({
  useGetBacklogQuery: () => useGetBacklogQuery(),
  useRefreshBacklogMutation: () => [refreshBacklog, { isLoading: false }],
  useGetTriageWaitingQuery: () => ({ data: undefined }),
  useCreatePromptMutation: () => [createPrompt],
  usePlanCardMutation: () => [planCard],
}));
jest.mock("../../shell/api", () => ({
  useGetEnvQuery: () => ({ data: env }),
}));

function answer(data: BacklogResponse | undefined) {
  useGetBacklogQuery.mockReturnValue({
    data,
    isLoading: false,
    isFetching: false,
    error: undefined,
  });
}

const page = () => (
  <MemoryRouter>
    <BacklogList />
  </MemoryRouter>
);

function ok(command: string, output = "done"): CommandResponse {
  return { command, status: "success", exit_code: 0, output, error: null, duration: 0 };
}
function refused(command: string, error: string): CommandResponse {
  return { command, status: "error", exit_code: 2, output: "", error, duration: 0 };
}

/** A bridge call answered when the test says so. */
function deferred() {
  let resolve!: (r: CommandResponse) => void;
  const promise = new Promise<CommandResponse>((r) => (resolve = r));
  return { promise, resolve, call: { unwrap: () => promise } };
}
const answers = (r: CommandResponse) => ({ unwrap: () => Promise.resolve(r) });
const answers2 = (r: BacklogResponse) => ({ unwrap: () => Promise.resolve(r) });

/** The row that holds a text, as a person reads the table. */
const rowOf = (text: string) =>
  screen.getAllByRole("row").find((r) => r.querySelector("td") && r.textContent?.includes(text))!;
const menuOf = (text: string) => within(rowOf(text)).getByRole("button", { name: /^Actions for/ });

async function openMenu(text: string) {
  fireEvent.click(menuOf(text));
  return screen.findByRole("menu");
}
async function choose(text: string) {
  const menu = await openMenu(text);
  const item = within(menu).getAllByRole("menuitem")[0];
  fireEvent.click(item);
  return screen.findByRole("combobox", { name: "Release" });
}

beforeEach(() => {
  env = { features: {} };
  refreshBacklog.mockReset();
  createPrompt.mockReset();
  planCard.mockReset();
  markSeen();
  answer(DATA);
});

describe("the row menu: on a row with no release, where the link was", () => {
  it("a row in a release keeps its plain link and has no menu", () => {
    render(page());
    const ranked = rowOf("Card K7M2");
    expect(within(ranked).getByRole("link", { name: "Open on GitHub: #7" })).toBeTruthy();
    expect(within(ranked).queryByRole("button", { name: /^Actions for/ })).toBeNull();
    // A row a GitHub milestone placed is in a release too.
    expect(within(rowOf("Issue 21")).queryByRole("button", { name: /^Actions for/ })).toBeNull();
  });

  it("a card offers Choose its release…, then Open on GitHub last, behind its divider", async () => {
    render(page());
    expect(within(rowOf("A card with no release")).queryByRole("link")).toBeNull();
    const menu = await openMenu("A card with no release");
    expect(
      within(menu)
        .getAllByRole("menuitem")
        .map((i) => i.textContent),
    ).toEqual(["Choose its release…", "Open on GitHub"]);
    expect(menu.querySelectorAll(".fui-MenuDivider")).toHaveLength(1);
  });

  it("an issue with no card offers Make a card and choose its release…", async () => {
    render(page());
    const menu = await openMenu("Issue 22");
    expect(
      within(menu)
        .getAllByRole("menuitem")
        .map((i) => i.textContent),
    ).toEqual(["Make a card and choose its release…", "Open on GitHub"]);
  });

  it("a card with no issue has the one door, and no link", async () => {
    render(page());
    const menu = await openMenu("A card with no issue");
    expect(
      within(menu)
        .getAllByRole("menuitem")
        .map((i) => i.textContent),
    ).toEqual(["Choose its release…"]);
  });

  it("with no release on the list there is nothing to choose: the door says so and opens nothing", async () => {
    answer({ ...DATA, rows: [row("M4T2")], issues: [issue(22)] });
    render(page());
    const menu = await openMenu("Issue 22");
    const door = within(menu).getAllByRole("menuitem")[0];
    expect(door.getAttribute("aria-disabled")).toBe("true");
    expect(door.textContent).toContain(NO_RELEASE_YET);
    fireEvent.click(door);
    expect(screen.queryByRole("combobox", { name: "Release" })).toBeNull();
  });
});

describe("the picker, under the row", () => {
  it("opens as a row of its own under the item, its select first and focused, the next release chosen", async () => {
    render(page());
    const select = (await choose("A card with no release")) as HTMLSelectElement;
    const item = rowOf("A card with no release");
    const under = item.nextElementSibling as HTMLElement;
    expect(under.getAttribute("data-picker")).toBe("#11");
    expect(under.querySelector("td")?.getAttribute("colspan")).toBe("7");
    expect(Array.from(select.options).map((o) => o.value)).toEqual(["v1.1.0", "v1.2.0"]);
    expect(select.value).toBe("v1.1.0");
    await waitFor(() => expect(document.activeElement).toBe(select));
    expect(within(under).getByRole("button", { name: PLAN_IT })).toBeTruthy();
    expect(within(under).getByRole("button", { name: "Cancel" })).toBeTruthy();
  });

  it("for an issue the primary says it makes the card", async () => {
    render(page());
    await choose("Issue 22");
    expect(screen.getByRole("button", { name: MAKE_AND_PLAN })).toBeTruthy();
  });

  it("Cancel closes it and gives the focus back to the row's menu", async () => {
    render(page());
    await choose("A card with no release");
    fireEvent.click(screen.getByRole("button", { name: "Cancel" }));
    expect(screen.queryByRole("combobox", { name: "Release" })).toBeNull();
    await waitFor(() => expect(document.activeElement).toBe(menuOf("A card with no release")));
  });

  it("Esc anywhere in it is Cancel", async () => {
    render(page());
    const select = await choose("Issue 22");
    fireEvent.keyDown(select, { key: "Escape" });
    expect(screen.queryByRole("combobox", { name: "Release" })).toBeNull();
    await waitFor(() => expect(document.activeElement).toBe(menuOf("Issue 22")));
  });

  it("only one is open at a time: opening another closes the first", async () => {
    render(page());
    await choose("A card with no release");
    await choose("Issue 20");
    expect(screen.getAllByRole("combobox", { name: "Release" })).toHaveLength(1);
    expect(rowOf("Issue 20").nextElementSibling?.getAttribute("data-picker")).toBe("#20");
    expect(rowOf("A card with no release").nextElementSibling?.getAttribute("data-picker")).toBe(
      null,
    );
  });
});

describe("one write at a time", () => {
  it("while A's write runs every row's menu is busy, and B's picker cannot open over it", async () => {
    const make = deferred();
    createPrompt.mockReturnValue(make.call);
    planCard.mockReturnValue(answers(refused("Plan", "Refused for A.")));
    render(page());
    await choose("Issue 22");
    fireEvent.click(screen.getByRole("button", { name: MAKE_AND_PLAN }));
    await screen.findByRole("button", { name: MAKING });
    // The row being written spins; every other row's menu is held shut, with no spinner.
    expect((menuOf("Issue 22") as HTMLButtonElement).disabled).toBe(true);
    expect(menuOf("Issue 22").getAttribute("aria-busy")).toBe("true");
    for (const text of ["Issue 20", "A card with no release"]) {
      expect((menuOf(text) as HTMLButtonElement).disabled).toBe(true);
      expect(menuOf(text).getAttribute("aria-busy")).toBeNull();
    }
    expect(screen.getAllByLabelText("Working...")).toHaveLength(1);
    fireEvent.click(menuOf("Issue 20"));
    expect(screen.queryByRole("menu")).toBeNull();
    expect(rowOf("Issue 20").nextElementSibling?.getAttribute("data-picker") ?? null).toBe(null);
    // A's answer still lands in A's picker.
    await act(async () => make.resolve(ok("NewPrompt")));
    expect(await screen.findByText(/Refused for A\./)).toBeTruthy();
    expect(rowOf("Issue 22").nextElementSibling?.getAttribute("data-picker")).toBe("#22");
    // At rest again, the menus open.
    expect((menuOf("Issue 20") as HTMLButtonElement).disabled).toBe(false);
  });
});

describe("the picker spans the columns drawn", () => {
  const narrow = (matches: boolean) => {
    window.matchMedia = jest.fn().mockImplementation((query: string) => ({
      matches: matches && query === "(max-width: 1024px)",
      media: query,
      addEventListener: jest.fn(),
      removeEventListener: jest.fn(),
    })) as unknown as typeof window.matchMedia;
  };
  const original = window.matchMedia;
  afterEach(() => {
    window.matchMedia = original;
  });

  it("wide, all seven; folded at tablet width, the five that are drawn", async () => {
    narrow(false);
    const { unmount } = render(page());
    await choose("A card with no release");
    const cell = () =>
      (rowOf("A card with no release").nextElementSibling as HTMLElement).querySelector("td")!;
    const headers = () =>
      rowOf("A card with no release").closest("table")!.querySelectorAll("thead th").length;
    expect(cell().getAttribute("colspan")).toBe(String(headers()));
    unmount();

    narrow(true);
    render(page());
    await choose("A card with no release");
    // The fold hides Type and Opened: five columns are drawn, and the cell spans five.
    expect(cell().getAttribute("colspan")).toBe(String(headers() - 2));
    expect(cell().getAttribute("colspan")).toBe("5");
  });
});

describe("the focus is asked for once", () => {
  it("a re-read that remounts the row while the focus is in the picker puts it back on the new primary", async () => {
    createPrompt.mockReturnValue(answers(ok("NewPrompt")));
    planCard.mockReturnValue(answers(refused("Plan", "The hub is not there.")));
    const { rerender } = render(page());
    await choose("Issue 22");
    fireEvent.click(screen.getByRole("button", { name: MAKE_AND_PLAN }));
    await screen.findByText(/The hub is not there\./);
    const before = screen.getByRole("button", { name: PLAN_IT });
    await waitFor(() => expect(document.activeElement).toBe(before));
    answer({
      ...DATA,
      rows: [...DATA.rows, row("22", { title: "Issue 22", number: 22, url: `${GH}22` })],
      issues: [issue(21, { release: "v1.2.0", from_milestone: true }), issue(20)],
    });
    rerender(page());
    const after = screen.getByRole("button", { name: PLAN_IT });
    expect(after).not.toBe(before);
    expect(rowOf("Issue 22").nextElementSibling?.contains(after)).toBe(true);
    await waitFor(() => expect(document.activeElement).toBe(after));
  });

  it("after a refusal is dismissed and the focus has moved, a re-read that remounts the row moves nothing", async () => {
    createPrompt.mockReturnValue(answers(ok("NewPrompt")));
    planCard.mockReturnValue(answers(refused("Plan", "The hub is not there.")));
    const { rerender } = render(page());
    await choose("Issue 22");
    fireEvent.click(screen.getByRole("button", { name: MAKE_AND_PLAN }));
    await screen.findByText(/The hub is not there\./);
    await waitFor(() =>
      expect(document.activeElement).toBe(screen.getByRole("button", { name: PLAN_IT })),
    );
    const picker = rowOf("Issue 22").nextElementSibling as HTMLElement;
    fireEvent.click(within(picker).getByRole("button", { name: /dismiss/i }));
    const elsewhere = screen.getByRole("combobox", { name: "Sort" });
    elsewhere.focus();
    // The read comes back with the card: the row is remounted as a card's, the picker with it.
    answer({
      ...DATA,
      rows: [...DATA.rows, row("22", { title: "Issue 22", number: 22, url: `${GH}22` })],
      issues: [issue(21, { release: "v1.2.0", from_milestone: true }), issue(20)],
    });
    rerender(page());
    expect(rowOf("Issue 22").nextElementSibling?.getAttribute("data-picker")).toBe("#22");
    await act(async () => {});
    expect(document.activeElement).toBe(elsewhere);
  });
});

describe("placing a card: Plan -Milestone, and it lands at the bottom", () => {
  it("writing, then success: the picker closes, the plan is said, and the focus goes to the moved row", async () => {
    const plan = deferred();
    planCard.mockReturnValue(plan.call);
    const { rerender } = render(page());
    const select = await choose("A card with no release");
    fireEvent.change(select, { target: { value: "v1.2.0" } });
    fireEvent.click(screen.getByRole("button", { name: PLAN_IT }));
    expect(planCard).toHaveBeenCalledWith({
      file: "TaskM4T2-x.prompt.md",
      line: "milestone",
      title: "v1.2.0",
    });
    // Writing: the primary says so, and nothing in the picker or the row's menu can be used.
    const primary = await screen.findByRole("button", { name: PLANNING });
    // Held, not dropped: the focus stays on it while the write runs.
    expect(primary.getAttribute("aria-disabled")).toBe("true");
    expect((screen.getByRole("combobox", { name: "Release" }) as HTMLSelectElement).disabled).toBe(
      true,
    );
    expect((screen.getByRole("button", { name: "Cancel" }) as HTMLButtonElement).disabled).toBe(
      true,
    );
    expect((menuOf("A card with no release") as HTMLButtonElement).disabled).toBe(true);

    await act(async () => plan.resolve(ok("Plan")));
    expect(screen.queryByRole("combobox", { name: "Release" })).toBeNull();
    // The read comes back with the card at the bottom of v1.2.0, ranked 1 there.
    answer({
      ...DATA,
      rows: [
        ...RANKED,
        row("P7NX", { release: "v1.2.0", from_milestone: true, number: 9, url: `${GH}9` }),
        row("M4T2", {
          title: "A card with no release",
          number: 11,
          url: `${GH}11`,
          release: "v1.2.0",
          rank: 1,
        }),
        row("H3RE", { title: "A card with no issue" }),
      ],
    });
    rerender(page());
    const moved = rowOf("A card with no release");
    expect(within(moved).queryByRole("button", { name: /^Actions for/ })).toBeNull();
    await waitFor(() =>
      expect(document.activeElement).toBe(
        within(moved).getByRole("link", { name: "Open on GitHub: #11" }),
      ),
    );
    const status = screen.getAllByRole("status").find((s) => s.textContent?.includes("planned in"));
    expect(status?.textContent).toBe("#11 planned in v1.2.0, rank 1.");
    expect(createPrompt).not.toHaveBeenCalled();
  });

  it("a refusal shows the verb's sentence in the picker, keeps it open and the row where it was, and focuses the primary", async () => {
    planCard.mockReturnValue(answers(refused("Plan", "releases/v1-1-0.md is the order of 'X'.")));
    render(page());
    await choose("A card with no release");
    fireEvent.click(screen.getByRole("button", { name: PLAN_IT }));
    const said = await screen.findByText(/is the order of 'X'/);
    const picker = rowOf("A card with no release").nextElementSibling as HTMLElement;
    expect(picker.contains(said)).toBe(true);
    expect(said.textContent).toBe("✗ Failed: releases/v1-1-0.md is the order of 'X'.");
    const primary = screen.getByRole("button", { name: PLAN_IT });
    await waitFor(() => expect(document.activeElement).toBe(primary));
    // Dismiss takes the sentence away and leaves the picker.
    fireEvent.click(within(picker).getByRole("button", { name: /dismiss/i }));
    expect(screen.queryByText(/is the order of 'X'/)).toBeNull();
    expect(screen.getByRole("combobox", { name: "Release" })).toBeTruthy();
  });

  it("an agent that never answered reads as CreatePrompt's network error", async () => {
    planCard.mockReturnValue({ unwrap: () => Promise.reject(new Error("down")) });
    render(page());
    await choose("A card with no release");
    fireEvent.click(screen.getByRole("button", { name: PLAN_IT }));
    expect((await screen.findByText(/Network error/)).textContent).toBe("✗ Failed: Network error");
  });
});

describe("placing an issue: NewPrompt <n> -ReadOnly, then Plan", () => {
  it("makes the card, then plans it by its id, the issue's number; the primary says each step", async () => {
    const make = deferred();
    const plan = deferred();
    createPrompt.mockReturnValue(make.call);
    planCard.mockReturnValue(plan.call);
    const { rerender } = render(page());
    await choose("Issue 22");
    fireEvent.click(screen.getByRole("button", { name: MAKE_AND_PLAN }));
    expect(createPrompt).toHaveBeenCalledWith({ params: ["22", "-ReadOnly"] });
    expect(await screen.findByRole("button", { name: MAKING })).toBeTruthy();
    expect(planCard).not.toHaveBeenCalled();
    await act(async () => make.resolve(ok("NewPrompt")));
    expect(planCard).toHaveBeenCalledWith({ file: "22", line: "milestone", title: "v1.1.0" });
    expect(await screen.findByRole("button", { name: PLANNING })).toBeTruthy();
    await act(async () => plan.resolve(ok("Plan")));
    answer({
      ...DATA,
      rows: [
        ...DATA.rows,
        row("22", { title: "Issue 22", number: 22, url: `${GH}22`, release: "v1.1.0", rank: 3 }),
      ],
      issues: [issue(21, { release: "v1.2.0", from_milestone: true }), issue(20)],
    });
    rerender(page());
    await waitFor(() =>
      expect(
        screen
          .getAllByRole("status")
          .some((s) => s.textContent === "#22 planned in v1.1.0, rank 3."),
      ).toBe(true),
    );
    const moved = rowOf("Issue 22");
    expect(moved.closest("table")?.querySelector("caption")?.textContent).toMatch(/^v1\.1\.0/);
    await waitFor(() =>
      expect(document.activeElement).toBe(
        within(moved).getByRole("link", { name: "Open on GitHub: #22" }),
      ),
    );
  });

  it("a refused NewPrompt shows its sentence, and plans nothing", async () => {
    createPrompt.mockReturnValue(
      answers(refused("NewPrompt", "Could not fetch issue 22 from someone/product.")),
    );
    render(page());
    await choose("Issue 22");
    fireEvent.click(screen.getByRole("button", { name: MAKE_AND_PLAN }));
    expect(await screen.findByText(/Could not fetch issue 22/)).toBeTruthy();
    expect(planCard).not.toHaveBeenCalled();
    expect(screen.getByRole("button", { name: MAKE_AND_PLAN })).toBeTruthy();
  });

  it("half-done: the card was made and Plan refused -- the picker stays, says Plan it, and a retry is Plan alone", async () => {
    createPrompt.mockReturnValue(answers(ok("NewPrompt")));
    planCard.mockReturnValue(answers(refused("Plan", "The hub is not there.")));
    const { rerender } = render(page());
    await choose("Issue 22");
    fireEvent.click(screen.getByRole("button", { name: MAKE_AND_PLAN }));
    expect(await screen.findByText(/The hub is not there\./)).toBeTruthy();
    expect(screen.getByRole("button", { name: PLAN_IT })).toBeTruthy();
    // Nothing claims the card was not made.
    const said = rowOf("Issue 22").nextElementSibling as HTMLElement;
    expect(within(said).queryByText(/not made|no card/i)).toBeNull();

    // The read comes back with the card: the row is now a card with no release, and
    // the picker, its release and its refusal stay with it.
    answer({
      ...DATA,
      rows: [...DATA.rows, row("22", { title: "Issue 22", number: 22, url: `${GH}22` })],
      issues: [issue(21, { release: "v1.2.0", from_milestone: true }), issue(20)],
    });
    rerender(page());
    const cardRow = rowOf("Issue 22");
    expect(within(cardRow).getByText("Backlog")).toBeTruthy();
    expect(cardRow.nextElementSibling?.getAttribute("data-picker")).toBe("#22");
    expect(screen.getByText(/The hub is not there\./)).toBeTruthy();

    planCard.mockReturnValue(answers(ok("Plan")));
    fireEvent.click(screen.getByRole("button", { name: PLAN_IT }));
    await waitFor(() => expect(planCard).toHaveBeenCalledTimes(2));
    expect(createPrompt).toHaveBeenCalledTimes(1);
    expect(planCard).toHaveBeenLastCalledWith({
      file: "Task22-x.prompt.md",
      line: "milestone",
      title: "v1.1.0",
    });
  });
});

describe("back from Triage", () => {
  it("the sentence, for every case", () => {
    expect(backFromTriageLine(0, 0)).toBe("");
    expect(backFromTriageLine(1, 1)).toBe("Back from Triage: 1 issue routed, in a release.");
    expect(backFromTriageLine(1, 0)).toBe("Back from Triage: 1 issue routed, not in a release.");
    expect(backFromTriageLine(4, 4)).toBe("Back from Triage: 4 issues routed, all in a release.");
    expect(backFromTriageLine(4, 2)).toBe("Back from Triage: 4 issues routed, 2 in a release.");
    expect(backFromTriageLine(4, 0)).toBe("Back from Triage: 4 issues routed, none in a release.");
  });

  it("landed is the routed issues the list now shows in a release, card or issue", () => {
    expect(landedNumbers(backlogGroups(DATA), [22, 21, 7, 11, 99])).toEqual([21, 7]);
  });

  it("nothing routed: no line, no mark, and the tracker is not read again", () => {
    render(page());
    expect(screen.queryByText(/Back from Triage/)).toBeNull();
    expect(screen.queryByText(NEW_MARK)).toBeNull();
    expect(refreshBacklog).not.toHaveBeenCalled();
  });

  it("reads the tracker again, then says what was routed and marks what landed; Dismiss clears both; a reload-free return says nothing", async () => {
    refreshBacklog.mockReturnValue(answers2(DATA));
    noteRouted(21);
    noteRouted(20);
    const { unmount } = render(page());
    expect(refreshBacklog).toHaveBeenCalledTimes(1);
    const said = await screen.findByText("Back from Triage: 2 issues routed, 1 in a release.");
    expect(said.closest('[role="status"]')).toBeTruthy();
    // The landed row wears `new`, after its title and before its milestone mark.
    const landed = rowOf("Issue 21");
    const line = landed.querySelector("td:nth-child(2) > div")!;
    expect(Array.from(line.children).map((s) => s.textContent)).toEqual([
      "#21",
      "Issue 21",
      NEW_MARK,
      "from GitHub milestone",
    ]);
    expect(within(rowOf("Issue 20")).queryByText(NEW_MARK)).toBeNull();

    fireEvent.click(screen.getByRole("button", { name: "Dismiss" }));
    expect(screen.queryByText(/Back from Triage/)).toBeNull();
    expect(screen.queryByText(NEW_MARK)).toBeNull();

    // Leaving and coming back: it was seen, so nothing is said again.
    unmount();
    render(page());
    expect(screen.queryByText(/Back from Triage/)).toBeNull();
    expect(refreshBacklog).toHaveBeenCalledTimes(1);
  });

  it("the line mounts empty and fills once the read is back, so it is read once", async () => {
    noteRouted(21);
    let done!: (r: BacklogResponse) => void;
    const fresh = new Promise<BacklogResponse>((r) => (done = r));
    refreshBacklog.mockReturnValue({ unwrap: () => fresh });
    render(page());
    const statuses = () => screen.getAllByRole("status");
    expect(statuses().some((s) => s.textContent === "")).toBe(true);
    expect(screen.queryByText(/Back from Triage/)).toBeNull();
    await act(async () => done(DATA));
    expect(screen.getByText("Back from Triage: 1 issue routed, in a release.")).toBeTruthy();
  });

  it("the line and the marks come from the re-read's answer, not the read before it: the status is set once", async () => {
    // Before the re-read, fixture issue 20 sits in no release; the re-read puts it in v1.2.0.
    const NEW: BacklogResponse = {
      ...DATA,
      issues: [
        issue(22),
        issue(21, { release: "v1.2.0", from_milestone: true }),
        issue(20, { release: "v1.2.0", from_milestone: true }),
      ],
    };
    let done!: (r: BacklogResponse) => void;
    const fresh = new Promise<BacklogResponse>((r) => (done = r));
    refreshBacklog.mockReturnValue({ unwrap: () => fresh });
    noteRouted(20);
    noteRouted(22);
    const { rerender } = render(page());
    const region = document.querySelector("[data-back-from-triage]")!;
    expect(region.getAttribute("role")).toBe("status");
    const said: string[] = [];
    const watch = new MutationObserver(() => {
      const text = region.textContent ?? "";
      if (text && said[said.length - 1] !== text) said.push(text);
    });
    watch.observe(region, { childList: true, subtree: true, characterData: true });
    // The old read is still what the list holds when the answer arrives, and is
    // replaced by the new one only after -- as RTK upserts it.
    await act(async () => done(NEW));
    answer(NEW);
    rerender(page());
    await act(async () => {});
    watch.disconnect();
    expect(said.filter((t) => t.startsWith("Back from Triage"))).toEqual([
      "Back from Triage: 2 issues routed, 1 in a release.Dismiss",
    ]);
    expect(within(rowOf("Issue 20")).getByText(NEW_MARK)).toBeTruthy();
  });

  it("a re-read that fails says nothing about where they landed", async () => {
    refreshBacklog.mockReturnValue({ unwrap: () => Promise.reject(new Error("down")) });
    noteRouted(21);
    render(page());
    await act(async () => {});
    expect(screen.queryByText(/Back from Triage/)).toBeNull();
    expect(screen.queryByText(NEW_MARK)).toBeNull();
  });
});
