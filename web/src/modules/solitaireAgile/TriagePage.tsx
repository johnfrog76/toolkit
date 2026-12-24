import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import type { Ref } from "react";
import {
  Button,
  Caption1,
  Spinner,
  Subtitle2,
  makeStyles,
  mergeClasses,
  tokens,
} from "@fluentui/react-components";
import {
  ArrowClockwise16Regular,
  OrganizationRegular,
  TaskListLtrRegular,
} from "@fluentui/react-icons";
import { EmptyState } from "../../shared/EmptyState";
import { HoldLine, undoKeys } from "../../shared/HoldLine";
import { postShellNotice } from "../../shell/notices";
import { StampToggle } from "../../shared/StampToggle";
import { useHeldSends } from "../../shared/useHeldSends";
import type { HeldSend, RestoreReason } from "../../shared/useHeldSends";
import { PanelFrame } from "../../shared/PanelFrame";
import { StatusMessage } from "../../shared/StatusMessage";
import { useGetEnvQuery } from "../../shell/api";
import { roleTokens } from "../../shell/themeRoles";
import { useGetMilestonesQuery } from "../ado/api.ado";
import { ActionDialog } from "../ado/ActionDialog";
import type { CommandResponse } from "../ado/api.ado";
import { buildCloseWorkItemParams, buildRouteParams, commandResultMessage } from "../ado/cliBridge";
import type { RouteFields } from "../ado/cliBridge";
import { noteRouted } from "../ado/triageReturn";
import { sortMilestoneTitles } from "../ado/milestones";
import {
  useGetOrgChartQuery,
  useGetTriageQuery,
  useRefreshTriageMutation,
  useRunRouteMutation,
  useRunTriageCloseMutation,
} from "./api.solitaireAgile";
import type { TriageGroup, TriageIssue, TriageResponse } from "./api.solitaireAgile";
import { CardCopy, TriageCard, copyForLeaving } from "./TriageCard";
import { CloseQuestion, PoolQuestion, TargetButton, ZoneButton } from "./TriageTargets";
import {
  POOL_CHOICES,
  SEAT_KEYS,
  poolChoiceName,
  seatTargets,
  targetKey,
  whyNoWorkerLabel,
} from "./triageSeats";
import type { PoolChoice, Target } from "./triageSeats";

// Triage, `/solitaire-agile/triage` (docs/modules/solitaire-agile.md, "The web UI";
// design "Triage as a deck", the spec for the board half): the open issues ONE AT
// A TIME, as a deck -- the ones in no milestone first because nobody has placed
// them, then each milestone as the agent orders them. The issue is an index card
// (TriageCard) with two questions stamped on it: how severe, and which release.
// Beside it, the third: who takes it. One button per position of the org chart in
// use (GET /api/ritual/org), the builder pool last, Skip on the left and Close
// under the card. Keys 1-6 pick a seat, the left arrow skips, the down arrow
// closes -- on this page only, never while a field has the focus.
//
// Every answer is ONE write, and a write is a CLI verb through the bridge: a
// seat is `Route <n> -Seat <position>.<seat>`, the pool `Route <n> -Size <size>`
// (the large size with -DeepWater), a stamp or a release `Route` with that switch, and
// Close the registered `CloseItem <n> -Comment <words> -Reason NotPlanned`.
// Nothing is stored here (D-TA2). Deep water's second move (D-TA4), Split, stays
// under the card: the new-issue dialog (ActionDialog's new-item door) opened with
// this issue named as the parent, so each piece is created through
// POST /api/cmd/NewItem with -Parent and lands as a sub-issue of it. Skip writes nothing: the card goes to the back
// of the deck for this visit.
//
// A seat, the pool or Close is HELD before it is sent (shared/useHeldSends): the
// card leaves the deck at once, the next comes up with the focus, and the header's
// pending pill counts down five seconds beside an Undo (or Cmd/Ctrl+Z) that puts
// the card back on top and sends nothing. Leaving the page sends what is held. A
// refused send puts the card back on top, its reason on the pill. The stamps and
// the release still write at once. The card can be dragged onto any target, the way a press
// picks it; the buttons and the keys are the whole of triage without a mouse.
//
// The deck is the read's ORDER taken once, when it first arrives: an answer
// refreshes the read (a milestone moves an issue to another group), and the
// issue in front of you must not jump.

/** The heading the group with no milestone reads under -- this page's label. */
const NO_MILESTONE = "No milestone";
/** The target release's answer for no milestone. Route cannot take a milestone
 *  off, so choosing it writes nothing. */
const UNSCHEDULED = "Unscheduled";

/** The column of seats, headed as a question would be. */
const SEATS_HEADING = "Hand off to a seat";
/** The words on Skip and Close: the word, what it does, and its key. */
const SKIP_WORD = "Skip";
const SKIP_ABOUT = "Back of the deck. Nothing changes on GitHub.";
/** Skip's words once a severity or a release was saved on the card in front:
 *  the card is sorted, and sending it on keeps what was chosen. */
const NEXT_WORD = "Next";
const NEXT_ABOUT = "Keeps what you chose. Back of the deck.";
const CLOSE_WORD = "Close";
const CLOSE_ABOUT = "a duplicate, or won't do";
/** The keys, as `aria-keyshortcuts` names them and as Skip and Close say them. */
const SKIP_KEY = "ArrowLeft";
const CLOSE_KEY = "ArrowDown";
const SKIP_KEY_LINE = "or press ←";
const CLOSE_KEY_LINE = "or press ↓";

/** CloseItem's reason that closes a GitHub issue as not planned: both choices use it. */
export const CLOSE_REASON = "NotPlanned";
/** Close's two choices: the button, the comment GitHub shows a stranger, and the held line. */
export const CLOSE_CHOICES = [
  {
    id: "duplicate",
    label: "Duplicate",
    comment: "Closed in triage as a duplicate.",
    held: "Close as a duplicate",
  },
  {
    id: "wont-do",
    label: "Won't do",
    comment: "Closed in triage: not planned.",
    held: "Close as not planned",
  },
] as const;

