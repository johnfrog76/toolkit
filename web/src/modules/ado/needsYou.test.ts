import { ADO_VOTE, needsYou, threadsUncounted } from "./needsYou";
import type { NeedsYouInput } from "./needsYou";

// The "Needs you" rule over votes, roles and thread counts: one row per input
// the rule tells apart. `uncounted` is whether the row is one of yours that Needs
// you left out without counting its threads -- the panel's quiet line.
const OTHER = (vote: number) => ({ name: "R", unique_name: "r@example.com", vote });
const ME = (vote: number) => ({ name: "Me", unique_name: "me@example.com", vote });

const TABLE: [string, NeedsYouInput, boolean, boolean][] = [
  // [what, pull request, needs you, uncounted]
  ["reviewer, no vote", { role: "Reviewer", my_vote: 0, reviewers: [ME(0)] }, true, false],
  [
    "reviewer through a team, not named: no vote",
    { role: "Reviewer", my_vote: null, reviewers: [] },
    true,
    false,
  ],
  [
    "reviewer who approved",
    { role: "Reviewer", my_vote: ADO_VOTE.approved, reviewers: [ME(10)] },
    false,
    false,
  ],
  [
    "reviewer who approved with suggestions",
    { role: "Reviewer", my_vote: ADO_VOTE.approvedWithSuggestions, reviewers: [ME(5)] },
    false,
    false,
  ],
  [
    "reviewer who voted waiting for author",
    { role: "Reviewer", my_vote: ADO_VOTE.waitingForAuthor, reviewers: [ME(-5)] },
    false,
    false,
  ],
  [
    "reviewer who rejected",
    { role: "Reviewer", my_vote: ADO_VOTE.rejected, reviewers: [ME(-10)] },
    false,
    false,
  ],
  [
    "author, a reviewer voted waiting for author",
    { role: "Author", my_vote: null, reviewers: [OTHER(-5)], open_threads: 0 },
    true,
    false,
  ],
  [
    "author, a reviewer rejected",
    { role: "Author", my_vote: null, reviewers: [OTHER(-10)], open_threads: 0 },
    true,
    false,
  ],
  [
    "author, a waiting vote and comments never fetched",
    { role: "Author", my_vote: null, reviewers: [OTHER(-5)], open_threads: null },
    true,
    false,
  ],
  [
    "author, open fetched threads",
    { role: "Author", my_vote: null, reviewers: [OTHER(0)], open_threads: 2 },
    true,
    false,
  ],
  [
    "author, every fetched thread resolved",
    { role: "Author", my_vote: null, reviewers: [OTHER(10)], open_threads: 0 },
    false,
    false,
  ],
  [
    "author, comments never fetched: not counted",
    { role: "Author", my_vote: null, reviewers: [OTHER(0)], open_threads: null },
    false,
    true,
  ],
  ["author, an older agent that serves no votes or threads", { role: "Author" }, false, true],
  [
    "both roles: named reviewer of your own, no vote",
    { role: "Author", my_vote: 0, reviewers: [ME(0)], open_threads: 0 },
    true,
    false,
  ],
  [
    "both roles: voted on your own, nothing for the author",
    { role: "Author", my_vote: 10, reviewers: [ME(10)], open_threads: 0 },
    false,
    false,
  ],
  [
    "both roles: voted, and a reviewer wants the author",
    { role: "Author", my_vote: 10, reviewers: [ME(10), OTHER(-5)], open_threads: 0 },
    true,
    false,
  ],
  [
    "draft, you're a reviewer: out",
    { role: "Reviewer", my_vote: 0, reviewers: [ME(0)], is_draft: true },
    false,
    false,
  ],
  [
    "draft, you're the author with open threads: in",
    { role: "Author", my_vote: null, reviewers: [OTHER(0)], open_threads: 1, is_draft: true },
    true,
    false,
  ],
  [
    "you declined, vote 0: out",
    {
      role: "Reviewer",
      my_vote: 0,
      my_declined: true,
      reviewers: [{ ...ME(0), has_declined: true }],
    },
    false,
    false,
  ],
  [
    "you declined, but you're also the author with a waiting-for-author vote: in, by the author rule",
    {
      role: "Author",
      my_vote: 0,
      my_declined: true,
      reviewers: [{ ...ME(0), has_declined: true }, OTHER(-5)],
      open_threads: 0,
    },
    true,
    false,
  ],
];

describe("Needs you", () => {
  it.each(TABLE)("%s", (_what, pr, needs, uncounted) => {
    expect(needsYou(pr)).toBe(needs);
    expect(threadsUncounted(pr)).toBe(uncounted);
  });

  it("names Azure DevOps's votes", () => {
    expect(ADO_VOTE).toEqual({
      approved: 10,
      approvedWithSuggestions: 5,
      noVote: 0,
      waitingForAuthor: -5,
      rejected: -10,
    });
  });
});
