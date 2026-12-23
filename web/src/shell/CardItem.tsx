import { useLayoutEffect, useRef, useState } from "react";
import type { KeyboardEvent, ReactElement } from "react";
import {
  Badge,
  Body1,
  Caption1,
  ProgressBar,
  Text,
  makeStyles,
  mergeClasses,
  tokens,
} from "@fluentui/react-components";
import { ChevronRightRegular } from "@fluentui/react-icons";
import { cardBorder, cardSurface } from "../shared/cardSurface";
import { CardActions } from "../shared/CardActions";
import type { CardAction } from "../shared/CardActions";
import {
  CARD_ITEM_BORDER_PX,
  CARD_ITEM_COMPACT_HEIGHT_PX,
  CARD_ITEM_DESCRIPTION_BAND_PX,
  CARD_ITEM_DESCRIPTION_LINES,
  CARD_ITEM_DESCRIPTION_LINE_PX,
  CARD_ITEM_HEIGHT_PX,
  CARD_ITEM_LINE_HEIGHT_PX,
  CARD_ITEM_META_BAND_PX,
  CARD_ITEM_PROGRESS_WIDTH_PX,
  CARD_ITEM_THUMB_WIDTH_PX,
  CARD_ITEM_TITLE_BAND_PX,
} from "./cardItemTokens";
import { roleTokens } from "./themeRoles";