/** The card's own drag type: the Board's lanes never take it, nor these targets a Board card. */
export const ISSUE_DRAG_TYPE = "application/x-toolkit-issue";
/** How long the card let go of takes to fade out over the next one. */
const LEAVE_MS = 200;
/** Undo's tooltip when nothing is held and nothing has been sent. */
const UNDO_IDLE = "Undo works only while a card is held.";
/** Undo's tooltip, held or not yet used: both keys, whichever machine. */
const UNDO_TIP = "Undo the last card (⌘Z / Ctrl+Z)";

/** The deck emptied by this visit's answers. */
const DECK_EMPTY = "The deck is empty.";
const DECK_EMPTY_DETAIL = "Every card in the deck is routed or closed.";
/** No org chart is in use (the read's 404 `missing` or `no-hub`): no seats, and where to choose one. */
const NO_ORG = "No org chart is in use.";
const NO_ORG_DETAIL = "Choose one on the Org tab.";
/** The org read failed: not "no chart", only that the seats were not read. */
const ORG_UNREAD = "Couldn't read the org chart, so the seats aren't shown.";
/** The chart reads, and no position of it has a seat: the pool stands alone. */
const ORG_NO_SEATS = "The org chart in use has no seats to route to.";
/** The org read's spinner and the words Fluent draws beside it. */
const ORG_READING = "Reading the org chart…";
/** The org read's kinds that mean no chart is in use, rather than a read that failed. */
const NO_ORG_KINDS = ["missing", "no-hub"];

/** Did the org read fail because there is no chart in use? A 404 the agent said is one. */
export function noOrgInUse(error: unknown): boolean {
  const e = error as { status?: unknown; data?: { detail?: { kind?: unknown } } } | undefined;
  const kind = e?.data?.detail?.kind;
  return e?.status === 404 && typeof kind === "string" && NO_ORG_KINDS.includes(kind);
}
const AGENT_AWAY = "The agent did not answer. Nothing was written.";
const READ_AWAY = "The agent did not answer. Nothing was read again.";
/** What Split does, said on its button: the precedent is GitHub's own "Create sub-issue". */
const SPLIT_TITLE = "Create sub-issues of this one, one at a time";

const useStyles = makeStyles({
  page: { display: "flex", flexDirection: "column", gap: tokens.spacingVerticalM, width: "100%" },
  // The panel (the board's): radius 6, padding 14 18 18; the header's row and its rule 10
  // apart, the rule and the body 12.
  panel: {
    borderRadius: tokens.borderRadiusLarge,
    padding: "14px 18px 18px",
    gap: 0,
    // The board's faint edge: the alpha stroke, black or white at a few percent.
    // Fluent's Card draws its edge on ::after: the board's faint edge is the alpha stroke.
    "::after": {
      borderRadius: tokens.borderRadiusLarge,
      borderTopColor: tokens.colorNeutralStrokeAlpha,
      borderRightColor: tokens.colorNeutralStrokeAlpha,
      borderBottomColor: tokens.colorNeutralStrokeAlpha,
      borderLeftColor: tokens.colorNeutralStrokeAlpha,
    },
    "& > div:first-child": { columnGap: "10px", paddingBottom: "10px" },
    "& > [data-panel-frame-body]": { paddingTop: "12px" },
  },
  // The stage: Skip, the centre column (the card, Close under it, the keys line), the
  // seats. Each takes its own height. At the tablet width the seats go under, three across.
  stage: {
    display: "grid",
    gridTemplateColumns: "190px minmax(0, 540px) 300px",
    gridTemplateAreas: `"skip centre seats"`,
    justifyContent: "center",
    alignItems: "start",
    gap: "22px",
    paddingTop: "6px",
    "@media (max-width: 1024px)": {
      gridTemplateColumns: "190px minmax(0, 1fr)",
      gridTemplateAreas: `"skip centre" "seats seats"`,
    },
  },
  centre: {
    gridArea: "centre",
    display: "flex",
    flexDirection: "column",
    gap: "14px",
    minWidth: 0,
  },
  skip: { gridArea: "skip", display: "flex", minWidth: 0 },
  seats: {
    gridArea: "seats",
    display: "flex",
    flexDirection: "column",
    gap: "8px",
    minWidth: 0,
  },
  seatList: {
    display: "flex",
    flexDirection: "column",
    gap: "8px",
    "@media (max-width: 1024px)": {
      display: "grid",
      gridTemplateColumns: "repeat(3, minmax(0, 1fr))",
    },
  },
  seatsHeading: {
    margin: 0,
    padding: "0 2px",
    fontSize: tokens.fontSizeBase200,
    lineHeight: tokens.lineHeightBase200,
    fontWeight: tokens.fontWeightSemibold,
    color: tokens.colorNeutralForeground2,
  },
  // The header: the title, then the card's group line.
  headerLeft: {
    display: "flex",
    alignItems: "center",
    flexWrap: "wrap",
    columnGap: "10px",
    minWidth: 0,
  },
  title: { margin: 0 },
  group: {
    color: tokens.colorNeutralForeground2,
    fontSize: "13px",
    lineHeight: tokens.lineHeightBase300,
  },
  // Refresh: an outlined square, 32 high, one clockwise arrow (Fluent's 16px drawing) at 14px.
  refresh: {
    minWidth: "auto",
    height: "32px",
    padding: "0 8px",
    borderRadius: tokens.borderRadiusLarge,
  },
  refreshIcon: { width: "14px", height: "14px", fontSize: "14px" },
  // The button's wrapper adds no line box of its own to the header's height.
  refreshWrap: { display: "inline-flex" },
  // The line under Close: how to drag, and every key.
  keysLine: {
    margin: 0,
    textAlign: "center",
    fontSize: tokens.fontSizeBase200,
    lineHeight: tokens.lineHeightBase200,
    color: tokens.colorNeutralForeground3,
  },
  // The questions on the card: Priority's stamps, then the release.
  row: { display: "flex", flexWrap: "wrap", alignItems: "center", gap: "8px" },
  releaseRow: { marginTop: "10px", flexWrap: "nowrap" },
  label: {
    width: "100px",
    flexShrink: 0,
    fontSize: tokens.fontSizeBase200,
    lineHeight: tokens.lineHeightBase200,
    color: tokens.colorNeutralForeground2,
  },
  select: {
    boxSizing: "border-box",
    minWidth: 0,
    maxWidth: "280px",
    height: "30px",
    padding: "0 8px",
    borderRadius: tokens.borderRadiusMedium,
    border: `${tokens.strokeWidthThin} solid ${tokens.colorNeutralStroke1}`,
    backgroundColor: roleTokens.paperFace,
    color: tokens.colorNeutralForeground1,
    fontFamily: "inherit",
    fontSize: "13px",
    ":disabled": {
      cursor: "not-allowed",
      color: tokens.colorNeutralForegroundDisabled,
      backgroundColor: tokens.colorNeutralBackgroundDisabled,
      border: `${tokens.strokeWidthThin} solid ${tokens.colorNeutralStrokeDisabled}`,
    },
  },
  // The deck this visit emptied, where the card was.
  empty: { textAlign: "center", padding: "18px 0 10px" },
  emptyTitle: {
    margin: 0,
    fontSize: tokens.fontSizeBase400,
    lineHeight: tokens.lineHeightBase400,
    fontWeight: tokens.fontWeightSemibold,
    color: tokens.colorNeutralForeground2,
  },
  emptyDetail: {
    margin: "6px 0 0",
    fontSize: "13px",
    lineHeight: tokens.lineHeightBase300,
    color: tokens.colorNeutralForeground3,
  },
  // What the last stamp, release or Skip did: one line beside Split.
  status: {
    minHeight: tokens.lineHeightBase200,
    paddingTop: tokens.spacingVerticalXS,
    whiteSpace: "pre-wrap",
    minWidth: 0,
  },
  refusal: { width: "100%" },
  orgReading: { display: "flex", justifyContent: "center", padding: tokens.spacingVerticalL },
  // Split, deep water's second move (the board does not draw it), under the keys line,
  // with the status line beside it.
  splitRow: {
    display: "flex",
    alignItems: "flex-start",
    gap: tokens.spacingHorizontalM,
  },
});

