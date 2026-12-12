/**
 * Every Home tab is an address, and an address needs a route: a tab in
 * HOME_TABS whose path no module's descriptor mounts draws the strip's tab and
 * then NotFound when it is clicked. And Home's nav entry has to know the
 * address too, or Home is not marked as where you are on that tab.
 *
 * This reads the source rather than importing the registry: the registry pulls
 * every module's tree in, and the question is only which strings are listed.
 */
import fs from "node:fs";
import path from "node:path";

const SRC = path.join(__dirname, "..");
const read = (rel: string) => fs.readFileSync(path.join(SRC, rel), "utf8");

function homeTabPaths(): string[] {
  const registry = read("shell/registry.ts");
  const block = /export const HOME_TABS = \[([\s\S]*?)\] as const;/.exec(registry);
  if (!block) throw new Error("HOME_TABS not found in shell/registry.ts");
  return [...block[1].matchAll(/path:\s*"([^"]+)"/g)].map((m) => m[1]);
}

function descriptorRoutes(): Set<string> {
  const found = new Set<string>();
  const modules = path.join(SRC, "modules");
  for (const id of fs.readdirSync(modules)) {
    const file = path.join(modules, id, "index.tsx");
    if (!fs.existsSync(file)) continue;
    const source = fs.readFileSync(file, "utf8");
    for (const m of source.matchAll(/\{\s*path:\s*"([^"]+)",\s*element:/g)) found.add(m[1]);
  }
  return found;
}

describe("every Home tab's address is mounted", () => {
  const paths = homeTabPaths();

  it("reads the tabs it is guarding", () => {
    expect(paths.length).toBeGreaterThan(3);
    expect(paths).toContain("/");
  });

  const routes = descriptorRoutes();
  for (const p of paths) {
    it(`${p} has a route in a module's descriptor`, () => {
      expect(routes.has(p)).toBe(true);
    });
  }

  it("Home's nav entry is marked on every tab's address", () => {
    const ado = read("modules/ado/index.tsx");
    const match = /label: "Home",[\s\S]*?match: \(p\) =>\s*\[([^\]]*)\]/.exec(ado);
    if (!match) throw new Error("Home's nav match not found in modules/ado/index.tsx");
    const listed = [...match[1].matchAll(/"([^"]*)"/g)].map((m) => m[1]);
    expect(paths.filter((p) => !listed.includes(p))).toEqual([]);
  });
});
