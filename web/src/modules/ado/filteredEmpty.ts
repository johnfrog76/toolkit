// What a Focus panel says when its filters hide every row: one sentence, built here for
// all four panels (Active Cards, My Work, My Pull Requests, PR Comments), so the words
// cannot drift between them. It names the search, then every filter that hides a row,
// each by its axis label and value as the bar draws them (FOCUS_AXIS_LABEL), so the
// reader can tell what to clear.

/** A filter a panel applies: how the bar names it, and the rows it keeps. */
export interface FilterInForce<T> {
  /** The axis's label, as the bar draws it: Type, Project, Work state... */
  label: string;
  /** The value's label, as the bar draws it: Bug, Resolved, Needs you... */
  value: string;
  /** Whether this filter, on its own, keeps the row. */
  keeps: (row: T) => boolean;
}

/** The filters in force, from a list where a filter that is off is written as a falsy
 *  value: `inForce(type !== "All" && {...}, repo && {...})`. */
export function inForce<T>(
  ...filters: (FilterInForce<T> | false | null | undefined | "")[]
): FilterInForce<T>[] {
  return filters.filter((f): f is FilterInForce<T> => !!f);
}

/** A filter, named. */
export type NamedFilter = Pick<FilterInForce<unknown>, "label" | "value">;

/** The filters that hide a row: each that leaves out at least one row the search shows
 *  (every row, with no search). A filter that hides nothing the search would show is not
 *  named -- clearing it would bring nothing back -- so a search that matches nothing reads
 *  as the search alone. In the order given, which is the bar's. */
export function filtersHiding<T>(
  rows: readonly T[],
  matchesSearch: (row: T) => boolean,
  filters: readonly FilterInForce<T>[],
): NamedFilter[] {
  const searched = rows.filter(matchesSearch);
  return filters
    .filter((f) => searched.some((r) => !f.keeps(r)))
    .map(({ label, value }) => ({ label, value }));
}

const joinAnd = (parts: string[]) =>
  parts.length <= 1
    ? (parts[0] ?? "")
    : `${parts.slice(0, -1).join(", ")} and ${parts[parts.length - 1]}`;

/** A space that never breaks a line. */
export const NBSP = "\u00A0";

/** One filter as the title names it, `Label "value"`, its words held together: a line
 *  breaks between filters, never inside one. */
export const namedPair = (f: NamedFilter) => `${f.label} "${f.value}"`.replace(/ /g, NBSP);

/** The title: `No <noun> matching "<search>"`, then `with <Label> "<value>"` for each
 *  filter named. With neither, the one sentence for any filter. The search is the reader's
 *  own text and keeps its spaces as typed; only each named pair is held together. */
export function filteredEmptyTitle(
  noun: string,
  search: string,
  named: readonly NamedFilter[],
): string {
  const withFilters = named.length ? `with ${joinAnd(named.map(namedPair))}` : "";
  if (search) return [`No ${noun} matching "${search}"`, withFilters].filter(Boolean).join(" ");
  return withFilters ? `No ${noun} ${withFilters}` : `No ${noun} match the filters`;
}

/** The line under it: how many rows the filters hid. Plural once the title names more
 *  than one filter; a search alone, or one filter, keeps the singular it always had. */
export const filteredEmptyDetail = (hidden: number, named = 0) =>
  `${hidden} hidden by the ${named > 1 ? "filters" : "filter"}.`;

/** A panel's filtered empty state, title and detail, from its rows, its search and the
 *  filters it applies. */
export function filteredEmptyMessage<T>({
  noun,
  search,
  rows,
  matchesSearch,
  filters,
}: {
  noun: string;
  search: string;
  rows: readonly T[];
  /** The panel's own search rule; consulted only while there is a search. */
  matchesSearch: (row: T) => boolean;
  /** The filters in force, in the bar's order. */
  filters: readonly FilterInForce<T>[];
}): { title: string; detail: string } {
  const named = filtersHiding(rows, search ? matchesSearch : () => true, filters);
  return {
    title: filteredEmptyTitle(noun, search, named),
    detail: filteredEmptyDetail(rows.length, named.length),
  };
}