/** The order the read gives: each group's issues, group by group. */
export function triageQueue(data: TriageResponse): number[] {
  return data.groups.flatMap((g) => g.issues.map((i) => i.number));
}

/** Where an issue stands in the read now: the issue and its group. */
export function locate(
  data: TriageResponse | undefined,
  n: number,
): { issue: TriageIssue; group: TriageGroup } | null {
  for (const group of data?.groups ?? []) {
    const issue = group.issues.find((i) => i.number === n);
    if (issue) return { issue, group };
  }
  return null;
}

/** The header's group line: the card's milestone (or none), then its unrouted and routed counts. */
export function groupLine(group: TriageGroup): string {
  return `${group.milestone || NO_MILESTONE} · ${group.unrouted} unrouted, ${group.routed} routed`;
}

/** A hand-off on its way: the card, and whether it routes (a seat, the pool) or closes. */
export interface Moving {
  number: number;
  routed: boolean;
}

/** Does the read count an issue as routed? Someone has it (the agent's `who`; an older
 *  agent's size). */
const isRouted = (issue: TriageIssue): boolean => !!(issue.who ?? issue.size);

/** The group's counts as they will be once what is moving has landed: a route takes an
 *  unrouted card to routed, a close takes the card out. Each card is read where `data`
 *  has it, so a card the read already shows routed moves nothing. */
export function movedGroup(
  group: TriageGroup,
  moving: readonly Moving[],
  data: TriageResponse | undefined,
): TriageGroup {
  let { unrouted, routed } = group;
  const seen = new Set<number>();
  for (const m of moving) {
    if (seen.has(m.number)) continue;
    seen.add(m.number);
    const at = locate(data, m.number);
    if (!at || at.group.milestone !== group.milestone) continue;
    const had = isRouted(at.issue);
    if (m.routed) {
      if (!had) {
        unrouted -= 1;
        routed += 1;
      }
    } else if (had) routed -= 1;
    else unrouted -= 1;
  }
  return { ...group, unrouted: Math.max(0, unrouted), routed: Math.max(0, routed) };
}

/** The line under the card: drag it, or the keys -- the seats' (1 to `seatKeys`), Skip's
 *  (named as its box is: skip, or next once the card is sorted), Close's and Undo's. */
export function keysLine(seatKeys: number, undoCap: string, sorted = false): string {
  const seats = seatKeys > 1 ? `1–${seatKeys}` : seatKeys === 1 ? "1" : "";
  const drag = seats ? `Drag the card to a seat, or press ${seats}` : "Drag the card to a seat";
  const left = (sorted ? NEXT_WORD : SKIP_WORD).toLowerCase();
  return `${drag} · ← ${left} · ↓ close · ${undoCap} undo`;
}

/** What was saved on a card from this page: its severity, its release, or both. */
export interface Sorted {
  severity?: string;
  milestone?: string;
}

/** The status line when a stamp or a release is saved: what was saved, in the sorted line's
 *  words. The page says it rather than the verb, whose line is about routing. */
export function savedLine(saved: Sorted): string {
  return `${saved.severity ?? saved.milestone ?? ""} saved.`;
}

/** The status line when a card is sent on: what was saved on it, or that it was skipped. */
export function sentOnLine(n: number, saved: Sorted | undefined): string {
  const parts = [saved?.severity, saved?.milestone].filter((p): p is string => !!p);
  return parts.length > 0 ? `#${n} sorted: ${parts.join(" · ")} ✓` : `#${n} skipped.`;
}

/** What the page calls an item nobody has. */
const NOBODY = "nobody";

/** What a worker size is said after: the label is the size the issue needs, not
 *  someone who has it. */
const SIZE_PREFIX = "size: ";

/** Who has an issue, said (D-AR10): "me", "@<login>", its size as "size: <worker
 *  name>", or nobody. The agent's `who` decides; a read from an older agent, with
 *  no `who`, falls back to the size it always sent. */
export function whoLabel(issue: TriageIssue): string {
  const who = issue.who ?? issue.size;
  if (issue.size && who === issue.size) return `${SIZE_PREFIX}${issue.worker || issue.size}`;
  return who || NOBODY;
}

