import {
  Badge,
  Body1,
  Body1Strong,
  Caption1,
  Caption1Strong,
  ProgressBar,
  makeStyles,
  mergeClasses,
  tokens,
} from "@fluentui/react-components";
import { LockClosedFilled, TrophyFilled, TrophyRegular } from "@fluentui/react-icons";
import { Fragment } from "react";
import { CardActions } from "../../shared/CardActions";
import { ROW } from "../../shared/CardActions";
import { roleTokens } from "../../shell/themeRoles";
import {
  NO_RELEASE_MILESTONE,
  NO_SHIPPED_RELEASE_MILESTONE,
  RELEASE_MILESTONES_LABEL,
  RELEASE_STATE_WORDS,
  cardsWords,
  planCardsName,
  planStatusColor,
  themeWords,
} from "./releases";
import type { ReleaseMilestone, ReleasePage } from "./releases";
import type { ReleasePlanCard } from "./api.solitaireAgile";

// One release, drawn as a fieldset (docs/modules/solitaire-agile.md, "The Releases
// tab: one release per page"): a border with its tag and state knocked out of the
// top as the legend, the line under it, the frame of its GitHub milestones, and --
// for the release in progress -- its plan (the theme, the progress and the cards in
// order, the carried first, each with its state) and where it runs. The in-progress release wears the
// brand border, a shipped one a quiet neutral border. Every colour is a token: a
// Fluent one, or a theme role (themeRoles.ts) by name for the trophy and the bar.

const TILE_PX = 40;

const useStyles = makeStyles({
  fieldset: {
    margin: 0,
    minWidth: 0,
    display: "flex",
    flexDirection: "column",
    rowGap: tokens.spacingVerticalM,
    padding: `${tokens.spacingVerticalS} ${tokens.spacingHorizontalL} ${tokens.spacingVerticalL}`,
    borderRadius: tokens.borderRadiusLarge,
  },
  inProgress: { border: `${tokens.strokeWidthThick} solid ${tokens.colorBrandStroke1}` },
  shipped: { border: `${tokens.strokeWidthThick} solid ${tokens.colorNeutralStroke2}` },
  legend: {
    display: "flex",
    alignItems: "center",
    columnGap: tokens.spacingHorizontalS,
    padding: `0 ${tokens.spacingHorizontalS}`,
  },
  tag: {
    fontSize: tokens.fontSizeBase400,
    fontWeight: tokens.fontWeightSemibold,
    lineHeight: tokens.lineHeightBase400,
  },
  line: {
    display: "flex",
    flexWrap: "wrap",
    alignItems: "center",
    columnGap: tokens.spacingHorizontalS,
    rowGap: tokens.spacingVerticalXXS,
    color: tokens.colorNeutralForeground2,
  },
  separator: { color: tokens.colorNeutralForeground3 },
  frame: {
    display: "flex",
    flexDirection: "column",
    rowGap: tokens.spacingVerticalS,
    padding: `${tokens.spacingVerticalS} ${tokens.spacingHorizontalM}`,
    borderRadius: tokens.borderRadiusMedium,
    border: `${tokens.strokeWidthThin} solid ${tokens.colorNeutralStroke3}`,
    backgroundColor: tokens.colorNeutralBackground2,
  },
  frameLabel: { color: tokens.colorNeutralForeground2 },
  frameEmpty: { color: tokens.colorNeutralForeground3 },
  rows: {
    listStyleType: "none",
    margin: 0,
    padding: 0,
    display: "flex",
    flexDirection: "column",
    rowGap: tokens.spacingVerticalS,
  },
  closing: { color: tokens.colorNeutralForeground2 },
  // A milestone's row: the tile, the name and its count, the bar, the link.
  row: {
    display: "grid",
    gridTemplateColumns: `${TILE_PX}px minmax(0, 1fr) minmax(80px, 160px) auto`,
    alignItems: "center",
    columnGap: tokens.spacingHorizontalM,
  },
  tile: {
    position: "relative",
    width: `${TILE_PX}px`,
    height: `${TILE_PX}px`,
    display: "flex",
    alignItems: "center",
    justifyContent: "center",
    fontSize: "24px",
    borderRadius: tokens.borderRadiusMedium,
    border: `${tokens.strokeWidthThin} solid ${tokens.colorNeutralStroke2}`,
    backgroundColor: tokens.colorNeutralBackground1,
  },
  locked: { color: roleTokens.trophyLocked },
  reached: {
    color: roleTokens.trophyReached,
    border: `${tokens.strokeWidthThin} solid ${roleTokens.trophyReached}`,
  },
  // The padlock, a badge on the tile's corner.
  lock: {
    position: "absolute",
    right: "-4px",
    bottom: "-4px",
    width: "18px",
    height: "18px",
    display: "flex",
    alignItems: "center",
    justifyContent: "center",
    fontSize: "11px",
    borderRadius: tokens.borderRadiusCircular,
    color: roleTokens.trophyLocked,
    backgroundColor: tokens.colorNeutralBackground1,
    border: `${tokens.strokeWidthThin} solid ${tokens.colorNeutralStroke2}`,
  },
  name: { display: "flex", flexDirection: "column", minWidth: 0 },
  count: { color: tokens.colorNeutralForeground3 },
  track: { backgroundColor: roleTokens.progressTrack },
  fill: { backgroundColor: roleTokens.progressFill },
  // The plan: the theme, the progress bar with its words, then one row a card.
  plan: { display: "flex", flexDirection: "column", rowGap: tokens.spacingVerticalS },
  progress: {
    display: "grid",
    gridTemplateColumns: "minmax(80px, 240px) auto",
    alignItems: "center",
    columnGap: tokens.spacingHorizontalM,
  },
  planCards: {
    listStyleType: "none",
    margin: 0,
    padding: 0,
    display: "flex",
    flexDirection: "column",
    rowGap: tokens.spacingVerticalXS,
  },
  planCard: {
    display: "grid",
    gridTemplateColumns: "minmax(48px, auto) minmax(0, 1fr) auto",
    alignItems: "center",
    columnGap: tokens.spacingHorizontalM,
    paddingBottom: tokens.spacingVerticalXS,
    borderBottom: `${tokens.strokeWidthThin} solid ${tokens.colorNeutralStroke3}`,
  },
  cardId: { fontFamily: tokens.fontFamilyMonospace, color: tokens.colorNeutralForeground3 },
  cardTitle: { minWidth: 0, overflowWrap: "anywhere" },
  badges: {
    display: "flex",
    flexWrap: "wrap",
    columnGap: tokens.spacingHorizontalXS,
    justifyContent: "flex-end",
  },
});

