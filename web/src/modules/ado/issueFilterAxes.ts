// The Issues tab's filters, as the search-and-filters frame takes them: AXES, as data
// (shared/filterAxes.ts). The frame draws each as a radio group under its label and
// works out the chips and the count. The order is the panel's: Status, Assignee,
// Model, Type, Priority, Milestone. Model and Milestone are drawn only when the list
// carries one, as their rows always were.
import type { FilterAxis } from "../../shared/filterAxes";
import {
  ASSIGNEE_CHIPS,
  ISSUE_DEFAULTS,
  KIND_CHOICES,
  SEV_AXIS_LABEL,
  SEV_CHOICES,
  STATE_CHIPS,
} from "./issueAxes";
import { issueKind } from "./issueAxes";
import { sortMilestoneTitles } from "./milestones";

interface IssueRow {
  type: string;
  labels?: string[];
  sprint: string;
  worker?: string;
}

/** The axes over the rows the agent answered. State and assignee are the agent's
 *  questions, and only the answer to the one asked is held, so they carry no count; every
 *  other choice counts the rows that answer holds. */
export function issueFilterAxes(
  items: readonly IssueRow[],
  workers: readonly string[],
  milestones: readonly string[],
  severities: readonly string[] = SEV_CHOICES,
): FilterAxis[] {
  const n = (keep: (i: IssueRow) => boolean) => items.filter(keep).length;
  const all = items.length;
  const axes: FilterAxis[] = [
    { key: "state", label: "Status", choices: STATE_CHIPS, default: ISSUE_DEFAULTS.state },
    {
      key: "assignee",
      label: "Assignee",
      choices: ASSIGNEE_CHIPS,
      default: ISSUE_DEFAULTS.assignee,
    },
  ];
  if (workers.length > 0) {
    axes.push({
      key: "worker",
      label: "Model",
      choices: [{ value: "all", label: "all" }, ...workers.map((w) => ({ value: w, label: w }))],
      default: ISSUE_DEFAULTS.worker,
      count: (v) => (v === "all" ? all : n((i) => i.worker === v)),
    });
  }
  axes.push(
    {
      key: "kind",
      label: "Type",
      choices: [
        { value: "all", label: "any kind" },
        ...KIND_CHOICES.map((k) => ({ value: k, label: k })),
      ],
      default: ISSUE_DEFAULTS.kind,
      count: (v) => (v === "all" ? all : n((i) => issueKind(i) === v)),
    },
    {
      key: "sev",
      label: SEV_AXIS_LABEL,
      choices: [
        { value: "all", label: `any ${SEV_AXIS_LABEL.toLowerCase()}` },
        ...severities.map((s) => ({ value: s, label: s })),
      ],
      default: ISSUE_DEFAULTS.sev,
      count: (v) => (v === "all" ? all : n((i) => (i.labels ?? []).includes(v))),
    },
  );
  if (milestones.length > 0) {
    axes.push({
      key: "milestone",
      label: "Milestone",
      choices: [
        { value: "all", label: "any milestone" },
        ...sortMilestoneTitles(milestones).map((m) => ({ value: m, label: m })),
      ],
      default: ISSUE_DEFAULTS.milestone,
      count: (v) => (v === "all" ? all : n((i) => i.sprint === v)),
    });
  }
  return axes;
}
