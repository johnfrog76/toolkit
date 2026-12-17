import fs from "node:fs";
import path from "node:path";
import {
  act,
  fireEvent,
  render as rtlRender,
  screen,
  waitFor,
  within,
} from "@testing-library/react";
import type { ReactElement } from "react";
import { MemoryRouter, Route, Routes } from "react-router";
import { ShellProvider } from "../../shell/cards";
import type { ShellValue } from "../../shell/cards";
import { RITUALS } from "../../shell/consts";
import { entryAnchor } from "../../shell/settingsWorkflows";
import { chairSuggestion } from "./suggestion";
import {
  AGENDA_VIEW_KEY,
  GRAIN_KEY,
  TAB_KEY,
  StandupPage,
  TEAM_SIZE_DOOR,
  TEAM_SIZE_ENTRY,
  grainParts,
  issueFacts,
  slotState,
  issueUrls,
  linkIssues,
  pageTitle,
  proseLine,
  splitHeader,
} from "./StandupPage";
import { AGENDA_SENTENCE } from "./agenda";
import type {
  AgendaItem,
  Corner,
  RitualItem,
  StandupResponse,
  Suggestion,
  TriageResponse,
} from "./api.solitaireAgile";
import { DISMISS_KEY, SURFACE_CHAIR, resetDismissMemory } from "./suggestDismiss";
import { resetCelebrateMemory } from "./celebrate";

// Today's standup page (docs/modules/solitaire-agile.md, "The web UI"): the agent's
// `text` shown VERBATIM, the first line as the header and the rest in a
// monospace block, each `#<n>` the response names a link to its url. The
// response is built from the SHARED fixture both other halves assert
// (Tests/fixtures/rituals/standup.json) and the golden texts beside it, read
// from disk -- so the web is held to the same bytes the CLI and the agent are.

const FIXTURES = path.resolve(__dirname, "../../../../Tests/fixtures/rituals");

interface FixtureIssue {
  number: number;
  title: string;
  url: string;
}
interface FixtureWorker {
  label: string;
  name: string;
  yesterday: number[];
  today: number[];
  blockers: number[];
  empty: boolean;
  nothingIndex: number | null;
  nothingTodayIndex: number | null;
}
interface FixtureCase {
  name: string;
  asOf: string;
  tracker: { ok: boolean; reason: string };
  issues: FixtureIssue[];
  expected: {
    since: string;
    queue: { walk: number[] };
    workers: FixtureWorker[];
    text: string | null;
    brief: string;
  };
}

const table = JSON.parse(fs.readFileSync(path.join(FIXTURES, "standup.json"), "utf8")) as {
  cases: FixtureCase[];
};
const vocab = JSON.parse(
  fs.readFileSync(path.resolve(__dirname, "../../../..", RITUALS.vocabularyFile), "utf8"),
) as { nothing: string[]; nothingToday: string[] };

/** A fixture worker row's two made-up items, from its two indexes into the vocabulary's
 *  `nothing` and `nothingToday` families: `excuse` is the first, `status` both; a worker
 *  with something to say has neither. */
function idleOf(row: object): { excuse: string; status: string[] } {
  const w = row as { nothingIndex?: unknown; nothingTodayIndex?: unknown };
  if (typeof w.nothingIndex !== "number" || typeof w.nothingTodayIndex !== "number")
    return { excuse: "", status: [] };
  const status = [vocab.nothing[w.nothingIndex], vocab.nothingToday[w.nothingTodayIndex]];
  return { excuse: status[0], status };
}

/** An empty worker's two made-up items, yesterday then today: the vocabulary's `nothing`
 *  and `nothingToday` lines at the fixture's indexes. */
function statusOf(caseName: string, label: string): string[] {
  const w = table.cases
    .find((c) => c.name === caseName)
    ?.expected.workers.find((x) => x.label === label);
  if (!w || w.nothingIndex === null || w.nothingTodayIndex === null)
    throw new Error(`no empty worker ${label} in ${caseName}`);
  return [vocab.nothing[w.nothingIndex], vocab.nothingToday[w.nothingTodayIndex]];
}

/** The route's response for one fixture case, per the contract's JSON (4b). */
function responseFor(name: string): StandupResponse {
  const c = table.cases.find((x) => x.name === name);
  if (!c || !c.expected.text) throw new Error(`no fixture case ${name} with a golden`);
  const byNumber = new Map(c.issues.map((i) => [i.number, i]));
  const items = (ns: number[]): RitualItem[] =>
    ns.map((n) => {
      const i = byNumber.get(n);
      if (!i) throw new Error(`fixture ${name}: no issue #${n}`);
      return { number: i.number, title: i.title, url: i.url };
    });
  const text = fs.readFileSync(path.join(FIXTURES, c.expected.text), "utf8");
  return {
    ceremony: "standup",
    register: "real",
    asOf: c.asOf,
    since: c.expected.since,
    space: "toolkit",
    tracker: c.tracker,
    // The chair's lines are in the golden text; the page never reads these.
    chair: { open: "", close: "" },
    queue: { walk: items(c.expected.queue.walk), decide: [], look: [] },
    workers: c.expected.workers.map((w) => ({
      label: w.label,
      name: w.name,
      yesterday: items(w.yesterday),
      today: items(w.today),
      blockers: items(w.blockers),
      empty: w.empty,
      ...idleOf(w),
    })),
    text,
    brief: fs.readFileSync(path.join(FIXTURES, c.expected.brief), "utf8"),
  };
}

/** The page under a router (its Play control navigates), with the played
 *  route standing in so a test can see where Play went. */
function render(ui: ReactElement) {
  const wrap = (el: ReactElement) => (
    <MemoryRouter initialEntries={["/solitaire-agile"]}>
      <Routes>
        <Route path="/solitaire-agile" element={el} />
        <Route path="/deck/ritual/standup" element={<p>played</p>} />
        <Route path="/prompts/:filename" element={<p>card page</p>} />
      </Routes>
    </MemoryRouter>
  );
  const result = rtlRender(wrap(ui));
  // rerender keeps the router too: a re-draw of the page is still the page under its routes.
  return { ...result, rerender: (el: ReactElement) => result.rerender(wrap(el)) };
}

let answer: { data?: unknown; error?: unknown; isLoading?: boolean } = {};
let triageAnswer: { data?: unknown } = {};
let askedSpace: string | null = null;
const attend = jest.fn();
jest.mock("./api.solitaireAgile", () => ({
  useGetStandupQuery: (space: string) => {
    askedSpace = space;
    return { isLoading: false, ...answer };
  },
  useGetTriageQuery: () => ({ isLoading: false, ...triageAnswer }),
  useAttendStandupMutation: () => [attend, { isLoading: false }],
  useRunStartWorkMutation: () => [startWork, { isLoading: false }],
}));
const startWork = jest.fn((_arg: { id: string }) => ({
  unwrap: () =>
    Promise.resolve({
      command: "StartWork",
      status: "success",
      exit_code: 0,
      output: "# Start work: Issue #104 -- a title\n\n## How we work in Toolkit (x)\nA sentence.\n",
      error: null,
      duration: 1,
    }),
}));
const copyMock = jest.fn((_t: string) => Promise.resolve());
jest.mock("../../shared/copyText", () => ({ copyText: (t: string) => copyMock(t) }));
// The PM Corner's confetti draws on a canvas jsdom does not have: a marker stands in.
jest.mock("react-confetti", () => ({
  __esModule: true,
  default: () => <div data-testid="confetti" />,
}));
jest.mock("../../shell/api", () => ({
  useGetEnvQuery: () => ({ isLoading: false, data: { config: { activeSpace: "toolkit" } } }),
}));

