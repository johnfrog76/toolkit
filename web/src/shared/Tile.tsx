/**
 * The tile family: one bordered card whose body is one real button, and the
 * grid that lays tiles out. Drawn first by the System page's Modules panel
 * (#688) and shared with its Environment panel (#689), so an improvement to a
 * tile lands in every panel that draws one. Every variant is a prop -- an icon
 * or a marker, a corner control or none, a failing tone, a chevron or not, an
 * expanding body -- never a per-panel copy.
 *
 * The shape, and the accessibility it keeps:
 *   - the body is one `<button>`, named by what it SHOWS -- its title -- with
 *     the words around it (`nameBefore` "Open ", `nameAfter` " settings") said
 *     but not drawn, so the name holds the visible text (WCAG 2.5.3, axe's
 *     label-content-name-mismatch). It carries no aria-label;
 *   - it is described by the subtitle, present in full for assistive tech
 *     (and polite live, so a changed line is heard) in a span BESIDE the
 *     button, never in it, so the description is not part of the name; the
 *     line itself is drawn on one ellipsised line;
 *   - a `corner` control (Modules' Switch) and `children` (a Sync button, a
 *     list of rows) are SIBLINGS of the body button, never inside it;
 *   - a status is never colour alone: the `danger` tone colours a line whose
 *     words already say what failed.
 *
 * The grid: as many columns as fit, never more than two, judged from the
 * panel's own width rather than the viewport's -- two while a column keeps
 * `TILE_MIN_WIDTH_PX`, one when it would not -- and every row as tall as the
 * tallest, so the tiles in a grid are one height.
 */
import type { ReactNode, Ref } from "react";
import {
  Caption1,
  createFocusOutlineStyle,
  makeStyles,
  mergeClasses,
  tokens,
} from "@fluentui/react-components";
import { ChevronRightRegular } from "@fluentui/react-icons";
import { cardBorder, cardSurface } from "./cardSurface";

/** The narrowest a tile's column may be, in px: the longest real title a tile
 *  carries ("Team Agile", "Hub git history"), its 28 px icon and the gap after
 *  it, a short subtitle and its chevron, and the 64 px a corner switch
 *  reserves, inside the tile's own padding. Below it the grid is one column. */
export const TILE_MIN_WIDTH_PX = 220;

/** The width a corner control's box takes. The body's right padding is this same number, so a title never runs under it. */
export const TILE_CORNER_PX = 64;

/** The gap between tiles, both ways: one token. */
const TILE_GAP = tokens.spacingVerticalM;

/** Taken off the half-width term so a browser's sub-pixel rounding can never
 *  make two halves sum past the row and drop the grid to one column. */
const TILE_HALF_SLACK_PX = 0.5;

/** The grid's column rule: at most two equal columns that fill the width, one
 *  when half the width would be narrower than a tile may be. Exported so the
 *  test pins the contract it states. */
export const TILE_GRID_COLUMNS = `repeat(auto-fit, minmax(max(${TILE_MIN_WIDTH_PX}px, calc((100% - ${TILE_GAP}) / 2 - ${TILE_HALF_SLACK_PX}px)), 1fr))`;

