/**
 * Where the work is GOING: the GitHub milestones panel on a GitHub Space's Stats
 * tab, beside the Issue Report. The owner's rule: "would be amazing in stats to get
 * a feel for milestones reached". GitHub's own counts, through the agent's one kept
 * milestones read (GET /api/milestones); "reached" is derived by the agent the way a
 * card's state is -- every issue closed and at least one issue -- so a milestone
 * nobody closed still reads reached, and says the one thing left to do: "reached,
 * not closed".
 *
 * The panel is MilestonesPanel.tsx, the one Team Agile's Releases tab draws too
 * (#321); this file is the Stats card's read around it. Mounted only on a GitHub
 * Space (the tab plan); renders nothing when the route says unsupported -- absent,
 * not disabled. Read only: making and closing a milestone stays on the tracker.
 */
import { useGetMilestonesQuery, useRefreshMilestonesMutation } from "./api.ado";
import { MilestonesPanel } from "./MilestonesPanel";

export function MilestonesCard() {
  const { data, isLoading, isFetching, error } = useGetMilestonesQuery();
  const [refreshMilestones, { isLoading: refreshing }] = useRefreshMilestonesMutation();
  if (data && !data.supported) return null;
  const milestones = data?.milestones ?? [];
  const failure = isLoading
    ? undefined
    : error || !data
      ? "GitHub did not answer. Nothing was read."
      : data.reason && milestones.length === 0
        ? data.reason
        : undefined;
  return (
    <MilestonesPanel
      milestones={milestones}
      loading={isLoading}
      failure={failure}
      refresh={{
        onClick: () => void refreshMilestones(),
        isFetching: isFetching || refreshing,
        disabled: isLoading,
      }}
    />
  );
}