// The card item: one entry inside a list panel, drawn by ListPanel from data.
// A panel never draws its own. In `full` density it is three fixed bands -- the
// title on one line with its status badges and the controls at the right, up to
// two lines of description, and one meta band -- so every item is the same
// height whatever its text; an item with no description keeps its two lines
// empty. In `compact` density, for a panel whose items never have a description,
// it is the title line and the meta band with no description band between. In
// `line` density it is one band. The panel chooses the density for all of its
// items; an item never does. Text is clamped with an ellipsis and
// stays whole in the DOM (a screen reader reads all of it); there is no
// tooltip: Open is how a person sees more. The title is plain text, never a
// link; the item exposes one action and keeps every other in the `...` menu.
//
// A plain element styled with Fluent tokens, not a Fluent Card: the clamp, the
// one action and the menu then behave the same on every panel.
// Every length below is a token (cardItemTokens.ts); nothing is typed here.
// An item has no outer spacing of its own; the space between items is the list's.
const useStyles = makeStyles({
  item: {
    ...cardSurface,
    ...cardBorder(`${CARD_ITEM_BORDER_PX}px`),
    color: tokens.colorNeutralForeground1,
    paddingLeft: tokens.spacingHorizontalS,
    paddingRight: tokens.spacingHorizontalS,
    flexShrink: 0,
    minWidth: 0,
    boxSizing: "border-box",
    overflow: "hidden",
  },
  full: {
    display: "grid",
    // Title, description, then the meta band one track lower: the third track
    // is the gap over the meta band (CARD_ITEM_META_GAP_PX is this token's
    // number), the item's own layout and never a margin on a band.
    gridTemplateRows: `${CARD_ITEM_TITLE_BAND_PX}px ${CARD_ITEM_DESCRIPTION_BAND_PX}px ${tokens.spacingVerticalS} ${CARD_ITEM_META_BAND_PX}px`,
    rowGap: 0,
    "& > [data-row-meta]": { gridRow: "4" },
    height: `${CARD_ITEM_HEIGHT_PX}px`,
    // One padding, top and bottom: CARD_ITEM_PADDING_Y_PX is this token's number.
    paddingTop: tokens.spacingVerticalM,
    paddingBottom: tokens.spacingVerticalM,
  },
  compact: {
    display: "grid",
    gridTemplateRows: `${CARD_ITEM_TITLE_BAND_PX}px ${CARD_ITEM_META_BAND_PX}px`,
    // CARD_ITEM_COMPACT_BAND_GAP_PX is this token's number.
    rowGap: tokens.spacingVerticalS,
    height: `${CARD_ITEM_COMPACT_HEIGHT_PX}px`,
    // One padding, top and bottom: CARD_ITEM_PADDING_Y_PX is this token's number.
    paddingTop: tokens.spacingVerticalM,
    paddingBottom: tokens.spacingVerticalM,
  },
  line: {
    display: "flex",
    alignItems: "center",
    columnGap: tokens.spacingHorizontalS,
    height: `${CARD_ITEM_LINE_HEIGHT_PX}px`,
    paddingTop: 0,
    paddingBottom: 0,
    borderTopStyle: "none",
    borderRightStyle: "none",
    borderLeftStyle: "none",
    borderBottomColor: tokens.colorNeutralStroke3,
    borderRadius: 0,
    backgroundColor: "transparent",
  },
  // A line row opened in place: the whole text, wrapped and selectable, the
  // time and the badge kept on its first line. The row grows inside the list,
  // which scrolls; ListPanel's own height does not change.
  lineOpen: {
    height: "auto",
    minHeight: `${CARD_ITEM_LINE_HEIGHT_PX}px`,
    alignItems: "flex-start",
    paddingTop: tokens.spacingVerticalXS,
    paddingBottom: tokens.spacingVerticalXS,
  },
  lineTextOpen: {
    overflow: "visible",
    textOverflow: "clip",
    whiteSpace: "normal",
    overflowWrap: "anywhere",
    userSelect: "text",
  },
  // A cut-off row, and only one: the card bodies' neutral hover, and nothing
  // that changes the row's height (no border, no padding).
  lineExpandable: {
    ":hover": { backgroundColor: tokens.colorNeutralBackground1Hover },
  },
  // The muted chevron at the row's end: right when closed, turned down when open.
  lineChevron: {
    flexShrink: 0,
    display: "flex",
    alignItems: "center",
    color: tokens.colorNeutralForeground3,
    transitionProperty: "transform",
    transitionDuration: tokens.durationFaster,
  },
  lineChevronOpen: { transform: "rotate(90deg)" },
  lineTextButton: {
    cursor: "pointer",
    ":focus-visible": {
      outlineStyle: "solid",
      outlineWidth: tokens.strokeWidthThick,
      outlineColor: tokens.colorStrokeFocus2,
      outlineOffset: `-${tokens.strokeWidthThick}`,
    },
  },
  titleLine: {
    display: "flex",
    alignItems: "center",
    justifyContent: "space-between",
    columnGap: tokens.spacingHorizontalS,
    minWidth: 0,
  },
  head: {
    display: "flex",
    alignItems: "center",
    columnGap: tokens.spacingHorizontalS,
    minWidth: 0,
    flex: 1,
  },
  title: {
    // The title's line is the band: no slack over or under it.
    lineHeight: `${CARD_ITEM_TITLE_BAND_PX}px`,
    minWidth: 0,
    overflow: "hidden",
    textOverflow: "ellipsis",
    whiteSpace: "nowrap",
    textAlign: "start",
  },
  badges: {
    display: "flex",
    alignItems: "center",
    columnGap: tokens.spacingHorizontalXS,
    flexShrink: 0,
  },
  controls: { flexShrink: 0, display: "flex", alignItems: "center" },
  description: {
    color: tokens.colorNeutralForeground2,
    display: "-webkit-box",
    WebkitBoxOrient: "vertical",
    WebkitLineClamp: String(CARD_ITEM_DESCRIPTION_LINES),
    overflow: "hidden",
    lineHeight: `${CARD_ITEM_DESCRIPTION_LINE_PX}px`,
    overflowWrap: "anywhere",
  },
  lineText: {
    flex: 1,
    minWidth: 0,
    overflow: "hidden",
    textOverflow: "ellipsis",
    whiteSpace: "nowrap",
  },
  meta: {
    display: "flex",
    alignItems: "center",
    // The band is a badge's height, so nothing is left under the badges.
    height: `${CARD_ITEM_META_BAND_PX}px`,
    lineHeight: `${CARD_ITEM_META_BAND_PX}px`,
    columnGap: tokens.spacingHorizontalM,
    flexWrap: "nowrap",
    overflow: "hidden",
    minWidth: 0,
    "& > *": { flexShrink: 0 },
    "& > [data-row-meta-text]": {
      flexShrink: 1,
      minWidth: 0,
      overflow: "hidden",
      textOverflow: "ellipsis",
      whiteSpace: "nowrap",
    },
  },
  lineMeta: { flexShrink: 0, overflow: "visible" },
  mono: { fontFamily: tokens.fontFamilyMonospace, color: tokens.colorNeutralForeground3 },
  warning: { color: tokens.colorPaletteDarkOrangeForeground1 },
  alert: { color: tokens.colorPaletteRedForeground1 },
  thumb: {
    width: `${CARD_ITEM_THUMB_WIDTH_PX}px`,
    aspectRatio: "16 / 10",
    backgroundSize: "cover",
    backgroundPosition: "center top",
    backgroundRepeat: "no-repeat",
    backgroundColor: tokens.colorNeutralBackground3,
    borderRadius: tokens.borderRadiusSmall,
    border: `${CARD_ITEM_BORDER_PX}px solid ${tokens.colorNeutralStroke2}`,
    boxSizing: "border-box",
  },
  progress: {
    display: "flex",
    alignItems: "center",
    columnGap: tokens.spacingHorizontalXS,
  },
  progressBar: { width: `${CARD_ITEM_PROGRESS_WIDTH_PX}px` },
  // Progress toward a release: the trophy roles' track and fill (#701), whatever
  // the share, in place of the checklist's brand and success.
  releaseTrack: { backgroundColor: roleTokens.progressTrack },
  releaseFill: { backgroundColor: roleTokens.progressFill },
});

