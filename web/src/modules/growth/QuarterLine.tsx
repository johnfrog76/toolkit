import { Body1, Tooltip, makeStyles, tokens, typographyStyles } from "@fluentui/react-components";
import { Checkmark12Regular, InfoRegular } from "@fluentui/react-icons";
import { useGetGrowthQuery } from "./api.growth";
import type { PastQuarter, TrainingQuarter } from "./api.growth";

/** The divider and the space after it: how far the strip is pulled out of its clip. */
const LEAD = `calc(${tokens.spacingHorizontalXL} + 1px)`;

const useStyles = makeStyles({
  line: {
    color: tokens.colorNeutralForeground2,
    paddingBottom: tokens.spacingVerticalS,
  },
  // Clips the inline start only, so a divider at the start of a line is not drawn
  // and the focus ring of the info icon is never cut.
  clip: {
    clipPath: "inset(-100vmax -100vmax -100vmax 0)",
  },
  strip: {
    marginLeft: `calc(-1 * ${LEAD})`,
    ...typographyStyles.body1,
    display: "flex",
    flexWrap: "wrap",
    alignItems: "center",
    columnGap: tokens.spacingHorizontalXL,
    rowGap: tokens.spacingVerticalXS,
    color: tokens.colorNeutralForeground2,
    paddingBottom: tokens.spacingVerticalS,
  },
  current: {
    margin: 0,
    marginLeft: LEAD,
  },
  // The list wraps as one group, under the current quarter.
  past: {
    display: "flex",
    flexWrap: "wrap",
    alignItems: "center",
    columnGap: "14px",
    rowGap: tokens.spacingVerticalXS,
    margin: 0,
    padding: 0,
    paddingLeft: tokens.spacingHorizontalXL,
    borderLeft: `1px solid ${tokens.colorNeutralStroke2}`,
    listStyleType: "none",
  },
  quarter: {
    display: "inline-flex",
    alignItems: "center",
    columnGap: "3px",
    whiteSpace: "nowrap",
  },
  met: {
    color: tokens.colorPaletteGreenForeground1,
  },
  info: {
    color: tokens.colorNeutralForeground3,
    fontSize: "16px",
    marginLeft: tokens.spacingHorizontalMNudge,
  },
  // Visually hidden, still read.
  srOnly: {
    position: "absolute",
    width: "1px",
    height: "1px",
    margin: "-1px",
    overflow: "hidden",
    clip: "rect(0, 0, 0, 0)",
    whiteSpace: "nowrap",
  },
});

const WORDS = [
  "zero",
  "one",
  "two",
  "three",
  "four",
  "five",
  "six",
  "seven",
  "eight",
  "nine",
  "ten",
];

/** How long is left, in the words a person would say: days inside two weeks, weeks after. */
export function timeLeft(days: number): string {
  if (days <= 0) return "last day";
  if (days === 1) return "1 day left";
  if (days < 14) return `${days} days left`;
  const weeks = Math.round(days / 7);
  return `${WORDS[weeks] ?? String(weeks)} weeks left`;
}

/** "Q3: 6 of 8 hours, two weeks left" -- planned hours are added only when there are some. */
export function quarterLineText(q: TrainingQuarter): string {
  const label = q.quarter.split(" ")[0];
  const planned = q.planned > 0 ? `, ${q.planned} planned` : "";
  return `${label}: ${q.hours} of ${q.required} hours${planned}, ${timeLeft(q.daysLeft)}`;
}

/** "Q3" inside the current year, "Q4 2025" outside it. */
function pastLabel(past: PastQuarter, current: TrainingQuarter): string {
  const [label, year] = past.quarter.split(" ");
  return year === current.quarter.split(" ")[1] ? label : past.quarter;
}

function EarlierQuarters({ current, past }: { current: TrainingQuarter; past: PastQuarter[] }) {
  const styles = useStyles();
  const about = `Completed trainings count in the quarter they end in. ${current.required} ${current.required === 1 ? "hour" : "hours"} a quarter meets the requirement.`;
  return (
    <ul className={styles.past} aria-label="Earlier quarters">
      {past.map((p, i) => (
        <li key={p.quarter} className={styles.quarter}>
          {pastLabel(p, current)}: {p.hours} of {current.required}
          {p.met && <Checkmark12Regular className={styles.met} aria-hidden />}
          <span className={styles.srOnly}>{p.met ? ", met" : ", not met"}</span>
          {/* Inside the last entry, so a wrap never strands the icon. */}
          {i === past.length - 1 && (
            <Tooltip content={about} relationship="label" positioning="below-start">
              <InfoRegular role="img" tabIndex={0} className={styles.info} />
            </Tooltip>
          )}
        </li>
      ))}
    </ul>
  );
}

/**
 * The one line at the top of the Growth page: where the quarter's training
 * requirement stands, then how the quarters before it went. The agent answers
 * `trainingQuarter: null` when the active Space states no requirement, and then
 * nothing is drawn -- off means absent. It reads the same `/growth` the goals
 * card does, so it costs no second fetch.
 */
export function QuarterLine() {
  const styles = useStyles();
  const { data } = useGetGrowthQuery();
  const quarter = data?.trainingQuarter;
  if (!quarter) return null;
  const past = quarter.past ?? [];
  const line = (
    <Body1
      as="p"
      className={past.length ? styles.current : styles.line}
      data-testid="training-quarter"
    >
      {quarterLineText(quarter)}
    </Body1>
  );
  if (!past.length) return line;
  return (
    <div className={styles.clip}>
      <div className={styles.strip}>
        {line}
        <EarlierQuarters current={quarter} past={past} />
      </div>
    </div>
  );
}
