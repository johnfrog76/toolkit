import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import type { Ref } from "react";
import {
  Body1,
  Button,
  Caption1,
  Select,
  Spinner,
  Subtitle2,
  makeStyles,
  tokens,
} from "@fluentui/react-components";
import { OrganizationRegular, TaskListLtrRegular } from "@fluentui/react-icons";
import { EmptyState } from "../../shared/EmptyState";
import { StampToggle } from "../../shared/StampToggle";
import { PanelFrame } from "../../shared/PanelFrame";
import { RefreshButton } from "../../shared/RefreshButton";
import { StatusMessage } from "../../shared/StatusMessage";
import { useGetEnvQuery } from "../../shell/api";
import { useGetMilestonesQuery } from "../ado/api.ado";
import { ActionDialog } from "../ado/ActionDialog";
import type { CommandResponse } from "../ado/api.ado";
import { buildCloseWorkItemParams, buildRouteParams, commandResultMessage } from "../ado/cliBridge";
import type { RouteFields } from "../ado/cliBridge";
import { noteRouted } from "../ado/triageReturn";
import {
  useGetOrgChartQuery,
  useGetTriageQuery,
  useRefreshTriageMutation,
  useRunRouteMutation,
  useRunTriageCloseMutation,
} from "./api.solitaireAgile";
import type { TriageGroup, TriageIssue, TriageResponse } from "./api.solitaireAgile";
import { TriageCard } from "./TriageCard";
import { CloseQuestion, PoolQuestion, TargetButton, ZoneButton } from "./TriageTargets";
import {
  POOL_CHOICES,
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
// of the deck for this visit. A seat, the pool or Close takes the card off the
// deck once its write succeeds, and the next card comes up with the focus.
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
/** The words on Skip and Close, and what their InfoTips say. */
const SKIP_WORD = "Skip";
const SKIP_ABOUT = "Back of the deck. Nothing changes on GitHub.";
const CLOSE_WORD = "Close";
const CLOSE_ABOUT = "A duplicate, or won't do.";
/** The keys, as `aria-keyshortcuts` names them and as the caps draw them. */
const SKIP_KEY = "ArrowLeft";
const CLOSE_KEY = "ArrowDown";
const SKIP_CAP = "←";
const CLOSE_CAP = "↓";

/** CloseItem's reason that closes a GitHub issue as not planned: both choices use it. */
export const CLOSE_REASON = "NotPlanned";
/** Close's two choices: the button, the comment GitHub shows a stranger, and the status line. */
export const CLOSE_CHOICES = [
  {
    id: "duplicate",
    label: "Duplicate",
    comment: "Closed in triage as a duplicate.",
    said: "closed as a duplicate",
  },
  {
    id: "wont-do",
    label: "Won't do",
    comment: "Closed in triage: not planned.",
    said: "closed: not planned",
  },
] as const;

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
  // The stage: Skip, the card, the seats; Close under the card. Under 1024px the
  // card comes first, the seats as a grid under it, then Skip and Close side by side.
  stage: {
    display: "grid",
    gridTemplateColumns: "190px minmax(0, 556px) 300px",
    gridTemplateAreas: `"skip card seats" ". close seats"`,
    gridTemplateRows: "auto 1fr",
    columnGap: tokens.spacingHorizontalXL,
    rowGap: tokens.spacingVerticalM,
    justifyContent: "center",
    alignItems: "start",
    paddingTop: tokens.spacingVerticalS,
    "@media (max-width: 1024px)": {
      gridTemplateColumns: "minmax(0, 1fr) minmax(0, 1fr)",
      gridTemplateAreas: `"card card" "seats seats" "skip close"`,
      gridTemplateRows: "auto",
      rowGap: tokens.spacingVerticalXXL,
    },
  },
  cardColumn: {
    gridArea: "card",
    display: "flex",
    flexDirection: "column",
    gap: tokens.spacingVerticalM,
    minWidth: 0,
    "@media (max-width: 1024px)": { alignItems: "center" },
  },
  // The card is 540px: Close lines up under it, and the stack's edges sit in the 16px beside it.
  close: {
    gridArea: "close",
    width: "100%",
    maxWidth: "540px",
    // Beside Skip at the tablet width: stretched to the row, so the two boxes match.
    "@media (max-width: 1024px)": { maxWidth: "none", alignSelf: "stretch" },
  },
  skip: {
    gridArea: "skip",
    alignSelf: "stretch",
    paddingBottom: "14px",
    "@media (max-width: 1024px)": { paddingBottom: 0 },
  },
  seats: {
    gridArea: "seats",
    display: "flex",
    flexDirection: "column",
    gap: tokens.spacingVerticalS,
    minWidth: 0,
  },
  seatList: {
    display: "flex",
    flexDirection: "column",
    gap: tokens.spacingVerticalS,
    "@media (max-width: 1024px)": {
      display: "grid",
      gridTemplateColumns: "repeat(3, minmax(0, 1fr))",
      gap: tokens.spacingHorizontalS,
    },
  },
  context: { color: tokens.colorNeutralForeground3, minHeight: tokens.lineHeightBase300 },
  question: {
    display: "flex",
    alignItems: "center",
    gap: tokens.spacingHorizontalM,
    flexWrap: "wrap",
    minHeight: "32px",
  },
  label: { width: "7.5rem", flexShrink: 0, color: tokens.colorNeutralForeground2 },
  choices: {
    display: "flex",
    gap: tokens.spacingHorizontalS,
    flexWrap: "wrap",
    alignItems: "center",
  },
  select: { minWidth: "16rem" },
  // A fixed box, so a line arriving moves nothing: what the last answer did.
  status: {
    height: `calc(2 * ${tokens.lineHeightBase200})`,
    overflowY: "auto",
    whiteSpace: "pre-wrap",
    width: "100%",
    maxWidth: "540px",
    // Beside Split at the tablet width: one line, level with Split's word, and no
    // taller than Split, so the row is Split's height.
    "@media (max-width: 1024px)": {
      paddingTop: tokens.spacingVerticalXS,
      height: tokens.lineHeightBase300,
    },
  },
  refusal: { width: "100%", maxWidth: "540px" },
  // At the tablet width the heading's own margin goes, so the gap above it is the grid's XXL.
  seatsHeading: { "@media (max-width: 1024px)": { marginTop: 0 } },
  orgReading: { display: "flex", justifyContent: "center", padding: tokens.spacingVerticalL },
  // Split, deep water's second move, on its own row under the card.
  split: {
    display: "flex",
    width: "100%",
    maxWidth: "540px",
    "@media (max-width: 1024px)": { width: "auto", flexShrink: 0 },
  },
  // Split and the status line: stacked at desktop; one row at the tablet width, so
  // the seats' heading sits one XXL gap under Split.
  splitRow: {
    display: "flex",
    flexDirection: "column",
    gap: tokens.spacingVerticalM,
    width: "100%",
    maxWidth: "540px",
    "@media (max-width: 1024px)": {
      flexDirection: "row",
      alignItems: "flex-start",
      gap: tokens.spacingHorizontalM,
    },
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

/** The context line above the issue: its milestone (or none), then the counts. */
export function contextLine(group: TriageGroup): string {
  return `${group.milestone || NO_MILESTONE} — ${group.context}`;
}

/** What the page calls an item nobody has. */
const NOBODY = "nobody";

/** Who has an issue, said (D-AR10): "me", "@<login>", its size's worker name,
 *  or nobody. The agent's `who` decides; a read from an older agent, with no
 *  `who`, falls back to the size it always sent. */
export function whoLabel(issue: TriageIssue): string {
  const who = issue.who ?? issue.size;
  if (issue.size && who === issue.size) return issue.worker || issue.size;
  return who || NOBODY;
}

/** The deck after a card leaves it, and after a card goes to the back. */
export const withoutTop = (deck: number[]): number[] => deck.slice(1);
/** The deck without one card, by its number: the card a write was for, wherever it is now. */
export const without = (deck: number[], n: number): number[] => deck.filter((x) => x !== n);
export const topToBack = (deck: number[]): number[] =>
  deck.length > 1 ? [...deck.slice(1), deck[0]] : deck;

/** The polite line after a card is handed off: the number, the seat, the next number. */
export function routedLine(n: number, to: string, next: number | undefined): string {
  return next === undefined ? `#${n} → ${to}.` : `#${n} → ${to}. Next: #${next}.`;
}

/** Is the key's target a field that wants the key for itself? */
function isField(target: EventTarget | null): boolean {
  if (!(target instanceof HTMLElement)) return false;
  if (target.isContentEditable) return true;
  if (/^(INPUT|SELECT|TEXTAREA)$/.test(target.tagName)) return true;
  return !!target.closest('[role="combobox"], [role="textbox"], [role="listbox"], [role="dialog"]');
}

/** What a send was, so the page knows which target spins and where focus returns. */
type Pressed =
  | { kind: "seat"; id: string }
  | { kind: "pool"; size: string }
  | { kind: "close"; id: string }
  | { kind: "card" };

const pressedKey = (p: Pressed | null): string =>
  !p
    ? ""
    : p.kind === "seat"
      ? `seat:${p.id}`
      : p.kind === "pool"
        ? `pool:${p.size}`
        : p.kind === "close"
          ? `close:${p.id}`
          : "card";

export function TriagePage() {
  const styles = useStyles();
  const { data: env, isLoading: envLoading } = useGetEnvQuery();
  const space = env?.config?.activeSpace ?? "";
  const { data, isLoading, isFetching, error } = useGetTriageQuery(space, {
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
  const [pressed, setPressed] = useState<Pressed | null>(null);
  const [poolOpen, setPoolOpen] = useState(false);
  const [closeOpen, setCloseOpen] = useState(false);
  const [said, setSaid] = useState("");
  const [refusal, setRefusal] = useState<{ text: string; at: number } | null>(null);
  // Each refusal's own number, so a second one remounts the message and is announced.
  const refusals = useRef(0);
  // Where the focus goes after the next render: the card, or a target's key.
  const [focusNext, setFocusNext] = useState<string | null>(null);
  // The issue being split: the dialog is mounted only while it is open, so its
  // reads run only when Split is used.
  const [splitting, setSplitting] = useState<number | null>(null);

  const readable = !!data && !error;
  // Taken while rendering: once the deck is set the condition is false, so it
  // happens once, and the first frame with data already shows the deck.
  if (readable && !dealt && data.tracker.ok) {
    setDealt(true);
    setDeck(triageQueue(data));
    setSnapshot(data);
  }

  const milestones = useMemo(() => {
    const titles = (milestoneData?.milestones ?? [])
      .filter((m) => m.state === "open")
      .map((m) => m.title);
    return Array.from(new Set(titles));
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
  const here =
    current === null ? null : (locate(data, current) ?? locate(snapshot ?? undefined, current));
  const sending = pressed !== null;
  const sendingKey = pressedKey(pressed);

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

  /** Refresh: the deck is dealt again from the fresh read's own answer. If the
   *  agent does not answer, the deck there was comes back as it was. */
  const startOver = () => {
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
        const queue = fresh.tracker.ok ? triageQueue(fresh) : null;
        setSnapshot(fresh);
        setDeck(queue);
        // Refresh left the page while it read: the focus goes to the card, or back to Refresh.
        setFocusNext(queue && queue.length > 0 ? "card" : "refresh");
      })
      .catch(() => {
        setDeck(before.deck);
        setSnapshot(before.snapshot);
        setRefusal({ text: READ_AWAY, at: ++refusals.current });
        setFocusNext(before.deck && before.deck.length > 0 ? "card" : "refresh");
      })
      .finally(() => setDealing(false));
  };

  /** One write through the bridge; true when the verb said it was done. */
  const send = async (
    p: Pressed,
    run: () => Promise<CommandResponse>,
    done: string,
    returnTo: string,
  ): Promise<boolean> => {
    setPressed(p);
    setRefusal(null);
    setSaid("");
    let ok = false;
    try {
      const result = await run();
      ok = result.status === "success";
      if (!ok) setRefusal({ text: commandResultMessage(result, done), at: ++refusals.current });
      else setSaid(commandResultMessage(result, done));
    } catch {
      setRefusal({ text: AGENT_AWAY, at: ++refusals.current });
    }
    setPressed(null);
    // Refused: the card stays, and the focus goes back to what was pressed.
    if (!ok) setFocusNext(returnTo);
    return ok;
  };

  /** The card `n` is done with: off the deck by its number, the next one up with the
   *  focus -- or, when it was the last, the Refresh button beside the empty deck. */
  const handedOff = (n: number, line: string) => {
    const rest = deck ? without(deck, n) : [];
    setDeck((d) => (d ? without(d, n) : d));
    setPoolOpen(false);
    setCloseOpen(false);
    setSaid(line);
    setFocusNext(rest.length > 0 ? "card" : "refresh");
  };

  const route = (fields: Omit<RouteFields, "number">, p: Pressed, to: string, returnTo: string) => {
    if (current === null || !deck) return;
    const next = deck[1];
    void send(
      p,
      () => runRoute({ params: buildRouteParams({ number: current, ...fields }) }).unwrap(),
      "Routed.",
      returnTo,
    ).then((ok) => {
      if (!ok) return;
      // A written Route is what the Backlog list's "back from Triage" line counts.
      noteRouted(current);
      handedOff(current, routedLine(current, to, next));
    });
  };

  const pickTarget = (t: Target) => {
    if (sending || current === null) return;
    if (t.kind === "pool") {
      setCloseOpen(false);
      setPoolOpen(true);
      setFocusNext(`pool:${POOL_CHOICES[0].size}`);
      return;
    }
    if (!t.address) return;
    route({ seat: t.address }, { kind: "seat", id: t.id }, t.title, `seat:${t.id}`);
  };

  const choosePool = (c: PoolChoice) => {
    if (sending || poolWhyNot(c)) return;
    route(
      { size: c.size, deepWater: c.deepWater || undefined },
      { kind: "pool", size: c.size },
      poolChoiceName(c),
      `pool:${c.size}`,
    );
  };
  const cancelPool = () => {
    setPoolOpen(false);
    setFocusNext("pool");
  };

  const skip = () => {
    if (sending || current === null || !deck) return;
    setDeck(topToBack(deck));
    setPoolOpen(false);
    setCloseOpen(false);
    setRefusal(null);
    setSaid(`#${current} skipped.`);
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
    void send(
      { kind: "close", id },
      () =>
        runClose({
          params: buildCloseWorkItemParams({
            workItemId: current,
            comment: c.comment,
            reason: CLOSE_REASON,
          }),
        }).unwrap(),
      "Closed.",
      `close:${id}`,
    ).then((ok) => {
      if (ok) handedOff(current, `#${current} ${c.said}.`);
    });
  };

  // A stamp or a release: one Route on the card in front, which stays in front.
  const answer = (fields: Omit<RouteFields, "number">, done: string) => {
    if (current === null || sending) return;
    void send(
      { kind: "card" },
      () => runRoute({ params: buildRouteParams({ number: current, ...fields }) }).unwrap(),
      done,
      // A stamp or a release refused leaves the focus where it is: on the card's own control.
      "",
    ).then((ok) => {
      if (ok) noteRouted(current);
    });
  };

  // The keys, on this page alone: listened for while it is mounted, and never
  // while a field has the focus, a question is open or a write is on its way.
  const onKey = useRef<(e: KeyboardEvent) => void>(() => {});
  useEffect(() => {
    onKey.current = (e: KeyboardEvent) => {
      // A held key repeats: only the press counts, so holding 3 cannot route the next card too.
      if (e.repeat || e.defaultPrevented || e.ctrlKey || e.metaKey || e.altKey) return;
      if (isField(e.target)) return;
      if (current === null || sending || poolOpen || closeOpen || splitting !== null) return;
      if (e.key === SKIP_KEY) {
        e.preventDefault();
        skip();
        return;
      }
      if (e.key === CLOSE_KEY) {
        e.preventDefault();
        openClose();
        return;
      }
      if (!orgSettled) return;
      const at = targets.findIndex((_, i) => targetKey(i) !== "" && targetKey(i) === e.key);
      if (at < 0) return;
      e.preventDefault();
      pickTarget(targets[at]);
    };
  });
  useEffect(() => {
    const listen = (e: KeyboardEvent) => onKey.current(e);
    document.addEventListener("keydown", listen);
    return () => document.removeEventListener("keydown", listen);
  }, []);

  // The page's own title, written as the other tabs write theirs ("Backlog — <space>"):
  // the read's text is the terminal's, with its "--".
  const header = readable ? `Triage — ${data.space}` : "";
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
      <EmptyState icon={<TaskListLtrRegular />} title={DECK_EMPTY} detail={DECK_EMPTY_DETAIL} />
    );
  }

  const issue = here?.issue;
  const deepLabel = readable ? data.deepWaterLabel : "";
  // A deck emptied by answers keeps the last line said, so the last hand-off is heard.
  const statusLine = (
    <Caption1 className={styles.status} data-testid="triage-status" role="status">
      {sending ? "Sending..." : said}
    </Caption1>
  );

  return (
    <div className={styles.page}>
      <PanelFrame
        loading={envLoading || isLoading || dealing}
        loadingLabel="Reading the open issues..."
        empty={empty}
        headerLeft={readable ? <Subtitle2 as="h1">{header}</Subtitle2> : undefined}
        headerRight={
          // Refresh stays where it was pressed when its read said the tracker is out of
          // reach, so the page can read again without being left.
          readable && (deck || (snapshot && !snapshot.tracker.ok)) ? (
            <>
              {deck && <Caption1>{deck.length} left</Caption1>}
              <span ref={refreshRef}>
                <RefreshButton
                  onClick={startOver}
                  isFetching={isFetching || refreshing}
                  disabled={sending}
                  title="Read the issues again"
                />
              </span>
            </>
          ) : undefined
        }
      >
        {issue && here && (
          <div className={styles.stage} data-testid="triage-issue">
            <div className={styles.cardColumn}>
              <Body1 className={styles.context} data-testid="triage-context">
                {contextLine(here.group)}
              </Body1>
              <TriageCard
                issue={issue}
                deepWaterLabel={deepLabel}
                who={whoLabel(issue)}
                waiting={deck ? deck.length - 1 : 0}
                cardRef={cardRef}
              >
                <div className={styles.question} role="group" aria-labelledby="triage-severity">
                  <Body1 className={styles.label} id="triage-severity">
                    Severity
                  </Body1>
                  <div className={styles.choices}>
                    {/* A pressed stamp sends its own label again: Route takes no
                        severity off, so pressing it clears nothing. */}
                    {data!.severities.map((s) => (
                      <StampToggle
                        key={s}
                        pressed={issue.severity === s}
                        disabled={sending}
                        onClick={() => answer({ severity: s }, `Severity ${s}.`)}
                      >
                        {s}
                      </StampToggle>
                    ))}
                  </div>
                </div>

                <div className={styles.question}>
                  <Body1 className={styles.label}>Target release</Body1>
                  <Select
                    className={styles.select}
                    aria-label="Target release"
                    value={here.group.milestone}
                    disabled={sending || (milestones.length === 0 && !here.group.milestone)}
                    onChange={(_e, d) => {
                      if (d.value) answer({ milestone: d.value }, `Set the milestone: ${d.value}.`);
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
                  </Select>
                </div>
              </TriageCard>
              {refusal && (
                <div className={styles.refusal}>
                  {/* A send that did not happen: red is kept for it. */}
                  <StatusMessage key={refusal.at} status="error" onDismiss={() => setRefusal(null)}>
                    {refusal.text}
                  </StatusMessage>
                </div>
              )}
              <div className={styles.splitRow}>
                <div className={styles.split}>
                  <Button
                    size="small"
                    disabled={sending}
                    title={SPLIT_TITLE}
                    onClick={() => setSplitting(issue.number)}
                  >
                    Split
                  </Button>
                </div>
                {statusLine}
              </div>
            </div>

            <section className={styles.seats} aria-labelledby="triage-seats-heading">
              <Subtitle2 as="h2" id="triage-seats-heading" className={styles.seatsHeading}>
                {SEATS_HEADING}
              </Subtitle2>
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
                  {targets.map((t, i) =>
                    t.kind === "pool" && poolOpen ? (
                      <PoolQuestion
                        key={t.id}
                        choices={POOL_CHOICES}
                        whyNot={poolWhyNot}
                        sending={pressed?.kind === "pool" ? pressed.size : ""}
                        onChoose={choosePool}
                        onCancel={cancelPool}
                        choiceRef={(size) => refFor(`pool:${size}`)}
                      />
                    ) : (
                      <TargetButton
                        key={t.id}
                        target={t}
                        keyHint={targetKey(i)}
                        sending={sendingKey === `seat:${t.id}`}
                        locked={sending && sendingKey !== `seat:${t.id}`}
                        onPick={() => pickTarget(t)}
                        buttonRef={refFor(t.kind === "pool" ? "pool" : `seat:${t.id}`)}
                      />
                    ),
                  )}
                </div>
              )}
            </section>

            <div className={styles.skip}>
              <ZoneButton
                word={SKIP_WORD}
                keyHint={SKIP_CAP}
                shortcut={SKIP_KEY}
                about={SKIP_ABOUT}
                tall
                locked={sending}
                onPick={skip}
                buttonRef={refFor("skip")}
                testId="triage-skip"
              />
            </div>

            <div className={styles.close}>
              {closeOpen ? (
                <CloseQuestion
                  number={issue.number}
                  choices={CLOSE_CHOICES}
                  sending={pressed?.kind === "close" ? pressed.id : ""}
                  onChoose={chooseClose}
                  onCancel={cancelClose}
                  choiceRef={(id) => refFor(`close:${id}`)}
                />
              ) : (
                <ZoneButton
                  word={CLOSE_WORD}
                  keyHint={CLOSE_CAP}
                  shortcut={CLOSE_KEY}
                  about={CLOSE_ABOUT}
                  locked={sending}
                  onPick={openClose}
                  buttonRef={refFor("close")}
                  testId="triage-close"
                />
              )}
            </div>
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
