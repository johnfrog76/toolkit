import {
  Fragment,
  useCallback,
  useEffect,
  useId,
  useLayoutEffect,
  useRef,
  useState,
  useSyncExternalStore,
} from "react";
import type { DragEvent, KeyboardEvent, MouseEvent } from "react";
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
  Tooltip,
  makeStyles,
  mergeClasses,
  tokens,
} from "@fluentui/react-components";
import {
  ArrowClockwise16Regular,
  ChevronRightRegular,
  DocumentAddRegular,
  FlagRegular,
  TextNumberListLtrRegular,
} from "@fluentui/react-icons";
import { CardActions, ROW, defineRowMoves } from "../../shared/CardActions";
import type { CardAction } from "../../shared/CardActions";
import { useDropTarget } from "../../shared/DropTarget";
import { EmptyState } from "../../shared/EmptyState";
import type { EmptyMessage } from "../../shared/EmptyState";
import { HoldLine } from "../../shared/HoldLine";
import { InfoTip } from "../../shared/InfoTip";
import { Pagination } from "../../shared/Pagination";
import { PanelFrame } from "../../shared/PanelFrame";
import { useHeldSends } from "../../shared/useHeldSends";
import type { HeldSend, SendOutcome } from "../../shared/useHeldSends";
import { useGetEnvQuery } from "../../shell/api";
import { postShellNotice } from "../../shell/notices";
import { roleTokens } from "../../shell/themeRoles";
import { ROUTES as TEAM_AGILE } from "../solitaireAgile/paths";
import {
  useCreatePromptMutation,
  useGetBacklogQuery,
  useGetTriageWaitingQuery,
  usePlanCardMutation,
  useRankCardMutation,
  useRefreshBacklogMutation,
} from "./api.ado";
import type { BacklogResponse, CommandResponse } from "./api.ado";
import {
  BACKLOG_SORTS,
  NO_HELD_VIEW,
  backFromTriageLine,
  backlogCountLine,
  backlogGroups,
  dropPlace,
  heldGroups,
  itemFields,
  itemNumber,
  itemRelease,
  landedIssues,
  moveKey,
  movedLine,
  openedLabel,
  pickKey,
  plannedLine,
  undoneLine,
  releaseTitles,
  sortItems,
  sortLabel,
  triageWaiting,
} from "./backlogGroups";
import type { BacklogGroup, BacklogItem, BacklogSort, HeldView } from "./backlogGroups";
import { BRIDGE_NETWORK_ERROR, buildMakeCardParams, commandResultMessage } from "./cliBridge";
import { markSeen, routedSinceSeen } from "./triageReturn";
import { trackerName } from "./TrackerBadge";

// The Backlog list (design "Backlog: a stack-ranked list"): a GitHub Space's
// cards, release by release in rank order, then the cards with no release and
// the open issues no card holds. The agent decides every item's release (GET
// /api/backlog); backlogGroups.ts arranges what it gave. Each group is a table,
// so a screen reader walks it by row and column.
//
// It opens read-only. Reorder turns ranking on (and reads Done while on): each
// ranked row's number becomes a select of its release's places, a grip drags the
// row inside its release (Alt+Up and Alt+Down on the grip are its keys) with a
// line where it will land, and the row's menu moves it to the top, up, down or to
// the bottom. Under any sort but Rank there are no rank controls. Every move is
// HELD five seconds on the strip above the groups (shared/useHeldSends and
// HoldLine), with Undo, then written through `Plan -Rank <n>`: a rank is the
// hub's order file, never a tracker write.
//
// The other write is placing an item with no release: its row's menu opens a
// picker under the row, and the item goes to the bottom of the release chosen --
// held the same way, then `Plan -Milestone`, after `NewPrompt <n> -ReadOnly` for
// an issue with no card, since ranks live on cards.
//
// Back from Triage (triageReturn.ts): the issues Triage routed since the list
// last looked are counted in one quiet line, and the ones now in a release wear
// a `new` mark, until Dismiss or a reload.
//
// The tab is absent wherever the plan has no `backlog-list` (homeTabs.ts): a
// local Space, an Azure DevOps one. Its Triage link is drawn, and Team Agile's
// triage read is asked for, only where Team Agile is on.

/** How many issues with no card one page shows. */
export const ISSUES_PAGE_SIZE = 10;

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

/** The drag a ranked row carries: taken by its own release's rows alone. */
export const BACKLOG_ROW_DRAG = "application/x-toolkit-backlog-row";

/** Why Reorder is off under another sort, and the sort banner's second clause. */
export const RANK_ORDER_ONLY = "Ranking works in rank order only.";

// The board's measures (design "Backlog: a stack-ranked list", "The spacing the owner
// confirmed"): px where the board gives px, tokens for every colour.
const RANK_COL = 64;
const GRIP_COL = 20;
const ICON_COL = 30;
const TYPE_COL = 124;
const SEV_COL = 41;
const CARD_COL = 93;
const OPENED_COL = 84;
const CELL_X = 8;
/** The ink of the line back from Triage, its words and its Dismiss: the board's success
 *  foreground. One place, so the tone can move to the page's own ink in one edit. */
const BACK_INK = tokens.colorStatusSuccessForeground1;

