// The Focus tab's search-and-filters bar on an Azure DevOps Space: the shared frame
// (shared/FilterBar.tsx), above the tab strip, as a GitHub Space's page has it. The
// search is the shell's filter text, as the drawer's was; the filters are AXES
// (focusFilterAxes.ts). Type, Tracker link, Project and Card lane are the shell's filters,
// which every Focus panel reads as props; Work state and PR role are Focus's own, in the
// address (focusChoices.ts), never written while they are the default.
import { useMemo } from "react";
import { useSearchParams } from "react-router";
import { FilterBar } from "../../shared/FilterBar";
import { useUrlFilters } from "../../shared/useUrlFilters";
import { useGetEnvQuery } from "../../shell/api";
import { useGetPrsQuery, useGetStatusQuery, useGetWorkItemsQuery } from "./api.ado";
import type { FilterRowsProps } from "./FilterDrawer";
import { FOCUS_URL_AXES } from "./focusChoices";
import { ALL_PROJECTS, FOCUS_AXIS, focusFilterAxes } from "./focusFilterAxes";
import { homeTabPlan } from "./homeTabs";
import { ALL_VALUE } from "./axisOptions";

/** The search box's words on the Focus tab: what it matches, as the drawer said it. */
export const FOCUS_SEARCH_HINT = "Card id, title or file";

interface FocusFilterBarProps extends FilterRowsProps {
  /** The shell's filter text, which every Focus panel searches. */
  value: string;
  onChange: (value: string) => void;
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
  const url = useUrlFilters(FOCUS_URL_AXES);
  // Whether the address holds a Focus choice: Clear all writes it only then, so a Clear
  // all that changes nothing in it pushes no history entry.
  const [params] = useSearchParams();
  const addressHolds = FOCUS_URL_AXES.some((a) => params.has(a.key));

  const linkFilter = props.linkFilter ?? ALL_VALUE;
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
        typeFilter: props.typeFilter,
        linkFilter,
        laneFilter: props.stateFilter,
        workState: url.values[FOCUS_AXIS.workState],
        laneLabel: stateLabel ?? ((s: string) => s),
      }),
    [
      status,
      env,
      work,
      prs,
      hasWork,
      hasPrs,
      props.typeFilter,
      linkFilter,
      props.stateFilter,
      url.values,
      stateLabel,
    ],
  );
  const values: Record<string, string> = {
    [FOCUS_AXIS.type]: props.typeFilter,
    [FOCUS_AXIS.link]: linkFilter,
    [FOCUS_AXIS.project]: props.activeRepo ?? ALL_PROJECTS,
    [FOCUS_AXIS.lane]: props.stateFilter,
    ...url.values,
  };

  const set = (key: string, v: string) => {
    if (key === FOCUS_AXIS.type) props.onTypeChange(v);
    else if (key === FOCUS_AXIS.link) props.onLinkChange?.(v);
    else if (key === FOCUS_AXIS.project) props.onRepoChange(v === ALL_PROJECTS ? null : v);
    else if (key === FOCUS_AXIS.lane) props.onStateChange(v);
    else url.set(key, v);
  };

  return (
    <FilterBar
      search={{ value: props.value, onChange: props.onChange, placeholder: FOCUS_SEARCH_HINT }}
      axes={axes}
      values={values}
      onAxisChange={set}
      onClearAll={() => {
        props.onTypeChange(ALL_VALUE);
        props.onLinkChange?.(ALL_VALUE);
        props.onRepoChange(null);
        props.onStateChange(ALL_VALUE);
        props.onChange("");
        if (addressHolds) url.clear();
      }}
    />
  );
}
