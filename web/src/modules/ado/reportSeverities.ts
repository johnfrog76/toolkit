import type { IssueReport } from "./api.ado";
import { SEV_CHOICES } from "./issueAxes";

/** The severity names a report counts, in the order they are drawn: the ceremony's
 *  own list when the agent sends it, else (an older agent, which counted only the
 *  shipped names) the shipped names, so such a report draws as it always did. */
export function reportSeverities(report: Pick<IssueReport, "severities">): string[] {
  const sent = report.severities;
  if (sent && sent.length > 0) return sent;
  return [...SEV_CHOICES];
}
