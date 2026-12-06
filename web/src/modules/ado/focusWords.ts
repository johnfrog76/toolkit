// The words Focus's two default views say -- My Pull Requests' "Needs you" and My
// Work's "Active" -- in one place, so a change of wording is a change here.
import { ALL_ROLES, ALL_STATES } from "./axisOptions";

/** My Pull Requests' first choice, and its value in the address. */
export const NEEDS_YOU = { value: "NeedsYou", label: "Needs you" } as const;

/** The state My Work opens on: Azure DevOps's own word for work being worked on. */
export const WORK_DEFAULT_STATE = "Active";

const plural = (n: number, one: string, many: string) => `${n} ${n === 1 ? one : many}`;

export const FOCUS_WORDS = {
  prs: {
    emptyTitle: "Nothing needs you right now",
    /** The sub-line: how many the "All" choice holds. None at 0. */
    emptyDetail: (n: number) =>
      n > 0 ? `${plural(n, "pull request", "pull requests")} in ${ALL_ROLES}.` : undefined,
    showAll: "Show all roles",
    /** Author pull requests Needs you left out without counting their threads. None at 0. */
    uncounted: (n: number) =>
      n === 0
        ? undefined
        : n === 1
          ? "Open threads aren't counted on 1 of your pull requests: its comments haven't been fetched."
          : `Open threads aren't counted on ${n} of your pull requests: their comments haven't been fetched.`,
  },
  work: {
    emptyTitle: "Nothing active right now",
    emptyDetail: (n: number) =>
      n > 0 ? `${plural(n, "work item", "work items")} in ${ALL_STATES}.` : undefined,
    showAll: "Show all states",
  },
} as const;
