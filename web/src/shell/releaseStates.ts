// A release's state, in the words two pages say it in: the Releases tab's pill
// (Team Agile) and the Backlog's group line (the tracker's core). The state names
// are consts.json `rituals.releaseStates`, which the agent answers with
// (`release_states`, GET /api/backlog's `releases`); the words are the browser's.
// Shell-owned so the Backlog reads them without loading Team Agile's module.

/** A release's state, as consts.json `rituals.releaseStates` names it. */
export type ReleaseState = "inProgress" | "shipped" | "planned";

/** The pill's words; the Backlog's group line says them lowercased. */
export const RELEASE_STATE_WORDS: Record<ReleaseState, string> = {
  inProgress: "In progress",
  shipped: "Shipped",
  planned: "Planned",
};

/** Whether `value` is a state the contract names: an unknown word says nothing. */
export const isReleaseState = (value: unknown): value is ReleaseState =>
  typeof value === "string" && Object.prototype.hasOwnProperty.call(RELEASE_STATE_WORDS, value);
