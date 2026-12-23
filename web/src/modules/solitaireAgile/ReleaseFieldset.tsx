import {
  Badge,
  type BadgeProps,
  Body1,
  Body1Strong,
  Caption1,
  Caption1Strong,
  Link,
  ProgressBar,
  Tooltip,
  makeStyles,
  mergeClasses,
  shorthands,
  tokens,
} from "@fluentui/react-components";
import {
  CheckmarkRegular,
  LockClosedFilled,
  TrophyFilled,
  TrophyRegular,
} from "@fluentui/react-icons";
import { Fragment, forwardRef, useLayoutEffect, useState } from "react";
import { CardActions } from "../../shared/CardActions";
import { ROW } from "../../shared/CardActions";
import { roleTokens } from "../../shell/themeRoles";
import { laneBadgeColor, laneBadgeGlyph, useLaneLabel } from "../ado/laneNames";
import {
  CHECKPOINTS_LABEL,
  NO_RELEASE_MILESTONE,
  NO_SHIPPED_RELEASE_MILESTONE,
  RELEASE_MILESTONES_LABEL,
  RELEASE_STATE_WORDS,
  RELEASE_NOTES_LABEL,
  SHIPPED_GROUP_ORDER,
  SHIPPED_GROUP_WORDS,
  SHIPPED_NOTES_LABEL,
  checkpointCardsWords,
  noShippedCards,
  planCardsName,
  shippedGroupName,
  planRowId,
  shippedCardsName,
  taggedWords,
  themeWords,
} from "./releases";
import type { ReleaseMilestone, ReleasePage } from "./releases";
import type {
  ReleaseCheckpoint,
  ReleaseNoteGroup,
  ReleasePlanCard,
  ReleasePlanSource,
} from "./api.solitaireAgile";

