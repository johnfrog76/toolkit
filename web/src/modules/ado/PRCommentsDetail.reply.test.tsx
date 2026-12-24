import { fireEvent, render, screen, waitFor } from "@testing-library/react";
import { MemoryRouter, Route, Routes } from "react-router";
import {
  NO_STATUS_CHANGE_LABEL,
  PRCommentsDetail,
  resolveStatusFor,
  REPLY_STATUSES,
  replyStatusesFor,
  statusFor,
} from "./PRCommentsDetail";
import type { DetailResponse } from "./api.ado";

// The reply box: an open thread with no reply in the card gets a box,
// Suggest a reply fills it from the agent's model route, and Post reply runs
// ReplyPR through the bridge -- the card's one writer. The page never calls
// a native save route, because there is none. react-markdown is ESM (the
// registry tests' rule), so it is mocked; so are the two API slices.
jest.mock("react-markdown", () => ({
  __esModule: true,
  default: ({ children }: { children: string }) => <div>{children}</div>,
}));
jest.mock("remark-gfm", () => ({ __esModule: true, default: () => null }));
// The web-side error log posts with fetch, which jsdom does not have.
jest.mock("./logError", () => ({ logWebError: jest.fn() }));

const env: { anthropicConfigured: boolean; tracker?: "ado" | "github" } = {
  anthropicConfigured: true,
};
jest.mock("../../shell/api", () => ({
  useGetEnvQuery: () => ({ data: env, isLoading: false }),
}));

const runCommand = jest.fn();
const suggestReply = jest.fn();
const refetch = jest.fn();
const answer: { data?: DetailResponse; isLoading: boolean } = { isLoading: false };
jest.mock("./api.ado", () => ({
  useGetPrCommentDetailQuery: () => ({ ...answer, isError: false, isFetching: false, refetch }),
  useRunCommandMutation: () => [runCommand],
  useSuggestReplyMutation: () => [suggestReply],
}));

const OPEN = {
  number: 1,
  thread_id: 5000002,
  file_path: "/src/Carousel.tsx",
  line: 18,
  reviewer: "bot",
  severity: "minor",
  category: "style",
  status: "active",
  comment_text: "Use const.",
  code_suggestion: "",
  decision: "take / reject / modify",
  reply: "",
  is_open: true,
};
const TRIAGED = {
  ...OPEN,
  number: 2,
  thread_id: 5000003,
  comment_text: "Rename it.",
  decision: "take",
  reply: "Renamed in 1234567.",
};

function mount(
  opts: { hideGuide?: boolean } = { hideGuide: true },
  comments: DetailResponse["comments"] = [OPEN, TRIAGED],
) {
  answer.data = {
    file: "Task1-card.prompt.md",
    title: "The card",
    pr_id: 77,
    round_num: 1,
    open_count: 2,
    total_count: 2,
    comments,
  };
  return render(
    <MemoryRouter initialEntries={["/pr-comments/Task1-card.prompt.md"]}>
      <Routes>
        <Route
          path="/pr-comments/:filename"
          element={<PRCommentsDetail hideGuide={opts.hideGuide} />}
        />
      </Routes>
    </MemoryRouter>,
  );
}

beforeEach(() => {
  // The how-to opens by itself on a first visit only; every test is a first visit.
  window.localStorage.clear();
  env.anthropicConfigured = true;
  env.tracker = "ado";
  runCommand.mockReset();
  suggestReply.mockReset();
  refetch.mockReset();
});

