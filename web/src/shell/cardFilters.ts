// ToolKit's card filters -- type, tracker link, card lane and project -- held in the
// ADDRESS on a Space that is not GitHub's: `?type=Bug&lane=Active`. Every Azure DevOps
// tab (and a local Space's Board) filters through the shared search-and-filters bar, and
// the bar's choices live in the address, so a view survives a reload and travels with a
// link. A default is never written. Only the search words stay in the store
// (filtersSlice.ts), as they do on every Space.
//
// A GitHub Space still holds these four in the store: its Board's card filters sit in
// the bar's slot, and moving them is not this rule's business.
import { useCallback } from "react";
import { useUrlFilters } from "../shared/useUrlFilters";
import type { UrlAxis } from "../shared/useUrlFilters";
import { ALL_VALUE } from "../modules/ado/axisOptions";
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

/** The shell's card filters: the address's on a Space that is not GitHub's, else the
 *  store's. The setters write wherever the values are read from. */
export function useCardFilters(
  env: { tracker?: string } | undefined,
  stored: Stored,
  setStored: StoredSetters,
): Stored & StoredSetters {
  const url = useUrlFilters(CARD_URL_AXES);
  const inAddress = cardFiltersInAddress(env);
  const set = url.set;
  const { setTypeFilter: storeType, setLinkFilter: storeLink } = setStored;
  const { setStateFilter: storeLane, setActiveRepo: storeRepo } = setStored;
  const setTypeFilter = useCallback(
    (v: string) => (inAddress ? set("type", v) : storeType(v)),
    [inAddress, set, storeType],
  );
  const setLinkFilter = useCallback(
    (v: string) => (inAddress ? set("link", v) : storeLink(v)),
    [inAddress, set, storeLink],
  );
  const setStateFilter = useCallback(
    (v: string) => (inAddress ? set("lane", v) : storeLane(v)),
    [inAddress, set, storeLane],
  );
  const setActiveRepo = useCallback(
    (v: string | null) => (inAddress ? set("project", v ?? ALL_PROJECTS) : storeRepo(v)),
    [inAddress, set, storeRepo],
  );
  const values = inAddress ? cardFiltersOf(url.values) : stored;
  return { ...values, setTypeFilter, setLinkFilter, setStateFilter, setActiveRepo };
}
