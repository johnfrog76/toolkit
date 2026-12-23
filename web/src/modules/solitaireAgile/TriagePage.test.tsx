import fs from "node:fs";
import path from "node:path";
import { fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import {
  TriagePage,
  groupLine,
  keysLine,
  savedLine,
  sentOnLine,
  topToBack,
  triageQueue,
  whoLabel,
  withoutTop,
} from "./TriagePage";
import { openedLine, stackEdges } from "./TriageCard";
import { act } from "react";
import {
  CLOSE_REASON,
  ISSUE_DRAG_TYPE,
  LANDED_GRACE_MS,
  backSecond,
  movedGroup,
  statedSentence,
} from "./TriagePage";
import { ShellNotices, clearShellNotices } from "../../shell/notices";
import {
  POOL_LINE,
  WHY_PERSON,
  initialsOf,
  WHY_VACANT,
  seatHint,
  seatTargets,
  targetKey,
  whyNoSpaceSeat,
} from "./triageSeats";
import type { OrgPosition, OrgResponse, OrgSeat, TriageResponse } from "./api.solitaireAgile";
import { markSeen, routedSinceSeen } from "../ado/triageReturn";
import { orgResponse } from "./orgFixture";
import { HOLD_MS } from "../../shared/useHeldSends";

// The Triage page: one open issue at a time, drawn as an index card on the stack
// still to come, the unmilestoned group first, its group line in the header, the
// severity stamps and the target release on the card, the seats, Skip and Close
// around it, and every answer ONE POST /api/cmd/Route (or CloseItem) with the argv
// the bridge builders make -- a seat's, the pool's and Close's held five seconds
// first, with Undo, and the card draggable onto any of them.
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
/** Whether each Route asked for keepalive, in the order they were sent. */
const postedKeepalive: boolean[] = [];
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
    ({ params, keepalive }: { params: string[]; keepalive?: boolean }) => {
      posted.push(params);
      postedKeepalive.push(keepalive === true);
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
        { title: "going public", state: "open" },
        { title: "Going public", state: "open" },
        { title: "alpha", state: "open" },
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
    promptDescription: null,
    defaultModelName: null,
  };
}
/** The pool's defaultModel line: the hint a drag over it shows. */
const POOL_HINT = "sonnet for crew cards, opus across halves";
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
  { ...position("builder", "Builder", "team-lead", 3, []), defaultModel: POOL_HINT },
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
  postedKeepalive.length = 0;
  closed.length = 0;
  dialogOpens.length = 0;
  holdRoute = null;
  routeResult = { status: "success", output: "Routed.", error: null };
  closeResult = { status: "success", output: "Closed.", error: null };
  markSeen();
});
afterEach(() => {
  jest.useRealTimers();
});

/** Let the hold run out, so what is held is sent, and let its answer land. */
async function holdEnds() {
  await act(async () => {
    jest.advanceTimersByTime(HOLD_MS);
  });
  await act(async () => {
    await Promise.resolve();
  });
}

