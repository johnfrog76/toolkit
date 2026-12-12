import fs from "node:fs";
import path from "node:path";
import { fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import { TriagePage, contextLine, triageQueue, whoLabel } from "./TriagePage";
import { openedLine, stackEdges } from "./TriageCard";
import type { TriageResponse } from "./api.solitaireAgile";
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
let askedSpace: string | null = null;
const refreshed: string[] = [];
const posted: string[][] = [];
let routeResult: { status: string; output: string; error: string | null } = {
  status: "success",
  output: "Routed.",
  error: null,
};

jest.mock("./api.solitaireAgile", () => ({
  useGetTriageQuery: (space: string) => {
    askedSpace = space;
    return { isLoading: false, isFetching: false, refetch: jest.fn(), ...answer };
  },
  useRefreshTriageMutation: () => [
    (space: string) => {
      refreshed.push(space);
      return { unwrap: () => Promise.resolve({}) };
    },
    { isLoading: false },
  ],
  useRunRouteMutation: () => [
    ({ params }: { params: string[] }) => {
      posted.push(params);
      return {
        unwrap: () =>
          Promise.resolve({ command: "Route", exit_code: 0, duration: 0, ...routeResult }),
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

beforeEach(() => {
  answer = {};
  askedSpace = null;
  refreshed.length = 0;
  posted.length = 0;
  dialogOpens.length = 0;
  routeResult = { status: "success", output: "Routed.", error: null };
  markSeen();
});

/** The card in front, as "#<n> <title>": the card is named "Issue #<n>: <title>". */
const shownNumber = () =>
  (screen.getByRole("article").getAttribute("aria-label") ?? "").replace(/^Issue (#\d+): /, "$1 ");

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
    expect(screen.getByText("1 of 9")).toBeTruthy();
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
    expect(screen.getByRole("heading", { level: 2 }).textContent).toBe("Split the drawer");
    // Plain text from the agent, drawn as text: nothing in it is markup.
    expect(screen.getByTestId("triage-excerpt").textContent).toBe(
      "The drawer is too wide & splits badly. See Drawer.tsx.",
    );
    expect(card.querySelector("b, img, code")).toBeNull();
    // Eight more wait under it: the stack shows its two edges.
    expect(screen.getByTestId("triage-stack").getAttribute("data-edges")).toBe("2");
  });

  it("a card with no body, type or age shows none of them", () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    for (let i = 0; i < 4; i++) fireEvent.click(screen.getByRole("button", { name: "Next" }));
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

  it("the third question offers me first, and me is one Route -Assign me", async () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    fireEvent.click(screen.getByRole("button", { name: "Next" }));
    fireEvent.click(screen.getByRole("button", { name: "Next" }));
    fireEvent.click(screen.getByRole("button", { name: "Next" }));
    expect(shownNumber()).toBe("#143 Ledger counts");
    expect(screen.getByTestId("triage-who").textContent).toBe("@octo-crew");
    const me = screen.getByRole("button", { name: "me" });
    expect(me.getAttribute("aria-pressed")).toBe("false");
    fireEvent.click(me);
    expect(posted).toEqual([["143", "-Assign", "me"]]);
    expect(await screen.findByText("Routed.")).toBeTruthy();
  });

  it("me shows as the answer when the issue is already yours", () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    expect(screen.getByRole("button", { name: "me" }).getAttribute("aria-pressed")).toBe("true");
  });

  it("Next skips, and the context line follows the issue into its milestone", () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    fireEvent.click(screen.getByRole("button", { name: "Next" }));
    expect(shownNumber()).toBe("#141 Port the cast atoms");
    fireEvent.click(screen.getByRole("button", { name: "Next" }));
    expect(shownNumber()).toBe("#142 Re-plumb the bridge");
    expect(screen.getByTestId("triage-context").textContent).toBe(
      "Phase 6: ledgers -- 3 open, 3 routed, 0 unrouted",
    );
    expect(posted).toEqual([]);
  });

  it("a severity is one Route", async () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    fireEvent.click(screen.getByRole("button", { name: "sev1" }));
    expect(posted).toEqual([["140", "-Severity", "sev1"]]);
    expect(await screen.findByText("Routed.")).toBeTruthy();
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

  it("a refused answer routes nothing, so it is not noted", async () => {
    answer = { data: responseFor("mixed") };
    routeResult = { status: "error", output: "", error: "No." };
    render(<TriagePage />);
    fireEvent.click(screen.getByRole("button", { name: "sev1" }));
    await waitFor(() => expect(screen.getByTestId("triage-status").textContent).toMatch(/No\./));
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

  it("Unscheduled writes nothing: Route does not take a milestone off", () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    fireEvent.click(screen.getByRole("button", { name: "Next" }));
    fireEvent.click(screen.getByRole("button", { name: "Next" }));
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
    fireEvent.click(screen.getByRole("button", { name: "Next" }));
    fireEvent.click(screen.getByRole("button", { name: "Next" }));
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
    fireEvent.click(screen.getByRole("button", { name: "Next" }));
    fireEvent.click(screen.getByRole("button", { name: "Next" }));
    expect(shownNumber()).toBe("#142 Re-plumb the bridge");
    expect(within(screen.getByRole("article")).getByText("deep-water")).toBeTruthy();
  });

  it("a size is the worker label, one Route", async () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    fireEvent.click(screen.getByRole("button", { name: "Opus" }));
    expect(posted).toEqual([["140", "-Size", "opus"]]);
    expect(await screen.findByText("Routed.")).toBeTruthy();
  });

  it("deep water offers exactly two moves: Assign Fable and Split, both live", async () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    const moves = screen.getByTestId("triage-deep-moves");
    // Always in the layout, so choosing deep water moves nothing -- hidden until chosen.
    expect(moves.className).toMatch(/\S/);
    fireEvent.click(screen.getByRole("button", { name: "deep-water" }));
    const split = screen.getByRole("button", { name: "Split" }) as HTMLButtonElement;
    expect(split.disabled).toBe(false);
    expect(screen.queryByText(/Azure DevOps/)).toBeNull();
    fireEvent.click(screen.getByRole("button", { name: "Assign Fable" }));
    expect(posted).toEqual([["140", "-Size", "fable", "-DeepWater"]]);
    expect(await screen.findByText("Routed.")).toBeTruthy();
  });

  it("Split opens the new-issue dialog with the issue in front named as the parent", () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    // No dialog, and none of its reads, until Split is used.
    expect(screen.queryByRole("dialog")).toBeNull();
    expect(dialogOpens).toEqual([]);
    fireEvent.click(screen.getByRole("button", { name: "deep-water" }));
    fireEvent.click(screen.getByRole("button", { name: "Split" }));
    expect(screen.getByRole("dialog", { name: "new-issue dialog" }).textContent).toMatch(
      /parent #140/,
    );
    expect(dialogOpens[dialogOpens.length - 1]).toEqual({ tab: "new-item", initialParent: 140 });
    // Split writes nothing itself: the create is the dialog's, through NewItem.
    expect(posted).toEqual([]);
    fireEvent.click(screen.getByRole("button", { name: "Close the dialog" }));
    expect(screen.queryByRole("dialog")).toBeNull();
  });

  it("Split is not offered until deep water is the answer", () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    const split = screen.getByText("Split").closest("button") as HTMLButtonElement;
    expect(split.disabled).toBe(true);
  });

  it("a refusal from the verb is shown as it was said", async () => {
    answer = { data: responseFor("mixed") };
    routeResult = {
      status: "error",
      output: "",
      error: "No open milestone 'X' on johnfrog76/toolkit.",
    };
    render(<TriagePage />);
    fireEvent.click(screen.getByRole("button", { name: "sev2" }));
    // The status line is always in the layout, so finding it is not waiting for the answer.
    const status = screen.getByTestId("triage-status");
    await waitFor(() => expect(status.textContent).toMatch(/No open milestone 'X'/));
  });

  it("Refresh asks past the agent's kept read, for the Space you are in", () => {
    answer = { data: responseFor("mixed") };
    render(<TriagePage />);
    fireEvent.click(screen.getByTitle("Read the issues again"));
    expect(refreshed).toEqual(["toolkit"]);
  });

  it("past the last issue it says so, and offers to start again", () => {
    answer = { data: responseFor("all-placed") };
    render(<TriagePage />);
    expect(shownNumber()).toBe("#150 Count the closes");
    fireEvent.click(screen.getByRole("button", { name: "Next" }));
    expect(screen.getByText("That was every open issue")).toBeTruthy();
    expect(screen.getByRole("button", { name: "Start again" })).toBeTruthy();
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
