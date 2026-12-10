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
import { REPOSITORY, SIGN_IN } from "../../shell/consts";
import type { DocLinkBase } from "../../shared/docLinks";
import { githubSlug } from "../../shared/prepareMarkdown";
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

/** The Store sync card's key when it fails. Its state is /env's `hubSync`,
 *  which the System page refreshes on its own, so the web reads it there: a
 *  local read that failed (`error`) is a failing check, promoted like the hub
 *  folder; not yet fetched, behind and ahead are states, never failures. */
export const STORE_SYNC_CHECK = "storeSync";

/** The checks the summary counts: the agent's, plus Store sync while its read failed. */
export function healthRows(env: Pick<EnvStatus, "checks" | "hubSync">): [string, EnvCheck][] {
  const rows = checkRows(env.checks);
  const error = env.hubSync?.state === "on" ? env.hubSync.error : null;
  return error ? [...rows, [STORE_SYNC_CHECK, { ok: false, detail: error }]] : rows;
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
      // A refused sign-in is not a service that did not answer: name it and its code.
      return check.refusal
        ? `${trackerWord(tracker)} refused the sign-in (${check.refusal.code})`
        : `${trackerWord(tracker)} did not answer`;
    case "identity":
      return "Identity did not resolve";
    case "bridgeHost":
      return "Bridge host not found";
    case STORE_SYNC_CHECK:
      return "Store sync could not be read";
    default:
      return `${checkLabel(key, tracker)} is failing`;
  }
}

/** What the summary says when the tier is Minimal and no check owns why: the
 *  agent's tier 3 is a missing hub (the Hub folder check owns that) or no git
 *  on this machine, which no check row carries -- so the summary says it. */
export const NO_GIT_HEADLINE = "No git on PATH";

export interface EnvHealth {
  total: number;
  passing: number;
  /** The checks counted, in the agent's order (Store sync last, while its read failed). */
  rows: [string, EnvCheck][];
  /** The failing checks, in the agent's order. */
  failures: [string, EnvCheck][];
  /** The failing cards, one per owner: what the summary names and counts. */
  promoted: PromotedCard[];
  /** Whether the summary draws the failing mark. */
  failing: boolean;
  /** The summary mark's tone: `pass`, or the loudest of the failing cards' tones
   *  (cardTone) -- `warning` only while every failing card is a warning. */
  tone: "pass" | FailTone;
  /** The summary's first line: all pass, the one failure named, or how many fail. */
  title: string;
  /** The summary's second line while something fails; absent when all pass. */
  subtitle?: string;
}

/**
 * The summary. Failures are named and counted per CARD, not per row: a missing
 * hub fails the folder, its writability and (under git) its history, and that is
 * one thing wrong -- "Hub folder not found" -- not "3 checks failing". The pass
 * count beneath stays the rows' own.
 */
export function envHealth(
  env: Pick<EnvStatus, "checks" | "tracker"> & Partial<Pick<EnvStatus, "tier" | "hubSync">>,
): EnvHealth {
  const rows = healthRows(env);
  const failures = rows.filter(([, c]) => !c.ok);
  const promoted = promotedCards(failures);
  const total = rows.length;
  const passing = total - failures.length;
  const word = total === 1 ? "check" : "checks";
  const counts = `${passing} of ${total} ${word} pass`;
  const base = { total, passing, rows, failures, promoted };
  if (promoted.length === 0) {
    // Minimal with every check passing: git is missing, and the summary carries it.
    if ((env.tier ?? 1) >= 3) {
      return {
        ...base,
        failing: true,
        tone: "danger",
        title: NO_GIT_HEADLINE,
        subtitle: counts,
      };
    }
    return { ...base, failing: false, tone: "pass", title: `All ${total} ${word} pass` };
  }
  const tone: FailTone = promoted.every((c) => cardTone(c) === "warning") ? "warning" : "danger";
  const first = promoted[0].keys[0];
  const title =
    promoted.length === 1
      ? failureHeadline(first, env.checks[first] ?? failures[0][1], env.tracker)
      : `${promoted.length} checks failing`;
  return { ...base, failing: true, tone, title, subtitle: counts };
}

/**
 * How a failing card is drawn. The error colour is kept for a serious failure;
 * a tracker that did not answer, or refused the sign-in, is a WARNING -- the
 * service is someone else's, nothing on this machine is broken, and the panel
 * goes on working without it. Its dot and the summary's mark are the warning
 * colour, and its line is drawn plainly, as every other card's line is.
 */
export type FailTone = "warning" | "danger";

export function cardTone(card: Pick<PromotedCard, "id">): FailTone {
  return card.id === "tracker" ? "warning" : "danger";
}

/** A failing card at the top: the card that owns the check, or one of the check's own. */
export interface PromotedCard {
  /** A setting card's id, or the check's key for a card of its own. */
  id: string;
  /** The checks it carries, in the agent's order. */
  keys: string[];
}

/** The cards promoted to the top, one per owner, in the order of their first failing check.
 *  A hub that is not there has no git history either: with the folder failing, the
 *  history's failure is the Hub folder card's, not a second card. */
