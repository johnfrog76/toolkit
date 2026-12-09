import { useEffect, useId, useRef, useState } from "react";
import type { ReactNode } from "react";
import {
  Button,
  SearchBox,
  Tag,
  TagGroup,
  Tooltip,
  makeStyles,
  mergeClasses,
  tokens,
  useFocusFinders,
} from "@fluentui/react-components";
import {
  ChevronDownRegular,
  ChevronUpRegular,
  DismissRegular,
  FilterRegular,
} from "@fluentui/react-icons";
import { Escape } from "@fluentui/keyboard-keys";
import { FilterBadge, FilterBadgeGroup } from "./FilterBadge";
import { cardBorder, cardSurface } from "./cardSurface";
import { chipToken } from "../shell/themeList";
import { PANEL_GRID_MIN_WIDTH_PX } from "../shell/panelHeight";
import { FILTERS_ACTIVE, FILTERS_LABEL, NO_FILTERS, activeChips, axisValue } from "./filterAxes";
import type { FilterAxis } from "./filterAxes";

const useStyles = makeStyles({
  // On a wide page the bar has more room below it than inside it, so the search row and
  // its drawer read as their own group, set off from the tabs. Nothing inside moves.
  root: {
    display: "flex",
    flexDirection: "column",
    [`@media (min-width: ${PANEL_GRID_MIN_WIDTH_PX}px)`]: {
      paddingBottom: tokens.spacingVerticalL,
    },
  },
  // One row: the search, the button, then the active chips. The chips are one flex item
  // that never shrinks, so when the width runs out the whole group wraps to a row of its
  // own -- the search and the button never move or resize.
  toolbar: {
    display: "flex",
    flexWrap: "wrap",
    alignItems: "center",
    columnGap: tokens.spacingHorizontalS,
    rowGap: tokens.spacingVerticalS,
  },
  search: { width: "360px", maxWidth: "100%", flexShrink: 0 },
  filtersButton: { flexShrink: 0 },
  chevron: { marginLeft: tokens.spacingHorizontalXS, verticalAlign: "middle" },
  active: {
    display: "flex",
    flexWrap: "wrap",
    alignItems: "center",
    columnGap: tokens.spacingHorizontalS,
    rowGap: tokens.spacingVerticalS,
    flexGrow: 0,
    flexShrink: 0,
    maxWidth: "100%",
  },
  tagGroup: { flexWrap: "wrap", columnGap: tokens.spacingHorizontalS },
  // The active chip: a pill whose edge is the selected chips' own fill, so the summary on
  // the toolbar visibly belongs to the choices in the panel.
  tag: {
    height: "24px",
    borderRadius: tokens.borderRadiusCircular,
    backgroundColor: tokens.colorBrandBackground2,
    color: tokens.colorBrandForeground2,
    fontSize: tokens.fontSizeBase200,
    ...cardBorder("1px"),
    borderTopColor: `var(--${chipToken("tabColorOne")})`,
    borderRightColor: `var(--${chipToken("tabColorOne")})`,
    borderBottomColor: `var(--${chipToken("tabColorOne")})`,
    borderLeftColor: `var(--${chipToken("tabColorOne")})`,
  },
  clearAll: {
    color: tokens.colorBrandForeground2,
    minWidth: 0,
    ":hover": { color: tokens.colorBrandForeground2 },
    ":hover:active": { color: tokens.colorBrandForeground2 },
  },
  // The count of filters in force, after the word: a round brand badge, drawn only while
  // there is one.
  count: {
    display: "inline-flex",
    alignItems: "center",
    justifyContent: "center",
    minWidth: "16px",
    height: "16px",
    paddingLeft: tokens.spacingHorizontalXXS,
    paddingRight: tokens.spacingHorizontalXXS,
    boxSizing: "border-box",
    borderRadius: tokens.borderRadiusCircular,
    backgroundColor: tokens.colorBrandBackground,
    color: tokens.colorNeutralForegroundOnBrand,
    fontSize: tokens.fontSizeBase100,
    fontWeight: tokens.fontWeightSemibold,
    lineHeight: tokens.lineHeightBase100,
  },
  // Visually hidden, still read: the word after the count.
  srOnly: {
    position: "absolute",
    width: "1px",
    height: "1px",
    padding: 0,
    margin: "-1px",
    overflow: "hidden",
    clip: "rect(0, 0, 0, 0)",
    whiteSpace: "nowrap",
    border: 0,
  },
  // The panel: a card with the list card's own surface and edge, under the toolbar and
  // pushing what follows down -- never over it, so a choice shows in the list at once.
  panel: {
    position: "relative",
    marginTop: tokens.spacingVerticalM,
    padding: `${tokens.spacingVerticalL} ${tokens.spacingHorizontalL}`,
    ...cardSurface,
    ...cardBorder("1px"),
    borderRadius: tokens.borderRadiusMedium,
  },
  close: {
    position: "absolute",
    top: tokens.spacingVerticalS,
    right: tokens.spacingHorizontalS,
  },
  // A fixed label column, then the chips, so a wrapped line starts under the first chip;
  // 48 px kept clear on the right so no chip runs under Close.
  grid: {
    display: "grid",
    gridTemplateColumns: "80px minmax(0, 1fr)",
    columnGap: tokens.spacingHorizontalM,
    rowGap: tokens.spacingVerticalM,
    alignItems: "start",
    paddingRight: "48px",
  },
  label: {
    color: tokens.colorNeutralForeground3,
    fontSize: tokens.fontSizeBase200,
    lineHeight: tokens.lineHeightBase200,
    // Level with the first line of chips: a chip's own vertical padding and edge.
    paddingTop: `calc(${tokens.spacingVerticalXS} + 1px)`,
  },
  chips: {
    display: "flex",
    flexWrap: "wrap",
    columnGap: tokens.spacingHorizontalS,
    rowGap: tokens.spacingVerticalS,
    minWidth: 0,
  },
  // The slot, under the grid when there is one: a page's rows that are not axes yet.
  slot: { paddingRight: "48px" },
  slotAfterGrid: { marginTop: tokens.spacingVerticalM },
});

