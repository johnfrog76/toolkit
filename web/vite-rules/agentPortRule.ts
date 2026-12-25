/**
 * The one rule for web.agentPort on the web side, kept free of file and process
 * access so a table can drive it. web/vite.config.ts reads the files and the
 * environment and hands the values here. It is the same rule the CLI holds
 * (Scripts/Get-AgentPort.ps1): a whole number from 1 to 65535, with unset and 0
 * meaning "not set here" so the other file's value stands.
 */
export const MIN_PORT = 1;
export const MAX_PORT = 65535;

// What .NET's String.Trim() removes, written out: JavaScript's `\s` also takes U+FEFF,
// which the CLI does not, and leaves out U+0085 and U+001C to U+001F, which it does.
const WHITE = "\\t\\n\\v\\f\\r \\u001c-\\u001f\\u0085\\u00a0\\u1680\\u2000-\\u200a\\u2028\\u2029\\u202f\\u205f\\u3000";
const TRIM = new RegExp(`^[${WHITE}]+|[${WHITE}]+$`, "g");
const WHOLE_NUMBER = /^[+-]?[0-9]+$/;
const ASCII_DIGITS = /^[0-9]+$/;

/** A port a listener can take: a whole number from 1 to 65535. */
export const isPort = (n: number): boolean => Number.isInteger(n) && n >= MIN_PORT && n <= MAX_PORT;

/** The sentence the CLI gives for a configured value that is not a port. */
export const notAPortMessage = (shown: string): string =>
  `web.agentPort is ${shown}, which is not a port. Set a whole number from ${MIN_PORT} to ${MAX_PORT}.`;

/**
 * One configured value, read the way the CLI reads it (Get-P20AgentPort): the text of
 * the value, trimmed, parsed as a whole number. `refused` carries the text the
 * sentence names; `null` is unset (absent, null, an empty text, a number that is 0).
 */
type Reading = { unset: true } | { unset: false; n: number; shown: string };

function read(value: unknown): Reading {
  if (value === undefined || value === null) return { unset: true };
  // PowerShell's [string] of a boolean, and of a one-element list (its text).
  let shown: string;
  if (typeof value === "boolean") shown = value ? "True" : "False";
  else if (typeof value === "number" || typeof value === "string" || Array.isArray(value)) shown = String(value);
  else shown = "[object]";
  if (shown === "") return { unset: true };
  const text = shown.replace(TRIM, "");
  if (typeof value === "boolean" || !WHOLE_NUMBER.test(text)) return { unset: false, n: Number.NaN, shown };
  const n = Number(text);
  if (n === 0) return { unset: true };
  return { unset: false, n, shown };
}

/** One configured value: the port, `null` when unset or 0, a throw of the CLI's sentence otherwise. */
export function configuredPort(value: unknown): number | null {
  const r = read(value);
  if (r.unset) return null;
  if (!isPort(r.n)) throw new Error(notAPortMessage(r.shown));
  return r.n;
}

/**
 * The port the dev proxy aims at: the environment variable when it holds a port
 * (anything else is ignored), else the configured values in order -- the last one
 * that is set and not 0 wins, and only that one is checked, as the CLI does. 0 when
 * none is set; the winning value, if it is not a port, throws.
 */
export function resolveAgentPort(fromEnv: string | undefined, configured: unknown[]): number {
  if (fromEnv && ASCII_DIGITS.test(fromEnv) && isPort(Number(fromEnv))) return Number(fromEnv);
  let winner: unknown = undefined;
  for (const value of configured) {
    if (!read(value).unset) winner = value;
  }
  return configuredPort(winner) ?? 0;
}
