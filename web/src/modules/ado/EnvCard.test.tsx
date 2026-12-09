/**
 * The Environment panel as cards (#689), every state the design names: all
 * pass with no error colour anywhere; one failure named, its card first; a
 * check with no card of its own failing; zero active cards, which is not a
 * failure; the grouped Store sync and Teams cards; the summary opening the
 * checks in place without changing the panel's height; and the foot.
 */
import fs from "node:fs";
import path from "node:path";
import { fireEvent, render, screen, within } from "@testing-library/react";
import type { EnvCheck, EnvStatus } from "../../shell/api";
import { rulesOf } from "../../shell/kinds/panelShapeAssert";
import { EnvCard } from "./EnvCard";
import { REPOSITORY } from "../../shell/consts";
import { BRIDGE_HOST_OPENS } from "./envCards";

let env: Partial<EnvStatus> & Record<string, unknown>;
let agentLost = false;
jest.mock("../../shell/api", () => ({
  useGetEnvQuery: () => ({
    data: agentLost ? undefined : env,
    isLoading: false,
    isError: agentLost,
    isFetching: false,
  }),
  useRefreshEnvMutation: () => [jest.fn(), { isLoading: false }],
  useCheckHubSyncMutation: () => [jest.fn(), { isLoading: false }],
}));
jest.mock("./api.ado", () => ({
  useRunCommandMutation: () => [jest.fn(), { isLoading: false }],
}));
const openSettings = jest.fn();
jest.mock("../../shell/cards", () => ({
  useOpenSettings: () => openSettings,
}));

const ok = (detail: string): EnvCheck => ({ ok: true, detail });

function checks(over: Record<string, EnvCheck> = {}): EnvStatus["checks"] {
  return {
    promptsVolume: { ok: true, detail: "/srv/people/u/hub -- readable", path: "~/hub" },
    hubManifest: { ok: true, info: true, detail: "no hub.json" },
    promptsWritable: ok("writable"),
    configLoaded: ok("config loaded"),
    gitHistory: ok(".git found"),
    activePrompts: { ok: true, info: true, count: 3, detail: "3 active prompts" },
    adoReachable: ok("connected (toolkit)"),
    orgState: { ok: true, info: true, detail: "full" },
    identity: ok("user@example.com (from az)"),
    bridgeHost: ok("pwsh (/usr/local/bin/pwsh)"),
    ...over,
  };
}
const TOTAL = Object.values(checks()).filter((c) => !c.info).length;

function base(over: Record<string, unknown> = {}) {
  return {
    version: "1.10.0",
    os: "Darwin arm64",
    pythonVersion: "3.15.0",
    uptime: 3600,
    tier: 1,
    tierLabel: "Full (Tier 1)",
    spaceStatus: "active" as const,
    container: false,
    machine: "box",
    tracker: "github" as const,
    identity: { email: "user@example.com", source: "az" },
    bridgeHost: { resolved: "pwsh" as const, path: "/usr/local/bin/pwsh" },
    checks: checks(),
    config: {
      activeSpace: "toolkit",
      spaces: Array.from({ length: 16 }, (_, i) => ({ slug: `s${i}` })),
    } as unknown as EnvStatus["config"],
    ...over,
  };
}

const card = (id: string) => document.querySelector<HTMLElement>(`[data-env-card="${id}"]`);
const gridCards = () =>
  Array.from(
    document.querySelectorAll('[aria-label="Settings"][data-tile-grid] > [data-env-card]'),
  ).map((c) => c.getAttribute("data-env-card"));

/** Every rule that applies to anything in the panel. */
function allRules(): string {
  return Array.from(document.querySelectorAll("[class]"))
    .map((el) => rulesOf(el))
    .join("\n");
}

beforeEach(() => {
  openSettings.mockClear();
  agentLost = false;
});

