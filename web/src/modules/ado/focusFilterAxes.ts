// The Focus tab's filters on an Azure DevOps Space, as the search-and-filters frame takes
// them: AXES, as data (shared/filterAxes.ts), in the panel's order -- Type, Tracker link
// (a mixed Space only), Project, Card lane, Work state, PR role. The frame draws each as a
// radio group under its label and works out the chips and the count. Type, link, project
// and lane are the shell's card filters (shell/cardFilters.ts), the axes every other
// Azure DevOps tab's bar offers too (CardFilterBar.tsx); Work state and PR role are
// Focus's own (focusChoices.ts). Every one is held in the address. The defaults are Focus's rules
// (focusWords.ts, needsYou.ts), not the control's.
import type { FilterAxis } from "../../shared/filterAxes";
import type { PromptInfo, PRInfo, WorkItemInfo } from "./api.ado";
import { ALL_ROLES, ALL_STATES, ALL_VALUE } from "./axisOptions";
import { NEEDS_YOU, WORK_DEFAULT_STATE } from "./focusWords";
import { laneFor } from "./legalMoves";
import { PR_ROLE, needsYou } from "./needsYou";
import {
  hasTag,
  linkRowOf,
  matchesRepo,
  milestonesOf,
  showLinkRow,
  showTypeRow,
  sprintsOf,
  tagsOf,
  typeRowOf,
} from "./promptFilters";

/** The axes' keys: the shell's four, then the address's two (FOCUS_URL_AXES). */
export const FOCUS_AXIS = {
  type: "type",
  link: "link",
  project: "project",
  lane: "lane",
  workState: "workState",
  prRole: "prRole",
} as const;

/** Each axis's label as the bar draws it. One table, read by the bar and by the panels'
 *  filtered empty states (filteredEmpty.ts), so a filter is named the same in both. */
export const FOCUS_AXIS_LABEL = {
  type: "Type",
  link: "Tracker link",
  project: "Project",
  lane: "Card lane",
  workState: "Work state",
  prRole: "PR role",
} as const;

/** The Board's own axes' keys (CARD_URL_AXES's last three): a card's milestone is its
 *  release, the Board's word for it. */
export const BOARD_AXIS = { release: "release", sprint: "sprint", tag: "tag" } as const;

/** The value the project axis holds for "no project chosen" (the shell's null). */
export const ALL_PROJECTS = ALL_VALUE;

export interface FocusAxesInput {
  cards: readonly PromptInfo[];
  cardTypes: readonly string[];
  /** The Space's projects, as configured (a name may repeat: one per repository). Offered
   *  once each, and counted from the cards. */
  projects: readonly { name: string }[];
  workItems: readonly WorkItemInfo[];
  prs: readonly PRInfo[];
  /** Which panels the tab holds: an axis only for a panel that is there. */
  hasWork: boolean;
  hasPrs: boolean;
  /** The choices in force, so a row that would otherwise hide keeps its way out. */
  typeFilter: string;
  linkFilter: string;
  /** The card lane and the work state in force: a choice no loaded row carries is still
   *  offered, so its radio is drawn selected and its chip and count are right. */
  laneFilter: string;
  workState: string;
  /** The lanes the Space's board draws, in its order (filterLanesFor, legalMoves.ts): each
   *  is offered whether or not a card is in it, as every type is. */
  lanes: readonly string[];
  /** What a lane is called in this Space. */
  laneLabel: (status: string) => string;
  /** The Space's tracker (`/env`'s): a card is counted in the lane the Board draws it in
   *  (laneFor), as the lane filter keeps it. */
  tracker?: string;
  /** Whether the Type row's chips carry a count. The Board's do: its type filter narrows
   *  the cards alone. Focus's do not: there a type narrows Active Cards, My Work and PR
   *  Comments, which count different things, so no one number says what choosing it shows,
   *  and each panel's header reads "N of M" while it is narrowed. */
  countTypes: boolean;
}

const countOf = <T>(rows: readonly T[], keep: (r: T) => boolean) => rows.filter(keep).length;

/** My Work's state choices: Active first, then the tracker's other states as the list
 *  carries them, then the state in force if no item carries it (an address that names one,
 *  or a list not loaded yet), then All states. */
export function workStateValues(items: readonly { state: string }[], current?: string): string[] {
  const seen = Array.from(new Set(items.map((i) => i.state)))
    .filter((s) => s && s !== WORK_DEFAULT_STATE)
    .sort();
  const held =
    current && current !== WORK_DEFAULT_STATE && current !== ALL_VALUE && !seen.includes(current)
      ? [current]
      : [];
  return [WORK_DEFAULT_STATE, ...seen, ...held, ALL_VALUE];
}