// One release, drawn as a fieldset (docs/modules/solitaire-agile.md, "The Releases
// tab: one release per page"): a border with its tag and state knocked out of the
// top as the legend, the line under it (and, in progress, the version it suggests), the frame of its GitHub milestones, and --
// for the release in progress and a plan after it -- its plan (the theme, the progress and its one list in
// order: the carried first, each card with its state, and the issues of the GitHub
// milestones it wraps, each with its milestone's chip); for a shipped release the theme
// of the plan it had and its cards by what was planned -- planned and shipped, planned
// and carried forward, shipped without being planned; one flat list where nothing was
// planned for it -- and the GitHub milestones reached in it; its checkpoints, each -rc tag with the cards first shipped at it; its notes
// (so far, in progress; its own, shipped) and, in progress, where it runs. The in-progress release wears the
// brand border, a shipped one a quiet neutral border, a plan after it a quieter dashed
// one. Every colour is a token: a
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
  // A plan after the next release: nothing of it is tagged, so its box is drawn dashed.
  planned: { border: `${tokens.strokeWidthThick} dashed ${tokens.colorNeutralStroke2}` },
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
  // The suggested version, one line under the summary, in the summary's colour.
  suggested: { color: tokens.colorNeutralForeground2 },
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
  // A title the repository has no milestone for: the tile's place kept, drawn empty.
  emptyTile: { width: `${TILE_PX}px`, height: `${TILE_PX}px` },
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
  // A source chip: its text cut with an ellipsis past a width, the whole in its tooltip.
  sourceText: {
    display: "inline-block",
    maxWidth: "14ch",
    overflow: "hidden",
    textOverflow: "ellipsis",
    whiteSpace: "nowrap",
    verticalAlign: "bottom",
  },
  // The row's outline badges ("Carried from", "Shipped in", the source chips): Fluent's
  // informative outline is colorNeutralStroke2, which a light theme draws about as pale as
  // its card. The accessible stroke is a border a person can see (3:1, every theme).
  outlineBadge: { ...shorthands.borderColor(tokens.colorNeutralStrokeAccessible) },
  badges: {
    display: "flex",
    flexWrap: "wrap",
    columnGap: tokens.spacingHorizontalXS,
    justifyContent: "flex-end",
  },
  // Read by a screen reader between a row's parts, drawn nowhere.
  srOnly: {
    position: "absolute",
    width: "1px",
    height: "1px",
    margin: "-1px",
    padding: 0,
    overflow: "hidden",
    clipPath: "inset(50%)",
    whiteSpace: "nowrap",
  },
  // A shipped release's cards: the id and the title, one row each.
  shippedCard: {
    display: "grid",
    gridTemplateColumns: "minmax(48px, auto) minmax(0, 1fr)",
    alignItems: "center",
    columnGap: tokens.spacingHorizontalM,
    paddingBottom: tokens.spacingVerticalXS,
    borderBottom: `${tokens.strokeWidthThin} solid ${tokens.colorNeutralStroke3}`,
  },
  // The checkpoints: two columns shared by every row -- the tag, its day and its count
  // sized to the widest, then the cards, which wrap inside their own column. So the
  // tags make one left edge and the cards another. Where the first column would leave
  // the cards too little room, the cards drop to their own line, indented under the tag.
  checkpoints: {
    listStyleType: "none",
    margin: 0,
    padding: 0,
    display: "grid",
    gridTemplateColumns: "max-content minmax(0, 1fr)",
    columnGap: tokens.spacingHorizontalL,
    rowGap: tokens.spacingVerticalXS,
    "@media (max-width: 599px)": { gridTemplateColumns: "minmax(0, 1fr)" },
  },
  checkpoint: {
    display: "grid",
    gridTemplateColumns: "subgrid",
    gridColumn: "1 / -1",
    alignItems: "baseline",
    rowGap: tokens.spacingVerticalXXS,
  },
  checkpointMeta: {
    display: "flex",
    alignItems: "baseline",
    columnGap: tokens.spacingHorizontalS,
    whiteSpace: "nowrap",
  },
  checkpointCards: {
    minWidth: 0,
    overflowWrap: "anywhere",
    "@media (max-width: 599px)": { paddingLeft: tokens.spacingHorizontalL },
  },
  // The notes so far: a label, then each kind's heading and its entries.
  notes: { display: "flex", flexDirection: "column", rowGap: tokens.spacingVerticalXS },
  // The section's title leads, and each kind sits one step below it.
  notesLabel: {
    margin: 0,
    fontSize: tokens.fontSizeBase400,
    fontWeight: tokens.fontWeightSemibold,
    lineHeight: tokens.lineHeightBase400,
  },
  // A shipped group after another: a large gap between the two, so the groups read as
  // blocks. The first follows the theme or the line above at the section's own spacing.
  group: { marginTop: tokens.spacingVerticalL },
  // The not-read sentence: a step above gh's words under it, so the product's own
  // sentence leads. A plain empty sentence stays in frameEmpty's third foreground.
  unread: { color: tokens.colorNeutralForeground2 },
  // gh's own words under the not-read sentence: the third neutral foreground, a footnote.
  // Not lower: at caption size a quieter token would fall under the contrast floor.
  why: { color: tokens.colorNeutralForeground3 },
  // A shipped group's count beside its name, quieter than the name.
  groupCount: { fontWeight: tokens.fontWeightRegular, color: tokens.colorNeutralForeground3 },
  noteHeading: {
    margin: 0,
    fontSize: tokens.fontSizeBase300,
    fontWeight: tokens.fontWeightSemibold,
    lineHeight: tokens.lineHeightBase300,
    color: tokens.colorNeutralForeground2,
  },
  noteEntries: {
    margin: 0,
    paddingLeft: tokens.spacingHorizontalXL,
    display: "flex",
    flexDirection: "column",
    rowGap: tokens.spacingVerticalXXS,
  },
});

/** What the tile says to a screen reader. */
export const TILE_NAMES = { locked: "Locked", reached: "Reached" } as const;

/** A GitHub milestone inside a release: a trophy tile (locked, with a padlock; or
 *  reached, gold), its name and the verb's "n of m issues closed" (and, on a shipped
 *  release, when it was reached), a bar in the
 *  progress roles, and Open on GitHub, named for the milestone. A title the
 *  repository has no milestone for is its name and the verb's sentence: no bar, no
 *  link, and its tile's place kept but empty and hidden -- a trophy, even a locked
 *  one, would claim the milestone exists. */
