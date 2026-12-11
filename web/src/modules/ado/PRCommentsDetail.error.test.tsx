import { fireEvent, render, screen } from "@testing-library/react";
import { MemoryRouter, Route, Routes } from "react-router";
import { rulesOf } from "../../shell/kinds/panelShapeAssert";
import { PRCommentsDetail } from "./PRCommentsDetail";

// A comments page that could not read its card has lost nothing: the next load
// will most likely work. It is drawn in the unread tone the other panels use --
// announced, with the error icon, and no danger colour -- and it says what could
// not be loaded rather than naming an HTTP status.
jest.mock("react-markdown", () => ({
  __esModule: true,
  default: ({ children }: { children: string }) => <div>{children}</div>,
}));
jest.mock("remark-gfm", () => ({ __esModule: true, default: () => null }));
jest.mock("./logError", () => ({ logWebError: jest.fn() }));
jest.mock("../../shell/api", () => ({
  useGetEnvQuery: () => ({ data: { anthropicConfigured: false }, isLoading: false }),
}));
const refetch = jest.fn();
const failure: { error: unknown } = { error: undefined };
jest.mock("./api.ado", () => ({
  useGetPrCommentDetailQuery: () => ({
    data: undefined,
    isLoading: false,
    isError: true,
    error: failure.error,
    isFetching: false,
    refetch,
  }),
  useRunCommandMutation: () => [jest.fn()],
  useSuggestReplyMutation: () => [jest.fn()],
}));

const open = () =>
  render(
    <MemoryRouter initialEntries={["/pr-comments/Task1-card.prompt.md"]}>
      <Routes>
        <Route path="/pr-comments/:filename" element={<PRCommentsDetail hideGuide />} />
      </Routes>
    </MemoryRouter>,
  );

const RED = /colorPaletteRed(Foreground|Background)\d/;
const anyRed = (root: Element) =>
  [root, ...Array.from(root.querySelectorAll("*"))].some((el) => RED.test(rulesOf(el)));

afterEach(() => refetch.mockClear());

describe("the PR comments page when its card could not be read", () => {
  const CASES: { name: string; error: unknown; detail: string }[] = [
    {
      name: "the agent gave a reason",
      error: { status: 500, data: { detail: "The card's PR URL could not be read." } },
      detail: "The card's PR URL could not be read.",
    },
    {
      name: "the agent answered with no reason",
      error: { status: 500, data: "Internal Server Error" },
      detail: "The agent did not answer. Nothing was read.",
    },
    {
      name: "the agent did not answer",
      error: { status: "FETCH_ERROR", error: "TypeError: Failed to fetch" },
      detail: "The agent did not answer. Nothing was read.",
    },
  ];

  it.each(CASES)("$name: announced, unread, never red", ({ error, detail }) => {
    failure.error = error;
    const { container } = open();
    const alert = screen.getByRole("alert");
    expect(alert.textContent).toContain("Could not load the review comments");
    expect(alert.textContent).toContain(detail);
    expect(container.textContent).not.toMatch(/API error|Failed to load/);
    expect(anyRed(container)).toBe(false);
  });

  it("offers the load again", () => {
    failure.error = { status: 500, data: { detail: "Busy." } };
    open();
    fireEvent.click(screen.getByRole("button", { name: "Try again" }));
    expect(refetch).toHaveBeenCalled();
  });
});
