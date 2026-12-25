/**
 * The build contract of web/vite.config.ts -- a few assertions, no browser and
 * no servers, so this runs anywhere `npm ci` has.
 *
 * It exists because of one defect: the dev server's `/api` proxy target is
 * resolved from `web.agentPort`, and resolving it was unconditional, so `vite
 * build` demanded a value it was never going to use. Inside the production
 * image there is no value to find -- the build context copies consts.json and
 * web/, not config.default.json, and docker-compose passes the port as
 * `environment:` (read by nginx at container start) rather than `args:` -- so
 * the image stopped building the day the port became configurable. Nothing
 * caught it because every suite here exercises the SERVE path: jest never loads
 * this file, and the smoke test drives a dev server.
 */
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

import { resolveConfig } from "vite";

const WEB_ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const CONFIG_FILE = path.join(WEB_ROOT, "vite.config.ts");
const consts = JSON.parse(
  fs.readFileSync(path.join(WEB_ROOT, "..", "consts.json"), "utf8"),
);

let failures = 0;
const check = (label, ok, detail) => {
  console.log(`  ${ok ? "PASS" : "FAIL"}  ${label}`);
  if (!ok) {
    failures += 1;
    if (detail !== undefined) console.log(`        ${detail}`);
  }
};

// resolveConfig bundles the file afresh per call, so the environment set just
// before one is the environment that call reads.
const load = (command) =>
  resolveConfig({ configFile: CONFIG_FILE, root: WEB_ROOT }, command);

console.log("-- vite.config.ts: what each command needs --------------------");

const built = await load("build");
check(
  "a build declares no /api proxy, so it never asks for the agent's port",
  built.server?.proxy?.["/api"] === undefined,
  JSON.stringify(built.server?.proxy),
);

const envName = consts.env.agentPort;
const saved = process.env[envName];
delete process.env[envName];
const served = await load("serve");
check(
  "serving proxies /api at the port the config files resolve to",
  /^http:\/\/localhost:\d+$/.test(served.server?.proxy?.["/api"]?.target ?? ""),
  served.server?.proxy?.["/api"]?.target,
);

process.env[envName] = "4321";
const overridden = await load("serve");
check(
  `serving prefers ${envName} over the files -- the launcher's channel`,
  overridden.server?.proxy?.["/api"]?.target === "http://localhost:4321",
  overridden.server?.proxy?.["/api"]?.target,
);
if (saved === undefined) delete process.env[envName];
else process.env[envName] = saved;

// Start-Web.ps1 sweeps this port for an orphan and Show-ConfigHelp.ps1 expands
// {devPort} with it, both by taking the FIRST `port:\s*(\d+)` in the file.
// Neither imports anything; a port moved into a constant would read as absent
// and both would silently fall back to a hardcoded 5174.
const source = fs.readFileSync(CONFIG_FILE, "utf8");
const firstPort = /port:\s*(\d+)/.exec(source);
check(
  "the dev port is a literal the PowerShell readers can still find",
  firstPort !== null && Number(firstPort[1]) === served.server.port,
  `file says ${firstPort?.[1]}, vite resolved ${served.server.port}`,
);

// 5. Every alias that points OUTSIDE web/ is copied into the image at the path
// it resolves to. The build context is the package root and the Dockerfile
// copies only what it names; the @workflows alias (Config/settings-workflows.json)
// broke the image the day it landed, because the Dockerfile still named only
// consts.json and web/ -- a build that passed on every developer machine.
const PACKAGE_ROOT = path.join(WEB_ROOT, "..");
const dockerfile = fs.readFileSync(path.join(WEB_ROOT, "Dockerfile"), "utf8");
const outside = (built.resolve?.alias ?? [])
  .map((a) => a.replacement)
  .filter((r) => typeof r === "string" && path.isAbsolute(r) && !r.startsWith(WEB_ROOT + path.sep) && r.startsWith(PACKAGE_ROOT + path.sep))
  .map((r) => path.relative(PACKAGE_ROOT, r.split("?")[0]).split(path.sep).join("/"));
const missing = outside.filter((rel) => !dockerfile.includes(`COPY ${rel} /${rel}`));
check(
  "every alias outside web/ is copied into the image at the path it resolves to",
  outside.length > 0 && missing.length === 0,
  missing.length ? `Dockerfile lacks: ${missing.map((m) => `COPY ${m} /${m}`).join("; ")}` : `aliases: ${outside.join(", ")}`,
);

// 6. web.agentPort is a port, 1 to 65535 -- the rule vite.config.ts hands the
// files and the environment to, driven here with plain values and no file access.
const { configuredPort, resolveAgentPort } = await import("../vite-rules/agentPortRule.ts");
const sentence = (shown) => `web.agentPort is ${shown}, which is not a port. Set a whole number from 1 to 65535.`;
const outcome = (fn) => {
  try {
    return { value: fn() };
  } catch (e) {
    return { error: String(e?.message ?? e) };
  }
};
for (const [value, want] of [
  [undefined, null], [null, null], ["", null], [0, null], ["0", null],
  [4100, 4100], ["4100", 4100], [" 4100 ", 4100], [1, 1], [65535, 65535],
  [65536, "throws"], [-5, "throws"], [4100.5, "throws"], [true, "throws"],
  ["0x10", "throws"], ["1e3", "throws"], [" ", "throws"], ["abc", "throws"],
]) {
  const r = outcome(() => configuredPort(value));
  const ok = want === "throws" ? r.error === sentence(value === true ? "True" : String(value)) : r.value === want;
  check(`a configured web.agentPort of ${JSON.stringify(value)} is ${want === "throws" ? "refused in the CLI's words" : String(want)}`, ok, JSON.stringify(r));
}
for (const env of ["70000", "0", "-5", "abc", " 4321", ""]) {
  check(`${envName}=${JSON.stringify(env)} is ignored and the files decide`, resolveAgentPort(env, [4100, 4222]) === 4222);
}
check(`${envName} holding a port wins over the files`, resolveAgentPort("4321", [4100, 4222]) === 4321);
check("a 0 in the later file leaves the earlier file's port", resolveAgentPort(undefined, [4100, 0]) === 4100);
check("nothing set anywhere resolves to 0 for the caller to refuse", resolveAgentPort(undefined, [undefined, undefined]) === 0);
check("a good environment value is answered before a bad configured one is read", outcome(() => resolveAgentPort("4321", [4100, 70000])).value === 4321);

// The table both halves read (Tests/fixtures/agent-port/table.json): the same rows the CLI
// suite drives through Get-P20AgentPort, here through resolveAgentPort. Read only.
const portTable = JSON.parse(
  fs.readFileSync(path.join(WEB_ROOT, "..", "Tests", "fixtures", "agent-port", "table.json"), "utf8"),
);
for (const row of portTable.rows) {
  const r = outcome(() => resolveAgentPort(undefined, [row.default, row.local]));
  let ok;
  if (row.expect.port !== undefined) ok = r.value === row.expect.port;
  else if (row.expect.unset) ok = r.value === 0;
  else ok = r.error === sentence(row.expect.refused);
  check(`shared table, ${row.id}`, ok, JSON.stringify(r));
}

console.log(
  failures === 0
    ? "vite.config.ts: all checks clean"
    : `vite.config.ts: ${failures} checks FAILED`,
);
process.exit(failures === 0 ? 0 : 1);