/** What the tile says to a screen reader. */
export const TILE_NAMES = { locked: "Locked", reached: "Reached" } as const;

/** A GitHub milestone inside a release: a trophy tile (locked, with a padlock; or
 *  reached, gold), its name and "n of m cards", a bar in the progress roles, and
 *  Open on GitHub, named for the milestone. */
export function ReleaseMilestoneRow({ milestone }: { milestone: ReleaseMilestone }) {
  const styles = useStyles();
  const { title, done, total, reached, url } = milestone;
  const count = cardsWords(milestone);
  return (
    <li className={styles.row} data-release-milestone={reached ? "reached" : "locked"}>
      <span
        className={mergeClasses(styles.tile, reached ? styles.reached : styles.locked)}
        role="img"
        aria-label={reached ? TILE_NAMES.reached : TILE_NAMES.locked}
      >
        {reached ? <TrophyFilled /> : <TrophyRegular />}
        {reached ? null : (
          <span className={styles.lock} data-padlock="" aria-hidden>
            <LockClosedFilled />
          </span>
        )}
      </span>
      <span className={styles.name}>
        <Body1Strong>{title}</Body1Strong>
        <Caption1 className={styles.count}>{count}</Caption1>
      </span>
      <ProgressBar
        className={styles.track}
        bar={{ className: styles.fill }}
        value={total > 0 ? done / total : 0}
        thickness="large"
        aria-label={`${title}: ${count}`}
      />
      <CardActions
        primaryAction={ROW.external.action({ detail: "GitHub", href: url, subject: title })}
      />
    </li>
  );
}

