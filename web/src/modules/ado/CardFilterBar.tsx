// The search-and-filters bar on every tab of an Azure DevOps Space but Focus -- the
// Board, Sprint, Actions -- on a local Space's Board, and on a GitHub Space's Board: the
// shared frame (shared/FilterBar.tsx), above the tab strip, in the place Focus's bar has.
// What it holds is the tab's sections (drawerSections in homeTabs.ts):
//
//   search   the shell's filter text, the words the Board searches.
//   cards    ToolKit's card filters as AXES -- Type, Tracker link (a mixed Space only)
//            and Card lane -- counted from the cards, as Focus counts them; and the
//            Board's own Release, Sprint and Tag, each where a card carries one.
//   ado      the Space's projects, the Project axis (never on a GitHub Space).
//
// The choices are the address's (shell/cardFilters.ts), never written at their default,
// so a view survives a reload; the Board reads the same address through the shell. A
// tab with no sections keeps the bar, its search and its Filters button disabled.
import { useMemo } from "react";
import { useSearchParams } from "react-router";
import { FilterBar } from "../../shared/FilterBar";
import { useUrlFilters } from "../../shared/useUrlFilters";
import { useGetEnvQuery } from "../../shell/api";
import { CARD_URL_AXES, cardChoicesOf, cardFilterProjects } from "../../shell/cardFilters";
import { useGetStatusQuery } from "./api.ado";
import { CARD_SEARCH_HINT } from "./axisOptions";
import { FOCUS_AXIS, boardPlanAxes, focusFilterAxes } from "./focusFilterAxes";
import { filterLanesFor } from "./legalMoves";
import type { FocusFilterBarProps } from "./FocusFilterBar";
import type { DrawerSection } from "./homeTabs";

interface CardFilterBarProps extends FocusFilterBarProps {
  /** Which of the filters reach a card on this tab (`drawerSections`). */
  sections: DrawerSection[];
}

export function CardFilterBar({ sections, value, onChange, stateLabel }: CardFilterBarProps) {
  const { data: env } = useGetEnvQuery();
  // The cache entry the Board reads -- no second fetch.
  const { data: status } = useGetStatusQuery();
  const url = useUrlFilters(CARD_URL_AXES);
  // Clear all writes the address only while it holds a choice, so a Clear all that
  // changes nothing in it pushes no history entry.
  const [params] = useSearchParams();
  const addressHolds = CARD_URL_AXES.some((a) => params.has(a.key));
  // A value the Space cannot name reads as All here as it does on the cards
  // (shell/cardFilters.ts), so the chips are what is in force.
  const v = useMemo(
    () =>
      cardChoicesOf(url.values, {
        cardTypes: env?.cardTypes,
        projects: cardFilterProjects(env),
        cards: status?.prompts,
        tracker: env?.tracker,
      }),
    [url.values, env, status],
  );
  const cards = sections.includes("cards");
  const ado = sections.includes("ado");

  // The tabs whose sections hold the cards and that come to this bar are the Boards
  // (Focus has its own bar), so the Board's release, sprint and tag are offered with them.
  const axes = useMemo(
    () =>
      cards
        ? [
            ...focusFilterAxes({
              cards: status?.prompts ?? [],
              cardTypes: env?.cardTypes ?? [],
              projects: ado ? cardFilterProjects(env) : [],
              workItems: [],
              prs: [],
              hasWork: false,
              hasPrs: false,
              typeFilter: v[FOCUS_AXIS.type],
              linkFilter: v[FOCUS_AXIS.link],
              laneFilter: v[FOCUS_AXIS.lane],
              // The lanes the Board draws for this tracker (the bar is drawn once /env answers).
              lanes: env ? filterLanesFor(env.tracker) : [],
              workState: "",
              laneLabel: stateLabel ?? ((s: string) => s),
              tracker: env?.tracker,
              countTypes: true,
            }),
            ...boardPlanAxes(status?.prompts ?? []),
          ]
        : [],
    [cards, ado, status, env, v, stateLabel],
  );

  return (
    <FilterBar
      // A tab whose sections hold no search (Sprint, Actions) keeps the box, disabled.
      search={{
        value,
        onChange,
        placeholder: CARD_SEARCH_HINT,
        disabled: !sections.includes("search"),
      }}
      axes={axes}
      values={v}
      onAxisChange={url.set}
      onClearAll={() => {
        onChange("");
        if (addressHolds) url.clear();
      }}
    />
  );
}
