/**
 * The Design tab's kind and the Docs tab's folder, as axes of the shared bar
 * (shared/FilterBar.tsx): each a labelled row of the panel's grid, drawn like
 * every other tab's. The list under each tab reads the same choice
 * (docFilters.ts) and says what it is set to in its header.
 */
import type { FilterAxis } from "../../shared/filterAxes";
import { useGetDesignQuery, useGetDocsQuery } from "./api.ado";
import {
  ALL,
  DESIGN_KINDS,
  designMatches,
  docFolders,
  useDesignFilters,
  useDocsFilters,
} from "./docFilters";

/** One axis, the value it is at, and the change a choice in the panel makes. */
export interface DocFilterAxis {
  axis: FilterAxis;
  value: string;
  /** A choice: the one already chosen goes back to all, as it always has. */
  choose: (value: string) => void;
}

function toggle(current: string, set: (v: string) => void) {
  return (v: string) => set(v !== ALL && v === current ? ALL : v);
}

/** `drawn` false on a tab that does not draw the axis: no fetch is made for it. */
export function useDesignKindAxis(drawn: boolean): DocFilterAxis {
  const { kind, setKind } = useDesignFilters();
  // The same cache entry the Design tab reads -- no second fetch.
  const { data } = useGetDesignQuery(undefined, { skip: !drawn });
  const designs = data?.designs ?? [];
  return {
    axis: {
      key: "kind",
      label: "Kind",
      default: ALL,
      choices: [{ value: ALL, label: "any kind" }, ...DESIGN_KINDS],
      count: (v) =>
        v === ALL ? designs.length : designs.filter((d) => designMatches(d, "", v)).length,
    },
    value: kind,
    choose: toggle(kind, setKind),
  };
}

export function useDocsFolderAxis(drawn: boolean): DocFilterAxis {
  const { folder, setFolder } = useDocsFilters();
  // The same cache entry the Docs tab reads -- no second fetch. The folders
  // are the tree's own, so a repo with docs/hub offers it and one without
  // does not. A remembered folder the tree no longer has still shows (and
  // clears), so the way back never disappears.
  const { data } = useGetDocsQuery(undefined, { skip: !drawn });
  const items = data?.items ?? [];
  const folders = docFolders(items);
  if (folder !== ALL && !folders.includes(folder)) folders.push(folder);
  return {
    axis: {
      key: "folder",
      label: "Folder",
      default: ALL,
      choices: [
        { value: ALL, label: "all folders" },
        ...folders.map((f) => ({ value: f, label: `${f}/` })),
      ],
      count: (v) => (v === ALL ? items.length : items.filter((d) => d.folder === v).length),
    },
    value: folder,
    choose: toggle(folder, setFolder),
  };
}