/** A badge, as data: the item draws it small. */
export interface BadgeSpec {
  label: string;
  color?:
    "brand" | "danger" | "important" | "informative" | "severe" | "subtle" | "success" | "warning";
  appearance?: "filled" | "ghost" | "outline" | "tint";
  shape?: "circular" | "rounded";
  /** A small icon before the word. */
  glyph?: ReactElement;
  /** What the badge's short word stands for, as the element's native title. */
  title?: string;
}

/** A piece of text in the meta band. */
export interface MetaText {
  text: string;
  /** What a short word stands for, as the element's native title. */
  title?: string;
  /** May shrink and show an ellipsis, such as a file name. */
  shrink?: boolean;
  /** `warning` is a note, `alert` is announced. */
  tone?: "warning" | "alert";
  /** Fixed-width digits, such as a time. */
  mono?: boolean;
}

/** One thing in the meta band: a badge or a piece of text. */
export type MetaItem = { badge: BadgeSpec } | MetaText;

/** A small picture at the start of the meta band. */
export interface ThumbSpec {
  url: string;
  label: string;
}

/** The one exposed action: Open, from the row vocabulary. */
export type PrimaryAction = CardAction;
/** Any other action, in the `...` menu, from the row vocabulary. */
export type MenuAction = CardAction;

/** A card's checklist bar, in words: its native title, and its accessible name -- after
 *  the card's title in a list, where every row has one. */
export const checklistProgressWords = (done: number, total: number): string =>
  `${done} of ${total} checklist ${total === 1 ? "item" : "items"} completed`;

/** A bar in the meta band: how much of something is done. */
export interface ProgressSpec {
  done: number;
  total: number;
  /** What the bar counts, in words ("5 of 8 closed"): the bar's native title, and its
   *  accessible name after the item's title. Left out, a checklist's words. */
  label?: string;
  /** `release`: progress toward a release, drawn in the trophy roles' track and fill, and
   *  counted in words beside it ("5 of 8"). Left out, a checklist's: brand, and success once
   *  every item is done, counted "5/8". */
  tone?: "release";
}

/** A `compact` item: the title line and the meta band. It has no description:
 *  a panel whose items have one is a `full` panel. */
export interface CompactItemData {
  /** Stable among the panel's items; the position on the page when left out. */
  id?: string;
  title: string;
  /** Status badges, beside the title. */
  badges?: BadgeSpec[];
  /** The meta band: the kind badge, a hash, a file name. */
  meta?: MetaItem[];
  thumb?: ThumbSpec;
  /** Progress, drawn as a bar and `done/total` in the meta band; nothing when `total` is 0. */
  progress?: ProgressSpec;
  /** Exactly one exposed action. */
  primary: PrimaryAction;
  /** Every other action. */
  menu?: MenuAction[];
  /** The `...` menu's accessible name is "Actions for <name>"; the title when left out. */
  name?: string;
  /** A write on this item is running. */
  busy?: boolean;
  // No href, no link and no onClick on the title: it is plain text.
  // No density: the panel chooses it for every item.
}

/** What a list panel's `item` returns for one entry: data, never JSX. */
export interface CardItemData extends CompactItemData {
  /** Clamped to two lines by the item, never by the panel. */
  description?: string;
}

/** A `line` item: one band. A line that opens nothing has no action. */
export interface LineItemData {
  id?: string;
  title: string;
  description?: string;
  badges?: BadgeSpec[];
  meta?: MetaText[];
  primary?: PrimaryAction;
  menu?: MenuAction[];
  name?: string;
  /** Set, the badges come before the meta, so a column of rows lines the badges up at the left. */
  badgeFirst?: boolean;
}