/** The deck after a card leaves it, and after a card goes to the back. */
export const withoutTop = (deck: number[]): number[] => deck.slice(1);
/** The deck without one card, by its number: the card a write was for, wherever it is now. */
export const without = (deck: number[], n: number): number[] => deck.filter((x) => x !== n);
export const topToBack = (deck: number[]): number[] =>
  deck.length > 1 ? [...deck.slice(1), deck[0]] : deck;

/** A refused verb's own sentence, for "#<n> not sent: <sentence>": its error, else its output. */
export function statedSentence(result: CommandResponse, fallback: string): string {
  // The CLI's refusal opens "Error: "; after "not sent:" the word says nothing more.
  const said = (result.error?.trim() || result.output?.trim() || "").replace(/^Error:\s*/i, "");
  return said || commandResultMessage(result, fallback);
}

/** The deck with card `n` back on top, wherever it was. */
export const backOnTop = (deck: number[], n: number): number[] => [n, ...without(deck, n)];
/** The deck with card `n` second, under the card in front: a refusal that must not
 *  swap the card the person is working on. On an empty deck it is the only card. */
export const backSecond = (deck: number[], n: number): number[] => {
  const rest = without(deck, n);
  return rest.length === 0 ? [n] : [rest[0], n, ...rest.slice(1)];
};

/** How long after a refused card lands on top a key still means the card that was
 *  in front before it: about a person's reaction time, so a key already on its way
 *  acts on the card they saw. */
export const LANDED_GRACE_MS = 600;

/** The held line's words for a card: where it goes, then its severity and its release when set. */
export function heldLabel(n: number, to: string, severity = "", release = ""): string {
  return [`#${n} → ${to}`, severity, release].filter(Boolean).join(" · ");
}

/** A card held on its way to a seat, the pool or Close. */
interface HeldCard extends HeldSend {
  number: number;
  /** A route (a seat, the pool), or a close. */
  routed: boolean;
  /** What a screen reader hears as the hold starts, before ", sends in 5 seconds." */
  spoken: string;
}

/** May the page move things? Not under reduced motion, and not where it cannot ask. */
function motionAllowed(): boolean {
  return (
    typeof window !== "undefined" &&
    typeof window.matchMedia === "function" &&
    !window.matchMedia("(prefers-reduced-motion: reduce)").matches
  );
}

/** Is the key's target a field that wants the key for itself? */
function isField(target: EventTarget | null): boolean {
  if (!(target instanceof HTMLElement)) return false;
  if (target.isContentEditable) return true;
  if (/^(INPUT|SELECT|TEXTAREA)$/.test(target.tagName)) return true;
  return !!target.closest('[role="combobox"], [role="textbox"], [role="listbox"], [role="dialog"]');
}