/** The shell around the page, for the one test that reads what the page asks of it. */
const shellValue: ShellValue = {
  cards: { home: [], system: [] },
  homeTabs: [],
  systemTabs: [],
  slot: () => [],
  openSettings: () => {},
  pager: { page: 0, totalPages: 1, onPageChange: () => {} },
  filters: {
    filterValue: "",
    setFilterValue: () => {},
    activeRepo: null,
    setActiveRepo: () => {},
    stateFilter: "All",
    setStateFilter: () => {},
    stateOptions: ["All"],
    typeFilter: "All",
    setTypeFilter: () => {},
    linkFilter: "All",
    setLinkFilter: () => {},
  },
};

/** What the page shows, put back together: the header line, LF, the body. The
 *  header is the page's own title, its em dash in place of the text's "--", so
 *  that is put back first: the rest is the text verbatim. */
function shown(): string {
  const title = screen.getByRole("heading", { level: 1 }).textContent ?? "";
  const header = title.replace(/^Standup — /, "Standup -- ");
  const body = screen.getByTestId("standup-text").textContent ?? "";
  return `${header}\n${body}`;
}

/** The work grain, spoken as prose: the shared prose table's
 *  friday golden, as `work.text` -- the page shows it verbatim, like `text`. */
function withWork(data: StandupResponse): StandupResponse {
  return {
    ...data,
    work: {
      queue: { walk: [], decide: [], look: [] },
      workers: [],
      queueProse: [],
      text: fs.readFileSync(path.join(FIXTURES, "standup-prose-friday.txt"), "utf8"),
    },
  };
}

beforeEach(() => {
  localStorage.clear();
  // Most of this file is about the TEXT -- the three grains' tabs. The page opens on
  // the Agenda; "the Agenda" below starts from a fresh browser, with nothing stored.
  localStorage.setItem(TAB_KEY, "detail");
  answer = {};
  triageAnswer = {};
  askedSpace = null;
  attend.mockReset();
  copyMock.mockClear();
});

describe("the standup page", () => {
  it("shows Friday's standup verbatim and links an issue number to its issue", () => {
    const data = responseFor("friday");
    answer = { data };
    render(<StandupPage />);
    expect(askedSpace).toBe("toolkit");
    expect(shown()).toBe(data.text);
    // The first line is the header: the ceremony's title and its date, which the
    // page writes with an em dash, as the other tabs write theirs.
    expect(data.text.split("\n")[0]).toBe("Standup -- Friday 2 October 2026");
    expect(screen.getByRole("heading", { level: 1 }).textContent).toBe(
      "Standup — Friday 2 October 2026",
    );
    const links = screen.getAllByRole("link", { name: "#104" });
    // Issue 104 is walked AND is a blocker: both lines link it.
    expect(links).toHaveLength(2);
    for (const a of links)
      expect(a.getAttribute("href")).toBe("https://github.com/johnfrog76/toolkit/issues/104");
    expect(screen.getByRole("link", { name: "#101" }).getAttribute("href")).toBe(
      "https://github.com/johnfrog76/toolkit/issues/101",
    );
    // The empty seat reports: its two made-up items, one row each on the contract's
    // label, yesterday's then today's -- never an excuse.
    const row = RITUALS.text.mug.padEnd(RITUALS.labelWidth);
    const [said, plan] = statusOf("friday", "sonnet");
    expect(shown()).toContain(`  ${row}  "${said}"\n  ${row}  "${plan}"\n`);
    expect(shown()).not.toContain("The dog ate the sprint.");
    // Nothing to click but the issue numbers -- and Play, and the door to the room's size.
    expect(screen.getAllByRole("button").map((b) => b.textContent)).toEqual([
      "Copy",
      "Play",
      TEAM_SIZE_DOOR,
    ]);
    // The text scrolls sideways, so it is a named region a keyboard reaches.
    const region = screen.getByRole("region", { name: "Standup text" });
    expect(region).toBe(screen.getByTestId("standup-text"));
    expect(region.getAttribute("tabindex")).toBe("0");
  });

  it("shows the chair's reading above the prose, line for line, and Copy still copies the text only", async () => {
    const data = responseFor("friday");
    answer = { data };
    render(<StandupPage />);
    const brief = screen.getByTestId("standup-brief");
    expect((data.brief ?? "").length).toBeGreaterThan(0);
    expect(Array.from(brief.children).map((c) => c.textContent)).toEqual(
      (data.brief ?? "").split("\n").filter(Boolean).map(proseLine),
    );
    // Above the prose: the brief precedes the text block in the document.
    expect(
      brief.compareDocumentPosition(screen.getByTestId("standup-text")) &
        Node.DOCUMENT_POSITION_FOLLOWING,
    ).toBeTruthy();
    // The long form is still the text, verbatim: the brief is not part of it.
    expect(shown()).toBe(data.text);
    await act(async () => {
      fireEvent.click(screen.getByRole("button", { name: "Copy" }));
    });
    expect(copyMock).toHaveBeenCalledWith(data.text);
  });

  it("opens on the counts line: what moved since the window began, at the top of the page", () => {
    const data = responseFor("friday");
    answer = { data };
    render(<StandupPage />);
    const first = screen.getByTestId("standup-brief").children[0]?.textContent ?? "";
    // The brief's own first line, verbatim: the counts line the agent and the CLI render.
    expect(first).toBe((data.brief ?? "").split("\n")[0]);
    expect(first).toBe("Since Thursday 1 October 2026: 2 closed, 2 in progress.");
    // An item says what moved only where it adds to its slot (started, commits): a closed
    // item under Yesterday with no commits is its number and title, the label says the rest.
    expect(shown()).toContain("Yesterday  #102 Rename the slug");
    expect(shown()).not.toContain("(closed)");
    expect(shown()).not.toContain("(in progress)");
  });

  it("Play opens the same standup, played on the stage", () => {
    answer = { data: responseFor("friday") };
    render(<StandupPage />);
    fireEvent.click(screen.getByRole("button", { name: "Play" }));
    expect(screen.getByText("played")).toBeTruthy();
  });

  it("beside Play, a door to the room's size: the drawer opened at the settings entry's own anchor", () => {
    answer = { data: responseFor("friday") };
    const openSettings = jest.fn();
    render(
      <ShellProvider value={{ ...shellValue, openSettings }}>
        <StandupPage />
      </ShellProvider>,
    );
    expect(TEAM_SIZE_ENTRY?.question).toBe("How many are in my standup in {space}?");
    // The accessible name starts with the words on the button, then the entry's question.
    const door = screen.getByRole("button", {
      name: `${TEAM_SIZE_DOOR}: How many are in my standup in toolkit?`,
    });
    expect(door.textContent).toBe(TEAM_SIZE_DOOR);
    fireEvent.click(door);
    // The entry's own door: the drawer is the one writer, so the page has no control of its own.
    expect(openSettings).toHaveBeenCalledWith(entryAnchor(TEAM_SIZE_ENTRY!, "toolkit"));
    expect(openSettings).toHaveBeenCalledWith("spaces.toolkit.features.teamSize");
  });

  it("with no tracker, shows the ritual anyway: the golden, and no links", () => {
    const data = responseFor("no-tracker");
    expect(data.tracker.ok).toBe(false);
    answer = { data };
    render(<StandupPage />);
    expect(shown()).toBe(data.text);
    expect(screen.queryAllByRole("link")).toEqual([]);
  });

  it("says the agent did not answer rather than drawing an empty standup", () => {
    answer = { error: { status: "FETCH_ERROR" } };
    render(<StandupPage />);
    expect(screen.getByRole("alert").textContent).toMatch(/did not answer/);
    // Nothing to play either.
    expect(screen.queryByRole("button", { name: "Play" })).toBeNull();
    expect(screen.queryByTestId("standup-text")).toBeNull();
  });

  it("while it reads, says so", () => {
    answer = { isLoading: true };
    render(<StandupPage />);
    expect(screen.getByText(/Checking/)).toBeTruthy();
  });
});

