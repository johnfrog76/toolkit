import { useState } from "react";
import { useUserRefetch } from "../../hooks/useUserRefetch";
import {
  Card,
  Subtitle2,
  Body1,
  Caption1,
  Badge,
  Button,
  Tooltip,
  makeStyles,
  tokens,
} from "@fluentui/react-components";
import { RefreshButton } from "../../shared/RefreshButton";
import { PanelFrame } from "../../shared/PanelFrame";
import { CardActions, ROW, defineRowMoves } from "../../shared/CardActions";
import { trackerName } from "./TrackerBadge";
import { CommentRegular, CloudRegular } from "@fluentui/react-icons";
import { useGetPrsQuery, useFetchPrCommentsMutation, type PRInfo } from "./api.ado";
import { getProjectTag } from "./repoTags";
import { ALL_VALUE } from "./axisOptions";
import { FOCUS_WORDS, NEEDS_YOU } from "./focusWords";
import { useFocusChoice } from "./focusChoices";
import { focusFilterButton } from "../../shared/FilterBar";
import { narrowedCount } from "../../shared/filterAxes";
import { filteredEmptyMessage, inForce } from "./filteredEmpty";
import { FOCUS_AXIS_LABEL } from "./focusFilterAxes";
import { PR_ROLE, needsYou, threadsUncounted } from "./needsYou";
import { BranchRequestRegular } from "@fluentui/react-icons";
import { EmptyState } from "../../shared/EmptyState";
import type { EmptyMessage } from "../../shared/EmptyState";
import { CodeSpans } from "../../shared/CodeSpans";
import { UnansweredLine } from "./UnansweredLine";

/** A pull request's own move. Its page is the tracker's, so the row's one
 *  exposed action is the vocabulary's external link. */
const PR_MOVES = defineRowMoves("pr", {
  fetchComments: { word: "Fetch PR comments", icon: CommentRegular },
});

const useStyles = makeStyles({
  prCard: {
    marginTop: tokens.spacingVerticalS,
    padding: tokens.spacingVerticalS,
    backgroundColor: tokens.colorNeutralBackgroundAlpha,
  },
  prHeader: {
    display: "flex",
    alignItems: "flex-start",
    justifyContent: "space-between",
    gap: tokens.spacingHorizontalS,
  },
  prTitle: {
    flex: 1,
    minWidth: 0,
    display: "-webkit-box",
    WebkitLineClamp: 2,
    WebkitBoxOrient: "vertical" as const,
    overflow: "hidden",
  },
  metaRow: {
    display: "flex",
    gap: tokens.spacingHorizontalM,
    flexWrap: "wrap" as const,
    marginTop: tokens.spacingVerticalXS,
    alignItems: "center",
  },
  branchRow: {
    display: "flex",
    gap: tokens.spacingHorizontalXS,
    alignItems: "center",
    marginTop: tokens.spacingVerticalXS,
  },
  branchName: {
    fontFamily: "monospace",
    fontSize: tokens.fontSizeBase200,
  },
  // A quiet fact, never a warning: what Needs you could not count.
  uncounted: {
    display: "block",
    color: tokens.colorNeutralForeground3,
    fontSize: tokens.fontSizeBase200,
  },
  // The notes under the rows, as one block: what is missing from the list
  // first, then what qualifies the rows shown, at the gap the rows end on.
  foot: {
    display: "flex",
    flexDirection: "column",
    rowGap: tokens.spacingVerticalS,
    marginTop: tokens.spacingVerticalS,
  },
});

function roleBadgeColor(role: string): "brand" | "informative" {
  return role === PR_ROLE.author ? "brand" : "informative";
}

/** My Pull Requests takes the drawer's search and project row, and NOT its type
 *  row, on purpose: a pull request has no type of its own. The tracker gives it
 *  none, so any type put on it here would be a guess -- and a row hidden by a
 *  guess is worse than one the chip left alone. The other three
 *  Focus panels each have a type to read: a card's heading, a work item's own
 *  type, a review row's card. */