describe("all checks pass", () => {
  it("says so in one line, promotes nothing, and uses no error colour anywhere", () => {
    env = base();
    render(<EnvCard />);
    expect(card("summary")?.getAttribute("data-health")).toBe("pass");
    expect(card("summary")?.textContent).toContain(`All ${TOTAL} checks pass`);
    expect(document.querySelector("[data-failing]")).toBeNull();
    expect(gridCards()).toEqual(["hubFolder", "tracker", "identity", "bridgeHost"]);
    expect(allRules()).not.toMatch(/colorPaletteRed|colorStatusDanger/);
    // The pill states the tier, once.
    expect(screen.getAllByText("Full")).toHaveLength(1);
  });

  it("draws the setting cards' lines and opens each one's setting", () => {
    env = base();
    render(<EnvCard />);
    expect(card("hubFolder")?.textContent).toContain("~/hub · readable");
    expect(card("tracker")?.textContent).toContain("Connected · toolkit");
    expect(card("identity")?.textContent).toContain("user@example.com · from az");
    expect(card("bridgeHost")?.querySelector("[title]")?.getAttribute("title")).toBe(
      "pwsh · /usr/local/bin/pwsh",
    );
    for (const [name, setting] of [
      ["Hub folder", "promptsRoot"],
      ["GitHub", "spaces.toolkit.org"],
      ["Identity", "email"],
      ["Bridge host", BRIDGE_HOST_OPENS],
    ]) {
      fireEvent.click(screen.getByRole("button", { name: `Open ${name} settings` }));
      expect(openSettings).toHaveBeenLastCalledWith(setting);
    }
  });

  it("drops Space state, the hub manifest and the disk checks from the cards", () => {
    env = base();
    render(<EnvCard />);
    for (const gone of ["Space state", "Hub manifest", "Hub is writable", "Settings files"]) {
      expect(screen.queryByText(gone)).toBeNull();
    }
  });
});

describe("a failing check", () => {
  it("names the failure, says how many pass, and moves the owning card to the top", () => {
    env = base({ checks: checks({ promptsWritable: { ok: false, detail: "read-only" } }) });
    render(<EnvCard />);
    const summary = card("summary")!;
    expect(summary.getAttribute("data-health")).toBe("failing");
    expect(summary.textContent).toContain("Hub folder is read-only");
    expect(summary.textContent).toContain(`${TOTAL - 1} of ${TOTAL} checks pass`);
    // The Hub folder card leaves the grid and sits at the top, drawn as failing.
    const promoted = document.querySelector("[data-env-promoted]")!;
    expect(promoted.querySelector('[data-env-card="hubFolder"]')).toBeTruthy();
    expect(gridCards()).toEqual(["tracker", "identity", "bridgeHost"]);
    const fix = screen.getByRole("button", { name: "Fix Hub folder in Settings" });
    expect(fix.closest("[data-env-card]")?.textContent).toContain(
      "~/hub · read-only, nothing can be saved",
    );
    fireEvent.click(fix);
    expect(openSettings).toHaveBeenCalledWith("promptsRoot");
    // In order: summary, the information line, the failing card, the grid.
    const body = document.querySelector("[data-env-body]")!;
    expect(
      Array.from(body.children).map(
        (c) =>
          c.getAttribute("data-env-card") ??
          (c.hasAttribute("data-env-info") ? "info" : null) ??
          (c.hasAttribute("data-env-promoted") ? "promoted" : null) ??
          c.getAttribute("aria-label"),
      ),
    ).toEqual(["summary", "info", "promoted", "Settings"]);
  });

  it("colours only the failing card's line, and the pill not at all", () => {
    env = base({ checks: checks({ identity: { ok: false, detail: "no identity" } }) });
    render(<EnvCard />);
    const line = card("identity")!.querySelector("[title]")!;
    expect(rulesOf(line)).toMatch(/colorPaletteRedForeground1/);
    for (const id of ["hubFolder", "tracker", "bridgeHost"]) {
      expect(rulesOf(card(id)!.querySelector("[title]")!)).not.toMatch(/colorPaletteRed/);
    }
  });

  it("gives a check with no card of its own a card, in the same place", () => {
    env = base({
      checks: checks({
        configLoaded: { ok: false, detail: "config.local.json is not valid JSON -- skipped" },
      }),
    });
    render(<EnvCard />);
    expect(card("summary")?.textContent).toContain("config.local.json could not be read");
    const own = within(document.querySelector<HTMLElement>("[data-env-promoted]")!).getByRole(
      "button",
      { name: "Fix Settings files in Settings" },
    );
    expect(own.closest("[data-env-card]")?.getAttribute("data-env-card")).toBe("configLoaded");
    // The grid keeps its four.
    expect(gridCards()).toHaveLength(4);
  });

  it("names how many fail when several do, each card promoted in the agent's order", () => {
    env = base({
      checks: checks({
        bridgeHost: { ok: false, detail: "no pwsh or powershell on PATH" },
        gitHistory: { ok: false, detail: ".git not found" },
      }),
    });
    render(<EnvCard />);
    expect(card("summary")?.textContent).toContain("2 checks failing");
    const order = Array.from(
      document.querySelectorAll("[data-env-promoted] > [data-env-card]"),
    ).map((c) => c.getAttribute("data-env-card"));
    expect(order).toEqual(["gitHistory", "bridgeHost"]);
  });
});

