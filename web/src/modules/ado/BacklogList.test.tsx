import { fireEvent, render, screen, within } from "@testing-library/react";
import { Badge } from "@fluentui/react-components";
import { MemoryRouter } from "react-router";
import {
  ageLabel,
  BacklogList,
  FROM_MILESTONE,
  ISSUES_PAGE_SIZE,
  NO_CARD_YET,
} from "./BacklogList";
import {
  backlogCountLine,
  backlogGroups,
  dropPlace,
  heldGroups,
  moveKey,
  NO_CARD_TITLE,
  NO_RELEASE_TITLE,
  NOTHING_RANKED,
  openedLabel,
  releaseStateWord,
  sortItems,
  triageWaiting,
} from "./backlogGroups";
import type { BacklogIssue, BacklogResponse, BacklogRow } from "./api.ado";

// The Backlog list (design "Backlog: a stack-ranked list"), read-only: a GitHub
// Space's cards release by release in rank order, the cards with no release,
// then the open issues no card holds. The agent places each item; these hold
// how the page arranges and draws what it was given.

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

const DATA: BacklogResponse = {
  space: "product",
  count: 5,
  rows: [
    row("K7M2", {
      rank: 1,
      milestone: "v1.1.0",
      release: "v1.1.0",
      number: 7,
      url: `${GH}7`,
      severity: "sev2",
      opened: "2026-10-02",
    }),
    row("Q4R9", {
      rank: 2,
      milestone: "v1.1.0",
      release: "v1.1.0",
      in_play: true,
      state: "In Progress",
      type: "Bug",
    }),
    row("H3RE", { milestone: "v1.1.0", release: "v1.1.0" }),
    row("P7NX", {
      release: "v1.2.0",
      from_milestone: true,
      number: 9,
      url: `${GH}9`,
      title: "Wrapped by its milestone",
    }),
    row("M4T2", { title: "A card with no release" }),
  ],
  issues: [
    issue(22, { opened: "2026-11-03", severity: "sev1" }),
    issue(21, {
      opened: "2026-11-02",
      release: "v1.2.0",
      milestone: "Sprint 4",
      from_milestone: true,
    }),
    issue(20, { opened: "2026-11-01" }),
  ],
  severities: ["sev1", "sev2", "sev3"],
  tracker: { ok: true, reason: "" },
};

const useGetBacklogQuery = jest.fn();
const useGetTriageWaitingQuery = jest.fn();
const refreshBacklog = jest.fn();
let env: { features?: Record<string, boolean> } = { features: {} };
jest.mock("./api.ado", () => ({
  useGetBacklogQuery: () => useGetBacklogQuery(),
  useCreatePromptMutation: () => [jest.fn()],
  usePlanCardMutation: () => [jest.fn()],
  useRankCardMutation: () => [jest.fn()],
  useRefreshBacklogMutation: () => [refreshBacklog, { isLoading: false }],
  useGetTriageWaitingQuery: (_arg: unknown, opts: { skip?: boolean }) =>
    useGetTriageWaitingQuery(opts),
}));
jest.mock("../../shell/api", () => ({
  useGetEnvQuery: () => ({ data: env }),
}));

function answer(data: BacklogResponse | undefined, extra: object = {}) {
  useGetBacklogQuery.mockReturnValue({
    data,
    isLoading: false,
    isFetching: false,
    error: undefined,
    ...extra,
  });
}

function draw() {
  return render(
    <MemoryRouter>
      <BacklogList />
    </MemoryRouter>,
  );
}

/** Each group's caption, then each row's rank and its number (or the card's id), in the order drawn. */
function tables() {
  return screen.getAllByRole("table").map((t) => {
    const caption = t.querySelector("caption")?.textContent ?? "";
    const body = within(t).getAllByRole("row").slice(1);
    return [
      caption,
      ...body.map((r) => {
        const [rank, issueCell] = within(r).getAllByRole("cell");
        return `${rank.textContent} ${issueCell.querySelector("span")?.textContent ?? ""}`;
      }),
    ];
  });
}

const NO_CARD_TABLE = new RegExp(`^${NO_CARD_TITLE}`);

beforeEach(() => {
  env = { features: {} };
  useGetTriageWaitingQuery.mockReset();
  useGetTriageWaitingQuery.mockReturnValue({ data: undefined });
  refreshBacklog.mockReset();
});

