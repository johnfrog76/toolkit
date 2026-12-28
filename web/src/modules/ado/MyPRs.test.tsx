import { act, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import { MemoryRouter, useLocation } from "react-router";
import { MyPRs } from "./MyPRs";
import { buttonClassFor } from "./fluentAppearance.testUtil";
import type { PRInfo, PRsResponse } from "./api.ado";

function Where() {
  const loc = useLocation();
  return <div data-testid="where">{loc.pathname + loc.search}</div>;
}

/** The panel at an address: its role choice is the address's. */
/** The page's bar, as far as a panel's Show all reaches it: the Filters button the focus
 *  goes to (shared/FilterBar.tsx's focusFilterButton). */
function BarStub() {
  return (
    <div data-filter-bar="">
      <button type="button" data-filter-button="">
        Filters
      </button>
    </div>
  );
}

function renderPrs(path = "/", props: Parameters<typeof MyPRs>[0] = {}) {
  return render(
    <MemoryRouter initialEntries={[path]}>
      <BarStub />
      <MyPRs {...props} />
      <Where />
    </MemoryRouter>,
  );
}

// My Pull Requests reads /prs as My Work reads /work-items: `ok` false is a
// read that failed, drawn as unanswered, a polite status with the agent's one
// sentence; an answer with nothing in it is the plain empty state.
let prsAnswer: { data?: PRsResponse; error?: unknown } = { data: { count: 0, prs: [] } };
jest.mock("./api.ado", () => ({
  useGetPrsQuery: () => ({
    isLoading: false,
    isFetching: false,
    error: undefined,
    ...prsAnswer,
    refetch: jest.fn(),
  }),
  useFetchPrCommentsMutation: () => [fetchComments, { isLoading: false }],
}));
const fetchComments = jest.fn(() => ({ unwrap: () => Promise.resolve({}) }));

// The agent's sentence is the agent's; the panel draws whatever it says.
const SIGN_IN = "The tracker did not answer: a stand-in sentence, then `some-tool --flag`.";

describe("My Pull Requests: a failed read is a failure, an empty answer is empty", () => {
  it("ok false: a status, not an alert, the agent's sentence, no tool output", () => {
    prsAnswer = { data: { count: 0, prs: [], reason: SIGN_IN, ok: false } };
    renderPrs();
    expect(screen.queryByRole("alert")).toBeNull();
    const state = screen.getByRole("status");
    expect(within(state).getByText("Could not load your pull requests")).toBeTruthy();
    // The backtick span is inline code: the words are there, the backticks are not.
    expect(state.querySelector("code")?.textContent).toBe("some-tool --flag");
    expect(state.textContent).toContain("a stand-in sentence, then some-tool --flag.");
    expect(state.textContent).not.toContain("`");
    expect(screen.queryByText("No active pull requests")).toBeNull();
    expect(document.body.textContent).not.toMatch(/repos pr list|exit code/);
  });

  it("ok false: no count reads 0", () => {
    prsAnswer = { data: { count: 0, prs: [], reason: SIGN_IN, ok: false } };
    renderPrs();
    expect(screen.queryByText("0")).toBeNull();
  });

  it("no address to ask: the plain empty state, neither an alert nor a status", () => {
    prsAnswer = { error: { status: 503 } };
    renderPrs();
    expect(screen.getByText("Azure DevOps is not set up")).toBeTruthy();
    expect(screen.queryByRole("alert")).toBeNull();
    expect(screen.queryByRole("status")).toBeNull();
  });

  it("an agent that did not answer is still announced as an alert", () => {
    prsAnswer = { error: { status: 500 } };
    renderPrs();
    expect(
      within(screen.getByRole("alert")).getByText("Could not load your pull requests"),
    ).toBeTruthy();
  });

  it("an agent that did not answer: no count reads 0", () => {
    prsAnswer = { error: { status: 500 } };
    renderPrs();
    expect(screen.queryByText("0")).toBeNull();
  });

  it("an empty answer keeps its count", () => {
    prsAnswer = { data: { count: 0, prs: [], reason: null, ok: true } };
    renderPrs();
    expect(screen.getByText("0")).toBeTruthy();
  });

  it("an empty answer: the plain empty state, no error tone", () => {
    prsAnswer = { data: { count: 0, prs: [], reason: null, ok: true } };
    renderPrs();
    expect(screen.getByText("No active pull requests")).toBeTruthy();
    expect(
      screen.getByText("Ones you open, and ones waiting on your review, show up here."),
    ).toBeTruthy();
    expect(screen.queryByRole("alert")).toBeNull();
  });

  it("an agent that predates ok: a stated reason stays under the empty state", () => {
    const why = "No identity: set `email` in config.local.json.";
    prsAnswer = { data: { count: 0, prs: [], reason: why } };
    renderPrs();
    expect(screen.getByText("No active pull requests")).toBeTruthy();
    expect(screen.getByText(why)).toBeTruthy();
    expect(screen.queryByRole("alert")).toBeNull();
  });
});

// A Space whose first project is boards-only (hasRepo: false) has no repository
// there to read, so "Fetch PR comments" says where the pull request lives: the
// row's own project and repository travel with its number.
describe("My Pull Requests: Fetch PR comments names the row's project and repository", () => {
  it("sends the number with -Project and -Repository from the row", async () => {
    fetchComments.mockClear();
    prsAnswer = {
      data: {
        count: 1,
        ok: true,
        reason: null,
        prs: [
          {
            pull_request_id: 42,
            title: "Widget fix",
            role: "Author",
            project: "Web",
            repo: "web",
            created: "2026-10-01",
            source_branch: "you/42-widget-fix",
            target_branch: "main",
            url: "https://dev.azure.com/<org>/Web/_git/web/pullrequest/42",
          },
        ],
      },
    };
    renderPrs("/?prRole=All");
    fireEvent.click(screen.getByRole("button", { name: "Actions for Widget fix" }));
    fireEvent.click(await screen.findByRole("menuitem", { name: /Fetch PR comments/ }));
    await waitFor(() => expect(fetchComments).toHaveBeenCalledTimes(1));
    expect(fetchComments).toHaveBeenCalledWith({
      pullRequestId: 42,
      project: "Web",
      repository: "web",
    });
  });
});

// The role is the page's bar's (PR role): the panel has no dropdown of its own.
describe("My Pull Requests' role", () => {
  it("has no dropdown in the panel", () => {
    prsAnswer = { data: { count: 0, prs: [], reason: null, ok: true } };
    renderPrs();
    expect(screen.queryByRole("combobox")).toBeNull();
  });
});

const pr = (id: number, over: Partial<PRInfo>): PRInfo => ({
  pull_request_id: id,
  title: `PR ${id}`,
  role: "Reviewer",
  project: "Web",
  repo: "web",
  created: "2026-12-01",
  source_branch: `you/${id}`,
  target_branch: "main",
  url: `https://dev.azure.com/o/Web/_git/web/pullrequest/${id}`,
  reviewers: [],
  my_vote: 0,
  open_threads: null,
  ...over,
});
const answer = (prs: PRInfo[]) => ({ data: { count: prs.length, prs, reason: null, ok: true } });
const titles = () => screen.queryAllByText(/^PR \d+$/).map((el) => el.textContent);

describe("My Pull Requests opens on Needs you", () => {
  const MIXED = [
    pr(1, { role: "Reviewer", my_vote: 0 }),
    pr(2, { role: "Reviewer", my_vote: 10 }),
    pr(3, { role: "Author", my_vote: null, open_threads: 2 }),
    pr(4, {
      role: "Author",
      my_vote: null,
      reviewers: [{ name: "R", unique_name: "r", vote: -5 }],
    }),
    pr(5, { role: "Author", my_vote: null, open_threads: null }),
  ];

  it("lists what needs you, and nothing you have approved", () => {
    prsAnswer = answer(MIXED);
    renderPrs();
    expect(titles()).toEqual(["PR 1", "PR 3", "PR 4"]);
    // The header's count says it is narrowed: "3 of 5".
    expect(screen.getByText("3 of 5")).toBeTruthy();
  });

  it("All roles from the address: every pull request, the number alone", () => {
    prsAnswer = answer(MIXED);
    renderPrs("/?prRole=All");
    expect(titles()).toHaveLength(5);
    expect(screen.getByText("5")).toBeTruthy();
  });

  it("a changed choice survives a reload: the address is read back", () => {
    prsAnswer = answer(MIXED);
    renderPrs("/?prRole=Author");
    expect(titles()).toEqual(["PR 3", "PR 4", "PR 5"]);
  });

  it("says at the list's foot which of yours it could not count, quietly", () => {
    prsAnswer = answer(MIXED);
    renderPrs();
    const line = screen.getByText(
      "Open threads aren't counted on 1 of your pull requests: its comments haven't been fetched.",
    );
    expect(line).toBeTruthy();
    expect(screen.queryByRole("alert")).toBeNull();
  });

  it("no line when every one of yours was counted, and none under another role", () => {
    prsAnswer = answer(MIXED.slice(0, 4));
    renderPrs();
    expect(screen.queryByText(/aren't counted/)).toBeNull();
    prsAnswer = answer(MIXED);
    renderPrs("/?prRole=All");
    expect(screen.queryByText(/aren't counted/)).toBeNull();
  });
});

describe("My Pull Requests: nothing needs you", () => {
  const QUIET = [
    pr(2, { role: "Reviewer", my_vote: 10 }),
    pr(5, { role: "Author", my_vote: null, open_threads: null }),
    pr(6, { role: "Author", my_vote: null, open_threads: null }),
  ];

  it("says so, how many are in All roles, and what was not counted", () => {
    prsAnswer = answer(QUIET);
    renderPrs();
    expect(screen.getByText("Nothing needs you right now")).toBeTruthy();
    const count = screen.getByText("3 pull requests across all roles.");
    const button = screen.getByRole("button", { name: "Show all roles" });
    const note = screen.getByText(
      "Open threads aren't counted on 2 of your pull requests: their comments haven't been fetched.",
    );
    // Title, count, the button, then the note as its own paragraph.
    const title = screen.getByText("Nothing needs you right now");
    const after = (a: Element, b: Element) =>
      !!(a.compareDocumentPosition(b) & Node.DOCUMENT_POSITION_FOLLOWING);
    expect(after(title, count) && after(count, button) && after(button, note)).toBe(true);
    expect(note.tagName).toBe("P");
    expect(button.className).toBe(buttonClassFor({ appearance: "outline", size: "small" }));
    expect(screen.queryByRole("alert")).toBeNull();
  });

  it("one pull request is singular", () => {
    prsAnswer = answer([pr(2, { role: "Reviewer", my_vote: 10 })]);
    renderPrs();
    expect(screen.getByText("1 pull request across all roles.")).toBeTruthy();
  });

  it("Show all roles sets the PR role to All roles, in the address", async () => {
    prsAnswer = answer(QUIET);
    renderPrs();
    await act(async () => {
      fireEvent.click(screen.getByRole("button", { name: "Show all roles" }));
      await new Promise((r) => requestAnimationFrame(() => r(null)));
    });
    expect(screen.getByTestId("where").textContent).toBe("/?prRole=All");
    expect(titles()).toHaveLength(3);
    // The button that was clicked is gone; the focus is on the bar's Filters button.
    expect(document.activeElement).toBe(screen.getByRole("button", { name: "Filters" }));
  });
});

// The project filter, not the role, emptied the list: the filter's own state, as
// before, never "Nothing needs you" with nothing behind it.
describe("My Pull Requests: a project filter that empties Needs you", () => {
  it("is the filter's state, with what it hid", () => {
    prsAnswer = answer([pr(1, { role: "Reviewer", my_vote: 0 }), pr(2, { my_vote: 10 })]);
    renderPrs("/", { activeRepo: "Elsewhere" });
    // Both hide a row: the project hides both, Needs you the one waiting on nobody.
    expect(
      screen.getByText('No pull requests with Project "Elsewhere" and PR role "Needs you"'),
    ).toBeTruthy();
    expect(screen.getByText("2 hidden by the filters.")).toBeTruthy();
    expect(screen.queryByText("Nothing needs you right now")).toBeNull();
    expect(screen.queryByRole("button", { name: "Show all roles" })).toBeNull();
  });
});

// One project answered with rows and another did not: the rows are real, and one
// quiet line under the list names the project that did not answer -- neutral, not
// the error tone. Every project answering draws no line; none answering is still
// the failed-read state.
describe("My Pull Requests: rows beside a project that did not answer", () => {
  const ROWS = [pr(1, { role: "Reviewer", my_vote: 0, project: "One" })];

  it("the rows, and one quiet line naming the project", () => {
    prsAnswer = { data: { ...answer(ROWS).data, unanswered: ["Two"] } };
    renderPrs();
    expect(titles()).toEqual(["PR 1"]);
    expect(screen.getByText("Two didn't answer; its pull requests aren't shown.")).toBeTruthy();
    expect(screen.queryByRole("alert")).toBeNull();
  });

  it("names each project once, the last joined by and", () => {
    prsAnswer = { data: { ...answer(ROWS).data, unanswered: ["Two", "Three", "Four"] } };
    renderPrs();
    expect(
      screen.getByText("Two, Three and Four didn't answer; their pull requests aren't shown."),
    ).toBeTruthy();
  });

  it("stays when a filter hides every row that loaded", () => {
    prsAnswer = { data: { ...answer(ROWS).data, unanswered: ["Two"] } };
    renderPrs("/", { activeRepo: "Elsewhere" });
    // Only the project hides the row: it waits on you, so Needs you keeps it.
    expect(screen.getByText('No pull requests with Project "Elsewhere"')).toBeTruthy();
    expect(screen.getByText("Two didn't answer; its pull requests aren't shown.")).toBeTruthy();
  });

  it("heads the notes under the list: what is missing, then what was not counted", () => {
    prsAnswer = {
      data: {
        ...answer([
          pr(1, { role: "Reviewer", my_vote: 0, project: "One" }),
          pr(5, { role: "Author", my_vote: null, open_threads: null, project: "One" }),
        ]).data,
        unanswered: ["Two"],
      },
    };
    renderPrs();
    const missing = screen.getByText("Two didn't answer; its pull requests aren't shown.");
    const uncounted = screen.getByText(/Open threads aren't counted/);
    // Drawn once, and before the open-threads note in reading order.
    expect(screen.getAllByText(/didn't answer;/)).toHaveLength(1);
    expect(
      missing.compareDocumentPosition(uncounted) & Node.DOCUMENT_POSITION_FOLLOWING,
    ).toBeTruthy();
  });

  it("every project answering: no line", () => {
    prsAnswer = { data: { ...answer(ROWS).data, unanswered: [] } };
    renderPrs();
    expect(document.body.textContent).not.toMatch(/didn't answer/);
  });

  it("no project answered: the failed-read state, unchanged, and no line", () => {
    prsAnswer = {
      data: { count: 0, prs: [], reason: SIGN_IN, ok: false, unanswered: ["One", "Two"] },
    };
    renderPrs();
    expect(screen.queryByRole("alert")).toBeNull();
    expect(
      within(screen.getByRole("status")).getByText("Could not load your pull requests"),
    ).toBeTruthy();
    expect(document.body.textContent).not.toMatch(/didn't answer;/);
  });
});