const useStyles = makeStyles({
  grid: {
    display: "grid",
    gridTemplateColumns: TILE_GRID_COLUMNS,
    gridAutoRows: "1fr",
    gap: TILE_GAP,
  },
  tile: {
    position: "relative",
    display: "flex",
    flexDirection: "column",
    minWidth: 0,
    ...cardSurface,
    ...cardBorder(tokens.strokeWidthThin),
    ":hover": {
      borderTopColor: tokens.colorNeutralStroke1Hover,
      borderRightColor: tokens.colorNeutralStroke1Hover,
      borderBottomColor: tokens.colorNeutralStroke1Hover,
      borderLeftColor: tokens.colorNeutralStroke1Hover,
    },
  },
  // The tile's body: one real button over the tile's top, as tall as the row
  // leaves it when nothing sits under it. Keyboard focus is Fluent's own ring
  // (createFocusOutlineStyle, drawn on ::after from this box, so the box is
  // relative), given the tile's corner and nothing else of ours.
  open: {
    position: "relative",
    display: "flex",
    flexDirection: "column",
    alignItems: "stretch",
    flexGrow: 1,
    rowGap: tokens.spacingVerticalXS,
    width: "100%",
    minWidth: 0,
    boxSizing: "border-box",
    textAlign: "left",
    cursor: "pointer",
    color: tokens.colorNeutralForeground1,
    backgroundColor: "transparent",
    borderRadius: "inherit",
    fontFamily: "inherit",
    padding: tokens.spacingVerticalM,
    borderTopStyle: "none",
    borderRightStyle: "none",
    borderBottomStyle: "none",
    borderLeftStyle: "none",
    ...createFocusOutlineStyle({ style: { outlineRadius: cardSurface.borderRadius } }),
    "&:hover [data-tile-chevron]": {
      color: tokens.colorNeutralForeground2,
      transform: "translateX(2px)",
    },
  },
  // A tile with nowhere to go: the same box, not a button.
  still: { cursor: "default" },
  // Room on the right for the corner control, which is a sibling and never inside.
  openCornered: { paddingRight: `${TILE_CORNER_PX}px` },
  // A body with something under it keeps its own height.
  openCompact: { flexGrow: 0 },
  titleRow: {
    display: "flex",
    alignItems: "center",
    columnGap: tokens.spacingHorizontalS,
    minWidth: 0,
  },
  icon: {
    display: "inline-flex",
    alignItems: "center",
    justifyContent: "center",
    width: "28px",
    height: "28px",
    flexShrink: 0,
    fontSize: "18px",
    borderRadius: tokens.borderRadiusMedium,
  },
  iconOn: {
    backgroundColor: tokens.colorBrandBackground2,
    color: tokens.colorBrandForeground1,
  },
  // Off and not configured read alike, and plainly: neutral, never a danger colour.
  iconOff: {
    backgroundColor: tokens.colorNeutralBackground3,
    color: tokens.colorNeutralForeground3,
  },
  marker: {
    display: "inline-flex",
    flexShrink: 0,
  },
  title: {
    fontWeight: tokens.fontWeightSemibold,
    fontSize: tokens.fontSizeBase300,
    overflow: "hidden",
    textOverflow: "ellipsis",
    whiteSpace: "nowrap",
    minWidth: 0,
    flexGrow: 1,
  },
  subLine: {
    display: "flex",
    alignItems: "center",
    columnGap: tokens.spacingHorizontalXS,
    minWidth: 0,
  },
  sub: {
    color: tokens.colorNeutralForeground3,
    overflow: "hidden",
    textOverflow: "ellipsis",
    whiteSpace: "nowrap",
    flexGrow: 1,
    minWidth: 0,
  },
  subDanger: { color: tokens.colorPaletteRedForeground1 },
  // The subtitle in full for assistive tech: present, not drawn.
  described: {
    position: "absolute",
    width: "1px",
    height: "1px",
    overflow: "hidden",
    clipPath: "inset(50%)",
    whiteSpace: "nowrap",
  },
  chevron: {
    flexShrink: 0,
    fontSize: "16px",
    color: tokens.colorNeutralForeground3,
    transitionProperty: "transform, color",
    transitionDuration: tokens.durationFast,
  },
  chevronOpen: { transform: "rotate(90deg)" },
  // 44 px tall hit area at the tile's top-right, centred on the title row: the row is the 28 px
  // icon below the tile's top padding, so its centre is the padding plus 14 px, and the box's
  // centre (22 px) sits there.
  corner: {
    position: "absolute",
    top: `calc(${tokens.spacingVerticalM} - 8px)`,
    right: 0,
    width: `${TILE_CORNER_PX}px`,
    height: "44px",
    display: "flex",
    alignItems: "center",
    justifyContent: "center",
  },
  // What sits under the body: inside the tile, outside the button.
  below: {
    display: "flex",
    flexDirection: "column",
    rowGap: tokens.spacingVerticalXS,
    minWidth: 0,
    padding: `0 ${tokens.spacingVerticalM} ${tokens.spacingVerticalM}`,
  },
});

/** The id of a tile's subtitle element: a corner control is described by it too. */
export function tileSubId(id: string): string {
  return `tile-sub-${id}`;
}

/** Words said but not drawn. A space at either end stays OUTSIDE the hidden
 *  span, as a plain text node: a name is built from each element's trimmed
 *  text, so a space inside it would be lost ("OpenGrowthsettings"). Drawn, the
 *  spaces collapse at the line's ends, since the hidden span takes no room. */
function said(words: string, className: string) {
  const lead = /^\s/.test(words) ? " " : "";
  const trail = /\s$/.test(words) ? " " : "";
  return (
    <>
      {lead}
      <span className={className}>{words.trim()}</span>
      {trail}
    </>
  );
}

