import { fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import { MyPRs } from "./MyPRs";
import type { PRsResponse } from "./api.ado";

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
    render(<MyPRs />);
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
    render(<MyPRs />);
    expect((screen.getByRole("combobox") as HTMLSelectElement).disabled).toBe(true);
    expect(screen.queryByText("0")).toBeNull();
  });

  it("an agent that did not answer: the filter is disabled and no count reads 0", () => {
    prsAnswer = { error: { status: 500 } };
    render(<MyPRs />);
    expect((screen.getByRole("combobox") as HTMLSelectElement).disabled).toBe(true);
    expect(screen.queryByText("0")).toBeNull();
  });

  it("an empty answer keeps its filter and its count", () => {
    prsAnswer = { data: { count: 0, prs: [], reason: null, ok: true } };
    render(<MyPRs />);
    expect((screen.getByRole("combobox") as HTMLSelectElement).disabled).toBe(false);
    expect(screen.getByText("0")).toBeTruthy();
  });

  it("an empty answer: the plain empty state, no error tone", () => {
    prsAnswer = { data: { count: 0, prs: [], reason: null, ok: true } };
    render(<MyPRs />);
    expect(screen.getByText("No active pull requests")).toBeTruthy();
    expect(
      screen.getByText("Ones you open, and ones waiting on your review, show up here."),
    ).toBeTruthy();
    expect(screen.queryByRole("alert")).toBeNull();
  });

  it("an agent that predates ok: a stated reason stays under the empty state", () => {
    const why = "No identity: set `email` in config.local.json.";
    prsAnswer = { data: { count: 0, prs: [], reason: why } };
    render(<MyPRs />);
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
    render(<MyPRs />);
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
  it("reads All roles, Author, Reviewer", () => {
    prsAnswer = { data: { count: 0, prs: [], reason: null, ok: true } };
    render(<MyPRs />);
    const select = screen.getByRole("combobox", { name: "Role" }) as HTMLSelectElement;
    expect(Array.from(select.options).map((o) => [o.value, o.textContent])).toEqual([
      ["All", "All roles"],
      ["Author", "Author"],
      ["Reviewer", "Reviewer"],
    ]);
  });
});
