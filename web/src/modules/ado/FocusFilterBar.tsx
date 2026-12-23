// The Focus tab's search-and-filters bar on an Azure DevOps Space: the shared frame
// (shared/FilterBar.tsx), above the tab strip, as every tab of the page has it. The
// search is the shell's filter text; the filters are AXES (focusFilterAxes.ts), every
// one in the address, never written while it is the default. Type, Tracker link, Project
// and Card lane are the shell's card filters (shell/cardFilters.ts), which every Focus
// panel reads as props and the Board reads too; Work state and PR role are Focus's own
// (focusChoices.ts).
import { useMemo } from "react";
import { useSearchParams } from "react-router";
import { FilterBar } from "../../shared/FilterBar";
import { useUrlFilters } from "../../shared/useUrlFilters";
import { useGetEnvQuery } from "../../shell/api";
import { cardChoicesOf } from "../../shell/cardFilters";
import { useGetPrsQuery, useGetStatusQuery, useGetWorkItemsQuery } from "./api.ado";
import { CARD_SEARCH_HINT } from "./axisOptions";
import { FOCUS_BAR_URL_AXES } from "./focusChoices";
import { FOCUS_AXIS, focusFilterAxes } from "./focusFilterAxes";
import { filterLanesFor } from "./legalMoves";
import { homeTabPlan } from "./homeTabs";

export interface FocusFilterBarProps {
  /** The shell's filter text, which every Focus panel searches. */
  value: string;
  onChange: (value: string) => void;
  /** What a lane is CALLED here -- the org's lane name; the value stays the contract's word. */
  stateLabel?: (state: string) => string;
}

export function FocusFilterBar(props: FocusFilterBarProps) {
  const { data: env } = useGetEnvQuery();
  const plan = homeTabPlan(env);
  const hasWork = plan.cards.includes("work");
  const hasPrs = plan.cards.includes("prs");
  // The cache entries the panels read -- no second fetch, and none for a panel that is
  // not on the tab.
  const { data: status } = useGetStatusQuery();
  const { data: work } = useGetWorkItemsQuery(undefined, { skip: !hasWork });
  const { data: prs } = useGetPrsQuery(undefined, { skip: !hasPrs });
  const url = useUrlFilters(FOCUS_BAR_URL_AXES);
  // Whether the address holds a Focus choice: Clear all writes it only then, so a Clear
  // all that changes nothing in it pushes no history entry.
  const [params] = useSearchParams();
  const addressHolds = FOCUS_BAR_URL_AXES.some((a) => params.has(a.key));
  // The card filters as the cards read them: a value the Space cannot name is All
  // (shell/cardFilters.ts). Focus's own two are as the address holds them.
  const v = useMemo<Record<string, string>>(
    () => ({
      ...url.values,
      ...cardChoicesOf(url.values, {
        cardTypes: env?.cardTypes,
        projects: env?.config?.projects,
        cards: status?.prompts,
        tracker: env?.tracker,
      }),
    }),
    [url.values, env, status],
  );
  const stateLabel = props.stateLabel;
  const axes = useMemo(
    () =>
      focusFilterAxes({
        cards: status?.prompts ?? [],
        cardTypes: env?.cardTypes ?? [],
        projects: env?.config?.projects ?? [],
        workItems: work?.items ?? [],
        prs: prs?.prs ?? [],
        hasWork,
        hasPrs,
        typeFilter: v[FOCUS_AXIS.type],
        linkFilter: v[FOCUS_AXIS.link],
        laneFilter: v[FOCUS_AXIS.lane],
        // The lanes the Board draws for this tracker (the bar is drawn once /env answers).
        lanes: env ? filterLanesFor(env.tracker) : [],
        workState: v[FOCUS_AXIS.workState],
        laneLabel: stateLabel ?? ((s: string) => s),
        tracker: env?.tracker,
        countTypes: false,
      }),
    [status, env, work, prs, hasWork, hasPrs, v, stateLabel],
  );

  return (
    <FilterBar
      search={{ value: props.value, onChange: props.onChange, placeholder: CARD_SEARCH_HINT }}
      axes={axes}
      values={v}
      onAxisChange={url.set}
      onClearAll={() => {
        props.onChange("");
        if (addressHolds) url.clear();
      }}
    />
  );
}