export interface TileProps {
  /** Unique on the page: the subtitle's element id is built from it. */
  id: string;
  /** The title, drawn on the first line. */
  title: string;
  /** Said before the title in the body button's name, not drawn: `"Open "`. */
  nameBefore?: string;
  /** Said after the title in the body button's name, not drawn: `" settings"`. */
  nameAfter?: string;
  /** What the body button does. Absent: the body is not a button and has no `›` --
   *  a card with nowhere to go (a failing Bridge host, whose sentence is the fix). */
  onOpen?: () => void;
  /** The second line, drawn on one ellipsised line. Absent: the title alone. */
  subtitle?: string;
  /** The subtitle in full, for the tooltip and assistive tech, where the drawn line is short. */
  described?: string;
  /** A boxed 28 px icon before the title, branded while `iconOn`. */
  icon?: ReactNode;
  iconOn?: boolean;
  /** A small mark before the title, unboxed: a status dot, a round check. */
  marker?: ReactNode;
  /** `danger` draws the subtitle in the error colour: a failing check's card, and only that. */
  tone?: "default" | "danger";
  /** The `›` at the subtitle's end. Default on. */
  chevron?: boolean;
  /** An expanding body: the button says so (aria-expanded) and the chevron turns. */
  expanded?: boolean;
  /** The id of what the button expands, for aria-controls. */
  controls?: string;
  /** The corner control (a Switch). A sibling of the body button. */
  corner?: ReactNode;
  /** What sits under the body (a Sync button, rows). A sibling of the body button. */
  children?: ReactNode;
  className?: string;
  /** data-* attributes for the tile's root. */
  data?: Record<`data-${string}`, string>;
}

export function Tile({
  id,
  title,
  nameBefore,
  nameAfter,
  onOpen,
  subtitle,
  described,
  icon,
  iconOn = false,
  marker,
  tone = "default",
  chevron = true,
  expanded,
  controls,
  corner,
  children,
  className,
  data,
}: TileProps) {
  const styles = useStyles();
  const subId = tileSubId(id);
  const Body = onOpen != null ? "button" : "div";
  const full = described ?? subtitle;
  const hasSub = subtitle != null && subtitle !== "";
  const opens = onOpen != null;
  const chevronIcon =
    chevron && opens ? (
      <ChevronRightRegular
        className={mergeClasses(styles.chevron, expanded && styles.chevronOpen)}
        data-tile-chevron
        aria-hidden
      />
    ) : null;
  return (
    <div className={mergeClasses(styles.tile, className)} data-tile={id} {...data}>
      <Body
        {...(opens
          ? {
              type: "button" as const,
              "aria-describedby": hasSub ? subId : undefined,
              "aria-expanded": expanded,
              "aria-controls": controls,
              onClick: onOpen,
            }
          : {})}
        className={mergeClasses(
          styles.open,
          !opens && styles.still,
          corner != null && styles.openCornered,
          children != null && styles.openCompact,
        )}
      >
        <span className={styles.titleRow}>
          {icon != null ? (
            <span
              className={mergeClasses(styles.icon, iconOn ? styles.iconOn : styles.iconOff)}
              aria-hidden
            >
              {icon}
            </span>
          ) : null}
          {marker != null ? (
            <span className={styles.marker} aria-hidden>
              {marker}
            </span>
          ) : null}
          {/* The words around the title are inside its span, so the name reads as one
              phrase ("Open Growth settings") with no break where a flex item starts. */}
          <span className={styles.title}>
            {opens && nameBefore ? said(nameBefore, styles.described) : null}
            {title}
            {opens && nameAfter ? said(nameAfter, styles.described) : null}
          </span>
          {hasSub ? null : chevronIcon}
        </span>
        {hasSub ? (
          <span className={styles.subLine}>
            <Caption1
              className={mergeClasses(styles.sub, tone === "danger" && styles.subDanger)}
              title={full}
              data-tone={tone}
              aria-hidden
            >
              {subtitle}
            </Caption1>
            {chevronIcon}
          </span>
        ) : null}
      </Body>
      {/* The description lives beside the button, not in it, so it is not part of the name. */}
      {hasSub ? (
        <span id={subId} className={styles.described} aria-live="polite">
          {full}
        </span>
      ) : null}
      {corner != null ? <span className={styles.corner}>{corner}</span> : null}
      {children != null ? <div className={styles.below}>{children}</div> : null}
    </div>
  );
}

/** The tiles' grid: at most two equal columns, one when they do not fit, rows of one height. */
export function TileGrid({
  children,
  className,
  label,
  ref,
}: {
  children: ReactNode;
  className?: string;
  /** Names the group for assistive tech, where the panel holds more than one grid. */
  label?: string;
  /** The grid's element: a card that swaps it out measures it first. */
  ref?: Ref<HTMLDivElement>;
}) {
  const styles = useStyles();
  return (
    <div
      ref={ref}
      className={mergeClasses(styles.grid, className)}
      data-tile-grid
      role={label ? "group" : undefined}
      aria-label={label}
    >
      {children}
    </div>
  );
}