describe("backlogGroups: each release in rank order, then the cards with no release, then the issues", () => {
  it("groups by release, ranked first, then unranked, then what a milestone placed", () => {
    const groups = backlogGroups(DATA);
    expect(groups.map((g) => [g.kind, g.title, g.hint])).toEqual([
      ["release", "v1.1.0", "ranked"],
      ["release", "v1.2.0", NOTHING_RANKED],
      ["cards", NO_RELEASE_TITLE, "not ranked · oldest first · ⋯ chooses its release"],
      ["issues", NO_CARD_TITLE, "not ranked · newest first"],
    ]);
    expect(groups[0].items.map((i) => i.key)).toEqual(["card:K7M2", "card:Q4R9", "card:H3RE"]);
    expect(groups[1].items.map((i) => i.key)).toEqual(["card:P7NX", `issue:${GH}21`]);
    expect(groups[3].items.map((i) => i.key)).toEqual([`issue:${GH}22`, `issue:${GH}20`]);
  });

  it("a ranked row given out of order is drawn by its rank", () => {
    const groups = backlogGroups({
      ...DATA,
      rows: [row("B", { rank: 2, release: "R" }), row("A", { rank: 1, release: "R" })],
      issues: [],
    });
    expect(groups[0].items.map((i) => i.key)).toEqual(["card:A", "card:B"]);
  });

  it("a release's line says its state, as the Releases tab names it, before ranked", () => {
    const hints = (releases: Record<string, string> | undefined) =>
      backlogGroups({ ...DATA, releases })
        .filter((g) => g.kind === "release")
        .map((g) => g.hint);
    expect(hints({ "v1.1.0": "inProgress", "v1.2.0": "planned" })).toEqual([
      "in progress · ranked",
      `planned · ${NOTHING_RANKED}`,
    ]);
    // A tagged release still holding an open item says so.
    expect(hints({ "v1.1.0": "shipped" })).toEqual(["shipped · ranked", NOTHING_RANKED]);
    // No word for a release the Releases read does not know, nor for a word it never says.
    expect(hints({})).toEqual(["ranked", NOTHING_RANKED]);
    expect(hints({ "v1.1.0": "closed" })).toEqual(["ranked", NOTHING_RANKED]);
    // An older agent sends no releases at all.
    expect(hints(undefined)).toEqual(["ranked", NOTHING_RANKED]);
    expect(releaseStateWord({ ...DATA, releases: { "v1.1.0": "inProgress" } }, "v1.1.0")).toBe(
      "in progress",
    );
  });

  it("the word is in the group line's one muted hint, drawn as the page draws it", () => {
    answer({ ...DATA, releases: { "v1.1.0": "inProgress", "v1.2.0": "planned" } });
    draw();
    expect(tables().map((t) => t[0])).toEqual([
      "v1.1.0in progress · ranked",
      `v1.2.0planned · ${NOTHING_RANKED}`,
      `${NO_CARD_TITLE}not ranked · newest first`,
    ]);
  });

  it("an empty group is not drawn, and nothing is a list of none", () => {
    expect(backlogGroups(undefined)).toEqual([]);
    expect(backlogGroups({ ...DATA, rows: [], issues: [] })).toEqual([]);
  });

  it("the count line: ranked, waiting for a release, issues with no card", () => {
    expect(backlogCountLine(DATA)).toBe(
      "2 ranked · 1 waiting for a release · 3 issues with no card",
    );
    expect(backlogCountLine({ ...DATA, issues: [issue(1)] })).toContain("1 issue with no card");
    // An unread tracker counts nothing it did not read.
    expect(backlogCountLine({ ...DATA, issues: [], tracker: { ok: false, reason: "x" } })).toBe(
      "2 ranked · 1 waiting for a release",
    );
  });

  it("a sort is a view inside each group: opened newest, type, severity, title; a tie keeps rank order", () => {
    const items = backlogGroups(DATA)[0].items;
    expect(sortItems(items, "rank")).toBe(items);
    const by = (s: Parameters<typeof sortItems>[1]) =>
      sortItems(items, s, ["sev1", "sev2", "sev3"]).map((i) => i.key);
    expect(by("opened")).toEqual(["card:K7M2", "card:Q4R9", "card:H3RE"]);
    expect(by("type")).toEqual(["card:Q4R9", "card:K7M2", "card:H3RE"]);
    expect(by("severity")).toEqual(["card:K7M2", "card:Q4R9", "card:H3RE"]);
    const titled = sortItems(backlogGroups(DATA)[3].items, "title").map((i) => i.key);
    expect(titled).toEqual([`issue:${GH}20`, `issue:${GH}22`]);
  });

  it("Priority follows the ceremony's order the read serves, not the alphabet; an unlisted label after, none last", () => {
    const items = [
      { kind: "card" as const, key: "a", row: row("A1B2", { severity: "blocker" }) },
      { kind: "card" as const, key: "b", row: row("C3D4", { severity: "" }) },
      { kind: "card" as const, key: "c", row: row("E5F6", { severity: "p0" }) },
      { kind: "card" as const, key: "d", row: row("G7H8", { severity: "minor" }) },
    ];
    const keys = sortItems(items, "severity", ["p0", "minor"]).map((i) => i.key);
    expect(keys).toEqual(["c", "d", "a", "b"]);
  });

  it("the page sorts by the severities the read serves", () => {
    answer({
      ...DATA,
      rows: [],
      issues: [issue(1, { severity: "blocker" }), issue(2, { severity: "p0" })],
      severities: ["p0", "blocker"],
    });
    draw();
    fireEvent.change(screen.getByRole("combobox", { name: "Sort" }), {
      target: { value: "severity" },
    });
    const table = screen.getByRole("table", { name: NO_CARD_TABLE });
    // An issue with no card wears its menu where the link was; the first is fixture issue 2's.
    const menus = within(table).getAllByRole("button", { name: /^Actions for/ });
    expect(menus[0].getAttribute("aria-label")).toBe("Actions for #2 Issue 2");
  });

  it("while the read is out (it waits on the tracker) the page reads as loading, never empty or failed", () => {
    answer(undefined, { isLoading: true, isFetching: true });
    draw();
    expect(screen.getAllByText("Reading the backlog...").length).toBeGreaterThan(0);
    expect(screen.queryByText("Could not read the backlog")).toBeNull();
    expect(screen.queryByText("Nothing waiting")).toBeNull();
    expect(screen.queryAllByRole("table")).toHaveLength(0);
  });

  it("each group is a captioned table, not a landmark of its own", () => {
    answer(DATA);
    draw();
    expect(screen.queryAllByRole("region")).toHaveLength(0);
    for (const t of screen.getAllByRole("table")) expect(t.querySelector("caption")).toBeTruthy();
  });

  it("triage waits on the issues nobody has: every group's unrouted", () => {
    expect(triageWaiting([{ unrouted: 3 }, { unrouted: 0 }, { unrouted: 2 }])).toBe(5);
    expect(triageWaiting(undefined)).toBe(0);
  });

  it("an opened day reads as a date, and none as nothing", () => {
    expect(openedLabel("2026-10-02")).toBe("Oct 2, 2026");
    expect(openedLabel("")).toBe("");
  });
});

