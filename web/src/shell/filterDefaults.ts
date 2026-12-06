// The filter drawer's six values. They were useState calls in App.tsx, so
// nothing cleared them when the Space changed and a repo chosen in one Space
// silently narrowed the next. They live in the store now, and the slice resets
// itself when the Space switch succeeds -- no component has to remember to.
export interface FiltersState {
  filterValue: string;
  activeRepo: string | null;
  stateFilter: string;
  typeFilter: string;
  linkFilter: string;
  activeSkillTag: string | null;
}

export const initialFilters: FiltersState = {
  filterValue: "",
  activeRepo: null,
  stateFilter: "All",
  typeFilter: "All",
  linkFilter: "All",
  activeSkillTag: null,
};
