/**
 * The Environment panel's reading of /env (#689): which rows are checks, how
 * many pass, what a failure is called, and which card owns it. The count is
 * the data's -- a row the agent marks `info` is never counted -- so no test
 * here types a total the data did not give it.
 */
import type { EnvCheck, EnvStatus } from "../../shell/api";
import { REPOSITORY, SIGN_IN } from "../../shell/consts";
import { outsideTitle, resolveLink } from "../../shared/docLinks";
import {
  BRIDGE_HOST_OPENS,
  TEAMS_MESSAGES_OPENS,
  NO_GIT_HEADLINE,
  STORE_SYNC_CHECK,
  cardTone,
  checkRows,
  envHealth,
  failureHeadline,
  hubFolderLine,
  identityLine,
  lineWords,
  ownerOf,
  promotedCards,
  settingForCheck,
  shownDetail,
  spaceInfoLine,
  trackerLine,
  refusalState,
  signInHelp,
} from "./envCards";

const ok = (detail = "fine"): EnvCheck => ({ ok: true, detail });
const bad = (detail: string): EnvCheck => ({ ok: false, detail });

/** The agent's rows as it serves them: seven checks, three rows of information. */
function checks(over: Record<string, EnvCheck> = {}): EnvStatus["checks"] {
  return {
    promptsVolume: { ok: true, detail: "/srv/people/u/hub -- readable", path: "~/hub" },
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

// The error colour is kept for a serious failure. A tracker that did not answer, or refused
// the sign-in, is a warning; with nothing failing the mark passes; a tracker that is off or
// not configured is not a check that fails at all.
describe("the tone a failure is drawn in", () => {
  const refused: EnvCheck = {
    ok: false,
    detail: "refused the sign-in (acme, TF400813) -- sign in again (az login)",
    refusal: { code: "TF400813", nextStep: "sign in again (az login)" },
  };
  it.each([
    ["every check passes", {}, 1, "pass"],
    ["the tracker is not configured", { adoReachable: ok("not configured (expected)") }, 1, "pass"],
    ["the tracker did not answer", { adoReachable: bad("unreachable (acme)") }, 2, "warning"],
    ["the tracker refused the sign-in", { adoReachable: refused }, 2, "warning"],
    ["the hub is read-only", { promptsWritable: bad("read-only") }, 1, "danger"],
    ["identity did not resolve", { identity: bad("no identity") }, 1, "danger"],
    [
      "the tracker and the hub both fail: the louder wins",
      { adoReachable: bad("unreachable (acme)"), promptsWritable: bad("read-only") },
      2,
      "danger",
    ],
    ["Minimal with every check passing (no git)", {}, 3, "danger"],
  ] as const)("%s: %s", (_c, over, tier, tone) => {
    const h = envHealth({ checks: checks(over), tracker: "ado", tier });
    expect(h.tone).toBe(tone);
  });

  it("a card's own tone: the tracker's is a warning, every other a danger", () => {
    expect(cardTone({ id: "tracker" })).toBe("warning");
    for (const id of ["hubFolder", "identity", "bridgeHost", "storeSync", "configLoaded"]) {
      expect({ id, tone: cardTone({ id }) }).toEqual({ id, tone: "danger" });
    }
  });
});

describe("failures are named and counted per card", () => {
  const missing = { ok: false, detail: "~/hub -- not found", path: "~/hub" };
  const unset = { ok: false, detail: "promptsRoot is not set in config.local.json", path: "" };

  it.each([
    [
      "a missing hub",
      { promptsVolume: missing, promptsWritable: bad("read-only") },
      "Hub folder not found",
      2,
    ],
    [
      "a missing hub under storeSync git",
      {
        promptsVolume: missing,
        promptsWritable: bad("read-only"),
        gitHistory: bad(".git not found -- storeSync is 'git'"),
      },
      "Hub folder not found",
      3,
    ],
    [
      "an unset hub",
      { promptsVolume: unset, promptsWritable: bad("read-only") },
      "Hub folder is not set",
      2,
    ],
  ])("%s is one card that names itself", (_name, over, title, failingRows) => {
    const h = envHealth({ checks: checks(over), tracker: "github" });
    expect(h.promoted).toHaveLength(1);
    expect(h.promoted[0].id).toBe("hubFolder");
    expect(h.title).toBe(title);
    // The rows still count honestly beneath it.
    expect(h.subtitle).toBe(`${FAILABLE - failingRows} of ${FAILABLE} checks pass`);
  });

  it("git history without a missing hub is a card of its own", () => {
    const h = envHealth({ checks: checks({ gitHistory: bad(".git not found") }), tracker: "none" });
    expect(h.promoted.map((p) => p.id)).toEqual(["gitHistory"]);
    expect(h.title).toBe("Hub git history is missing");
  });

  it("a tracker that cannot run is information: the count drops by one", () => {
    for (const detail of ["not contacted -- archived", "not configured (expected)"]) {
      const h = envHealth({
        checks: checks({ adoReachable: { ok: true, info: true, detail } }),
        tracker: "ado",
      });
      expect(h.title).toBe(`All ${FAILABLE - 1} checks pass`);
    }
    // Active, it is a check whether or not it answered.
    expect(envHealth({ checks: checks(), tracker: "ado" }).total).toBe(FAILABLE);
  });

  it("Minimal with every check passing is not all pass: the summary carries the missing git", () => {
    const h = envHealth({ checks: checks(), tracker: "none", tier: 3 });
    expect(h.failing).toBe(true);
    expect(h.title).toBe(NO_GIT_HEADLINE);
    expect(h.subtitle).toBe(`${FAILABLE} of ${FAILABLE} checks pass`);
  });

  it("a Store sync read that failed is a failing check; behind, ahead and unfetched are not", () => {
    const sync = {
      storeSync: "git",
      state: "on" as const,
      ahead: 1,
      behind: 2,
      checkedAt: null,
      checkFailed: null,
      checking: false,
      error: null,
    };
    expect(envHealth({ checks: checks(), tracker: "none", hubSync: sync }).failing).toBe(false);
    const h = envHealth({
      checks: checks(),
      tracker: "none",
      hubSync: { ...sync, error: "git status failed" },
    });
    expect(h.title).toBe("Store sync could not be read");
    expect(h.promoted.map((p) => p.id)).toEqual([STORE_SYNC_CHECK]);
    expect(h.subtitle).toBe(`${FAILABLE} of ${FAILABLE + 1} checks pass`);
  });
});

describe("the words a sentence is drawn with", () => {
  it("capitalises only a plain lower-case first word, never a key or a path", () => {
    expect(lineWords("not set -- only Azure DevOps uses it")).toBe(
      "Not set · only Azure DevOps uses it",
    );
    expect(lineWords("promptsRoot is not set")).toBe("promptsRoot is not set");
    expect(lineWords(".git not found -- storeSync is 'git'")).toBe(
      ".git not found · storeSync is 'git'",
    );
  });

  it("drops the backticks round a key, in a line and in the checks list alike", () => {
    const detail = "no identity -- set `email` in config.local.json, or run `az login`";
    expect(lineWords(detail)).toBe("No identity · set email in config.local.json, or run az login");
    expect(shownDetail("identity", bad(detail))).toBe(
      "no identity · set email in config.local.json, or run az login",
    );
  });

  it("writes the hub from the agent's path, never a machine path", () => {
    expect(
      shownDetail("promptsVolume", {
        ok: true,
        detail: "/srv/people/u/hub -- readable",
        path: "~/hub",
      }),
    ).toBe("~/hub · readable");
    // The list joins a sentence's parts as the cards do; the agent's sentence keeps " -- ".
    expect(
      shownDetail(
        "gitHistory",
        ok("not a git repository -- storeSync is 'none', nothing reads history"),
      ),
    ).toBe("not a git repository · storeSync is 'none', nothing reads history");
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
    // A failing Bridge host has no setting: its sentence is the fix, and its card no ›.
    expect(settingForCheck("bridgeHost", "toolkit")).toBeUndefined();
    expect(settingForCheck(STORE_SYNC_CHECK, "toolkit")).toBe("storeSync");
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
    expect(trackerLine(ok("not configured (expected)"))).toBe("Not configured");
    expect(trackerLine(ok("not contacted -- archived"))).toBe("Not contacted · archived");
    expect(trackerLine(bad("unreachable (toolkit)"))).toBe("Did not answer · toolkit");
  });

  it("a refused sign-in: the state alone, never did not answer, never the next step", () => {
    const refused: EnvCheck = {
      ok: false,
      detail: `refused the sign-in (acme, TF400813) -- sign in again (${SIGN_IN.azCommand}), check spaces.x.tenant`,
      refusal: {
        code: "TF400813",
        nextStep: `sign in again (${SIGN_IN.azCommand}), check spaces.x.tenant`,
      },
    };
    expect(trackerLine(refused)).toBe("Refused the sign-in (acme, TF400813)");
    expect(refusalState(refused)).toBe("refused the sign-in (acme, TF400813)");
    expect(shownDetail("adoReachable", refused)).toBe("refused the sign-in (acme, TF400813)");
    expect(refusalState(bad("unreachable (acme)"))).toBeNull();
    expect(failureHeadline("adoReachable", refused, "ado")).toBe(
      "Azure DevOps refused the sign-in (TF400813)",
    );
  });

  it("the sign-in link's doc and anchor are the contract's refusalDoc", () => {
    const { href, base, title } = signInHelp();
    expect(title).toBe("Opens docs/modules/ado.md on GitHub, in a new tab");
    expect(SIGN_IN.refusalDoc).toBe(
      'docs/modules/ado.md, "Signing in with a personal Microsoft account"',
    );
    expect(href).toBe("docs/modules/ado.md#signing-in-with-a-personal-microsoft-account");
    expect(resolveLink(href, base)).toEqual({
      kind: "out",
      href: `${REPOSITORY.url}/blob/main/docs/modules/ado.md#signing-in-with-a-personal-microsoft-account`,
      title: outsideTitle("docs/modules/ado.md"),
    });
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

  it("the Space information: Spaces and active cards, zero and one included", () => {
    const spaces = Array.from({ length: 16 }, (_, i) => ({ slug: `s${i}` }));
    expect(
      spaceInfoLine({
        checks: checks({
          activePrompts: { ok: true, info: true, count: 3, detail: "3 active prompts" },
        }),
        config: { spaces } as unknown as EnvStatus["config"],
      }),
    ).toBe("16 Spaces · 3 active cards");
    expect(
      spaceInfoLine({
        checks: checks(),
        config: { spaces: spaces.slice(0, 1) } as unknown as EnvStatus["config"],
      }),
    ).toBe("1 Space · 0 active cards");
    expect(
      spaceInfoLine({
        checks: checks({
          activePrompts: { ok: true, info: true, count: 1, detail: "1 active prompt" },
        }),
        config: { spaces: spaces.slice(0, 2) } as unknown as EnvStatus["config"],
      }),
    ).toBe("2 Spaces · 1 active card");
  });
});
