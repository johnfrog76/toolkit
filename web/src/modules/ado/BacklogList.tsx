import {
  useCallback,
  useEffect,
  useId,
  useLayoutEffect,
  useRef,
  useState,
  useSyncExternalStore,
} from "react";
import type { KeyboardEvent, MouseEvent } from "react";
import { useNavigate } from "react-router";
import {
  Badge,
  Button,
  Caption1,
  Label,
  Link,
  Select,
  Spinner,
  Subtitle2,
  Text,
  makeStyles,
  mergeClasses,
  tokens,
} from "@fluentui/react-components";
import {
  ChevronRightRegular,
  DocumentAddRegular,
  FlagRegular,
  TextNumberListLtrRegular,
} from "@fluentui/react-icons";
import { CardActions, ROW, defineRowMoves } from "../../shared/CardActions";
import { EmptyState } from "../../shared/EmptyState";
import type { EmptyMessage } from "../../shared/EmptyState";
import { InfoTip } from "../../shared/InfoTip";
import { Pagination } from "../../shared/Pagination";
import { PanelFrame } from "../../shared/PanelFrame";
import { RefreshButton } from "../../shared/RefreshButton";
import { StatusMessage } from "../../shared/StatusMessage";
import { useGetEnvQuery } from "../../shell/api";
import { ROUTES as TEAM_AGILE } from "../solitaireAgile/paths";
import {
  useCreatePromptMutation,
  useGetBacklogQuery,
  useGetTriageWaitingQuery,
  usePlanCardMutation,
  useRefreshBacklogMutation,
} from "./api.ado";
import type { BacklogResponse, CommandResponse } from "./api.ado";
import {
  BACKLOG_SORTS,
  backFromTriageLine,
  backlogCountLine,
  backlogGroups,
  itemFields,
  itemNumber,
  itemRelease,
  landedNumbers,
  openedLabel,
  pickKey,
  releaseTitles,
  sortItems,
  sortLabel,
  triageWaiting,
} from "./backlogGroups";
import type { BacklogGroup, BacklogItem, BacklogSort } from "./backlogGroups";
import { BRIDGE_NETWORK_ERROR, buildMakeCardParams, commandResultMessage } from "./cliBridge";
import { markSeen, routedSinceSeen } from "./triageReturn";
import { trackerName } from "./TrackerBadge";

// The Backlog list (design "Backlog: a stack-ranked list"): a GitHub Space's
// cards, release by release in rank order, then the cards with no release and
// the open issues no card holds. A sort is a view, and ranking stays the CLI's
// `Plan -Rank` for now. The one write is placing an item with no release: its
// row's menu opens a picker under the row, and the item lands at the bottom of
// the release chosen -- `Plan -Milestone` through the bridge, after
// `NewPrompt <n> -ReadOnly` for an issue with no card, since ranks live on
// cards. The agent decides every item's release (GET /api/backlog);
// backlogGroups.ts arranges what it gave. Each group is a table, so a screen
// reader walks it by row and column.
//
// Back from Triage (triageReturn.ts): the issues Triage routed since the list
// last looked are counted in one quiet line, and the ones now in a release wear
// a `new` mark, until Dismiss or a reload.
//
// The tab is absent wherever the plan has no `backlog-list` (homeTabs.ts): a
// local Space, an Azure DevOps one. Its Triage link is drawn, and Team Agile's
// triage read is asked for, only where Team Agile is on.

/** How many issues with no card one page shows. */
export const ISSUES_PAGE_SIZE = 25;

/** The width at and under which Type and Opened fold under the title: one query, read
 *  by the CSS that hides the two columns and by the hook that counts what is drawn. */
const TABLET_FOLD_QUERY = "(max-width: 1024px)";
const TABLET_FOLD = `@media ${TABLET_FOLD_QUERY}`;

function subscribeFold(onChange: () => void): () => void {
  const list = window.matchMedia?.(TABLET_FOLD_QUERY);
  list?.addEventListener?.("change", onChange);
  return () => list?.removeEventListener?.("change", onChange);
}

/** Whether the table is folded (Type and Opened hidden). With no matchMedia, wide. */
function useTabletFold(): boolean {
  return useSyncExternalStore(
    subscribeFold,
    () => !!window.matchMedia?.(TABLET_FOLD_QUERY).matches,
    () => false,
  );
}

