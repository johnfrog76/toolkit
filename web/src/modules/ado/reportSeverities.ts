import type { IssueReport } from "./api.ado";

/** The severity names a report counts, in the order they are drawn: the ceremony's
 *  own list when the agent sends it, else (an older agent) the names `sev` carries,
 *  sorted. */
export function reportSeverities(report: Pick<IssueReport, "sev" | "severities">): string[] {
  const sent = report.severities;
  if (sent && sent.length > 0) return sent;
  return Object.keys(report.sev ?? {}).sort();
}
