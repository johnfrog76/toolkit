import { Badge } from "@fluentui/react-components";

/** The one neutral look a count pill has: Fluent's grey `informative` fill. A count is
 *  information, so it never wears the error colour; failure keeps that for itself. */
export const COUNT_CHIP_LOOK = { color: "informative", appearance: "filled" } as const;

/**
 * The header's count chip: the grey pill a panel wears at the right of its
 * title (the Log's `315`, Test Health's `39`, Modules' `3 of 6 on`). One
 * component, so ListPanel and a panel still on PanelFrame draw the same pill
 * rather than two.
 */
export function CountChip({ count, label }: { count: number | string; label?: string }) {
  return (
    <Badge {...COUNT_CHIP_LOOK} size="large" aria-label={label} data-panel-count>
      {count}
    </Badge>
  );
}

/** An open-comment count, "2 open": the same grey pill, at the row's size. Open comments
 *  are ordinary work, so the count carries no colour at any value: "0 open" is the same
 *  pill, not a success, as "3 open" is not a failure. */
export function OpenCountBadge({ count }: { count: number }) {
  return (
    <Badge {...COUNT_CHIP_LOOK} size="medium">
      {count} open
    </Badge>
  );
}