export function ReleaseMilestoneRow({ milestone }: { milestone: ReleaseMilestone }) {
  const styles = useStyles();
  const { title, done, total, reached, url, found, line, reachedLine } = milestone;
  // On a shipped release, when it was reached beside its count: "1 of 1 issue closed,
  // reached <day>".
  const count = reachedLine ? `${line}, ${reachedLine}` : line;
  return (
    <li
      className={styles.row}
      data-release-milestone={found ? (reached ? "reached" : "locked") : "missing"}
    >
      {found ? (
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
      ) : (
        <span className={styles.emptyTile} data-empty-tile="" aria-hidden />
      )}
      <span className={styles.name}>
        <Body1Strong>{title}</Body1Strong>
        <Caption1 className={styles.count}>{count}</Caption1>
      </span>
      {found ? (
        <>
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
        </>
      ) : null}
    </li>
  );
}

/** One of a plan row's outline badges, neutral information and not a state. Every one is drawn
 *  here, so the family shares one border. */
export const OutlineBadge = forwardRef<HTMLDivElement, Omit<BadgeProps, "appearance" | "color">>(
  function OutlineBadge({ children, className, ...rest }, ref) {
    const styles = useStyles();
    return (
      <Badge
        {...rest}
        ref={ref}
        appearance="outline"
        shape="rounded"
        color="informative"
        className={mergeClasses(styles.outlineBadge, className)}
      >
        {children}
      </Badge>
    );
  },
);

/** A row's source chip, outline and neutral: the verb's text, cut with an ellipsis past
 *  its width. Only a chip whose text IS cut off -- measured in the page, as the list's
 *  rows measure theirs (CardItem's LineItem), and again whenever it resizes -- is a tab
 *  stop with the whole text in the shared tooltip and a name that says what it is
 *  ("GitHub milestone: <title>", "Release line: <tag>"); one that shows all its text is
 *  a plain badge. */
function SourceChip({ source }: { source: ReleasePlanSource }) {
  const styles = useStyles();
  const [textEl, setTextEl] = useState<HTMLSpanElement | null>(null);
  const [cutOff, setCutOff] = useState(false);
  useLayoutEffect(() => {
    if (!textEl) return;
    // One px of slack: Chromium rounds a subpixel width up on one side.
    const measure = () => setCutOff(textEl.scrollWidth > textEl.clientWidth + 1);
    measure();
    if (typeof ResizeObserver === "undefined") return;
    const observer = new ResizeObserver(measure);
    observer.observe(textEl);
    return () => observer.disconnect();
  }, [textEl, source.text]);
  const text = (
    <span ref={setTextEl} className={styles.sourceText}>
      {source.text}
    </span>
  );
  if (!cutOff) {
    return <OutlineBadge data-plan-source={source.kind}>{text}</OutlineBadge>;
  }
  return (
    <Tooltip content={source.text} relationship="description">
      <OutlineBadge
        data-plan-source={source.kind}
        data-cut-off=""
        tabIndex={0}
        role="img"
        aria-label={source.name}
      >
        {text}
      </OutlineBadge>
    </Tooltip>
  );
}

/** What an issue's title link says it does. */
export const issueLinkName = (title: string, issue: number | string): string =>
  `${title} (opens issue #${issue} on GitHub in a new tab)`;

/** One row of the plan: its id, its title, its state -- a card's named and coloured
 *  as the board names and colours it, an issue's the tracker's Open or Closed -- and,
 *  where they apply, the verb's "Shipped in <tag>", "Carried from <tag>" and its source
 *  chips (the milestone's title; a release line on a joined card; none on a card held by
 *  its release line alone). A screen reader hears the parts apart, a comma between. */
