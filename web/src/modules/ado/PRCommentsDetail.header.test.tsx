import { Badge } from "@fluentui/react-components";
import { fireEvent, render, screen } from "@testing-library/react";
import { MemoryRouter, Route, Routes } from "react-router";
import { fileLineInMeta, fileLineValue } from "../../shared/fileLineValue.testHelper";
import { PRCommentsDetail } from "./PRCommentsDetail";
import type { DetailResponse } from "./api.ado";

// The PR comments page's header: the round's badges, then the shared File line
// holding the card's absolute path on this machine (from the same answer the
// comments came in -- no second request), then the PR and round captions.
const copyText = jest.fn().mockResolvedValue(undefined);
jest.mock("../../shared/copyText", () => ({ copyText: (t: string) => copyText(t) }));
jest.mock("react-markdown", () => ({
  __esModule: true,
  default: ({ children }: { children: string }) => <div>{children}</div>,
}));
jest.mock("remark-gfm", () => ({ __esModule: true, default: () => null }));
jest.mock("./logError", () => ({ logWebError: jest.fn() }));
jest.mock("../../shell/api", () => ({
  useGetEnvQuery: () => ({ data: { anthropicConfigured: false }, isLoading: false }),
}));
const answer: { data: DetailResponse } = {
  data: {
    file: "Task1-card.prompt.md",
    title: "The card",
    pr_id: 77,
    round_num: 2,
    open_count: 0,
    total_count: 0,
    comments: [],
  },
};
const detailQuery = jest.fn();
jest.mock("./api.ado", () => ({
  useGetPrCommentDetailQuery: (...args: unknown[]) => {
    detailQuery(...args);
    return {
      data: answer.data,
      isLoading: false,
      isError: false,
      isFetching: false,
      refetch: jest.fn(),
    };
  },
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

afterEach(() => {
  delete answer.data.file_path;
  copyText.mockClear();
});

describe("the PR comments page header", () => {
  it("reads: the badges, the shared copy control, then the PR and round", async () => {
    answer.data.file_path = "/hub/test/current/Task1-card.prompt.md";
    open();
    expect(screen.getByRole("heading", { level: 1, name: "The card" })).toBeTruthy();
    const button = fileLineInMeta(
      screen.getByText("0 total"),
      screen.getByText("PR 77"),
      "Copy the file path",
    );
    expect(screen.getByText("0 open").compareDocumentPosition(screen.getByText("0 total"))).toBe(
      Node.DOCUMENT_POSITION_FOLLOWING,
    );
    expect(screen.getByText("Round 2")).toBeTruthy();
    expect(await fileLineValue()).toBe("/hub/test/current/Task1-card.prompt.md");
    fireEvent.click(button);
    expect(copyText).toHaveBeenCalledWith("/hub/test/current/Task1-card.prompt.md");
    expect(await screen.findByRole("button", { name: "Copied!" })).toBe(button);
    // One query, the detail itself: the path rides in it.
    expect(new Set(detailQuery.mock.calls.map((c) => JSON.stringify(c[0]))).size).toBe(1);
  });

  it("draws no File line when the answer has no path, as before", () => {
    open();
    expect(screen.getByRole("heading", { level: 1, name: "The card" })).toBeTruthy();
    expect(screen.queryByTestId("file-path")).toBeNull();
    expect(screen.getByText("PR 77")).toBeTruthy();
  });
});

describe("the open count in the header", () => {
  const badgeClasses = (el: HTMLElement) => el.className.split(/\s+/).filter(Boolean).sort();
  const openComment = {
    number: 1,
    thread_id: 1,
    file_path: "a.ts",
    line: 1,
    reviewer: "Sam",
    severity: "low",
    category: "style",
    status: "active",
    comment_text: "c",
    code_suggestion: "",
    decision: "",
    reply: "",
    is_open: true,
  };
  afterEach(() => {
    answer.data.open_count = 0;
    answer.data.total_count = 0;
    answer.data.comments = [];
  });

  it("is the grey count pill with open comments, not red", () => {
    answer.data.open_count = 1;
    answer.data.total_count = 1;
    answer.data.comments = [openComment];
    render(
      <>
        <Badge color="informative" appearance="filled" size="medium" data-testid="ref">
          ref
        </Badge>
        <Badge color="danger" appearance="filled" size="medium" data-testid="danger">
          ref
        </Badge>
      </>,
    );
    open();
    const one = screen.getByText("1 open");
    expect(badgeClasses(one)).toEqual(badgeClasses(screen.getByTestId("ref")));
    expect(badgeClasses(one)).not.toEqual(badgeClasses(screen.getByTestId("danger")));
  });

  it("is the same grey pill at zero, not the success badge", () => {
    render(
      <>
        <Badge color="informative" appearance="filled" size="medium" data-testid="ref">
          ref
        </Badge>
        <Badge color="success" appearance="filled" size="medium" data-testid="success">
          success
        </Badge>
      </>,
    );
    open();
    const zero = screen.getByText("0 open");
    expect(badgeClasses(zero)).toEqual(badgeClasses(screen.getByTestId("ref")));
    expect(badgeClasses(zero)).not.toEqual(badgeClasses(screen.getByTestId("success")));
  });
});
