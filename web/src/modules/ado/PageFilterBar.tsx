// The GitHub Space's search-and-filters bar: the shared frame (shared/FilterBar.tsx),
// above the page's tab strip, on every tab. The bar belongs to the PAGE, so it is the
// same element in the same place whichever tab is open; what it holds is the tab's:
//
//   Issues           the whole design -- its filters as axes, the active chips with
//                    Clear all, and every choice in the address (useIssueChoices).
//   Board, Design,   the rows their filters always had, unchanged, in the panel's one
//   Docs             slot; their search and their count work as they did.
//   Stats            nothing to filter: the button stays, disabled but focusable.
//
// An Azure DevOps Space's tabs have the same bar over their own axes (FocusFilterBar,
// CardFilterBar).
import { FilterBar } from "../../shared/FilterBar";
import { useSearchInput } from "../../shared/useUrlFilters";
import { initialFilters } from "../../shell/filterDefaults";
import { useGetWorkItemsQuery } from "./api.ado";
import { activeFilterCount } from "./filterCount";
import { FilterRows, useSlotCount, useTabSearch } from "./FilterRows";
import type { FilterRowsProps } from "./FilterRows";
import { issueFilterAxes } from "./issueFilterAxes";
import { effectiveIssueChoice, useIssueChoices } from "./useIssueChoices";
import type { IssueFilterChoice } from "./issueAxes";

/** The search box's words on the Issues tab. */
export const ISSUE_SEARCH_HINT = "Issue number, title or label";

interface PageFilterBarProps extends FilterRowsProps {
  /** The shell's filter text, which the Board searches. */
  value: string;
  onChange: (value: string) => void;
}

export function PageFilterBar(props: PageFilterBarProps) {
  const sections = props.sections ?? [];
  return sections.includes("issues") ? (
    <IssuesBar sections={sections} />
  ) : (
    <DrawerBar {...props} sections={sections} />
  );
}

/** Board, Design, Docs and Stats: the search as it was, and the tab's rows in the slot. */
function DrawerBar({ value, onChange, ...rows }: PageFilterBarProps) {
  const sections = rows.sections ?? [];
  const text = useTabSearch(sections, value, onChange);
  const count = useSlotCount(rows, sections, text.value, true);
  return (
    <FilterBar
      // A tab whose sections hold no search (Stats) keeps the box, disabled: the shell's
      // filter text it would otherwise write narrows the Board, not this tab.
      search={{
        value: text.value,
        onChange: text.set,
        placeholder: text.hint,
        disabled: !sections.includes("search"),
      }}
      activeCount={count}
    >
      {sections.length > 0 ? <FilterRows {...rows} sections={sections} /> : null}
    </FilterBar>
  );
}

/** Issues: the axes as data, the chips and every choice in the address. */
function IssuesBar({ sections }: { sections: NonNullable<FilterRowsProps["sections"]> }) {
  const c = useIssueChoices();
  // The same cache entry the list reads -- no second fetch.
  const { data } = useGetWorkItemsQuery(c.queryArg);
  const items = data?.items ?? [];
  const { choice, workers, milestones } = effectiveIssueChoice(c.stored, items);
  const axes = issueFilterAxes(items, workers, milestones);

  // The box is local state; each keystroke replaces the address's `q`, so typing a
  // word is one history entry, not one per letter (useSearchInput).
  const [input, setInput] = useSearchInput(c.text, c.setText);

  return (
    <FilterBar
      search={{
        value: input,
        onChange: setInput,
        placeholder: ISSUE_SEARCH_HINT,
      }}
      axes={axes}
      values={choice}
      // The address is the one source: a state or assignee change while the list is
      // fetching only changes the query's argument, and the agent's newest answer wins.
      onAxisChange={(key, v) => c.set(key as keyof IssueFilterChoice, v)}
      onClearAll={c.clear}
      // The one count rule (filterCount.ts). The search is on the toolbar, showing its own
      // words, so it is not counted: n is the choices off their default.
      activeCount={activeFilterCount({
        sections,
        text: input,
        typeFilter: initialFilters.typeFilter,
        linkFilter: initialFilters.linkFilter,
        stateFilter: initialFilters.stateFilter,
        activeRepo: initialFilters.activeRepo,
        issues: choice,
        searchOnToolbar: true,
      })}
    />
  );
}