export function promotedCards(failures: [string, EnvCheck][]): PromotedCard[] {
  const out: PromotedCard[] = [];
  const hubMissing = failures.some(([k]) => k === "promptsVolume");
  for (const [key] of failures) {
    const id = key === "gitHistory" && hubMissing ? "hubFolder" : (ownerOf(key) ?? key);
    const had = out.find((c) => c.id === id);
    if (had) had.keys.push(key);
    else out.push({ id, keys: [key] });
  }
  return out;
}

/** An agent sentence as the panel prints it: backtick-quoted keys lose their
 *  backticks, so a key reads the same in a line, a tooltip and the checks list. */
export function plainWords(detail: string): string {
  return detail.replace(/`([^`]*)`/g, "$1");
}

/** A sentence's words as a card's line: "not set -- only X" reads "Not set · only X".
 *  Only a plain lower-case first word is capitalised; a key (`promptsRoot`) or a
 *  path (`.git`) keeps its own spelling. */
export function lineWords(detail: string): string {
  const words = plainWords(detail).replace(/\s+--\s+/g, " · ");
  return /^[a-z]+(\s|$)/.test(words) ? words.charAt(0).toUpperCase() + words.slice(1) : words;
}

/** A check's sentence as the checks list prints it: plain words joined with
 *  " · " as the cards' lines are (display only -- the agent's sentence keeps its
 *  " -- "), and the hub written from the agent's `path` (home as `~`), never the
 *  machine's own path. */
export function shownDetail(key: string, check: EnvCheck): string {
  let words = refusalState(check) ?? check.detail;
  if (key === "promptsVolume" && check.path) {
    const rest = words.lastIndexOf(" -- ");
    words = rest >= 0 ? `${check.path}${words.slice(rest)}` : check.path;
  }
  return plainWords(words).replace(/\s+--\s+/g, " · ");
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

/**
 * A refused sign-in as the panel says it: the state alone, "refused the sign-in
 * (<org>, <code>)" -- the row's sentence without its next step, which is the
 * CLI's hint (Env) and never helper text here. Null when nothing was refused.
 */
export function refusalState(check: EnvCheck | undefined): string | null {
  if (!check?.refusal) return null;
  const tail = ` -- ${check.refusal.nextStep}`;
  return check.detail.endsWith(tail) ? check.detail.slice(0, -tail.length) : check.detail;
}

/** The one link a refused sign-in offers, under the tracker's card. */
export const SIGN_IN_HELP_LABEL = "How to sign in again";

/**
 * Where that link goes: the section `consts.json` `signIn.refusalDoc` names --
 * `<path>, "<heading>"` -- with the heading's GitHub anchor, so the doc and the
 * anchor are the contract's and never retyped here.
 */
export function signInHelp(): { href: string; base: DocLinkBase; title: string } {
  const m = /^(\S+), "(.+)"$/.exec(SIGN_IN.refusalDoc);
  const path = m?.[1] ?? SIGN_IN.refusalDoc;
  const anchor = m ? githubSlug(m[2]) : "";
  return {
    href: anchor ? `${path}#${anchor}` : path,
    // Said on hover: where it opens. Not the resolver's "this room" sentence --
    // the Environment panel is not a room.
    title: `Opens ${path} on GitHub, in a new tab`,
    // The toolkit's own document. The Docs room reads the active Space's
    // repository, and a refusal happens only on an Azure DevOps Space, where the
    // room has nothing to read -- so the shared resolver sends it to the
    // toolkit's repository on GitHub (consts.json `repository`), in a new tab.
    // The link is placed from no document, so it resolves from the repository's root.
    base: {
      path: "",
      roomFor: () => null,
      assetFor: (p) => p,
      outside: (p) => `${REPOSITORY.url}/blob/main/${p}`,
    },
  };
}

/** The org a tracker row's sentence names, read by its consts.json template
 *  (`{org}` the org), or null when the sentence is not that one. */
function namedIn(template: string, detail: string): string | null {
  const [head, tail = ""] = template.split("{org}");
  if (detail.length < head.length + tail.length) return null;
  if (!detail.startsWith(head) || !detail.endsWith(tail)) return null;
  return detail.slice(head.length, detail.length - tail.length);
}

/** The tracker card's line, from the agent's sentence for the row. A refused
 *  sign-in is its state alone (refusalState). */
export function trackerLine(check: EnvCheck | undefined): string {
  if (!check) return "Not reported";
  const d = check.detail;
  const refused = refusalState(check);
  if (refused !== null) return lineWords(refused);
  const connected = namedIn(SIGN_IN.connectedDetail, d);
  if (connected !== null) return `Connected · ${connected}`;
  const unreachable = namedIn(SIGN_IN.unreachableDetail, d);
  if (unreachable !== null) return `Did not answer · ${unreachable}`;
  if (d === "not configured (expected)") return "Not configured";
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
  // The check's path is the agent's, home written `~`; an older agent has only the raw one.
  const path = env.checks.bridgeHost?.path ?? host?.path;
  if (host?.resolved) return { line: host.resolved, full: `${host.resolved} · ${path}` };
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
    // A failing Bridge host has nowhere to go: its sentence carries the fix
    // (install PowerShell 7), so its card has no ›. The healthy card's is BRIDGE_HOST_OPENS.
    case "bridgeHost":
      return undefined;
    case STORE_SYNC_CHECK:
      return "storeSync";
    // The history is wanted because the hub syncs by git: that is the setting.
    case "gitHistory":
      return "storeSync";
    default:
      return undefined;
  }
}
