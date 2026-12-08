import type { GrowthType } from "./api.growth";

// Three types, and the badge reads the item rather than asking whether it is a
// presentation. It used to be a boolean, which was true of the two types that
// existed then and silently labelled the third one "Training".
export const TYPE_LABEL: Record<GrowthType, string> = {
  training: "Training",
  presentation: "Presentation",
  goal: "Goal",
};
export const TYPE_COLOUR: Record<GrowthType, "success" | "brand" | "informative"> = {
  training: "success",
  presentation: "brand",
  goal: "informative",
};

/** The router-state key an item's page hands the Goals list when it archives
 *  the item and goes back: the result line, said once on the list. */
export const GROWTH_SAID_STATE = "growthSaid";
/** Beside it: the act was already said by the one live region
 *  (shared/cardActionOutcome), so the list shows the line without reading it. */
export const GROWTH_SAID_SILENT_STATE = "growthSaidSilent";

/** One growth item's page. */
export function goalPath(filename: string): string {
  return `/growth/goals/${encodeURIComponent(filename)}`;
}
