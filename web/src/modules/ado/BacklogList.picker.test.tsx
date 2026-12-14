import { act, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import { MemoryRouter } from "react-router";
import { BacklogList, MAKE_AND_PLAN, NEW_MARK, NO_RELEASE_YET, PLAN_IT } from "./BacklogList";
import { backFromTriageLine, landedIssues, landedNumbers, backlogGroups } from "./backlogGroups";
import { markSeen, noteRouted } from "./triageReturn";
import type { BacklogIssue, BacklogResponse, BacklogRow, CommandResponse } from "./api.ado";

// Placing an item with no release (design "Backlog: a stack-ranked list"): a row
// with no release offers to choose one, from a menu that replaces its link; the
// picker opens under the row, and the item goes to the bottom of the release
// chosen at once, held five seconds with Undo -- then Plan -Milestone through the
// bridge, after NewPrompt <n> -ReadOnly for an issue with no card. And the quiet
// line back from Triage, with its `new` marks.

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
  useRankCardMutation: () => [jest.fn()],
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

/** The row, or the line with no release, that holds a text, as a person reads the list. */
const rowOf = (text: string) =>
  Array.from(document.querySelectorAll<HTMLElement>("[data-item]")).find((r) =>
    r.textContent?.includes(text),
  )!;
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
  it("under an issue's row it is a row of its own, across the columns drawn", async () => {
    render(page());
    await choose("Issue 22");
    const under = rowOf("Issue 22").nextElementSibling as HTMLElement;
    expect(under.getAttribute("data-picker")).toBe("#22");
    expect(under.querySelector("td")?.getAttribute("colspan")).toBe("7");
  });

  it("opens under the item's line, its select first and focused, the next release chosen", async () => {
    render(page());
    const select = (await choose("A card with no release")) as HTMLSelectElement;
    const item = rowOf("A card with no release");
    expect(item.tagName).toBe("LI");
    const under = item.nextElementSibling as HTMLElement;
    expect(under.tagName).toBe("LI");
    expect(under.getAttribute("data-picker")).toBe("#11");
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
    await choose("Issue 22");
    const cell = () => (rowOf("Issue 22").nextElementSibling as HTMLElement).querySelector("td")!;
    const headers = () => rowOf("Issue 22").closest("table")!.querySelectorAll("thead th").length;
    expect(cell().getAttribute("colspan")).toBe(String(headers()));
    unmount();

    narrow(true);
    render(page());
    await choose("Issue 22");
    // The fold hides Type and Opened: five columns are drawn, and the cell spans five.
    expect(cell().getAttribute("colspan")).toBe(String(headers() - 2));
    expect(cell().getAttribute("colspan")).toBe("5");
  });
});

describe("the focus is asked for once", () => {
  const asCard = () => {
    answer({
      ...DATA,
      rows: [...DATA.rows, row("22", { title: "Issue 22", number: 22, url: `${GH}22` })],
      issues: [issue(21, { release: "v1.2.0", from_milestone: true }), issue(20)],
    });
  };

  it("a re-read that remounts the row while the focus is in the picker puts it back on the new select", async () => {
    const { rerender } = render(page());
    const before = await choose("Issue 22");
    await waitFor(() => expect(document.activeElement).toBe(before));
    // The read comes back with the issue's card: the row is remounted as a card's.
    asCard();
    rerender(page());
    const after = screen.getByRole("combobox", { name: "Release" });
    expect(after).not.toBe(before);
    expect(rowOf("Issue 22").nextElementSibling?.contains(after)).toBe(true);
    await waitFor(() => expect(document.activeElement).toBe(after));
    expect(screen.getByRole("button", { name: PLAN_IT })).toBeTruthy();
  });

  it("with the focus moved out of the picker, a re-read that remounts the row moves nothing", async () => {
    const { rerender } = render(page());
    const select = await choose("Issue 22");
    await waitFor(() => expect(document.activeElement).toBe(select));
    const elsewhere = screen.getByRole("combobox", { name: "Sort" });
    elsewhere.focus();
    asCard();
    rerender(page());
    expect(rowOf("Issue 22").nextElementSibling?.getAttribute("data-picker")).toBe("#22");
    await act(async () => {});
    expect(document.activeElement).toBe(elsewhere);
  });
});

/** The hold strip's words, for the eye. */
const strip = () => screen.queryByTestId("hold-line-pill")?.textContent ?? "";
/** Five seconds, and the sends they start. */
async function holdEnds() {
  await act(async () => {
    jest.advanceTimersByTime(5000);
  });
  await act(async () => {});
}
/** The name of the group a row or a line is drawn in. */
const groupOf = (text: string) => {
  const group = rowOf(text).closest("[data-group]");
  return group?.querySelector("caption span span, [data-group] > div > span")?.textContent ?? "";
};