describe("named per card, and the design's answers", () => {
  it("a missing hub names itself, though three of its rows failed", () => {
    env = base({
      checks: checks({
        promptsVolume: { ok: false, detail: "~/hub -- not found", path: "~/hub" },
        promptsWritable: { ok: false, detail: "read-only" },
        gitHistory: { ok: false, detail: ".git not found -- storeSync is 'git'" },
      }),
    });
    render(<EnvCard />);
    expect(card("summary")?.textContent).toContain("Hub folder not found");
    expect(card("summary")?.textContent).toContain(`${TOTAL - 3} of ${TOTAL} checks pass`);
    const promoted = Array.from(
      document.querySelectorAll("[data-env-promoted] > [data-env-card]"),
    ).map((c) => c.getAttribute("data-env-card"));
    expect(promoted).toEqual(["hubFolder"]);
    expect(card("hubFolder")?.textContent).toContain("~/hub · not found");
  });

  it.each([
    ["archived", "not contacted -- archived", "Not contacted · archived"],
    ["local", "not configured (expected)", "Not configured"],
  ])(
    "an %s Space's tracker is information: one check fewer, the card plain",
    (_s, detail, line) => {
      env = base({ checks: checks({ adoReachable: { ok: true, info: true, detail } }) });
      render(<EnvCard />);
      expect(card("summary")?.textContent).toContain(`All ${TOTAL - 1} checks pass`);
      expect(card("tracker")?.textContent).toContain(line);
      expect(card("tracker")?.textContent).not.toMatch(/✓|!/);
      expect(rulesOf(card("tracker")!.querySelector("[title]")!)).not.toMatch(/colorPaletteRed/);
    },
  );

  it("Minimal with every check passing names the missing git, with the failing mark and a neutral pill", () => {
    env = base({ tier: 3 });
    render(<EnvCard />);
    expect(card("summary")?.getAttribute("data-health")).toBe("failing");
    expect(card("summary")?.textContent).toContain("No git on PATH");
    expect(card("summary")?.textContent).not.toContain("All ");
    const pill = screen.getByText("Minimal", { selector: ".fui-Badge, .fui-Badge *" });
    expect(rulesOf(pill.closest(".fui-Badge")!)).not.toMatch(/colorPaletteRed|colorStatusDanger/);
  });

  it("a Store sync read that failed is counted, promoted in the error colour, its › at storeSync", () => {
    env = base({
      hubSync: {
        storeSync: "git",
        state: "on",
        ahead: 0,
        behind: null,
        checkedAt: null,
        checkFailed: null,
        checking: false,
        error: "git status failed",
      },
    });
    render(<EnvCard />);
    expect(card("summary")?.textContent).toContain("Store sync could not be read");
    expect(card("summary")?.textContent).toContain(`${TOTAL} of ${TOTAL + 1} checks pass`);
    const sync = document.querySelector<HTMLElement>(
      '[data-env-promoted] [data-env-card="storeSync"]',
    )!;
    expect(sync.getAttribute("data-failing")).toBe("true");
    expect(rulesOf(sync.querySelector("[title]")!)).toMatch(/colorPaletteRedForeground1/);
    // It left the grouped row, which is not drawn empty.
    expect(document.querySelector('[aria-label="Sync and messages"]')).toBeNull();
    fireEvent.click(screen.getByRole("button", { name: "Fix Store sync in Settings" }));
    expect(openSettings).toHaveBeenCalledWith("storeSync");
  });

  it("a Store sync that is behind stays plain and in its group", () => {
    env = base({
      hubSync: {
        storeSync: "git",
        state: "on",
        ahead: 1,
        behind: 2,
        checkedAt: "2026-12-04T13:36:00Z",
        checkFailed: null,
        checking: false,
        error: null,
      },
    });
    render(<EnvCard />);
    expect(card("summary")?.getAttribute("data-health")).toBe("pass");
    const sync = card("storeSync")!;
    expect(sync.closest('[aria-label="Sync and messages"]')).toBeTruthy();
    expect(rulesOf(sync.querySelector("[title]")!)).not.toMatch(/colorPaletteRed/);
  });

  it("a failing Bridge host has no ›: its line carries the fix", () => {
    env = base({
      bridgeHost: { resolved: null, path: "" },
      checks: checks({
        bridgeHost: { ok: false, detail: "no pwsh or powershell on PATH -- install PowerShell 7" },
      }),
    });
    render(<EnvCard />);
    const bridge = card("bridgeHost")!;
    expect(bridge.getAttribute("data-failing")).toBe("true");
    expect(bridge.querySelector("button")).toBeNull();
    expect(bridge.querySelector("[data-tile-chevron]")).toBeNull();
    expect(bridge.textContent).toContain("No pwsh or powershell on PATH · install PowerShell 7");
  });

  it("a healthy Bridge host keeps its › to the agent's port", () => {
    env = base();
    render(<EnvCard />);
    fireEvent.click(screen.getByRole("button", { name: "Open Bridge host settings" }));
    expect(openSettings).toHaveBeenCalledWith(BRIDGE_HOST_OPENS);
  });

  it("draws no grouped row when Teams is on with no recipient and there is no hubSync", () => {
    env = base({
      features: { communication: true },
      communication: { recipients: [], retroChannel: "manager", postRetroSummary: true },
    });
    render(<EnvCard />);
    expect(document.querySelector('[aria-label="Sync and messages"]')).toBeNull();
  });
});

