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

/** An open-comment count, "2 open": the same grey pill, at the row's size. Zero open
 *  is done, so "0 open" wears the success fill, on a panel row and a page header alike. */
export function OpenCountBadge({ count }: { count: number }) {
  const look =
    count === 0 ? ({ color: "success", appearance: "filled" } as const) : COUNT_CHIP_LOOK;
  return (
    <Badge {...look} size="medium">
      {count} open
    </Badge>
  );
}
