import type { ReactNode } from "react";
import { Badge, Body1, Subtitle2, makeStyles, tokens } from "@fluentui/react-components";
import { BackButton } from "./BackButton";
import { FilePath } from "./FilePath";
import { RefreshButton } from "./RefreshButton";

/**
 * The header of every page that shows ONE record, and of every markdown viewer:
 * the parts in one order, so the pages cannot drift.
 *
 *   left   back, then the title (the page's h1), its description line, the meta
 *          slot, the extra slot, and the File line
 *   right  `actions`, then refresh, then `external` (the link out) last
 *
 * The File line has one rule: the record's absolute path on this machine when it
 * is a local file (`path`); otherwise its address (`url`); with neither, no line.
 * The line is compact (FilePath): a label, the address in its tooltip. It has two
 * places: its own line under the meta, or -- when the page gives `metaLead`, the
 * record's kind -- inside the meta row, after the kind and before the rest of the
 * meta. Either way it is the one FilePath, never a page's copy. `fileTrail` sits
 * beside it on the same line (a card's "Shipped in"), wrapping under it when the
 * header is narrow; it draws its own separator, so an empty trail adds nothing.
 * Hand the whole thing
 * to PanelFrame's `headerLeft` -- it draws its own right side, so a page passes
 * no `headerRight`.
 *
 * Before the record has loaded, give no `title`: the back button stands alone.
 */
/** Lines a header's description keeps at phone width. */
const DESCRIPTION_LINES_PHONE = 3;

const useStyles = makeStyles({
  row: {
    display: "flex",
    alignItems: "center",
    justifyContent: "space-between",
    flexWrap: "wrap",
    columnGap: tokens.spacingHorizontalS,
    rowGap: tokens.spacingVerticalXS,
    flex: 1,
    minWidth: 0,
  },
  // The left side asks for a readable measure before it shares the row: when the
  // row cannot hold it beside the controls, the controls drop to their own line
  // instead of squeezing the title into a sliver.
  left: {
    display: "flex",
    alignItems: "center",
    columnGap: tokens.spacingHorizontalS,
    flexGrow: 1,
    flexShrink: 1,
    flexBasis: "20rem",
    minWidth: 0,
  },
  titleBlock: {
    display: "flex",
    flexDirection: "column",
    alignItems: "flex-start",
    rowGap: tokens.spacingVerticalXS,
    flex: 1,
    minWidth: 0,
  },
  // A heading brings the browser's own margins; the header's rhythm is its row gap.
  title: { margin: 0, overflowWrap: "anywhere" },
  meta: {
    display: "flex",
    columnGap: tokens.spacingHorizontalS,
    rowGap: tokens.spacingVerticalXXS,
    flexWrap: "wrap",
    alignItems: "center",
    color: tokens.colorNeutralForeground3,
  },
  tags: {
    display: "flex",
    flexWrap: "wrap",
    columnGap: tokens.spacingHorizontalXS,
    rowGap: tokens.spacingVerticalXXS,
    listStyleType: "none",
    margin: 0,
    padding: 0,
    maxWidth: "100%",
  },
  tag: { minWidth: 0, maxWidth: "100%" },
  // A chip is one line high until its text is longer than the row: then it wraps and grows.
  chip: {
    height: "auto",
    maxWidth: "100%",
    whiteSpace: "normal",
    overflowWrap: "anywhere",
    paddingTop: tokens.spacingVerticalXXS,
    paddingBottom: tokens.spacingVerticalXXS,
  },
  description: {
    margin: 0,
    color: tokens.colorNeutralForeground2,
    overflowWrap: "anywhere",
    // Whole at desktop width. On a phone it is clamped to a few lines the way
    // a card item's description is (CardItem), the full text in its title.
    "@media (max-width: 600px)": {
      display: "-webkit-box",
      WebkitBoxOrient: "vertical",
      WebkitLineClamp: String(DESCRIPTION_LINES_PHONE),
      overflow: "hidden",
    },
  },
  right: {
    display: "flex",
    alignItems: "center",
    columnGap: tokens.spacingHorizontalS,
    flexWrap: "wrap",
  },
});

