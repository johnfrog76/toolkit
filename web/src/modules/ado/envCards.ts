/**
 * What the Environment panel draws, worked out from /env alone (#689): which
 * rows are checks, how many pass, what a failure is called, and which card
 * owns each check.
 *
 * The agent decides what is a check: a row it marks `info: true` reports a fact
 * (the hub manifest, the Space's state, the active cards) and is never counted
 * or drawn as a failure. Every other row can fail, so the count is the data's
 * and nothing here types it.
 *
 * One rule covers every failure: it is named, the card that owns it comes to
 * the top, and that card's `›` leads to the fix. A check with no card of its
 * own gets one, in the same place, in the order the agent lists its checks.
 */
import type { EnvCheck, EnvStatus } from "../../shell/api";
import { howDoIAnchor } from "../../shell/settingsWorkflows";
import { checkLabel } from "./envBadge";
import { trackerName } from "./TrackerBadge";

/** Where the Bridge host card's `›` leads: the drawer at the agent's port, the
 *  anchor of "Where does the web UI run?". The host has no setting of its own,
 *  and the person stays in the app rather than being sent to the docs. */
export const BRIDGE_HOST_OPENS = "web.agentPort";

/** Where the Teams messages card's `›` leads: the drawer on the How do I… entry
 *  "Can it post to Teams for me?", unfolded. Webhooks are environment variables
 *  the toolkit never writes, so no field is offered for one. */
export const TEAMS_MESSAGES_OPENS = howDoIAnchor("teams");

/** The cards a check can belong to. A check outside these gets a card of its own. */
export type EnvCardId = "hubFolder" | "tracker" | "identity" | "bridgeHost";

/** The setting cards, in the grid's order. */
export const SETTING_CARDS: EnvCardId[] = ["hubFolder", "tracker", "identity", "bridgeHost"];

/** Which card owns a check: the Hub folder card owns both of the hub's disk checks. */
const OWNER: Record<string, EnvCardId> = {
  promptsVolume: "hubFolder",
  promptsWritable: "hubFolder",
  adoReachable: "tracker",
  identity: "identity",
  bridgeHost: "bridgeHost",
};

export function ownerOf(key: string): EnvCardId | undefined {
  return OWNER[key];
}

/** The checks: every row the agent did not mark as information, in its order. */
export function checkRows(checks: EnvStatus["checks"]): [string, EnvCheck][] {
  return Object.entries(checks ?? {}).filter(([, c]) => !c.info);
}

/** The tracker's name in a sentence, or the word for one. */
function trackerWord(tracker: EnvStatus["tracker"]): string {
  return trackerName(tracker) || "The tracker";
}

/** A failure in the check's own words -- the summary's line when it is the only one. */
export function failureHeadline(
  key: string,
  check: EnvCheck,
  tracker: EnvStatus["tracker"],
): string {
  switch (key) {
    case "promptsVolume":
      return check.path === "" ? "Hub folder is not set" : "Hub folder not found";
    case "promptsWritable":
      return "Hub folder is read-only";
    case "configLoaded": {
      const file = /\b((?:config\.[\w-]+|hub)\.json)\b/.exec(check.detail)?.[1];
      return file ? `${file} could not be read` : "Settings files could not be read";
    }
    case "gitHistory":
      return "Hub git history is missing";
    case "adoReachable":
      return `${trackerWord(tracker)} did not answer`;
    case "identity":
      return "Identity did not resolve";
    case "bridgeHost":
      return "Bridge host not found";
    default:
      return `${checkLabel(key, tracker)} is failing`;
  }
}

export interface EnvHealth {
  total: number;
  passing: number;
  /** The failing checks, in the agent's order. */
  failures: [string, EnvCheck][];
  /** The summary's first line: all pass, the one failure named, or how many fail. */
  title: string;
  /** The summary's second line while something fails; absent when all pass. */
  subtitle?: string;
}

export function envHealth(env: Pick<EnvStatus, "checks" | "tracker">): EnvHealth {
  const rows = checkRows(env.checks);
  const failures = rows.filter(([, c]) => !c.ok);
  const total = rows.length;
  const passing = total - failures.length;
  const word = total === 1 ? "check" : "checks";
  if (failures.length === 0) {
    return { total, passing, failures, title: `All ${total} ${word} pass` };
  }
  const title =
    failures.length === 1
      ? failureHeadline(failures[0][0], failures[0][1], env.tracker)
      : `${failures.length} checks failing`;
  return { total, passing, failures, title, subtitle: `${passing} of ${total} ${word} pass` };
}

