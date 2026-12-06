import { useState, useMemo } from "react";
import { Badge, SearchBox, Button, Tooltip, makeStyles, tokens } from "@fluentui/react-components";
import { FilterRegular } from "@fluentui/react-icons";
import { FilterBadge } from "../../shared/FilterBadge";
import { getProjectTag } from "./repoTags";
import { useGetEnvQuery } from "../../shell/api";
import { useGetStatusQuery } from "./api.ado";
import { linkRowOf, showLinkRow, showTypeRow, typeRowOf } from "./promptFilters";
import type { DrawerSection } from "./homeTabs";
import { DesignKindRow, DocsFolderRow } from "./DocFilterRows";
import { useDesignFilters, useDocsFilters } from "./docFilters";
import { activeFilterCount } from "./filterCount";
import { FiltersLabel } from "../../shared/FilterBar";
import { NO_FILTERS } from "../../shared/filterAxes";

const useStyles = makeStyles({
  // No margin: the space under the drawer is the tab strip's wrapper
  // (TabRows), which owns the space around Home's tabs.
  root: {},
  toggle: {
    display: "flex",
    justifyContent: "flex-end",
  },
  panel: {
    display: "grid",
    transitionProperty: "grid-template-rows, opacity",
    transitionTimingFunction: tokens.curveEasyEase,
    transitionDuration: tokens.durationNormal,
  },
  panelOpen: {
    gridTemplateRows: "1fr",
    opacity: 1,
    paddingTop: tokens.spacingVerticalM,
    paddingBottom: tokens.spacingVerticalS,
  },
  panelClosed: {
    gridTemplateRows: "0fr",
    opacity: 0,
  },
  panelInner: {
    overflow: "hidden",
  },
  searchRow: {
    display: "flex",
    justifyContent: "center",
    gap: tokens.spacingHorizontalM,
    alignItems: "center",
    marginBottom: tokens.spacingVerticalM,
  },
  searchBox: {
    width: "300px",
  },
  repoRow: {
    display: "flex",
    gap: tokens.spacingHorizontalS,
    flexWrap: "wrap",
    justifyContent: "center",
    marginBottom: tokens.spacingVerticalS,
  },
  stateRow: {
    display: "flex",
    gap: tokens.spacingHorizontalS,
    flexWrap: "wrap",
    justifyContent: "center",
  },
  typeRow: {
    display: "flex",
    gap: tokens.spacingHorizontalS,
    flexWrap: "wrap",
    justifyContent: "center",
    marginBottom: tokens.spacingVerticalS,
  },
  tagBadge: {
    fontWeight: tokens.fontWeightSemibold,
    fontSize: tokens.fontSizeBase100,
    letterSpacing: "0.5px",
  },
});

/** The rows a tab's drawer holds below its search -- the card filters, the repo row,
 *  Design's kind and Docs' folder. The Focus drawer draws them under its search; the
 *  GitHub Space's search-and-filters bar puts them in its panel's one slot, unchanged. */
export interface FilterRowsProps {
  activeRepo: string | null;
  onRepoChange: (repo: string | null) => void;
  stateFilter: string;
  onStateChange: (value: string) => void;
  stateOptions: string[];
  /** What a state is CALLED here -- the org's lane name; the value stays the contract's word. */
  stateLabel?: (state: string) => string;
  /** A card type, "Untyped", or "All". */
  typeFilter: string;
  onTypeChange: (type: string) => void;
  /** "Linked", "Custom", or "All". Optional, so a caller that predates
   *  the row gets All and no row. */
  linkFilter?: string;
  onLinkChange?: (link: string) => void;
  /** Which sections this tab's drawer holds (`drawerSections` in
   *  homeTabs.ts). Absent is the card drawer as it always was. */
  sections?: DrawerSection[];
}

interface FilterDrawerProps extends FilterRowsProps {
  value: string;
  onChange: (value: string) => void;
}

const CARD_DRAWER: DrawerSection[] = ["search", "cards", "ado"];

// The words the toggle and its tooltip say are the shared frame's (shared/filterAxes.ts),
// so this drawer and the search-and-filters bar can never say two different things.
export { FILTERS_ACTIVE, FILTERS_LABEL, NO_FILTERS } from "../../shared/filterAxes";

/** The search a tab's drawer holds. Design and Docs each keep their own text: it is theirs
 *  alone, so words typed on another tab never hide a design note behind a closed drawer.
 *  Every other tab searches the shell's filter text. */
