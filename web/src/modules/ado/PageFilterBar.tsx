// The GitHub Space's search-and-filters bar: the shared frame (shared/FilterBar.tsx),
// above the page's tab strip, on every tab. The bar belongs to the PAGE, so it is the
// same element in the same place whichever tab is open; what it holds is the tab's:
//
//   Issues           the whole design -- its filters as axes, the active chips with
//                    Clear all, and every choice in the address (useIssueChoices).
//   Board            the card filters as axes -- Type, Tracker link (a mixed Space only)
//                    and Card lane -- in the address, the bar an Azure DevOps Space's
//                    Board has (CardFilterBar).
//   Design, Docs     each its own search and its one axis -- Design's Kind, Docs'
//                    Folder -- a labelled row of the panel's grid (docFilterAxes.ts).
//   Stats            nothing to filter: the button stays, disabled but focusable.
//
// An Azure DevOps Space's tabs have the same bar over their own axes (FocusFilterBar,
// CardFilterBar).
import { FilterBar } from "../../shared/FilterBar";
import { useSearchInput } from "../../shared/useUrlFilters";
import { initialFilters } from "../../shell/filterDefaults";
import { useGetWorkItemsQuery } from "./api.ado";
import { CARD_SEARCH_HINT } from "./axisOptions";
import { CardFilterBar } from "./CardFilterBar";
import { useDesignKindAxis, useDocsFolderAxis } from "./docFilterAxes";
import { useDesignFilters, useDocsFilters } from "./docFilters";
import { activeFilterCount } from "./filterCount";
import type { FocusFilterBarProps } from "./FocusFilterBar";
import type { DrawerSection } from "./homeTabs";
import { issueFilterAxes } from "./issueFilterAxes";
import { useSeverityNames } from "./severityNames";
import { effectiveIssueChoice, useIssueChoices } from "./useIssueChoices";
import type { IssueFilterChoice } from "./issueAxes";

/** The search box's words on the Issues tab. */
export const ISSUE_SEARCH_HINT = "Issue number, title or label";

interface PageFilterBarProps extends FocusFilterBarProps {
  /** Which filters reach this tab (`drawerSections` in homeTabs.ts). */
  sections?: DrawerSection[];
}

export function PageFilterBar(props: PageFilterBarProps) {
  const sections = props.sections ?? [];
  if (sections.includes("issues")) return <IssuesBar sections={sections} />;
  if (sections.includes("cards")) return <CardFilterBar {...props} sections={sections} />;
  return <SlotBar {...props} sections={sections} />;
}

/** The choices besides the issues' and the cards', all at their default: the one count
 *  rule (filterCount.ts) counts only the rows a tab draws. */
const NO_CARD_CHOICE = {
  typeFilter: initialFilters.typeFilter,
  linkFilter: initialFilters.linkFilter,
  stateFilter: initialFilters.stateFilter,
  activeRepo: initialFilters.activeRepo,
};

/** Design, Docs and Stats: the tab's own search, and its one axis in the panel's grid. Design and
 *  Docs each keep their own text: it is theirs alone, so words typed on another tab never
 *  hide a design note behind a closed panel. Stats has nothing to search, so its box is
 *  disabled and shows none of the shell's words. */
function SlotBar({
  value,
  onChange,
  sections,
}: PageFilterBarProps & { sections: DrawerSection[] }) {
  const design = useDesignFilters();
  const docs = useDocsFilters();
  const text = sections.includes("kind")
    ? { value: design.text, set: design.setText, hint: "Title" }
    : sections.includes("folder")
      ? { value: docs.text, set: docs.setText, hint: "Title or path" }
      : { value, set: onChange, hint: CARD_SEARCH_HINT };
  // The search is on the toolbar, showing its own words, so it is not counted.
  const count = activeFilterCount({
    sections,
    text: text.value,
    ...NO_CARD_CHOICE,
    designKind: design.kind,
    docsFolder: docs.folder,
    searchOnToolbar: true,
  });
  // Each hook fetches only on the tab that draws its axis.
  const kindAxis = useDesignKindAxis(sections.includes("kind"));
  const folderAxis = useDocsFolderAxis(sections.includes("folder"));
  const one = sections.includes("kind")
    ? kindAxis
    : sections.includes("folder")
      ? folderAxis
      : null;
  return (
    <FilterBar
      search={{
        value: text.value,
        onChange: text.set,
        placeholder: text.hint,
        disabled: !sections.includes("search"),
      }}
      axes={one ? [one.axis] : []}
      values={one ? { [one.axis.key]: one.value } : {}}
      onAxisChange={(_key, v) => one?.choose(v)}
      // No chips on the toolbar for these yet: the axis is in the panel alone.
      chips={false}
      activeCount={count}
    />
  );
}

/** Issues: the axes as data, the chips and every choice in the address. */
function IssuesBar({ sections }: { sections: DrawerSection[] }) {
  const c = useIssueChoices();
  // The same cache entry the list reads -- no second fetch.
  const { data } = useGetWorkItemsQuery(c.queryArg);
  const items = data?.items ?? [];
  const severities = useSeverityNames();
  const { choice, workers, milestones } = effectiveIssueChoice(c.stored, items, severities);
  const axes = issueFilterAxes(items, workers, milestones, severities);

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
      onAxisChange={(key, v, o) => c.set(key as keyof IssueFilterChoice, v, o)}
      onClearAll={c.clear}
      // The one count rule (filterCount.ts). The search is on the toolbar, showing its own
      // words, so it is not counted: n is the choices off their default.
      activeCount={activeFilterCount({
        sections,
        text: input,
        ...NO_CARD_CHOICE,
        issues: choice,
        searchOnToolbar: true,
      })}
    />
  );
}