/** One card of the plan: its id, its title, its state in the board's colours, and --
 *  carried from a plan whose tag was cut without it -- the verb's "Carried from <tag>". */
export function ReleasePlanRow({ card }: { card: ReleasePlanCard }) {
  const styles = useStyles();
  return (
    <li
      className={styles.planCard}
      data-plan-card={card.id}
      data-carried={card.carriedFrom ? card.carriedFrom : undefined}
    >
      <Caption1 className={styles.cardId}>{card.id}</Caption1>
      <Body1 className={styles.cardTitle}>{card.title}</Body1>
      <span className={styles.badges}>
        {card.carriedLine ? (
          <Badge appearance="outline" shape="rounded" color="informative">
            {card.carriedLine}
          </Badge>
        ) : null}
        <Badge appearance="tint" shape="rounded" color={planStatusColor(card.status)}>
          {card.status}
        </Badge>
      </span>
    </li>
  );
}

/** The release in progress's plan: what it is for, how far along, and its cards. */
function ReleasePlan({ page }: { page: ReleasePage }) {
  const styles = useStyles();
  const { theme, progress, cards, planLine, label } = page;
  if (!theme && !progress && !cards.length && !planLine) return null;
  return (
    <div className={styles.plan} data-release-plan="">
      {theme ? <Body1>{themeWords(theme)}</Body1> : null}
      {progress ? (
        <div className={styles.progress}>
          <ProgressBar
            className={styles.track}
            bar={{ className: styles.fill }}
            value={progress.total > 0 ? progress.done / progress.total : 0}
            thickness="large"
            aria-label={`${label}: ${progress.line}`}
          />
          <Caption1 className={styles.count}>{progress.line}</Caption1>
        </div>
      ) : null}
      {cards.length ? (
        <ol className={styles.planCards} aria-label={planCardsName(label)}>
          {cards.map((c) => (
            <ReleasePlanRow key={`${c.folder}/${c.file}`} card={c} />
          ))}
        </ol>
      ) : null}
      {planLine ? <Body1 className={styles.frameEmpty}>{planLine}</Body1> : null}
    </div>
  );
}

/** One release, as a fieldset. */
export function ReleaseFieldset({ page }: { page: ReleasePage }) {
  const styles = useStyles();
  const inProgress = page.state === "inProgress";
  return (
    <fieldset
      className={mergeClasses(styles.fieldset, inProgress ? styles.inProgress : styles.shipped)}
      data-release={page.key}
      data-release-state={page.state}
    >
      <legend className={styles.legend}>
        <span className={styles.tag}>{page.label}</span>
        <Badge appearance="tint" shape="rounded" color={inProgress ? "brand" : "informative"}>
          {RELEASE_STATE_WORDS[page.state]}
        </Badge>
      </legend>
      <div className={styles.line} data-release-line="">
        {page.parts.map((part, i) => (
          <Fragment key={`${i}-${part}`}>
            {i > 0 ? (
              <span className={styles.separator} aria-hidden>
                ·
              </span>
            ) : null}
            <Body1>{part}</Body1>
          </Fragment>
        ))}
        {page.url ? (
          <CardActions
            primaryAction={ROW.external.action({
              detail: "GitHub",
              href: page.url,
              subject: page.label,
            })}
          />
        ) : null}
      </div>
      {inProgress ? <ReleasePlan page={page} /> : null}
      <div className={styles.frame} data-release-milestones="">
        <Caption1Strong className={styles.frameLabel}>{RELEASE_MILESTONES_LABEL}</Caption1Strong>
        {page.milestones.length ? (
          <ul className={styles.rows} aria-label={`${RELEASE_MILESTONES_LABEL} in ${page.label}`}>
            {page.milestones.map((m) => (
              <ReleaseMilestoneRow key={m.url || m.title} milestone={m} />
            ))}
          </ul>
        ) : (
          <Body1 className={styles.frameEmpty}>
            {inProgress ? NO_RELEASE_MILESTONE : NO_SHIPPED_RELEASE_MILESTONE}
          </Body1>
        )}
      </div>
      {page.closing ? <Body1 className={styles.closing}>{page.closing}</Body1> : null}
    </fieldset>
  );
}
