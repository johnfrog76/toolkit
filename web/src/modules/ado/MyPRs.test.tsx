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
function renderPrs(path = "/", props: Parameters<typeof MyPRs>[0] = {}) {
  return render(
    <MemoryRouter initialEntries={[path]}>
      <MyPRs {...props} />
      <Where />
    </MemoryRouter>,
  );
}

// My Pull Requests reads /prs as My Work reads /work-items: `ok` false is a
// read that failed, drawn as the panel's error state with the agent's one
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
  it("ok false: the error state, the agent's sentence, no tool output", () => {
    prsAnswer = { data: { count: 0, prs: [], reason: SIGN_IN, ok: false } };
    renderPrs();
    const alert = screen.getByRole("alert");
    expect(within(alert).getByText("Could not load your pull requests")).toBeTruthy();
    // The backtick span is inline code: the words are there, the backticks are not.
    expect(alert.querySelector("code")?.textContent).toBe("some-tool --flag");
    expect(alert.textContent).toContain("a stand-in sentence, then some-tool --flag.");
    expect(alert.textContent).not.toContain("`");
    expect(screen.queryByText("No active pull requests")).toBeNull();
    expect(document.body.textContent).not.toMatch(/repos pr list|exit code/);
  });

  it("ok false: the role filter is disabled, as My Work's is, and no count reads 0", () => {
    prsAnswer = { data: { count: 0, prs: [], reason: SIGN_IN, ok: false } };
    renderPrs();
    expect((screen.getByRole("combobox") as HTMLSelectElement).disabled).toBe(true);
    expect(screen.queryByText("0")).toBeNull();
  });

  it("an agent that did not answer: the filter is disabled and no count reads 0", () => {
    prsAnswer = { error: { status: 500 } };
    renderPrs();
    expect((screen.getByRole("combobox") as HTMLSelectElement).disabled).toBe(true);
    expect(screen.queryByText("0")).toBeNull();
  });

  it("an empty answer keeps its filter and its count", () => {
    prsAnswer = { data: { count: 0, prs: [], reason: null, ok: true } };
    renderPrs();
    expect((screen.getByRole("combobox") as HTMLSelectElement).disabled).toBe(false);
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

// The role dropdown names its axis: "All roles", never a bare "All".
describe("My Pull Requests' role dropdown", () => {
  it("reads Needs you, Author, Reviewer, All roles, and opens on Needs you", () => {
    prsAnswer = { data: { count: 0, prs: [], reason: null, ok: true } };
    renderPrs();
    const select = screen.getByRole("combobox", { name: "Role" }) as HTMLSelectElement;
    expect(Array.from(select.options).map((o) => [o.value, o.textContent])).toEqual([
      ["NeedsYou", "Needs you"],
      ["Author", "Author"],
      ["Reviewer", "Reviewer"],
      ["All", "All roles"],
    ]);
    expect(select.value).toBe("NeedsYou");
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
    expect(screen.getByText("3")).toBeTruthy();
  });

  it("All roles is one choice away, and the choice is the address's", () => {
    prsAnswer = answer(MIXED);
    renderPrs();
    fireEvent.change(screen.getByRole("combobox", { name: "Role" }), { target: { value: "All" } });
    expect(titles()).toHaveLength(5);
    expect(screen.getByTestId("where").textContent).toBe("/?prRole=All");
  });

  it("a changed choice survives a reload: the address is read back", () => {
    prsAnswer = answer(MIXED);
    renderPrs("/?prRole=Author");
    expect((screen.getByRole("combobox", { name: "Role" }) as HTMLSelectElement).value).toBe(
      "Author",
    );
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

  it("Show all roles sets the dropdown and leaves the focus on it", async () => {
    prsAnswer = answer(QUIET);
    renderPrs();
    await act(async () => {
      fireEvent.click(screen.getByRole("button", { name: "Show all roles" }));
      await new Promise((r) => requestAnimationFrame(() => r(null)));
    });
    const select = screen.getByRole("combobox", { name: "Role" }) as HTMLSelectElement;
    expect(select.value).toBe("All");
    expect(titles()).toHaveLength(3);
    expect(document.activeElement).toBe(select);
  });
});

// The project filter, not the role, emptied the list: the filter's own state, as
// before, never "Nothing needs you" with nothing behind it.
describe("My Pull Requests: a project filter that empties Needs you", () => {
  it("is the filter's state, with what it hid", () => {
    prsAnswer = answer([pr(1, { role: "Reviewer", my_vote: 0 }), pr(2, { my_vote: 10 })]);
    renderPrs("/", { activeRepo: "Elsewhere" });
    expect(screen.getByText("No matching pull requests")).toBeTruthy();
    expect(screen.getByText("2 hidden by the filter.")).toBeTruthy();
    expect(screen.queryByText("Nothing needs you right now")).toBeNull();
    expect(screen.queryByRole("button", { name: "Show all roles" })).toBeNull();
  });
});
