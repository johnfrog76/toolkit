import fs from "node:fs";
import path from "node:path";
import { fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import {
  TriagePage,
  contextLine,
  topToBack,
  triageQueue,
  whoLabel,
  withoutTop,
} from "./TriagePage";
import { openedLine, stackEdges } from "./TriageCard";
import { act } from "react";
import { CLOSE_REASON } from "./TriagePage";
import {
  POOL_LINE,
  WHY_PERSON,
  WHY_VACANT,
  seatTargets,
  targetKey,
  whyNoSpaceSeat,
} from "./triageSeats";
import type { OrgPosition, OrgResponse, OrgSeat, TriageResponse } from "./api.solitaireAgile";
import { markSeen, routedSinceSeen } from "../ado/triageReturn";

// The Triage page: one open issue at a time, drawn as an index card on the stack
// still to come, the unmilestoned group first, its milestone's context line above
// it, the severity stamps and the target release on the card, the size under it,
// and every answer ONE POST /api/cmd/Route with the argv buildRouteParams makes.
// The response is built from the SHARED fixture the CLI and the agent assert
// (Tests/fixtures/rituals/triage.json) and the golden text beside it.

const FIXTURES = path.resolve(__dirname, "../../../../Tests/fixtures/rituals");

interface FixtureIssue {
  number: number;
  title: string;
  url: string;
  assignees?: (string | { login: string })[];
}
interface FixtureCase {
  name: string;
  space: string;
  tracker: { ok: boolean; reason: string };
  issues: FixtureIssue[];
  expected: {
    sizes: string[];
    groups: {
      milestone: string;
      open: number;
      routed: number;
      unrouted: number;
      context: string;
      issues: number[];
    }[];
    issues: Record<
      string,
      { worker: string; size: string; who: string; severity: string; deepWater: boolean }
    >;
    /** The card's face, the agent's alone (the fixture's "_"). */
    card?: Record<string, { type: string; opened: string; excerpt: string }>;
    text: string;
  };
}
const table = JSON.parse(fs.readFileSync(path.join(FIXTURES, "triage.json"), "utf8")) as {
  labels: { name: string; description: string }[];
  cases: FixtureCase[];
};

/** The route's response for one fixture case. */
function responseFor(name: string): TriageResponse {
  const c = table.cases.find((x) => x.name === name);
  if (!c) throw new Error(`no fixture case ${name}`);
  const byNumber = new Map(c.issues.map((i) => [i.number, i]));
  const nameOf = (label: string) =>
    (table.labels.find((l) => l.name === label)?.description ?? "")
      .replace(/^Routed to\s*/, "")
      .split(" -- ")[0];
  return {
    ceremony: "triage",
    space: c.space,
    tracker: c.tracker,
    slots: ["milestone", "severity", "size"],
    severities: ["sev1", "sev2", "sev3"],
    deepWaterLabel: "deep-water",
    sizes: c.expected.sizes.map((label) => ({ label, name: nameOf(label) })),
    groups: c.expected.groups.map((g) => ({
      ...g,
      issues: g.issues.map((n) => {
        const i = byNumber.get(n);
        if (!i) throw new Error(`fixture ${name}: no issue #${n}`);
        const first = (i.assignees ?? [])[0];
        const assignee = typeof first === "string" ? first : (first?.login ?? "");
        return {
          number: n,
          title: i.title,
          url: i.url,
          assignee,
          ...c.expected.issues[String(n)],
          ...c.expected.card?.[String(n)],
        };
      }),
    })),
    text: fs.readFileSync(path.join(FIXTURES, c.expected.text), "utf8"),
  };
}

let answer: { data?: unknown; error?: unknown; isLoading?: boolean } = {};
let orgAnswer: { data?: unknown; error?: unknown; isLoading?: boolean } = {};
let askedSpace: string | null = null;
const refreshed: string[] = [];
const posted: string[][] = [];
const closed: string[][] = [];
type Result = { status: string; output: string; error: string | null };
let routeResult: Result = { status: "success", output: "Routed.", error: null };
let closeResult: Result = { status: "success", output: "Closed.", error: null };
/** What Refresh's own read answers: by default the read the page already holds;
 *  set to a promise to hold it, or to make it fail. */
let refreshAnswer: (() => Promise<unknown>) | null = null;
/** A send that waits: set, and the next Route answers only when it is let go. */
let holdRoute: Promise<void> | null = null;

jest.mock("./api.solitaireAgile", () => ({
  useGetTriageQuery: (space: string) => {
    askedSpace = space;
    return { isLoading: false, isFetching: false, refetch: jest.fn(), ...answer };
  },
  useGetOrgChartQuery: () => ({ isLoading: false, ...orgAnswer }),
  useRefreshTriageMutation: () => [
    (space: string) => {
      refreshed.push(space);
      return { unwrap: refreshAnswer ?? (() => Promise.resolve(answer.data)) };
    },
    { isLoading: false },
  ],
  useRunRouteMutation: () => [
    ({ params }: { params: string[] }) => {
      posted.push(params);
      const result = { command: "Route", exit_code: 0, duration: 0, ...routeResult };
      const wait = holdRoute;
      return {
        unwrap: () => (wait ? wait.then(() => result) : Promise.resolve(result)),
      };
    },
    { isLoading: false },
  ],
  useRunTriageCloseMutation: () => [
    ({ params }: { params: string[] }) => {
      closed.push(params);
      return {
        unwrap: () =>
          Promise.resolve({ command: "CloseItem", exit_code: 0, duration: 0, ...closeResult }),
      };
    },
    { isLoading: false },
  ],
}));
jest.mock("../ado/api.ado", () => ({
  useGetMilestonesQuery: () => ({
    data: {
      supported: true,
      milestones: [
        { title: "Phase 6: ledgers", state: "open" },
        { title: "Going public", state: "open" },
        { title: "Shipped long ago", state: "closed" },
      ],
    },
  }),
}));
// The new-issue dialog is ActionDialog's own subject (ActionDialog.parent.test.tsx);
// here it is a stand-in that says how it was opened.
const dialogOpens: { tab: string; initialParent?: number }[] = [];
jest.mock("../ado/ActionDialog", () => ({
  ActionDialog: (props: { tab: string; initialParent?: number; onClose: () => void }) => {
    dialogOpens.push({ tab: props.tab, initialParent: props.initialParent });
    return (
      <div role="dialog" aria-label="new-issue dialog">
        parent #{props.initialParent}
        <button onClick={props.onClose}>Close the dialog</button>
      </div>
    );
  },
}));
jest.mock("../../shell/api", () => ({
  useGetEnvQuery: () => ({ isLoading: false, data: { config: { activeSpace: "toolkit" } } }),
}));

// The org chart in use, as GET /api/ritual/org serves it: the owner (a person),
// two VPs (models), a vacant design lead, a team lead with a seat per Space --
// alpha's and toolkit's -- and the builder pool. Six targets, keys 1 to 6.
function seat(id: string, fields: Partial<OrgSeat> = {}): OrgSeat {
  const model = fields.model ?? null;
  const person = fields.person ?? null;
  return {
    id,
    roleTitle: null,
    model,
    modelName: fields.modelName ?? null,
    person,
    session: null,
    merges: null,
    space: null,
    state: model || person ? "staffed" : "vacant",
    ...fields,
  };
}
function position(
  id: string,
  title: string,
  reportsTo: string | null,
  level: number,
  seats: OrgSeat[],
): OrgPosition {
  return {
    id,
    title,
    prompt: null,
    reportsTo,
    defaultModel: null,
    recommend: [],
    level,
    seats,
    promptTitle: null,
    promptRef: null,
    defaultModelName: null,
  };
}
const POSITIONS: OrgPosition[] = [
  position("owner", "Owner", null, 0, [seat("owner", { person: "John" })]),
  position("vp-product", "VP of product", "owner", 1, [
    seat("vp-product", { model: "fable", modelName: "Fable 5.2" }),
  ]),
  position("vp-engineering", "VP of engineering", "owner", 1, [
    seat("vp-engineering", { model: "opus", modelName: "Opus 5.5" }),
  ]),
  position("design-lead", "Design lead", "vp-product", 2, [seat("design-lead")]),
  position("team-lead", "Team lead", "vp-engineering", 2, [
    seat("alpha", { model: "opus", modelName: "Opus 5.5", space: "alpha" }),
    seat("toolkit", { model: "opus", modelName: "Opus 5.5", space: "toolkit" }),
  ]),
  position("builder", "Builder", "team-lead", 3, []),
];
function orgOf(positions: OrgPosition[]): OrgResponse {
  return {
    activeTree: "main",
    tree: {
      id: "main",
      title: "Main",
      size: null,
      shortDescription: null,
      description: null,
      teamSize: null,
      preset: null,
      positions,
    },
  };
}

beforeEach(() => {
  answer = {};
  orgAnswer = { data: orgOf(POSITIONS) };
  askedSpace = null;
  refreshed.length = 0;
  refreshAnswer = null;
  posted.length = 0;
  closed.length = 0;
  dialogOpens.length = 0;
  holdRoute = null;
  routeResult = { status: "success", output: "Routed.", error: null };
  closeResult = { status: "success", output: "Closed.", error: null };
  markSeen();
});

/** The card in front, as "#<n> <title>": the card is named "Issue #<n>: <title>". */
const shownNumber = () =>
  (screen.getByRole("article").getAttribute("aria-label") ?? "").replace(/^Issue (#\d+): /, "$1 ");

/** A key pressed with the focus on the page's body. */
const press = (key: string, on: Element = document.body) => fireEvent.keyDown(on, { key });

/** A seat's button, by its accessible name: "<title>, <who>". jsdom's name computation
 *  trims the hidden ", " between the lines to ","; a browser keeps the space. */
const seatButton = (name: string) =>
  screen.getByRole("button", { name: (n) => n.replace(/,\s*/, ", ") === name });

describe("the rules the page reads", () => {
  it("the queue is the read's order: the group with no milestone first", () => {
    expect(triageQueue(responseFor("mixed"))).toEqual([
      140, 141, 142, 143, 144, 146, 148, 145, 147,
    ]);
  });

  it("the context line names the milestone, or says there is none", () => {
    const [none, phase] = responseFor("mixed").groups;
    expect(contextLine(none)).toBe("No milestone -- 2 open, 2 routed, 0 unrouted");
    expect(contextLine(phase)).toBe("Phase 6: ledgers -- 3 open, 3 routed, 0 unrouted");
  });

  it("the stack shows an edge for each card waiting under the top, at most two", () => {
    expect([0, 1, 2, 3, 60].map(stackEdges)).toEqual([0, 1, 2, 2, 2]);
  });

  it("the age line says how long ago it was opened, and nothing when the read did not say", () => {
    expect(openedLine("")).toBe("");
    expect(openedLine(undefined)).toBe("");
    expect(openedLine("not a date")).toBe("");
    expect(openedLine("2026-01-01T00:00:00Z")).toMatch(/^opened \d+ (days?|months?|years?) ago$/);
  });

  it("who: the agent's who decides, and an older read with none falls back to the size", () => {
    const [, phase] = responseFor("mixed").groups;
    expect(whoLabel(phase.issues[2])).toBe("Sonnet");
    expect(whoLabel({ ...phase.issues[2], who: undefined })).toBe("Sonnet");
    expect(whoLabel({ ...phase.issues[1], who: undefined })).toBe("nobody");
    const [noViewer] = responseFor("no-viewer").groups;
    expect(noViewer.issues.map(whoLabel)).toEqual(["@johnfrog76", "Fable", "nobody"]);
  });
});

describe("the seats the page draws", () => {
  it("one target per position, in tree order, the builder pool last, keys 1 to 6", () => {
    const targets = seatTargets(POSITIONS, "toolkit");
    expect(targets.map((t) => [t.title, t.who, t.kind === "seat" ? t.address : "pool"])).toEqual([
      ["Owner", "John", "owner.owner"],
      ["VP of product", "Fable 5.2", "vp-product.vp-product"],
      ["VP of engineering", "Opus 5.5", "vp-engineering.vp-engineering"],
      ["Design lead", "Vacant", ""],
      ["Team lead", "Opus 5.5 · toolkit", "team-lead.toolkit"],
      ["Builder pool", POOL_LINE, "pool"],
    ]);
    expect(targets.map((_, i) => targetKey(i))).toEqual(["1", "2", "3", "4", "5", "6"]);
    expect(targetKey(6)).toBe("");
  });

  it("a position with a seat per Space shows the active Space's seat", () => {
    const alpha = seatTargets(POSITIONS, "alpha").find((t) => t.id === "team-lead");
    expect(alpha).toMatchObject({ who: "Opus 5.5 · alpha", address: "team-lead.alpha" });
    const none = seatTargets(POSITIONS, "widgets").find((t) => t.id === "team-lead");
    expect(none).toMatchObject({ address: "", whyNot: whyNoSpaceSeat("widgets") });
  });

  it("with no Space named, the no-seat sentences leave no gap", () => {
    expect(whyNoSpaceSeat("")).toBe(
      "No seat of this position serves this Space. Staff one on the Org tab.",
    );
    expect(seatTargets(POSITIONS, "").find((t) => t.id === "team-lead")?.who).toBe(
      "No seat in this Space",
    );
  });

  it("a vacant seat and a person's seat other than the owner's cannot take a card, and say why", () => {
    const coach = position("coach", "Coach", "owner", 1, [seat("coach", { person: "Sam" })]);
    const targets = seatTargets([...POSITIONS.slice(0, 4), coach], "toolkit");
    expect(targets.find((t) => t.id === "design-lead")).toMatchObject({
      address: "",
      whyNot: WHY_VACANT,
    });
    expect(targets.find((t) => t.id === "coach")).toMatchObject({
      who: "Sam",
      address: "",
      whyNot: WHY_PERSON,
    });
    // The owner is a person too, and the owner's seat is you: Route -Assign me.
    expect(targets.find((t) => t.id === "owner")).toMatchObject({ whyNot: "" });
  });

  it("a tree with no pool still ends on the builder pool, and no org draws the pool alone", () => {
    expect(seatTargets(POSITIONS.slice(0, 2), "toolkit").map((t) => t.kind)).toEqual([
      "seat",
      "seat",
      "pool",
    ]);
    expect(seatTargets([], "toolkit").map((t) => t.title)).toEqual(["Builder pool"]);
  });

  it("the deck: a hand-off takes the top card off, a skip sends it to the back", () => {
    expect(withoutTop([1, 2, 3])).toEqual([2, 3]);
    expect(topToBack([1, 2, 3])).toEqual([2, 3, 1]);
    expect(topToBack([1])).toEqual([1]);
  });
});

describe("the Triage page", () => {
  it("asks about the Space you are in, and opens on the first unplaced issue", () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    expect(askedSpace).toBe("toolkit");
    expect(screen.getByRole("heading", { level: 1 }).textContent).toBe("Triage -- toolkit");
    expect(shownNumber()).toBe("#140 Split the drawer");
    expect(screen.getByRole("link", { name: "Open on GitHub" }).getAttribute("href")).toBe(
      "https://github.com/johnfrog76/toolkit/issues/140",
    );
    expect(screen.getByTestId("triage-context").textContent).toBe(
      "No milestone -- 2 open, 2 routed, 0 unrouted",
    );
    expect(screen.getByText("9 left")).toBeTruthy();
    // Who has it is said on the card: the first issue is yours.
    expect(screen.getByTestId("triage-who").textContent).toBe("me");
  });

  it("the card's face: number, type, age, title, how it starts, and the stack under it", () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    const card = screen.getByRole("article", { name: "Issue #140: Split the drawer" });
    expect(card.textContent).toMatch(/#140/);
    expect(within(card).getByText("bug")).toBeTruthy();
    expect(card.textContent).toMatch(/opened \d+ (days?|months?|years?) ago/);
    expect(within(card).getByRole("heading", { level: 2 }).textContent).toBe("Split the drawer");
    // Plain text from the agent, drawn as text: nothing in it is markup.
    expect(screen.getByTestId("triage-excerpt").textContent).toBe(
      "The drawer is too wide & splits badly. See Drawer.tsx.",
    );
    expect(card.querySelector("b, img, code")).toBeNull();
    // Eight more wait under it: the stack shows its two edges.
    expect(screen.getByTestId("triage-stack").getAttribute("data-edges")).toBe("2");
    // The card takes the focus by script alone.
    expect(card.getAttribute("tabindex")).toBe("-1");
  });

  it("a card with no body, type or age shows none of them", () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    for (let i = 0; i < 4; i++) fireEvent.click(screen.getByRole("button", { name: "Skip" }));
    expect(shownNumber()).toBe("#144 Ledger tests");
    // The excerpt's box stays, empty, so the card keeps its height.
    expect(screen.getByTestId("triage-excerpt").textContent).toBe("");
    expect(screen.getByRole("article").textContent).not.toMatch(/opened/);
  });

  it("the last card has no stack under it", () => {
    answer = { data: responseFor("all-placed") };
    render(<TriagePage />);
    expect(screen.getByTestId("triage-stack").getAttribute("data-edges")).toBe("0");
  });

  it("the severity stamps say which is pressed", () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    const group = screen.getByRole("group", { name: "Severity" });
    const pressed = Array.from(group.querySelectorAll("button")).map((b) => [
      b.textContent,
      b.getAttribute("aria-pressed"),
    ]);
    expect(pressed).toEqual([
      ["sev1", "false"],
      ["sev2", "true"],
      ["sev3", "false"],
    ]);
  });

  it("the model chips, Assign Fable and Next are gone", () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    for (const name of ["Next", "me", "Sonnet", "Opus", "Fable", "deep-water", "Assign Fable"])
      expect(screen.queryByRole("button", { name })).toBeNull();
    expect(screen.queryByText("Size")).toBeNull();
  });

  it("the seats are drawn under their heading, each named by its text, with its key", () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    expect(screen.getByRole("heading", { level: 2, name: "Hand off to a seat" })).toBeTruthy();
    const seats = within(screen.getByTestId("triage-seats")).getAllByRole("button");
    // The key caps are decoration: the button's name is its text, the key its shortcut.
    expect(seats.map((b) => [b.textContent, b.getAttribute("aria-keyshortcuts")])).toEqual([
      ["Owner, John1", "1"],
      ["VP of product, Fable 5.22", "2"],
      ["VP of engineering, Opus 5.53", "3"],
      ["Design lead, Vacant4", "4"],
      ["Team lead, Opus 5.5 · toolkit5", "5"],
      ["Builder pool, Sonnet by default6", "6"],
    ]);
    expect(seatButton("Design lead, Vacant")).toBe(seats[3]);
  });

  it("a seat routes the top card by its address, from a click and from its key", async () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    fireEvent.click(seatButton("VP of engineering, Opus 5.5"));
    expect(posted).toEqual([["140", "-Seat", "vp-engineering.vp-engineering"]]);
    await waitFor(() => expect(shownNumber()).toBe("#141 Port the cast atoms"));
    expect(screen.getByTestId("triage-status").textContent).toBe(
      "#140 → VP of engineering. Next: #141.",
    );
    // The next card has the focus, so its name is read and the keys answer at once.
    expect(document.activeElement).toBe(screen.getByRole("article"));
    press("1");
    expect(posted[1]).toEqual(["141", "-Seat", "owner.owner"]);
    await waitFor(() => expect(shownNumber()).toBe("#142 Re-plumb the bridge"));
    press("2");
    expect(posted[2]).toEqual(["142", "-Seat", "vp-product.vp-product"]);
    await waitFor(() => expect(shownNumber()).toBe("#143 Ledger counts"));
    expect(screen.getByText("6 left")).toBeTruthy();
  });

  it("the team lead's key routes to the active Space's seat", async () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    expect(seatButton("Team lead, Opus 5.5 · toolkit")).toBeTruthy();
    press("5");
    expect(posted).toEqual([["140", "-Seat", "team-lead.toolkit"]]);
    await waitFor(() => expect(shownNumber()).toBe("#141 Port the cast atoms"));
  });

  it("a vacant seat is shown, focusable and disabled, says why, and its key does nothing", () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    const vacant = seatButton("Design lead, Vacant");
    expect(vacant.getAttribute("aria-disabled")).toBe("true");
    expect(vacant.getAttribute("aria-keyshortcuts")).toBe("4");
    const described = (vacant.getAttribute("aria-describedby") ?? "")
      .split(" ")
      .map((id) => document.getElementById(id)?.textContent ?? "")
      .join(" ");
    expect(described).toContain(WHY_VACANT);
    fireEvent.click(vacant);
    press("4");
    expect(posted).toEqual([]);
    expect(shownNumber()).toBe("#140 Split the drawer");
  });

  it("a person's seat other than the owner's is disabled with its reason", () => {
    orgAnswer = {
      data: orgOf([
        ...POSITIONS.slice(0, 3),
        position("coach", "Coach", "owner", 1, [seat("coach", { person: "Sam" })]),
      ]),
    };
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    const coach = seatButton("Coach, Sam");
    expect(coach.getAttribute("aria-disabled")).toBe("true");
    const described = (coach.getAttribute("aria-describedby") ?? "")
      .split(" ")
      .map((id) => document.getElementById(id)?.textContent ?? "")
      .join(" ");
    expect(described).toContain(WHY_PERSON);
    press("4");
    expect(posted).toEqual([]);
  });

  it("a seventh target has no key cap and no key", () => {
    orgAnswer = {
      data: orgOf([
        ...POSITIONS.slice(0, 5),
        position("qa", "QA", "vp-engineering", 2, [
          seat("qa", { model: "sonnet", modelName: "Sonnet 5.5" }),
        ]),
        POSITIONS[5],
      ]),
    };
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    const pool = seatButton("Builder pool, Sonnet by default");
    expect(pool.getAttribute("aria-keyshortcuts")).toBeNull();
    expect(pool.textContent).toBe("Builder pool, Sonnet by default");
    press("7");
    expect(posted).toEqual([]);
    expect(screen.queryByTestId("triage-pool-question")).toBeNull();
  });

  it("the builder pool asks which model builds it, with the keys off while it asks", async () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    press("6");
    const question = screen.getByRole("group", { name: "Build with" });
    const sonnet = within(question).getByRole("button", { name: "Sonnet" });
    expect(document.activeElement).toBe(sonnet);
    expect(
      within(question)
        .getAllByRole("button")
        .map((b) => b.textContent),
    ).toEqual(["Sonnet", "Opus", "Fable · deep water", "Cancel"]);
    // While it asks, 1 cannot route to the owner, and the arrows do nothing.
    press("1");
    press("ArrowLeft");
    press("ArrowDown");
    expect(posted).toEqual([]);
    expect(shownNumber()).toBe("#140 Split the drawer");
    expect(screen.queryByTestId("triage-close-question")).toBeNull();
    // Esc closes it, and the focus goes back to the pool.
    fireEvent.keyDown(sonnet, { key: "Escape" });
    expect(screen.queryByTestId("triage-pool-question")).toBeNull();
    await waitFor(() =>
      expect(document.activeElement).toBe(seatButton("Builder pool, Sonnet by default")),
    );
  });

  it("each pool answer is one Route: Sonnet, Opus, and Fable with deep water", async () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    const choose = async (name: string, next: string) => {
      fireEvent.click(seatButton("Builder pool, Sonnet by default"));
      fireEvent.click(screen.getByRole("button", { name }));
      await waitFor(() => expect(shownNumber()).toBe(next));
    };
    await choose("Sonnet", "#141 Port the cast atoms");
    await choose("Opus", "#142 Re-plumb the bridge");
    await choose("Fable · deep water", "#143 Ledger counts");
    expect(posted).toEqual([
      ["140", "-Size", "sonnet"],
      ["141", "-Size", "opus"],
      ["142", "-Size", "fable", "-DeepWater"],
    ]);
    expect(screen.getByTestId("triage-status").textContent).toBe(
      "#142 → Fable, deep water. Next: #143.",
    );
  });

  it("Cancel closes the pool's question and writes nothing", () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    fireEvent.click(seatButton("Builder pool, Sonnet by default"));
    fireEvent.click(screen.getByRole("button", { name: "Cancel" }));
    expect(screen.queryByTestId("triage-pool-question")).toBeNull();
    expect(posted).toEqual([]);
  });

  it("Skip sends the card to the back of the deck and writes nothing, from a click and from ←", () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    const first = shownNumber();
    fireEvent.click(screen.getByRole("button", { name: "Skip" }));
    expect(shownNumber()).not.toBe(first);
    expect(screen.getByTestId("triage-status").textContent).toMatch(/^#\d+ skipped\.$/);
    expect(document.activeElement).toBe(screen.getByRole("article"));
    // Round the deck: the skipped card comes back up.
    const n = triageQueue(responseFor("mixed")).length;
    for (let i = 1; i < n; i++) press("ArrowLeft");
    expect(shownNumber()).toBe(first);
    expect(posted).toEqual([]);
    expect(closed).toEqual([]);
  });

  it("Close offers Duplicate or Won't do, and closes through CloseItem as not planned", async () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    fireEvent.click(screen.getByRole("button", { name: "Close" }));
    const line = screen.getByRole("group", { name: "Close #140 as" });
    const duplicate = within(line).getByRole("button", { name: "Duplicate" });
    expect(document.activeElement).toBe(duplicate);
    fireEvent.click(duplicate);
    expect(closed).toEqual([
      ["140", "-Comment", "Closed in triage as a duplicate.", "-Reason", CLOSE_REASON],
    ]);
    expect(CLOSE_REASON).toBe("NotPlanned");
    await waitFor(() => expect(shownNumber()).toBe("#141 Port the cast atoms"));
    expect(screen.getByTestId("triage-status").textContent).toBe("#140 closed as a duplicate.");
    press("ArrowDown");
    fireEvent.click(screen.getByRole("button", { name: "Won't do" }));
    expect(closed[1]).toEqual([
      "141",
      "-Comment",
      "Closed in triage: not planned.",
      "-Reason",
      "NotPlanned",
    ]);
    await waitFor(() => expect(shownNumber()).toBe("#142 Re-plumb the bridge"));
    expect(posted).toEqual([]);
  });

  it("Esc and Cancel close Close's line with nothing written, and the focus goes back to Close", async () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    press("ArrowDown");
    fireEvent.keyDown(screen.getByRole("button", { name: "Duplicate" }), { key: "Escape" });
    expect(screen.queryByTestId("triage-close-question")).toBeNull();
    await waitFor(() =>
      expect(document.activeElement).toBe(screen.getByRole("button", { name: "Close" })),
    );
    press("ArrowDown");
    fireEvent.click(screen.getByRole("button", { name: "Cancel" }));
    expect(screen.queryByTestId("triage-close-question")).toBeNull();
    expect(closed).toEqual([]);
  });

  it("while a choice is sending only the pressed target spins, every other is disabled, and the keys are off", async () => {
    answer = { data: responseFor("mixed") };
    let release: () => void = () => {};
    holdRoute = new Promise<void>((resolve) => {
      release = resolve;
    });
    render(<TriagePage />);
    const vp = seatButton("VP of engineering, Opus 5.5");
    fireEvent.click(vp);
    await waitFor(() => expect(screen.getAllByTestId("triage-sending")).toHaveLength(1));
    expect(vp.contains(screen.getByTestId("triage-sending"))).toBe(true);
    // The pressed one keeps the focus; the others are disabled outright.
    expect(vp.getAttribute("aria-disabled")).toBe("true");
    expect((seatButton("Owner, John") as HTMLButtonElement).disabled).toBe(true);
    // A disabled target keeps its key cap.
    expect(seatButton("Owner, John").textContent).toContain("1");
    expect((screen.getByRole("button", { name: "Skip" }) as HTMLButtonElement).disabled).toBe(true);
    expect(screen.getByRole("button", { name: "Skip" }).textContent).toContain("\u2190");
    expect((screen.getByRole("button", { name: "Close" }) as HTMLButtonElement).disabled).toBe(
      true,
    );
    expect((screen.getByRole("button", { name: "Split" }) as HTMLButtonElement).disabled).toBe(
      true,
    );
    press("1");
    press("ArrowLeft");
    expect(posted).toHaveLength(1);
    await act(async () => {
      release();
      await holdRoute;
    });
    await waitFor(() => expect(shownNumber()).toBe("#141 Port the cast atoms"));
    expect(screen.queryByTestId("triage-sending")).toBeNull();
  });

  it("a refusal keeps the card, says the verb's sentence, and gives the focus back to the seat", async () => {
    answer = { data: responseFor("mixed") };
    routeResult = {
      status: "error",
      output: "",
      error: "The seat team-lead.toolkit sits 'opus-9', which Config/models.json does not know.",
    };
    render(<TriagePage />);
    const lead = seatButton("Team lead, Opus 5.5 · toolkit");
    fireEvent.click(lead);
    const alert = await screen.findByRole("alert");
    await waitFor(() => expect(alert.textContent).toMatch(/does not know/));
    expect(shownNumber()).toBe("#140 Split the drawer");
    expect(document.activeElement).toBe(lead);
    // Dismiss takes the message away.
    fireEvent.click(within(alert).getByRole("button", { name: "Dismiss" }));
    expect(screen.queryByRole("alert")).toBeNull();
  });

  it("the keys do nothing while a select or a text field has the focus", () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    const select = screen.getByRole("combobox", { name: "Target release" });
    select.focus();
    press("3", select);
    press("ArrowLeft", select);
    press("ArrowDown", select);
    const field = document.createElement("input");
    document.body.appendChild(field);
    field.focus();
    press("1", field);
    press("ArrowLeft", field);
    field.remove();
    expect(posted).toEqual([]);
    expect(shownNumber()).toBe("#140 Split the drawer");
    expect(screen.queryByTestId("triage-close-question")).toBeNull();
  });

  it("the keys are listened for on the Triage page alone", () => {
    answer = { data: responseFor("mixed") };
    const { unmount } = render(<TriagePage />);
    unmount();
    press("1");
    press("ArrowDown");
    expect(posted).toEqual([]);
    expect(closed).toEqual([]);
  });

  it("no org chart in use says so, and the pool, Skip and Close still work, the pool on key 1", () => {
    orgAnswer = { error: { status: 404, data: { detail: { kind: "missing", message: "" } } } };
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    const said = screen.getByTestId("triage-no-org");
    expect(said.textContent).toBe("No org chart is in use.Choose one on the Org tab.");
    // Empty, not a failed read: nothing announced, nothing red.
    expect(within(said).queryByRole("alert")).toBeNull();
    expect(screen.queryByTestId("triage-org-unread")).toBeNull();
    expect(
      within(screen.getByTestId("triage-seats"))
        .getAllByRole("button")
        .map((b) => b.getAttribute("aria-keyshortcuts")),
    ).toEqual(["1"]);
    press("1");
    expect(screen.getByRole("group", { name: "Build with" })).toBeTruthy();
    fireEvent.click(screen.getByRole("button", { name: "Cancel" }));
    press("ArrowLeft");
    expect(shownNumber()).toBe("#141 Port the cast atoms");
    press("ArrowDown");
    expect(screen.getByRole("group", { name: "Close #141 as" })).toBeTruthy();
  });

  it("an org read that fails never says there is no chart: it says the seats were not read", () => {
    orgAnswer = { error: { status: "FETCH_ERROR" } };
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    const said = screen.getByTestId("triage-org-unread");
    // The failed-read tone: announced, grey, never the error red.
    expect(within(said).getByRole("alert").textContent).toBe(
      "Couldn't read the org chart, so the seats aren't shown.",
    );
    expect(screen.queryByTestId("triage-no-org")).toBeNull();
    expect(screen.queryByText(/No org chart/)).toBeNull();
    press("1");
    expect(screen.getByRole("group", { name: "Build with" })).toBeTruthy();
    fireEvent.click(screen.getByRole("button", { name: "Opus" }));
    expect(posted).toEqual([["140", "-Size", "opus"]]);
  });

  it("a 409 from the org read is a failed read too, not no chart", () => {
    orgAnswer = { error: { status: 409, data: { detail: { kind: "invalid", message: "x" } } } };
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    expect(screen.getByTestId("triage-org-unread")).toBeTruthy();
    expect(screen.queryByTestId("triage-no-org")).toBeNull();
  });

  it("Skip's and Close's InfoTips sit beside their buttons, never inside them", () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    for (const [id, name, about] of [
      ["triage-skip", "Skip", "About Skip"],
      ["triage-close", "Close", "About Close"],
    ]) {
      const button = screen.getByRole("button", { name });
      expect(button.getAttribute("data-testid")).toBe(id);
      const tip = screen.getByTestId(`${id}-tip`);
      const icon = within(tip).getByRole("img", { name: about });
      expect(button.contains(icon)).toBe(false);
      expect(tip.parentElement).toBe(button.parentElement);
    }
  });

  it("Split opens the new-issue dialog with the issue in front named as the parent", () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    // No dialog, and none of its reads, until Split is used.
    expect(screen.queryByRole("dialog")).toBeNull();
    expect(dialogOpens).toEqual([]);
    const split = screen.getByRole("button", { name: "Split" }) as HTMLButtonElement;
    expect(split.disabled).toBe(false);
    expect(split.getAttribute("title")).toBe("Create sub-issues of this one, one at a time");
    fireEvent.click(split);
    expect(screen.getByRole("dialog", { name: "new-issue dialog" }).textContent).toMatch(
      /parent #140/,
    );
    expect(dialogOpens[dialogOpens.length - 1]).toEqual({ tab: "new-item", initialParent: 140 });
    // Split writes nothing itself: the create is the dialog's, through NewItem.
    expect(posted).toEqual([]);
    // While the dialog is open the page's keys are off.
    press("1");
    press("ArrowLeft");
    expect(posted).toEqual([]);
    expect(shownNumber()).toBe("#140 Split the drawer");
    fireEvent.click(screen.getByRole("button", { name: "Close the dialog" }));
    expect(screen.queryByRole("dialog")).toBeNull();
  });

  it("Split follows the card in front", () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    press("ArrowLeft");
    press("ArrowLeft");
    fireEvent.click(screen.getByRole("button", { name: "Split" }));
    expect(dialogOpens[dialogOpens.length - 1]).toEqual({ tab: "new-item", initialParent: 142 });
  });

  it("a pool answer the repo has no worker label for cannot be sent, and says why", () => {
    const data = responseFor("mixed");
    data.sizes = data.sizes.filter((s) => s.label !== "opus");
    answer = { data };
    render(<TriagePage />);
    fireEvent.click(seatButton("Builder pool, Sonnet by default"));
    const opus = screen.getByRole("button", { name: "Opus" });
    expect(opus.getAttribute("aria-disabled")).toBe("true");
    fireEvent.click(opus);
    expect(posted).toEqual([]);
  });

  it("a severity is one Route, and the card stays in front", async () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    fireEvent.click(screen.getByRole("button", { name: "sev1" }));
    expect(posted).toEqual([["140", "-Severity", "sev1"]]);
    expect(await screen.findByText("Routed.")).toBeTruthy();
    expect(shownNumber()).toBe("#140 Split the drawer");
  });

  it("a written answer is noted for the Backlog list's line back from Triage; a refusal is not", async () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    fireEvent.click(screen.getByRole("button", { name: "sev1" }));
    await screen.findByText("Routed.");
    expect(routedSinceSeen()).toEqual([140]);
    // The same issue answered again counts once.
    // The second answer's outcome is drawn after it is noted; wait on that, not the post.
    routeResult = { status: "success", output: "Routed again.", error: null };
    fireEvent.click(screen.getByRole("button", { name: "sev2" }));
    await screen.findByText("Routed again.");
    expect(posted).toHaveLength(2);
    expect(routedSinceSeen()).toEqual([140]);
  });

  it("a seat's written route is noted for the Backlog list's line; a close is not", async () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    fireEvent.click(seatButton("VP of engineering, Opus 5.5"));
    await waitFor(() => expect(shownNumber()).toBe("#141 Port the cast atoms"));
    expect(routedSinceSeen()).toEqual([140]);
    press("ArrowDown");
    fireEvent.click(screen.getByRole("button", { name: "Duplicate" }));
    await waitFor(() => expect(shownNumber()).toBe("#142 Re-plumb the bridge"));
    expect(routedSinceSeen()).toEqual([140]);
  });

  it("a refused answer routes nothing, so it is not noted", async () => {
    answer = { data: responseFor("mixed") };
    routeResult = { status: "error", output: "", error: "No." };
    render(<TriagePage />);
    fireEvent.click(screen.getByRole("button", { name: "sev1" }));
    expect(await screen.findByText(/No\./)).toBeTruthy();
    expect(routedSinceSeen()).toEqual([]);
  });

  it("a target release is one Route, chosen from the OPEN milestones", async () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    const select = screen.getByRole("combobox", { name: "Target release" }) as HTMLSelectElement;
    expect(Array.from(select.options).map((o) => [o.value, o.textContent])).toEqual([
      ["", "Unscheduled"],
      ["Phase 6: ledgers", "Phase 6: ledgers"],
      ["Going public", "Going public"],
    ]);
    expect(select.value).toBe("");
    fireEvent.change(select, { target: { value: "Going public" } });
    expect(posted).toEqual([["140", "-Milestone", "Going public"]]);
    expect(await screen.findByText("Routed.")).toBeTruthy();
  });

  it("Skip lets the context line follow the issue into its milestone; Unscheduled writes nothing", () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    press("ArrowLeft");
    press("ArrowLeft");
    expect(shownNumber()).toBe("#142 Re-plumb the bridge");
    expect(screen.getByTestId("triage-context").textContent).toBe(
      "Phase 6: ledgers -- 3 open, 3 routed, 0 unrouted",
    );
    const select = screen.getByRole("combobox", { name: "Target release" }) as HTMLSelectElement;
    expect(select.value).toBe("Phase 6: ledgers");
    fireEvent.change(select, { target: { value: "" } });
    expect(posted).toEqual([]);
  });

  it("an issue in a milestone the open list lacks is shown in it, never as Unscheduled", () => {
    const data = responseFor("mixed");
    data.groups[1] = { ...data.groups[1], milestone: "Shipped long ago" };
    answer = { data };
    render(<TriagePage />);
    press("ArrowLeft");
    press("ArrowLeft");
    const select = screen.getByRole("combobox", { name: "Target release" }) as HTMLSelectElement;
    expect(select.value).toBe("Shipped long ago");
    expect(Array.from(select.options).map((o) => o.value)).toEqual([
      "",
      "Shipped long ago",
      "Phase 6: ledgers",
      "Going public",
    ]);
  });

  it("an issue already in deep water says so on its card", () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    expect(within(screen.getByRole("article")).queryByText("deep-water")).toBeNull();
    press("ArrowLeft");
    press("ArrowLeft");
    expect(shownNumber()).toBe("#142 Re-plumb the bridge");
    expect(within(screen.getByRole("article")).getByText("deep-water")).toBeTruthy();
  });

  it("Refresh asks past the agent's kept read, for the Space you are in", () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    fireEvent.click(screen.getByTitle("Read the issues again"));
    expect(refreshed).toEqual(["toolkit"]);
  });

  it("Refresh deals the deck from its own fresh read, not the read the page holds", async () => {
    answer = { data: responseFor("mixed") };
    const fresh = responseFor("no-viewer");
    let land: () => void = () => {};
    const landed = new Promise<void>((resolve) => {
      land = resolve;
    });
    refreshAnswer = () => landed.then(() => fresh);
    render(<TriagePage />);
    expect(shownNumber()).toBe("#140 Split the drawer");
    fireEvent.click(screen.getByTitle("Read the issues again"));
    // The held read is still the mixed one; the deck waits for the fresh read.
    expect(screen.queryByRole("article")).toBeNull();
    expect(screen.getByText("Reading the open issues...")).toBeTruthy();
    await act(async () => {
      land();
      await landed;
    });
    const [first] = triageQueue(fresh);
    const issue = fresh.groups.flatMap((g) => g.issues).find((i) => i.number === first)!;
    await waitFor(() => expect(shownNumber()).toBe(`#${first} ${issue.title}`));
    expect(screen.getByText(`${triageQueue(fresh).length} left`)).toBeTruthy();
  });

  it("a Refresh the agent does not answer gives back the deck there was, and says so", async () => {
    answer = { data: responseFor("mixed") };
    refreshAnswer = () => Promise.reject(new Error("away"));
    render(<TriagePage />);
    press("ArrowLeft");
    expect(shownNumber()).toBe("#141 Port the cast atoms");
    fireEvent.click(screen.getByTitle("Read the issues again"));
    expect(
      await screen.findByText("The agent did not answer. Nothing was read again."),
    ).toBeTruthy();
    expect(shownNumber()).toBe("#141 Port the cast atoms");
    expect(screen.getByText("9 left")).toBeTruthy();
  });

  it("after Refresh the focus goes to the card dealt, or back to Refresh when none is", async () => {
    answer = { data: responseFor("all-placed") };
    render(<TriagePage />);
    press("3");
    expect(await screen.findByText("The deck is empty.")).toBeTruthy();
    await waitFor(() =>
      expect(document.activeElement).toBe(screen.getByTitle("Read the issues again")),
    );
    fireEvent.click(screen.getByTitle("Read the issues again"));
    await waitFor(() => expect(document.activeElement?.tagName).toBe("ARTICLE"));
    refreshAnswer = () => Promise.resolve(responseFor("nothing-open"));
    fireEvent.click(screen.getByTitle("Read the issues again"));
    expect(await screen.findByText("Nothing is open to triage")).toBeTruthy();
    await waitFor(() =>
      expect(document.activeElement).toBe(screen.getByTitle("Read the issues again")),
    );
  });

  it("a Refresh that finds the tracker out of reach says so at once, and can read again", async () => {
    answer = { data: responseFor("mixed") };
    const away = responseFor("no-tracker");
    refreshAnswer = () => Promise.resolve(away);
    render(<TriagePage />);
    fireEvent.click(screen.getByTitle("Read the issues again"));
    // The held read is still the mixed one; the fresh answer is what the page says.
    expect(await screen.findByText("Triage reads a GitHub Space")).toBeTruthy();
    expect(screen.queryByRole("article")).toBeNull();
    refreshAnswer = () => Promise.resolve(responseFor("mixed"));
    fireEvent.click(screen.getByTitle("Read the issues again"));
    await waitFor(() => expect(shownNumber()).toBe("#140 Split the drawer"));
  });

  it("a Refresh not answered on an empty deck still says so", async () => {
    answer = { data: responseFor("all-placed") };
    render(<TriagePage />);
    press("3");
    expect(await screen.findByText("The deck is empty.")).toBeTruthy();
    refreshAnswer = () => Promise.reject(new Error("away"));
    fireEvent.click(screen.getByTitle("Read the issues again"));
    expect(
      await screen.findByText("The agent did not answer. Nothing was read again."),
    ).toBeTruthy();
    expect(screen.getByText("The deck is empty.")).toBeTruthy();
  });

  it("the last card handed off empties the deck, and no target is drawn", async () => {
    answer = { data: responseFor("all-placed") };
    render(<TriagePage />);
    const n = triageQueue(responseFor("all-placed")).length;
    for (let i = 0; i < n; i++) {
      press("3");
      await waitFor(() => expect(posted).toHaveLength(i + 1));
      if (i < n - 1) await waitFor(() => expect(document.activeElement?.tagName).toBe("ARTICLE"));
    }
    expect(await screen.findByText("The deck is empty.")).toBeTruthy();
    expect(screen.getByText("Every card in the deck is routed or closed.")).toBeTruthy();
    expect(screen.queryByTestId("triage-seats")).toBeNull();
    // No card to take the focus: it goes to Refresh, beside the empty deck.
    await waitFor(() =>
      expect(document.activeElement).toBe(screen.getByTitle("Read the issues again")),
    );
  });

  it("a Refresh cannot start during a write, and the card written is the one taken off", async () => {
    answer = { data: responseFor("mixed") };
    let release: () => void = () => {};
    holdRoute = new Promise<void>((resolve) => {
      release = resolve;
    });
    render(<TriagePage />);
    press("ArrowLeft");
    press("ArrowLeft");
    expect(shownNumber()).toBe("#142 Re-plumb the bridge");
    press("3");
    expect(posted).toEqual([["142", "-Seat", "vp-engineering.vp-engineering"]]);
    await waitFor(() =>
      expect((screen.getByTitle("Read the issues again") as HTMLButtonElement).disabled).toBe(true),
    );
    await act(async () => {
      release();
      await holdRoute;
    });
    await waitFor(() => expect(shownNumber()).toBe("#143 Ledger counts"));
    expect(screen.getByText("8 left")).toBeTruthy();
    // The skipped cards are still in the deck; only the written one (fixture issue 142) left it.
    holdRoute = null;
    for (let i = 0; i < 6; i++) press("ArrowLeft");
    expect(shownNumber()).toBe("#140 Split the drawer");
    press("ArrowLeft");
    expect(shownNumber()).toBe("#141 Port the cast atoms");
    press("ArrowLeft");
    expect(shownNumber()).toBe("#143 Ledger counts");
  });

  it("a held key repeats, and only the press counts", async () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    fireEvent.keyDown(document.body, { key: "ArrowLeft", repeat: true });
    expect(shownNumber()).toBe("#140 Split the drawer");
    fireEvent.keyDown(document.body, { key: "3", repeat: true });
    expect(posted).toEqual([]);
    press("3");
    await waitFor(() => expect(shownNumber()).toBe("#141 Port the cast atoms"));
    fireEvent.keyDown(document.body, { key: "3", repeat: true });
    expect(posted).toHaveLength(1);
  });

  it("while the org chart is read, the seats are a spinner and their keys are off; then they are numbered", () => {
    orgAnswer = { isLoading: true };
    answer = { data: responseFor("mixed") };
    const { rerender } = render(<TriagePage />);
    expect(screen.getByTestId("triage-org-reading")).toBeTruthy();
    // The spinner says what it waits for in words, not only to a screen reader.
    expect(screen.getByText("Reading the org chart\u2026")).toBeTruthy();
    expect(screen.queryByTestId("triage-seats")).toBeNull();
    press("1");
    press("6");
    expect(posted).toEqual([]);
    expect(screen.queryByTestId("triage-pool-question")).toBeNull();
    // Skip and Close still work.
    press("ArrowLeft");
    expect(shownNumber()).toBe("#141 Port the cast atoms");
    orgAnswer = { data: orgOf(POSITIONS) };
    rerender(<TriagePage />);
    expect(screen.queryByTestId("triage-org-reading")).toBeNull();
    press("3");
    expect(posted).toEqual([["141", "-Seat", "vp-engineering.vp-engineering"]]);
  });

  it("a chart that reads but has no seated position says so, and the pool takes key 1", () => {
    orgAnswer = { data: orgOf([position("builder", "Builder", null, 0, [])]) };
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    expect(screen.getByTestId("triage-org-no-seats").textContent).toBe(
      "The org chart in use has no seats to route to.",
    );
    expect(within(screen.getByTestId("triage-org-no-seats")).queryByRole("alert")).toBeNull();
    expect(screen.queryByTestId("triage-no-org")).toBeNull();
    press("1");
    expect(screen.getByRole("group", { name: "Build with" })).toBeTruthy();
  });

  it("nothing open says so, with no questions", () => {
    answer = { data: responseFor("nothing-open") };
    render(<TriagePage />);
    expect(screen.getByText("Nothing is open to triage")).toBeTruthy();
    expect(screen.queryByTestId("triage-issue")).toBeNull();
  });

  it("no tracker shows the reason, and asks nothing", () => {
    answer = { data: responseFor("no-tracker") };
    render(<TriagePage />);
    expect(
      screen.getByText("gh did not answer for johnfrog76/toolkit: TimeoutExpired"),
    ).toBeTruthy();
    expect(screen.queryByTestId("triage-issue")).toBeNull();
  });

  it("the agent away is an error, never an empty triage", () => {
    answer = { error: { status: "FETCH_ERROR" } };
    render(<TriagePage />);
    expect(screen.getByText("Could not read the open issues")).toBeTruthy();
  });
});
