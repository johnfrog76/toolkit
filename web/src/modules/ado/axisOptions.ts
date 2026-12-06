// Focus's filters name their axis in the choice that filters nothing: "All states",
// "All roles" -- never a bare "All", which says neither what the axis filters nor that it
// filters at all. Only the words change: the value stays "All", which every filter rule
// reads. The choices are the page's bar's (focusFilterAxes.ts).

/** The value an axis holds while it filters nothing. */
export const ALL_VALUE = "All";

/** My Work's Work state, at all states. */
export const ALL_STATES = "All states";

/** My Pull Requests' PR role, at all roles. */
export const ALL_ROLES = "All roles";
