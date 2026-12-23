// The Issues tab's filter choices, held in the ADDRESS (useUrlFilters): the bar
// above the tabs sets them, the list under it applies them, and a link or a
// refresh keeps them. The per-browser keys that held them before are dropped;
// a value one of them still holds is not read.
import { useEffect, useMemo } from "react";
import { useGetEnvQuery } from "../../shell/api";
import { severityNames } from "./severityNames";
import { useUrlFilters } from "../../shared/useUrlFilters";
import type { UrlAxis } from "../../shared/useUrlFilters";
import {
  ASSIGNEE_CHIPS,
  ISSUE_DEFAULTS,
  KIND_CHOICES,
  SEV_CHOICES,
  STATE_CHIPS,
  orderWorkers,
} from "./issueAxes";
import type { AssigneeChoice, IssueFilterChoice, IssueStateChoice } from "./issueAxes";

const anyOf = (list: readonly string[]) => (v: string) => v === "all" || list.includes(v);

/** The six axes as the address holds them, each key its query parameter. Worked by and
 *  milestone take any value here: whether it is a choice depends on the list, and
 *  effectiveIssueChoice reads one the list does not carry as all. Severity is the same:
 *  its names are the ceremony's, known only once /env is read. */
export const ISSUE_URL_AXES = [
  {
    key: "state",
    default: ISSUE_DEFAULTS.state,
    valid: (v) => STATE_CHIPS.some((c) => c.value === v),
  },
  {
    key: "assignee",
    default: ISSUE_DEFAULTS.assignee,
    valid: (v) => ASSIGNEE_CHIPS.some((c) => c.value === v),
  },
  { key: "worker", default: ISSUE_DEFAULTS.worker },
  { key: "kind", default: ISSUE_DEFAULTS.kind, valid: anyOf(KIND_CHOICES) },
  { key: "sev", default: ISSUE_DEFAULTS.sev },
  { key: "milestone", default: ISSUE_DEFAULTS.milestone },
] as const satisfies readonly (UrlAxis & { key: keyof IssueFilterChoice })[];

/** The two axes the AGENT answers: GET /api/work-items?state=&all=. */
export interface IssueQueryArg {
  all: boolean;
  state: IssueStateChoice;
}

export interface IssueChoices {
  /** What the address holds -- before the list has been read. */
  stored: IssueFilterChoice;
  /** One axis to a value: a history entry, or with `replace` in place of the current one. */
  set: (axis: keyof IssueFilterChoice, value: string, options?: { replace?: boolean }) => void;
  /** The search, as the address holds it. */
  text: string;
  /** The search (replaces the history entry). */
  setText: (text: string) => void;
  /** Every axis to its default and the search emptied. */
  clear: () => void;
  /** The same, in place of the current history entry: a Space switch. */
  reset: () => void;
  /** One object per combination of the two agent axes: the same reference while only the
   *  browser-side axes or the search change, so the query keeps its one cache entry. */
  queryArg: IssueQueryArg;
}

export function useIssueChoices(): IssueChoices {
  const url = useUrlFilters(ISSUE_URL_AXES);
  const v = url.values;
  // A severity the ceremony's list does not name is not a choice: once /env has said what the
  // list is, it is written back to the default, in place, so it never lingers in the address.
  // Before /env is read nothing is known, so nothing is dropped.
  const { data: env } = useGetEnvQuery();
  const { set } = url;
  const sev = v.sev;
  useEffect(() => {
    if (!env || sev === ISSUE_DEFAULTS.sev) return;
    if (!severityNames(env).includes(sev)) set("sev", ISSUE_DEFAULTS.sev, { replace: true });
  }, [env, sev, set]);
  const stored = useMemo<IssueFilterChoice>(
    () => ({
      state: v.state as IssueStateChoice,
      assignee: v.assignee as AssigneeChoice,
      worker: v.worker,
      kind: v.kind,
      sev: v.sev,
      milestone: v.milestone,
    }),
    [v],
  );
  const all = stored.assignee !== "me";
  const state = stored.state;
  const queryArg = useMemo(() => ({ all, state }), [all, state]);
  return {
    stored,
    set: url.set,
    text: url.text,
    setText: url.setText,
    clear: url.clear,
    reset: url.reset,
    queryArg,
  };
}

/** The choices in effect against the rows the agent answered, and the options
 *  those rows offer. A worker or milestone the list no longer carries reads as
 *  all -- otherwise its chip would be gone and the filter would hide everything
 *  with nothing on screen to undo it. */
export function effectiveIssueChoice(
  stored: IssueFilterChoice,
  items: { worker?: string; sprint: string }[],
  severities: readonly string[] = SEV_CHOICES,
): { choice: IssueFilterChoice; workers: string[]; milestones: string[] } {
  const workers = orderWorkers(items.map((i) => i.worker ?? ""));
  const milestones = Array.from(new Set(items.map((i) => i.sprint).filter(Boolean)));
  return {
    choice: {
      ...stored,
      sev: stored.sev === "all" || severities.includes(stored.sev) ? stored.sev : "all",
      worker: workers.includes(stored.worker) ? stored.worker : "all",
      milestone: milestones.includes(stored.milestone) ? stored.milestone : "all",
    },
    workers,
    milestones,
  };
}
