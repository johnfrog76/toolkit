// ToolKit's card filters -- type, tracker link, card lane and project, and the Board's
// release, sprint and tag -- held in the ADDRESS on every Space: `?type=Bug&lane=Active`.
// Every tab of cards filters through the shared search-and-filters bar -- an Azure DevOps
// Space's tabs, a local Space's Board and a GitHub Space's Board alike -- and the bar's
// choices live in the address, so a view survives a reload and travels with a link. A
// default is never written. Only the search words stay in the store (filtersSlice.ts), as
// they do on every Space.
import { useCallback, useLayoutEffect, useMemo, useRef } from "react";
import { useUrlFilters } from "../shared/useUrlFilters";
import type { UrlAxis } from "../shared/useUrlFilters";
import { ALL_VALUE } from "../modules/ado/axisOptions";
import { UNTYPED, milestonesOf, sprintsOf, tagsOf } from "../modules/ado/promptFilters";
import type { PlannedCard } from "../modules/ado/promptFilters";
import { laneFor } from "../modules/ado/legalMoves";
import { STATUS } from "./consts";
import { initialFilters } from "./filterDefaults";
import type { FiltersState } from "./filterDefaults";

/** The value the project axis holds in the address for "no project chosen" (the
 *  store's null): the axis's own All, as on the bar (focusFilterAxes.ts). */
const ALL_PROJECTS = ALL_VALUE;

/** The tracker-link choices besides All (promptFilters.ts's LinkFilter). */
const LINK_CHOICES = ["Linked", "Custom"];

/** The card filters every tab of cards reads -- Focus and the Boards alike -- in the bar's
 *  panel order. A choice made on one is in force on the other. Their names never meet the
 *  Issues' or Focus's own (focusChoices.test.ts holds that). */
export const SHARED_CARD_URL_AXES = [
  { key: "type", default: initialFilters.typeFilter },
  {
    key: "link",
    default: initialFilters.linkFilter,
    valid: (v: string) => LINK_CHOICES.includes(v),
  },
  { key: "project", default: ALL_PROJECTS },
  { key: "lane", default: initialFilters.stateFilter },
] as const satisfies readonly UrlAxis[];

/** The Board's own three, after the shared four on its bar (CardFilterBar.tsx). A card's
 *  milestone is `release`, the Board's word for it, and never the Issues' `milestone`.
 *  Every other tab ignores them: Focus neither counts nor clears them, so they are still
 *  in the address when you come back. A Space switch takes them out with the rest. */
export const BOARD_URL_AXES = [
  { key: "release", default: ALL_VALUE },
  { key: "sprint", default: ALL_VALUE },
  { key: "tag", default: ALL_VALUE },
] as const satisfies readonly UrlAxis[];

/** Every card filter the address holds: what a Board's bar reads, writes and clears. */
export const CARD_URL_AXES = [...SHARED_CARD_URL_AXES, ...BOARD_URL_AXES] as const;

export type CardFilterKey = (typeof CARD_URL_AXES)[number]["key"];

/** Whether this Space's card filters are the address's: on every Space, once /env has
 *  answered. Until then the store's defaults stand, so nothing is read from an address
 *  the Space's lists cannot yet check. */
export function cardFiltersInAddress(env: { tracker?: string } | undefined): boolean {
  return !!env;
}

const NO_PROJECTS: readonly { name: string }[] = [];

/** The projects the card filters' Project axis can name: the Space's declared ones on an
 *  Azure DevOps or local Space, and none on a GitHub Space -- a project matches a card's
 *  ADO link, so on GitHub a `?project=` in the address reads as All, as the bar offers no
 *  Project axis there to show or undo it. A GitHub Space may still declare projects for
 *  other reasons (its repository list). */
export function cardFilterProjects(
  env: { tracker?: string; config?: { projects?: readonly { name: string }[] } } | undefined,
): readonly { name: string }[] {
  if (!env || env.tracker === "github") return NO_PROJECTS;
  return env.config?.projects ?? NO_PROJECTS;
}

/** What a Space's card filters can name: the lists the bar's axes are drawn from. The
 *  cards are the status read's; the types and projects are /env's. */
export interface CardFilterSources {
  cardTypes?: readonly string[];
  projects?: readonly { name: string }[];
  cards?: readonly ({ status: string; type: string | null } & PlannedCard)[];
  /** The Space's tracker (`/env`'s): a lane is one its Board draws a card in (laneFor). */
  tracker?: string;
}

/** The card filters' values with every one the Space cannot name read as All, so an
 *  address that names nothing -- `?lane=Bogus`, a project the Space does not declare --
 *  hides no card. A type is a configured one, one a card names, or Untyped; a lane is a
 *  card state from the shared vocabulary or one a card is in, and one the Space's Board
 *  draws a card in (laneFor) -- so on an Azure DevOps Space, which draws a Backlog-state
 *  card in Active, `?lane=Backlog` reads as All; a project is one the Space
 *  declares, and on a Space that declares none, any project reads as All. A release, a
 *  sprint or a tag is one a card carries -- they have no vocabulary beyond the cards --
 *  and a tag is matched ignoring case and read as the card's own spelling, the one the
 *  bar offers. The link's own rule is CARD_URL_AXES's. The address itself is not
 *  rewritten. */