/** The header's held line, as the eye reads it. */
const heldLine = () => screen.queryByTestId("hold-line-pill")?.textContent ?? "";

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
  it("a refusal's sentence is the verb's own, without its leading Error:", () => {
    const r = (error: string | null, output: string) => ({
      command: "Route",
      status: "error",
      exit_code: 2,
      duration: 0,
      error,
      output,
    });
    expect(statedSentence(r("Error: the label sev2 is not on the repository.", ""), "x")).toBe(
      "the label sev2 is not on the repository.",
    );
    expect(statedSentence(r(null, "error:  no such issue"), "x")).toBe("no such issue");
    expect(statedSentence(r("An Error: inside stays.", ""), "x")).toBe("An Error: inside stays.");
  });
  it("the queue is the read's order: the group with no milestone first", () => {
    expect(triageQueue(responseFor("mixed"))).toEqual([
      140, 141, 142, 143, 144, 146, 148, 145, 147,
    ]);
  });

  it("the header's group line names the milestone, or says there is none, then its counts", () => {
    const [none, phase] = responseFor("mixed").groups;
    expect(groupLine(none)).toBe("No milestone · 0 unrouted, 2 routed");
    expect(groupLine(phase)).toBe("Phase 6: ledgers · 0 unrouted, 3 routed");
  });

  it("the line under the card names the drag and every key", () => {
    expect(keysLine(6, "⌘Z")).toBe(
      "Drag the card to a seat, or press 1–6 · ← skip · ↓ close · ⌘Z undo",
    );
    expect(keysLine(1, "Ctrl+Z")).toBe(
      "Drag the card to a seat, or press 1 · ← skip · ↓ close · Ctrl+Z undo",
    );
    expect(keysLine(0, "Ctrl+Z")).toBe("Drag the card to a seat · ← skip · ↓ close · Ctrl+Z undo");
    expect(keysLine(6, "⌘Z", true)).toBe(
      "Drag the card to a seat, or press 1–6 · ← next · ↓ close · ⌘Z undo",
    );
    expect(savedLine({ severity: "sev2" })).toBe("sev2 saved.");
    expect(savedLine({ milestone: "Small fixes" })).toBe("Small fixes saved.");
    expect(sentOnLine(377, undefined)).toBe("#377 skipped.");
    expect(sentOnLine(377, {})).toBe("#377 skipped.");
    expect(sentOnLine(377, { severity: "sev2" })).toBe("#377 sorted: sev2 ✓");
    expect(sentOnLine(377, { milestone: "Small fixes" })).toBe("#377 sorted: Small fixes ✓");
    expect(sentOnLine(377, { severity: "sev2", milestone: "Small fixes" })).toBe(
      "#377 sorted: sev2 · Small fixes ✓",
    );
  });

  it("a card put back second sits under the card in front, or alone on an empty deck", () => {
    expect(backSecond([141, 142], 140)).toEqual([141, 140, 142]);
    expect(backSecond([141, 140, 142], 140)).toEqual([141, 140, 142]);
    expect(backSecond([], 140)).toEqual([140]);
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
    expect(whoLabel(phase.issues[2])).toBe("size: Sonnet");
    expect(whoLabel({ ...phase.issues[2], who: undefined })).toBe("size: Sonnet");
    expect(whoLabel({ ...phase.issues[1], who: undefined })).toBe("nobody");
    const [noViewer] = responseFor("no-viewer").groups;
    expect(noViewer.issues.map(whoLabel)).toEqual(["@johnfrog76", "size: Fable", "nobody"]);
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

  it("a seat's hint is its role's description, else its defaultModel line, else none", () => {
    const lead = position("lead", "Team lead", "owner", 1, [
      seat("lead", { model: "opus", modelName: "Opus 5.5" }),
    ]);
    const described = { ...lead, promptDescription: "  Lead one Space.  ", defaultModel: "opus" };
    expect(seatHint(described, "Opus 5.5")).toBe("Lead one Space.");
    const runner = { ...lead, defaultModel: "runs the full test suites before a merge" };
    expect(seatHint(runner, "Opus 5.5")).toBe("runs the full test suites before a merge");
    expect(seatHint(lead, "Opus 5.5")).toBe("");
    expect(seatHint({ ...lead, promptDescription: " ", defaultModel: " " }, "Opus 5.5")).toBe("");
    // The targets carry it, the pool by the same rule.
    const targets = seatTargets([described, runner, lead], "toolkit");
    expect(targets.map((t) => t.hint)).toEqual([
      "Lead one Space.",
      "runs the full test suites before a merge",
      "",
      "",
    ]);
  });

  it("a defaultModel line that reads as the seat's second line is not said again", () => {
    const vp = position("vp", "VP", "owner", 1, [seat("vp", { model: "opus" })]);
    // By the line itself, case and spaces aside, with or without the Space after it.
    expect(seatHint({ ...vp, defaultModel: "opus" }, "Opus")).toBe("");
    expect(seatHint({ ...vp, defaultModel: " Opus " }, "opus · toolkit")).toBe("");
    // By its model's name.
    expect(
      seatHint({ ...vp, defaultModel: "opus", defaultModelName: "Opus 5.5" }, "Opus 5.5 · toolkit"),
    ).toBe("");
    // A line that says something else is said.
    expect(seatHint({ ...vp, defaultModel: "opus" }, "Fable 5.2")).toBe("opus");
    // The pool keeps its line, which does not read as its second line.
    const targets = seatTargets(POSITIONS, "toolkit");
    expect(targets[targets.length - 1].hint).toBe(POOL_HINT);
    expect(seatHint({ ...vp, defaultModel: POOL_LINE }, POOL_LINE)).toBe("");
    // A line the second line holds as a whole word, by the line or its model's name.
    expect(seatHint({ ...vp, defaultModel: "sonnet" }, POOL_LINE)).toBe("");
    expect(seatHint({ ...vp, defaultModel: "Sonnet " }, POOL_LINE)).toBe("");
    expect(
      seatHint(
        { ...vp, defaultModel: "claude-x", defaultModelName: "Opus 5.5" },
        "Opus 5.5 · toolkit",
      ),
    ).toBe("");
    // Part of a word is not the word; a preset's sentence is said.
    expect(seatHint({ ...vp, defaultModel: "son" }, POOL_LINE)).toBe("son");
    expect(seatHint({ ...vp, defaultModel: "one per card, briefed by the lead" }, POOL_LINE)).toBe(
      "one per card, briefed by the lead",
    );
  });

  it("the shared org table's role descriptions are the seats' hints", () => {
    // Tests/fixtures/org/table.json states each prompt's description the route serves.
    const targets = seatTargets(orgResponse("role-descriptions").tree.positions, "");
    expect(targets.map((t) => [t.id, t.hint])).toEqual([
      ["owner", ""],
      [
        "lead",
        "Lead one Space: brief a builder for each card, read every diff, and hand the seat that merges one ready pull request at a time.",
      ],
      ["pm", ""],
      ["tester", "runs the full test suites before a merge"],
      // The pool's defaultModel line is already said by its second line.
      ["builder", ""],
    ]);
  });

  it("a position with no seat in the Space still says its role", () => {
    const lead = POSITIONS.find((p) => p.id === "team-lead")!;
    const described = { ...lead, promptDescription: "Lead one Space." };
    const none = seatTargets([described], "widgets").find((t) => t.id === "team-lead");
    expect(none).toMatchObject({ address: "", hint: "Lead one Space." });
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
    expect(screen.getByRole("heading", { level: 1 }).textContent).toBe("Triage — toolkit");
    expect(shownNumber()).toBe("#140 Split the drawer");
    expect(screen.getByRole("link", { name: "Open on GitHub" }).getAttribute("href")).toBe(
      "https://github.com/johnfrog76/toolkit/issues/140",
    );
    // The card's group is in the header, muted, beside the title; no line above the card.
    expect(screen.getByTestId("triage-group").textContent).toBe(
      "No milestone · 0 unrouted, 2 routed",
    );
    expect(screen.queryByTestId("triage-context")).toBeNull();
    expect(screen.getByTestId("triage-keys").textContent).toMatch(
      /^Drag the card to a seat, or press 1–6 · ← skip · ↓ close · (⌘Z|Ctrl\+Z) undo$/,
    );
    // No count in the header: the group line's counts are the deck's.
    expect(screen.queryByText(/ left$/)).toBeNull();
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

  it("the model chips, Assign Fable and the old Next are gone: an unsorted card has no Next", () => {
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
    // The initials and the key caps are decoration: the button's name is its text, the key
    // its shortcut. The owner's seat draws the person's letters; every other, its title's.
    expect(seats.map((b) => [b.textContent, b.getAttribute("aria-keyshortcuts")])).toEqual([
      ["JOOwner, John1", "1"],
      ["VPVP of product, Fable 5.22", "2"],
      ["VEVP of engineering, Opus 5.53", "3"],
      ["DLDesign lead, Vacant4", "4"],
      ["TLTeam lead, Opus 5.5 · toolkit5", "5"],
      ["BPBuilder pool, Sonnet by default6", "6"],
    ]);
    expect(
      seats.map((b) => within(b).getByTestId("triage-initials").getAttribute("aria-hidden")),
    ).toEqual(["true", "true", "true", "true", "true", "true"]);
    expect(seatButton("Design lead, Vacant")).toBe(seats[3]);
  });

  it("a seat routes the top card by its address, from a click and from its key, once its hold ends", async () => {
    jest.useFakeTimers();
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    fireEvent.click(seatButton("VP of engineering, Opus 5.5"));
    // Held: the next card is up at once, and nothing has gone yet.
    expect(shownNumber()).toBe("#141 Port the cast atoms");
    expect(posted).toEqual([]);
    // Its severity and release are said when set; this card's release is none.
    expect(heldLine()).toBe("#140 → VP of engineering · sev2 · sends in 5s");
    // The next card has the focus, so its name is read and the keys answer at once.
    await waitFor(() => expect(document.activeElement).toBe(screen.getByRole("article")));
    await holdEnds();
    expect(posted).toEqual([["140", "-Seat", "vp-engineering.vp-engineering"]]);
    // Sent: the pill goes, and Undo cannot take it back.
    expect(heldLine()).toBe("");
    press("1");
    expect(shownNumber()).toBe("#142 Re-plumb the bridge");
    press("2");
    expect(shownNumber()).toBe("#143 Ledger counts");
    await holdEnds();
    expect(posted.slice(1)).toEqual([
      ["141", "-Seat", "owner.owner"],
      ["142", "-Seat", "vp-product.vp-product"],
    ]);
  });

  it("the team lead's key routes to the active Space's seat", async () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    expect(seatButton("Team lead, Opus 5.5 · toolkit")).toBeTruthy();
    jest.useFakeTimers();
    press("5");
    expect(shownNumber()).toBe("#141 Port the cast atoms");
    await holdEnds();
    expect(posted).toEqual([["140", "-Seat", "team-lead.toolkit"]]);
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
    expect(pool.textContent).toBe("BPBuilder pool, Sonnet by default");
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
    jest.useFakeTimers();
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    const choose = (name: string, next: string) => {
      fireEvent.click(seatButton("Builder pool, Sonnet by default"));
      fireEvent.click(screen.getByRole("button", { name }));
      expect(shownNumber()).toBe(next);
    };
    choose("Sonnet", "#141 Port the cast atoms");
    choose("Opus", "#142 Re-plumb the bridge");
    choose("Fable · deep water", "#143 Ledger counts");
    // One line, the newest, and how many more are held.
    expect(heldLine()).toBe(
      "#142 → Builder pool, Fable, deep water · sev1 · Phase 6: ledgers · sends in 5s · 2 more held",
    );
    expect(posted).toEqual([]);
    await holdEnds();
    expect(posted).toEqual([
      ["140", "-Size", "sonnet"],
      ["141", "-Size", "opus"],
      ["142", "-Size", "fable", "-DeepWater"],
    ]);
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
    jest.useFakeTimers();
    fireEvent.click(duplicate);
    expect(shownNumber()).toBe("#141 Port the cast atoms");
    expect(heldLine()).toContain("#140 → Close as a duplicate · sends in 5s");
    expect(closed).toEqual([]);
    await holdEnds();
    expect(closed).toEqual([
      ["140", "-Comment", "Closed in triage as a duplicate.", "-Reason", CLOSE_REASON],
    ]);
    expect(CLOSE_REASON).toBe("NotPlanned");
    press("ArrowDown");
    fireEvent.click(screen.getByRole("button", { name: "Won't do" }));
    expect(shownNumber()).toBe("#142 Re-plumb the bridge");
    await holdEnds();
    expect(closed[1]).toEqual([
      "141",
      "-Comment",
      "Closed in triage: not planned.",
      "-Reason",
      "NotPlanned",
    ]);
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

  it("while a stamp is sending every target is disabled, its key cap kept, and the keys are off", async () => {
    answer = { data: responseFor("mixed") };
    let release: () => void = () => {};
    holdRoute = new Promise<void>((resolve) => {
      release = resolve;
    });
    render(<TriagePage />);
    fireEvent.click(screen.getByRole("button", { name: "sev1" }));
    await waitFor(() =>
      expect((seatButton("Owner, John") as HTMLButtonElement).disabled).toBe(true),
    );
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
    expect(shownNumber()).toBe("#140 Split the drawer");
    await act(async () => {
      release();
      await holdRoute;
    });
    await waitFor(() =>
      expect((seatButton("Owner, John") as HTMLButtonElement).disabled).toBe(false),
    );
  });

  it("Undo inside the hold puts the card back on top and sends nothing", async () => {
    jest.useFakeTimers();
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    // Undo is always drawn, disabled while nothing is held.
    expect(screen.getByRole("button", { name: "Undo" }).getAttribute("aria-disabled")).toBe("true");
    fireEvent.click(seatButton("VP of engineering, Opus 5.5"));
    expect(shownNumber()).toBe("#141 Port the cast atoms");
    // The hold is heard once, as it starts.
    expect(screen.getByTestId("hold-line").querySelector('[role="status"]')?.textContent).toMatch(
      /^#140 to VP of engineering, sends in 5 seconds\. Undo with (Command|Ctrl) Z\./,
    );
    await act(async () => {
      jest.advanceTimersByTime(HOLD_MS - 1000);
    });
    expect(heldLine()).toContain("sends in 1s");
    fireEvent.click(screen.getByRole("button", { name: "Undo" }));
    expect(shownNumber()).toBe("#140 Split the drawer");
    await waitFor(() => expect(document.activeElement).toBe(screen.getByRole("article")));
    expect(
      screen.getByTestId("hold-line").querySelector('[role="status"]')?.textContent?.trim(),
    ).toBe("Undone. #140 is back on top.");
    await holdEnds();
    await holdEnds();
    expect(posted).toEqual([]);
    // Nothing held: Undo stays, disabled but focusable, and says why.
    const undo = screen.getByRole("button", { name: "Undo" });
    expect(undo.getAttribute("aria-disabled")).toBe("true");
  });

  it("Undo takes the newest held card first, from the button and from Cmd or Ctrl+Z", async () => {
    jest.useFakeTimers();
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    press("3");
    press("2");
    press("1");
    expect(shownNumber()).toBe("#143 Ledger counts");
    fireEvent.keyDown(document.body, { key: "z", metaKey: true });
    expect(shownNumber()).toBe("#142 Re-plumb the bridge");
    expect(heldLine()).toContain("#141 → VP of product · sev3 · sends in");
    expect(heldLine()).toContain("1 more held");
    fireEvent.keyDown(document.body, { key: "z", ctrlKey: true });
    expect(shownNumber()).toBe("#141 Port the cast atoms");
    await holdEnds();
    // The oldest was never taken back, so it alone is sent.
    expect(posted).toEqual([["140", "-Seat", "vp-engineering.vp-engineering"]]);
    // Sent, Undo cannot take it back, and its tooltip says where it went.
    const undo = screen.getByRole("button", { name: "Undo" });
    expect(undo.getAttribute("aria-disabled")).toBe("true");
    fireEvent.keyDown(document.body, { key: "z", metaKey: true });
    expect(shownNumber()).toBe("#141 Port the cast atoms");
  });

  it("Cmd+Z in a field is the field's own undo", () => {
    jest.useFakeTimers();
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    press("3");
    const select = screen.getByRole("combobox", { name: "Target release" });
    fireEvent.keyDown(select, { key: "z", metaKey: true });
    expect(shownNumber()).toBe("#141 Port the cast atoms");
  });

  it("leaving the page sends what is held", async () => {
    jest.useFakeTimers();
    answer = { data: responseFor("mixed") };
    const { unmount } = render(<TriagePage />);
    press("3");
    press("ArrowDown");
    fireEvent.click(screen.getByRole("button", { name: "Duplicate" }));
    expect(posted).toEqual([]);
    unmount();
    expect(posted).toEqual([["140", "-Seat", "vp-engineering.vp-engineering"]]);
    expect(closed).toHaveLength(1);
  });

  it("a refused send puts the card back on top, its reason under it", async () => {
    jest.useFakeTimers();
    answer = { data: responseFor("mixed") };
    routeResult = {
      status: "error",
      output: "",
      error: "The seat team-lead.toolkit sits 'opus-9', which Config/models.json does not know.",
    };
    render(<TriagePage />);
    fireEvent.click(seatButton("Team lead, Opus 5.5 · toolkit"));
    expect(shownNumber()).toBe("#141 Port the cast atoms");
    await holdEnds();
    // Said on the header's line, in the error tone, once to a screen reader; not under the card.
    const line = screen.getByTestId("hold-line-refused");
    expect(line.textContent).toBe(
      "#140 not sent: The seat team-lead.toolkit sits 'opus-9', which Config/models.json does not know.",
    );
    expect(
      screen.getByTestId("hold-line").querySelector('[role="status"]')?.textContent?.trim(),
    ).toBe(line.textContent);
    expect(screen.queryByRole("alert")).toBeNull();
    expect(shownNumber()).toBe("#140 Split the drawer");
    await waitFor(() => expect(document.activeElement).toBe(screen.getByRole("article")));
    // Dismiss clears the line.
    fireEvent.click(
      within(screen.getByTestId("hold-line")).getByRole("button", { name: "Dismiss" }),
    );
    expect(screen.queryByTestId("hold-line-refused")).toBeNull();
  });

  it("a refusal while the person is busy comes back second and leaves the focus alone", async () => {
    jest.useFakeTimers();
    answer = { data: responseFor("mixed") };
    routeResult = { status: "error", output: "", error: "No such seat." };
    render(<TriagePage />);
    press("3");
    expect(shownNumber()).toBe("#141 Port the cast atoms");
    // The pool's question is open on the second card when the first one's refusal lands.
    press("6");
    const sonnet = screen.getByRole("button", { name: "Sonnet" });
    await waitFor(() => expect(document.activeElement).toBe(sonnet));
    await holdEnds();
    expect(screen.getByTestId("hold-line-refused").textContent).toBe(
      "#140 not sent: No such seat.",
    );
    expect(shownNumber()).toBe("#141 Port the cast atoms");
    expect(document.activeElement).toBe(sonnet);
    // The refused card is under the card in front: Skip brings it up.
    fireEvent.click(screen.getByRole("button", { name: "Cancel" }));
    press("ArrowLeft");
    expect(shownNumber()).toBe("#140 Split the drawer");
  });

  it("a refusal while a field has the focus comes back second, the field keeps the focus", async () => {
    jest.useFakeTimers();
    answer = { data: responseFor("mixed") };
    routeResult = { status: "error", output: "", error: "No such seat." };
    render(<TriagePage />);
    press("3");
    const select = screen.getByRole("combobox", { name: "Target release" });
    act(() => select.focus());
    await holdEnds();
    expect(shownNumber()).toBe("#141 Port the cast atoms");
    expect(document.activeElement).toBe(select);
  });

  it("a key pressed as a refused card lands acts on the card the person saw", async () => {
    jest.useFakeTimers();
    answer = { data: responseFor("mixed") };
    routeResult = { status: "error", output: "", error: "No such seat." };
    render(<TriagePage />);
    press("3");
    expect(shownNumber()).toBe("#141 Port the cast atoms");
    await holdEnds();
    // The refused card is back on top; a key already on its way means the card that was in front.
    expect(shownNumber()).toBe("#140 Split the drawer");
    routeResult = { status: "success", output: "Routed.", error: null };
    press("2");
    expect(heldLine()).toContain("#141 → VP of product");
    expect(shownNumber()).toBe("#140 Split the drawer");
    // Past the moment, a key means the card in front again.
    await act(async () => {
      jest.advanceTimersByTime(LANDED_GRACE_MS + 1);
    });
    press("1");
    expect(heldLine()).toContain("#140 → Owner");
  });

  it("a refusal after the page was left is said by the shell", async () => {
    jest.useFakeTimers();
    clearShellNotices();
    answer = { data: responseFor("mixed") };
    routeResult = { status: "error", output: "", error: "No such seat." };
    const { unmount } = render(<TriagePage />);
    press("3");
    unmount();
    await act(async () => {
      await Promise.resolve();
    });
    render(<ShellNotices />);
    expect(await screen.findByText("#140 not sent: No such seat.")).toBeTruthy();
    fireEvent.click(screen.getByRole("button", { name: "Dismiss" }));
    expect(screen.queryByTestId("shell-notices")).toBeNull();
  });

  it("an undo a moment too late says the card has gone", async () => {
    jest.useFakeTimers();
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    press("3");
    await holdEnds();
    fireEvent.keyDown(document.body, { key: "z", ctrlKey: true });
    expect(
      screen.getByTestId("hold-line").querySelector('[role="status"]')?.textContent?.trim(),
    ).toBe("Too late: #140 has gone to GitHub.");
    expect(shownNumber()).toBe("#141 Port the cast atoms");
  });

  it("Dismiss on a refusal hands the focus to the card when Undo has nothing to take", async () => {
    jest.useFakeTimers();
    answer = { data: responseFor("mixed") };
    routeResult = { status: "error", output: "", error: "No such seat." };
    render(<TriagePage />);
    press("3");
    await holdEnds();
    const undo = screen.getByRole("button", { name: "Undo" });
    act(() => undo.focus());
    fireEvent.click(
      within(screen.getByTestId("hold-line")).getByRole("button", { name: "Dismiss" }),
    );
    await waitFor(() => expect(document.activeElement).toBe(screen.getByRole("article")));
  });

  it("closing the tab sends the held Route with keepalive", () => {
    jest.useFakeTimers();
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    press("3");
    act(() => {
      window.dispatchEvent(new Event("pagehide"));
    });
    expect(posted).toEqual([["140", "-Seat", "vp-engineering.vp-engineering"]]);
    expect(postedKeepalive).toEqual([true]);
  });

  it("the card drags onto a seat, and the drop is held like a press", async () => {
    jest.useFakeTimers();
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    const card = screen.getByRole("article");
    expect(card.getAttribute("draggable")).toBe("true");
    const data = new Map<string, string>();
    const dataTransfer = {
      types: [] as string[],
      setData: (t: string, v: string) => {
        data.set(t, v);
        dataTransfer.types.push(t);
      },
      getData: (t: string) => data.get(t) ?? "",
      effectAllowed: "",
      dropEffect: "",
    };
    fireEvent.pointerDown(card);
    fireEvent.dragStart(card, { dataTransfer });
    expect(data.get(ISSUE_DRAG_TYPE)).toBe("140");
    expect(card.hasAttribute("data-lifted")).toBe(true);
    // Every zone that can take it lights up; a vacant seat does not.
    expect(screen.getByRole("button", { name: "Skip" }).hasAttribute("data-lit")).toBe(true);
    expect(screen.getByRole("button", { name: "Close" }).hasAttribute("data-lit")).toBe(true);
    expect(seatButton("Owner, John").hasAttribute("data-lit")).toBe(true);
    expect(seatButton("Design lead, Vacant").hasAttribute("data-lit")).toBe(false);
    const pool = seatButton("Builder pool, Sonnet by default");
    fireEvent.dragEnter(pool, { dataTransfer });
    fireEvent.dragOver(pool, { dataTransfer });
    expect(pool.hasAttribute("data-over")).toBe(true);
    // Over a seat with a hint, the hint is a third line; the second stays.
    expect(within(pool).getByTestId("triage-target-hint").textContent).toBe(POOL_HINT);
    expect(within(pool).getByText("Sonnet by default")).toBeTruthy();
    // A vacant seat refuses the drop.
    const vacant = seatButton("Design lead, Vacant");
    fireEvent.dragEnter(vacant, { dataTransfer });
    expect(vacant.hasAttribute("data-over")).toBe(false);
    const vp = seatButton("VP of engineering, Opus 5.5");
    fireEvent.dragLeave(pool, { dataTransfer });
    fireEvent.dragEnter(vp, { dataTransfer });
    fireEvent.drop(vp, { dataTransfer });
    expect(shownNumber()).toBe("#141 Port the cast atoms");
    // The drop ends the drag: nothing is lit or lifted.
    expect(screen.getByRole("article").hasAttribute("data-lifted")).toBe(false);
    expect(screen.getByRole("button", { name: "Skip" }).hasAttribute("data-lit")).toBe(false);
    expect(posted).toEqual([]);
    await holdEnds();
    expect(posted).toEqual([["140", "-Seat", "vp-engineering.vp-engineering"]]);
  });

  it("a worker size reads as a size on the card, not as who has it", () => {
    const data = responseFor("mixed");
    const first = data.groups[0].issues[0];
    data.groups[0].issues[0] = {
      ...first,
      who: "opus",
      size: "opus",
      worker: "Opus",
      assignee: "",
    };
    answer = { data };
    render(<TriagePage />);
    expect(screen.getByTestId("triage-who").textContent).toBe("size: Opus");
  });

  it("the card names who has it only when someone does: nobody is not drawn", () => {
    const data = responseFor("mixed");
    const first = data.groups[0].issues[0];
    data.groups[0].issues[0] = { ...first, who: "", size: "", worker: "", assignee: "" };
    answer = { data };
    render(<TriagePage />);
    expect(screen.queryByTestId("triage-who")).toBeNull();
    expect(screen.getByTestId("triage-grip")).toBeTruthy();
  });

  it("a drag that starts on a stamp is not a drag of the card", () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    const stamp = screen.getByRole("button", { name: "sev1" });
    fireEvent.pointerDown(stamp);
    const event = fireEvent.dragStart(screen.getByRole("article"), {
      dataTransfer: { setData: jest.fn(), types: [] },
    });
    expect(event).toBe(false);
    expect(screen.getByRole("article").hasAttribute("data-lifted")).toBe(false);
  });

  it("a seat draws its role's description under the card, and says it at rest", () => {
    jest.useFakeTimers();
    const description =
      "Own delivery across the org: the team leads report to you, and you decide who works on what.";
    orgAnswer = {
      data: orgOf(
        POSITIONS.map((p) =>
          p.id === "vp-engineering" ? { ...p, promptDescription: description } : p,
        ),
      ),
    };
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    const vp = seatButton("VP of engineering, Opus 5.5");
    // At rest: the whole text is the button's description, and nothing is drawn.
    expect(vp.getAttribute("aria-description")).toBe(description);
    expect(within(vp).queryByTestId("triage-target-hint")).toBeNull();
    // A seat with no role and no line says nothing.
    expect(seatButton("Owner, John").hasAttribute("aria-description")).toBe(false);
    const dataTransfer = {
      types: [] as string[],
      setData: (t: string) => dataTransfer.types.push(t),
      getData: () => "",
      effectAllowed: "",
      dropEffect: "",
    };
    const card = screen.getByRole("article");
    fireEvent.pointerDown(card);
    fireEvent.dragStart(card, { dataTransfer });
    fireEvent.dragEnter(vp, { dataTransfer });
    fireEvent.dragOver(vp, { dataTransfer });
    // Over it: the third line, the second kept, read once (the description says it).
    const hint = within(vp).getByTestId("triage-target-hint");
    expect(hint.textContent).toBe(description);
    expect(hint.getAttribute("aria-hidden")).toBe("true");
    expect(within(vp).getByText("Opus 5.5")).toBeTruthy();
  });

  /** The button's accessible description: the text of every node aria-describedby names. */
  const describedText = (button: HTMLElement) =>
    (button.getAttribute("aria-describedby") ?? "")
      .split(" ")
      .map((id) => document.getElementById(id)?.textContent ?? "")
      .join(" ");

  it("a vacant seat says why it cannot take a card, then its role's hint, and draws no hint", () => {
    const role = "Own the look and the feel: mock a change before it is built.";
    orgAnswer = {
      data: orgOf(
        POSITIONS.map((p) => (p.id === "design-lead" ? { ...p, promptDescription: role } : p)),
      ),
    };
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    const vacant = seatButton("Design lead, Vacant");
    expect(describedText(vacant)).toBe(`${WHY_VACANT} ${role}`);
    // The description is the two sentences, nothing else outranking them.
    expect(vacant.hasAttribute("aria-description")).toBe(false);
    expect(within(vacant).queryByTestId("triage-target-hint")).toBeNull();
  });

  it("a position with no seat in the Space says why, then its role's hint", () => {
    const role = "Lead one Space: brief a builder for each card.";
    orgAnswer = {
      data: orgOf(
        POSITIONS.map((p) =>
          p.id === "team-lead"
            ? {
                ...p,
                promptDescription: role,
                // Two seats, neither in the active Space.
                seats: [
                  seat("alpha", { model: "opus", modelName: "Opus 5.5", space: "alpha" }),
                  seat("beta", { model: "opus", modelName: "Opus 5.5", space: "beta" }),
                ],
              }
            : p,
        ),
      ),
    };
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    const none = seatButton("Team lead, No seat in toolkit");
    expect(describedText(none)).toBe(`${whyNoSpaceSeat("toolkit")} ${role}`);
    expect(within(none).queryByTestId("triage-target-hint")).toBeNull();
  });

  it("a refused seat with no hint says only why", () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    expect(describedText(seatButton("Design lead, Vacant"))).toBe(WHY_VACANT);
  });

  it("the pool says its hint to a keyboard, at rest", () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    expect(seatButton("Builder pool, Sonnet by default").getAttribute("aria-description")).toBe(
      POOL_HINT,
    );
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
    expect(shownNumber()).toBe("#141 Port the cast atoms");
  });

  it("a 409 from the org read is a failed read too, not no chart", () => {
    orgAnswer = { error: { status: 409, data: { detail: { kind: "invalid", message: "x" } } } };
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    expect(screen.getByTestId("triage-org-unread")).toBeTruthy();
    expect(screen.queryByTestId("triage-no-org")).toBeNull();
  });

  it("Skip and Close say what they do and their key in words, named by their word alone", () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    const skip = screen.getByRole("button", { name: "Skip" });
    expect(skip.getAttribute("data-testid")).toBe("triage-skip");
    expect(skip.textContent).toBe("SkipBack of the deck. Nothing changes on GitHub.or press ←");
    expect(skip.getAttribute("aria-description")).toBe(
      "Back of the deck. Nothing changes on GitHub.",
    );
    expect(skip.getAttribute("aria-keyshortcuts")).toBe("ArrowLeft");
    const close = screen.getByRole("button", { name: "Close" });
    expect(close.textContent).toBe("Closea duplicate, or won't do · or press ↓");
    expect(close.getAttribute("aria-keyshortcuts")).toBe("ArrowDown");
    // No InfoTip and no key cap on either.
    expect(screen.queryByRole("img", { name: /^About / })).toBeNull();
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
    // The page says what was saved, not the verb's line, which is about routing.
    expect(await screen.findByText("sev1 saved.")).toBeTruthy();
    expect(screen.queryByText("Routed.")).toBeNull();
    expect(shownNumber()).toBe("#140 Split the drawer");
  });

  it("a written answer is noted for the Backlog list's line back from Triage; a refusal is not", async () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    fireEvent.click(screen.getByRole("button", { name: "sev1" }));
    await screen.findByText("sev1 saved.");
    expect(routedSinceSeen()).toEqual([140]);
    // The same issue answered again counts once.
    // The second answer's outcome is drawn after it is noted; wait on that, not the post.
    fireEvent.click(screen.getByRole("button", { name: "sev2" }));
    await screen.findByText("sev2 saved.");
    expect(posted).toHaveLength(2);
    expect(routedSinceSeen()).toEqual([140]);
  });

  it("a seat's written route is noted for the Backlog list's line once it is sent; a close is not", async () => {
    jest.useFakeTimers();
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    fireEvent.click(seatButton("VP of engineering, Opus 5.5"));
    expect(routedSinceSeen()).toEqual([]);
    await holdEnds();
    expect(routedSinceSeen()).toEqual([140]);
    press("ArrowDown");
    fireEvent.click(screen.getByRole("button", { name: "Duplicate" }));
    await holdEnds();
    expect(closed).toHaveLength(1);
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

  it("a sorted card's Skip reads Next, its legend follows, and sending it on names what was saved", async () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    expect(screen.getByTestId("triage-keys").textContent).toMatch(/ · ← skip · /);
    fireEvent.click(screen.getByRole("button", { name: "sev2" }));
    await screen.findByText("sev2 saved.");
    // The card in front is sorted: the box reads Next, by name and in words.
    const next = screen.getByRole("button", { name: "Next" });
    expect(next.getAttribute("data-testid")).toBe("triage-skip");
    expect(next.textContent).toBe("NextKeeps what you chose. Back of the deck.or press ←");
    expect(next.getAttribute("aria-description")).toBe("Keeps what you chose. Back of the deck.");
    expect(screen.queryByRole("button", { name: "Skip" })).toBeNull();
    expect(screen.getByTestId("triage-keys").textContent).toMatch(/ · ← next · /);
    fireEvent.change(screen.getByRole("combobox", { name: "Target release" }), {
      target: { value: "Going public" },
    });
    await waitFor(() => expect(posted).toHaveLength(2));
    await screen.findByText("Going public saved.");
    press("ArrowLeft");
    expect(screen.getByTestId("triage-status").textContent).toBe(
      "#140 sorted: sev2 · Going public ✓",
    );
    // The next card has nothing saved: Skip again, and its legend.
    expect(screen.getByRole("button", { name: "Skip" })).toBeTruthy();
    expect(screen.getByTestId("triage-keys").textContent).toMatch(/ · ← skip · /);
    expect(posted).toHaveLength(2);
  });

  it("a refused answer leaves the card unsorted: Skip, and skipped", async () => {
    answer = { data: responseFor("mixed") };
    routeResult = { status: "error", output: "", error: "No." };
    render(<TriagePage />);
    fireEvent.click(screen.getByRole("button", { name: "sev1" }));
    await screen.findByText(/No\./);
    fireEvent.click(screen.getByRole("button", { name: "Skip" }));
    expect(screen.getByTestId("triage-status").textContent).toBe("#140 skipped.");
  });

  it("a target release is one Route, chosen from the OPEN milestones", async () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    const select = screen.getByRole("combobox", { name: "Target release" }) as HTMLSelectElement;
    expect(Array.from(select.options).map((o) => [o.value, o.textContent])).toEqual([
      ["", "Unscheduled"],
      ["alpha", "alpha"],
      ["going public", "going public"],
      ["Going public", "Going public"],
      ["Phase 6: ledgers", "Phase 6: ledgers"],
    ]);
    expect(select.value).toBe("");
    fireEvent.change(select, { target: { value: "Going public" } });
    expect(posted).toEqual([["140", "-Milestone", "Going public"]]);
    expect(await screen.findByText("Going public saved.")).toBeTruthy();
  });

  it("Skip lets the group line follow the issue into its milestone; Unscheduled writes nothing", () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    press("ArrowLeft");
    press("ArrowLeft");
    expect(shownNumber()).toBe("#142 Re-plumb the bridge");
    expect(screen.getByTestId("triage-group").textContent).toBe(
      "Phase 6: ledgers · 0 unrouted, 3 routed",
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
      "alpha",
      "going public",
      "Going public",
      "Phase 6: ledgers",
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
    // The stack under the card is the fresh deck's: as many edges as it has cards waiting.
    expect(screen.getByRole("article").getAttribute("aria-label")).toBe(
      `Issue #${first}: ${issue.title}`,
    );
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
  });

  it("after Refresh the focus goes to the card dealt, or back to Refresh when none is", async () => {
    jest.useFakeTimers();
    answer = { data: responseFor("all-placed") };
    render(<TriagePage />);
    press("3");
    expect(await screen.findByText("The deck is empty.")).toBeTruthy();
    await waitFor(() =>
      expect(document.activeElement).toBe(screen.getByTitle("Read the issues again")),
    );
    // The hand-off is sent; this stub's fresh read still has the card, so Refresh deals it.
    await holdEnds();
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
      if (i < n - 1) await waitFor(() => expect(document.activeElement?.tagName).toBe("ARTICLE"));
    }
    expect(await screen.findByText("The deck is empty.")).toBeTruthy();
    // What is held still has its Undo beside the empty deck.
    expect(screen.getByRole("button", { name: "Undo" }).getAttribute("aria-disabled")).toBeNull();
    expect(screen.getByText("Every card in the deck is routed or closed.")).toBeTruthy();
    expect(screen.queryByTestId("triage-seats")).toBeNull();
    // No card to take the focus: it goes to Refresh, beside the empty deck.
    await waitFor(() =>
      expect(document.activeElement).toBe(screen.getByTitle("Read the issues again")),
    );
  });

  it("Refresh sends what is held first, and the card held is the one taken off", async () => {
    jest.useFakeTimers();
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    press("ArrowLeft");
    press("ArrowLeft");
    expect(shownNumber()).toBe("#142 Re-plumb the bridge");
    press("3");
    expect(shownNumber()).toBe("#143 Ledger counts");
    // The skipped cards are still in the deck; only the held one (fixture issue 142) left it.
    for (let i = 0; i < 6; i++) press("ArrowLeft");
    expect(shownNumber()).toBe("#140 Split the drawer");
    press("ArrowLeft");
    expect(shownNumber()).toBe("#141 Port the cast atoms");
    press("ArrowLeft");
    expect(shownNumber()).toBe("#143 Ledger counts");
    expect(posted).toEqual([]);
    fireEvent.click(screen.getByTitle("Read the issues again"));
    expect(posted).toEqual([["142", "-Seat", "vp-engineering.vp-engineering"]]);
    expect(refreshed).toEqual(["toolkit"]);
  });

  it("a held key repeats, and only the press counts", async () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    fireEvent.keyDown(document.body, { key: "ArrowLeft", repeat: true });
    expect(shownNumber()).toBe("#140 Split the drawer");
    fireEvent.keyDown(document.body, { key: "3", repeat: true });
    expect(posted).toEqual([]);
    press("3");
    expect(shownNumber()).toBe("#141 Port the cast atoms");
    fireEvent.keyDown(document.body, { key: "3", repeat: true });
    expect(shownNumber()).toBe("#141 Port the cast atoms");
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
    expect(shownNumber()).toBe("#142 Re-plumb the bridge");
    expect(heldLine()).toContain("#141 → VP of engineering");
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

describe("the Triage board's literal parts", () => {
  /** The mixed read with its first issue unrouted: its group says 1 unrouted, 1 routed. */
  function withUnrouted(): TriageResponse {
    const data = responseFor("mixed");
    const g = data.groups[0];
    g.issues[0] = { ...g.issues[0], who: "", size: "", worker: "", assignee: "" };
    g.unrouted = 1;
    g.routed = g.issues.length - 1;
    return data;
  }
  const groupText = () => screen.getByTestId("triage-group").textContent;

  /** A drag of the card in front, with a dataTransfer the targets read. */
  function startDrag() {
    const data = new Map<string, string>();
    const dataTransfer = {
      types: [] as string[],
      setData: (t: string, v: string) => {
        data.set(t, v);
        dataTransfer.types.push(t);
      },
      getData: (t: string) => data.get(t) ?? "",
      effectAllowed: "",
      dropEffect: "",
    };
    const card = screen.getByRole("article");
    fireEvent.pointerDown(card);
    fireEvent.dragStart(card, { dataTransfer });
    expect(card.hasAttribute("data-lifted")).toBe(true);
    expect(document.querySelectorAll("[data-lit]").length).toBeGreaterThan(0);
    return dataTransfer;
  }
  /** Nothing is lifted, lit or hot: the card is flat and every zone at rest. */
  function allAtRest() {
    expect(document.querySelectorAll("[data-lifted]").length).toBe(0);
    expect(document.querySelectorAll("[data-lit]").length).toBe(0);
    expect(document.querySelectorAll("[data-over]").length).toBe(0);
  }

  it("the counts a hand-off moves: a route takes an unrouted card to routed, a close takes it out", () => {
    const data = withUnrouted();
    const g = data.groups[0];
    const routedCard = g.issues[1].number;
    expect(movedGroup(g, [], data)).toMatchObject({ unrouted: 1, routed: 1 });
    expect(movedGroup(g, [{ number: 140, routed: true }], data)).toMatchObject({
      unrouted: 0,
      routed: 2,
    });
    // The same card twice moves once.
    expect(
      movedGroup(
        g,
        [
          { number: 140, routed: true },
          { number: 140, routed: true },
        ],
        data,
      ),
    ).toMatchObject({ unrouted: 0, routed: 2 });
    expect(movedGroup(g, [{ number: 140, routed: false }], data)).toMatchObject({
      unrouted: 0,
      routed: 1,
    });
    // A card already routed moves nothing on a route, and leaves routed on a close.
    expect(movedGroup(g, [{ number: routedCard, routed: true }], data)).toMatchObject({
      unrouted: 1,
      routed: 1,
    });
    expect(movedGroup(g, [{ number: routedCard, routed: false }], data)).toMatchObject({
      unrouted: 1,
      routed: 0,
    });
    // A card of another group, or one the read does not have, moves nothing here.
    expect(movedGroup(g, [{ number: 99999, routed: true }], data)).toMatchObject({
      unrouted: 1,
      routed: 1,
    });
  });

  it("the counts move on the drop and back on Undo", () => {
    jest.useFakeTimers();
    answer = { data: withUnrouted() };
    render(<TriagePage />);
    expect(groupText()).toBe("No milestone · 1 unrouted, 1 routed");
    fireEvent.click(seatButton("VP of engineering, Opus 5.5"));
    expect(groupText()).toBe("No milestone · 0 unrouted, 2 routed");
    fireEvent.click(screen.getByRole("button", { name: "Undo" }));
    expect(shownNumber()).toBe("#140 Split the drawer");
    expect(groupText()).toBe("No milestone · 1 unrouted, 1 routed");
  });

  it("an empty deck keeps the group line, with the last cards counted as routed", async () => {
    jest.useFakeTimers();
    const data = responseFor("mixed");
    const g = data.groups[0];
    g.issues = g.issues.map((i) => ({ ...i, who: "", size: "", worker: "", assignee: "" }));
    g.unrouted = g.issues.length;
    g.routed = 0;
    data.groups = [g];
    answer = { data };
    render(<TriagePage />);
    const n = g.issues.length;
    expect(groupText()).toBe(`No milestone · ${n} unrouted, 0 routed`);
    for (let i = 0; i < n; i++) press("3");
    expect(screen.getByText("The deck is empty.")).toBeTruthy();
    // Every card is held, and the header says where they are going.
    expect(groupText()).toBe(`No milestone · 0 unrouted, ${n} routed`);
    // Undo brings the last one back, and its count with it.
    fireEvent.click(screen.getByRole("button", { name: "Undo" }));
    expect(groupText()).toBe(`No milestone · 1 unrouted, ${n - 1} routed`);
  });

  it("the counts come back when the send is refused", async () => {
    jest.useFakeTimers();
    answer = { data: withUnrouted() };
    routeResult = { status: "error", output: "", error: "No such seat." };
    render(<TriagePage />);
    fireEvent.click(seatButton("VP of engineering, Opus 5.5"));
    expect(groupText()).toBe("No milestone · 0 unrouted, 2 routed");
    await holdEnds();
    expect(screen.getByTestId("hold-line-refused")).toBeTruthy();
    expect(shownNumber()).toBe("#140 Split the drawer");
    expect(groupText()).toBe("No milestone · 1 unrouted, 1 routed");
  });

  it("the card's grip is its own six-dot glyph, r 1.2, hidden from a screen reader", () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    const grip = screen.getByTestId("triage-grip");
    expect(grip.tagName.toLowerCase()).toBe("svg");
    expect(grip.getAttribute("aria-hidden")).toBe("true");
    expect(grip.getAttribute("viewBox")).toBe("0 0 16 16");
    const dots = Array.from(grip.querySelectorAll("circle")).map((c) =>
      ["cx", "cy", "r"].map((a) => c.getAttribute(a)).join(" "),
    );
    expect(dots.sort()).toEqual(
      ["6 4 1.2", "10 4 1.2", "6 8 1.2", "10 8 1.2", "6 12 1.2", "10 12 1.2"].sort(),
    );
    // The grip is the row's last thing.
    expect(grip.parentElement?.lastElementChild).toBe(grip);
  });

  it("the whole card says it can be picked up, and says grabbing while it is", () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    const card = screen.getByRole("article");
    expect(getComputedStyle(card).cursor).toBe("grab");
    startDrag();
    expect(getComputedStyle(screen.getByRole("article")).cursor).toBe("grabbing");
  });

  it("each seat draws two letters: a person's from their name, the rest from the title", () => {
    expect(
      [
        "Example User",
        "Example",
        "VP of product",
        "VP of engineering",
        "Design lead",
        "Team lead",
        "Builder pool",
        "Owner",
        "the head of QA",
        "",
      ].map(initialsOf),
    ).toEqual(["EU", "EX", "VP", "VE", "DL", "TL", "BP", "OW", "HQ", ""]);
  });

  describe("every way a drag ends leaves the card flat and every zone at rest", () => {
    it.each([
      ["a drop on Skip", () => screen.getByRole("button", { name: "Skip" })],
      ["a drop on Close", () => screen.getByRole("button", { name: "Close" })],
      ["a drop on a seat", () => seatButton("VP of engineering, Opus 5.5")],
      ["a drop on the pool", () => seatButton("Builder pool, Sonnet by default")],
    ])("%s", (_name, target) => {
      jest.useFakeTimers();
      answer = { data: responseFor("mixed") };
      render(<TriagePage />);
      const dataTransfer = startDrag();
      const zone = target();
      fireEvent.dragEnter(zone, { dataTransfer });
      fireEvent.dragOver(zone, { dataTransfer });
      expect(zone.hasAttribute("data-over")).toBe(true);
      fireEvent.drop(zone, { dataTransfer });
      fireEvent.dragEnd(document.querySelector("article") ?? window);
      allAtRest();
    });

    it("Escape: the browser ends the drag with no drop", () => {
      answer = { data: responseFor("mixed") };
      render(<TriagePage />);
      const dataTransfer = startDrag();
      const zone = seatButton("Owner, John");
      fireEvent.dragEnter(zone, { dataTransfer });
      fireEvent.dragEnd(screen.getByRole("article"), { dataTransfer });
      allAtRest();
    });

    it("a drop outside every zone", () => {
      answer = { data: responseFor("mixed") };
      render(<TriagePage />);
      const dataTransfer = startDrag();
      const zone = screen.getByRole("button", { name: "Skip" });
      fireEvent.dragEnter(zone, { dataTransfer });
      fireEvent.dragLeave(zone, { dataTransfer });
      fireEvent.drop(window, { dataTransfer });
      allAtRest();
    });

    it("the card leaves the page mid-drag (a key hands it off), and the drag ends on nothing", () => {
      jest.useFakeTimers();
      answer = { data: responseFor("mixed") };
      render(<TriagePage />);
      const dataTransfer = startDrag();
      const zone = seatButton("Owner, John");
      fireEvent.dragEnter(zone, { dataTransfer });
      press("3");
      expect(shownNumber()).toBe("#141 Port the cast atoms");
      // The dragged card is gone, so its dragend reaches the window alone.
      fireEvent.dragEnd(window);
      allAtRest();
    });

    it("a refused send brings the card back flat", async () => {
      jest.useFakeTimers();
      answer = { data: responseFor("mixed") };
      routeResult = { status: "error", output: "", error: "No such seat." };
      render(<TriagePage />);
      const dataTransfer = startDrag();
      const zone = seatButton("VP of engineering, Opus 5.5");
      fireEvent.dragEnter(zone, { dataTransfer });
      fireEvent.drop(zone, { dataTransfer });
      await holdEnds();
      expect(shownNumber()).toBe("#140 Split the drawer");
      allAtRest();
    });
  });

  it("Close's line opens under Close, and the pool's question under the pool: both stay drawn", () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    fireEvent.click(screen.getByRole("button", { name: "Close" }));
    expect(screen.getByRole("button", { name: "Close" })).toBeTruthy();
    expect(screen.getByRole("group", { name: "Close #140 as" })).toBeTruthy();
    fireEvent.click(screen.getByRole("button", { name: "Cancel" }));
    fireEvent.click(seatButton("Builder pool, Sonnet by default"));
    expect(seatButton("Builder pool, Sonnet by default")).toBeTruthy();
    expect(screen.getByRole("group", { name: "Build with" })).toBeTruthy();
  });
});