export function useDrawerSearch(
  sections: DrawerSection[],
  value: string,
  onChange: (value: string) => void,
): { value: string; set: (value: string) => void; hint: string } {
  const design = useDesignFilters();
  const docs = useDocsFilters();
  if (sections.includes("kind")) return { value: design.text, set: design.setText, hint: "Title" };
  if (sections.includes("folder"))
    return { value: docs.text, set: docs.setText, hint: "Title or path" };
  return { value, set: onChange, hint: "Card id, title or file" };
}

/** How many of a drawer tab's choices are in force -- filterCount.ts's one rule, fed.
 *  `searchOnToolbar`: the search is on the bar's toolbar, so it is not counted. */
export function useDrawerCount(
  props: Pick<FilterRowsProps, "activeRepo" | "stateFilter" | "typeFilter" | "linkFilter">,
  sections: DrawerSection[],
  text: string,
  searchOnToolbar = false,
): number {
  const design = useDesignFilters();
  const docs = useDocsFilters();
  return activeFilterCount({
    sections,
    text,
    typeFilter: props.typeFilter,
    linkFilter: props.linkFilter ?? "All",
    stateFilter: props.stateFilter,
    activeRepo: props.activeRepo,
    designKind: design.kind,
    docsFolder: docs.folder,
    searchOnToolbar,
  });
}

export function FilterRows({
  activeRepo,
  onRepoChange,
  stateFilter,
  onStateChange,
  stateOptions,
  stateLabel = (s) => s,
  typeFilter,
  onTypeChange,
  linkFilter = "All",
  onLinkChange,
  sections = CARD_DRAWER,
}: FilterRowsProps) {
  const styles = useStyles();
  const has = (s: DrawerSection) => sections.includes(s);
  const { data: env } = useGetEnvQuery();
  // The type row is counted from the CARDS -- the same /api/status the list
  // and the board read, so the badges are what is on screen and move when it
  // does. (The repo row below counts configuration, and its numbers never
  // move.)
  const { data: status } = useGetStatusQuery();
  const typeRow = useMemo(
    () => typeRowOf(status?.prompts ?? [], env?.cardTypes ?? [], typeFilter),
    [status?.prompts, env?.cardTypes, typeFilter],
  );
  const cardCount = status?.prompts.length ?? 0;
  const stateCounts = useMemo(() => {
    const counts: Record<string, number> = {};
    for (const p of status?.prompts ?? []) counts[p.status] = (counts[p.status] ?? 0) + 1;
    return counts;
  }, [status?.prompts]);
  // Linked or custom, counted from the same cards. Drawn only in a MIXED
  // Space -- see showLinkRow for why an all-custom Space grows no control.
  const linkRow = useMemo(() => linkRowOf(status?.prompts ?? []), [status?.prompts]);
  const linkRowShown = !!onLinkChange && showLinkRow(status?.prompts ?? [], linkFilter);

  const projects = useMemo(() => {
    const seen = new Set<string>();
    return (env?.config?.projects ?? []).filter((p) => {
      if (seen.has(p.name)) return false;
      seen.add(p.name);
      return true;
    });
  }, [env?.config?.projects]);

  const repoCounts = useMemo(() => {
    const counts: Record<string, number> = {};
    for (const p of env?.config?.projects ?? []) {
      counts[p.name] = (counts[p.name] ?? 0) + 1;
    }
    return counts;
  }, [env?.config?.projects]);

  const totalCount = Object.values(repoCounts).reduce((s, c) => s + c, 0);

  return (
    <>
      {/* Design's kind and Docs' folder: chip rows, like every
          other axis here -- one control kind, not a second one. */}
      {has("kind") && <DesignKindRow />}
      {has("folder") && <DocsFolderRow />}
      {/* Type is a coarse cut, not a way to find one card: the measured
          payoff is "hide the half that are Bugs". Text finds one card. A
          card whose heading names no configured type is "Untyped", its own
          badge and inside All. Only an active badge ever hides a card.
          The row reaches My Work (a work item's type, read through the
          same configured table) and PR Comments (each row's card's type)
          as well; My Pull Requests is left out, because a pull request
          has no type (promptFilters.ts, MyPRs.tsx). */}
      {has("cards") && showTypeRow(cardCount, typeFilter) && (
        <div className={styles.typeRow} role="radiogroup" aria-label="Card type">
          <FilterBadge
            label="All"
            count={cardCount}
            active={typeFilter === "All"}
            onClick={() => onTypeChange("All")}
          />
          {typeRow.map((t) => (
            <FilterBadge
              key={t.label}
              label={t.label}
              count={t.count}
              active={typeFilter === t.label}
              onClick={() => onTypeChange(typeFilter === t.label ? "All" : t.label)}
            />
          ))}
        </div>
      )}
      {/* Linked or custom: does a tracker's ledger stand behind the card?.
         From the card's own tracker link, never from the Space --
          so it never cares WHICH tracker; the card's gh / ado badge
          answers that. */}
      {has("cards") && linkRowShown && onLinkChange && (
        <div className={styles.typeRow} role="radiogroup" aria-label="Tracker link">
          <FilterBadge
            label="All"
            count={cardCount}
            active={linkFilter === "All"}
            onClick={() => onLinkChange("All")}
          />
          <FilterBadge
            label="Linked"
            count={linkRow.linked}
            active={linkFilter === "Linked"}
            onClick={() => onLinkChange(linkFilter === "Linked" ? "All" : "Linked")}
          />
          <FilterBadge
            label="Custom"
            count={linkRow.custom}
            active={linkFilter === "Custom"}
            onClick={() => onLinkChange(linkFilter === "Custom" ? "All" : "Custom")}
          />
        </div>
      )}
      {/* THE RULE: the repo row appears only when the org declares projects
          -- an Azure DevOps org. A card with no ADO repo is never hidden
          by it: it stays in view under every project. */}
      {has("ado") && projects.length > 0 && (
        <div className={styles.repoRow}>
          <FilterBadge
            label="All"
            count={totalCount}
            active={activeRepo === null}
            onClick={() => onRepoChange(null)}
          />
          {projects.map((p) => (
            <FilterBadge
              key={p.name}
              label={p.name}
              count={repoCounts[p.name] ?? 0}
              active={activeRepo === p.name}
              onClick={() => onRepoChange(activeRepo === p.name ? null : p.name)}
            >
              <Badge
                className={styles.tagBadge}
                appearance="outline"
                color="informative"
                size="small"
              >
                {getProjectTag(p.name)}
              </Badge>
            </FilterBadge>
          ))}
        </div>
      )}
      {has("cards") && stateOptions.length > 1 && (
        <div className={styles.stateRow}>
          <FilterBadge
            label="All"
            count={cardCount}
            active={stateFilter === "All"}
            onClick={() => onStateChange("All")}
          />
          {stateOptions
            .filter((s) => s !== "All")
            .map((s) => (
              <FilterBadge
                key={s}
                label={stateLabel(s)}
                count={stateCounts[s] ?? 0}
                active={stateFilter === s}
                onClick={() => onStateChange(stateFilter === s ? "All" : s)}
              />
            ))}
        </div>
      )}
    </>
  );
}