describe("placing a card: held five seconds, then Plan -Milestone", () => {
  beforeEach(() => jest.useFakeTimers());
  afterEach(() => jest.useRealTimers());

  it("the picker closes, the row goes to the bottom of the release at once, and nothing is sent until the hold ends", async () => {
    planCard.mockReturnValue(answers(ok("Plan")));
    render(page());
    const select = await choose("A card with no release");
    fireEvent.change(select, { target: { value: "v1.2.0" } });
    fireEvent.click(screen.getByRole("button", { name: PLAN_IT }));
    expect(screen.queryByRole("combobox", { name: "Release" })).toBeNull();
    // Drawn in its release, at the bottom of the ranked rows, in the hot fill.
    const moved = rowOf("A card with no release");
    expect(groupOf("A card with no release")).toBe("v1.2.0");
    expect(moved.getAttribute("data-held")).toBe("");
    expect(within(moved).queryByRole("button", { name: /^Actions for/ })).toBeNull();
    expect(strip()).toBe("Planned #11 in v1.2.0. · saves in 5s");
    expect(planCard).not.toHaveBeenCalled();
    await waitFor(() =>
      expect(document.activeElement).toBe(
        within(moved).getByRole("link", { name: "Open on GitHub: #11" }),
      ),
    );
    await holdEnds();
    expect(planCard).toHaveBeenCalledWith({
      file: "TaskM4T2-x.prompt.md",
      line: "milestone",
      title: "v1.2.0",
    });
    expect(createPrompt).not.toHaveBeenCalled();
    expect(strip()).toBe("Planned #11 in v1.2.0. Saved.");
    expect(rowOf("A card with no release").getAttribute("data-held")).toBeNull();
  });

  it("Undo inside the hold puts it back and writes nothing", async () => {
    render(page());
    await choose("A card with no release");
    fireEvent.click(screen.getByRole("button", { name: PLAN_IT }));
    expect(groupOf("A card with no release")).toBe("v1.1.0");
    fireEvent.click(screen.getByRole("button", { name: "Undo" }));
    expect(groupOf("A card with no release")).toBe("Cards with no release");
    expect(strip()).toBe("Undone. Nothing was written.");
    await holdEnds();
    expect(planCard).not.toHaveBeenCalled();
  });

  it("a refusal puts the row back and says the verb's sentence on the strip, in the error form", async () => {
    planCard.mockReturnValue(
      answers(refused("Plan", "Error: releases/v1-1-0.md is the order of 'X'.")),
    );
    render(page());
    await choose("A card with no release");
    fireEvent.click(screen.getByRole("button", { name: PLAN_IT }));
    await holdEnds();
    expect(groupOf("A card with no release")).toBe("Cards with no release");
    expect(screen.getByTestId("hold-line-refused").textContent).toBe(
      "#11 not moved: releases/v1-1-0.md is the order of 'X'.",
    );
  });

  it("an agent that never answered is said as such", async () => {
    planCard.mockReturnValue({ unwrap: () => Promise.reject(new Error("down")) });
    render(page());
    await choose("A card with no release");
    fireEvent.click(screen.getByRole("button", { name: PLAN_IT }));
    await holdEnds();
    expect(screen.getByTestId("hold-line-refused").textContent).toBe(
      "#11 not moved: The agent did not answer. Nothing was written.",
    );
  });
});

describe("placing an issue: held, then NewPrompt <n> -ReadOnly, then Plan", () => {
  beforeEach(() => jest.useFakeTimers());
  afterEach(() => jest.useRealTimers());

  it("makes the card, then plans it by its id, the issue's number", async () => {
    const plan = deferred();
    createPrompt.mockReturnValue(answers(ok("NewPrompt")));
    planCard.mockReturnValue(plan.call);
    render(page());
    await choose("Issue 22");
    fireEvent.click(screen.getByRole("button", { name: MAKE_AND_PLAN }));
    expect(groupOf("Issue 22")).toBe("v1.1.0");
    expect(createPrompt).not.toHaveBeenCalled();
    await holdEnds();
    expect(createPrompt).toHaveBeenCalledWith({ params: ["22", "-ReadOnly"] });
    expect(planCard).toHaveBeenCalledWith({ file: "22", line: "milestone", title: "v1.1.0" });
    // On its way: the strip says so.
    expect(strip()).toBe("Planned #22 in v1.1.0. · Saving…");
    await act(async () => plan.resolve(ok("Plan")));
    expect(strip()).toBe("Planned #22 in v1.1.0. Saved.");
  });

  it("a refused NewPrompt plans nothing, and the row goes back", async () => {
    createPrompt.mockReturnValue(
      answers(refused("NewPrompt", "Could not fetch issue 22 from someone/product.")),
    );
    render(page());
    await choose("Issue 22");
    fireEvent.click(screen.getByRole("button", { name: MAKE_AND_PLAN }));
    await holdEnds();
    expect(planCard).not.toHaveBeenCalled();
    expect(groupOf("Issue 22")).toBe("Issues with no card");
    expect(screen.getByTestId("hold-line-refused").textContent).toBe(
      "#22 not moved: Could not fetch issue 22 from someone/product.",
    );
  });

  it("half-done: the card was made and Plan refused -- the row goes back, and nothing claims the card was not made", async () => {
    createPrompt.mockReturnValue(answers(ok("NewPrompt")));
    planCard.mockReturnValue(answers(refused("Plan", "The hub is not there.")));
    render(page());
    await choose("Issue 22");
    fireEvent.click(screen.getByRole("button", { name: MAKE_AND_PLAN }));
    await holdEnds();
    expect(screen.getByTestId("hold-line-refused").textContent).toBe(
      "#22 not moved: The hub is not there.",
    );
    expect(screen.queryByText(/not made|no card was/i)).toBeNull();
  });
});

