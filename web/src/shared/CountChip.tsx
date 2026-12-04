import { Badge } from "@fluentui/react-components";

/**
 * The header's count chip: the grey pill a panel wears at the right of its
 * title (the Log's `315`, Test Health's `39`, Modules' `3 of 6 on`). One
 * component, so ListPanel and a panel still on PanelFrame draw the same pill
 * rather than two.
 */
export function CountChip({ count, label }: { count: number | string; label?: string }) {
  return (
    <Badge color="informative" appearance="filled" size="large" aria-label={label} data-panel-count>
      {count}
    </Badge>
  );
}
