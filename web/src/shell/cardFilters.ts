// ToolKit's card filters -- type, tracker link, card lane and project -- held in the
// ADDRESS on a Space that is not GitHub's: `?type=Bug&lane=Active`. Every Azure DevOps
// tab (and a local Space's Board) filters through the shared search-and-filters bar, and
// the bar's choices live in the address, so a view survives a reload and travels with a
// link. A default is never written. Only the search words stay in the store
// (filtersSlice.ts), as they do on every Space.
//
// A GitHub Space still holds these four in the store: its Board's card filters sit in
// the bar's slot, and moving them is not this rule's business.
import { useCallback, useLayoutEffect, useMemo, useRef } from "react";
import { useUrlFilters } from "../shared/useUrlFilters";
import type { UrlAxis } from "../shared/useUrlFilters";
import { ALL_VALUE } from "../modules/ado/axisOptions";
import { UNTYPED } from "../modules/ado/promptFilters";
import { STATUS } from "./consts";
import { initialFilters } from "./filterDefaults";
import type { FiltersState } from "./filterDefaults";

/** The value the project axis holds in the address for "no project chosen" (the
 *  store's null): the axis's own All, as on the bar (focusFilterAxes.ts). */
const ALL_PROJECTS = ALL_VALUE;

/** The tracker-link choices besides All (promptFilters.ts's LinkFilter). */
const LINK_CHOICES = ["Linked", "Custom"];

/** The card filters' query parameters, in the bar's panel order. Their names never meet
 *  the Issues' or Focus's own (focusChoices.test.ts holds that). */
export const CARD_URL_AXES = [
  { key: "type", default: initialFilters.typeFilter },
  {
    key: "link",
    default: initialFilters.linkFilter,
    valid: (v: string) => LINK_CHOICES.includes(v),
  },
  { key: "project", default: ALL_PROJECTS },
  { key: "lane", default: initialFilters.stateFilter },
] as const satisfies readonly UrlAxis[];

export type CardFilterKey = (typeof CARD_URL_AXES)[number]["key"];

/** Whether this Space's card filters are the address's: every Space but a GitHub one,
 *  once /env has answered. */
export function cardFiltersInAddress(env: { tracker?: string } | undefined): boolean {
  return !!env && env.tracker !== "github";
}

/** What a Space's card filters can name: the lists the bar's axes are drawn from. The
 *  cards are the status read's; the types and projects are /env's. */
export interface CardFilterSources {
  cardTypes?: readonly string[];
  projects?: readonly { name: string }[];
  cards?: readonly { status: string; type: string | null }[];
}

/** The card filters' values with every one the Space cannot name read as All, so an
 *  address that names nothing -- `?lane=Bogus`, a project the Space does not declare --
 *  hides no card. A type is a configured one, one a card names, or Untyped; a lane is a
 *  card state from the shared vocabulary or one a card is in; a project is one the Space
 *  declares, and on a Space that declares none, any project reads as All. The link's own
 *  rule is CARD_URL_AXES's. The address itself is not rewritten. */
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
  const keep = (v: string | undefined, ok: (v: string) => boolean) =>
    v !== undefined && v !== ALL_VALUE && ok(v) ? v : ALL_VALUE;
  return {
    type: keep(values.type, (v) => types.has(v)),
    link: keep(values.link, (v) => LINK_CHOICES.includes(v)),
    project: keep(values.project, (v) => projects.has(v)),
    lane: keep(values.lane, (v) => lanes.has(v)),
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

/** The shell's card filters: the address's on a Space that is not GitHub's, read through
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
  const choices = useMemo(
    () => cardChoicesOf(url.values, { cardTypes, projects, cards }),
    [url.values, cardTypes, projects, cards],
  );
  const values = inAddress ? cardFiltersOf(choices) : stored;
  return { ...values, setTypeFilter, setLinkFilter, setStateFilter, setActiveRepo };
}
