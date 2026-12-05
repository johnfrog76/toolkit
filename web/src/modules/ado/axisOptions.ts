// The Focus panels' dropdowns name their axis in the option that filters
// nothing: "All states", "All roles" -- never a bare "All", which says neither
// what the dropdown filters nor that it filters at all. Only the words change:
// the value stays "All", which every filter rule reads.
import type { SelectOption } from "../../shell/kinds/ListPanel";

/** The value a panel dropdown holds while it filters nothing. */
export const ALL_VALUE = "All";

/** Active Cards' and My Work's state dropdowns. */
export const ALL_STATES = "All states";

/** My Pull Requests' role dropdown. */
export const ALL_ROLES = "All roles";

/** A dropdown's options: each value as itself, the "All" one named for its axis. */
export function axisOptions(values: string[], all: string): SelectOption[] {
  return values.map((v) => ({ value: v, label: v === ALL_VALUE ? all : v }));
}
