import { useMemo } from "react";
import { Badge, makeStyles, tokens } from "@fluentui/react-components";
import { FilterBadge } from "../../shared/FilterBadge";
import { getProjectTag } from "./repoTags";
import { useGetEnvQuery } from "../../shell/api";
import { useGetStatusQuery } from "./api.ado";
import { linkRowOf, showLinkRow, showTypeRow, typeRowOf } from "./promptFilters";
import type { DrawerSection } from "./homeTabs";
import { DesignKindRow, DocsFolderRow } from "./DocFilterRows";
import { useDesignFilters, useDocsFilters } from "./docFilters";
import { activeFilterCount } from "./filterCount";
import { CARD_SEARCH_HINT } from "./axisOptions";

// A GitHub Space's Board, Design and Docs: the rows their filters always had, drawn in
// the search-and-filters bar's one slot (PageFilterBar.tsx). Every other tab's filters
// are AXES the bar draws itself (FocusFilterBar.tsx, CardFilterBar.tsx).
const useStyles = makeStyles({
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

/** The rows a tab's filters hold below its search -- the card filters, the repo row,
 *  Design's kind and Docs' folder. The GitHub Space's search-and-filters bar puts them in
 *  its panel's one slot. */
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
  /** Which sections this tab's filters hold (`drawerSections` in
   *  homeTabs.ts). Absent is the card rows and the repo row. */
  sections?: DrawerSection[];
}

const CARD_SECTIONS: DrawerSection[] = ["search", "cards", "ado"];

/** The search a tab's bar holds. Design and Docs each keep their own text: it is theirs
 *  alone, so words typed on another tab never hide a design note behind a closed panel.
 *  Every other tab searches the shell's filter text. */
export function useTabSearch(
  sections: DrawerSection[],
  value: string,
  onChange: (value: string) => void,
): { value: string; set: (value: string) => void; hint: string } {
  const design = useDesignFilters();
  const docs = useDocsFilters();
  if (sections.includes("kind")) return { value: design.text, set: design.setText, hint: "Title" };
  if (sections.includes("folder"))
    return { value: docs.text, set: docs.setText, hint: "Title or path" };
  return { value, set: onChange, hint: CARD_SEARCH_HINT };
}

/** How many of a tab's slot choices are in force -- filterCount.ts's one rule, fed.
 *  `searchOnToolbar`: the search is on the bar's toolbar, so it is not counted. */
export function useSlotCount(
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
  sections = CARD_SECTIONS,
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