describe("information is never a check", () => {
  it("zero active cards is not a failure, and the line has no mark or colour", () => {
    env = base({
      checks: checks({
        activePrompts: { ok: true, info: true, count: 0, detail: "0 active prompts" },
      }),
    });
    render(<EnvCard />);
    expect(card("summary")?.getAttribute("data-health")).toBe("pass");
    const info = document.querySelector("[data-env-info]")!;
    expect(info.textContent).toBe("16 Spaces · 0 active prompts");
    expect(rulesOf(info)).not.toMatch(/colorPaletteRed|colorStatus/);
  });
});

describe("the summary opens the checks in place", () => {
  it("lists every check, and the panel keeps its height and its layout class", () => {
    env = base({ checks: checks({ identity: { ok: false, detail: "no identity" } }) });
    const rect = jest
      .spyOn(HTMLElement.prototype, "getBoundingClientRect")
      .mockImplementation(function (this: HTMLElement) {
        const height = this.matches("[data-env-body]") ? 412 : 0;
        return {
          height,
          width: 0,
          top: 0,
          left: 0,
          right: 0,
          bottom: height,
          x: 0,
          y: 0,
        } as DOMRect;
      });
    try {
      render(<EnvCard />);
      const panel = document.querySelector(".fui-Card")!;
      const panelClass = panel.getAttribute("class");
      const body = document.querySelector<HTMLElement>("[data-env-body]")!;
      const summary = within(card("summary")!).getAllByRole("button")[0];
      expect(summary.getAttribute("aria-expanded")).toBe("false");
      // The count is said once: by the subtitle that describes the button, not in its name too.
      // Named by its visible title, with what it does said after it (WCAG 2.5.3).
      expect(summary.hasAttribute("aria-label")).toBe(false);
      expect(
        within(card("summary")!).getByRole("button", {
          name: "Identity did not resolve. Show the checks",
        }),
      ).toBe(summary);
      const described = document.getElementById(summary.getAttribute("aria-describedby")!);
      expect(described?.textContent).toBe(`${TOTAL - 1} of ${TOTAL} checks pass`);
      expect(body.style.height).toBe("");

      fireEvent.click(summary);
      expect(summary.getAttribute("aria-expanded")).toBe("true");
      const list = document.querySelector("[data-env-checks]")!;
      expect(list.querySelectorAll("[data-check]")).toHaveLength(TOTAL);
      // Stated, not implied: a list drawn without bullets loses its role in Safari.
      expect(list.getAttribute("role")).toBe("list");
      expect(list.querySelector('[data-check="identity"]')?.getAttribute("data-ok")).toBe("false");
      // Information rows are not in the list of checks.
      expect(list.querySelector('[data-check="activePrompts"]')).toBeNull();
      // The body is pinned at the height it had, and scrolls; the panel's class is unchanged.
      expect(body.style.height).toBe("412px");
      expect(body.style.maxHeight).toBe("412px");
      expect(body.style.overflowY).toBe("auto");
      expect(panel.getAttribute("class")).toBe(panelClass);
      // A mark is a visual; its words are visually hidden text, not an aria-label.
      const failingMark = list.querySelector('[data-check="identity"]')!;
      expect(failingMark.textContent).toContain("fails");
      expect(list.querySelector("[aria-label]")).toBeNull();
      // The hub is written from the agent's path, never the machine's own.
      expect(list.querySelector('[data-check="promptsVolume"]')?.textContent).toContain(
        "~/hub · readable",
      );
      expect(list.textContent).not.toContain("/srv/people");
      // Joined as the cards' lines are: no agent " -- " in the list.
      expect(list.textContent).not.toContain(" -- ");
      // The list draws no error colour: its marks and words say it.
      expect(rulesOf(list)).not.toMatch(/colorPaletteRed|colorStatusDanger/);

      fireEvent.click(summary);
      expect(document.querySelector("[data-env-checks]")).toBeNull();
      expect(body.style.height).toBe("");
    } finally {
      rect.mockRestore();
    }
  });
});