describe("BacklogList: the page", () => {
  it("draws a table per release and for the issues, in rank order, and the cards with no release as lines", () => {
    answer(DATA);
    draw();
    expect(screen.getByText("Backlog — product")).toBeTruthy();
    expect(
      screen.getByText("2 ranked · 1 waiting for a release · 3 issues with no card"),
    ).toBeTruthy();
    expect(tables()).toEqual([
      ["v1.1.0ranked", "1 #7", "2 Q4R9", " H3RE"],
      [`v1.2.0${NOTHING_RANKED}`, " #9", " #21"],
      [`${NO_CARD_TITLE}not ranked · newest first`, " #22", " #20"],
    ]);
    const lines = screen.getByRole("list", { name: NO_RELEASE_TITLE });
    expect(lines.closest("[data-group]")!.textContent).toContain(
      "not ranked · oldest first · ⋯ chooses its release",
    );
    const items = within(lines).getAllByRole("listitem");
    expect(items).toHaveLength(1);
    expect(items[0].getAttribute("data-item")).toBe("card:M4T2");
    expect(items[0].textContent).toContain("M4T2A card with no releaseBacklog · 1 day ago");
    expect(
      within(items[0]).getByRole("button", { name: "Actions for M4T2 A card with no release" }),
    ).toBeTruthy();
  });

  it("a card's age, as the line with no release says it", () => {
    expect([0, 1, 9, null].map(ageLabel)).toEqual(["today", "1 day ago", "9 days ago", ""]);
  });

  it("a row: the title in full on hover, type pill, severity or a dash, the card's state or No card yet, the day, the link", () => {
    answer(DATA);
    draw();
    const first = screen.getAllByRole("row")[1];
    expect(within(first).getByText("Card K7M2").getAttribute("title")).toBe("Card K7M2");
    expect(within(first).getAllByText("Task").length).toBeGreaterThan(0);
    expect(within(first).getByText("sev2")).toBeTruthy();
    expect(within(first).getByText("Backlog")).toBeTruthy();
    expect(within(first).getAllByText("Oct 2, 2026").length).toBeGreaterThan(0);
    expect(
      within(first).getByRole("link", { name: "Open on GitHub: #7" }).getAttribute("href"),
    ).toBe(`${GH}7`);
    const issueRow = screen.getAllByRole("row").find((r) => r.textContent?.includes("Issue 22"))!;
    expect(within(issueRow).getByText(NO_CARD_YET)).toBeTruthy();
    // A card with no issue has no link to draw.
    const noLink = screen.getAllByRole("row").find((r) => r.textContent?.includes("Card H3RE"))!;
    expect(within(noLink).queryByRole("link")).toBeNull();
  });

  it("folded under the title, a row with no type shows the day alone; the Type column keeps its dash", () => {
    answer(DATA);
    draw();
    const issueRow = screen.getAllByRole("row").find((r) => r.textContent?.includes("Issue 22"))!;
    const fold = issueRow.querySelector("[data-fold]")!;
    expect(fold.textContent).toBe("Nov 3, 2026");
    expect(within(issueRow).getByText("\u2014")).toBeTruthy();
    const cardRow = screen.getAllByRole("row")[1];
    expect(
      within(cardRow.querySelector("[data-fold]") as HTMLElement).getByText("Task"),
    ).toBeTruthy();
  });

  it("a row a GitHub milestone placed carries the dashed mark; a card's own release does not", () => {
    answer(DATA);
    draw();
    expect(screen.getAllByText(FROM_MILESTONE)).toHaveLength(2);
    const own = screen.getAllByRole("row").find((r) => r.textContent?.includes("Card K7M2"))!;
    expect(within(own).queryByText(FROM_MILESTONE)).toBeNull();
  });

  it("a card carried from a tagged release sits in the release in progress, first among the unranked, marked as the Releases tab marks it", () => {
    const carried = (id: string, from: string) =>
      row(id, {
        milestone: from,
        release: "v1.2.0",
        carried_from: from,
        carried_line: `Carried from ${from}`,
      });
    const data: BacklogResponse = {
      ...DATA,
      rows: [
        row("OWN1", { rank: 1, milestone: "v1.2.0", release: "v1.2.0" }),
        row("OWN2", { milestone: "v1.2.0", release: "v1.2.0" }),
        carried("OLD1", "v1.0.0"),
        carried("OLD2", "v1.1.0"),
      ],
      issues: [],
      releases: { "v1.2.0": "inProgress" },
    };
    const groups = backlogGroups(data);
    expect(groups.map((g) => g.title)).toEqual(["v1.2.0"]);
    expect(groups[0].items.map((i) => i.key)).toEqual([
      "card:OWN1",
      "card:OLD1",
      "card:OLD2",
      "card:OWN2",
    ]);
    expect(groups[0].ranked).toBe(1);
    answer(data);
    draw();
    const mark = screen.getByText("Carried from v1.0.0");
    // The Releases tab's own badge -- outline, rounded, informative -- wears the same classes.
    const ref = render(
      <Badge appearance="outline" shape="rounded" color="informative">
        reference
      </Badge>,
    ).getByText("reference");
    // (A merged class hash, ___..., is the one that changes with a className passed in.)
    for (const name of ref.className.split(" ").filter((n) => !n.startsWith("___"))) {
      expect(mark.classList.contains(name)).toBe(true);
    }
    const line = screen.getAllByRole("row").find((r) => r.textContent?.includes("Card OLD1"))!;
    expect(line.getAttribute("data-carried")).toBe("v1.0.0");
    expect(within(line).queryByText(FROM_MILESTONE)).toBeNull();
    const own = screen.getAllByRole("row").find((r) => r.textContent?.includes("Card OWN2"))!;
    expect(own.getAttribute("data-carried")).toBeNull();
    expect(screen.getAllByText(/^Carried from /)).toHaveLength(2);
    // A screen reader hears the title and the mark apart: a comma between, as the plan row has it.
    const cell = within(line).getAllByRole("cell")[1];
    expect(cell.querySelector("span[title]")?.textContent).toBe("Card OLD1");
    expect(cell.querySelector("div")?.textContent).toBe("OLD1Card OLD1, Carried from v1.0.0");
  });

  it("the panel's tip says what the list is, and points nowhere it cannot go", () => {
    answer(DATA);
    draw();
    const tip = screen.getByRole("img", { name: "About the backlog" });
    const described = document.getElementById(tip.getAttribute("aria-describedby") ?? "");
    expect(described?.textContent).toBe(
      "What comes next, in order: rank 1 is the next thing to pull in its release.",
    );
  });

  it("a sort is a view: it says nothing is written, and Back to rank order puts it back", () => {
    answer(DATA);
    draw();
    expect(screen.queryByText(/a view, nothing is written/)).toBeNull();
    fireEvent.change(screen.getByRole("combobox", { name: "Sort" }), {
      target: { value: "title" },
    });
    // It says what this page does: a view writes nothing, and ranking needs rank order.
    expect(screen.getByText(/Sorted by title: a view, nothing is written/).textContent).toBe(
      "Sorted by title: a view, nothing is written. Ranking works in rank order only.",
    );
    fireEvent.click(screen.getByRole("button", { name: "Back to rank order" }));
    expect(screen.queryByText(/a view, nothing is written/)).toBeNull();
    expect((screen.getByRole("combobox", { name: "Sort" }) as HTMLSelectElement).value).toBe(
      "rank",
    );
  });

  it("the priority column is headed Pri on the page and Priority to a screen reader", () => {
    answer(DATA);
    draw();
    const head = screen.getAllByRole("columnheader").find((h) => h.textContent === "Pri");
    expect(head?.getAttribute("abbr")).toBe("Priority");
    expect(head?.getAttribute("title")).toBe("Priority");
  });

  it("the Sort select offers Rank first, then the four views", () => {
    answer(DATA);
    draw();
    const options = within(screen.getByRole("combobox", { name: "Sort" })).getAllByRole("option");
    expect(options.map((o) => o.textContent)).toEqual([
      "Rank",
      "Opened newest",
      "Type",
      "Priority",
      "Title",
    ]);
  });

  it("read-only until Reorder: no rank control and no grip; a menu only on a row with no release", () => {
    answer(DATA);
    draw();
    expect(screen.getByRole("button", { name: "Reorder" }).getAttribute("aria-pressed")).toBe(
      "false",
    );
    expect(screen.queryByRole("button", { name: /^Move |More actions/ })).toBeNull();
    const menus = screen.getAllByRole("button", { name: /^Actions for/ });
    expect(menus.map((b) => b.getAttribute("aria-label"))).toEqual([
      "Actions for M4T2 A card with no release",
      "Actions for #22 Issue 22",
      "Actions for #20 Issue 20",
    ]);
    // The only combobox is the Sort.
    expect(screen.getAllByRole("combobox")).toHaveLength(1);
  });

  it("ten issues with no card are a page: the pager comes with the eleventh", () => {
    expect(ISSUES_PAGE_SIZE).toBe(10);
    const opened = (i: number) => ({ opened: `2026-11-${String(20 - i).padStart(2, "0")}` });
    answer({
      ...DATA,
      rows: [],
      issues: Array.from({ length: 10 }, (_, i) => issue(100 + i, opened(i))),
    });
    const { unmount } = draw();
    expect(
      within(screen.getByRole("table", { name: NO_CARD_TABLE })).getAllByRole("row"),
    ).toHaveLength(11);
    expect(screen.queryByRole("button", { name: "Next page" })).toBeNull();
    unmount();
    answer({
      ...DATA,
      rows: [],
      issues: Array.from({ length: 11 }, (_, i) => issue(100 + i, opened(i))),
    });
    draw();
    expect(
      within(screen.getByRole("table", { name: NO_CARD_TABLE })).getAllByRole("row"),
    ).toHaveLength(11);
    expect(screen.getByRole("button", { name: "Next page" })).toBeTruthy();
  });

  it("the issues with no card are paged", () => {
    const many = Array.from({ length: ISSUES_PAGE_SIZE + 3 }, (_, i) =>
      issue(100 + i, { opened: `2026-11-${String(28 - (i % 28)).padStart(2, "0")}` }),
    );
    answer({ ...DATA, rows: [], issues: many });
    draw();
    const table = screen.getByRole("table", { name: NO_CARD_TABLE });
    expect(within(table).getAllByRole("row")).toHaveLength(ISSUES_PAGE_SIZE + 1);
    fireEvent.click(screen.getByRole("button", { name: "Next page" }));
    expect(
      within(screen.getByRole("table", { name: NO_CARD_TABLE })).getAllByRole("row"),
    ).toHaveLength(4);
  });

  it("Team Agile off: no Triage link, and its triage is never asked for", () => {
    answer(DATA);
    draw();
    expect(screen.queryByText(/waiting for triage/)).toBeNull();
    expect(useGetTriageWaitingQuery).toHaveBeenCalledWith({ skip: true });
  });

  it("Team Agile on: the link counts the issues nobody has yet, to Triage", () => {
    env = { features: { solitaireAgile: true } };
    useGetTriageWaitingQuery.mockReturnValue({
      data: { tracker: { ok: true, reason: "" }, groups: [{ unrouted: 59 }, { unrouted: 1 }] },
    });
    answer(DATA);
    draw();
    expect(useGetTriageWaitingQuery).toHaveBeenCalledWith({ skip: false });
    expect(
      screen.getByRole("link", { name: "60 issues waiting for triage" }).getAttribute("href"),
    ).toBe("/solitaire-agile/triage");
  });

  it("a tracker that did not answer: the cards still show, and the sentence is said plainly", () => {
    answer({ ...DATA, issues: [], tracker: { ok: false, reason: "gh is not installed." } });
    draw();
    expect(screen.getAllByRole("table")).toHaveLength(2);
    expect(screen.getByRole("list", { name: NO_RELEASE_TITLE })).toBeTruthy();
    expect(screen.getByRole("note").textContent).toContain("gh is not installed.");
  });

  it("an agent that did not answer: unread, said plainly", () => {
    answer(undefined, { error: { status: "FETCH_ERROR" } });
    draw();
    expect(screen.getByText("Could not read the backlog")).toBeTruthy();
    expect(screen.queryByRole("table")).toBeNull();
  });

  it("refresh reads the tracker again", () => {
    answer(DATA);
    draw();
    fireEvent.click(screen.getByRole("button", { name: /Refresh/ }));
    expect(refreshBacklog).toHaveBeenCalled();
  });
});