export function focusFilterAxes(input: FocusAxesInput): FilterAxis[] {
  const { cards, workItems, prs } = input;
  const axes: FilterAxis[] = [];
  const cardCount = cards.length;

  if (showTypeRow(cardCount, input.typeFilter)) {
    const row = typeRowOf([...cards], [...input.cardTypes], input.typeFilter);
    axes.push({
      key: FOCUS_AXIS.type,
      label: FOCUS_AXIS_LABEL.type,
      choices: [
        { value: ALL_VALUE, label: "All" },
        ...row.map((t) => ({ value: t.label, label: t.label })),
      ],
      default: ALL_VALUE,
      count: input.countTypes
        ? (v) => (v === ALL_VALUE ? cardCount : (row.find((t) => t.label === v)?.count ?? 0))
        : undefined,
    });
  }

  if (showLinkRow([...cards], input.linkFilter)) {
    const link = linkRowOf([...cards]);
    axes.push({
      key: FOCUS_AXIS.link,
      label: FOCUS_AXIS_LABEL.link,
      choices: [
        { value: ALL_VALUE, label: "All" },
        { value: "Linked", label: "Linked" },
        { value: "Custom", label: "Custom" },
      ],
      default: ALL_VALUE,
      count: (v) => (v === "Linked" ? link.linked : v === "Custom" ? link.custom : cardCount),
    });
  }

  // The configured projects, once each (a name repeats once per repository), COUNTED
  // FROM THE CARDS as every other row is: All is every card, and a project is the cards
  // the Board's own project filter keeps for it (matchesRepo) -- its own, and every card
  // with no Azure DevOps link, which no project's filter hides -- so a count is what
  // choosing it shows.
  const projectNames = Array.from(new Set(input.projects.map((p) => p.name)));
  if (projectNames.length > 0) {
    axes.push({
      key: FOCUS_AXIS.project,
      label: FOCUS_AXIS_LABEL.project,
      choices: [
        { value: ALL_PROJECTS, label: "All" },
        ...projectNames.map((name) => ({ value: name, label: name })),
      ],
      default: ALL_PROJECTS,
      count: (v) => (v === ALL_PROJECTS ? cardCount : countOf(cards, (c) => matchesRepo(c, v))),
    });
  }

  // Every lane the board draws, in its order, a zero included; then a lane a card is in
  // that this board does not draw, by name; then a lane in force that no card is in, so it
  // can be seen and undone. A card is in the lane the Board draws it in (laneFor): a
  // backlog/ card on a Space with no Backlog lane is counted under Active, where it is drawn
  // and where the lane filter keeps it. With no cards at all the row hides, as Type's does,
  // unless a lane is in force.
  const laneOf = (c: PromptInfo) => laneFor(c.status, input.tracker);
  const drawn = [...input.lanes];
  const extra = Array.from(new Set(cards.map(laneOf)))
    .filter((s) => s && !drawn.includes(s))
    .sort((a, b) => a.localeCompare(b));
  const lanes = showTypeRow(cardCount, input.laneFilter) ? [...drawn, ...extra] : [];
  if (input.laneFilter !== ALL_VALUE && !lanes.includes(input.laneFilter)) {
    lanes.push(input.laneFilter);
  }
  if (lanes.length > 0) {
    axes.push({
      key: FOCUS_AXIS.lane,
      label: FOCUS_AXIS_LABEL.lane,
      choices: [
        { value: ALL_VALUE, label: "All" },
        ...lanes.map((s) => ({ value: s, label: input.laneLabel(s) })),
      ],
      default: ALL_VALUE,
      count: (v) => (v === ALL_VALUE ? cardCount : countOf(cards, (c) => laneOf(c) === v)),
    });
  }

  if (input.hasWork) {
    axes.push({
      key: FOCUS_AXIS.workState,
      label: FOCUS_AXIS_LABEL.workState,
      choices: workStateValues(workItems, input.workState).map((s) => ({
        value: s,
        label: s === ALL_VALUE ? ALL_STATES : s,
      })),
      default: WORK_DEFAULT_STATE,
      count: (v) => (v === ALL_VALUE ? workItems.length : countOf(workItems, (i) => i.state === v)),
    });
  }

  if (input.hasPrs) {
    axes.push({
      key: FOCUS_AXIS.prRole,
      label: FOCUS_AXIS_LABEL.prRole,
      choices: [
        { value: NEEDS_YOU.value, label: NEEDS_YOU.label },
        { value: PR_ROLE.author, label: PR_ROLE.author },
        { value: PR_ROLE.reviewer, label: PR_ROLE.reviewer },
        { value: ALL_VALUE, label: ALL_ROLES },
      ],
      default: NEEDS_YOU.value,
      count: (v) =>
        v === ALL_VALUE
          ? prs.length
          : v === NEEDS_YOU.value
            ? countOf(prs, needsYou)
            : countOf(prs, (p) => p.role === v),
    });
  }
  return axes;
}

/** The Board's own three axes, after the card filters' four: Release, Sprint and Tag --
 *  what a card is planned or tagged by (promptFilters.ts). Each is drawn on every tracker,
 *  and only when some card carries a value for it, as the dropdowns they replace were; a
 *  value in force is always one a card carries (shell/cardFilters.ts cardChoicesOf), so
 *  it is offered and can be undone. Counted from the cards, over all of them, as every
 *  other row is: a count is what choosing it shows before the other choices narrow it. */
export function boardPlanAxes(cards: readonly PromptInfo[]): FilterAxis[] {
  const axes: FilterAxis[] = [];
  const cardCount = cards.length;
  const axis = (
    key: string,
    label: string,
    values: string[],
    keep: (c: PromptInfo, v: string) => boolean,
  ) => {
    if (values.length === 0) return;
    // In the order a person reads them: Sprint 9 before Sprint 10, M2 before M10, and
    // "api" beside "UI" whatever their case.
    const ordered = [...values].sort((a, b) =>
      a.localeCompare(b, undefined, { numeric: true, sensitivity: "base" }),
    );
    axes.push({
      key,
      label,
      choices: [
        { value: ALL_VALUE, label: "All" },
        ...ordered.map((v) => ({ value: v, label: v })),
      ],
      default: ALL_VALUE,
      count: (v) => (v === ALL_VALUE ? cardCount : countOf(cards, (c) => keep(c, v))),
    });
  };
  axis(BOARD_AXIS.release, "Release", milestonesOf(cards), (c, v) => (c.milestone ?? "") === v);
  axis(BOARD_AXIS.sprint, "Sprint", sprintsOf(cards), (c, v) => c.sprint === v);
  axis(BOARD_AXIS.tag, "Tag", tagsOf(cards), hasTag);
  return axes;
}
