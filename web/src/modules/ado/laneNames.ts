import { createElement, type ReactElement } from "react";
import { CheckmarkRegular } from "@fluentui/react-icons";
import { useGetEnvQuery } from "../../shell/api";
import { STATUS } from "../../shell/consts";

/**
 * The camelCase field name `spaces.<slug>.laneNames.<key>` is written and read
 * under -- the schema's own spelling (`Scripts/Get-ConfigSchema.ps1`) -- keyed
 * by the CONTRACT word `/env`'s `laneNames` map uses (`agent/core/config.py`
 * `lane_names()` does the same translation the other way). One table, so an
 * editor that writes a lane's label never has to know both spellings itself.
 */
export const LANE_FIELD_KEY: Record<string, string> = {
  [STATUS.backlog]: "backlog",
  [STATUS.active]: "active",
  [STATUS.inProgress]: "inProgress",
  [STATUS.codeReview]: "codeReview",
  [STATUS.done]: "done",
};

/** The dotted config key `Config -Set` (and `PUT /api/config`) take for one
 *  org's one lane label: `spaces.<slug>.laneNames.<key>`. */
export function laneConfigKey(orgSlug: string, status: string): string {
  return `spaces.${orgSlug}.laneNames.${LANE_FIELD_KEY[status] ?? status}`;
}

/**
 * What a lane is CALLED, for this org. The contract's words (consts.json
 * `status`) are what a card's state IS -- stored, compared, served -- and they
 * never change; an org may give each one a display name, and the sample hub's
 * Demo does: To do / Doing / Waiting / Done, for someone with no team and no
 * tracker. An org that says nothing is called by the
 * contract's words, so nothing an ADO user sees changes.
 */
export function laneLabel(names: Record<string, string> | undefined, status: string): string {
  return names?.[status] ?? status;
}

/**
 * The sentence an empty lane's title says, one per built-in lane. Done is a
 * drop target and never draws one, but it has a phrase so the table is whole.
 */
export const EMPTY_LANE_TITLE: Record<string, string> = {
  [STATUS.backlog]: "Nothing in the backlog",
  [STATUS.active]: "Nothing active",
  [STATUS.inProgress]: "Nothing in progress",
  [STATUS.codeReview]: "Nothing in review",
  [STATUS.done]: "Nothing done",
};

/**
 * An empty lane's title. A lane the Space renamed (its label differs from the
 * contract word) cannot borrow a phrase written for the old name, so it reads
 * "No cards in <name>", the name as written.
 */
export function emptyLaneTitle(names: Record<string, string> | undefined, status: string): string {
  const label = laneLabel(names, status);
  const phrase = EMPTY_LANE_TITLE[status];
  return label === status && phrase ? phrase : `No cards in ${label}`;
}

/** A state's badge colour, the board's: In Progress and Code Review stand out, the
 *  rest are quiet. Never the danger tone: a state is not a failure. */
export function laneBadgeColor(status: string): "success" | "warning" | "informative" {
  if (status === STATUS.inProgress) return "success";
  if (status === STATUS.codeReview) return "warning";
  return "informative";
}

/** A state's badge glyph: a check on Done, so a finished card does not read like one not
 *  started -- Done and Active share the quiet colour. Nothing on the other states. */
export function laneBadgeGlyph(status: string): ReactElement | undefined {
  return status === STATUS.done
    ? createElement(CheckmarkRegular, { "aria-hidden": true })
    : undefined;
}

/** `(status) => empty title` for the active org, from `/env`. */
export function useEmptyLaneTitle(): (status: string) => string {
  const { data: env } = useGetEnvQuery();
  const names = env?.config?.laneNames;
  return (status: string) => emptyLaneTitle(names, status);
}

/** `(status) => label` for the active org, from `/env`. */
export function useLaneLabel(): (status: string) => string {
  const { data: env } = useGetEnvQuery();
  const names = env?.config?.laneNames;
  return (status: string) => laneLabel(names, status);
}
