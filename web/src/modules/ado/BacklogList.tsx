import { useState } from "react";
import type { MouseEvent } from "react";
import { useNavigate } from "react-router";
import {
  Badge,
  Button,
  Caption1,
  Link,
  Select,
  Subtitle2,
  Text,
  makeStyles,
  mergeClasses,
  tokens,
} from "@fluentui/react-components";
import { ChevronRightRegular, TextNumberListLtrRegular } from "@fluentui/react-icons";
import { CardActions, ROW } from "../../shared/CardActions";
import { EmptyState } from "../../shared/EmptyState";
import type { EmptyMessage } from "../../shared/EmptyState";
import { InfoTip } from "../../shared/InfoTip";
import { Pagination } from "../../shared/Pagination";
import { PanelFrame } from "../../shared/PanelFrame";
import { RefreshButton } from "../../shared/RefreshButton";
import { useGetEnvQuery } from "../../shell/api";
import { ROUTES as TEAM_AGILE } from "../solitaireAgile/paths";
import { useGetBacklogQuery, useGetTriageWaitingQuery, useRefreshBacklogMutation } from "./api.ado";
import {
  BACKLOG_SORTS,
  backlogCountLine,
  backlogGroups,
  itemFields,
  openedLabel,
  sortItems,
  sortLabel,
  triageWaiting,
} from "./backlogGroups";
import type { BacklogGroup, BacklogItem, BacklogSort } from "./backlogGroups";
import { trackerName } from "./TrackerBadge";

// The Backlog list (design "Backlog: a stack-ranked list"): a GitHub Space's
// cards, release by release in rank order, then the cards with no release and
// the open issues no card holds. READ-ONLY: nothing on it writes -- a sort is
// a view, and ranking stays the CLI's `Plan -Rank` for now. The agent decides
// every item's release (GET /api/backlog); backlogGroups.ts arranges what it
// gave. Each group is a table, so a screen reader walks it by row and column.
//
// The tab is absent wherever the plan has no `backlog-list` (homeTabs.ts): a
// local Space, an Azure DevOps one. Its Triage link is drawn, and Team Agile's
// triage read is asked for, only where Team Agile is on.

/** How many issues with no card one page shows. */
export const ISSUES_PAGE_SIZE = 25;

/** The width at and under which Type and Opened fold under the title. */
const TABLET_FOLD = "@media (max-width: 1024px)";

const PURPOSE =
  "What comes next, in order: rank 1 is the next thing to pull in its release. Learn more in the docs.";