export function MyPRs({
  filter = "",
  activeRepo = null,
}: {
  filter?: string;
  activeRepo?: string | null;
}) {
  const styles = useStyles();
  const { data, isLoading, error, isFetching, refetch } = useGetPrsQuery();
  const [fetchComments] = useFetchPrCommentsMutation();
  const [fetchingPrIds, setFetchingPrIds] = useState<Set<number>>(new Set());
  // The role is the address's (focusChoices.ts), chosen in the page's bar (PR role):
  // "Needs you" until another is chosen.
  const [roleFilter, setRoleFilter] = useFocusChoice("prRole");

  const [userRefetching, handleRefetch] = useUserRefetch(isFetching, refetch);

  // The row knows where its pull request lives, so it says so: the CLI then
  // reads that repository rather than a default project, which on a Space
  // whose first project is boards-only has no repository to read.
  const handleFetchComments = async (pr: PRInfo) => {
    const prId = pr.pull_request_id;
    setFetchingPrIds((prev: Set<number>) => new Set(prev).add(prId));
    try {
      await fetchComments({
        pullRequestId: prId,
        project: pr.project,
        repository: pr.repo,
      }).unwrap();
    } finally {
      setFetchingPrIds((prev: Set<number>) => {
        const next = new Set(prev);
        next.delete(prId);
        return next;
      });
    }
  };

  const allPrs = data?.prs ?? [];
  const repoFiltered = activeRepo ? allPrs.filter((pr) => pr.project === activeRepo) : allPrs;
  const needsYouView = roleFilter === NEEDS_YOU.value;
  const roleFiltered =
    roleFilter === ALL_VALUE
      ? repoFiltered
      : needsYouView
        ? repoFiltered.filter(needsYou)
        : repoFiltered.filter((pr) => pr.role === roleFilter);
  // Your pull requests Needs you left out without counting their threads.
  const uncounted = needsYouView ? repoFiltered.filter(threadsUncounted).length : 0;
  const uncountedLine = FOCUS_WORDS.prs.uncounted(uncounted);
  // "Show all roles": the bar's PR role to All roles, through the same setter, so its chip,
  // its count and the address follow; the focus goes to the bar's Filters button, never
  // lost to the page when the empty state the button sat in goes.
  const showAllRoles = () => {
    setRoleFilter(ALL_VALUE);
    focusFilterButton();
  };
  const matchesPrSearch = (pr: PRInfo) =>
    pr.title.toLowerCase().includes(filter.toLowerCase()) ||
    pr.source_branch.toLowerCase().includes(filter.toLowerCase());
  const filteredPrs = filter ? roleFiltered.filter(matchesPrSearch) : roleFiltered;
  // The bar's filters this list honours, in its order, as the empty state names them.
  const prFilters = inForce<PRInfo>(
    activeRepo && {
      label: FOCUS_AXIS_LABEL.project,
      value: activeRepo,
      keeps: (pr) => pr.project === activeRepo,
    },
    roleFilter !== ALL_VALUE && {
      label: FOCUS_AXIS_LABEL.prRole,
      value: needsYouView ? NEEDS_YOU.label : roleFilter,
      keeps: (pr) => (needsYouView ? needsYou(pr) : pr.role === roleFilter),
    },
  );

  const prIcon = <BranchRequestRegular />;
  // The agent answered that Azure DevOps did not: nothing was read.
  const readFailed = data?.ok === false;
  const failed = !!error || readFailed;
  const unansweredNote =
    !failed && allPrs.length > 0 && data?.unanswered?.length ? (
      <UnansweredLine projects={data.unanswered} noun="pull requests" />
    ) : null;
  const emptyMessage: EmptyMessage | undefined = error
    ? "status" in error && error.status === 503
      ? {
          icon: prIcon,
          tone: "unread",
          title: "Azure DevOps is not set up",
          detail: "This Space has no address to ask. Give it one in Settings.",
        }
      : {
          icon: prIcon,
          tone: "unread",
          title: "Could not load your pull requests",
          detail: "Azure DevOps did not answer. Nothing was read.",
        }
    : readFailed
      ? // The agent answered that Azure DevOps did not: a failed read, drawn
        // as one, with the agent's one sentence (what to do, no tool output).
        {
          icon: prIcon,
          tone: "unread",
          title: "Could not load your pull requests",
          // A command in the sentence is drawn as code, not as backticks.
          detail: data?.reason ? (
            <CodeSpans text={data.reason} />
          ) : (
            "Azure DevOps did not answer. Nothing was read."
          ),
        }
      : filteredPrs.length > 0
        ? undefined
        : allPrs.length === 0
          ? // A stated reason beats an empty state. The agent sends one only when
            // the emptiness is a gap the reader can close -- an identity it could
            // not resolve -- and rendering that as "No active PRs" is exactly the
            // silence this replaced. So the reason is the second line, under the fact.
            {
              icon: prIcon,
              title: "No active pull requests",
              detail:
                data?.reason ?? "Ones you open, and ones waiting on your review, show up here.",
            }
          : // Needs you emptied the list. When the repo filter emptied it first,
            // that is the filter's state, said as it always was.
            needsYouView && !filter && repoFiltered.length > 0
            ? {
                icon: prIcon,
                tone: "filtered",
                title: FOCUS_WORDS.prs.emptyTitle,
                detail: FOCUS_WORDS.prs.emptyDetail(repoFiltered.length),
                action: (
                  <Button size="small" appearance="outline" onClick={showAllRoles}>
                    {FOCUS_WORDS.prs.showAll}
                  </Button>
                ),
                note: uncountedLine,
              }
            : {
                icon: prIcon,
                tone: "filtered",
                // The search, then each filter that hides a row, as every Focus panel says it.
                ...filteredEmptyMessage({
                  noun: "pull requests",
                  search: filter,
                  rows: allPrs,
                  matchesSearch: matchesPrSearch,
                  filters: prFilters,
                }),
              };

  return (
    <PanelFrame
      scrollable
      loading={isLoading || isFetching}
      loadingLabel="Fetching pull requests..."
      headerLeft={
        <>
          <CloudRegular />
          <Subtitle2>My Pull Requests</Subtitle2>
        </>
      }
      headerRight={
        <>
          <RefreshButton onClick={handleRefetch} isFetching={userRefetching} disabled={isLoading} />
          {/* Nothing was read, so no count: left out rather than reading 0. */}
          {failed ? null : (
            <Badge color="informative" appearance="filled" size="large">
              {/* "2 of 9" while the bar or the search narrows the list. */}
              {narrowedCount(filteredPrs.length, allPrs.length, filteredPrs.length < allPrs.length)}
            </Badge>
          )}
        </>
      }
      empty={emptyMessage ? <EmptyState {...emptyMessage} /> : undefined}
      // Rows beside a project that did not answer: the list is real and short
      // of that project's, said in one quiet line under it. With rows shown it
      // heads the notes under the list; with every row filtered away it sits
      // under the empty state instead.
      footNote={filteredPrs.length === 0 ? (unansweredNote ?? undefined) : undefined}
    >
      {filteredPrs.map((pr) => (
        <Card key={pr.pull_request_id} className={styles.prCard} size="small" appearance="outline">
          <div className={styles.prHeader}>
            <div className={styles.prTitle}>
              <Body1>
                <strong>{pr.title}</strong>
              </Body1>
            </div>
            <CardActions
              primaryAction={ROW.external.action({ detail: trackerName("ado"), href: pr.url })}
              menuLabel={`Actions for ${pr.title}`}
              secondaryActions={[
                PR_MOVES.fetchComments.action({
                  busy: fetchingPrIds.has(pr.pull_request_id) ? "Fetching comments..." : undefined,
                  disabled: fetchingPrIds.has(pr.pull_request_id),
                  onClick: () => handleFetchComments(pr),
                }),
              ]}
            />
          </div>

          <div className={styles.metaRow}>
            <Tooltip
              content={`You are the ${pr.role.toLowerCase()} of this PR`}
              relationship="description"
            >
              <Badge color={roleBadgeColor(pr.role)} appearance="outline" size="medium">
                {pr.role}
              </Badge>
            </Tooltip>
            <Caption1>#{pr.pull_request_id}</Caption1>
            <Tooltip content={pr.project} relationship="description">
              <Badge color="informative" appearance="outline" size="small">
                {getProjectTag(pr.project)}
              </Badge>
            </Tooltip>
            <Caption1>{pr.created}</Caption1>
          </div>

          <div className={styles.branchRow}>
            <Caption1 className={styles.branchName}>{pr.source_branch}</Caption1>
            <Caption1>→</Caption1>
            <Caption1 className={styles.branchName}>{pr.target_branch}</Caption1>
          </div>
        </Card>
      ))}
      {filteredPrs.length > 0 && (unansweredNote || uncountedLine) ? (
        <div className={styles.foot}>
          {unansweredNote}
          {uncountedLine ? <Caption1 className={styles.uncounted}>{uncountedLine}</Caption1> : null}
        </div>
      ) : null}
    </PanelFrame>
  );
}
