import type { IssueReport } from "./api.ado";
import { SEV_CHOICES } from "./issueAxes";

/** The severity names a report counts, in the order they are drawn: the ceremony's
 *  own list when the agent sends it, else the shipped names, p1 to p4. An agent from
 *  before the rename sends none and counts sev1 to sev3, so against it those tiles
 *  find nothing under the new names until the agent is updated. */
export function reportSeverities(report: Pick<IssueReport, "severities">): string[] {
  const sent = report.severities;
  if (sent && sent.length > 0) return sent;
  return [...SEV_CHOICES];
}
