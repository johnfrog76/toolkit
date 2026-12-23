// "Needs you": the My Pull Requests choice that opens first on an Azure DevOps
// Space. One rule, worked out here from what /prs serves -- every reviewer's vote
// from the list read the panel already makes, the signed-in user's own vote, and
// the open threads of the card that fetched the pull request's review comments.
// Only this half reads the votes; the agent passes Azure DevOps's numbers through.
// Pinned by a table: needsYou.test.ts.
import { PR_ROLES } from "../../shell/consts";
import type { PRInfo } from "./api.ado";

/** Azure DevOps's reviewer votes, as `az repos pr list` answers them. */
export const ADO_VOTE = {
  approved: 10,
  approvedWithSuggestions: 5,
  noVote: 0,
  waitingForAuthor: -5,
  rejected: -10,
} as const;

/** The roles /prs serves. */
export const PR_ROLE = PR_ROLES;

/** The votes that hand a pull request back to its author. */
const BACK_TO_AUTHOR: readonly number[] = [ADO_VOTE.waitingForAuthor, ADO_VOTE.rejected];

export type NeedsYouInput = Pick<PRInfo, "role"> &
  Partial<Pick<PRInfo, "reviewers" | "my_vote" | "open_threads" | "my_declined" | "is_draft">>;

/** Whether you are a reviewer of it: listed as one (`--reviewer`), or named among
 *  its reviewers on a pull request you wrote. */
function reviewing(pr: NeedsYouInput): boolean {
  return pr.role === PR_ROLE.reviewer || (pr.my_vote ?? null) !== null;
}

/**
 * A pull request needs you when either
 *  - you are a reviewer and have not voted yet (a reviewer through a team, not
 *    named, has not voted either) -- unless it is a draft, which is not asking
 *    for review yet, or you declined to review it; or
 *  - you are its author and it has something for you to answer: a reviewer voted
 *    waiting for author or rejected, or its card's fetched comments have open
 *    threads. Comments never fetched are not counted (threadsUncounted).
 */
export function needsYou(pr: NeedsYouInput): boolean {
  const asReviewer =
    reviewing(pr) &&
    !pr.is_draft &&
    !pr.my_declined &&
    (pr.my_vote ?? ADO_VOTE.noVote) === ADO_VOTE.noVote;
  const asAuthor =
    pr.role === PR_ROLE.author &&
    ((pr.reviewers ?? []).some((r) => BACK_TO_AUTHOR.includes(r.vote)) ||
      (pr.open_threads ?? 0) > 0);
  return asReviewer || asAuthor;
}

/** A pull request of yours that Needs you leaves out without having counted its
 *  threads: its comments were never fetched into a card. */
export function threadsUncounted(pr: NeedsYouInput): boolean {
  return pr.role === PR_ROLE.author && pr.open_threads == null && !needsYou(pr);
}
