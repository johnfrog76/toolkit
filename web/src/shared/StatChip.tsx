import { forwardRef } from "react";
import type { HTMLAttributes } from "react";
import { Badge, makeStyles } from "@fluentui/react-components";
import { tokens } from "@fluentui/react-components";

// A verdict as a chip: "Passed 100%", or, where something failed,
// "Web UI · 2 failures" in the failure colour. The sibling of StatTile for a
// row of verdicts a person reads at a glance rather than a count they scan.
//
//   <StatChips>
//     <StatChip label="Passed" value="100%" tone="pass" />
//     <StatChip label="Web UI" failures={2} />
//   </StatChips>
//
// The visible text is the accessible name (the chip is text, nothing hidden),
// so a screen reader hears what a sighted reader sees.

const useStyles = makeStyles({
  row: {
    display: "flex",
    flexWrap: "wrap",
    justifyContent: "center",
    columnGap: tokens.spacingHorizontalS,
    rowGap: tokens.spacingVerticalXS,
    marginTop: tokens.spacingVerticalS,
    marginBottom: tokens.spacingVerticalS,
    flexShrink: 0,
  },
});

export interface StatChipsProps {
  children: React.ReactNode;
  className?: string;
}

/** The row a panel's chips sit in: wraps and centres. */
export function StatChips({ children, className }: StatChipsProps) {
  const styles = useStyles();
  return (
    <div className={[styles.row, className].filter(Boolean).join(" ")} data-stat-chips="">
      {children}
    </div>
  );
}

export interface StatChipProps extends Omit<HTMLAttributes<HTMLDivElement>, "color"> {
  /** What it is a verdict on: "Passed", "Agent". */
  label: string;
  /** The figure, already formatted: "100%", "12 days". */
  value?: string;
  /** How many failed. Above zero the chip is red and says the count instead of the value. */
  failures?: number;
  /** The colour of a chip with no failures: green for a pass, orange for a skip, neutral left out. */
  tone?: "pass" | "warn";
}

/** The chip's visible text, which is also its accessible name. */
function statChipText({ label, value, failures }: StatChipProps): string {
  if (failures && failures > 0)
    return `${label} · ${failures} ${failures === 1 ? "failure" : "failures"}`;
  return value ? `${label} ${value}` : label;
}

/** One verdict chip. */
export const StatChip = forwardRef<HTMLDivElement, StatChipProps>(function StatChip(
  { label, value, failures, tone, ...rest },
  ref,
) {
  const failed = !!failures && failures > 0;
  return (
    <Badge
      ref={ref}
      size="large"
      appearance="tint"
      color={
        failed
          ? "danger"
          : tone === "pass"
            ? "success"
            : tone === "warn"
              ? "warning"
              : "informative"
      }
      data-stat-chip=""
      data-failed={failed ? "" : undefined}
      data-tone={failed ? "danger" : (tone ?? "neutral")}
      {...rest}
    >
      {statChipText({ label, value, failures })}
    </Badge>
  );
});
