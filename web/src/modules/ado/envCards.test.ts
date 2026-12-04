/**
 * The Environment panel's reading of /env (#689): which rows are checks, how
 * many pass, what a failure is called, and which card owns it. The count is
 * the data's -- a row the agent marks `info` is never counted -- so no test
 * here types a total the data did not give it.
 */
import type { EnvCheck, EnvStatus } from "../../shell/api";
import {
  BRIDGE_HOST_OPENS,
  TEAMS_MESSAGES_OPENS,
  checkRows,
  envHealth,
  failureHeadline,
  hubFolderLine,
  identityLine,
  ownerOf,
  promotedCards,
  settingForCheck,
  spaceInfoLine,
  trackerLine,
} from "./envCards";

const ok = (detail = "fine"): EnvCheck => ({ ok: true, detail });
const bad = (detail: string): EnvCheck => ({ ok: false, detail });

/** The agent's rows as it serves them: seven checks, three rows of information. */
function checks(over: Record<string, EnvCheck> = {}): EnvStatus["checks"] {
  return {
    promptsVolume: { ok: true, detail: "/home/u/hub -- readable", path: "~/hub" },
    hubManifest: { ok: true, info: true, detail: "no hub.json" },
    promptsWritable: ok("writable"),
    configLoaded: ok("config loaded"),
    gitHistory: ok(".git found"),
    activePrompts: { ok: true, info: true, count: 0, detail: "0 active prompts" },
    adoReachable: ok("connected (toolkit)"),
    orgState: { ok: true, info: true, detail: "full" },
    identity: ok("user@example.com (from az)"),
    bridgeHost: ok("pwsh (/usr/local/bin/pwsh)"),
    ...over,
  };
}

const FAILABLE = Object.entries(checks()).filter(([, c]) => !c.info).length;

describe("which rows are checks", () => {
  it("counts every row but the ones the agent marks as information", () => {
    const keys = checkRows(checks()).map(([k]) => k);
    expect(keys).toEqual([
      "promptsVolume",
      "promptsWritable",
      "configLoaded",
      "gitHistory",
      "adoReachable",
      "identity",
      "bridgeHost",
    ]);
    expect(keys).toHaveLength(FAILABLE);
  });

  it("a Space with no active cards is not failing: the count is information", () => {
    const h = envHealth({ checks: checks(), tracker: "github" });
    expect(h.failures).toEqual([]);
    expect(h.title).toBe(`All ${FAILABLE} checks pass`);
    expect(h.subtitle).toBeUndefined();
  });

  it("a new check the agent adds is counted with no edit here", () => {
    const h = envHealth({ checks: checks({ somethingNew: ok() }), tracker: "none" });
    expect(h.total).toBe(FAILABLE + 1);
  });
});

describe("the summary names the failure", () => {
  it("one failure: in the check's own words, and how many pass", () => {
    const h = envHealth({
      checks: checks({ promptsWritable: bad("read-only") }),
      tracker: "github",
    });
    expect(h.title).toBe("Hub folder is read-only");
    expect(h.subtitle).toBe(`${FAILABLE - 1} of ${FAILABLE} checks pass`);
  });

  it("several: how many fail, and how many pass", () => {
    const h = envHealth({
      checks: checks({ identity: bad("no identity"), bridgeHost: bad("no pwsh") }),
      tracker: "ado",
    });
    expect(h.title).toBe("2 checks failing");
    expect(h.subtitle).toBe(`${FAILABLE - 2} of ${FAILABLE} checks pass`);
  });

  it.each([
    ["promptsVolume", { ok: false, detail: "x -- not found", path: "~/x" }, "Hub folder not found"],
    [
      "promptsVolume",
      { ok: false, detail: "promptsRoot is not set", path: "" },
      "Hub folder is not set",
    ],
    ["promptsWritable", bad("read-only"), "Hub folder is read-only"],
    [
      "configLoaded",
      bad("config.local.json is not valid JSON (line 1) -- skipped"),
      "config.local.json could not be read",
    ],
    ["configLoaded", bad("config not found"), "Settings files could not be read"],
    ["gitHistory", bad(".git not found"), "Hub git history is missing"],
    ["adoReachable", bad("unreachable (toolkit)"), "GitHub did not answer"],
    ["identity", bad("no identity"), "Identity did not resolve"],
    ["bridgeHost", bad("no pwsh or powershell on PATH"), "Bridge host not found"],
    ["brandNew", bad("x"), "brandNew is failing"],
  ])("%s failing reads as %#", (key, check, words) => {
    expect(failureHeadline(key, check as EnvCheck, "github")).toBe(words);
  });
});