const PURPOSE = "What comes next, in order: rank 1 is the next thing to pull in its release.";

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
  // The quiet line above the sort banner, when both show.
  stacked: { marginBottom: tokens.spacingVerticalS },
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
  // The `new` mark: the milestone mark's shape, solid and in the row's own brand ink.
  newMark: {
    flexShrink: 0,
    padding: `0 ${tokens.spacingHorizontalXS}`,
    border: `${tokens.strokeWidthThin} solid ${tokens.colorBrandForeground1}`,
    borderRadius: tokens.borderRadiusSmall,
    backgroundColor: "transparent",
    fontSize: tokens.fontSizeBase100,
    color: tokens.colorBrandForeground1,
    whiteSpace: "nowrap",
  },
  // The picker's one cell, under the item's row: it starts under the Issue column.
  pickerCell: {
    padding: `${tokens.spacingVerticalS} ${tokens.spacingHorizontalM}`,
    // The Issue cell's text start: the rank column's 3.5rem and its two paddings, then
    // the Issue cell's own.
    paddingInlineStart: `calc(3.5rem + 3 * ${tokens.spacingHorizontalS})`,
    backgroundColor: tokens.colorNeutralBackground2,
    borderBottom: `${tokens.strokeWidthThin} solid ${tokens.colorNeutralStroke3}`,
  },
  pickerLine: {
    display: "flex",
    alignItems: "center",
    gap: tokens.spacingHorizontalS,
    flexWrap: "wrap",
  },
  pickerSelect: { width: "auto", maxWidth: "20rem" },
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
export const NEW_MARK = "new";
const NONE = "—";

/** The row menu's name starts with this; Cancel finds the row's menu by it. */
export const MENU_LABEL_PREFIX = "Actions for";
export const PLAN_IT = "Plan it";
export const MAKE_AND_PLAN = "Make the card and plan it";
export const PLANNING = "Planning…";
export const MAKING = "Making the card…";
export const NO_RELEASE_YET = "No release to choose yet";

/** The table's columns: rank, issue, type, sev, card, opened, the last control. */
const COLUMNS = 7;
/** The columns the fold hides: type and opened. */
const FOLDED_COLUMNS = 2;

/** The list's own moves, on a row with no release: the picker's two doors. */
const BACKLOG_MOVES = defineRowMoves("backlog", {
  chooseRelease: { word: "Choose its release…", icon: FlagRegular },
  makeCardAndChoose: { word: "Make a card and choose its release…", icon: DocumentAddRegular },
});

/** The one picker open on the list: whose, which release, and how its write is going. */
export interface Pick {
  key: string;
  release: string;
  /** "making" runs NewPrompt, "planning" runs Plan; "rest" is waiting on a person. */
  phase: "rest" | "making" | "planning";
  /** NewPrompt made the card: what is left is Plan alone. */
  made: boolean;
  /** The verb's refusal, shown in the picker as CreatePrompt shows one. */
  refusal: CommandResponse | null;
  /**
   * Where the focus is asked to go, once: the select when the picker opens, the
   * primary on a new refusal. The picker takes it and clears it, so a remount --
   * the row read back as a card -- moves nothing.
   */
  focus: "select" | "primary" | null;
}

/** What the rows need from the list's one picker. */
interface PickerProps {
  pick: Pick | null;
  releases: string[];
  newMarks: Set<number>;
  open: (item: BacklogItem) => void;
  choose: (release: string) => void;
  place: (item: BacklogItem) => void;
  cancel: () => void;
  clearRefusal: () => void;
  focused: () => void;
  /** The picker is going while it holds the focus: ask its next mount to put it back. */
  keepFocus: (key: string, where: "select" | "primary") => void;
}