/** What ListPanel adds to a line row: whether it is the open one, and the toggle. */
export interface LineItemOpen {
  open: boolean;
  /** Called with the next state: true to open this row, false to close it. */
  onOpenChange: (open: boolean) => void;
}

function ItemBadge({ spec }: { spec: BadgeSpec }) {
  return (
    <Badge
      size="small"
      appearance={spec.appearance ?? "tint"}
      color={spec.color ?? "informative"}
      shape={spec.shape}
      icon={spec.glyph}
      title={spec.title}
    >
      {spec.label}
    </Badge>
  );
}

function ItemMetaText({ item }: { item: MetaText }) {
  const styles = useStyles();
  return (
    <Caption1
      className={mergeClasses(
        item.mono && styles.mono,
        item.tone === "warning" && styles.warning,
        item.tone === "alert" && styles.alert,
      )}
      data-row-meta-text={item.shrink || item.tone ? "" : undefined}
      role={item.tone === "alert" ? "alert" : item.tone === "warning" ? "note" : undefined}
      title={item.title}
    >
      {item.text}
    </Caption1>
  );
}

function ItemControls({
  title,
  name,
  primary,
  menu,
  busy,
}: {
  title: string;
  name?: string;
  primary?: PrimaryAction;
  menu?: MenuAction[];
  busy?: boolean;
}) {
  const styles = useStyles();
  if (!primary && !menu?.length) return null;
  return (
    <div className={styles.controls} data-row-controls>
      <CardActions
        primaryAction={primary}
        menuLabel={`Actions for ${name ?? title}`}
        secondaryActions={menu}
        busy={busy}
      />
    </div>
  );
}

function Bands({ data, description }: { data: CompactItemData; description?: string | null }) {
  const styles = useStyles();
  const { title, badges, meta, thumb, progress } = data;
  return (
    <div
      className={mergeClasses(styles.item, description === null ? styles.compact : styles.full)}
      data-card-item=""
      data-density={description === null ? "compact" : "full"}
    >
      <div className={styles.titleLine}>
        <div className={styles.head} data-row-text>
          <Body1 className={styles.title}>
            <strong>{title}</strong>
          </Body1>
          {badges?.length ? (
            <span className={styles.badges}>
              {badges.map((b) => (
                <ItemBadge key={b.label} spec={b} />
              ))}
            </span>
          ) : null}
        </div>
        <ItemControls
          title={title}
          name={data.name}
          primary={data.primary}
          menu={data.menu}
          busy={data.busy}
        />
      </div>
      {description === null ? null : (
        <Caption1 className={styles.description} data-row-description>
          {description ?? ""}
        </Caption1>
      )}
      <div className={styles.meta} data-row-meta>
        {thumb ? (
          <div
            className={styles.thumb}
            role="img"
            aria-label={thumb.label}
            data-cover-thumb=""
            style={{ backgroundImage: `url(${JSON.stringify(thumb.url)})` }}
          />
        ) : null}
        {progress && progress.total > 0 ? (
          <span
            className={styles.progress}
            data-row-progress
            title={progress.label ?? checklistProgressWords(progress.done, progress.total)}
          >
            <ProgressBar
              className={mergeClasses(
                styles.progressBar,
                progress.tone === "release" && styles.releaseTrack,
              )}
              bar={progress.tone === "release" ? { className: styles.releaseFill } : undefined}
              value={progress.done / progress.total}
              thickness="large"
              color={progress.done === progress.total ? "success" : "brand"}
              aria-label={`${title}: ${progress.label ?? checklistProgressWords(progress.done, progress.total)}`}
            />
            <Caption1>
              {progress.tone === "release"
                ? `${progress.done} of ${progress.total}`
                : `${progress.done}/${progress.total}`}
            </Caption1>
          </span>
        ) : null}
        {meta?.map((m, i) =>
          "badge" in m ? (
            <ItemBadge key={`b${i}`} spec={m.badge} />
          ) : (
            <ItemMetaText key={`t${i}`} item={m} />
          ),
        )}
      </div>
    </div>
  );
}

export interface CardItemProps {
  data: CardItemData;
}

/** A `full` item: three bands. The description band stays, empty, when there is none. */
export function CardItem({ data }: CardItemProps) {
  return <Bands data={data} description={data.description} />;
}