describe("the card that owns a check", () => {
  it("the Hub folder card owns both disk checks; settings files and git history own none", () => {
    expect(ownerOf("promptsVolume")).toBe("hubFolder");
    expect(ownerOf("promptsWritable")).toBe("hubFolder");
    expect(ownerOf("adoReachable")).toBe("tracker");
    expect(ownerOf("configLoaded")).toBeUndefined();
    expect(ownerOf("gitHistory")).toBeUndefined();
  });

  it("promotes one card per owner, in the agent's order", () => {
    const failures = checkRows(
      checks({
        promptsVolume: { ok: false, detail: "x -- not found", path: "~/x" },
        promptsWritable: bad("read-only"),
        configLoaded: bad("config.local.json broke"),
        bridgeHost: bad("no pwsh"),
      }),
    ).filter(([, c]) => !c.ok);
    expect(promotedCards(failures)).toEqual([
      { id: "hubFolder", keys: ["promptsVolume", "promptsWritable"] },
      { id: "configLoaded", keys: ["configLoaded"] },
      { id: "bridgeHost", keys: ["bridgeHost"] },
    ]);
  });

  it("each › leads to the setting that fixes it", () => {
    expect(settingForCheck("promptsWritable", "toolkit")).toBe("promptsRoot");
    expect(settingForCheck("adoReachable", "toolkit")).toBe("spaces.toolkit.org");
    expect(settingForCheck("identity", "toolkit")).toBe("email");
    expect(settingForCheck("bridgeHost", "toolkit")).toBe(BRIDGE_HOST_OPENS);
    expect(settingForCheck("gitHistory", "toolkit")).toBe("storeSync");
    expect(settingForCheck("configLoaded", "toolkit")).toBeUndefined();
    expect(BRIDGE_HOST_OPENS).toBe("web.agentPort");
    expect(TEAMS_MESSAGES_OPENS).toBe("how-do-i:teams");
  });
});

describe("the cards' lines", () => {
  it("the hub folder, shortened, and whether it can be read and written", () => {
    expect(hubFolderLine(checks())).toBe("~/hub · readable");
    expect(hubFolderLine(checks({ promptsWritable: bad("read-only") }))).toBe(
      "~/hub · read-only, nothing can be saved",
    );
  });

  it("the tracker, connected or by choice not contacted", () => {
    expect(trackerLine(ok("connected (toolkit)"))).toBe("Connected · toolkit");
    expect(trackerLine(ok("not configured (expected)"))).toBe(
      "Not contacted · this Space works from its cards",
    );
    expect(trackerLine(ok("not contacted -- archived"))).toBe("Not contacted · archived");
    expect(trackerLine(bad("unreachable (toolkit)"))).toBe("Did not answer · toolkit");
  });

  it("the identity and where it came from", () => {
    expect(
      identityLine({ identity: { email: "user@example.com", source: "az" }, checks: checks() }),
    ).toBe("user@example.com · from az");
    expect(
      identityLine({
        identity: { email: "", source: "" },
        checks: checks({ identity: ok("not set -- only Azure DevOps uses it") }),
      }),
    ).toBe("Not set · only Azure DevOps uses it");
  });

  it("the Space information: Spaces and active prompts, zero included", () => {
    const spaces = Array.from({ length: 16 }, (_, i) => ({ slug: `s${i}` }));
    expect(
      spaceInfoLine({
        checks: checks({
          activePrompts: { ok: true, info: true, count: 3, detail: "3 active prompts" },
        }),
        config: { spaces } as unknown as EnvStatus["config"],
      }),
    ).toBe("16 Spaces · 3 active prompts");
    expect(
      spaceInfoLine({
        checks: checks(),
        config: { spaces: spaces.slice(0, 1) } as unknown as EnvStatus["config"],
      }),
    ).toBe("1 Space · 0 active prompts");
  });
});
