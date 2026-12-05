import { fireEvent, render, screen } from "@testing-library/react";
import { MemoryRouter, Route, Routes } from "react-router";
import {
  GENERAL_COMMENT,
  GUIDE_TITLE,
  PR_COMMENTS_GUIDE_SEEN_KEY,
  PRCommentsDetail,
  commentLocation,
  workflowSteps,
} from "./PRCommentsDetail";
import type { DetailResponse } from "./api.ado";

// The page leads with the comments: a one-line how-to that opens by itself on
// the first visit only, a heading per comment that says where it is, one status
// mark per comment with the tracker's thread status in its tooltip, and the
// comment's text in its tinted box with no label above it.
jest.mock("react-markdown", () => ({
  __esModule: true,
  default: ({ children }: { children: string }) => <div>{children}</div>,
}));
jest.mock("remark-gfm", () => ({ __esModule: true, default: () => null }));
jest.mock("./logError", () => ({ logWebError: jest.fn() }));
jest.mock("../../shell/api", () => ({
  useGetEnvQuery: () => ({ data: { anthropicConfigured: false }, isLoading: false }),
}));

const ON_FILE = {
  number: 1,
  thread_id: 7001,
  file_path: "/src/providers/recipes/dedupeRecipes.ts",
  line: 1,
  reviewer: "A Reviewer",
  severity: "",
  category: "",
  status: "active",
  comment_text: "This import doesn't resolve.",
  code_suggestion: "",
  decision: "take / reject / modify",
  reply: "",
  is_open: true,
};
const GENERAL = {
  ...ON_FILE,
  number: 2,
  thread_id: 7002,
  file_path: "(no file)",
  line: null,
  comment_text: "Where is this called?",
};

const answer: { data: DetailResponse } = {
  data: {
    file: "141-card.prompt.md",
    title: "The card",
    pr_id: 39,
    round_num: 1,
    open_count: 2,
    total_count: 2,
    comments: [ON_FILE, GENERAL],
  },
};
jest.mock("./api.ado", () => ({
  useGetPrCommentDetailQuery: () => ({
    data: answer.data,
    isLoading: false,
    isError: false,
    isFetching: false,
    refetch: jest.fn(),
  }),
  useRunCommandMutation: () => [jest.fn()],
  useSuggestReplyMutation: () => [jest.fn()],
}));

const mount = () =>
  render(
    <MemoryRouter initialEntries={["/pr-comments/141-card.prompt.md"]}>
      <Routes>
        <Route path="/pr-comments/:filename" element={<PRCommentsDetail />} />
      </Routes>
    </MemoryRouter>,
  );

const describedBy = (el: HTMLElement) =>
  (el.getAttribute("aria-describedby") ?? "")
    .split(/\s+/)
    .map((id) => document.getElementById(id)?.textContent ?? "")
    .join(" ");

beforeEach(() => window.localStorage.clear());

describe("the how-to", () => {
  const toggle = () => screen.getByRole("button", { name: new RegExp(GUIDE_TITLE) });

  it("is one line naming its step count, derived from the steps", () => {
    mount();
    expect(toggle().textContent).toBe(`${GUIDE_TITLE} · ${workflowSteps().length} steps`);
    expect(workflowSteps()).toHaveLength(6);
  });

  it("starts open on the first visit and remembers the visit", () => {
    mount();
    expect(toggle().getAttribute("aria-expanded")).toBe("true");
    expect(document.body.textContent).toContain("Commit and push");
    expect(window.localStorage.getItem(PR_COMMENTS_GUIDE_SEEN_KEY)).toBe("1");
  });

  it("starts closed on a later visit and opens in place", () => {
    window.localStorage.setItem(PR_COMMENTS_GUIDE_SEEN_KEY, "1");
    mount();
    expect(toggle().getAttribute("aria-expanded")).toBe("false");
    expect(document.body.textContent).not.toContain("Commit and push");
    fireEvent.click(toggle());
    expect(toggle().getAttribute("aria-expanded")).toBe("true");
    expect(document.getElementById(toggle().getAttribute("aria-controls") ?? "")).toBeTruthy();
    expect(document.body.textContent).toContain("Commit and push");
    fireEvent.click(toggle());
    expect(toggle().getAttribute("aria-expanded")).toBe("false");
  });
});

describe("a comment's heading", () => {
  it("says the file's base name and line, with the full path in its tooltip", () => {
    mount();
    const heading = screen.getByTestId("comment-heading-7001");
    expect(heading.textContent).toBe("dedupeRecipes.ts · line 1");
    expect(describedBy(heading)).toContain("/src/providers/recipes/dedupeRecipes.ts");
  });

  it("says General comment for one on no file, with no path tooltip", () => {
    mount();
    const heading = screen.getByTestId("comment-heading-7002");
    expect(heading.textContent).toBe(GENERAL_COMMENT);
    expect(heading.getAttribute("aria-describedby")).toBeNull();
  });

  it("keeps the comment's number for a screen reader", () => {
    mount();
    expect(screen.getByText("Comment 1")).toBeTruthy();
    expect(screen.getByText("Comment 2")).toBeTruthy();
  });

  it("reads every shape the card writes", () => {
    expect(commentLocation("/src/upload.ts", 42)).toEqual({
      label: "upload.ts · line 42",
      path: "/src/upload.ts",
    });
    expect(commentLocation("src/a/b.tsx", null)).toEqual({ label: "b.tsx", path: "src/a/b.tsx" });
    expect(commentLocation("src\\win\\c.ps1", 3).label).toBe("c.ps1 · line 3");
    expect(commentLocation("(no file)", null)).toEqual({ label: GENERAL_COMMENT, path: null });
    expect(commentLocation("", null)).toEqual({ label: GENERAL_COMMENT, path: null });
  });
});

describe("a comment's status", () => {
  it("is one mark, with the tracker's thread status in its tooltip", () => {
    mount();
    const mark = screen.getByTestId("status-mark-7001");
    expect(mark.textContent).toBe("Needs triage");
    expect(describedBy(mark)).toContain("Thread status on the tracker: active");
    // The tracker's status is no longer a badge of its own beside the reviewer.
    const visible = Array.from(document.querySelectorAll(".fui-Badge")).map((b) => b.textContent);
    expect(visible).not.toContain("active");
  });
});

describe("a comment's text", () => {
  it("sits in its box with no Comment label above it", () => {
    mount();
    expect(screen.getByTestId("comment-text-7001").textContent).toContain(
      "This import doesn't resolve.",
    );
    expect(screen.queryByText("Comment", { exact: true })).toBeNull();
  });
});