/** Moves the focus to the page's Filters button -- for a control that sets a choice and
 *  then goes (an empty state's "Show all"), so the focus is never lost to the page. On the
 *  next frame, once the control is gone. A page with no bar leaves the focus where it is. */
export function focusFilterButton(): void {
  requestAnimationFrame(() => {
    document.querySelector<HTMLButtonElement>("[data-filter-bar] [data-filter-button]")?.focus();
  });
}

/** What the Filters button says: the word, then -- while n > 0 -- the count, and a word only
 *  a screen reader hears, so the button is named "Filters 2 active". One inline span, so the
 *  spaces between the parts are real text. */
export interface FiltersLabelProps {
  /** The choices in force; at 0 the word stands alone. */
  count: number;
}

export function FiltersLabel({ count }: FiltersLabelProps) {
  const styles = useStyles();
  return (
    <span>
      {FILTERS_LABEL}
      {count > 0 ? (
        <>
          {" "}
          <span className={styles.count} data-filter-count-badge="">
            {count}
          </span>{" "}
          <span className={styles.srOnly}>{FILTERS_ACTIVE}</span>
        </>
      ) : null}
    </span>
  );
}

export interface FilterBarProps {
  /** The search box: its text, its change, and the words it shows while empty. */
  search: {
    value: string;
    onChange: (value: string) => void;
    placeholder: string;
    /** A tab with nothing to search: the box stays, in its place and size, disabled, and
     *  says "No filters on this tab" -- so words typed there can never narrow another tab. */
    disabled?: boolean;
  };
  /** The page's filters as data. Each is a radio group in the panel and, off its default, a
   *  chip on the toolbar; the count on Filters is worked out from them. */
  axes?: readonly FilterAxis[];
  /** Each axis's value by key; an axis with none is at its default. */
  values?: Readonly<Record<string, string>>;
  /** One axis to a value: a radio in the panel, or a chip's ×, which passes the default. An
   *  arrow key's choice that continues a run of arrows in a group passes `{ replace: true }`:
   *  it takes the place of the entry the run's first choice pushed, so a run is one Back step. */
  onAxisChange?: (key: string, value: string, options?: { replace?: boolean }) => void;
  /** Every axis to its default and the search emptied. Without it there is no Clear all. */
  onClearAll?: () => void;
  /** Whether a choice off its default is drawn as a chip on the toolbar. Left out, it is: a
   *  page whose axes have no chips yet passes false, and the axes stay in the panel alone. */
  chips?: boolean;
  /** The count on Filters, for a page whose filters are its slot rather than axes. Left out,
   *  the count is the axes off their default -- one per chip. The search is not counted. */
  activeCount?: number;
  /** One slot in the panel for anything that is not an axis. */
  children?: ReactNode;
}