function PickerRow({ item, picker }: { item: BacklogItem; picker: PickerProps }) {
  const styles = useStyles();
  const id = useId();
  const pick = picker.pick!;
  const selectRef = useRef<HTMLSelectElement>(null);
  const primaryRef = useRef<HTMLButtonElement>(null);
  const writing = pick.phase !== "rest";
  // The cell spans the columns drawn: folded, the two hidden ones are no columns at all,
  // and spanning them would hand them the table's spare width.
  const span = useTabletFold() ? COLUMNS - FOLDED_COLUMNS : COLUMNS;
  const refusal = pick.refusal;
  const wanted = pick.focus;
  const { focused } = picker;
  // Opening lands on the select; a new refusal on the primary, to try again or Cancel.
  // Asked once: a remount of this row with nothing asked leaves the focus where it is.
  useEffect(() => {
    if (!wanted) return;
    (wanted === "primary" ? primaryRef : selectRef).current?.focus();
    focused();
  }, [wanted, focused]);
  // A re-read that remounts the row (the issue read back as a card) takes this picker
  // away with the focus inside it: the one that replaces it puts the focus back on the
  // same control. Focus elsewhere at that moment is left where it is. A layout cleanup,
  // so the cell is still in the document when it runs.
  const cellRef = useRef<HTMLTableCellElement>(null);
  const { keepFocus } = picker;
  const key = pick.key;
  useLayoutEffect(() => {
    const cell = cellRef.current;
    const select = selectRef.current;
    return () => {
      const at = document.activeElement;
      if (!cell || !at || !cell.contains(at)) return;
      keepFocus(key, at === select ? "select" : "primary");
    };
  }, [keepFocus, key]);
  const asCard = item.kind === "card" || pick.made;
  const label =
    pick.phase === "making"
      ? MAKING
      : pick.phase === "planning"
        ? PLANNING
        : asCard
          ? PLAN_IT
          : MAKE_AND_PLAN;
  const onKeyDown = (e: KeyboardEvent) => {
    if (e.key === "Escape" && !writing) {
      e.preventDefault();
      picker.cancel();
    }
  };
  return (
    <tr data-picker={pick.key}>
      <td ref={cellRef} colSpan={span} className={styles.pickerCell} onKeyDown={onKeyDown}>
        <div className={styles.pickerLine}>
          <Label size="small" htmlFor={id}>
            Release
          </Label>
          <Select
            id={id}
            ref={selectRef}
            size="small"
            className={styles.pickerSelect}
            value={pick.release}
            disabled={writing}
            onChange={(_e, d) => picker.choose(d.value)}
          >
            {picker.releases.map((r) => (
              <option key={r} value={r}>
                {r}
              </option>
            ))}
          </Select>
          <Button
            ref={primaryRef}
            size="small"
            appearance="primary"
            disabledFocusable={writing}
            icon={writing ? <Spinner size="extra-tiny" aria-hidden="true" /> : undefined}
            onClick={() => picker.place(item)}
          >
            {label}
          </Button>
          <Button size="small" appearance="subtle" disabled={writing} onClick={picker.cancel}>
            Cancel
          </Button>
        </div>
        {refusal ? (
          <StatusMessage status="error" onDismiss={picker.clearRefusal}>
            {commandResultMessage(refusal, "")}
          </StatusMessage>
        ) : null}
      </td>
    </tr>
  );
}

function ItemRow({ item, picker }: { item: BacklogItem; picker: PickerProps }) {
  const styles = useStyles();
  const f = itemFields(item);
  const card = item.kind === "card" ? item.row : null;
  const issue = item.kind === "issue" ? item.issue : null;
  const number = itemNumber(item);
  const url = card ? card.url : issue!.url;
  const fromMilestone = card ? card.from_milestone : issue!.from_milestone;
  const key = pickKey(item);
  const named = number !== null ? `#${number}` : card!.id;
  const typePill = f.type ? (
    <Badge appearance="outline" size="small" color="informative">
      {f.type}
    </Badge>
  ) : (
    <span className={styles.muted}>{NONE}</span>
  );
  const opened = openedLabel(f.opened);
  const external = url
    ? ROW.external.action({
        detail: trackerName("github"),
        href: url,
        subject: number !== null ? `#${number}` : undefined,
      })
    : null;
  // A row with no release offers to choose one: the menu replaces the link,
  // which moves inside it, last.
  const noRelease = !itemRelease(item);
  const none = picker.releases.length === 0;
  const door = (
    item.kind === "card" ? BACKLOG_MOVES.chooseRelease : BACKLOG_MOVES.makeCardAndChoose
  ).action({
    onClick: () => picker.open(item),
    disabled: none,
    whyNot: none ? NO_RELEASE_YET : undefined,
  });
  // One picker, one write at a time: the row being written spins, and every other
  // row's menu is held shut, with no spinner, until it is done.
  const writingAny = !!picker.pick && picker.pick.phase !== "rest";
  const busy = writingAny && picker.pick?.key === key;
  const isNew = number !== null && picker.newMarks.has(number);
  return (
    <>
      <tr data-item={key}>
        <td className={mergeClasses(styles.td, styles.rank)}>{card?.rank ?? ""}</td>
        <td className={styles.td}>
          <div className={styles.issueLine}>
            <span className={styles.number}>{named}</span>
            <Text size={200} className={styles.title} title={f.title}>
              {f.title}
            </Text>
            {isNew ? <span className={styles.newMark}>{NEW_MARK}</span> : null}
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
          {noRelease ? (
            <CardActions
              secondaryActions={external ? [door, external] : [door]}
              menuLabel={`${MENU_LABEL_PREFIX} ${named} ${f.title}`}
              busy={busy}
              disabled={writingAny && !busy}
            />
          ) : external ? (
            <CardActions primaryAction={external} />
          ) : null}
        </td>
      </tr>
      {picker.pick?.key === key ? <PickerRow item={item} picker={picker} /> : null}
    </>
  );
}