export function ReleasePlanRow({ card }: { card: ReleasePlanCard }) {
  const styles = useStyles();
  const laneLabel = useLaneLabel();
  const gap = <span className={styles.srOnly}>, </span>;
  const isIssue = card.kind === "issue";
  return (
    <li
      className={styles.planCard}
      data-plan-card={card.id}
      data-plan-kind={card.kind ?? "card"}
      data-carried={card.carriedFrom ? card.carriedFrom : undefined}
    >
      <Caption1 className={styles.cardId}>{planRowId(card)}</Caption1>
      <Body1 className={styles.cardTitle}>
        {gap}
        {isIssue && card.url ? (
          <Link
            href={card.url}
            target="_blank"
            rel="noopener noreferrer"
            aria-label={issueLinkName(card.title, card.issue ?? card.id)}
          >
            {card.title}
          </Link>
        ) : (
          card.title
        )}
      </Body1>
      <span className={styles.badges}>
        {card.carriedLine ? (
          <>
            {gap}
            <OutlineBadge>{card.carriedLine}</OutlineBadge>
          </>
        ) : null}
        {card.shippedLine ? (
          <>
            {gap}
            <OutlineBadge>{card.shippedLine}</OutlineBadge>
          </>
        ) : null}
        {(card.sources ?? []).map((source) => (
          <Fragment key={`${source.kind}-${source.text}`}>
            {gap}
            <SourceChip source={source} />
          </Fragment>
        ))}
        {gap}
        {isIssue ? (
          <Badge
            appearance="tint"
            shape="rounded"
            color="informative"
            icon={card.state === "closed" ? <CheckmarkRegular aria-hidden /> : undefined}
          >
            {card.status}
          </Badge>
        ) : (
          <Badge
            appearance="tint"
            shape="rounded"
            color={laneBadgeColor(card.status)}
            icon={laneBadgeGlyph(card.status)}
          >
            {laneLabel(card.status)}
          </Badge>
        )}
      </span>
    </li>
  );
}

/** A release's notes, under the headings the fold puts them under: the waiting changelog
 *  entries on the release in progress ("Release notes so far"), a shipped release's own
 *  from its CHANGELOG.md section ("Release notes"). Headings two and three: the page's
 *  own heading is level one. */
function ReleaseNotes({ notes, label }: { notes: ReleaseNoteGroup[]; label: string }) {
  const styles = useStyles();
  if (!notes.length) return null;
  return (
    <section className={styles.notes} aria-label={label} data-release-notes="">
      <h2 className={styles.notesLabel}>{label}</h2>
      {notes.map((g) => (
        <Fragment key={g.kind}>
          <h3 className={styles.noteHeading}>{g.heading}</h3>
          <ul className={styles.noteEntries} data-note-kind={g.kind}>
            {g.entries.map((e, i) => (
              <li key={`${i}-${e}`}>
                <Body1>{e}</Body1>
              </li>
            ))}
          </ul>
        </Fragment>
      ))}
    </section>
  );
}

/** A shipped release's cards by what was planned for it, each group the verb's rows in
 *  its own list, headed with its name and its count, and only where it has a card: planned
 *  and shipped (a card carried into the release marked so), planned and carried forward
 *  (each with its state, and where it shipped later), then shipped without being planned.
 *  Each group sits a large gap below the last, so the groups read as blocks. The verb's
 *  muted line where every card planned for it is in no group (it shipped earlier, or was
 *  archived with nothing to ship); "No card shipped in <tag>." where it shipped none. A
 *  release nothing was planned for has no groups, and draws the flat list instead. */
function ShippedGroups({ page }: { page: ReleasePage }) {
  const styles = useStyles();
  const groups = page.shippedGroups;
  if (!groups) return null;
  const shippedNone = !groups.plannedShipped.length && !groups.unplanned.length;
  return (
    <div className={styles.plan} data-shipped-groups="">
      {page.plannedLine ? (
        <Body1 className={styles.frameEmpty} data-planned-line="">
          {page.plannedLine}
        </Body1>
      ) : null}
      {shippedNone ? (
        <Body1 className={styles.frameEmpty} data-shipped-cards="">
          {noShippedCards(page.label)}
        </Body1>
      ) : null}
      {SHIPPED_GROUP_ORDER.filter((key) => groups[key].length).map((key, i) => {
        const rows = groups[key];
        const name = shippedGroupName(key, page.label);
        return (
          <section
            key={key}
            className={i ? mergeClasses(styles.notes, styles.group) : styles.notes}
            data-shipped-group={key}
          >
            <h2 className={styles.noteHeading}>
              {SHIPPED_GROUP_WORDS[key]}
              <span className={styles.groupCount}> · {checkpointCardsWords(rows.length)}</span>
            </h2>
            {/* role="list", as ListPanel's: a list drawn without bullets loses its role in Safari. */}
            <ol role="list" className={styles.planCards} aria-label={name}>
              {rows.map((c) => (
                <ReleasePlanRow key={`${c.folder}/${c.file}`} card={c} />
              ))}
            </ol>
          </section>
        );
      })}
    </div>
  );
}