export interface DetailHeaderProps {
  /** The page's h1. Absent while there is no record to title. */
  title?: ReactNode;
  /** One line of prose under the title (a prompt's `description`), above the meta. */
  description?: ReactNode;
  /** The record's tags (frontMatterTags), a row of chips under the description; none, no row. */
  tags?: string[];
  /** Badges and captions beside each other, under the title. */
  meta?: ReactNode;
  /**
   * The record's kind (a badge, or what stands for one), first in the meta row.
   * Given, the File line moves into the meta row, after it: kind, then the File
   * line, then `meta`.
   */
  metaLead?: ReactNode;
  /** Anything custom under the meta line (a 1:1 session's Retro, Agenda, Prep). */
  extra?: ReactNode;
  /**
   * Beside the File line, on its line: what another module says about the
   * record (Team Agile's "Shipped in"). It brings its own separator and draws
   * nothing when it has nothing to say. Wraps to its own line when narrow.
   */
  fileTrail?: ReactNode;
  /** The record's absolute path on this machine, when it is a local file. */
  path?: string;
  /** Its address when it is not: a URL. Used only when there is no `path`. */
  url?: string;
  /** Buttons that come before refresh. */
  actions?: ReactNode;
  /** The page's refetch; draws the house refresh button. */
  refresh?: { onClick: () => void; isFetching?: boolean; title?: string };
  /** The link out (github.com, the tracker): always the last control. */
  external?: ReactNode;
}

/** A slot that holds something to draw: not absent, not false, not an empty string. */
const present = (node: ReactNode) => node != null && node !== false && node !== "";

export function DetailHeader({
  title,
  description,
  tags,
  meta,
  metaLead,
  extra,
  fileTrail,
  path,
  url,
  actions,
  refresh,
  external,
}: DetailHeaderProps) {
  const styles = useStyles();
  const address = path || url;
  const fileInMeta = present(metaLead);
  const hasTrail = present(fileTrail);
  const fileLine = address ? (
    hasTrail && !fileInMeta ? (
      <div className={styles.meta} data-testid="detail-file-line">
        <FilePath path={address} />
        {fileTrail}
      </div>
    ) : (
      <FilePath path={address} />
    )
  ) : null;
  const hasRight = present(actions) || refresh != null || present(external);
  return (
    <div className={styles.row} data-testid="detail-header">
      <div className={styles.left}>
        <BackButton />
        {title != null && (
          <div className={styles.titleBlock}>
            <Subtitle2 as="h1" className={styles.title}>
              {title}
            </Subtitle2>
            {present(description) && (
              <Body1
                as="p"
                className={styles.description}
                data-testid="detail-description"
                title={typeof description === "string" ? description : undefined}
              >
                {description}
              </Body1>
            )}
            {tags && tags.length > 0 && (
              <ul role="list" className={styles.tags} aria-label="Tags" data-testid="detail-tags">
                {tags.map((tag) => (
                  <li key={tag} className={styles.tag}>
                    <Badge appearance="tint" size="small" color="subtle" className={styles.chip}>
                      {tag}
                    </Badge>
                  </li>
                ))}
              </ul>
            )}
            {(fileInMeta || present(meta)) && (
              <div className={styles.meta} data-testid="detail-meta">
                {fileInMeta ? (
                  <>
                    {metaLead}
                    {fileLine}
                    {hasTrail ? fileTrail : null}
                  </>
                ) : null}
                {meta}
              </div>
            )}
            {present(extra) ? extra : null}
            {fileInMeta ? null : fileLine}
          </div>
        )}
      </div>
      {hasRight && (
        <div className={styles.right}>
          {actions}
          {refresh ? (
            <RefreshButton
              onClick={refresh.onClick}
              isFetching={refresh.isFetching}
              title={refresh.title}
            />
          ) : null}
          {external}
        </div>
      )}
    </div>
  );
}