describe("the grouped cards and the foot", () => {
  it("Store sync stands alone at full width with Teams off", () => {
    env = base({
      hubSync: {
        storeSync: "none",
        state: "off",
        ahead: null,
        behind: null,
        checkedAt: null,
        checkFailed: null,
        checking: false,
        error: null,
      },
    });
    render(<EnvCard />);
    const group = document.querySelector('[aria-label="Sync and messages"]')!;
    expect(Array.from(group.children).map((c) => c.getAttribute("data-env-card"))).toEqual([
      "storeSync",
    ]);
    expect(card("storeSync")?.querySelector("[title]")?.textContent).toBe("Off");
    expect(screen.queryByText("Sync the hub")).toBeNull();
  });

  it("draws no grouped row for an older agent with no hubSync and Teams off", () => {
    env = base();
    render(<EnvCard />);
    expect(document.querySelector('[aria-label="Sync and messages"]')).toBeNull();
  });

  it("the runtime line is the foot, under a hairline", () => {
    env = base();
    render(<EnvCard />);
    const foot = document.querySelector("[data-env-foot]")!;
    expect(foot.textContent).toContain("Version 1.10.0");
    expect(foot.textContent).toContain("Darwin arm64");
    expect(foot.textContent).toContain("Python 3.15.0");
    expect(foot.textContent).toContain("up ");
    expect(document.querySelector("[data-env-body] + hr")).toBeTruthy();
  });
});