describe("back from Triage", () => {
  // The sentence, for every case: how many were routed, and the releases those that
  // landed are in now. They arrive placed by their milestone, so it says "in", never where.
  const at = (...releases: string[]) => releases.map((release, i) => ({ number: i + 1, release }));
  it.each<[string, number, ReturnType<typeof at>, string]>([
    ["nothing routed", 0, at(), ""],
    ["one, not in a release", 1, at(), "Back from Triage: 1 issue routed, not in a release."],
    ["none in a release", 4, at(), "Back from Triage: 4 issues routed, none in a release."],
    [
      "one, in a release",
      1,
      at("v1.11.0"),
      "Back from Triage: 1 issue routed, in v1.11.0, marked new.",
    ],
    [
      "both, in the same release",
      2,
      at("v1.11.0", "v1.11.0"),
      "Back from Triage: 2 issues routed, both in v1.11.0, marked new.",
    ],
    [
      "all of more than two, in the same release",
      3,
      at("v1.11.0", "v1.11.0", "v1.11.0"),
      "Back from Triage: 3 issues routed, all 3 in v1.11.0, marked new.",
    ],
    [
      "some, in the same release",
      4,
      at("v1.11.0", "v1.11.0"),
      "Back from Triage: 4 issues routed, 2 of them in v1.11.0, marked new.",
    ],
    [
      "some, across releases",
      4,
      at("v1.11.0", "v1.12.0"),
      "Back from Triage: 4 issues routed, 2 of them in a release, marked new.",
    ],
    [
      "both, across releases",
      2,
      at("v1.11.0", "v1.12.0"),
      "Back from Triage: 2 issues routed, both in a release, marked new.",
    ],
    [
      "all of more than two, across releases",
      3,
      at("v1.11.0", "v1.12.0", "v1.12.0"),
      "Back from Triage: 3 issues routed, all 3 in a release, marked new.",
    ],
  ])("the sentence: %s", (_case, routed, landed, line) => {
    expect(backFromTriageLine(routed, landed)).toBe(line);
  });

  it("landed is the routed issues the list now shows in a release, card or issue, with that release", () => {
    expect(landedNumbers(backlogGroups(DATA), [22, 21, 7, 11, 99])).toEqual([21, 7]);
    expect(landedIssues(backlogGroups(DATA), [22, 21, 7, 11, 99])).toEqual([
      { number: 21, release: "v1.2.0" },
      { number: 7, release: "v1.1.0" },
    ]);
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
    const said = await screen.findByText(
      "Back from Triage: 2 issues routed, 1 of them in v1.2.0, marked new.",
    );
    const line = said.closest<HTMLElement>('[role="status"]')!;
    expect(line).toBeTruthy();
    // The success tone: its fill, its solid edge and its ink.
    const style = getComputedStyle(line);
    expect(style.backgroundColor).toBe("var(--colorStatusSuccessBackground1)");
    expect(style.borderTopColor).toBe("var(--colorStatusSuccessBorder1)");
    expect(style.borderTopStyle).toBe("solid");
    expect(style.color).toBe("var(--colorStatusSuccessForeground1)");
    // The landed row wears `new` after its title, in place of its milestone mark.
    const marks = () =>
      Array.from(rowOf("Issue 21").querySelector("td:nth-child(2) > div")!.children).map(
        (s) => s.textContent,
      );
    expect(marks()).toEqual(["#21", "Issue 21", NEW_MARK]);
    expect(within(rowOf("Issue 20")).queryByText(NEW_MARK)).toBeNull();

    fireEvent.click(screen.getByRole("button", { name: "Dismiss" }));
    expect(screen.queryByText(/Back from Triage/)).toBeNull();
    expect(screen.queryByText(NEW_MARK)).toBeNull();
    expect(marks()).toEqual(["#21", "Issue 21", "from GitHub milestone"]);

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
    expect(
      screen.getByText("Back from Triage: 1 issue routed, in v1.2.0, marked new."),
    ).toBeTruthy();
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
      "Back from Triage: 2 issues routed, 1 of them in v1.2.0, marked new.Dismiss",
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