describe("the reply box", () => {
  it("an open thread with no reply gets the box; a triaged one keeps Resolve", () => {
    mount();
    expect(screen.getByTestId("reply-box-5000002")).toBeTruthy();
    expect(screen.queryByTestId("reply-box-5000003")).toBeNull();
    expect(screen.getByRole("button", { name: /resolve/i })).toBeTruthy();
    expect(screen.getByRole("button", { name: /suggest a reply/i })).toBeTruthy();
  });

  it("Suggest a reply fills the draft from the model's answer and maps the status", async () => {
    suggestReply.mockReturnValue({
      unwrap: () =>
        Promise.resolve({
          recommendation: "reject",
          confidence: "medium",
          draft_reply: "Leaving as is.",
        }),
    });
    mount();
    fireEvent.click(screen.getByRole("button", { name: /suggest a reply/i }));
    await waitFor(() =>
      expect((screen.getByLabelText("Reply to comment 1") as HTMLTextAreaElement).value).toBe(
        "Leaving as is.",
      ),
    );
    expect(suggestReply).toHaveBeenCalledWith({
      filename: "Task1-card.prompt.md",
      body: {
        thread_id: 5000002,
        comment_text: "Use const.",
        file_path: "/src/Carousel.tsx",
        line: 18,
        reviewer: "bot",
        code_suggestion: "",
      },
    });
    expect(screen.getByText(/Suggested: reject \(medium confidence\)/)).toBeTruthy();
    // The suggestion is offered, not applied: the box still says no change.
    const box = screen.getByRole("combobox", { name: "Status for comment 1" });
    expect(box.textContent).toContain(NO_STATUS_CHANGE_LABEL);
    fireEvent.click(box);
    expect(screen.getAllByRole("option").map((o) => o.textContent)).toContain(
      "wontFix (suggested)",
    );
  });

  it("Post reply runs ReplyPR through the bridge with the draft and no status when none was picked, then re-reads the card", async () => {
    runCommand.mockReturnValue({ unwrap: () => Promise.resolve({ status: "success" }) });
    mount();
    const post = screen.getByRole("button", { name: /post reply/i }) as HTMLButtonElement;
    expect(post.disabled).toBe(true);
    fireEvent.change(screen.getByLabelText("Reply to comment 1"), {
      target: { value: "Done in abc1234." },
    });
    expect(post.disabled).toBe(false);
    fireEvent.click(post);
    await waitFor(() => expect(runCommand).toHaveBeenCalledTimes(1));
    expect(runCommand).toHaveBeenCalledWith({
      name: "ReplyPR",
      params: ["77", "5000002", "-Comment", "1", "-Reply", "Done in abc1234."],
    });
    // No status was sent: the thread is not resolved, stays open and stays counted.
    await waitFor(() => expect(screen.getByText("Reply posted")).toBeTruthy());
    expect(refetch).toHaveBeenCalled();
    expect(screen.queryByText(/thread resolved/)).toBeNull();
    expect(screen.getByTestId("reply-box-5000002")).toBeTruthy();
    expect(screen.getByText("2 open")).toBeTruthy();
  });

  it("posting with a status that closes the thread resolves it and drops it from the count", async () => {
    runCommand.mockReturnValue({ unwrap: () => Promise.resolve({ status: "success" }) });
    mount();
    fireEvent.change(screen.getByLabelText("Reply to comment 1"), { target: { value: "Done." } });
    fireEvent.click(screen.getByRole("combobox", { name: "Status for comment 1" }));
    fireEvent.click(screen.getByRole("option", { name: "fixed" }));
    fireEvent.click(screen.getByRole("button", { name: /post reply/i }));
    await waitFor(() => expect(screen.getByText(/thread resolved/)).toBeTruthy());
    expect(screen.queryByTestId("reply-box-5000002")).toBeNull();
    expect(screen.getByText("1 open")).toBeTruthy();
  });

  it("posting with a status that leaves it open (active) is not resolved", async () => {
    runCommand.mockReturnValue({ unwrap: () => Promise.resolve({ status: "success" }) });
    mount();
    fireEvent.change(screen.getByLabelText("Reply to comment 1"), {
      target: { value: "Looking." },
    });
    fireEvent.click(screen.getByRole("combobox", { name: "Status for comment 1" }));
    fireEvent.click(screen.getByRole("option", { name: "active" }));
    fireEvent.click(screen.getByRole("button", { name: /post reply/i }));
    await waitFor(() => expect(screen.getByText("Reply posted")).toBeTruthy());
    expect(screen.queryByText(/thread resolved/)).toBeNull();
    expect(screen.getByText("2 open")).toBeTruthy();
  });

  it("picking the (suggested) option sends its value as -Status", async () => {
    suggestReply.mockReturnValue({
      unwrap: () =>
        Promise.resolve({ recommendation: "reject", confidence: "high", draft_reply: "As is." }),
    });
    runCommand.mockReturnValue({ unwrap: () => Promise.resolve({ status: "success" }) });
    mount();
    fireEvent.click(screen.getByRole("button", { name: /suggest a reply/i }));
    await waitFor(() => expect(screen.getByText(/Suggested: reject/)).toBeTruthy());
    expect(screen.queryByText(/noChange/)).toBeNull();
    fireEvent.click(screen.getByRole("combobox", { name: "Status for comment 1" }));
    fireEvent.click(screen.getByRole("option", { name: "wontFix (suggested)" }));
    fireEvent.click(screen.getByRole("button", { name: /post reply/i }));
    await waitFor(() => expect(runCommand).toHaveBeenCalledTimes(1));
    expect(runCommand.mock.calls[0][0].params).toEqual([
      "77",
      "5000002",
      "-Comment",
      "1",
      "-Reply",
      "As is.",
      "-Status",
      "wontFix",
    ]);
  });

  it("with nothing to suggest, the hint carries no status", async () => {
    suggestReply.mockReturnValue({
      unwrap: () =>
        Promise.resolve({ recommendation: "unsure", confidence: "low", draft_reply: "Hm." }),
    });
    mount();
    fireEvent.click(screen.getByRole("button", { name: /suggest a reply/i }));
    await waitFor(() => expect(screen.getByText(/Suggested: unsure/)).toBeTruthy());
    expect(screen.getByText(/Suggested: unsure/).textContent).not.toMatch(/status/);
  });

  it("picking fixed sends -Status fixed", async () => {
    runCommand.mockReturnValue({ unwrap: () => Promise.resolve({ status: "success" }) });
    mount();
    fireEvent.change(screen.getByLabelText("Reply to comment 1"), { target: { value: "Done." } });
    fireEvent.click(screen.getByRole("combobox", { name: "Status for comment 1" }));
    fireEvent.click(screen.getByRole("option", { name: "fixed" }));
    fireEvent.click(screen.getByRole("button", { name: /post reply/i }));
    await waitFor(() => expect(runCommand).toHaveBeenCalledTimes(1));
    expect(runCommand).toHaveBeenCalledWith({
      name: "ReplyPR",
      params: ["77", "5000002", "-Comment", "1", "-Reply", "Done.", "-Status", "fixed"],
    });
  });

  it("a suggested status is sent only once it is picked", async () => {
    suggestReply.mockReturnValue({
      unwrap: () =>
        Promise.resolve({ recommendation: "reject", confidence: "high", draft_reply: "As is." }),
    });
    runCommand.mockReturnValue({ unwrap: () => Promise.resolve({ status: "success" }) });
    mount();
    fireEvent.click(screen.getByRole("button", { name: /suggest a reply/i }));
    await waitFor(() => expect(screen.getByText(/Suggested: reject/)).toBeTruthy());
    fireEvent.click(screen.getByRole("button", { name: /post reply/i }));
    await waitFor(() => expect(runCommand).toHaveBeenCalledTimes(1));
    expect(runCommand.mock.calls[0][0].params).toEqual([
      "77",
      "5000002",
      "-Comment",
      "1",
      "-Reply",
      "As is.",
    ]);
  });

  it("a thread that appears in two rounds posts to the comment it was typed under", async () => {
    runCommand.mockReturnValue({ unwrap: () => Promise.resolve({ status: "success" }) });
    mount({ hideGuide: true }, [OPEN, { ...OPEN, number: 2, comment_text: "Still wrong." }]);
    fireEvent.change(screen.getByLabelText("Reply to comment 2"), {
      target: { value: "Round 2." },
    });
    fireEvent.click(screen.getAllByRole("button", { name: /post reply/i })[1]);
    await waitFor(() => expect(runCommand).toHaveBeenCalledTimes(1));
    expect(runCommand.mock.calls[0][0].params).toEqual([
      "77",
      "5000002",
      "-Comment",
      "2",
      "-Reply",
      "Round 2.",
    ]);
  });

  it("the status box opens on no change, listed first", () => {
    mount();
    const box = screen.getByRole("combobox", { name: "Status for comment 1" });
    expect(box.textContent).toContain(NO_STATUS_CHANGE_LABEL);
    fireEvent.click(box);
    expect(screen.getAllByRole("option")[0].textContent).toBe(NO_STATUS_CHANGE_LABEL);
  });

  it("comments run oldest first, Comment 1 above Comment 2", () => {
    mount();
    const a = screen.getByText("Comment 1");
    const b = screen.getByText("Comment 2");
    expect(a.compareDocumentPosition(b) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
  });

  it("the how-to names only controls the page has", () => {
    mount({});
    const guide = document.body.textContent ?? "";
    for (const control of ["Suggest a reply", "Post reply"]) {
      expect(guide).toContain(control);
      expect(screen.getByRole("button", { name: new RegExp(control, "i") })).toBeTruthy();
    }
    // Resolve is drawn for a triaged thread whose reply is not posted, and the how-to says so.
    expect(guide).toContain("click **Resolve**");
    expect(guide).toContain('ReplyPR <pr> <thread> [-Reply "..."] [-Status <status>]');
  });

  it("the agent's typed decline is shown as its own sentence", async () => {
    suggestReply.mockReturnValue({
      unwrap: () =>
        Promise.reject({ status: 412, data: { detail: "No model key: set ANTHROPIC_API_KEY" } }),
    });
    mount();
    fireEvent.click(screen.getByRole("button", { name: /suggest a reply/i }));
    await waitFor(() =>
      expect(screen.getByText(/No model key: set ANTHROPIC_API_KEY/)).toBeTruthy(),
    );
  });

  it("with no key the button is absent and the box says what would switch it on", () => {
    env.anthropicConfigured = false;
    mount();
    expect(screen.queryByRole("button", { name: /suggest a reply/i })).toBeNull();
    expect(screen.getByText(/Set ANTHROPIC_API_KEY/)).toBeTruthy();
    expect(screen.getByRole("button", { name: /post reply/i })).toBeTruthy();
  });

  it("the status list is ReplyPR's and the recommendation map is total", () => {
    expect([...REPLY_STATUSES]).toEqual([
      "fixed",
      "active",
      "pending",
      "byDesign",
      "wontFix",
      "closed",
    ]);
    expect(statusFor("take")).toBe("fixed");
    expect(statusFor("reject")).toBe("wontFix");
    expect(statusFor("modify")).toBe("pending");
    expect(statusFor("anything else")).toBe("noChange");
    expect(replyStatusesFor("ado")).toEqual([...REPLY_STATUSES]);
    expect(replyStatusesFor(undefined)).toEqual([...REPLY_STATUSES]);
  });

  it("on a GitHub Space the box offers fixed, closed and active only", () => {
    env.tracker = "github";
    mount();
    fireEvent.click(screen.getByRole("combobox", { name: "Status for comment 1" }));
    expect(screen.getAllByRole("option").map((o) => o.textContent)).toEqual([
      NO_STATUS_CHANGE_LABEL,
      "fixed",
      "closed",
      "active",
    ]);
  });

  it("on Azure DevOps the box offers all six", () => {
    mount();
    fireEvent.click(screen.getByRole("combobox", { name: "Status for comment 1" }));
    expect(screen.getAllByRole("option").map((o) => o.textContent)).toEqual([
      NO_STATUS_CHANGE_LABEL,
      ...REPLY_STATUSES,
    ]);
  });

  it("on GitHub a reject or modify maps to active and the draft says the thread is left open", async () => {
    env.tracker = "github";
    expect(replyStatusesFor("github")).toEqual(["fixed", "closed", "active"]);
    expect(statusFor("take", "github")).toBe("fixed");
    expect(statusFor("reject", "github")).toBe("active");
    expect(statusFor("modify", "github")).toBe("active");
    expect(statusFor("anything else", "github")).toBe("noChange");
    suggestReply.mockReturnValue({
      unwrap: () =>
        Promise.resolve({ recommendation: "reject", confidence: "high", draft_reply: "As is." }),
    });
    mount();
    fireEvent.click(screen.getByRole("button", { name: /suggest a reply/i }));
    await waitFor(() =>
      expect((screen.getByLabelText("Reply to comment 1") as HTMLTextAreaElement).value).toBe(
        "As is.\n\nLeaving this thread open.",
      ),
    );
    expect(screen.getByRole("combobox", { name: "Status for comment 1" }).textContent).toContain(
      NO_STATUS_CHANGE_LABEL,
    );
    fireEvent.click(screen.getByRole("combobox", { name: "Status for comment 1" }));
    expect(screen.getAllByRole("option").map((o) => o.textContent)).toContain("active (suggested)");
  });
});

// The card's title is the page's one h1 (axe's page-has-heading-one) --
// Title2 kept for its look, marked up as the heading it is.
describe("the page heading", () => {
  it("the card's title is the level-one heading", () => {
    mount();
    expect(screen.getByRole("heading", { level: 1, name: "The card" })).toBeTruthy();
  });
});

describe("Resolve posts a reply triaged in the file", () => {
  it.each([
    ["ado", "take", "fixed"],
    ["ado", "reject", "wontFix"],
    ["ado", "modify", "fixed"],
    ["github", "take", "fixed"],
    ["github", "reject", "closed"],
    ["github", "modify", "fixed"],
  ] as const)(
    "on %s a %s thread posts its drafted reply with status %s",
    async (tracker, decision, status) => {
      env.tracker = tracker;
      runCommand.mockReturnValue({ unwrap: () => Promise.resolve({ status: "success" }) });
      mount({ hideGuide: true }, [{ ...TRIAGED, decision }]);
      fireEvent.click(screen.getByRole("button", { name: /resolve/i }));
      await waitFor(() => expect(runCommand).toHaveBeenCalledTimes(1));
      expect(runCommand).toHaveBeenCalledWith({
        name: "ReplyPR",
        params: [
          "77",
          "5000003",
          "-Comment",
          "2",
          "-Reply",
          "Renamed in 1234567.",
          "-Status",
          status,
        ],
      });
    },
  );

  it.each([
    ["take \u2014 rename and simplify", "fixed"],
    ["take (deferred to the next round)", "fixed"],
    ["**take** (engineer accepted the change)", "fixed"],
    ["Taking it", "fixed"],
    ["modified, kept the old name", "fixed"],
    ["reject (build noise, not ours)", "wontFix"],
    ["_Rejected_ as noise", "wontFix"],
    ["rejecting", "wontFix"],
    ["something else entirely", "fixed"],
  ])("an annotated decision %j resolves with %s on Azure DevOps", (decision, status) => {
    expect(resolveStatusFor(decision, "ado")).toBe(status);
  });

  it("an annotated reject is closed on GitHub, and no decision ever sends active or no status", () => {
    expect(resolveStatusFor("reject (build noise)", "github")).toBe("closed");
    for (const d of ["take (x)", "**reject** (x)", "modify - x", "taking", "", "?"]) {
      for (const t of ["ado", "github"]) {
        expect(["fixed", "wontFix", "closed"]).toContain(resolveStatusFor(d, t));
      }
    }
  });

  it("an annotated decision posts through Resolve with its status", async () => {
    runCommand.mockReturnValue({ unwrap: () => Promise.resolve({ status: "success" }) });
    mount({ hideGuide: true }, [{ ...TRIAGED, decision: "**reject** (build noise)" }]);
    fireEvent.click(screen.getByRole("button", { name: /resolve/i }));
    await waitFor(() => expect(runCommand).toHaveBeenCalledTimes(1));
    expect(runCommand.mock.calls[0][0].params.slice(-2)).toEqual(["-Status", "wontFix"]);
  });

  it("a triaged thread whose reply was posted is resolved and offers no Resolve", () => {
    mount({ hideGuide: true }, [{ ...TRIAGED, is_open: false }]);
    expect(screen.queryByRole("button", { name: /resolve/i })).toBeNull();
    expect(screen.getByText("Resolved")).toBeTruthy();
  });

  it("Resolve on a later block of a thread leaves the earlier block as it was", async () => {
    runCommand.mockReturnValue({ unwrap: () => Promise.resolve({ status: "success" }) });
    mount({ hideGuide: true }, [
      { ...TRIAGED, number: 1, comment_text: "First round.", reply: "Renamed in 1234567." },
      { ...TRIAGED, number: 2, comment_text: "Follow-up.", reply: "Kept after review." },
    ]);
    expect(screen.getAllByText("Triaged")).toHaveLength(2);
    fireEvent.click(screen.getAllByRole("button", { name: /resolve/i })[1]);
    await waitFor(() => expect(screen.getAllByText("Resolved")).toHaveLength(1));
    expect(screen.getAllByText("Triaged")).toHaveLength(1);
    expect(screen.getAllByRole("button", { name: /resolve/i })).toHaveLength(1);
    expect(screen.getByText("Reply posted & thread resolved")).toBeTruthy();
  });

  it("Post reply with a closing status on a later block resolves only that block", async () => {
    runCommand.mockReturnValue({ unwrap: () => Promise.resolve({ status: "success" }) });
    mount({ hideGuide: true }, [
      { ...OPEN, number: 1, comment_text: "First round." },
      { ...OPEN, number: 2, comment_text: "Follow-up." },
    ]);
    expect(screen.getByText("2 open")).toBeTruthy();
    fireEvent.change(screen.getByLabelText("Reply to comment 2"), { target: { value: "Done." } });
    fireEvent.click(screen.getByRole("combobox", { name: "Status for comment 2" }));
    fireEvent.click(screen.getByRole("option", { name: "fixed" }));
    fireEvent.click(screen.getAllByRole("button", { name: /post reply/i })[1]);
    await waitFor(() => expect(screen.getAllByText(/thread resolved/)).toHaveLength(1));
    expect(screen.getAllByText("Resolved")).toHaveLength(1);
    expect(screen.getByText("1 open")).toBeTruthy();
  });

  it("a triaged thread not yet posted reads Triaged, with Resolve", () => {
    mount({ hideGuide: true }, [TRIAGED]);
    expect(screen.getByText("Triaged")).toBeTruthy();
    expect(screen.getByRole("button", { name: /resolve/i })).toBeTruthy();
  });
});

describe("a thread drawn in two rounds keeps each block's own state", () => {
  const ROUNDS = [
    { ...OPEN, number: 1, comment_text: "First round." },
    { ...OPEN, number: 2, comment_text: "Follow-up." },
  ];

  it("a reply posted on one block does not read Reply posted on the other", async () => {
    runCommand.mockReturnValue({ unwrap: () => Promise.resolve({ status: "success" }) });
    mount({ hideGuide: true }, ROUNDS);
    fireEvent.change(screen.getByLabelText("Reply to comment 2"), { target: { value: "Noted." } });
    fireEvent.click(screen.getAllByRole("button", { name: /post reply/i })[1]);
    await waitFor(() => expect(screen.getAllByText(/reply posted/i)).toHaveLength(1));
  });

  it("resolving one block does not show Resolving on the other", async () => {
    let finish: (v: unknown) => void = () => undefined;
    runCommand.mockReturnValue({
      unwrap: () => new Promise((resolve) => (finish = resolve)),
    });
    mount({ hideGuide: true }, [
      { ...TRIAGED, number: 1, comment_text: "First round." },
      { ...TRIAGED, number: 2, comment_text: "Follow-up." },
    ]);
    fireEvent.click(screen.getAllByRole("button", { name: /resolve/i })[1]);
    await waitFor(() => expect(screen.getAllByText(/resolving/i)).toHaveLength(1));
    finish({ status: "success" });
    await waitFor(() => expect(screen.queryByText(/resolving/i)).toBeNull());
  });

  it("an error on one block is not shown on the other", async () => {
    runCommand.mockReturnValue({ unwrap: () => Promise.reject(new Error("Tracker said no")) });
    mount({ hideGuide: true }, [
      { ...TRIAGED, number: 1, comment_text: "First round." },
      { ...TRIAGED, number: 2, comment_text: "Follow-up." },
    ]);
    fireEvent.click(screen.getAllByRole("button", { name: /resolve/i })[1]);
    await waitFor(() => expect(screen.getAllByText("Tracker said no")).toHaveLength(1));
  });

  it("text typed in one block's reply box does not appear in the other", () => {
    mount({ hideGuide: true }, ROUNDS);
    fireEvent.change(screen.getByLabelText("Reply to comment 1"), { target: { value: "Mine." } });
    expect((screen.getByLabelText("Reply to comment 1") as HTMLTextAreaElement).value).toBe(
      "Mine.",
    );
    expect((screen.getByLabelText("Reply to comment 2") as HTMLTextAreaElement).value).toBe("");
  });

  it("Suggest a reply on each block fills its own draft and shows Drafting only on the asker", async () => {
    const pending: Array<(v: unknown) => void> = [];
    suggestReply.mockImplementation(() => ({
      unwrap: () => new Promise((resolve) => pending.push(resolve)),
    }));
    mount({ hideGuide: true }, ROUNDS);
    const buttons = () => screen.getAllByRole("button", { name: /suggest a reply|drafting/i });
    fireEvent.click(buttons()[1]);
    await waitFor(() => expect(screen.getAllByText("Drafting...")).toHaveLength(1));
    expect(suggestReply.mock.calls[0][0].body.comment_text).toBe("Follow-up.");
    fireEvent.click(buttons()[0]);
    await waitFor(() => expect(pending).toHaveLength(2));
    expect(screen.getAllByText("Drafting...")).toHaveLength(2);
    pending[0]({ recommendation: "take", confidence: "high", draft_reply: "Second." });
    await waitFor(() => expect(screen.getAllByText("Drafting...")).toHaveLength(1));
    pending[1]({ recommendation: "take", confidence: "high", draft_reply: "First." });
    await waitFor(() => expect(screen.queryByText("Drafting...")).toBeNull());
    expect((screen.getByLabelText("Reply to comment 1") as HTMLTextAreaElement).value).toBe(
      "First.",
    );
    expect((screen.getByLabelText("Reply to comment 2") as HTMLTextAreaElement).value).toBe(
      "Second.",
    );
  });

  it("the blocks of one thread do not share a React key", () => {
    const spy = jest.spyOn(console, "error").mockImplementation(() => undefined);
    mount({ hideGuide: true }, ROUNDS);
    const warned = spy.mock.calls.some((c) => String(c[0]).includes("same key"));
    spy.mockRestore();
    expect(warned).toBe(false);
  });
});