/** A shipped release's cards, by the shipped rule -- the one flat list a card's "Shipped
 *  in" line agrees with, with no heading. Drawn where the read has no groups: a release no
 *  card was planned for, as the groups' own rows (id, title, state); from an agent that
 *  predates those rows, the id, then the title. With none, one plain sentence. */
function ShippedCards({ page }: { page: ReleasePage }) {
  const styles = useStyles();
  const gap = <span className={styles.srOnly}>, </span>;
  if (page.shippedRows?.length)
    // A release no card was planned for: the verb's rows, drawn as the groups draw
    // theirs (the state badge with them), one list with no heading.
    return (
      <ol
        role="list"
        className={styles.planCards}
        aria-label={shippedCardsName(page.label)}
        data-shipped-cards=""
      >
        {page.shippedRows.map((c) => (
          <ReleasePlanRow key={`${c.folder}/${c.file}`} card={c} />
        ))}
      </ol>
    );
  if (!page.shippedCards.length)
    return (
      <Body1 className={styles.frameEmpty} data-shipped-cards="">
        {noShippedCards(page.label)}
      </Body1>
    );
  return (
    // role="list", as ListPanel's: a list drawn without bullets loses its role in Safari.
    <ul
      role="list"
      className={styles.planCards}
      aria-label={shippedCardsName(page.label)}
      data-shipped-cards=""
    >
      {page.shippedCards.map((c) => (
        <li key={`${c.folder}/${c.file}`} className={styles.shippedCard} data-shipped-card={c.id}>
          <Caption1 className={styles.cardId}>{c.id}</Caption1>
          <Body1 className={styles.cardTitle}>
            {gap}
            {c.title}
          </Body1>
        </li>
      ))}
    </ul>
  );
}

/** A release's checkpoints, oldest first: each -rc tag on one row of two columns -- the
 *  tag, the day it was tagged and how many cards were first shipped at it, then those
 *  cards, id and title, wrapping within their own column. A checkpoint is never a page of
 *  its own. */
function Checkpoints({ checkpoints }: { checkpoints: ReleaseCheckpoint[] }) {
  const styles = useStyles();
  if (!checkpoints.length) return null;
  const dot = (
    <span className={styles.separator} aria-hidden>
      ·
    </span>
  );
  const gap = <span className={styles.srOnly}>, </span>;
  return (
    <section className={styles.notes} aria-label={CHECKPOINTS_LABEL} data-release-checkpoints="">
      <h2 className={styles.notesLabel}>{CHECKPOINTS_LABEL}</h2>
      <ul role="list" className={styles.checkpoints}>
        {checkpoints.map((cp) => {
          const day = taggedWords(cp.date);
          return (
            <li key={cp.tag} className={styles.checkpoint} data-checkpoint={cp.tag}>
              <span className={styles.checkpointMeta} data-checkpoint-meta="">
                <Body1Strong>{cp.tag}</Body1Strong>
                {day ? (
                  <>
                    {dot}
                    {gap}
                    <Body1 className={styles.count}>{day}</Body1>
                  </>
                ) : null}
                {dot}
                {gap}
                <Body1 className={styles.count}>{checkpointCardsWords(cp.cards.length)}</Body1>
              </span>
              {cp.cards.length ? (
                <Body1 className={styles.checkpointCards} data-checkpoint-cards="">
                  {gap}
                  {cp.cards.map((c, i) => (
                    <Fragment key={`${c.folder}/${c.file}`}>
                      {i > 0 ? ", " : null}
                      <span className={styles.cardId}>{c.id}</span> {c.title}
                    </Fragment>
                  ))}
                </Body1>
              ) : null}
            </li>
          );
        })}
      </ul>
    </section>
  );
}