describe("what the page shows while a write is held", () => {
  it("moveKey: one key to a place counted from 1, the rest in their order", () => {
    expect(moveKey(["a", "b", "c"], "c", 1)).toEqual(["c", "a", "b"]);
    expect(moveKey(["a", "b", "c"], "a", 3)).toEqual(["b", "c", "a"]);
    expect(moveKey(["a", "b", "c"], "a", 9)).toEqual(["b", "c", "a"]);
    expect(moveKey(["a", "b"], "z", 1)).toEqual(["a", "b"]);
  });

  it("dropPlace: the place a drop lands, or null where it started", () => {
    // Row 0 dragged: the line above row 0 or row 1 is where it is already.
    expect(dropPlace(0, 0)).toBeNull();
    expect(dropPlace(0, 1)).toBeNull();
    expect(dropPlace(0, 2)).toBe(2);
    expect(dropPlace(0, 3)).toBe(3);
    expect(dropPlace(2, 0)).toBe(1);
  });

  it("heldGroups: a release in its held order, and a placed item at the bottom of its ranked rows", () => {
    const groups = backlogGroups(DATA);
    const release = groups.find((g) => g.kind === "release")!;
    const keys = release.items.slice(0, release.ranked).map((i) => i.key);
    const held = heldGroups(groups, {
      order: { [release.title]: [...keys].reverse() },
      placed: { "card:M4T2": release.title },
    });
    const after = held.find((g) => g.title === release.title)!;
    expect(after.items.slice(0, release.ranked).map((i) => i.key)).toEqual([...keys].reverse());
    expect(after.ranked).toBe(release.ranked + 1);
    expect(after.items[release.ranked].key).toBe("card:M4T2");
    expect(
      held.some((g) => g.items.some((i) => i.key === "card:M4T2" && g.kind !== "release")),
    ).toBe(false);
    // Nothing held: the groups as they came.
    expect(heldGroups(groups, { order: {}, placed: {} })).toBe(groups);
  });
});