function GroupTable({
  group,
  sort,
  severities,
  picker,
}: {
  group: BacklogGroup;
  sort: BacklogSort;
  severities: string[];
  picker: PickerProps;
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
            <ItemRow key={item.key} item={item} picker={picker} />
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

/** A bridge call's answer, or the answer a call the agent never answered stands for. */
async function send(
  command: string,
  run: () => Promise<CommandResponse>,
): Promise<CommandResponse> {
  try {
    return await run();
  } catch {
    return {
      command,
      status: "error",
      exit_code: -1,
      output: null,
      error: BRIDGE_NETWORK_ERROR,
      duration: 0,
    };
  }
}

/** Where the focus goes after a picker closes: the moved row's link, or the row's menu. */
interface FocusAt {
  key: string;
  to: "row" | "menu";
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
  const [createPrompt] = useCreatePromptMutation();
  const [planCard] = usePlanCardMutation();
  const [pick, setPick] = useState<Pick | null>(null);
  // A plan written, waiting for the read that shows it in its release.
  const [landed, setLanded] = useState<{ key: string; release: string } | null>(null);
  const [announce, setAnnounce] = useState("");
  const [focusAt, setFocusAt] = useState<FocusAt | null>(null);
  const listRef = useRef<HTMLDivElement>(null);

  // Back from Triage: what it routed since this list last looked, taken once.
  const [routed] = useState<number[]>(() => routedSinceSeen());
  // What the line says and which rows wear `new`, from the re-read's own answer.
  const [back, setBack] = useState<{ line: string; landed: number[] } | null>(null);
  const [dismissed, setDismissed] = useState(false);
  useEffect(() => {
    if (!markSeen()) return;
    // Route wrote the tracker, so the list reads it again past the agent's kept read,
    // and says where the routed issues landed from that answer -- never from the read
    // it had before, so the line is filled once and does not change its count.
    const read = async () => {
      let fresh: BacklogResponse;
      try {
        fresh = await refreshBacklog().unwrap();
      } catch {
        // No answer, nothing to say where they landed: no line.
        return;
      }
      const landedNow = landedNumbers(backlogGroups(fresh), routed);
      setBack({ line: backFromTriageLine(routed.length, landedNow.length), landed: landedNow });
    };
    void read();
  }, [refreshBacklog, routed]);

  const groups = backlogGroups(data);
  const releases = releaseTitles(groups);
  const severities = data?.severities ?? [];

  // The plan is in the read: say where it landed, and take the focus to it.
  if (landed) {
    const group = groups.find((g) => g.kind === "release" && g.title === landed.release);
    const item = group?.items.find((i) => pickKey(i) === landed.key);
    if (item) {
      const n = itemNumber(item);
      const rank = item.kind === "card" ? item.row.rank : null;
      const named = n !== null ? `#${n}` : item.kind === "card" ? item.row.id : "";
      setLanded(null);
      setAnnounce(`${named} planned in ${landed.release}${rank !== null ? `, rank ${rank}` : ""}.`);
      setFocusAt({ key: landed.key, to: "row" });
    }
  }

  useEffect(() => {
    if (!focusAt) return;
    const row = Array.from(
      listRef.current?.querySelectorAll<HTMLTableRowElement>("tr[data-item]") ?? [],
    ).find((r) => r.dataset.item === focusAt.key);
    if (!row) return;
    const target =
      focusAt.to === "menu"
        ? row.querySelector<HTMLElement>(`button[aria-label^="${MENU_LABEL_PREFIX}"]`)
        : row.querySelector<HTMLElement>("a, button");
    if (target) {
      target.focus();
      target.scrollIntoView?.({ block: "nearest" });
    } else {
      // A card with no issue has no link to land on: the row itself takes the focus.
      row.tabIndex = -1;
      row.focus();
    }
  }, [focusAt]);

  // Stable, so the picker's focus effect runs only when a focus is asked for.
  const focused = useCallback(() => setPick((p) => (p && p.focus ? { ...p, focus: null } : p)), []);
  // Only the open pick, still this row's, takes the request: a pick closed or moved on is left be.
  const keepFocus = useCallback(
    (key: string, where: "select" | "primary") =>
      setPick((p) => (p && p.key === key ? { ...p, focus: where } : p)),
    [],
  );

  const picker: PickerProps = {
    pick,
    releases,
    newMarks: new Set(back && !dismissed ? back.landed : []),
    open: (item) => {
      // One write at a time: while one runs, no other picker opens over it.
      if (releases.length === 0 || (pick && pick.phase !== "rest")) return;
      setAnnounce("");
      setPick({
        key: pickKey(item),
        release: releases[0],
        phase: "rest",
        made: false,
        refusal: null,
        focus: "select",
      });
    },
    choose: (release) => setPick((p) => (p ? { ...p, release } : p)),
    cancel: () => {
      if (!pick) return;
      setFocusAt({ key: pick.key, to: "menu" });
      setPick(null);
    },
    clearRefusal: () => setPick((p) => (p ? { ...p, refusal: null } : p)),
    focused,
    keepFocus,
    place: (item) => void place(item),
  };

  // The write: NewPrompt first for an issue with no card, then Plan. Each is sent
  // at once; a refusal stops there and leaves the row where it was.
  const place = async (item: BacklogItem) => {
    if (!pick || pick.phase !== "rest") return;
    const key = pick.key;
    const release = pick.release;
    const mine = (update: (p: Pick) => Pick | null) =>
      setPick((p) => (p && p.key === key ? update(p) : p));
    let made = pick.made;
    const n = itemNumber(item);
    if (item.kind === "issue" && !made && n !== null) {
      mine((p) => ({ ...p, phase: "making", refusal: null }));
      const res = await send("NewPrompt", () =>
        createPrompt({ params: buildMakeCardParams({ number: n }) }).unwrap(),
      );
      if (res.status !== "success") {
        mine((p) => ({ ...p, phase: "rest", refusal: res, focus: "primary" }));
        return;
      }
      made = true;
    }
    mine((p) => ({ ...p, made, phase: "planning", refusal: null }));
    // A card row goes by its file; a card just made, by its id -- the issue's number.
    const card = item.kind === "card" ? item.row.file : String(n);
    const res = await send("Plan", () =>
      planCard({ file: card, line: "milestone", title: release }).unwrap(),
    );
    if (res.status !== "success") {
      mine((p) => ({ ...p, phase: "rest", refusal: res, focus: "primary" }));
      return;
    }
    mine(() => null);
    setLanded({ key, release });
  };

  const triageLine = back && !dismissed ? back.line : "";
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
      <div className={styles.srOnly} role="status">
        {announce}
      </div>
      {routed.length > 0 && !dismissed ? (
        // Mounted empty and filled once the read is back, so it is read once.
        <div
          className={
            triageLine
              ? mergeClasses(styles.view, sort !== "rank" ? styles.stacked : undefined)
              : undefined
          }
          role="status"
          data-back-from-triage=""
        >
          {triageLine ? (
            <>
              <Caption1>{triageLine}</Caption1>
              <Button size="small" appearance="secondary" onClick={() => setDismissed(true)}>
                Dismiss
              </Button>
            </>
          ) : null}
        </div>
      ) : null}
      {sort !== "rank" ? (
        <div className={styles.view} role="status">
          <Caption1>
            Sorted by {sortLabel(sort).toLowerCase()}: a view, nothing is written.
          </Caption1>
          <Button size="small" appearance="secondary" onClick={() => setSort("rank")}>
            Back to rank order
          </Button>
        </div>
      ) : null}
      <div ref={listRef}>
        {groups.map((g) => (
          <GroupTable key={g.key} group={g} sort={sort} severities={severities} picker={picker} />
        ))}
      </div>
    </PanelFrame>
  );
}