export function TriagePage() {
  const styles = useStyles();
  const { data: env, isLoading: envLoading } = useGetEnvQuery();
  const space = env?.config?.activeSpace ?? "";
  const { data, isLoading, isFetching, error, fulfilledTimeStamp } = useGetTriageQuery(space, {
    skip: envLoading,
  });
  // Refresh reads the tracker again past the agent's 60-second read.
  const [refreshTriage, { isLoading: refreshing }] = useRefreshTriageMutation();
  const { data: milestoneData } = useGetMilestonesQuery();
  const { data: org, error: orgError, isLoading: orgLoading } = useGetOrgChartQuery("");
  // The seats are numbered once the org read has settled, so a key never moves under you.
  const orgSettled = !orgLoading || !!org || !!orgError;
  const [runRoute] = useRunRouteMutation();
  const [runClose] = useRunTriageCloseMutation();

  // The deck and the snapshot are taken from the FIRST read; a refresh after an
  // answer updates what an issue carries, never which issue is in front. After
  // that only Refresh deals, from its own fresh read -- never from the cache.
  const [deck, setDeck] = useState<number[] | null>(null);
  const [snapshot, setSnapshot] = useState<TriageResponse | null>(null);
  const [dealt, setDealt] = useState(false);
  // True while Refresh's fresh read is on its way: the deck is empty, the page is loading.
  const [dealing, setDealing] = useState(false);
  // A stamp or a release on its way: those still write at once.
  const [sending, setSending] = useState(false);
  // The card is being dragged: every target that can take it is outlined.
  const [dragging, setDragging] = useState(false);
  // The card just let go of, fading out over the next one.
  const [leaving, setLeaving] = useState<{ node: HTMLElement; at: number } | null>(null);
  const leaves = useRef(0);
  const [poolOpen, setPoolOpen] = useState(false);
  const [closeOpen, setCloseOpen] = useState(false);
  const [said, setSaid] = useState("");
  // What this page saved on each card, by number: kept until the page is left, as GitHub keeps it.
  const [sorted, setSorted] = useState<Record<number, Sorted>>({});
  const [refusal, setRefusal] = useState<{ text: string; at: number } | null>(null);
  // Each refusal's own number, so a second one remounts the message and is announced.
  const refusals = useRef(0);
  // Where the focus goes after the next render: the card, or a target's key.
  const [focusNext, setFocusNext] = useState<string | null>(null);
  // The issue being split: the dialog is mounted only while it is open, so its
  // reads run only when Split is used.
  const [splitting, setSplitting] = useState<number | null>(null);

  // The seat, pool and Close writes, each held before it is sent. A refused one is
  // said on the header's line and its card comes back; one refused after the page
  // was left is said by the shell, above whatever page is open then.
  const holds = useHeldSends<HeldCard>({
    onRefusedAway: (c, reason) => postShellNotice(`#${c.number} not sent: ${reason}`),
  });
  // Whether the person is busy with something a returning card must not take from
  // them: a question open, Split open. Read when a refusal lands, which is later
  // than the render that drew them, so it is kept current in a ref.
  const busy = useRef(false);
  useEffect(() => {
    busy.current = poolOpen || closeOpen || splitting !== null;
  });
  // A refused card that just landed on top, over the card that was in front: for a
  // moment a key still means the card the person saw.
  const landed = useRef<{ n: number; under: number; at: number } | null>(null);

  const readable = !!data && !error;
  // Taken while rendering: once the deck is set the condition is false, so it
  // happens once, and the first frame with data already shows the deck. A card
  // held or on its way is not dealt again.
  if (readable && !dealt && data.tracker.ok) {
    setDealt(true);
    setDeck(triageQueue(data).filter((n) => !holds.isPending(String(n))));
    setSnapshot(data);
  }

  const milestones = useMemo(() => {
    const titles = (milestoneData?.milestones ?? [])
      .filter((m) => m.state === "open")
      .map((m) => m.title);
    return sortMilestoneTitles(Array.from(new Set(titles)));
  }, [milestoneData]);

  const targets: Target[] = useMemo(
    () => seatTargets(org && !orgError ? org.tree.positions : [], space),
    [org, orgError, space],
  );
  const sizeLabels = useMemo(
    () => new Set((readable ? data.sizes : []).map((s) => s.label.toLowerCase())),
    [readable, data],
  );
  const poolWhyNot = useCallback(
    (c: PoolChoice) => (sizeLabels.has(c.size) ? "" : whyNoWorkerLabel(c)),
    [sizeLabels],
  );

  const current = deck && deck.length > 0 ? deck[0] : null;
  // The card in front had a severity or a release saved here: Skip reads Next.
  const inFrontSorted = current !== null && !!sorted[current];
  const here =
    current === null ? null : (locate(data, current) ?? locate(snapshot ?? undefined, current));
  // The group of the card last in front: once the deck is empty the header still says how its
  // last cards landed. Taken while rendering, as the deck is, so the empty frame already has it.
  const [lastGroup, setLastGroup] = useState<string | null>(null);
  if (here && here.group.milestone !== lastGroup) setLastGroup(here.group.milestone);

  // The elements the focus moves to, by key: the card, each target, each choice.
  const cardRef = useRef<HTMLElement | null>(null);
  // The Refresh button's wrapper: the button itself takes no ref.
  const refreshRef = useRef<HTMLSpanElement | null>(null);
  const refs = useRef(new Map<string, HTMLButtonElement | null>());
  const refFor = useCallback(
    (key: string): Ref<HTMLButtonElement> =>
      (el: HTMLButtonElement | null) => {
        refs.current.set(key, el);
      },
    [],
  );
  useEffect(() => {
    if (focusNext === null) return;
    const el =
      focusNext === "card"
        ? cardRef.current
        : focusNext === "refresh"
          ? refreshRef.current?.querySelector("button")
          : refs.current.get(focusNext);
    el?.focus();
    setFocusNext(null); // eslint-disable-line react-hooks/set-state-in-effect
  }, [focusNext]);

  // The card let go of fades for LEAVE_MS, then goes.
  useEffect(() => {
    if (!leaving) return;
    const gone = setTimeout(() => setLeaving(null), LEAVE_MS);
    return () => clearTimeout(gone);
  }, [leaving]);
  // A drag that ends anywhere ends the lift, even when its card has left the page.
  useEffect(() => {
    if (!dragging) return;
    const end = () => setDragging(false);
    window.addEventListener("dragend", end);
    window.addEventListener("drop", end);
    return () => {
      window.removeEventListener("dragend", end);
      window.removeEventListener("drop", end);
    };
  }, [dragging]);

  /** Refresh: the deck is dealt again from the fresh read's own answer. If the
   *  agent does not answer, the deck there was comes back as it was. */
  const startOver = () => {
    // What is held is sent first: a fresh deck must not deal a card that is on its way.
    holds.flush();
    const before = { deck, snapshot };
    setDealing(true);
    setDeck(null);
    setSnapshot(null);
    setPoolOpen(false);
    setCloseOpen(false);
    setSaid("");
    setRefusal(null);
    refreshTriage(space)
      .unwrap()
      .then((fresh) => {
        const queue = fresh.tracker.ok
          ? triageQueue(fresh).filter((n) => !holds.isPending(String(n)))
          : null;
        // The loading frame ends in the same render the card is dealt in, so the focus finds it.
        setDealing(false);
        setSnapshot(fresh);
        setDeck(queue);
        // Refresh left the page while it read: the focus goes to the card, or back to Refresh.
        setFocusNext(queue && queue.length > 0 ? "card" : "refresh");
      })
      .catch(() => {
        setDealing(false);
        setDeck(before.deck);
        setSnapshot(before.snapshot);
        setRefusal({ text: READ_AWAY, at: ++refusals.current });
        setFocusNext(before.deck && before.deck.length > 0 ? "card" : "refresh");
      });
  };

  /** One stamp or release write through the bridge, at once; true when the verb said it was done.
   *  Done, the status line is `said`; refused, it is the verb's own sentence. */
  const send = async (
    run: () => Promise<CommandResponse>,
    done: string,
    said: string,
  ): Promise<boolean> => {
    setSending(true);
    setRefusal(null);
    setSaid("");
    let ok = false;
    try {
      const result = await run();
      ok = result.status === "success";
      if (!ok) setRefusal({ text: commandResultMessage(result, done), at: ++refusals.current });
      else setSaid(said);
    } catch {
      setRefusal({ text: AGENT_AWAY, at: ++refusals.current });
    }
    setSending(false);
    return ok;
  };

  /** Card `n` back: on top with the focus after an undo, or after a refusal when the
   *  person is not busy. A refusal while a question or Split is open, or a field has
   *  the focus, puts it second, under the card in front, and leaves the focus alone:
   *  the pill names it. */
  const putBack = (n: number, why: RestoreReason) => {
    if (why === "refused" && (busy.current || isField(document.activeElement))) {
      setDeck((d) => backSecond(d ?? [], n));
      return;
    }
    setDeck((d) => {
      const before = d ?? [];
      if (why === "refused" && before.length > 0 && before[0] !== n)
        landed.current = { n, under: before[0], at: Date.now() };
      return backOnTop(before, n);
    });
    setPoolOpen(false);
    setCloseOpen(false);
    setFocusNext("card");
  };

  /** Hold the card in front on its way: it leaves the deck now, the next one up with
   *  the focus -- or, when it was the last, the Refresh button beside the empty deck --
   *  and its write waits for the hold to end. */
  const holdOff = (
    to: string,
    run: (n: number, keepalive: boolean) => Promise<CommandResponse>,
    done: string,
    routed: boolean,
    n: number | null = current,
  ) => {
    if (n === null || !deck || !deck.includes(n)) return;
    const card = locate(data, n) ?? locate(snapshot ?? undefined, n);
    if (!card) return;
    const label = routed
      ? heldLabel(n, to, card.issue.severity, card.group.milestone)
      : heldLabel(n, to);
    holds.hold({
      id: String(n),
      number: n,
      routed,
      label,
      spoken: routed ? `#${n} to ${to}` : `#${n}, ${to.toLowerCase()}`,
      send: async ({ keepalive }) => {
        try {
          const result = await run(n, keepalive);
          if (result.status !== "success")
            return { ok: false, reason: statedSentence(result, done) };
          // A written Route is what the Backlog list's "back from Triage" line counts.
          if (routed) noteRouted(n);
          return { ok: true };
        } catch {
          return { ok: false, reason: AGENT_AWAY };
        }
      },
      restore: (why) => putBack(n, why),
    });
    landed.current = null;
    // The card fades where it lay, over the next one.
    if (n === current && cardRef.current && motionAllowed())
      setLeaving({ node: copyForLeaving(cardRef.current), at: ++leaves.current });
    const rest = without(deck, n);
    setDeck(rest);
    setDragging(false);
    setPoolOpen(false);
    setCloseOpen(false);
    setSaid("");
    setRefusal(null);
    setFocusNext(rest.length > 0 ? "card" : "refresh");
  };

  const route = (fields: Omit<RouteFields, "number">, to: string, n: number | null = current) =>
    holdOff(
      to,
      (k, keepalive) =>
        runRoute({ params: buildRouteParams({ number: k, ...fields }), keepalive }).unwrap(),
      "Routed.",
      true,
      n,
    );

  const pickTarget = (t: Target, n: number | null = current) => {
    if (sending || n === null) return;
    if (t.kind === "pool") {
      // The pool asks its question about the card in front, and only that one.
      if (n !== current) return;
      setCloseOpen(false);
      setPoolOpen(true);
      setFocusNext(`pool:${POOL_CHOICES[0].size}`);
      return;
    }
    if (!t.address) return;
    route({ seat: t.address }, t.title, n);
  };

  const choosePool = (c: PoolChoice) => {
    if (sending || poolWhyNot(c)) return;
    route(
      { size: c.size, deepWater: c.deepWater || undefined },
      `Builder pool, ${poolChoiceName(c)}`,
    );
  };
  const cancelPool = () => {
    setPoolOpen(false);
    setFocusNext("pool");
  };

  const skip = (n: number | null = current) => {
    if (sending || n === null || !deck) return;
    setDeck(n === current ? topToBack(deck) : [...without(deck, n), n]);
    setPoolOpen(false);
    setCloseOpen(false);
    setRefusal(null);
    setSaid(sentOnLine(n, sorted[n]));
    setFocusNext("card");
  };

  const openClose = () => {
    if (sending || current === null) return;
    setPoolOpen(false);
    setCloseOpen(true);
    setFocusNext(`close:${CLOSE_CHOICES[0].id}`);
  };
  const cancelClose = () => {
    setCloseOpen(false);
    setFocusNext("close");
  };
  const chooseClose = (id: string) => {
    const c = CLOSE_CHOICES.find((x) => x.id === id);
    if (!c || sending || current === null) return;
    holdOff(
      c.held,
      (n, keepalive) =>
        runClose({
          params: buildCloseWorkItemParams({
            workItemId: n,
            comment: c.comment,
            reason: CLOSE_REASON,
          }),
          keepalive,
        }).unwrap(),
      "Closed.",
      false,
    );
  };

  const undo = () => {
    holds.undo();
  };

  /** The card a key means: the one in front, unless a refused card landed over it a
   *  moment ago -- then the one the person saw, which is now second. */
  const keyedCard = (): number | null => {
    const l = landed.current;
    if (!l || current !== l.n || Date.now() - l.at > LANDED_GRACE_MS) return current;
    return deck?.includes(l.under) ? l.under : current;
  };

  // A stamp or a release: one Route on the card in front, which stays in front and
  // keeps the focus where it is, on the card's own control, whatever the answer.
  // What it saved is kept by card, so Skip reads Next and the status line names it.
  const answer = (fields: Omit<RouteFields, "number">, done: string) => {
    if (current === null || sending) return;
    const n = current;
    const saved: Sorted = {};
    if (fields.severity) saved.severity = fields.severity;
    if (fields.milestone) saved.milestone = fields.milestone;
    void send(
      () => runRoute({ params: buildRouteParams({ number: n, ...fields }) }).unwrap(),
      done,
      savedLine(saved),
    ).then((ok) => {
      if (!ok) return;
      noteRouted(n);
      setSorted((all) => ({ ...all, [n]: { ...all[n], ...saved } }));
    });
  };

  /** A drop on a target does what the target's press does, and ends the drag. */
  const dropped = (then: () => void) => {
    setDragging(false);
    then();
  };

  // The keys, on this page alone: listened for while it is mounted, and never
  // while a field has the focus, a question is open or a write is on its way.
  const onKey = useRef<(e: KeyboardEvent) => void>(() => {});
  useEffect(() => {
    onKey.current = (e: KeyboardEvent) => {
      // A held key repeats: only the press counts, so holding 3 cannot route the next card too.
      if (e.repeat || e.defaultPrevented) return;
      // Cmd+Z or Ctrl+Z takes the newest held card back -- never in a field, whose undo is its own.
      // With nothing held it still asks, so an undo a moment too late is told so.
      if ((e.metaKey || e.ctrlKey) && !e.altKey && !e.shiftKey && e.key.toLowerCase() === "z") {
        if (isField(e.target)) return;
        e.preventDefault();
        undo();
        return;
      }
      if (e.ctrlKey || e.metaKey || e.altKey) return;
      if (isField(e.target)) return;
      if (current === null || sending || poolOpen || closeOpen || splitting !== null) return;
      // A refused card that landed on top a moment ago: the key means the card under it.
      const n = keyedCard();
      if (e.key === SKIP_KEY) {
        e.preventDefault();
        skip(n);
        return;
      }
      if (e.key === CLOSE_KEY) {
        e.preventDefault();
        // Close asks about the card in front; a key meant for the one under it does nothing.
        if (n === current) openClose();
        return;
      }
      if (!orgSettled) return;
      const at = targets.findIndex((_, i) => targetKey(i) !== "" && targetKey(i) === e.key);
      if (at < 0) return;
      e.preventDefault();
      pickTarget(targets[at], n);
    };
  });
  useEffect(() => {
    const listen = (e: KeyboardEvent) => onKey.current(e);
    document.addEventListener("keydown", listen);
    return () => document.removeEventListener("keydown", listen);
  }, []);

  // The title the web writes, the way Backlog writes "Backlog — <space>".
  const header = readable ? `Triage — ${data.space || space}` : "";
  let empty;
  if (!readable) {
    empty = (
      <EmptyState
        icon={<TaskListLtrRegular />}
        tone="unread"
        title="Could not read the open issues"
        detail="The agent did not answer. Nothing was read."
      />
    );
  } else if (!(snapshot ?? data).tracker.ok) {
    // Refresh's own answer first: the cached read may still be the one before it.
    empty = (
      <EmptyState
        icon={<TaskListLtrRegular />}
        title="Triage reads a GitHub Space"
        detail={(snapshot ?? data).tracker.reason}
      />
    );
  } else if (deck !== null && snapshot !== null && triageQueue(snapshot).length === 0) {
    empty = <EmptyState icon={<TaskListLtrRegular />} title="Nothing is open to triage" />;
  } else if (deck !== null && current === null) {
    empty = (
      <div className={styles.empty} data-testid="triage-deck-empty">
        <p className={styles.emptyTitle}>{DECK_EMPTY}</p>
        <p className={styles.emptyDetail}>{DECK_EMPTY_DETAIL}</p>
      </div>
    );
  }

  const issue = here?.issue;
  const deepLabel = readable ? data.deepWaterLabel : "";
  // What is on its way moves the group's counts now; an Undo or a refusal takes it out of
  // the hold, so they move back. A card sent and not yet in a fresh read still counts.
  const moving: Moving[] = [
    ...holds.held.map((h) => h.item),
    ...holds.sending,
    ...(holds.lastSent && (fulfilledTimeStamp ?? 0) < holds.lastSent.at
      ? [holds.lastSent.item]
      : []),
  ];
  // In front, the card's group; with the deck emptied by this visit, the group its last card was in,
  // from the freshest read (an empty one when every card of it has left the read).
  const read = data ?? snapshot ?? undefined;
  const emptiedGroup: TriageGroup | null =
    !here && deck !== null && deck.length === 0 && lastGroup !== null
      ? (read?.groups.find((g) => g.milestone === lastGroup) ?? {
          milestone: lastGroup,
          open: 0,
          routed: 0,
          unrouted: 0,
          context: "",
          issues: [],
        })
      : null;
  const groupNow = here?.group ?? emptiedGroup;
  const shownGroup = groupNow ? movedGroup(groupNow, moving, read) : null;
  // What a stamp, a release or Skip did; a held hand-off is said on the header's line.
  const statusLine = (
    <Caption1 className={styles.status} data-testid="triage-status" role="status">
      {sending ? "Sending..." : said}
    </Caption1>
  );

  return (
    <div className={styles.page}>
      <PanelFrame
        className={styles.panel}
        loading={envLoading || isLoading || dealing}
        loadingLabel="Reading the open issues..."
        empty={empty}
        headerLeft={
          readable ? (
            <div className={styles.headerLeft}>
              <Subtitle2 as="h1" className={styles.title}>
                {header}
              </Subtitle2>
              {shownGroup && (
                <span className={styles.group} data-testid="triage-group">
                  {groupLine(shownGroup)}
                </span>
              )}
            </div>
          ) : undefined
        }
        headerRight={
          // Refresh stays where it was pressed when its read said the tracker is out of
          // reach, so the page can read again without being left.
          readable && (deck || (snapshot && !snapshot.tracker.ok)) ? (
            <HoldLine
              holds={holds}
              onUndo={undo}
              spoken={(c) => c.spoken}
              undone={(c) => `Undone. #${c.number} is back on top.`}
              undoTip={UNDO_TIP}
              goneTip={(c) => `#${c.number} has gone to GitHub. ${UNDO_IDLE}`}
              refused={(c, reason) => `#${c.number} not sent: ${reason}`}
              late={(c) => `Too late: #${c.number} has gone to GitHub.`}
              focusAfterDismiss={() => setFocusNext(current !== null ? "card" : "refresh")}
              after={
                <span ref={refreshRef} className={styles.refreshWrap}>
                  <Button
                    className={styles.refresh}
                    appearance="outline"
                    icon={
                      isFetching || refreshing
                        ? { children: <Spinner size="extra-tiny" aria-label="Refreshing..." /> }
                        : { children: <ArrowClockwise16Regular />, className: styles.refreshIcon }
                    }
                    onClick={startOver}
                    disabled={sending || isFetching || refreshing}
                    title="Read the issues again"
                  />
                </span>
              }
            />
          ) : undefined
        }
      >
        {issue && here && (
          <div className={styles.stage} data-testid="triage-issue">
            <div className={styles.skip}>
              <ZoneButton
                word={inFrontSorted ? NEXT_WORD : SKIP_WORD}
                about={inFrontSorted ? NEXT_ABOUT : SKIP_ABOUT}
                keyLine={SKIP_KEY_LINE}
                shortcut={SKIP_KEY}
                kind="skip"
                locked={sending}
                onPick={() => skip()}
                buttonRef={refFor("skip")}
                testId="triage-skip"
                drop={{ accepts: ISSUE_DRAG_TYPE, dragging, onDrop: () => dropped(() => skip()) }}
              />
            </div>

            <div className={styles.centre}>
              <TriageCard
                key={issue.number}
                issue={issue}
                deepWaterLabel={deepLabel}
                // Drawn only when someone has it: "nobody" is not written on the card.
                who={whoLabel(issue) === NOBODY ? "" : whoLabel(issue)}
                waiting={deck ? deck.length - 1 : 0}
                cardRef={cardRef}
                drag={
                  sending || splitting !== null
                    ? undefined
                    : {
                        type: ISSUE_DRAG_TYPE,
                        lifted: dragging,
                        onStart: () => setDragging(true),
                        onEnd: () => setDragging(false),
                      }
                }
                leaving={leaving ? <CardCopy key={leaving.at} node={leaving.node} /> : undefined}
              >
                <div className={styles.row} role="group" aria-labelledby="triage-severity">
                  <span className={styles.label} id="triage-severity">
                    Priority
                  </span>
                  {/* A pressed stamp sends its own label again: Route takes no
                      severity off, so pressing it clears nothing. */}
                  {data!.severities.map((s) => (
                    <StampToggle
                      key={s}
                      pressed={issue.severity === s}
                      disabled={sending}
                      onClick={() => answer({ severity: s }, `Priority ${s}.`)}
                    >
                      {s}
                    </StampToggle>
                  ))}
                </div>

                <div className={mergeClasses(styles.row, styles.releaseRow)}>
                  <label className={styles.label} htmlFor="triage-release">
                    Target release
                  </label>
                  <select
                    id="triage-release"
                    className={styles.select}
                    value={here.group.milestone}
                    disabled={sending || (milestones.length === 0 && !here.group.milestone)}
                    onChange={(e) => {
                      const value = e.target.value;
                      if (value) answer({ milestone: value }, `Set the milestone: ${value}.`);
                    }}
                  >
                    <option value="">{UNSCHEDULED}</option>
                    {/* The issue's own milestone is always an answer, even when it is
                        closed or the open list has not come: the select never says
                        Unscheduled for an issue that has a milestone. */}
                    {here.group.milestone && !milestones.includes(here.group.milestone) && (
                      <option value={here.group.milestone}>{here.group.milestone}</option>
                    )}
                    {milestones.map((m) => (
                      <option key={m} value={m}>
                        {m}
                      </option>
                    ))}
                  </select>
                </div>
              </TriageCard>

              <div>
                <ZoneButton
                  word={CLOSE_WORD}
                  about={CLOSE_ABOUT}
                  keyLine={CLOSE_KEY_LINE}
                  shortcut={CLOSE_KEY}
                  kind="close"
                  locked={sending}
                  onPick={openClose}
                  buttonRef={refFor("close")}
                  testId="triage-close"
                  drop={{ accepts: ISSUE_DRAG_TYPE, dragging, onDrop: () => dropped(openClose) }}
                />
                {closeOpen && (
                  <CloseQuestion
                    number={issue.number}
                    choices={CLOSE_CHOICES}
                    onChoose={chooseClose}
                    onCancel={cancelClose}
                    choiceRef={(id) => refFor(`close:${id}`)}
                  />
                )}
              </div>

              <p className={styles.keysLine} data-testid="triage-keys">
                {keysLine(
                  orgSettled ? Math.min(targets.length, SEAT_KEYS) : 0,
                  undoKeys().cap,
                  inFrontSorted,
                )}
              </p>
              {refusal && (
                <div className={styles.refusal}>
                  {/* A send that did not happen: red is kept for it. */}
                  <StatusMessage key={refusal.at} status="error" onDismiss={() => setRefusal(null)}>
                    {refusal.text}
                  </StatusMessage>
                </div>
              )}
              <div className={styles.splitRow}>
                <Button
                  size="small"
                  disabled={sending}
                  title={SPLIT_TITLE}
                  onClick={() => setSplitting(issue.number)}
                >
                  Split
                </Button>
                {statusLine}
              </div>
            </div>

            <section className={styles.seats} aria-labelledby="triage-seats-heading">
              <h2 id="triage-seats-heading" className={styles.seatsHeading}>
                {SEATS_HEADING}
              </h2>
              {orgError && noOrgInUse(orgError) && (
                <div data-testid="triage-no-org">
                  <EmptyState
                    icon={<OrganizationRegular />}
                    tone="empty"
                    title={NO_ORG}
                    detail={NO_ORG_DETAIL}
                  />
                </div>
              )}
              {orgError && !noOrgInUse(orgError) && (
                <div data-testid="triage-org-unread">
                  <EmptyState icon={<OrganizationRegular />} tone="unread" title={ORG_UNREAD} />
                </div>
              )}
              {org && !orgError && targets.length === 1 && (
                <div data-testid="triage-org-no-seats">
                  <EmptyState icon={<OrganizationRegular />} tone="empty" title={ORG_NO_SEATS} />
                </div>
              )}
              {!orgSettled ? (
                <div className={styles.orgReading} data-testid="triage-org-reading">
                  <Spinner size="tiny" label={ORG_READING} />
                </div>
              ) : (
                <div className={styles.seatList} data-testid="triage-seats">
                  {targets.map((t, i) => (
                    <div key={t.id}>
                      <TargetButton
                        target={t}
                        keyHint={targetKey(i)}
                        locked={sending}
                        onPick={() => pickTarget(t)}
                        buttonRef={refFor(t.kind === "pool" ? "pool" : `seat:${t.id}`)}
                        drop={{
                          accepts: ISSUE_DRAG_TYPE,
                          dragging,
                          onDrop: () => dropped(() => pickTarget(t)),
                        }}
                      />
                      {t.kind === "pool" && poolOpen && (
                        <PoolQuestion
                          choices={POOL_CHOICES}
                          whyNot={poolWhyNot}
                          onChoose={choosePool}
                          onCancel={cancelPool}
                          choiceRef={(size) => refFor(`pool:${size}`)}
                        />
                      )}
                    </div>
                  ))}
                </div>
              )}
            </section>
          </div>
        )}
      </PanelFrame>
      {refusal && !(issue && here) && (
        <div className={styles.refusal}>
          {/* Refresh's read did not come, and no card is in front to carry the message. */}
          <StatusMessage key={refusal.at} status="error" onDismiss={() => setRefusal(null)}>
            {refusal.text}
          </StatusMessage>
        </div>
      )}
      {splitting !== null && (
        <ActionDialog
          open
          onClose={() => setSplitting(null)}
          tab="new-item"
          initialParent={splitting}
        />
      )}
    </div>
  );
}