/** The plan of the release in progress, or of a plan after it: what it is for, how far
 *  along, and its cards. */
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
      {planLine ? <Body1 className={styles.frameEmpty}>{planLine}</Body1> : null}
      {cards.length ? (
        // role="list", as ListPanel's: a list drawn without bullets loses its role in Safari.
        <ol role="list" className={styles.planCards} aria-label={planCardsName(label)}>
          {cards.map((c) => (
            <ReleasePlanRow key={`${c.folder}/${c.file}`} card={c} />
          ))}
        </ol>
      ) : null}
    </div>
  );
}

/** One release, as a fieldset. */
export function ReleaseFieldset({ page }: { page: ReleasePage }) {
  const styles = useStyles();
  const inProgress = page.state === "inProgress";
  const shipped = page.state === "shipped";
  const planned = page.state === "planned";
  return (
    <fieldset
      className={mergeClasses(styles.fieldset, styles[page.state])}
      data-release={page.key}
      data-release-state={page.state}
    >
      <legend className={styles.legend}>
        <span className={styles.tag}>{page.label}</span>
        <Badge appearance="tint" shape="rounded" color={inProgress ? "brand" : "informative"}>
          {RELEASE_STATE_WORDS[page.state]}
        </Badge>
      </legend>
      {/* A plan after the next release has no line: no tag, no date, no page on GitHub. */}
      {page.parts.length || page.url ? (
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
      ) : null}
      {inProgress && page.suggested ? (
        <Body1 className={styles.suggested} data-release-suggested="">
          {page.suggested}
        </Body1>
      ) : null}
      {inProgress || planned ? <ReleasePlan page={page} /> : null}
      {/* The theme of the plan a shipped release had, where the release in progress draws its own. */}
      {shipped && page.theme ? <Body1 data-release-theme="">{themeWords(page.theme)}</Body1> : null}
      {shipped && page.shippedGroups ? <ShippedGroups page={page} /> : null}
      {shipped && !page.shippedGroups ? <ShippedCards page={page} /> : null}
      <Checkpoints checkpoints={page.checkpoints} />
      {inProgress ? <ReleaseNotes notes={page.notes} label={RELEASE_NOTES_LABEL} /> : null}
      {shipped ? <ReleaseNotes notes={page.notes} label={SHIPPED_NOTES_LABEL} /> : null}
      {/* A read that did not say which milestones there are (an older agent) claims none. */}
      {page.milestonesKnown || page.milestonesLine || page.milestones.length ? (
        <div className={styles.frame} data-release-milestones="">
          <Caption1Strong className={styles.frameLabel}>{RELEASE_MILESTONES_LABEL}</Caption1Strong>
          {page.milestonesLine ? (
            // The tracker was not read: the verb's one sentence, said plainly.
            <Body1 className={styles.unread} data-release-milestones-unread="">
              {page.milestonesLine}
            </Body1>
          ) : null}
          {page.milestonesLine && page.milestonesWhy ? (
            // Why, in gh's own words: a line of its own, never inside the sentence.
            <Caption1 className={styles.why} data-release-milestones-why="">
              {page.milestonesWhy}
            </Caption1>
          ) : null}
          {page.milestones.length ? (
            // role="list", as ListPanel's: a list drawn without bullets loses its role in Safari.
            <ul
              role="list"
              className={styles.rows}
              aria-label={`${RELEASE_MILESTONES_LABEL} in ${page.label}`}
            >
              {page.milestones.map((m) => (
                <ReleaseMilestoneRow key={m.title} milestone={m} />
              ))}
            </ul>
          ) : page.milestonesLine ? null : (
            <Body1 className={styles.frameEmpty}>
              {shipped ? NO_SHIPPED_RELEASE_MILESTONE : NO_RELEASE_MILESTONE}
            </Body1>
          )}
        </div>
      ) : null}
      {page.closing ? <Body1 className={styles.closing}>{page.closing}</Body1> : null}
    </fieldset>
  );
}