const useStyles = makeStyles({
  head: { display: "flex", alignItems: "center", gap: tokens.spacingHorizontalS, minWidth: 0 },
  headText: { display: "flex", flexDirection: "column", minWidth: 0 },
  count: { color: tokens.colorNeutralForeground3 },
  right: {
    display: "flex",
    alignItems: "center",
    gap: tokens.spacingHorizontalS,
    flexWrap: "wrap",
  },
  triage: { display: "inline-flex", alignItems: "center", gap: tokens.spacingHorizontalXXS },
  view: {
    display: "flex",
    alignItems: "center",
    justifyContent: "space-between",
    gap: tokens.spacingHorizontalS,
    padding: `${tokens.spacingVerticalXS} ${tokens.spacingHorizontalM}`,
    border: `${tokens.strokeWidthThin} dashed ${tokens.colorNeutralStroke1}`,
    borderRadius: tokens.borderRadiusMedium,
    color: tokens.colorNeutralForeground2,
  },
  group: {
    marginTop: tokens.spacingVerticalM,
    border: `${tokens.strokeWidthThin} solid ${tokens.colorNeutralStroke2}`,
    borderRadius: tokens.borderRadiusMedium,
    backgroundColor: tokens.colorNeutralBackground1,
    overflow: "hidden",
  },
  table: { width: "100%", borderCollapse: "collapse", tableLayout: "fixed" },
  // The caption stays a table caption -- a flex caption can lose its table
  // semantics -- and the line inside it is the flex row.
  caption: {
    textAlign: "start",
    padding: `${tokens.spacingVerticalS} ${tokens.spacingHorizontalM}`,
  },
  captionLine: { display: "flex", alignItems: "baseline", gap: tokens.spacingHorizontalS },
  hint: { color: tokens.colorNeutralForeground3 },
  th: {
    textAlign: "start",
    fontWeight: tokens.fontWeightRegular,
    fontSize: tokens.fontSizeBase200,
    color: tokens.colorNeutralForeground3,
    padding: `${tokens.spacingVerticalXXS} ${tokens.spacingHorizontalS}`,
    borderBottom: `${tokens.strokeWidthThin} solid ${tokens.colorNeutralStroke2}`,
  },
  td: {
    padding: `${tokens.spacingVerticalXS} ${tokens.spacingHorizontalS}`,
    borderBottom: `${tokens.strokeWidthThin} solid ${tokens.colorNeutralStroke3}`,
    fontSize: tokens.fontSizeBase200,
    verticalAlign: "middle",
    overflow: "hidden",
  },
  rank: { width: "3.5rem", textAlign: "end", fontVariantNumeric: "tabular-nums" },
  type: { width: "8rem" },
  sev: { width: "4.5rem" },
  card: { width: "8rem" },
  opened: { width: "7.5rem", whiteSpace: "nowrap" },
  link: { width: "2.75rem", textAlign: "end" },
  // Type and Opened as their own columns on a desktop; at tablet width they fold
  // under the title, so the title keeps the room it needs.
  wide: { [TABLET_FOLD]: { display: "none" } },
  fold: {
    display: "none",
    [TABLET_FOLD]: {
      display: "flex",
      gap: tokens.spacingHorizontalS,
      alignItems: "center",
      marginTop: tokens.spacingVerticalXXS,
      color: tokens.colorNeutralForeground3,
    },
  },
  issueLine: { display: "flex", alignItems: "center", gap: tokens.spacingHorizontalS, minWidth: 0 },
  number: {
    color: tokens.colorBrandForeground1,
    fontVariantNumeric: "tabular-nums",
    flexShrink: 0,
  },
  title: { overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap", minWidth: 0 },
  // The row a GitHub milestone placed, not its card: a small dashed mark.
  mark: {
    flexShrink: 0,
    padding: `0 ${tokens.spacingHorizontalXS}`,
    border: `${tokens.strokeWidthThin} dashed ${tokens.colorNeutralStroke1}`,
    borderRadius: tokens.borderRadiusSmall,
    fontSize: tokens.fontSizeBase100,
    color: tokens.colorNeutralForeground2,
    whiteSpace: "nowrap",
  },
  muted: { color: tokens.colorNeutralForeground3 },
  srOnly: {
    position: "absolute",
    width: "1px",
    height: "1px",
    overflow: "hidden",
    clip: "rect(0 0 0 0)",
    whiteSpace: "nowrap",
  },
  foot: {
    display: "flex",
    justifyContent: "flex-end",
    alignItems: "center",
    gap: tokens.spacingHorizontalS,
    padding: `${tokens.spacingVerticalXS} ${tokens.spacingHorizontalM}`,
  },
});

export const FROM_MILESTONE = "from GitHub milestone";
export const NO_CARD_YET = "No card yet";
const NONE = "—";

function ItemRow({ item }: { item: BacklogItem }) {
  const styles = useStyles();
  const f = itemFields(item);
  const card = item.kind === "card" ? item.row : null;
  const issue = item.kind === "issue" ? item.issue : null;
  const number = card ? card.number : issue!.number;
  const url = card ? card.url : issue!.url;
  const fromMilestone = card ? card.from_milestone : issue!.from_milestone;
  const typePill = f.type ? (
    <Badge appearance="outline" size="small" color="informative">
      {f.type}
    </Badge>
  ) : (
    <span className={styles.muted}>{NONE}</span>
  );
  const opened = openedLabel(f.opened);
  return (
    <tr>
      <td className={mergeClasses(styles.td, styles.rank)}>{card?.rank ?? ""}</td>
      <td className={styles.td}>
        <div className={styles.issueLine}>
          <span className={styles.number}>{number !== null ? `#${number}` : card!.id}</span>
          <Text size={200} className={styles.title} title={f.title}>
            {f.title}
          </Text>
          {fromMilestone ? <span className={styles.mark}>{FROM_MILESTONE}</span> : null}
        </div>
        <div className={styles.fold} data-fold="">
          {f.type ? typePill : null}
          {opened ? <Caption1>{opened}</Caption1> : null}
        </div>
      </td>
      <td className={mergeClasses(styles.td, styles.type, styles.wide)}>{typePill}</td>
      <td className={mergeClasses(styles.td, styles.sev)}>
        {f.severity || <span className={styles.muted}>{NONE}</span>}
      </td>
      <td className={mergeClasses(styles.td, styles.card)}>
        {card ? card.state : <span className={styles.muted}>{NO_CARD_YET}</span>}
      </td>
      <td className={mergeClasses(styles.td, styles.opened, styles.wide)}>{opened}</td>
      <td className={mergeClasses(styles.td, styles.link)}>
        {url ? (
          <CardActions
            primaryAction={ROW.external.action({
              detail: trackerName("github"),
              href: url,
              subject: number !== null ? `#${number}` : undefined,
            })}
          />
        ) : null}
      </td>
    </tr>
  );
}

function GroupTable({
  group,
  sort,
  severities,
}: {
  group: BacklogGroup;
  sort: BacklogSort;
  severities: string[];
}) {
  const styles = useStyles();
  const [page, setPage] = useState(0);
  const items = sortItems(group.items, sort, severities);
  const paged = group.kind === "issues";
  const pages = paged ? Math.max(1, Math.ceil(items.length / ISSUES_PAGE_SIZE)) : 1;
  const at = Math.min(page, pages - 1);
  const shown = paged ? items.slice(at * ISSUES_PAGE_SIZE, (at + 1) * ISSUES_PAGE_SIZE) : items;
  return (
    // A plain box, not a landmark: the captioned table already names the group.
    <div className={styles.group} data-group={group.kind}>
      <table className={styles.table}>
        <caption className={styles.caption}>
          <span className={styles.captionLine}>
            <Subtitle2>{group.title}</Subtitle2>
            <Caption1 className={styles.hint}>{group.hint}</Caption1>
          </span>
        </caption>
        <thead>
          <tr>
            <th scope="col" className={mergeClasses(styles.th, styles.rank)}>
              Rank
            </th>
            <th scope="col" className={styles.th}>
              Issue
            </th>
            <th scope="col" className={mergeClasses(styles.th, styles.type, styles.wide)}>
              Type
            </th>
            <th scope="col" className={mergeClasses(styles.th, styles.sev)}>
              Sev
            </th>
            <th scope="col" className={mergeClasses(styles.th, styles.card)}>
              Card
            </th>
            <th scope="col" className={mergeClasses(styles.th, styles.opened, styles.wide)}>
              Opened
            </th>
            <th scope="col" className={mergeClasses(styles.th, styles.link)}>
              <span className={styles.srOnly}>Open on {trackerName("github")}</span>
            </th>
          </tr>
        </thead>
        <tbody>
          {shown.map((item) => (
            <ItemRow key={item.key} item={item} />
          ))}
        </tbody>
      </table>
      {paged && pages > 1 ? (
        <div className={styles.foot}>
          <Pagination page={at} totalPages={pages} onPageChange={setPage} />
        </div>
      ) : null}
    </div>
  );
}

export function BacklogList() {
  const styles = useStyles();
  const navigate = useNavigate();
  const { data: env } = useGetEnvQuery();
  const { data, isLoading, isFetching, error } = useGetBacklogQuery();
  const [refreshBacklog, refresh] = useRefreshBacklogMutation();
  const teamAgile = !!env?.features?.solitaireAgile;
  // Team Agile's triage read, for the link's count alone -- never asked where it is off.
  const { data: triage } = useGetTriageWaitingQuery(undefined, { skip: !teamAgile });
  const [sort, setSort] = useState<BacklogSort>("rank");

  const groups = backlogGroups(data);
  const severities = data?.severities ?? [];
  const waiting = triage?.tracker?.ok ? triageWaiting(triage.groups) : 0;
  const icon = <TextNumberListLtrRegular />;
  const empty: EmptyMessage | undefined = isLoading
    ? undefined
    : error || !data
      ? {
          icon,
          tone: "unread",
          title: "Could not read the backlog",
          detail: "The agent did not answer. Nothing was read.",
        }
      : groups.length === 0
        ? data.tracker.ok
          ? { icon, title: "Nothing waiting", detail: "No card is planned and no issue is open." }
          : { icon, title: "No card is planned", detail: data.tracker.reason }
        : undefined;
  // Why the open issues are not listed: the tracker's sentence, once, at the foot.
  const trackerReason = data && !data.tracker.ok ? data.tracker.reason : "";
  const openTriage = (e: MouseEvent) => {
    e.preventDefault();
    navigate(TEAM_AGILE.triage);
  };

  return (
    <PanelFrame
      loading={isLoading}
      loadingLabel="Reading the backlog..."
      empty={empty ? <EmptyState {...empty} /> : undefined}
      footerLeft={
        trackerReason && groups.length > 0 ? (
          <Caption1 role="note" className={styles.hint}>
            {trackerReason}
          </Caption1>
        ) : undefined
      }
      headerLeft={
        <div className={styles.head}>
          {icon}
          <div className={styles.headText}>
            <span className={styles.head}>
              <Subtitle2>Backlog{data?.space ? ` — ${data.space}` : ""}</Subtitle2>
              <InfoTip content={PURPOSE} label="About the backlog" />
            </span>
            {data ? <Caption1 className={styles.count}>{backlogCountLine(data)}</Caption1> : null}
          </div>
        </div>
      }
      headerRight={
        <div className={styles.right}>
          <Select
            size="small"
            value={sort}
            aria-label="Sort"
            onChange={(_e, d) => setSort(d.value as BacklogSort)}
          >
            {BACKLOG_SORTS.map((s) => (
              <option key={s.value} value={s.value}>
                {s.label}
              </option>
            ))}
          </Select>
          {teamAgile && waiting > 0 ? (
            <Link href={TEAM_AGILE.triage} onClick={openTriage} className={styles.triage}>
              {waiting} {waiting === 1 ? "issue" : "issues"} waiting for triage
              <ChevronRightRegular aria-hidden="true" />
            </Link>
          ) : null}
          <RefreshButton
            onClick={() => void refreshBacklog()}
            isFetching={(isFetching && !isLoading) || refresh.isLoading}
            disabled={isLoading}
          />
        </div>
      }
    >
      {sort !== "rank" ? (
        <div className={styles.view} role="status">
          <Caption1>
            Sorted by {sortLabel(sort).toLowerCase()}: a view, nothing is written. Ranking works in
            rank order only.
          </Caption1>
          <Button size="small" appearance="secondary" onClick={() => setSort("rank")}>
            Back to rank order
          </Button>
        </div>
      ) : null}
      {groups.map((g) => (
        <GroupTable key={g.key} group={g} sort={sort} severities={severities} />
      ))}
    </PanelFrame>
  );
}
