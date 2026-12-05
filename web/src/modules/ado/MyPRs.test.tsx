import { render, screen, within } from "@testing-library/react";
import { MyPRs } from "./MyPRs";
import type { PRsResponse } from "./api.ado";
import { SIGN_IN as AZ_SIGN_IN } from "../../shell/consts";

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
  useFetchPrCommentsMutation: () => [jest.fn(), { isLoading: false }],
}));

const SIGN_IN = `Azure DevOps didn't answer. Check you're signed in (\`${AZ_SIGN_IN.azCommand}\`), then refresh.`;

describe("My Pull Requests: a failed read is a failure, an empty answer is empty", () => {
  it("ok false: the error state, the agent's sentence, no tool output", () => {
    prsAnswer = { data: { count: 0, prs: [], reason: SIGN_IN, ok: false } };
    render(<MyPRs />);
    const alert = screen.getByRole("alert");
    expect(within(alert).getByText("Could not load your pull requests")).toBeTruthy();
    expect(within(alert).getByText(SIGN_IN)).toBeTruthy();
    expect(screen.queryByText("No active pull requests")).toBeNull();
    expect(document.body.textContent).not.toMatch(/repos pr list|exit code/);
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