export interface CompactItemProps {
  data: CompactItemData;
}

/** A `compact` item: the title line and the meta band, and no description band. */
export function CompactItem({ data }: CompactItemProps) {
  return <Bands data={data} description={null} />;
}

export interface LineItemProps {
  data: LineItemData;
  /** Given, a row whose text is cut off can be opened in place; the list holds which one is open. */
  disclosure?: LineItemOpen;
}

export function LineItem({ data, disclosure }: LineItemProps) {
  const styles = useStyles();
  const { title, description, badges, meta } = data;
  const textRef = useRef<HTMLElement>(null);
  const [cutOff, setCutOff] = useState(false);
  const open = disclosure?.open === true;
  // Is the text cut off? Asked of the element when its text changes and
  // whenever it resizes. Not asked while the row is open: its text is wrapped
  // then, and nothing is cut off, but the row must stay a button to be closed.
  const hasDisclosure = disclosure != null;
  useLayoutEffect(() => {
    const el = textRef.current;
    if (!el || !hasDisclosure || open) return;
    // One px of slack: Chromium rounds a subpixel width up on one side.
    const measure = () => setCutOff(el.scrollWidth > el.clientWidth + 1);
    measure();
    if (typeof ResizeObserver === "undefined") return;
    const observer = new ResizeObserver(measure);
    observer.observe(el);
    return () => observer.disconnect();
  }, [hasDisclosure, open, title, description]);
  const expandable = hasDisclosure && (cutOff || open);
  const toggle = (byMouse: boolean) => {
    // A drag that selected some of the text is not a click to close it. Only a
    // mouse click is held to that; Enter and Space always toggle.
    if (byMouse && open && (window.getSelection?.()?.toString() ?? "") !== "") return;
    disclosure?.onOpenChange(!open);
  };
  const onKeyDown = (e: KeyboardEvent) => {
    if (e.key === "Enter" || e.key === " ") {
      e.preventDefault();
      if (!e.repeat) toggle(false);
    }
  };
  // Escape closes the open row from anywhere in it, its action button included.
  const onRowKeyDown = (e: KeyboardEvent) => {
    if (e.key === "Escape" && open) {
      e.stopPropagation();
      disclosure?.onOpenChange(false);
    }
  };
  return (
    <div
      className={mergeClasses(
        styles.item,
        styles.line,
        open && styles.lineOpen,
        expandable && styles.lineExpandable,
      )}
      data-card-item=""
      data-density="line"
      onKeyDown={disclosure ? onRowKeyDown : undefined}
    >
      {data.badgeFirst ? (
        <>
          {badges?.length ? (
            <span className={styles.badges}>
              {badges.map((b) => (
                <ItemBadge key={b.label} spec={b} />
              ))}
            </span>
          ) : null}
          {meta?.length ? (
            <span className={mergeClasses(styles.meta, styles.lineMeta)} data-row-meta>
              {meta.map((m, i) => (
                <ItemMetaText key={i} item={m} />
              ))}
            </span>
          ) : null}
        </>
      ) : (
        <>
          {meta?.length ? (
            <span className={mergeClasses(styles.meta, styles.lineMeta)} data-row-meta>
              {meta.map((m, i) => (
                <ItemMetaText key={i} item={m} />
              ))}
            </span>
          ) : null}
          {badges?.length ? (
            <span className={styles.badges}>
              {badges.map((b) => (
                <ItemBadge key={b.label} spec={b} />
              ))}
            </span>
          ) : null}
        </>
      )}
      <Text
        size={200}
        ref={textRef}
        className={mergeClasses(
          styles.lineText,
          expandable && styles.lineTextButton,
          open && styles.lineTextOpen,
        )}
        data-row-text
        {...(expandable
          ? {
              role: "button",
              tabIndex: 0,
              "aria-expanded": open,
              onClick: () => toggle(true),
              onKeyDown,
            }
          : {})}
      >
        <strong>{title}</strong>
        {description ? ` ${description}` : ""}
      </Text>
      {expandable ? (
        <span
          className={mergeClasses(styles.lineChevron, open && styles.lineChevronOpen)}
          aria-hidden="true"
          data-row-chevron={open ? "open" : "closed"}
        >
          <ChevronRightRegular />
        </span>
      ) : null}
      <ItemControls title={title} name={data.name} primary={data.primary} menu={data.menu} />
    </div>
  );
}