export function FilterDrawer({ value, onChange, ...rows }: FilterDrawerProps) {
  const styles = useStyles();
  const [open, setOpen] = useState(false);
  const sections = rows.sections ?? CARD_DRAWER;
  // The toolbar slot is drawn on EVERY tab of the strip: a tab with no
  // sections keeps the same control, in the same place and size, disabled.
  const none = sections.length === 0;
  const text = useDrawerSearch(sections, value, onChange);
  const panelOpen = open && !none;
  const activeCount = useDrawerCount(rows, sections, text.value);

  return (
    <div className={styles.root}>
      <div className={styles.toggle}>
        {/* disabledFocusable, not disabled: the button stays in the tab order
            and keeps aria-disabled, so the tooltip is reachable by keyboard
            and read by a screen reader; the click does nothing. */}
        <Tooltip content={NO_FILTERS} relationship="description" visible={none ? undefined : false}>
          <Button
            appearance="subtle"
            icon={<FilterRegular />}
            onClick={() => setOpen((o) => !o)}
            aria-expanded={none ? undefined : open}
            aria-controls={none ? undefined : "filter-panel"}
            disabledFocusable={none}
            data-filter-count={none ? undefined : activeCount}
          >
            {/* The name is built from the content: "Filters 2 active" (FiltersLabel). */}
            <FiltersLabel count={none ? 0 : activeCount} />
          </Button>
        </Tooltip>
      </div>
      <div
        id="filter-panel"
        role="region"
        className={`${styles.panel} ${panelOpen ? styles.panelOpen : styles.panelClosed}`}
        // Closed, the panel is only collapsed to nothing, so its controls would
        // still take focus and be read aloud. inert takes them out of the tab
        // order and the accessibility tree and leaves the transition alone.
        inert={!panelOpen}
      >
        <div className={styles.panelInner}>
          <div className={styles.searchRow}>
            {/* Dual entry: an exact card id, or words from the title or the
                file, in any order (promptFilters.ts). It said "Work Item ID",
                which is Azure DevOps's name for a box that matches four
                other things. */}
            <SearchBox
              className={styles.searchBox}
              placeholder={text.hint}
              value={text.value}
              onChange={(_e, data) => text.set(data.value)}
            />
          </div>
          <FilterRows {...rows} sections={sections} />
        </div>
      </div>
    </div>
  );
}