export function cardChoicesOf(
  values: Readonly<Record<string, string>>,
  sources: CardFilterSources,
): Record<CardFilterKey, string> {
  const cards = sources.cards ?? [];
  const types = new Set<string>([...(sources.cardTypes ?? []), UNTYPED]);
  for (const c of cards) if (c.type) types.add(c.type);
  const lanes = new Set<string>(Object.values(STATUS));
  for (const c of cards) lanes.add(c.status);
  const projects = new Set((sources.projects ?? []).map((p) => p.name));
  const releases = new Set(milestonesOf(cards));
  const sprints = new Set(sprintsOf(cards));
  const tags = new Map(tagsOf(cards).map((t) => [t.toLowerCase(), t]));
  const keep = (v: string | undefined, ok: (v: string) => boolean) =>
    v !== undefined && v !== ALL_VALUE && ok(v) ? v : ALL_VALUE;
  return {
    type: keep(values.type, (v) => types.has(v)),
    link: keep(values.link, (v) => LINK_CHOICES.includes(v)),
    project: keep(values.project, (v) => projects.has(v)),
    lane: keep(values.lane, (v) => lanes.has(v) && laneFor(v, sources.tracker) === v),
    release: keep(values.release, (v) => releases.has(v)),
    sprint: keep(values.sprint, (v) => sprints.has(v)),
    tag:
      keep(values.tag, (v) => tags.has(v.toLowerCase())) === ALL_VALUE
        ? ALL_VALUE
        : tags.get(values.tag!.toLowerCase())!,
  };
}

/** The four values the store would hold, read from the address's choices. */
export function cardFiltersOf(
  values: Readonly<Record<string, string>>,
): Pick<FiltersState, "typeFilter" | "linkFilter" | "stateFilter" | "activeRepo"> {
  return {
    typeFilter: values.type,
    linkFilter: values.link,
    stateFilter: values.lane,
    activeRepo: values.project === ALL_PROJECTS ? null : values.project,
  };
}

type Stored = Pick<FiltersState, "typeFilter" | "linkFilter" | "stateFilter" | "activeRepo">;
interface StoredSetters {
  setTypeFilter: (v: string) => void;
  setLinkFilter: (v: string) => void;
  setStateFilter: (v: string) => void;
  setActiveRepo: (v: string | null) => void;
}

/** The shell's card filters: the address's once /env has answered, read through
 *  `cardChoicesOf`, else the store's. The setters write wherever the values are read from,
 *  and keep their identity while the address changes, so the shell's value -- and every
 *  card that reads it -- is not rebuilt on each keystroke of a search held in the address. */
export function useCardFilters(
  env: { tracker?: string } | undefined,
  stored: Stored,
  setStored: StoredSetters,
  sources: CardFilterSources = {},
): Stored & StoredSetters {
  const url = useUrlFilters(CARD_URL_AXES);
  const inAddress = cardFiltersInAddress(env);
  // The latest of what a setter needs, read when it is called.
  const latest = useRef({ inAddress, set: url.set, setStored });
  useLayoutEffect(() => {
    latest.current = { inAddress, set: url.set, setStored };
  });
  const write = useCallback((key: CardFilterKey, v: string, store: (s: StoredSetters) => void) => {
    const now = latest.current;
    if (now.inAddress) now.set(key, v);
    else store(now.setStored);
  }, []);
  const setTypeFilter = useCallback(
    (v: string) => write("type", v, (s) => s.setTypeFilter(v)),
    [write],
  );
  const setLinkFilter = useCallback(
    (v: string) => write("link", v, (s) => s.setLinkFilter(v)),
    [write],
  );
  const setStateFilter = useCallback(
    (v: string) => write("lane", v, (s) => s.setStateFilter(v)),
    [write],
  );
  const setActiveRepo = useCallback(
    (v: string | null) => write("project", v ?? ALL_PROJECTS, (s) => s.setActiveRepo(v)),
    [write],
  );
  const { cardTypes, projects, cards } = sources;
  const tracker = env?.tracker;
  const choices = useMemo(
    () => cardChoicesOf(url.values, { cardTypes, projects, cards, tracker }),
    [url.values, cardTypes, projects, cards, tracker],
  );
  const values = inAddress ? cardFiltersOf(choices) : stored;
  return { ...values, setTypeFilter, setLinkFilter, setStateFilter, setActiveRepo };
}

/** The Board's release, sprint and tag, as the Board filters by them. */
export interface BoardPlanFilters {
  release: string;
  sprint: string;
  tag: string;
}

const NO_PLAN: BoardPlanFilters = { release: ALL_VALUE, sprint: ALL_VALUE, tag: ALL_VALUE };

/** The Board's three axes of its own: the address's, read through `cardChoicesOf` against
 *  the cards, once /env has answered -- the rule the shell's four follow -- and All until
 *  then. Only the Board reads them, so they are not in the shell's filter tuple; the bar
 *  writes them (CardFilterBar.tsx). */
export function useBoardPlanFilters(
  env: { tracker?: string } | undefined,
  cards: CardFilterSources["cards"],
): BoardPlanFilters {
  const url = useUrlFilters(CARD_URL_AXES);
  const inAddress = cardFiltersInAddress(env);
  return useMemo(() => {
    if (!inAddress) return NO_PLAN;
    const c = cardChoicesOf(url.values, { cards });
    return { release: c.release, sprint: c.sprint, tag: c.tag };
  }, [inAddress, url.values, cards]);
}
