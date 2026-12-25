/**
 * The one rule for web.agentPort on the web side, kept free of file and process
 * access so a table can drive it. web/vite.config.ts reads the files and the
 * environment and hands the values here. It is the same rule the CLI holds
 * (Scripts/Get-AgentPort.ps1): a whole number from 1 to 65535, with unset and 0
 * meaning "not set here" so the other file's value stands.
 */
export const MIN_PORT = 1;
export const MAX_PORT = 65535;

const WHOLE_NUMBER = /^\s*[+-]?[0-9]+\s*$/;
const ASCII_DIGITS = /^[0-9]+$/;

/** A port a listener can take: a whole number from 1 to 65535. */
export const isPort = (n: number): boolean => Number.isInteger(n) && n >= MIN_PORT && n <= MAX_PORT;

/** The sentence the CLI gives for a configured value that is not a port. */
export const notAPortMessage = (shown: string): string =>
  `web.agentPort is ${shown}, which is not a port. Set a whole number from ${MIN_PORT} to ${MAX_PORT}.`;

/**
 * One configured value: the port, `null` when it is unset (absent, null, an
 * empty string, or 0), and a throw of the CLI's sentence for anything else.
 */
export function configuredPort(value: unknown): number | null {
  if (value === undefined || value === null || value === "") return null;
  let n: number;
  if (typeof value === "number") n = value;
  else if (typeof value === "string" && WHOLE_NUMBER.test(value)) n = Number(value.trim());
  else throw new Error(notAPortMessage(String(value)));
  if (n === 0) return null;
  if (!isPort(n)) throw new Error(notAPortMessage(String(value)));
  return n;
}

/**
 * The port the dev proxy aims at: the environment variable when it holds a port
 * (anything else is ignored), else the configured values in order, last set one
 * winning. 0 when none is set; a set value that is not a port throws.
 */
export function resolveAgentPort(fromEnv: string | undefined, configured: unknown[]): number {
  if (fromEnv && ASCII_DIGITS.test(fromEnv) && isPort(Number(fromEnv))) return Number(fromEnv);
  let port = 0;
  for (const value of configured) {
    const n = configuredPort(value);
    if (n !== null) port = n;
  }
  return port;
}