const useStyles = makeStyles({
  // The Backlog's own panel (the board's): radius 6, padding 14 18 18, and 12 between the
  // header, the summary, the strips and the groups, with no rule under the header.
  panel: {
    borderRadius: tokens.borderRadiusLarge,
    padding: "14px 18px 18px",
    gap: "12px",
    // The board's faint edge: Fluent's Card draws its edge on ::after, in the alpha stroke.
    "::after": {
      borderRadius: tokens.borderRadiusLarge,
      borderTopColor: tokens.colorNeutralStrokeAlpha,
      borderRightColor: tokens.colorNeutralStrokeAlpha,
      borderBottomColor: tokens.colorNeutralStrokeAlpha,
      borderLeftColor: tokens.colorNeutralStrokeAlpha,
    },
    "& > hr": { display: "none" },
    "& > div:first-child": { columnGap: "10px" },
  },
  head: { display: "flex", alignItems: "center", gap: "10px", minWidth: 0 },
  // The ⓘ, 22 by 22.
  info: {
    display: "inline-flex",
    alignItems: "center",
    justifyContent: "center",
    width: "22px",
    height: "22px",
    flexShrink: 0,
  },
  // The summary line sits close under the header.
  count: { color: tokens.colorNeutralForeground2, fontSize: "13px", marginTop: "-6px" },
  right: {
    display: "flex",
    alignItems: "center",
    gap: "10px",
    flexWrap: "wrap",
  },
  // Reorder and Done: 32 high, 0 12, 13px; Done is the brand fill.
  reorder: {
    minWidth: "auto",
    height: "32px",
    paddingBlock: 0,
    paddingInline: "12px",
    fontSize: "13px",
  },
  sort: {
    display: "inline-flex",
    alignItems: "center",
    gap: "6px",
    fontSize: "13px",
    color: tokens.colorNeutralForeground2,
  },
  sortLabel: { fontSize: "13px", color: tokens.colorNeutralForeground2 },
  sortSelect: { height: "30px", fontSize: "13px" },
  triage: {
    display: "inline-flex",
    alignItems: "center",
    gap: tokens.spacingHorizontalXXS,
    fontSize: "13px",
  },
  view: {
    display: "flex",
    alignItems: "center",
    justifyContent: "space-between",
    gap: "8px",
    padding: "4px 6px 4px 12px",
    fontSize: "13px",
    border: `${tokens.strokeWidthThin} dashed ${tokens.colorNeutralStroke1}`,
    borderRadius: tokens.borderRadiusLarge,
    color: tokens.colorNeutralForeground2,
  },
  viewButton: {
    minWidth: "auto",
    height: "26px",
    paddingBlock: 0,
    paddingInline: "12px",
    flexShrink: 0,
  },
  // The line back from Triage: the success tone, a solid edge, its words in the
  // line's ink; the view line's metrics.
  back: {
    backgroundColor: tokens.colorStatusSuccessBackground1,
    borderTopStyle: "solid",
    borderRightStyle: "solid",
    borderBottomStyle: "solid",
    borderLeftStyle: "solid",
    borderTopColor: tokens.colorStatusSuccessBorder1,
    borderRightColor: tokens.colorStatusSuccessBorder1,
    borderBottomColor: tokens.colorStatusSuccessBorder1,
    borderLeftColor: tokens.colorStatusSuccessBorder1,
    color: BACK_INK,
  },
  // Its Dismiss: no edge of its own, in the line's ink, on hover and press too.
  backDismiss: {
    color: BACK_INK,
    ":hover": { color: BACK_INK },
    ":hover:active": { color: BACK_INK },
  },
  // Refresh, as the board draws it: outlined, 32 high, 0 8, the 14px arrow.
  refresh: {
    minWidth: "auto",
    height: "32px",
    padding: "0 8px",
    borderRadius: tokens.borderRadiusLarge,
  },
  refreshIcon: {
    width: "14px",
    height: "14px",
    fontSize: "14px",
    "& svg": { width: "14px", height: "14px" },
  },
  list: { display: "flex", flexDirection: "column", gap: "12px" },
  group: {
    border: `${tokens.strokeWidthThin} solid ${roleTokens.paperLine}`,
    borderRadius: tokens.borderRadiusXLarge,
    backgroundColor: roleTokens.paperFace,
    overflow: "hidden",
  },
  table: {
    width: "100%",
    borderCollapse: "collapse",
    tableLayout: "fixed",
    fontSize: "13px",
    color: tokens.colorNeutralForeground1,
  },
  // The caption stays a table caption -- a flex caption can lose its table
  // semantics -- and the line inside it is the flex row.
  caption: { textAlign: "start", padding: "10px 12px 8px" },
  captionRanked: { paddingBottom: "4px" },
  captionLine: { display: "flex", alignItems: "baseline", gap: "10px" },
  groupName: {
    fontSize: "14px",
    lineHeight: tokens.lineHeightBase300,
    fontWeight: tokens.fontWeightSemibold,
  },
  hint: { color: tokens.colorNeutralForeground3, fontSize: "12px" },
  th: {
    height: "30px",
    textAlign: "start",
    fontWeight: tokens.fontWeightSemibold,
    fontSize: "12px",
    color: tokens.colorNeutralForeground2,
    padding: `0 ${CELL_X}px`,
    borderBottom: `${tokens.strokeWidthThin} solid ${roleTokens.paperLine}`,
    whiteSpace: "nowrap",
  },
  td: {
    height: "40px",
    padding: `0 ${CELL_X}px`,
    borderBottom: `${tokens.strokeWidthThin} solid ${roleTokens.paperLine}`,
    fontSize: "13px",
    verticalAlign: "middle",
    overflow: "hidden",
  },
  rank: { width: `${RANK_COL}px`, fontVariantNumeric: "tabular-nums" },
  grip: { width: `${GRIP_COL}px`, paddingInline: `${CELL_X}px` },
  // The board's columns as it draws them at 1280: each as wide as what it holds, and the
  // Issue column takes the rest. Opened is wider than the board's, for its absolute date.
  type: { width: `${TYPE_COL}px` },
  sev: { width: `${SEV_COL}px`, color: tokens.colorNeutralForeground2 },
  card: { width: `${CARD_COL}px`, color: tokens.colorNeutralForeground2 },
  opened: {
    width: `${OPENED_COL}px`,
    whiteSpace: "nowrap",
    color: tokens.colorNeutralForeground2,
  },
  // The row's icons: the menu's button 28 by 28, the link's icon 14.
  icon: {
    width: `${ICON_COL}px`,
    textAlign: "end",
    "& .fui-Button": { minWidth: "28px", width: "28px", height: "28px" },
  },
  iconSmall: { "& .fui-Button__icon": { width: "14px", height: "14px", fontSize: "14px" } },
  // A ranked row whose move is held: the drop zone's hot fill, and its words in the ink
  // drawn on a tint, so they keep their contrast on it.
  held: {
    backgroundColor: roleTokens.zoneHotFill,
    "& > td, & > td *": { color: roleTokens.onTint },
  },
  // Where a dragged row will land: a 2px line across the table, above a row or below the last.
  lineBefore: { "& > td": { boxShadow: `inset 0 2px 0 ${roleTokens.zoneHot}` } },
  lineAfter: { "& > td": { boxShadow: `inset 0 -2px 0 ${roleTokens.zoneHot}` } },
  // The rank select: 52 by 28.
  rankSelect: { width: "52px", minWidth: "52px" },
  rankSelectField: {
    height: "28px",
    minHeight: "28px",
    fontSize: "13px",
    paddingInlineStart: "6px",
  },
  // The grip: the six dots, 12 by 16, in a button the column's width.
  gripButton: {
    minWidth: `${GRIP_COL}px`,
    width: `${GRIP_COL}px`,
    height: "28px",
    padding: 0,
    cursor: "grab",
  },
  gripDots: {
    display: "block",
    width: "12px",
    height: "16px",
    fill: tokens.colorNeutralForeground3,
  },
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
  foldCell: { [TABLET_FOLD]: { paddingBlock: "4px" } },
  issueLine: {
    display: "flex",
    alignItems: "center",
    gap: "6px",
    minWidth: 0,
  },
  number: {
    color: tokens.colorBrandForeground1,
    fontWeight: tokens.fontWeightSemibold,
    fontVariantNumeric: "tabular-nums",
    flexShrink: 0,
  },
  title: { overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap", minWidth: 0 },
  // The type, as an outlined pill.
  typeChip: {
    display: "inline-block",
    padding: "0 8px",
    border: `${tokens.strokeWidthThin} solid ${tokens.colorNeutralStroke1}`,
    borderRadius: tokens.borderRadiusCircular,
    fontSize: "12px",
    color: tokens.colorNeutralForeground2,
    whiteSpace: "nowrap",
  },
  // The mark on a card carried from a release already tagged: the Releases tab's own badge.
  carried: { flexShrink: 0 },
  // The row a GitHub milestone placed, not its card: a small dashed mark.
  mark: {
    flexShrink: 0,
    padding: "0 6px",
    border: `${tokens.strokeWidthThin} dashed ${tokens.colorNeutralStroke1}`,
    borderRadius: tokens.borderRadiusMedium,
    fontSize: "11px",
    color: tokens.colorNeutralForeground3,
    whiteSpace: "nowrap",
  },
  // The `new` mark: a filled pill in the mark's own roles.
  newMark: {
    flexShrink: 0,
    padding: "1px 6px",
    borderRadius: tokens.borderRadiusMedium,
    backgroundColor: roleTokens.markNewFill,
    fontSize: "11px",
    fontWeight: tokens.fontWeightSemibold,
    color: roleTokens.markNew,
    whiteSpace: "nowrap",
  },
  // The group of cards with no release: a heading and a line a card, as the board draws it.
  heading: { display: "flex", alignItems: "baseline", gap: "10px", padding: "10px 12px 8px" },
  lines: { listStyleType: "none", margin: 0, padding: 0 },
  line: {
    display: "flex",
    alignItems: "center",
    gap: "10px",
    padding: "0 12px 10px",
    fontSize: "13px",
    lineHeight: "16px",
    color: tokens.colorNeutralForeground1,
    minWidth: 0,
  },
  lineEnd: {
    marginLeft: "auto",
    flexShrink: 0,
    color: tokens.colorNeutralForeground2,
    whiteSpace: "nowrap",
  },
  // The menu sits in the line's own height: its button overhangs the text's, not the line's.
  lineMenu: { flexShrink: 0, display: "inline-flex", marginBlock: "-4px" },
  // The picker under a line: the line's own inset.
  pickerBlock: {
    padding: `${tokens.spacingVerticalS} 12px`,
    marginBottom: "10px",
    backgroundColor: tokens.colorNeutralBackground2,
  },
  // The picker's one cell, under the item's row: it starts under the Issue column's text.
  pickerCell: {
    padding: `${tokens.spacingVerticalS} ${tokens.spacingHorizontalM}`,
    // The rank column and its two paddings, then the Issue cell's own.
    paddingInlineStart: `${RANK_COL + 3 * CELL_X}px`,
    backgroundColor: tokens.colorNeutralBackground2,
    borderBottom: `${tokens.strokeWidthThin} solid ${roleTokens.paperLine}`,
  },
  // In Reorder the grip column comes before the Issue column too.
  pickerCellReorder: { paddingInlineStart: `${RANK_COL + GRIP_COL + 5 * CELL_X}px` },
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
  // The pager row: centred both ways, as the shared list pager centres, and at least 3rem tall.
  foot: {
    display: "flex",
    minHeight: "3rem",
    justifyContent: "center",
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
export const NO_RELEASE_YET = "No release to choose yet";
export const UNDONE = "Undone. Nothing was written.";
export const SAVED = "Saved.";
const AGENT_AWAY = "The agent did not answer. Nothing was written.";

/** The table's columns, read-only: rank, issue, type, sev, card, opened, the link. */
const COLUMNS = 7;
/** In Reorder the grip and the row menu have columns of their own. */
const REORDER_COLUMNS = 9;
/** The columns the fold hides: type and opened. */
const FOLDED_COLUMNS = 2;

/** The list's own moves, on a row with no release: the picker's two doors. */
const BACKLOG_MOVES = defineRowMoves("backlog", {
  chooseRelease: { word: "Choose its release…", icon: FlagRegular },
  makeCardAndChoose: { word: "Make a card and choose its release…", icon: DocumentAddRegular },
});

/** The ranked row's menu: the vocabulary's Move, to the top, a place up or down, the bottom. */
function rankMoves(place: number, count: number, moveTo: (to: number) => void): CardAction[] {
  const first = place <= 1;
  const last = place >= count;
  // Move up and Move down are the same move a place at a time: Move's icon, its own words.
  const step = (label: string, tooltip: string, to: number, disabled: boolean): CardAction => ({
    ...ROW.move.action({ onClick: () => moveTo(to), disabled }),
    label,
    tooltip,
  });
  return [
    ROW.move.action({ detail: "top", onClick: () => moveTo(1), disabled: first }),
    step("Move up", "Move it up a place", place - 1, first),
    step("Move down", "Move it down a place", place + 1, last),
    ROW.move.action({ detail: "bottom", onClick: () => moveTo(count), disabled: last }),
  ];
}

/** The one picker open on the list: whose, which release, and where the focus goes. */
export interface Pick {
  key: string;
  release: string;
  /**
   * Where the focus is asked to go, once: the select when the picker opens. The
   * picker takes it and clears it, so a remount -- the row read back as a card --
   * moves nothing unless the focus was inside it.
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
  focused: () => void;
  /** The picker is going while it holds the focus: ask its next mount to put it back. */
  keepFocus: (key: string, where: "select" | "primary") => void;
}

/** A row being dragged by its grip: which, from which release, from which place. */
interface Dragging {
  key: string;
  release: string;
  /** Its place, from 0. */
  from: number;
}

/** What the rows need for Reorder. */
interface ReorderProps {
  /** Reorder is on and the list is in rank order: the rank controls are drawn. */
  on: boolean;
  /** The rows whose write is held or on its way, by pickKey: drawn in the hot fill. */
  held: Set<string>;
  dragging: Dragging | null;
  moveTo: (item: BacklogItem, release: string, to: number, focus: FocusTo) => void;
  startDrag: (d: Dragging) => void;
  endDrag: () => void;
}

/** The grip: six dots, as the board draws them. */
function GripDots({ className }: { className: string }) {
  return (
    <svg className={className} viewBox="0 0 12 16" aria-hidden="true" focusable="false">
      {[4, 8, 12].map((cy) =>
        [4, 8].map((cx) => <circle key={`${cx}-${cy}`} cx={cx} cy={cy} r={1.2} />),
      )}
    </svg>
  );
}

function PickerRow({
  item,
  picker,
  reorder,
  asLine = false,
}: {
  item: BacklogItem;
  picker: PickerProps;
  reorder: boolean;
  /** Under a line of the group with no release, not a table row. */
  asLine?: boolean;
}) {
  const styles = useStyles();
  const id = useId();
  const pick = picker.pick!;
  const selectRef = useRef<HTMLSelectElement>(null);
  const primaryRef = useRef<HTMLButtonElement>(null);
  // The cell spans the columns drawn: folded, the two hidden ones are no columns at all,
  // and spanning them would hand them the table's spare width.
  const span = (reorder ? REORDER_COLUMNS : COLUMNS) - (useTabletFold() ? FOLDED_COLUMNS : 0);
  const wanted = pick.focus;
  const { focused } = picker;
  // Opening lands on the select. Asked once: a remount of this row with nothing asked
  // leaves the focus where it is.
  useEffect(() => {
    if (!wanted) return;
    (wanted === "primary" ? primaryRef : selectRef).current?.focus();
    focused();
  }, [wanted, focused]);
  // A re-read that remounts the row (the issue read back as a card) takes this picker
  // away with the focus inside it: the one that replaces it puts the focus back on the
  // same control. Focus elsewhere at that moment is left where it is. A layout cleanup,
  // so the cell is still in the document when it runs.
  const cellRef = useRef<HTMLElement | null>(null);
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
  const onKeyDown = (e: KeyboardEvent) => {
    if (e.key === "Escape") {
      e.preventDefault();
      picker.cancel();
    }
  };
  const controls = (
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
        onChange={(_e, d) => picker.choose(d.value)}
      >
        {picker.releases.map((r) => (
          <option key={r} value={r}>
            {r}
          </option>
        ))}
      </Select>
      <Button ref={primaryRef} size="small" appearance="primary" onClick={() => picker.place(item)}>
        {item.kind === "card" ? PLAN_IT : MAKE_AND_PLAN}
      </Button>
      <Button size="small" appearance="subtle" onClick={picker.cancel}>
        Cancel
      </Button>
    </div>
  );
  if (asLine)
    return (
      <li data-picker={pick.key}>
        <div
          ref={(el) => {
            cellRef.current = el;
          }}
          className={styles.pickerBlock}
          onKeyDown={onKeyDown}
        >
          {controls}
        </div>
      </li>
    );
  return (
    <tr data-picker={pick.key}>
      <td
        ref={(el) => {
          cellRef.current = el;
        }}
        colSpan={span}
        className={mergeClasses(styles.pickerCell, reorder && styles.pickerCellReorder)}
        onKeyDown={onKeyDown}
      >
        {controls}
      </td>
    </tr>
  );
}

function ItemRow({
  item,
  release,
  place,
  count,
  line,
  picker,
  reorder,
}: {
  item: BacklogItem;
  /** The release of the group it is drawn in; "" outside one. */
  release: string;
  /** Its place among the release's ranked rows, from 1; null for a row that is not ranked. */
  place: number | null;
  /** How many ranked rows its release has: the rank select's places. */
  count: number;
  /** Where a dragged row would land, drawn on this row. */
  line: "before" | "after" | null;
  picker: PickerProps;
  reorder: ReorderProps;
}) {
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
    <span className={styles.typeChip}>{f.type}</span>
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
  // A row with no release offers to choose one: read-only, the menu replaces the link,
  // which moves inside it, last; in Reorder it has the menu column to itself. A row the
  // picker has placed is drawn in its release already, and offers nothing.
  const noRelease = !itemRelease(item) && !release;
  const none = picker.releases.length === 0;
  const door = (
    item.kind === "card" ? BACKLOG_MOVES.chooseRelease : BACKLOG_MOVES.makeCardAndChoose
  ).action({
    onClick: () => picker.open(item),
    disabled: none,
    whyNot: none ? NO_RELEASE_YET : undefined,
  });
  const isNew = number !== null && picker.newMarks.has(number);
  const held = reorder.held.has(key);
  // The rank controls: a ranked card whose place is its own -- not one the picker placed,
  // which has no place in the order until the hub says so.
  const movable =
    reorder.on && place !== null && card !== null && !card.from_milestone && !!card.release;
  const menuLabel = `${MENU_LABEL_PREFIX} ${named} ${f.title}`;
  const moveTo = (to: number, focus: FocusTo) => {
    if (place === null || to < 1 || to > count || to === place) return;
    reorder.moveTo(item, release, to, focus);
  };
  const onGripKey = (e: KeyboardEvent) => {
    if (!e.altKey || place === null) return;
    if (e.key === "ArrowUp" || e.key === "ArrowDown") {
      e.preventDefault();
      moveTo(e.key === "ArrowUp" ? place - 1 : place + 1, "grip");
    }
  };
  const onDragStart = (e: DragEvent<HTMLElement>) => {
    if (place === null) return;
    e.dataTransfer.setData(BACKLOG_ROW_DRAG, key);
    e.dataTransfer.effectAllowed = "move";
    reorder.startDrag({ key, release, from: place - 1 });
  };
  const rankCell = movable ? (
    <Select
      size="small"
      className={styles.rankSelect}
      select={{ className: styles.rankSelectField }}
      aria-label={`Rank of ${named}`}
      data-rank=""
      value={String(place)}
      onChange={(_e, d) => moveTo(Number(d.value), "rank")}
    >
      {Array.from({ length: count }, (_, i) => (
        <option key={i + 1} value={String(i + 1)}>
          {i + 1}
        </option>
      ))}
    </Select>
  ) : (
    (place ?? card?.rank ?? "")
  );
  return (
    <>
      <tr
        data-item={key}
        data-place={place ?? undefined}
        data-held={held ? "" : undefined}
        data-carried={card?.carried_from || undefined}
        data-line={line ?? undefined}
        className={mergeClasses(
          held && styles.held,
          line === "before" && styles.lineBefore,
          line === "after" && styles.lineAfter,
        )}
      >
        <td className={mergeClasses(styles.td, styles.rank)}>{rankCell}</td>
        {reorder.on ? (
          <td className={mergeClasses(styles.td, styles.grip)}>
            {movable ? (
              <Button
                className={styles.gripButton}
                appearance="transparent"
                size="small"
                aria-label={`Move ${named}`}
                aria-keyshortcuts="Alt+ArrowUp Alt+ArrowDown"
                title="Drag to move it in its release, or Alt+Up and Alt+Down"
                data-grip=""
                draggable
                onKeyDown={onGripKey}
                onDragStart={onDragStart}
                onDragEnd={reorder.endDrag}
                icon={<GripDots className={styles.gripDots} />}
              />
            ) : null}
          </td>
        ) : null}
        <td className={mergeClasses(styles.td, styles.foldCell)}>
          <div className={styles.issueLine}>
            <span className={styles.number}>{named}</span>
            <span className={styles.title} title={f.title}>
              {f.title}
            </span>
            {/* One mark, as the board draws it: `new` says more than how it was placed. */}
            {isNew ? (
              <span className={styles.newMark}>{NEW_MARK}</span>
            ) : fromMilestone ? (
              <span className={styles.mark}>{FROM_MILESTONE}</span>
            ) : null}
            {/* Carried from a release already tagged: drawn as the Releases tab draws it. */}
            {card?.carried_line ? (
              <>
                <span className={styles.srOnly}>, </span>
                <Badge
                  className={styles.carried}
                  appearance="outline"
                  shape="rounded"
                  color="informative"
                >
                  {card.carried_line}
                </Badge>
              </>
            ) : null}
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
        {reorder.on ? (
          <>
            <td className={mergeClasses(styles.td, styles.icon)}>
              {movable ? (
                <CardActions
                  secondaryActions={rankMoves(place!, count, (to) => moveTo(to, "menu"))}
                  menuLabel={menuLabel}
                />
              ) : noRelease ? (
                <CardActions secondaryActions={[door]} menuLabel={menuLabel} />
              ) : null}
            </td>
            <td className={mergeClasses(styles.td, styles.icon, styles.iconSmall)}>
              {external ? <CardActions primaryAction={external} /> : null}
            </td>
          </>
        ) : (
          <td className={mergeClasses(styles.td, styles.icon)}>
            {noRelease ? (
              <CardActions
                secondaryActions={external ? [door, external] : [door]}
                menuLabel={menuLabel}
              />
            ) : external ? (
              <span className={styles.iconSmall}>
                <CardActions primaryAction={external} />
              </span>
            ) : null}
          </td>
        )}
      </tr>
      {picker.pick?.key === key ? (
        <PickerRow item={item} picker={picker} reorder={reorder.on} />
      ) : null}
    </>
  );
}

/** A card's age in days as the board says it: "today", "1 day ago", "9 days ago". */
export function ageLabel(days: number | null): string {
  if (days === null || days < 0) return "";
  if (days === 0) return "today";
  return days === 1 ? "1 day ago" : `${days} days ago`;
}

/**
 * The cards with no release, as the board draws them: a heading and a line a card --
 * its number and title, its state and age at the end, and the menu that chooses its
 * release, with the picker opening under the line.
 */
function CardLines({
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
  const headingId = useId();
  const items = sortItems(group.items, sort, severities);
  const none = picker.releases.length === 0;
  return (
    <div className={styles.group} data-group={group.kind}>
      <div className={styles.heading}>
        <span id={headingId} className={styles.groupName}>
          {group.title}
        </span>
        <Caption1 className={styles.hint}>{group.hint}</Caption1>
      </div>
      <ul className={styles.lines} aria-labelledby={headingId}>
        {items.map((item) => {
          const f = itemFields(item);
          const card = item.kind === "card" ? item.row : null;
          const number = itemNumber(item);
          const named = number !== null ? `#${number}` : card!.id;
          const key = pickKey(item);
          const url = card ? card.url : item.kind === "issue" ? item.issue.url : "";
          const external = url
            ? ROW.external.action({
                detail: trackerName("github"),
                href: url,
                subject: number !== null ? `#${number}` : undefined,
              })
            : null;
          const door = (
            item.kind === "card" ? BACKLOG_MOVES.chooseRelease : BACKLOG_MOVES.makeCardAndChoose
          ).action({
            onClick: () => picker.open(item),
            disabled: none,
            whyNot: none ? NO_RELEASE_YET : undefined,
          });
          const end = [card?.state ?? NO_CARD_YET, ageLabel(card?.age ?? null)]
            .filter(Boolean)
            .join(" · ");
          return (
            <Fragment key={item.key}>
              <li className={styles.line} data-item={key}>
                <span className={styles.number}>{named}</span>
                <span className={styles.title} title={f.title}>
                  {f.title}
                </span>
                <span className={styles.lineEnd}>{end}</span>
                <span className={styles.lineMenu}>
                  <CardActions
                    secondaryActions={external ? [door, external] : [door]}
                    menuLabel={`${MENU_LABEL_PREFIX} ${named} ${f.title}`}
                  />
                </span>
              </li>
              {picker.pick?.key === key ? (
                <PickerRow item={item} picker={picker} reorder={false} asLine />
              ) : null}
            </Fragment>
          );
        })}
      </ul>
    </div>
  );
}

const carriesRow = (e: DragEvent<HTMLElement>) =>
  Array.from(e.dataTransfer?.types ?? []).includes(BACKLOG_ROW_DRAG);

function GroupTable({
  group,
  sort,
  severities,
  picker,
  reorder,
}: {
  group: BacklogGroup;
  sort: BacklogSort;
  severities: string[];
  picker: PickerProps;
  reorder: ReorderProps;
}) {
  const styles = useStyles();
  const [page, setPage] = useState(0);
  const items = sortItems(group.items, sort, severities);
  const paged = group.kind === "issues";
  const pages = paged ? Math.max(1, Math.ceil(items.length / ISSUES_PAGE_SIZE)) : 1;
  const at = Math.min(page, pages - 1);
  const shown = paged ? items.slice(at * ISSUES_PAGE_SIZE, (at + 1) * ISSUES_PAGE_SIZE) : items;
  const isRelease = group.kind === "release";
  const release = isRelease ? group.title : "";
  // Ranked places are counted in rank order only; under another sort there are none.
  const ranked = isRelease && sort === "rank" ? group.ranked : 0;
  // The rows the picker placed sit at the bottom of the ranked rows with no release of
  // their own until the hub says so: drawn with their place, outside the order a move counts.
  const movableCount = group.items.slice(0, ranked).filter((i) => !!itemRelease(i)).length;

  // The drop: this release's rows take a drag of one of its own rows, and no other.
  const drag = reorder.dragging;
  const mine = reorder.on && isRelease && !!drag && drag.release === group.title;
  const [slot, setSlot] = useState<number | null>(null);
  const { over, dropProps } = useDropTarget({
    accepts: BACKLOG_ROW_DRAG,
    disabled: !mine,
    dropEffect: "move",
    onDrop: () => {
      if (!drag || slot === null) return;
      const to = dropPlace(drag.from, slot);
      const item = group.items.find((i) => pickKey(i) === drag.key);
      if (to !== null && item) reorder.moveTo(item, release, to, "grip");
      reorder.endDrag();
    },
  });
  const onDragOver = (e: DragEvent<HTMLElement>) => {
    dropProps.onDragOver(e);
    if (!mine || !carriesRow(e)) return;
    const tr = (e.target as HTMLElement).closest?.("tr[data-item]") as HTMLElement | null;
    const placeAt = Number(tr?.dataset.place ?? 0);
    let next = movableCount;
    if (tr && placeAt >= 1 && placeAt <= movableCount) {
      const box = tr.getBoundingClientRect();
      next = placeAt - 1 + (e.clientY > box.top + box.height / 2 ? 1 : 0);
    }
    if (next !== slot) setSlot(next);
  };
  const landing = mine && over && slot !== null && dropPlace(drag.from, slot) !== null;
  const lineOn = (i: number): "before" | "after" | null => {
    if (!landing) return null;
    if (slot! < movableCount) return i === slot ? "before" : null;
    return i === movableCount - 1 ? "after" : null;
  };

  return (
    // A plain box, not a landmark: the captioned table already names the group.
    <div className={styles.group} data-group={group.kind}>
      <table className={styles.table}>
        <caption className={mergeClasses(styles.caption, isRelease && styles.captionRanked)}>
          <span className={styles.captionLine}>
            <span className={styles.groupName}>{group.title}</span>
            <Caption1 className={styles.hint}>{group.hint}</Caption1>
          </span>
        </caption>
        <thead>
          <tr>
            <th scope="col" className={mergeClasses(styles.th, styles.rank)}>
              Rank
            </th>
            {reorder.on ? (
              <th scope="col" className={mergeClasses(styles.th, styles.grip)}>
                <span className={styles.srOnly}>Grip</span>
              </th>
            ) : null}
            <th scope="col" className={styles.th}>
              Issue
            </th>
            <th scope="col" className={mergeClasses(styles.th, styles.type, styles.wide)}>
              Type
            </th>
            <th
              scope="col"
              className={mergeClasses(styles.th, styles.sev)}
              title="Priority"
              abbr="Priority"
            >
              Pri
            </th>
            <th scope="col" className={mergeClasses(styles.th, styles.card)}>
              Card
            </th>
            <th scope="col" className={mergeClasses(styles.th, styles.opened, styles.wide)}>
              Opened
            </th>
            {reorder.on ? (
              <th scope="col" className={mergeClasses(styles.th, styles.icon)}>
                <span className={styles.srOnly}>More</span>
              </th>
            ) : null}
            <th scope="col" className={mergeClasses(styles.th, styles.icon)}>
              <span className={styles.srOnly}>Open on {trackerName("github")}</span>
            </th>
          </tr>
        </thead>
        <tbody
          onDragEnter={dropProps.onDragEnter}
          onDragOver={onDragOver}
          onDragLeave={dropProps.onDragLeave}
          onDrop={dropProps.onDrop}
          data-over={dropProps["data-over"]}
        >
          {shown.map((item, i) => (
            <ItemRow
              key={item.key}
              item={item}
              release={release}
              place={i < ranked ? i + 1 : null}
              count={movableCount}
              line={lineOn(i)}
              picker={picker}
              reorder={reorder}
            />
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

/** The verb's own sentence for a refusal, without the "Error:" it opens with. */
function statedReason(res: CommandResponse): string {
  if (res.exit_code === -1) return AGENT_AWAY;
  const said = (res.error?.trim() || res.output?.trim() || "").replace(/^Error:\s*/i, "");
  return said || commandResultMessage(res, "");
}

const outcome = (res: CommandResponse): SendOutcome =>
  res.status === "success" ? { ok: true } : { ok: false, reason: statedReason(res) };

/** A held write: a ranked row moved, or an item placed in a release. */
interface HeldMove extends HeldSend {
  /** The row's pickKey: what is drawn in the hot fill while it is held. */
  row: string;
  /** How the row is named: its issue number with a hash, or the card's id. */
  named: string;
}

type FocusTo = "row" | "menu" | "grip" | "rank";

/** Where the focus goes after a move or a picker: the row's link, menu, grip or rank. */
interface FocusAt {
  key: string;
  to: FocusTo;
}

let holdSeq = 0;

/** A ranked move the view still draws: its hold's id, the row, and where it went. */
interface RankMove {
  id: string;
  release: string;
  key: string;
  to: number;
  /** The release's order as the page drew it before this move. */
  keys: string[];
  /** Whether the release had a held order of its own before this move. */
  overridden: boolean;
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
  const [reorderOn, setReorderOn] = useState(false);
  const [createPrompt] = useCreatePromptMutation();
  const [planCard] = usePlanCardMutation();
  const [rankCard] = useRankCardMutation();
  const [pick, setPick] = useState<Pick | null>(null);
  const [view, setView] = useState<HeldView>(NO_HELD_VIEW);
  const [dragging, setDragging] = useState<Dragging | null>(null);
  const [focusAt, setFocusAt] = useState<FocusAt | null>(null);
  const listRef = useRef<HTMLDivElement>(null);
  const sortId = useId();
  // The ranked moves the view draws, oldest first: a move put back is taken out, and the
  // moves after it in its release are drawn again on the order from before it.
  const rankMoves = useRef<RankMove[]>([]);

  const holds = useHeldSends<HeldMove>({
    onRefusedAway: (m, reason) => postShellNotice(`${m.named} not moved: ${reason}`),
  });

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
      const landedNow = landedIssues(backlogGroups(fresh), routed);
      setBack({
        line: backFromTriageLine(routed.length, landedNow),
        landed: landedNow.map((l) => l.number),
      });
    };
    void read();
  }, [refreshBacklog, routed]);

  // A read that comes back once nothing is held or on its way is the hub's own answer:
  // the page stops drawing what it held.
  const pending = holds.held.length + holds.sending.length;
  const [readWas, setReadWas] = useState(data);
  if (data !== readWas) {
    setReadWas(data);
    if (pending === 0 && view !== NO_HELD_VIEW) setView(NO_HELD_VIEW);
  }

  const groups = heldGroups(backlogGroups(data), view);
  const releases = releaseTitles(groups);
  const severities = data?.severities ?? [];
  const ranking = reorderOn && sort === "rank";

  useEffect(() => {
    if (!focusAt) return;
    const row = Array.from(
      listRef.current?.querySelectorAll<HTMLElement>("[data-item]") ?? [],
    ).find((r) => r.dataset.item === focusAt.key);
    if (!row) return;
    const target =
      focusAt.to === "menu"
        ? row.querySelector<HTMLElement>(`button[aria-label^="${MENU_LABEL_PREFIX}"]`)
        : focusAt.to === "grip"
          ? row.querySelector<HTMLElement>("button[data-grip]")
          : focusAt.to === "rank"
            ? row.querySelector<HTMLElement>("select")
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

  const nameOf = (item: BacklogItem) => {
    const n = itemNumber(item);
    return n !== null ? `#${n}` : item.kind === "card" ? item.row.id : "";
  };

  // A ranked row moved to a place in its release: drawn there at once, written when the
  // hold ends. Undo, or a refusal, takes this move alone out of the release's order: the
  // order from before it, with every later move still drawn made again on top. An older
  // move refused while a newer one is held then leaves the newer where it was put.
  const moveTo = (item: BacklogItem, release: string, to: number, focus: FocusTo) => {
    if (item.kind !== "card") return;
    const group = groups.find((g) => g.kind === "release" && g.title === release);
    if (!group) return;
    const keys = group.items
      .slice(0, group.ranked)
      .filter((i) => !!itemRelease(i))
      .map((i) => i.key);
    const next = moveKey(keys, item.key, to);
    if (next.join("\n") === keys.join("\n")) return;
    const named = nameOf(item);
    const file = item.row.file;
    const id = `rank:${item.key}:${++holdSeq}`;
    // A release with no held order has no move still drawn: what the list kept for it is
    // gone, put back or answered by a fresh read.
    rankMoves.current = [
      ...rankMoves.current.filter((m) => !!view.order[m.release]),
      { id, release, key: item.key, to, keys, overridden: !!view.order[release] },
    ];
    setView((v) => ({ ...v, order: { ...v.order, [release]: next } }));
    holds.hold({
      id,
      row: pickKey(item),
      named,
      label: movedLine(named, to, release),
      send: async () => outcome(await send("Plan", () => rankCard({ file, rank: to }).unwrap())),
      restore: () => {
        const moves = rankMoves.current;
        const at = moves.findIndex((m) => m.id === id);
        if (at === -1) return;
        const self = moves[at];
        // The later moves in this release are made again from the order before this one,
        // and each keeps, as its own order from before, the order it is now made on.
        let drawn = self.keys;
        let held = self.overridden;
        const later = new Map<string, RankMove>();
        for (const m of moves.slice(at + 1)) {
          if (m.release !== release) continue;
          later.set(m.id, { ...m, keys: drawn, overridden: held });
          drawn = moveKey(drawn, m.key, m.to);
          held = true;
        }
        rankMoves.current = moves.filter((m) => m.id !== id).map((m) => later.get(m.id) ?? m);
        // Nothing after it in this release and no held order before it: the read's own order.
        setView((v) => {
          const order = { ...v.order };
          if (held) order[release] = drawn;
          else delete order[release];
          return { ...v, order };
        });
      },
    });
    setFocusAt({ key: pickKey(item), to: focus });
  };

  const picker: PickerProps = {
    pick,
    releases,
    newMarks: new Set(back && !dismissed ? back.landed : []),
    open: (item) => {
      if (releases.length === 0) return;
      setPick({ key: pickKey(item), release: releases[0], focus: "select" });
    },
    choose: (release) => setPick((p) => (p ? { ...p, release } : p)),
    cancel: () => {
      if (!pick) return;
      setFocusAt({ key: pick.key, to: "menu" });
      setPick(null);
    },
    focused,
    keepFocus,
    // The item goes to the bottom of the release at once, and the write is held: NewPrompt
    // first for an issue with no card, then Plan. A refusal at either step puts it back.
    place: (item) => {
      if (!pick) return;
      const key = pick.key;
      const release = pick.release;
      const n = itemNumber(item);
      const named = nameOf(item);
      const file = item.kind === "card" ? item.row.file : String(n);
      const makeFirst = item.kind === "issue" && n !== null;
      setPick(null);
      setView((v) => ({ ...v, placed: { ...v.placed, [key]: release } }));
      holds.hold({
        id: `place:${key}`,
        row: key,
        named,
        label: plannedLine(named, release),
        send: async () => {
          if (makeFirst) {
            const made = await send("NewPrompt", () =>
              createPrompt({ params: buildMakeCardParams({ number: n }) }).unwrap(),
            );
            if (made.status !== "success") return outcome(made);
          }
          // A card row goes by its file; a card just made, by its id -- the issue's number.
          return outcome(
            await send("Plan", () =>
              planCard({ file, line: "milestone", title: release }).unwrap(),
            ),
          );
        },
        restore: () =>
          setView((v) => {
            const placed = { ...v.placed };
            delete placed[key];
            return { ...v, placed };
          }),
      });
      setFocusAt({ key, to: "row" });
    },
  };

  const heldRows = new Set([
    ...holds.held.map((h) => h.item.row),
    ...holds.sending.map((m) => m.row),
  ]);
  const reorder: ReorderProps = {
    on: ranking,
    held: heldRows,
    dragging,
    moveTo,
    startDrag: setDragging,
    endDrag: () => setDragging(null),
  };
  // A drag that ends anywhere ends the drag, even when its row has left the page.
  useEffect(() => {
    if (!dragging) return;
    const end = () => setDragging(null);
    window.addEventListener("dragend", end);
    return () => window.removeEventListener("dragend", end);
  }, [dragging]);

  const undo = () => {
    const m = holds.undo();
    if (m) setFocusAt({ key: m.row, to: ranking ? "grip" : "row" });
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
  const reorderButton = (
    <Button
      className={styles.reorder}
      appearance={ranking ? "primary" : "secondary"}
      aria-pressed={ranking}
      disabledFocusable={sort !== "rank"}
      onClick={() => sort === "rank" && setReorderOn((on) => !on)}
    >
      {ranking ? "Done" : "Reorder"}
    </Button>
  );

  return (
    <PanelFrame
      className={styles.panel}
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
          <Subtitle2>Backlog{data?.space ? ` — ${data.space}` : ""}</Subtitle2>
          <span className={styles.info}>
            <InfoTip content={PURPOSE} label="About the backlog" />
          </span>
        </div>
      }
      headerRight={
        <div className={styles.right}>
          {sort === "rank" ? (
            reorderButton
          ) : (
            <Tooltip content={RANK_ORDER_ONLY} relationship="description">
              {reorderButton}
            </Tooltip>
          )}
          <span className={styles.sort}>
            <Label htmlFor={sortId} className={styles.sortLabel}>
              Sort
            </Label>
            <Select
              id={sortId}
              size="medium"
              select={{ className: styles.sortSelect }}
              value={sort}
              onChange={(_e, d) => {
                const next = d.value as BacklogSort;
                setSort(next);
                // Ranking works in rank order only: another sort ends Reorder.
                if (next !== "rank") setReorderOn(false);
              }}
            >
              {BACKLOG_SORTS.map((s) => (
                <option key={s.value} value={s.value}>
                  {s.label}
                </option>
              ))}
            </Select>
          </span>
          {teamAgile && waiting > 0 ? (
            <Link href={TEAM_AGILE.triage} onClick={openTriage} className={styles.triage}>
              {waiting} {waiting === 1 ? "issue" : "issues"} waiting for triage
              <ChevronRightRegular aria-hidden="true" />
            </Link>
          ) : null}
          <Button
            className={styles.refresh}
            appearance="outline"
            aria-label="Refresh"
            title="Refresh"
            icon={
              (isFetching && !isLoading) || refresh.isLoading
                ? { children: <Spinner size="extra-tiny" aria-label="Refreshing..." /> }
                : { children: <ArrowClockwise16Regular />, className: styles.refreshIcon }
            }
            onClick={() => {
              // What is held is written first: a fresh read must not undo a held move.
              holds.flush();
              void refreshBacklog();
            }}
            disabled={isLoading || (isFetching && !isLoading) || refresh.isLoading}
          />
        </div>
      }
    >
      {data ? <span className={styles.count}>{backlogCountLine(data)}</span> : null}
      {routed.length > 0 && !dismissed ? (
        // Mounted empty and filled once the read is back, so it is read once.
        <div
          className={triageLine ? mergeClasses(styles.view, styles.back) : undefined}
          role="status"
          data-back-from-triage=""
        >
          {triageLine ? (
            <>
              <span>{triageLine}</span>
              <Button
                className={mergeClasses(styles.viewButton, styles.backDismiss)}
                size="small"
                appearance="transparent"
                onClick={() => setDismissed(true)}
              >
                Dismiss
              </Button>
            </>
          ) : null}
        </div>
      ) : null}
      {sort !== "rank" ? (
        <div className={styles.view} role="status">
          <span>
            Sorted by {sortLabel(sort).toLowerCase()}: a view, nothing is written. {RANK_ORDER_ONLY}
          </span>
          <Button
            className={styles.viewButton}
            size="small"
            appearance="secondary"
            onClick={() => setSort("rank")}
          >
            Back to rank order
          </Button>
        </div>
      ) : null}
      <HoldLine
        variant="strip"
        holds={holds}
        onUndo={undo}
        countdown={(s) => `saves in ${s}s`}
        spoken={(m) => m.label}
        heldSpoken={(m, s) => `${m.label} Saves in ${s} seconds.`}
        sent={(m) => `${m.label} ${SAVED}`}
        saving={(m) => `${m.label} · Saving…`}
        undone={(m, pending) => (pending > 0 ? undoneLine(m.named) : UNDONE)}
        undoTip="Put it back. Nothing has been written yet."
        goneTip={(m) => `${m.named} is saved in the hub's order.`}
        refused={(m, reason) => `${m.named} not moved: ${reason}`}
        late={(m) => `Too late: ${m.named} is saved in the hub's order.`}
        focusAfterDismiss={() =>
          listRef.current?.querySelector<HTMLElement>("a, button, select")?.focus()
        }
      />
      <div ref={listRef} className={styles.list}>
        {groups.map((g) =>
          g.kind === "cards" ? (
            <CardLines key={g.key} group={g} sort={sort} severities={severities} picker={picker} />
          ) : (
            <GroupTable
              key={g.key}
              group={g}
              sort={sort}
              severities={severities}
              picker={picker}
              reorder={reorder}
            />
          ),
        )}
      </div>
    </PanelFrame>
  );
}