/** A failing card at the top: the card that owns the check, or one of the check's own. */
export interface PromotedCard {
  /** A setting card's id, or the check's key for a card of its own. */
  id: string;
  /** The checks it carries, in the agent's order. */
  keys: string[];
}

/** The cards promoted to the top, one per owner, in the order of their first failing check. */
export function promotedCards(failures: [string, EnvCheck][]): PromotedCard[] {
  const out: PromotedCard[] = [];
  for (const [key] of failures) {
    const id = ownerOf(key) ?? key;
    const had = out.find((c) => c.id === id);
    if (had) had.keys.push(key);
    else out.push({ id, keys: [key] });
  }
  return out;
}

/** A sentence's words as a card's line: "not set -- only X" reads "Not set · only X". */
export function lineWords(detail: string): string {
  const words = detail.replace(/\s+--\s+/g, " · ");
  return words.charAt(0).toUpperCase() + words.slice(1);
}

/** The Hub folder card's line: the folder, then whether it can be read and written. */
export function hubFolderLine(checks: EnvStatus["checks"]): string {
  const volume = checks.promptsVolume;
  const writable = checks.promptsWritable;
  if (!volume) return "Not reported";
  const path = volume.path;
  if (!path) return lineWords(volume.detail);
  if (!volume.ok) return `${path} · not found`;
  if (writable && !writable.ok) return `${path} · read-only, nothing can be saved`;
  return `${path} · readable`;
}

/** The tracker card's line, from the agent's sentence for the row. */
export function trackerLine(check: EnvCheck | undefined): string {
  if (!check) return "Not reported";
  const d = check.detail;
  const named = /^(connected|unreachable) \((.*)\)$/.exec(d);
  if (named) return `${named[1] === "connected" ? "Connected" : "Did not answer"} · ${named[2]}`;
  if (d === "not configured (expected)") return "Not contacted · this Space works from its cards";
  return lineWords(d);
}

/** The Identity card's line: who, and where that came from. */
export function identityLine(env: Pick<EnvStatus, "identity" | "checks">): string {
  const email = env.identity?.email;
  if (email) return env.identity?.source ? `${email} · from ${env.identity.source}` : email;
  return env.checks.identity ? lineWords(env.checks.identity.detail) : "Not set";
}

/** The Bridge host card's line: the host's name, the full path behind it. */
export function bridgeHostLine(env: Pick<EnvStatus, "bridgeHost" | "checks">): {
  line: string;
  full: string;
} {
  const host = env.bridgeHost;
  if (host?.resolved) return { line: host.resolved, full: `${host.resolved} · ${host.path}` };
  const detail = env.checks.bridgeHost?.detail;
  const line = detail ? lineWords(detail) : "Not found";
  return { line, full: line };
}

/** The Space information line: how many Spaces, how many active cards. Information, never a check. */
export function spaceInfoLine(env: Pick<EnvStatus, "checks" | "config">): string | null {
  const spaces = env.config?.spaces?.length ?? 0;
  const count = env.checks.activePrompts?.count;
  const parts: string[] = [];
  if (spaces > 0) parts.push(`${spaces} ${spaces === 1 ? "Space" : "Spaces"}`);
  if (typeof count === "number") {
    parts.push(`${count} active ${count === 1 ? "prompt" : "prompts"}`);
  }
  return parts.length > 0 ? parts.join(" · ") : null;
}

/** Where a failing check's own card leads: the setting that fixes it, or the drawer's top. */
export function settingForCheck(key: string, activeSpace: string): string | undefined {
  switch (key) {
    case "promptsVolume":
    case "promptsWritable":
      return "promptsRoot";
    case "identity":
      return "email";
    case "adoReachable":
      return activeSpace ? `spaces.${activeSpace}.org` : undefined;
    case "bridgeHost":
      return BRIDGE_HOST_OPENS;
    // The history is wanted because the hub syncs by git: that is the setting.
    case "gitHistory":
      return "storeSync";
    default:
      return undefined;
  }
}
