/**
 * The GitHub milestones panel: one card item per milestone of the Space's tracker,
 * in the shared order, with the tracker's own counts on its bar. ONE panel, drawn
 * in two places (#321): the Stats tab's card (MilestonesCard.tsx, core) and Team
 * Agile's Releases tab (solitaireAgile/MilestonesPage.tsx). The data comes in;
 * the panel reads nothing itself, so each place keeps its own route, gate and
 * empty sentences while a milestone reads the same in both.
 *
 * The rule between the halves: the module imports this panel, and this file
 * imports nothing of the module. A row's `awarded` badge is the one thing only
 * Team Agile can say, so the place that draws the panel answers `stageOf`; the
 * core's card leaves it out, and its rows read their stage.
 *
 * Labelled as GitHub's, per the releases design ("Two words, never mixed"): the
 * title and each row say "GitHub milestone", never the toolkit's own release.
 */
import { makeStyles } from "@fluentui/react-components";
import { FlagRegular, TrophyRegular } from "@fluentui/react-icons";
import { ROW } from "../../shared/CardActions";
import type { EmptyMessage } from "../../shared/EmptyState";
import type { BadgeSpec, CompactItemData, MetaItem } from "../../shell/CardItem";
import { ListPanel } from "../../shell/kinds/ListPanel";
import type { RefreshSlot, StatRow } from "../../shell/kinds/ListPanel";
import { roleTokens } from "../../shell/themeRoles";
import type { Milestone } from "./api.ado";
import {
  GITHUB_MILESTONE,
  GITHUB_MILESTONES,
  MILESTONE_STAGE_WORDS,
  countWords,
  dayWords,
  milestoneStage,
  milestoneStateWords,
  milestoneTally,
  orderMilestones,
} from "./milestones";
import type { MilestoneBadgeStage } from "./milestones";

const useStyles = makeStyles({
  // The trophy an awarded row wears: the role's gold, the same in every theme's weight.
  trophy: { color: roleTokens.trophyReached },
});

/** The awarded row's trophy, in the `trophyReached` role. */
function AwardedTrophy() {
  const styles = useStyles();
  return <TrophyRegular className={styles.trophy} />;
}

const STAGE_COLOR: Record<MilestoneBadgeStage, NonNullable<BadgeSpec["color"]>> = {
  "in flight": "brand",
  reached: "success",
  awarded: "success",
  // Neutral: closing a milestone before it is reached is a choice, not a failure.
  "not reached": "informative",
  empty: "subtle",
};

/** A milestone row's badge: its stage, and the trophy once it is awarded. */
export function milestoneBadge(stage: MilestoneBadgeStage): BadgeSpec {
  return {
    label: MILESTONE_STAGE_WORDS[stage],
    color: STAGE_COLOR[stage],
    appearance: stage === "awarded" ? "outline" : "tint",
    ...(stage === "awarded" ? { glyph: <AwardedTrophy /> } : {}),
  };
}

/**
 * The ONE mapping from a milestone to the shell's list item, shared by both places
 * the panel is drawn. Compact: a milestone has no description. Its bar is the
 * tracker's two numbers in the release roles; its meta band says the source, the
 * due day and what is left on the tracker; its one action is the milestone on GitHub.
 */
export function milestoneItem(
  m: Milestone,
  stage: MilestoneBadgeStage = milestoneStage(m),
): CompactItemData {
  const meta: MetaItem[] = [{ text: GITHUB_MILESTONE }];
  const due = dayWords(m.due);
  if (due) meta.push({ text: `due ${due}` });
  const left = milestoneStateWords(m);
  // Plain, as every meta word: a nudge, not a failure -- the warning tone is kept
  // for what went wrong.
  if (left) meta.push({ text: left });
  return {
    id: `${m.repo}#${m.number}`,
    title: m.title,
    badges: [milestoneBadge(stage)],
    progress: {
      done: m.closed,
      total: m.open + m.closed,
      label: countWords(m),
      tone: "release",
    },
    meta,
    // Visible "Open on GitHub"; named "Open on GitHub: <title>", so a list of them is told apart.
    primary: ROW.external.action({ detail: "GitHub", href: m.url, subject: m.title }),
  };
}

/** The tile row above the list: reached, in flight, issues left. */
export function milestoneLead(list: Milestone[]): StatRow {
  const tally = milestoneTally(list);
  return {
    label: "GitHub milestones at a glance",
    stats: [
      { id: "reached", count: tally.reached, label: "reached" },
      { id: "in-flight", count: tally.inFlight, label: "in flight" },
      { id: "left", count: tally.left, label: "issues left" },
    ],
  };
}

/** The sentence for a read that failed, in both places. */
export const MILESTONES_UNREAD = "Could not read the GitHub milestones";

export interface MilestonesPanelProps {
  /** The rows as read, in any order: the panel orders them. */
  milestones: Milestone[];
  /** Present while the place is still reading. */
  loading: boolean;
  /** Why nothing could be read, in one sentence; set, it stands in place of the rows. */
  failure?: string;
  /** A row's badge where the place knows more than the stage (Team Agile's awarded). */
  stageOf?: (m: Milestone) => MilestoneBadgeStage;
  /** The header's Refresh: reads the tracker again past the agent's kept read. */
  refresh?: RefreshSlot;
}

export function MilestonesPanel({
  milestones,
  loading,
  failure,
  stageOf,
  refresh,
}: MilestonesPanelProps) {
  const list = failure ? [] : orderMilestones(milestones);
  const icon = <FlagRegular />;
  const empty: EmptyMessage = failure
    ? { icon, tone: "unread", title: MILESTONES_UNREAD, detail: failure }
    : {
        icon,
        title: "No GitHub milestones yet",
        detail:
          "GitHub milestones are made on GitHub; each one shows here with how far along it is.",
      };
  return (
    <ListPanel
      title={GITHUB_MILESTONES}
      icon={icon}
      density="compact"
      items={list}
      item={(m) => milestoneItem(m, stageOf ? stageOf(m) : milestoneStage(m))}
      lead={list.length ? { stats: [milestoneLead(list)] } : undefined}
      refresh={refresh}
      empty={empty}
      loading={loading ? { label: "Reading the GitHub milestones..." } : undefined}
    />
  );
}
