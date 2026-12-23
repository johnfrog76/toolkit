import { tokens } from "@fluentui/react-components";
import { useGetEnvQuery } from "../../shell/api";
import type { EnvStatus } from "../../shell/api";
import { SEV_CHOICES } from "./issueAxes";

/** The severity names in rank order: the ceremony's own list when /env carries it,
 *  else (an older agent, or /env not yet read) the shipped names, so a page draws
 *  as it always did. */
export function severityNames(env: Pick<EnvStatus, "triageSeverities"> | undefined): string[] {
  const sent = env?.triageSeverities;
  if (sent && sent.length > 0) return sent;
  return [...SEV_CHOICES];
}

/** The severity names the pages name and colour by, read from the env the shell loads. */
export function useSeverityNames(): string[] {
  const { data } = useGetEnvQuery();
  return severityNames(data);
}

/** The one rank-to-colour rule: the first severity is the red one, the second the
 *  orange, the third and every one past it the yellow. `token` is the foreground a
 *  tile draws; `badge` is the Badge colour that draws the same three. */
const SEV_RANKS = [
  { token: tokens.colorPaletteRedForeground1, badge: "danger" },
  { token: tokens.colorPaletteDarkOrangeForeground1, badge: "severe" },
  { token: tokens.colorPaletteYellowForeground1, badge: "warning" },
] as const;

const rankOf = (rank: number) => SEV_RANKS[Math.min(rank, SEV_RANKS.length - 1)];

export const sevColor = (rank: number): string => rankOf(rank).token;
export const sevBadgeColor = (rank: number): "danger" | "severe" | "warning" => rankOf(rank).badge;

/** A label's Badge colour by its rank among the names; none for a label that is not one. */
export function sevBadgeColorOf(
  label: string,
  names: readonly string[],
): "danger" | "severe" | "warning" | undefined {
  const rank = names.indexOf(label);
  return rank === -1 ? undefined : sevBadgeColor(rank);
}