// Showing the standup is attending it -- one POST per page view, once it
// has drawn; the agent re-arms the reminder (or does nothing) and the page
// shows nothing of it.
describe("attending", () => {
  it("posts once when the standup is shown, however often the page draws", () => {
    answer = { data: responseFor("friday") };
    const { rerender } = render(<StandupPage />);
    rerender(<StandupPage />);
    rerender(<StandupPage />);
    expect(attend).toHaveBeenCalledTimes(1);
  });

  it("does not attend a standup that did not draw", () => {
    answer = { error: { status: "FETCH_ERROR" } };
    render(<StandupPage />);
    answer = { isLoading: true };
    render(<StandupPage />);
    expect(attend).not.toHaveBeenCalled();
  });

  it("attends again on the next page view", () => {
    answer = { data: responseFor("friday") };
    const first = render(<StandupPage />);
    first.unmount();
    render(<StandupPage />);
    expect(attend).toHaveBeenCalledTimes(2);
  });
});

describe("copy and the joined text", () => {
  it("Copy puts text on the clipboard exactly and says Copied!", async () => {
    const data = responseFor("friday");
    answer = { data };
    render(<StandupPage />);
    await act(async () => {
      fireEvent.click(screen.getByRole("button", { name: "Copy" }));
    });
    expect(copyMock).toHaveBeenCalledWith(data.text);
    expect(screen.getByRole("button", { name: "Copied!" })).toBeTruthy();
  });

  it("shows a GitHub Space's joined standup verbatim: issues linked, a card by its id, the Check lines as text", () => {
    // The shared joined fixture (Tests/fixtures/rituals/standup-joined.json) and its golden.
    const joined = JSON.parse(
      fs.readFileSync(path.join(FIXTURES, "standup-joined.json"), "utf8"),
    ) as {
      asOf: string;
      since: string;
      cases: {
        name: string;
        issues: FixtureIssue[];
        cards: { id: string; title: string; file: string; folder: string }[];
        expected: {
          walk: string[];
          workers: { label: string; name: string; [slot: string]: unknown }[];
        };
      }[];
    };
    const c = joined.cases.find((x) => x.name === "together");
    if (!c) throw new Error("no joined case together");
    const item = (ref: string): RitualItem => {
      if (ref.startsWith("#")) {
        const i = c.issues.find((x) => x.number === Number(ref.slice(1)));
        if (!i) throw new Error(`no issue ${ref}`);
        return { number: i.number, id: null, title: i.title, url: i.url, path: "" };
      }
      const k = c.cards.find((x) => x.id === ref);
      if (!k) throw new Error(`no card ${ref}`);
      return { number: null, id: k.id, title: k.title, url: "", path: `${k.folder}/${k.file}` };
    };
    const slot = (w: Record<string, unknown>, s: string) => (w[s] as string[]).map(item);
    const text = fs.readFileSync(path.join(FIXTURES, "standup-joined-together.txt"), "utf8");
    const data: StandupResponse = {
      ceremony: "standup",
      register: "real",
      asOf: joined.asOf,
      since: joined.since,
      space: "widgets",
      source: "both",
      tracker: { ok: true, reason: "" },
      chair: { open: "", close: "" },
      queue: { walk: c.expected.walk.map(item), decide: [], look: [] },
      workers: c.expected.workers.map((w) => ({
        label: w.label,
        name: w.name,
        yesterday: slot(w, "yesterday"),
        today: slot(w, "today"),
        blockers: slot(w, "blockers"),
        empty: Boolean(w.empty),
        ...idleOf(w),
      })),
      text,
    };
    answer = { data };
    render(<StandupPage />);
    expect(shown()).toBe(text);
    expect(screen.getAllByRole("link", { name: "#146" })[0].getAttribute("href")).toBe(
      "https://github.com/acme/widgets/issues/146",
    );
    expect(screen.queryByRole("link", { name: "K7M2" })).toBeNull();
    expect(shown()).toMatch(/^ {2}Check {6}#142 Port the cast atoms -- /m);
  });
});

// D-TA20: the grain is a setting per browser -- detail (the default),
// work (the ritual's grain) or brief (the chair's reading) -- and each is the
// agent's own string, shown verbatim.
describe("the grain", () => {
  it("offers the contract's three grains as tabs after the Agenda, detail the grain by default", () => {
    localStorage.clear();
    answer = { data: withWork(responseFor("friday")) };
    render(<StandupPage />);
    expect(screen.getAllByRole("tab")).toEqual(
      ["Agenda", "Detail", "Work", "Brief"].map((name) => screen.getByRole("tab", { name })),
    );
    fireEvent.click(screen.getByRole("tab", { name: "Detail" }));
    const tabs = ["Detail", "Work", "Brief"].map((name) => screen.getByRole("tab", { name }));
    expect(tabs.map((t) => t.getAttribute("aria-selected"))).toEqual(["true", "false", "false"]);
    expect(shown()).toBe(withWork(responseFor("friday")).text);
    // The tabs are not buttons: nothing else to click was added beside the text.
    expect(screen.getAllByRole("button").map((b) => b.textContent)).toEqual([
      "Copy",
      "Play",
      TEAM_SIZE_DOOR,
    ]);
  });

  it("work shows work.text verbatim, keeps the brief above it, and Copy copies it", async () => {
    const data = withWork(responseFor("friday"));
    answer = { data };
    render(<StandupPage />);
    fireEvent.click(screen.getByRole("tab", { name: "Work" }));
    expect(shown()).toBe(data.work!.text);
    // Each worker's line is its turn, in the contract's frame: the shared prose
    // table's friday turns, as the fill wrote them -- the first worker's yesterday is
    // the fixed line, since it closed nothing and nothing it holds began in the window.
    const open = RITUALS.text.turnOpen;
    const prose = JSON.parse(
      fs.readFileSync(path.join(FIXTURES, "standup-prose.json"), "utf8"),
    ) as {
      cases: { name: string; expected: { workers: { label: string; prose: string[] }[] } }[];
    };
    const turns = prose.cases.find((c) => c.name === "friday")!.expected.workers;
    const turn = (label: string) => turns.find((w) => w.label === label)!.prose.join(" ");
    expect(shown()).toContain(`Opus: ${open} Yesterday I closed two in Team Agile (#501, #502).`);
    expect(shown()).toContain(`Opus: ${turn("opus")}\n`);
    expect(shown()).toContain(`Fable: ${turn("fable")}\n`);
    expect(turn("fable")).toContain(
      `${open} ${RITUALS.text.proseYesterdayNone} Today I'm on the Studio:`,
    );
    expect(screen.getByTestId("standup-brief")).toBeTruthy();
    await act(async () => {
      fireEvent.click(screen.getByRole("button", { name: "Copy" }));
    });
    expect(copyMock).toHaveBeenCalledWith(data.work!.text);
  });

  it("brief shows the chair's reading as the body, once", () => {
    const data = withWork(responseFor("friday"));
    answer = { data };
    render(<StandupPage />);
    fireEvent.click(screen.getByRole("tab", { name: "Brief" }));
    expect(screen.getByTestId("standup-text").textContent).toBe(data.brief);
    expect(screen.queryByTestId("standup-brief")).toBeNull();
  });

  it("is remembered by the browser", () => {
    answer = { data: withWork(responseFor("friday")) };
    const first = render(<StandupPage />);
    fireEvent.click(screen.getByRole("tab", { name: "Work" }));
    expect(localStorage.getItem(GRAIN_KEY)).toBe("work");
    first.unmount();
    render(<StandupPage />);
    expect(screen.getByRole("tab", { name: "Work" }).getAttribute("aria-selected")).toBe("true");
  });

  it("a stored grain that is not one reads as detail", () => {
    localStorage.setItem(GRAIN_KEY, "ticket");
    const data = withWork(responseFor("friday"));
    answer = { data };
    render(<StandupPage />);
    expect(shown()).toBe(data.text);
  });

  it("an agent that predates the work grain shows detail for it", () => {
    const data = responseFor("friday");
    expect(grainParts(data, "work").copy).toBe(data.text);
    expect(grainParts(withWork(data), "work").copy).toBe(withWork(data).work!.text);
    expect(grainParts(data, "brief")).toEqual({
      header: data.text.split("\n")[0],
      body: data.brief,
      copy: data.brief,
    });
  });
});

// The Agenda (docs/modules/solitaire-agile.md, "The page"): the first tab and the
// default. Two lanes of tiles from the response's `agenda` -- the agent derives it
// (agent/solitaire/agenda.py, Tests/test_rituals.py "TheAgenda"); the page draws it.
describe("the Agenda", () => {
  const U = "https://github.com/johnfrog76/toolkit/issues/";
  const tile = (over: Partial<AgendaItem>): AgendaItem => ({
    ref: "",
    number: null,
    id: null,
    kind: "issue",
    title: "",
    url: "",
    path: "",
    file: "",
    lane: "",
    day: "",
    review: false,
    cover: null,
    checked: 0,
    total: 0,
    progress: "--",
    ...over,
  });
  /** Friday's standup with the agenda its read gives, and two cards beside the issues. */
  function withAgenda(): StandupResponse {
    const data = withWork(responseFor("friday"));
    data.suggestion = {
      ref: "#101",
      number: 101,
      id: null,
      kind: "issue",
      shape: "delegate",
      sentence: "",
      command: "StartWork 101",
      line: "",
    };
    data.agenda = {
      moved: [
        tile({
          ref: "#107",
          number: 107,
          title: "Port the cast atoms",
          url: `${U}107`,
          day: "2026-10-01",
        }),
        tile({
          ref: "Q3R9",
          id: "Q3R9",
          kind: "card",
          title: "Photo import",
          lane: "Done",
          day: "2026-10-01",
          path: "archive/TaskQ3R9-photo-import.prompt.md",
        }),
      ],
      waiting: [
        tile({
          ref: "#101",
          number: 101,
          title: "Build the foyer counts",
          url: `${U}101`,
          day: "2026-09-28",
        }),
        tile({
          ref: "K7M2",
          id: "K7M2",
          kind: "card",
          title: "Wire the board",
          lane: "Active",
          day: "2026-09-30",
          file: "TaskK7M2-wire-the-board.prompt.md",
          cover: "/api/assets/toolkit/k7m2/cover.png",
          checked: 1,
          total: 2,
          progress: "1/2",
        }),
        tile({
          ref: "#104",
          number: 104,
          title: "Verify the Studio tab draws on the PC",
          url: `${U}104`,
          day: "2026-09-25",
          review: true,
        }),
        tile({
          ref: "139",
          id: "139",
          kind: "card",
          title: "Write the docs",
          lane: "Code Review",
          day: "",
          file: "139-write-the-docs.prompt.md",
          review: true,
        }),
      ],
    };
    return data;
  }
  const group = (key: string) => {
    const el = document.querySelector(`[data-agenda-group="${key}"]`);
    if (!el) throw new Error(`no group ${key}`);
    return el as HTMLElement;
  };
  const ACTION = /Work it now|Review it/;
  const cards = (key: string) =>
    Array.from(group(key).querySelectorAll("[data-agenda-card]")) as HTMLElement[];

  beforeEach(() => {
    // A fresh browser: nothing stored, so the page opens where it opens by default.
    localStorage.clear();
    startWork.mockClear();
  });

  it("a fresh page opens on the Agenda: the first tab, its one sentence, and no text", () => {
    answer = { data: withAgenda() };
    render(<StandupPage />);
    const tabs = screen.getAllByRole("tab");
    expect(tabs[0]).toBe(screen.getByRole("tab", { name: "Agenda" }));
    expect(tabs[0].getAttribute("aria-selected")).toBe("true");
    expect(screen.getByTestId("agenda-sentence").textContent).toBe(
      "Here you can see the work items you can in fact kick off now, with the Work it now button.",
    );
    expect(AGENDA_SENTENCE).toBe(screen.getByTestId("agenda-sentence").textContent);
    // The text is the three text tabs', never the Agenda's; the brief goes with it.
    expect(screen.queryByTestId("standup-text")).toBeNull();
    expect(screen.queryByTestId("standup-brief")).toBeNull();
    expect(screen.queryByRole("button", { name: /Show as list/ })).toBeNull();
  });

  it("two lanes: Since the window's day, then the queue's heading -- what moved has no action", () => {
    answer = { data: withAgenda() };
    render(<StandupPage />);
    expect(within(group("moved")).getByRole("heading", { level: 2 }).textContent).toBe(
      "Since Thursday 1 October",
    );
    expect(within(group("waiting")).getByRole("heading", { level: 2 }).textContent).toBe(
      RITUALS.text.queueHeading,
    );
    expect(cards("moved").map((c) => c.dataset.agendaCard)).toEqual(["#107", "Q3R9"]);
    // No action: a ref opens its popover, and nothing else on the tile is a button or a link out.
    for (const c of cards("moved")) {
      expect(within(c).queryByRole("button", { name: ACTION })).toBeNull();
      expect(within(c).queryByRole("link", { name: ACTION })).toBeNull();
    }
  });

  it("each waiting tile carries one button, the suggestion's pick first: Work it now, or Review it", () => {
    const data = withAgenda();
    answer = { data };
    render(<StandupPage />);
    const waiting = cards("waiting");
    expect(waiting.map((c) => c.dataset.agendaCard)).toEqual(["#101", "K7M2", "#104", "139"]);
    expect(waiting[0].dataset.agendaCard).toBe(data.suggestion?.ref);
    const actions = waiting.map((c) =>
      [...within(c).queryAllByRole("button"), ...within(c).queryAllByRole("link")]
        .filter((b) => /Work it now|Review it/.test(b.textContent ?? ""))
        .map((b) => b.textContent),
    );
    expect(actions).toEqual([["Work it now"], ["Work it now"], ["Review it"], ["Review it"]]);
    // A card's title opens the card; the Board's Start work words are not here.
    expect(screen.queryByRole("button", { name: /Start work/ })).toBeNull();
  });

  it("no Yesterday or Today words and no lane badge: each tile says one fact, with a long date", () => {
    answer = { data: withAgenda() };
    render(<StandupPage />);
    const agenda = screen.getByTestId("agenda");
    expect(agenda.textContent).not.toMatch(/yesterday|today|tomorrow/i);
    const facts = Array.from(agenda.querySelectorAll("[data-agenda-fact]")).map(
      (f) => f.textContent,
    );
    expect(facts).toEqual([
      "Closed Thursday 1 October",
      "Archived Thursday 1 October",
      "Open since Monday 28 September",
      "Active since Wednesday 30 September",
      "Open since Friday 25 September",
      "In review",
    ]);
    // The lane is not drawn as a badge: "Code Review" and "Active" appear only inside a fact.
    expect(agenda.textContent).not.toContain("Code Review");
  });

  it("a card's tile borrows the board's face -- its cover and its progress; an issue's has neither", () => {
    answer = { data: withAgenda() };
    render(<StandupPage />);
    const k7 = cards("waiting")[1];
    expect(k7.querySelector("[data-card-cover]")).not.toBeNull();
    expect(
      within(k7).getByRole("progressbar", {
        name: "Wire the board: 1 of 2 checklist items completed",
      }),
    ).toBeTruthy();
    const issue = cards("waiting")[0];
    expect(issue.querySelector("[data-card-cover]")).toBeNull();
    expect(within(issue).queryByRole("progressbar")).toBeNull();
    // An issue's number opens its popover, as everywhere on the page.
    expect(within(issue).getByRole("link", { name: "#101" }).getAttribute("href")).toBe(`${U}101`);
  });

  it("Work it now opens the same hand-off box: one StartWork call, the number or the card's id", async () => {
    answer = { data: withAgenda() };
    render(<StandupPage />);
    expect(startWork).not.toHaveBeenCalled();
    fireEvent.click(screen.getByRole("button", { name: "Work it now: #101" }));
    expect(await screen.findByTestId("start-work-block")).toBeTruthy();
    expect(startWork).toHaveBeenCalledTimes(1);
    expect(startWork).toHaveBeenCalledWith({ id: "101" });
  });

  it("Work it now on a card starts it by its id", async () => {
    answer = { data: withAgenda() };
    render(<StandupPage />);
    fireEvent.click(screen.getByRole("button", { name: "Work it now: K7M2" }));
    await screen.findByTestId("start-work-block");
    expect(startWork).toHaveBeenCalledWith({ id: "K7M2" });
  });

  it("Review it opens a card's page, or a walked issue on the tracker", () => {
    answer = { data: withAgenda() };
    render(<StandupPage />);
    expect(screen.getByRole("link", { name: "Review it: #104" }).getAttribute("href")).toBe(
      `${U}104`,
    );
    fireEvent.click(screen.getByRole("button", { name: "Review it: 139" }));
    expect(screen.getByText("card page")).toBeTruthy();
  });

  it("cards by default; the list is the same two groups as rows with the same one button, remembered", () => {
    const data = withAgenda();
    answer = { data };
    const first = render(<StandupPage />);
    expect(screen.getByTestId("agenda").dataset.view).toBe("cards");
    expect(screen.getByRole("button", { name: "Cards" }).getAttribute("aria-pressed")).toBe("true");
    fireEvent.click(screen.getByRole("button", { name: "List" }));
    expect(localStorage.getItem(AGENDA_VIEW_KEY)).toBe("list");
    const rows = (key: string) =>
      Array.from(group(key).querySelectorAll("[data-agenda-row]")).map(
        (r) => (r as HTMLElement).dataset.agendaRow,
      );
    expect(rows("moved")).toEqual(["#107", "Q3R9"]);
    expect(rows("waiting")).toEqual(["#101", "K7M2", "#104", "139"]);
    // Stated, not implied: a list drawn without bullets loses its role in Safari.
    for (const key of ["moved", "waiting"])
      expect(group(key).querySelector("ul")!.getAttribute("role")).toBe("list");
    expect(within(group("moved")).queryByRole("button", { name: ACTION })).toBeNull();
    expect(screen.getByRole("button", { name: "Work it now: #101" })).toBeTruthy();
    first.unmount();
    render(<StandupPage />);
    expect(screen.getByTestId("agenda").dataset.view).toBe("list");
  });

  it("Copy and Play carry exactly the text they carried before", async () => {
    const data = withAgenda();
    answer = { data };
    const first = render(<StandupPage />);
    // Before the Agenda, a fresh page copied `text` -- the golden's bytes, read from disk.
    await act(async () => {
      fireEvent.click(screen.getByRole("button", { name: "Copy" }));
    });
    expect(copyMock).toHaveBeenLastCalledWith(
      fs.readFileSync(path.join(FIXTURES, "standup-friday.txt"), "utf8"),
    );
    first.unmount();
    // ...and a browser that last read Work or Brief copied that grain, as it still does.
    for (const [g, want] of [
      ["work", data.work!.text],
      ["brief", data.brief],
    ] as const) {
      localStorage.setItem(GRAIN_KEY, g);
      const again = render(<StandupPage />);
      expect(screen.getAllByRole("tab")[0].getAttribute("aria-selected")).toBe("true");
      await act(async () => {
        fireEvent.click(screen.getByRole("button", { name: "Copy" }));
      });
      expect(copyMock).toHaveBeenLastCalledWith(want);
      again.unmount();
    }
    render(<StandupPage />);
    fireEvent.click(screen.getByRole("button", { name: "Play" }));
    expect(screen.getByText("played")).toBeTruthy();
  });

  it("the tab is remembered; an agent that predates the Agenda draws both lanes empty", () => {
    const data = withAgenda();
    delete data.agenda;
    answer = { data };
    const first = render(<StandupPage />);
    expect(group("moved").textContent).toContain("Nothing moved.");
    expect(group("waiting").textContent).toContain(RITUALS.text.queueEmpty);
    fireEvent.click(screen.getByRole("tab", { name: "Detail" }));
    expect(localStorage.getItem(TAB_KEY)).toBe("detail");
    first.unmount();
    render(<StandupPage />);
    expect(shown()).toBe(data.text);
  });
});

describe("the page's three helpers", () => {
  it("splits at the first LF and keeps the rest byte for byte", () => {
    expect(pageTitle("Standup -- Friday 2 October 2026")).toBe("Standup — Friday 2 October 2026");
    // A line in any other shape is shown as given.
    expect(pageTitle("Something else -- here")).toBe("Something else -- here");
    expect(pageTitle("")).toBe("");
    // A line drawn in the UI font: a spaced "--" is an em dash; nothing else changes.
    expect(proseLine("Next: the walk -- 1 on you.")).toBe("Next: the walk — 1 on you.");
    expect(proseLine("a -- b -- c")).toBe("a — b — c");
    expect(proseLine("tkStartWork --launch")).toBe("tkStartWork --launch");
    expect(proseLine("x--y")).toBe("x--y");
    expect(splitHeader("A\n  b\n\nc\n")).toEqual({ header: "A", body: "  b\n\nc\n" });
    expect(splitHeader("only")).toEqual({ header: "only", body: "" });
  });

  it("maps every number the response names, from the queue and every slot", () => {
    const urls = issueUrls(responseFor("friday"));
    expect([...urls.keys()].sort()).toEqual([101, 102, 104, 105, 107]);
  });

  it("links only the numbers it knows, and changes no character", () => {
    const parts = linkIssues("#1 and #2.", new Map([[2, "u"]]));
    expect(parts.filter((p) => typeof p === "string")).toEqual(["#1 and ", "."]);
  });
});

// An issue number opens a Fluent Popover with the issue, not a bare link.
describe("the issue popover", () => {
  /** The one triage read the popovers use: issue 104 is open, sev2, in a milestone; the rest are not listed. */
  const triage = (): TriageResponse =>
    ({
      ceremony: "triage",
      space: "toolkit",
      tracker: { ok: true, reason: "" },
      slots: [],
      severities: [],
      deepWaterLabel: "",
      sizes: [],
      text: "",
      groups: [
        {
          milestone: "Ship the standup",
          open: 1,
          routed: 1,
          unrouted: 0,
          context: "",
          issues: [
            {
              number: 104,
              title: "t",
              url: "u",
              worker: "Fable",
              size: "fable",
              severity: "sev2",
              deepWater: false,
            },
          ],
        },
      ],
    }) as TriageResponse;

  const first = (name: string) => screen.getAllByRole("link", { name })[0];
  const surface = () => screen.getByTestId("issue-popover");

  it("keeps the number's text and the page's textContent verbatim", () => {
    const data = responseFor("friday");
    answer = { data };
    triageAnswer = { data: triage() };
    render(<StandupPage />);
    expect(shown()).toBe(data.text);
    expect(first("#104").textContent).toBe("#104");
  });

  it("a click opens the surface with the title, the worker chip, severity, milestone and state, and does not leave", async () => {
    const data = responseFor("friday");
    answer = { data };
    triageAnswer = { data: triage() };
    render(<StandupPage />);
    expect(screen.queryByTestId("issue-popover")).toBeNull();
    const notPrevented = fireEvent.click(first("#104"));
    // The default (following the href) was prevented: the page is still here.
    expect(notPrevented).toBe(false);
    await waitFor(() => expect(surface()).toBeTruthy());
    const title = data.queue.walk.find((i) => i.number === 104)!.title;
    const text = surface().textContent ?? "";
    expect(text).toContain(title);
    // The blocker item: its chip is the plate that worker wears on the stage, PERSONA (label).
    expect(text).toContain("DEV-HERO (fable)");
    expect(text).toContain("sev2");
    expect(text).toContain("Ship the standup");
    expect(text).toContain("Open");
  });

  it("opens on hover too", async () => {
    answer = { data: responseFor("friday") };
    triageAnswer = { data: triage() };
    render(<StandupPage />);
    fireEvent.mouseEnter(first("#104"));
    await waitFor(() => expect(surface()).toBeTruthy());
  });

  it("puts Open on GitHub last, as the one external link", async () => {
    answer = { data: responseFor("friday") };
    triageAnswer = { data: triage() };
    render(<StandupPage />);
    fireEvent.click(first("#104"));
    await waitFor(() => expect(surface()).toBeTruthy());
    const links = Array.from(surface().querySelectorAll("a"));
    expect(links).toHaveLength(1);
    expect(links[0].textContent).toBe("Open on GitHub");
    expect(links[0].getAttribute("href")).toBe("https://github.com/johnfrog76/toolkit/issues/104");
    expect(links[0].parentElement!.lastElementChild).toBe(links[0]);
  });

  it("shows severity and milestone only when the triage read has the number", async () => {
    answer = { data: responseFor("friday") };
    triageAnswer = { data: triage() };
    render(<StandupPage />);
    // Issue 101 is not in the read: no severity or milestone (its state is its slot's, below).
    fireEvent.click(first("#101"));
    await waitFor(() => expect(surface()).toBeTruthy());
    const text = surface().textContent ?? "";
    expect(text).not.toMatch(/sev\d/);
    expect(text).not.toContain("Ship the standup");
  });

  it("states what the slot says, with or without the triage read", async () => {
    // Friday: issues 102 and 107 are yesterday's; 101 is today's; 104 is walked and a blocker.
    expect(slotState("yesterday")).toBe("Closed");
    for (const k of ["today", "blockers", "walk", "decide", "look"])
      expect(slotState(k)).toBe("Open");
    expect(slotState("elsewhere")).toBeUndefined();
    const facts = issueFacts(responseFor("friday"));
    expect(facts.get(102)?.state).toBe("Closed");
    expect(facts.get(107)?.state).toBe("Closed");
    expect(facts.get(101)?.state).toBe("Open");
    expect(facts.get(104)?.state).toBe("Open");
    // No triage read: no severity or milestone, the state stands.
    answer = { data: responseFor("friday") };
    render(<StandupPage />);
    fireEvent.click(first("#102"));
    await waitFor(() => expect(surface()).toBeTruthy());
    const text = surface().textContent ?? "";
    expect(text).toContain("Closed");
    expect(text).not.toMatch(/sev\d/);
    expect(text).toContain("Open on GitHub");
  });

  it("Escape closes it", async () => {
    answer = { data: responseFor("friday") };
    render(<StandupPage />);
    fireEvent.click(first("#104"));
    await waitFor(() => expect(surface()).toBeTruthy());
    fireEvent.keyDown(surface(), { key: "Escape" });
    await waitFor(() => expect(screen.queryByTestId("issue-popover")).toBeNull());
  });

  it("the chip reads the stage's deal: a kept label its own persona, any other by position, and a worker out today none", () => {
    const data = responseFor("friday");
    expect(issueFacts(data).get(102)?.worker).toBe("AI VIBEMANCER (opus)");
    expect(issueFacts(data).get(104)?.worker).toBe("DEV-HERO (fable)");
    // A label the cast was never named for sits by position, like any other.
    data.workers[0].label = "someone-else";
    data.workers[0].name = "Someone";
    expect(issueFacts(data).get(104)?.worker).toBe("DEV-HERO (someone-else)");
    // Out today (not present): no window on the stage, so no chip; a kept face does not move.
    data.workers[0].present = false;
    const facts = issueFacts(data);
    expect(facts.get(104)?.worker).toBeUndefined();
    expect(facts.get(102)?.worker).toBe("AI VIBEMANCER (opus)");
  });

  it("a card's surface shows its id, title and path, and no external link", async () => {
    const data = responseFor("friday");
    data.source = "cards";
    data.queue = {
      walk: [{ number: null, id: "K7M2", title: "A card", url: "", path: "current/K7M2-a.md" }],
      decide: [],
      look: [],
    };
    data.workers = [];
    data.text = "Standup\n  nothing linked\n";
    // The Agenda names the card by its id, and the id opens the same surface.
    data.agenda = {
      moved: [],
      waiting: [
        {
          ref: "K7M2",
          number: null,
          id: "K7M2",
          kind: "card",
          title: "A card",
          url: "",
          path: "current/K7M2-a.md",
          file: "",
          lane: "Code Review",
          day: "",
          review: true,
          cover: null,
          checked: 0,
          total: 0,
          progress: "--",
        },
      ],
    };
    localStorage.removeItem(TAB_KEY);
    answer = { data };
    render(<StandupPage />);
    fireEvent.click(screen.getByText("K7M2"));
    await waitFor(() => expect(surface()).toBeTruthy());
    expect(surface().textContent).toContain("A card");
    expect(surface().textContent).toContain("current/K7M2-a.md");
    expect(surface().querySelector("a")).toBeNull();
  });
});

// The chair's suggestion (AR-3; docs/modules/solitaire-agile.md, "The suggestion:
// one next move, derived"): the brief's last line, drawn as its own row with its
// action and a dismiss -- per surface, per item, per session, in localStorage.
// The brief is the suggestion table's generated golden, read from disk.
describe("the chair's suggestion", () => {
  const SUGGEST = path.resolve(__dirname, "../../../../Tests/fixtures/suggestion");
  const golden = fs.readFileSync(path.join(SUGGEST, "suggestion-suggested.brief.txt"), "utf8");
  const lines = golden.split("\n").filter(Boolean);
  const first: Suggestion = {
    ref: "#141",
    number: 141,
    id: null,
    kind: "issue",
    shape: "delegate",
    sentence: "#141 is opus-sized and well defined -- send it to the crew?",
    command: "StartWork 141",
    line: lines[lines.length - 1],
  };
  const second: Suggestion = {
    ref: "#150",
    number: 150,
    id: null,
    kind: "issue",
    shape: "route",
    sentence: "#150 is the oldest open sev2 in milestone B and nobody has it -- route it?",
    command: "Route 150 -Assign <me|size>",
    line: "Next: #150 is the oldest open sev2 in milestone B and nobody has it -- route it? (tkRoute 150 -Assign <me|size>)",
  };
  const suggested = (): StandupResponse => ({
    ...responseFor("friday"),
    queue: { walk: [], decide: [], look: [] },
    brief: golden,
    suggestions: [first, second],
    suggestion: first,
  });

  beforeEach(() => {
    sessionStorage.clear();
    resetDismissMemory();
    startWork.mockClear();
  });

  it("draws the Next line as its own row, verbatim, under the rest of the brief", () => {
    answer = { data: suggested() };
    render(<StandupPage />);
    const brief = screen.getByTestId("standup-brief");
    const row = screen.getByTestId("standup-suggestion");
    expect(row.parentElement).toBe(brief);
    // Every other line of the brief, as it came but for the em dash; the last is the row's.
    const drawn = Array.from(brief.children)
      .filter((c) => c !== row)
      .map((c) => c.textContent);
    expect(drawn).toEqual(lines.slice(0, -1).map(proseLine));
    expect(row.textContent).toContain(proseLine(first.line));
    expect(first.line).toBe(
      "Next: #141 is opus-sized and well defined -- send it to the crew? (tkStartWork 141)",
    );
  });

  it("on the Agenda, the row is the first line after the sentence, above the lanes, with no brief", () => {
    localStorage.removeItem(TAB_KEY);
    answer = { data: suggested() };
    render(<StandupPage />);
    const sentence = screen.getByTestId("agenda-sentence");
    const row = screen.getByTestId("standup-suggestion");
    const lanes = screen.getByTestId("agenda");
    expect(row.textContent).toContain(proseLine(first.line));
    const follows = (a: Element, b: Element) =>
      Boolean(a.compareDocumentPosition(b) & Node.DOCUMENT_POSITION_FOLLOWING);
    expect(follows(sentence, row)).toBe(true);
    expect(follows(row, lanes)).toBe(true);
    expect(lanes.contains(row)).toBe(false);
    // The brief's other lines stay on the text tabs.
    expect(screen.queryByTestId("standup-brief")).toBeNull();
    // An unrouted pick, which no lane carries, is named here with its own action.
    fireEvent.click(screen.getByRole("button", { name: "Dismiss the suggestion #141" }));
    expect(screen.getByTestId("standup-suggestion").textContent).toContain(proseLine(second.line));
    expect(screen.getByRole("button", { name: "Open Triage" })).toBeTruthy();
  });

  it("Work it now opens the hand-off box for the suggestion: one StartWork call, the number", async () => {
    answer = { data: suggested() };
    render(<StandupPage />);
    // The row's button says what the Agenda's tiles say.
    expect(screen.getByRole("button", { name: "Work it now: #141" }).textContent).toBe(
      "Work it now",
    );
    expect(screen.queryByRole("button", { name: /Start work/ })).toBeNull();
    fireEvent.click(screen.getByRole("button", { name: "Work it now: #141" }));
    await screen.findByTestId("start-work-block");
    expect(startWork).toHaveBeenCalledTimes(1);
    expect(startWork).toHaveBeenCalledWith({ id: "141" });
  });

  it("a dismiss yields the next, holds for the session, and with none left the line is today's", () => {
    answer = { data: suggested() };
    const { unmount } = render(<StandupPage />);
    fireEvent.click(screen.getByRole("button", { name: "Dismiss the suggestion #141" }));
    expect(screen.getByTestId("standup-suggestion").textContent).toContain(proseLine(second.line));
    // A route's action is Triage, not the hand-off box.
    expect(screen.getByRole("button", { name: "Open Triage" })).toBeTruthy();
    expect(screen.queryByRole("button", { name: "Work it now: #150" })).toBeNull();
    expect(JSON.parse(localStorage.getItem(DISMISS_KEY) ?? "{}").surfaces).toEqual({
      [SURFACE_CHAIR]: ["#141"],
    });
    // The same session, a fresh draw: still dismissed.
    unmount();
    render(<StandupPage />);
    expect(screen.getByTestId("standup-suggestion").textContent).toContain(proseLine(second.line));
    fireEvent.click(screen.getByRole("button", { name: "Dismiss the suggestion #150" }));
    expect(screen.getByTestId("standup-suggestion").textContent).toBe(RITUALS.text.briefNextNone);
    expect(screen.queryByRole("button", { name: /Dismiss the suggestion/ })).toBeNull();
  });

  it("another session starts with nothing dismissed", () => {
    answer = { data: suggested() };
    const { unmount } = render(<StandupPage />);
    fireEvent.click(screen.getByRole("button", { name: "Dismiss the suggestion #141" }));
    unmount();
    sessionStorage.clear();
    resetDismissMemory();
    render(<StandupPage />);
    expect(screen.getByTestId("standup-suggestion").textContent).toContain(proseLine(first.line));
  });

  it("a browser that refuses storage still draws the line, and a dismiss holds on the page", () => {
    const get = jest.spyOn(Storage.prototype, "getItem").mockImplementation(() => {
      throw new Error("SecurityError");
    });
    const set = jest.spyOn(Storage.prototype, "setItem").mockImplementation(() => {
      throw new Error("SecurityError");
    });
    try {
      answer = { data: suggested() };
      render(<StandupPage />);
      // Nothing stored can be read, so the page opens on the Agenda; the row is the text tabs'.
      fireEvent.click(screen.getByRole("tab", { name: "Detail" }));
      expect(screen.getByTestId("standup-suggestion").textContent).toContain(proseLine(first.line));
      fireEvent.click(screen.getByRole("button", { name: "Dismiss the suggestion #141" }));
      expect(screen.getByTestId("standup-suggestion").textContent).toContain(
        proseLine(second.line),
      );
    } finally {
      get.mockRestore();
      set.mockRestore();
    }
  });

  it("the brief grain shows the brief as its body and the suggestion row under it, once", () => {
    localStorage.setItem(GRAIN_KEY, "brief");
    answer = { data: suggested() };
    render(<StandupPage />);
    expect(screen.getByTestId("standup-text").textContent).toBe(
      lines.slice(0, -1).join("\n") + "\n",
    );
    expect(screen.getAllByTestId("standup-suggestion")).toHaveLength(1);
  });

  it("with something waiting, or the switch off, there is no row: the brief is drawn as it came", () => {
    // Friday has walks: the Next line is the queue's, so the suggestion is not standing.
    answer = { data: { ...responseFor("friday"), suggestions: [first], suggestion: first } };
    const { unmount } = render(<StandupPage />);
    expect(screen.queryByTestId("standup-suggestion")).toBeNull();
    unmount();
    const off = fs.readFileSync(path.join(SUGGEST, "suggestion-switched-off.brief.txt"), "utf8");
    answer = { data: { ...suggested(), brief: off, suggestions: [], suggestion: null } };
    render(<StandupPage />);
    expect(screen.queryByTestId("standup-suggestion")).toBeNull();
    expect(chairSuggestion(suggested(), ["#141", "#150"])).toEqual({
      standing: true,
      current: null,
    });
  });
});

describe("the PM Corner", () => {
  // The joined fill, the suggestion and the Corner, as the agent rendered them
  // (Tests/fixtures/rituals/corner.json's many-left and reached briefs, generated).
  const brief = (name: string) =>
    fs.readFileSync(path.join(FIXTURES, `corner-${name}.brief.txt`), "utf8");
  const lastTwo = (text: string) => text.split("\n").filter(Boolean).slice(-2);
  const withCorner = (name: string, corner: Corner): StandupResponse => {
    const [next] = lastTwo(brief(name));
    const sug: Suggestion = {
      ref: "#5",
      number: 5,
      id: null,
      kind: "issue",
      shape: "delegate",
      sentence: "",
      command: "StartWork 5",
      line: next,
    };
    return {
      ...responseFor("friday"),
      queue: { walk: [], decide: [], look: [] },
      space: "widgets",
      brief: brief(name),
      suggestions: [sug],
      suggestion: sug,
      corner,
    };
  };
  const many: Corner = {
    shape: "manyLeft",
    milestone: "B",
    remaining: 3,
    ref: "#5",
    number: 5,
    id: null,
    kind: "issue",
    noun: "issues",
    line: "3 more issues to get milestone B - start #5 now",
    command: "StartWork 5",
    brief: lastTwo(brief("many-left"))[1],
  };
  const reached: Corner = {
    ...many,
    shape: "reached",
    remaining: 0,
    ref: "",
    number: null,
    noun: "",
    line: "milestone B reached",
    command: "",
    brief: lastTwo(brief("reached"))[1],
  };

  beforeEach(() => {
    sessionStorage.clear();
    resetDismissMemory();
    resetCelebrateMemory();
    startWork.mockClear();
  });

  it("sits at the head of the page, the line as a sentence, and the brief below stops above its line", async () => {
    answer = { data: withCorner("many-left", many) };
    render(<StandupPage />);
    const corner = await screen.findByTestId("pm-corner");
    expect(corner.textContent).toContain("3 more issues to get milestone B — start #5 now.");
    // It comes before the standup's card.
    expect(
      corner.compareDocumentPosition(screen.getByTestId("standup-text")) &
        Node.DOCUMENT_POSITION_FOLLOWING,
    ).toBeTruthy();
    const drawn = screen.getByTestId("standup-brief").textContent ?? "";
    expect(drawn).not.toContain("Corner:");
    // The suggestion still stands: the Next line is the one above the Corner's.
    expect(screen.getByTestId("standup-suggestion").textContent).toContain(
      "Next: #5 is opus-sized",
    );
  });

  it("the chevron opens the same hand-off box: one StartWork call for the pick", async () => {
    answer = { data: withCorner("many-left", many) };
    render(<StandupPage />);
    const corner = await screen.findByTestId("pm-corner");
    fireEvent.click(within(corner).getByRole("button", { name: "Work it now: #5" }));
    await screen.findByTestId("start-work-block");
    expect(startWork).toHaveBeenCalledTimes(1);
    expect(startWork).toHaveBeenCalledWith({ id: "5" });
  });

  it("the brief grain's body stops above the Corner's line too; Copy copies the brief as it came", async () => {
    localStorage.setItem(GRAIN_KEY, "brief");
    const data = withCorner("many-left", many);
    answer = { data };
    render(<StandupPage />);
    await screen.findByTestId("pm-corner");
    expect(screen.getByTestId("standup-text").textContent).not.toContain("Corner:");
    await act(async () => {
      fireEvent.click(screen.getByRole("button", { name: "Copy" }));
    });
    expect(copyMock).toHaveBeenCalledWith(data.brief);
  });

  it("reached: the line and 'see Releases', and the standup never throws confetti", async () => {
    answer = { data: withCorner("reached", reached) };
    const { unmount } = render(<StandupPage />);
    const corner = await screen.findByTestId("pm-corner");
    expect(corner.textContent).toBe("Milestone B reached: see Releases.");
    expect(within(corner).getByRole("link", { name: "see Releases" })).toBeTruthy();
    expect(screen.queryByTestId("confetti")).toBeNull();
    // Reached has no chevron: nothing left to start in B.
    expect(within(corner).queryByRole("button")).toBeNull();
    unmount();
    render(<StandupPage />);
    expect((await screen.findByTestId("pm-corner")).textContent).toContain("Milestone B reached");
    expect(screen.queryByTestId("confetti")).toBeNull();
  });

  it("no Corner on the response -- the switch off, an Azure DevOps Space, an older agent -- draws none", () => {
    answer = { data: responseFor("friday") };
    render(<StandupPage />);
    expect(screen.queryByTestId("pm-corner")).toBeNull();
  });
});