/**
 * The search-and-filters frame a collection page leads with: a search box, a Filters
 * button, the active choices as removable chips with Clear all, and -- opened by the
 * button -- a card holding each axis as a labelled radio group. Whether the panel is open
 * is the frame's own state; the choices are the page's (in the address, useUrlFilters).
 * With no axes and no slot the button stays, disabled but focusable, with a tooltip.
 */
export function FilterBar({
  search,
  axes = [],
  values = {},
  onAxisChange,
  onClearAll,
  chips: drawChips = true,
  activeCount,
  children,
}: FilterBarProps) {
  const styles = useStyles();
  const [open, setOpen] = useState(false);
  const button = useRef<HTMLButtonElement>(null);
  const panelId = useId();
  const labelId = useId();
  const none = axes.length === 0 && !children;
  const panelOpen = open && !none;
  const chips = drawChips ? activeChips(axes, values) : [];
  // The search is on the toolbar showing its own words, so it is never counted: n is the
  // choices off their default, one per chip.
  const count = activeCount ?? activeChips(axes, values).length;
  // The chips row is the axes' alone; Clear all is offered while anything is in force,
  // the search included, because it empties the search too.
  const showActive =
    axes.length > 0 && (chips.length > 0 || (!!onClearAll && search.value.trim() !== ""));

  const panel = useRef<HTMLDivElement>(null);
  const grid = useRef<HTMLDivElement>(null);
  const slot = useRef<HTMLDivElement>(null);
  const { findFirstFocusable } = useFocusFinders();
  // Opened from the toggle (a click, or Enter or Space on it), the panel takes the focus to
  // its first filter: the first chip, else the first control in a page's slot, else Close.
  // Fluent's focus finder walks each part by its own tab-order rules, skipping disabled and
  // hidden controls. Only on that opening, never on a render while it is already open.
  const focusOnOpen = useRef(false);
  useEffect(() => {
    if (!panelOpen || !focusOnOpen.current) return;
    focusOnOpen.current = false;
    const first =
      (grid.current && findFirstFocusable(grid.current)) ||
      (slot.current && findFirstFocusable(slot.current)) ||
      (panel.current && findFirstFocusable(panel.current));
    first?.focus();
  }, [panelOpen, findFirstFocusable]);

  const close = () => {
    setOpen(false);
    button.current?.focus();
  };
  const reset = (key: string) => {
    const axis = axes.find((a) => a.key === key);
    if (axis) onAxisChange?.(key, axis.default);
    // The last chip gone takes the row with it: focus goes back to the button.
    if (chips.length === 1) button.current?.focus();
  };

  return (
    <div className={styles.root} data-filter-bar="">
      <div className={styles.toolbar} role="toolbar" aria-label="Search and filters">
        <SearchBox
          className={styles.search}
          placeholder={search.disabled ? NO_FILTERS : search.placeholder}
          aria-label={search.disabled ? NO_FILTERS : search.placeholder}
          value={search.disabled ? "" : search.value}
          disabled={search.disabled}
          onChange={(_e, d) => {
            if (!search.disabled) search.onChange(d.value);
          }}
        />
        {/* disabledFocusable, not disabled: the button stays in the tab order and keeps
            aria-disabled, so the tooltip is reachable by keyboard; the click does nothing. */}
        <Tooltip content={NO_FILTERS} relationship="description" visible={none ? undefined : false}>
          <Button
            ref={button}
            className={styles.filtersButton}
            appearance="secondary"
            icon={<FilterRegular />}
            onClick={() => {
              if (!open) focusOnOpen.current = true;
              setOpen((o) => !o);
            }}
            aria-expanded={none ? undefined : panelOpen}
            aria-controls={none ? undefined : panelId}
            disabledFocusable={none}
            data-filter-button=""
            data-filter-count={none ? undefined : count}
          >
            <FiltersLabel count={none ? 0 : count} />
            {panelOpen ? (
              <ChevronUpRegular className={styles.chevron} aria-hidden="true" data-chevron="up" />
            ) : (
              <ChevronDownRegular
                className={styles.chevron}
                aria-hidden="true"
                data-chevron="down"
              />
            )}
          </Button>
        </Tooltip>
        {showActive ? (
          <div className={styles.active} data-filter-active="">
            {chips.length > 0 ? (
              <TagGroup
                className={styles.tagGroup}
                aria-label="Filters in force"
                dismissible
                size="small"
                onDismiss={(_e, d) => reset(String(d.value))}
              >
                {chips.map((c) => (
                  <Tag
                    key={c.key}
                    value={c.key}
                    className={styles.tag}
                    shape="circular"
                    dismissible
                    dismissIcon={{ "aria-label": "remove" }}
                  >
                    {c.label}
                  </Tag>
                ))}
              </TagGroup>
            ) : null}
            {onClearAll ? (
              <Button
                className={styles.clearAll}
                appearance="transparent"
                size="small"
                onClick={() => {
                  onClearAll();
                  button.current?.focus();
                }}
              >
                Clear all
              </Button>
            ) : null}
          </div>
        ) : null}
      </div>
      <div
        ref={panel}
        id={panelId}
        role="region"
        aria-labelledby={labelId}
        className={styles.panel}
        hidden={!panelOpen}
        onKeyDown={(e) => {
          if (e.key === Escape) {
            e.stopPropagation();
            close();
          }
        }}
      >
        <span id={labelId} hidden>
          {FILTERS_LABEL}
        </span>
        <Button
          className={styles.close}
          appearance="subtle"
          icon={<DismissRegular />}
          aria-label="Close"
          onClick={close}
        />
        {axes.length > 0 ? (
          <div ref={grid} className={styles.grid}>
            {axes.map((axis) => {
              const value = axisValue(axis, values);
              const id = `${panelId}-${axis.key}`;
              return (
                <AxisRow key={axis.key} id={id} label={axis.label}>
                  <FilterBadgeGroup className={styles.chips} aria-labelledby={id}>
                    {axis.choices.map((c) => (
                      <FilterBadge
                        key={c.value}
                        label={c.label}
                        count={axis.count ? axis.count(c.value) : null}
                        active={value === c.value}
                        onClick={(how) =>
                          onAxisChange?.(
                            axis.key,
                            c.value,
                            how.continues ? { replace: true } : undefined,
                          )
                        }
                      />
                    ))}
                  </FilterBadgeGroup>
                </AxisRow>
              );
            })}
          </div>
        ) : null}
        {children ? (
          <div
            className={mergeClasses(styles.slot, axes.length > 0 && styles.slotAfterGrid)}
            ref={slot}
          >
            {children}
          </div>
        ) : null}
      </div>
    </div>
  );
}

function AxisRow({ id, label, children }: { id: string; label: string; children: ReactNode }) {
  const styles = useStyles();
  return (
    <>
      <div id={id} className={styles.label}>
        {label}
      </div>
      {children}
    </>
  );
}