describe("the tier pill", () => {
  it.each([
    [{ tier: 1, spaceStatus: "active" }, "Full"],
    [{ tier: 2, spaceStatus: "active" }, "Local"],
    [{ tier: 2, spaceStatus: "local" }, "Local"],
    [{ tier: 2, spaceStatus: "archive" }, "Archive"],
    [{ tier: 3, spaceStatus: "active" }, "Minimal"],
  ])("%o reads %s, never in the error colour", (over, word) => {
    env = base(over);
    render(<EnvCard />);
    const pill = screen.getByText(word, { selector: ".fui-Badge, .fui-Badge *" });
    expect(rulesOf(pill.closest(".fui-Badge")!)).not.toMatch(/colorPaletteRed|colorStatusDanger/);
  });
});

// A refused Azure DevOps sign-in (Tests/fixtures/ado-refusal/table.json, the table
// the CLI's Env row and the agent's /env are both held to): the tracker card and
// the summary name the refusal and its code, never "did not answer".
describe("a refused Azure DevOps sign-in", () => {
  const table = JSON.parse(
    fs.readFileSync(
      path.resolve(__dirname, "../../../../Tests/fixtures/ado-refusal/table.json"),
      "utf8",
    ),
  ) as {
    slug: string;
    rows: { case: string; read: string; code: string | null; detail: string }[];
  };
  const refused = table.rows.filter((r) => r.read === "refused");

  it("the table has refusals to draw", () => {
    expect(refused.length).toBeGreaterThanOrEqual(4);
  });

  const doc = `${REPOSITORY.url}/blob/main/docs/modules/ado.md#signing-in-with-a-personal-microsoft-account`;

  it.each(refused.map((r) => [r.case, r]))(
    "%s: the card says the state alone, and links how to sign in again",
    (_c, row) => {
      const nextStep = row.detail.slice(row.detail.indexOf(" -- ") + 4);
      env = base({
        tier: 2,
        tracker: "ado",
        checks: checks({
          adoReachable: {
            ok: false,
            detail: row.detail,
            refusal: { code: row.code!, nextStep },
          },
        }),
      });
      render(<EnvCard />);
      expect(card("summary")?.textContent).toContain(
        `Azure DevOps refused the sign-in (${row.code})`,
      );
      // The tile's line is exactly the state: no next step, no key, no doc path.
      const state = row.detail.slice(0, row.detail.indexOf(" -- "));
      const line = card("tracker")!.querySelector("[title]")!;
      expect(line.textContent).toBe(state.charAt(0).toUpperCase() + state.slice(1));
      // Nothing of the next step anywhere in the panel, the checks opened too.
      fireEvent.click(within(card("summary")!).getAllByRole("button")[0]);
      expect(document.querySelector("[data-env-checks]")).toBeTruthy();
      const panel = document.body.textContent ?? "";
      expect(panel).not.toContain(nextStep);
      expect(panel).not.toMatch(/sign in again \(az login|\.tenant|personal access token/);
      expect(panel).not.toMatch(/did not answer|unreachable/i);
      expect(document.body.innerHTML).not.toContain(`spaces.${table.slug}.tenant`);
      // One link, named, to the section the refusal points at: in the tile's slot
      // under its body, a sibling of the button and never inside it.
      const link = screen.getByRole("link", { name: "How to sign in again" });
      expect(link.getAttribute("href")).toBe(doc);
      expect(link.closest("button")).toBeNull();
      const tileButton = card("tracker")!.querySelector("button")!;
      expect(tileButton.contains(link)).toBe(false);
      expect(card("tracker")!.contains(link)).toBe(true);
      // Next in the tab order after the tile's button.
      expect(
        tileButton.compareDocumentPosition(link) & Node.DOCUMENT_POSITION_FOLLOWING,
      ).toBeTruthy();
      // Drawn as Fluent draws a link -- the theme's link colours and focus -- not a bare <a>.
      expect(link.classList.contains("fui-Link")).toBe(true);
      expect(link.getAttribute("target")).toBe("_blank");
      expect(link.getAttribute("rel")).toBe("noopener noreferrer");
      expect(link.getAttribute("title")).toBe("Opens docs/modules/ado.md on GitHub, in a new tab");
    },
  );

  it.each([
    ["the tracker answered", ok("connected (acme)")],
    ["the tracker did not answer", { ok: false, detail: "unreachable (acme)" }],
  ])("no link when nothing was refused: %s", (_c, check) => {
    env = base({ tier: check.ok ? 1 : 2, tracker: "ado", checks: checks({ adoReachable: check }) });
    render(<EnvCard />);
    expect(screen.queryByRole("link", { name: "How to sign in again" })).toBeNull();
    expect(document.querySelector("[data-env-sign-in-help]")).toBeNull();
  });
});

// The error colour is kept for losing the agent or a serious failure. A tracker that did not
// answer, or refused the sign-in, is a warning: the tracker card's dot and the summary's mark
// are the warning colour, and neither line nor title is coloured.
describe("the tone of a tracker that failed", () => {
  const refused: EnvCheck = {
    ok: false,
    detail: "refused the sign-in (acme, TF400813) -- sign in again (az login)",
    refusal: { code: "TF400813", nextStep: "sign in again (az login)" },
  };
  it.each([
    ["did not answer", { ok: false, detail: "unreachable (acme)" } as EnvCheck],
    ["refused the sign-in", refused],
  ])("%s: a warning dot and mark, the line and the title plain", (_c, check) => {
    env = base({ tier: 2, tracker: "ado", checks: checks({ adoReachable: check }) });
    render(<EnvCard />);
    const tracker = card("tracker")!;
    expect(tracker.getAttribute("data-failing")).toBe("true");
    expect(tracker.getAttribute("data-tone")).toBe("warning");
    const dot = tracker.querySelector("[data-tone]")!;
    expect(dot.getAttribute("data-tone")).toBe("warning");
    expect(rulesOf(dot)).toMatch(/colorStatusWarningForeground1/);
    // The state line in the tile's secondary text colour, like every other state line.
    const line = tracker.querySelector("[title]")!;
    expect(rulesOf(line)).toMatch(/colorNeutralForeground3/);
    expect(rulesOf(line)).not.toMatch(/colorPaletteRed|colorStatusDanger|colorStatusWarning/);
    // The summary: a warning mark, its title in the normal text colour.
    const summary = card("summary")!;
    expect(summary.getAttribute("data-tone")).toBe("warning");
    const mark = summary.querySelector("[data-tone]")!;
    expect(mark.textContent).toBe("!");
    expect(rulesOf(mark)).toMatch(/colorStatusWarningForeground1/);
    expect(rulesOf(mark)).toMatch(/colorNeutralForegroundInverted/);
    // No red anywhere in the panel.
    expect(allRules()).not.toMatch(/colorPaletteRed|colorStatusDanger/);
  });

  it("a tracker that is not configured is neutral: no dot, no mark of failure", () => {
    env = base({
      tracker: "ado",
      checks: checks({ adoReachable: ok("not configured (expected)") }),
    });
    render(<EnvCard />);
    expect(card("tracker")?.getAttribute("data-failing")).toBeNull();
    expect(card("tracker")?.textContent).toContain("Not configured");
    expect(card("summary")?.getAttribute("data-tone")).toBe("pass");
    expect(allRules()).not.toMatch(/colorPaletteRed|colorStatusDanger|colorStatusWarning/);
  });

  it("another card failing beside it keeps the error colour, and the summary takes it", () => {
    env = base({
      tier: 2,
      tracker: "ado",
      checks: checks({
        adoReachable: { ok: false, detail: "unreachable (acme)" },
        identity: { ok: false, detail: "no identity" },
      }),
    });
    render(<EnvCard />);
    expect(card("tracker")?.getAttribute("data-tone")).toBe("warning");
    expect(card("identity")?.getAttribute("data-tone")).toBe("danger");
    expect(rulesOf(card("identity")!.querySelector("[data-tone]")!)).toMatch(
      /colorStatusDangerBackground3/,
    );
    expect(card("summary")?.getAttribute("data-tone")).toBe("danger");
  });

  it("an agent that did not answer is the error, the one red that stays", () => {
    agentLost = true;
    render(<EnvCard />);
    const alert = screen.getByRole("alert");
    expect(alert.textContent).toContain("The agent did not answer.");
    expect(rulesOf(alert)).toMatch(/colorPaletteRedForeground1/);
  });
});
