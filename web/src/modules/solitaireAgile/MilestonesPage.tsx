import { useLayoutEffect, useMemo, useState } from "react";
import { Spinner, Text, makeStyles, tokens } from "@fluentui/react-components";
import { FlagRegular } from "@fluentui/react-icons";
import { useGetEnvQuery } from "../../shell/api";
import { lazyPart } from "../../shell/lazy";
import type { Milestone } from "../ado/api.ado";
import { MilestonesPanel } from "../ado/MilestonesPanel";
import { GITHUB_MILESTONES } from "../ado/milestones";
import { MILESTONE_STAGE_WORDS, milestoneStage, orderMilestones } from "../ado/milestones";
import {
  useGetReleasesQuery,
  useGetRitualMilestonesQuery,
  useRefreshRitualMilestonesMutation,
} from "./api.solitaireAgile";
import type { AwardStage } from "./award";
import { awardKey, awardStage, markAwarded, pickAwards } from "./award";
import { ReleasesPager } from "./ReleasesPager";
import { releasePages } from "./releases";

// The Releases tab (docs/modules/solitaire-agile.md, "The Releases tab: one release
// per page", and "Milestones: the tab and the award"): Team Agile's second page,
// after Standup and before Triage. It opens with the releases, one per page
// (ReleasesPager.tsx, over GET /api/ritual/releases). Below them it draws the
// core's GitHub milestones panel (ado/MilestonesPanel.tsx) -- the one the Stats tab's
// card draws (#321) -- over GET /api/ritual/milestones, which reads through the same
// kept read: one row per GitHub milestone of the Space's tracker, each with a bar of
// the tracker's own numbers, the due date where there is one, and its state: in
// flight, reached, or awarded (this browser has shown its dialog) -- the one badge
// only this module answers, through the panel's `stageOf`.
//
// When a milestone is reached and the person next opens the tab, the award dialog
// opens for it -- once per Space and milestone per browser (award.ts) -- and is the
// one place the module throws confetti. Several waiting are awarded one after
// another, in the list's order. The queue is taken once, when the tab first reads
// the list: a milestone reached while you watch is awarded on your next visit.

// The dialog and the confetti package are fetched when an award is first drawn.
const AwardDialog = lazyPart(
  () => import("./AwardDialog"),
  (m) => m.AwardDialog,
);

const useStyles = makeStyles({
  page: {
    display: "flex",
    flexDirection: "column",
    rowGap: tokens.spacingVerticalXL,
    minWidth: 0,
  },
  // The panel while its read is out: one line, so the page does not jump when the read
  // answers with none and the panel is not drawn.
  reading: {
    display: "flex",
    alignItems: "center",
    columnGap: tokens.spacingHorizontalS,
    minWidth: 0,
  },
  // The page's own level-one heading, read by a screen reader and drawn nowhere: the
  // strip already says Releases, and the panel's visible title is GitHub's. Its own, as
  // Standup, Triage and Org each have theirs -- the shell's fallback would say the nav
  // entry, "Team Agile".
  heading: {
    position: "absolute",
    width: "1px",
    height: "1px",
    margin: "-1px",
    padding: 0,
    overflow: "hidden",
    clipPath: "inset(50%)",
    whiteSpace: "nowrap",
    border: 0,
  },
});

/** The page's level-one heading: the tab's name. */
export const RELEASES_HEADING = "Releases";

/** What a row's state badge says: the panel's own words (ado/milestones.ts). */
export const STAGE_WORDS: Record<AwardStage, string> = MILESTONE_STAGE_WORDS;

export function MilestonesPage() {
  const styles = useStyles();
  const { data: env, isLoading: envLoading } = useGetEnvQuery();
  const space = env?.config?.activeSpace ?? "";
  const { data, isLoading, isFetching, error } = useGetRitualMilestonesQuery(space, {
    skip: envLoading,
  });
  // The pager's own read (RTK dedups it: one fetch), to know whether a release frame is drawn.
  const releases = useGetReleasesQuery();
  const frameDrawn =
    !releases.isLoading &&
    !releases.error &&
    !!releases.data &&
    releases.data.ok &&
    releasePages(releases.data).length > 0;
  const [refreshMilestones, refresh] = useRefreshRitualMilestonesMutation();
  const refreshing = refresh.isLoading;
  const readable = !!data && !error && data.tracker.ok;
  const slug = data?.space || space;
  const list = useMemo(() => (readable ? orderMilestones(data.milestones) : []), [readable, data]);

  // The ONE award this visit owes, decided once when the list first reads: the most
  // recently reached milestone with no mark. Decided while rendering (React's
  // "adjusting state when a prop changes") from the marks, and every pending mark --
  // this one and the backlog behind it -- is set in a layout effect, before the
  // dialog's first paint. So a later stage of the data (the env's slug arriving, a
  // refetch with a new list) reads the marks and finds nothing pending, and closing
  // the dialog by any route leaves them in place.
  const [visit, setVisit] = useState<{
    shown: Milestone[];
    slug: string;
  } | null>(null);
  if (visit === null && readable) setVisit({ shown: pickAwards(slug, list), slug });
  useLayoutEffect(() => {
    if (visit) markAwarded(visit.slug, visit.shown);
  }, [visit]);
  const awarding = visit?.shown ?? [];
  const stageOf = (m: Milestone): AwardStage =>
    awarding.some((a) => awardKey(slug, a) === awardKey(slug, m))
      ? milestoneStage(m)
      : awardStage(slug, m);

  const loading = envLoading || isLoading;
  const failure = loading
    ? undefined
    : error || !data
      ? "The agent did not answer. Nothing was read."
      : !data.tracker.ok
        ? data.tracker.reason
        : // The latest Refresh did not read: say so, rather than the kept rows looking
          // refreshed (the agent keeps the older read when a refresh fails).
          refresh.error
          ? "The agent did not answer. Nothing was read."
          : refresh.data && !refresh.data.tracker.ok
            ? refresh.data.tracker.reason
            : undefined;

  // The read answered and the repository has no milestones at all, AND a release's own
  // "GitHub milestones" frame is on the page to say so: then the full panel is not drawn
  // (no gap). A wait or a failure -- of this read, a Refresh, or the releases read, which
  // leaves no frame -- is not "none": those keep the panel and its sentences.
  const none = !loading && !failure && readable && list.length === 0 && frameDrawn;

  return (
    <div className={styles.page}>
      <h1 className={styles.heading}>{RELEASES_HEADING}</h1>
      <ReleasesPager />
      {loading && (
        <div className={styles.reading} data-milestones-reading="">
          <FlagRegular />
          <Text weight="semibold">{GITHUB_MILESTONES}</Text>
          <Spinner size="tiny" labelPosition="after" label="Reading the GitHub milestones..." />
        </div>
      )}
      {!loading && !none && (
        <MilestonesPanel
          milestones={list}
          loading={loading}
          failure={failure}
          stageOf={stageOf}
          refresh={{
            onClick: () => void refreshMilestones(space),
            isFetching: isFetching || refreshing,
            disabled: loading,
          }}
        />
      )}
      {awarding.length > 0 && (
        <AwardDialog
          milestones={awarding}
          onClose={() => setVisit((v) => (v ? { ...v, shown: [] } : v))}
        />
      )}
    </div>
  );
}
