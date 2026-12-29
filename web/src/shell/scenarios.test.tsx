/**
 * THE SCENARIO GRID, executable (docs/SCENARIOS.md is the same grid in words).
 *
 * The owner's rule: "we need to make sure all the different tier states and
 * configurations still solid and if you turn off and on modules" -- and "do
 * we have a definition or grid that shows all the different scenarios --
 * tests -- what our expectations are". This is it for the web half: the REAL
 * module registry (nothing mocked but two ESM markdown packages and the
 * browser's matchMedia), one row per configuration, and for each row what a
 * person sees -- which modules run, what the Space anchor at the left of the
 * nav is (Home, drawn as the Space pill), which nav tabs follow it,
 * what Home's strip reads, what System holds. A module is turned on and off by changing one
 * flag in the row's env, which is exactly what the settings drawer does.
 *
 * The other halves' grids: the ADO-enabled table (Tests/fixtures/ado-enabled/
 * table.json, read by tkTestToolkit -Setup and Tests/test_ado_enabled.py), the
 * tier parity table (Tests/test_tier_parity.py), and the flag scope rules
 * (Tests/test_features.py).
 */
(globalThis as unknown as { matchMedia: unknown }).matchMedia = (query: string) => ({
  matches: false,
  media: query,
  addEventListener: () => {},
  removeEventListener: () => {},
});
jest.mock("react-markdown", () => ({ __esModule: true, default: () => null }));
jest.mock("remark-gfm", () => ({ __esModule: true, default: () => null }));

import {
  activeModules,
  isChromeless,
  moduleCards,
  moduleSystemTabs,
  moduleHomeTabs,
  moduleNavSplit,
  moduleRoutes,
  moduleSlot,
  modules,
} from "./registry";
import type { CardContext } from "./registry";
import type { EnvStatus, HowIWork, SpaceInfo } from "./api";
import { drawerSections, filterControl } from "../modules/ado/homeTabs";
import { CARD_URL_AXES, cardFiltersInAddress } from "./cardFilters";
import { boardPlanAxes } from "../modules/ado/focusFilterAxes";
import { FOCUS_BAR_URL_AXES } from "../modules/ado/focusChoices";
import { cardActions } from "../modules/ado/cardActions";
import { summaryTiles } from "../modules/ado/summaryTiles";
import {
  LANES,
  laneFor,
  laneHint,
  lanesFor,
  legalMoves,
  whyNotAMove,
} from "../modules/ado/legalMoves";
import { LANE_FIELD_KEY, laneLabel } from "../modules/ado/laneNames";
import { countInPlay, inPlayLine } from "../modules/ado/inPlay";
import { ARCHIVED_FILTER, deckListView } from "../modules/deck/deckList";
import { DeckState } from "../modules/deck/decks/types";
import { AZURE_DEMO_SPACE } from "./consts";
import { CARD_LINE_SLOT, HOME_BANNER_SLOT } from "./slots";
import type { StatusResponse } from "../modules/ado/api.ado";
import { fireEvent, render, screen } from "@testing-library/react";
import { PageGrid } from "./cards";
import { isShortPanel } from "./panelHeight";
import { AvatarMenu } from "./AvatarMenu";
import { menuReleases, onLoadReleases } from "./releaseNotes";
import { signInCommand } from "./SignInStrip";
import { SPACE_QUICK_MENU_THRESHOLD } from "./SpaceQuickMenu";
import {
  SPACES_FILTERS,
  cardsPhrase,
  filterSpaces,
  githubRowLine,
  readsVisibility,
  spaceBucket,
  spaceLifecycleActions,
} from "../modules/studio/foyer";
import { visibilityLabel } from "../shared/visibility";
import { RITUALS, SIGN_IN, STATUS, USAGE, VISIBILITY } from "./consts";
import {
  WORKFLOW_ENTRIES,
  answerChoices,
  answerLive,
  answerStored,
  answerTarget,
  entryAnchor,
} from "./settingsWorkflows";
import type { SpaceBucket, SpaceLifecycleAction } from "../modules/studio/foyer";
import { promptSets, spaceWorkflow } from "../modules/studio/prompts";
import type { PromptRow, PromptWorkflow } from "../modules/studio/api.studio";
import { itemFacts, itemRef, itemSpoken } from "../modules/solitaireAgile/itemRef";
import { chairSuggestion } from "../modules/solitaireAgile/suggestion";
import {
  briefSansCorner,
  cornerOf,
  cornerSentence,
  hasChevron,
  isReached,
} from "../modules/solitaireAgile/corner";
import { pendingAwards, awardStage, AWARD_SEEN_KEY } from "../modules/solitaireAgile/award";
import { resetCelebrateMemory } from "../modules/solitaireAgile/celebrate";
import { pageIndex, releasePages } from "../modules/solitaireAgile/releases";
import type { ReleasesResponse } from "../modules/solitaireAgile/api.solitaireAgile";
import type { Milestone } from "../modules/ado/api.ado";
import type { AgendaItem, StandupResponse } from "../modules/solitaireAgile/api.solitaireAgile";
import { agendaArg, agendaFact, sinceHeading } from "../modules/solitaireAgile/agenda";
import { MEMBER_SEATS, ROOM_WINDOWS, dealRoom } from "../modules/solitaireAgile/stage/seats";
import fs from "node:fs";
import path from "node:path";

type Status = EnvStatus["spaceStatus"];
type Tracker = NonNullable<EnvStatus["tracker"]>;

function env(o: {
  status: Status;
  tier: number;
  tracker: Tracker;
  features?: Record<string, boolean>;
}): EnvStatus {
  return {
    machine: "m",
    os: "macOS",
    container: false,
    tier: o.tier,
    tierLabel: `Tier ${o.tier}`,
    spaceStatus: o.status,
    features: o.features ?? {},
    tracker: o.tracker,
    anthropicConfigured: false,
    uptime: 1,
    checks: {},
    config: {
      org: null,
      projects: [],
      promptsFolder: "x",
      activeSpace: "x",
      spaces: [{ slug: "x", name: "X", status: o.status } as never],
    },
  };
}

function ctxFor(e: EnvStatus | undefined): CardContext {
  return {
    env: e,
    filterValue: "",
    stateFilter: "All",
    stateOptions: ["All"],
    activeRepo: null,
    typeFilter: "All",
    linkFilter: "All",
    activeSkillTag: null,
    setActiveSkillTag: () => {},
  };
}

/** System's tab strip as `Label:card+card`, one string per tab. */
function seeSystemTabs(e: EnvStatus | undefined) {
  return moduleSystemTabs(activeModules(modules, e), ctxFor(e)).map(
    (t) => `${t.label}:${t.cards.map((c) => String(c.key)).join("+")}`,
  );
}

function see(e: EnvStatus | undefined) {
  const ctx = ctxFor(e);
  const active = activeModules(modules, e);
  const { anchor, tabs } = moduleNavSplit(active, ctx);
  return {
    modules: active.map((m) => m.id),
    anchor: anchor?.label,
    nav: tabs.map((n) => n.label),
    home: moduleHomeTabs(active, ctx).map((t) => t.label),
    system: moduleCards(active, ctx, "system").map((c) => String(c.key)),
  };
}

function TallStub({ id }: { id: string }) {
  return <b data-stub={id} />;
}
function ShortStub({ id }: { id: string }) {
  return <i data-short-stub={id} />;
}
ShortStub.shortPanel = true;

const ALL_ON = {
  growth: true,
  communication: true,
  deck: true,
  organize: true,
  solitaireAgile: true,
  lounge: true,
};
// Home is not a tab: it is the anchor every row names. The tabs after
// the divider start at System.
const CORE_NAV = ["System", "Daily"];
// The core: the cards (the ado module) and, since D-S13, the Studio --
// no flag, on every Space. Its tab keeps its place among the modules' tabs:
// after Growth and Organize, before Team Agile and the Lounge.
const CORE: ReturnType<typeof see>["modules"] = ["ado", "studio"];
const SYSTEM = ["env", "modules", "log"];

// [name, env, what you see]
const rows: [string, EnvStatus | undefined, ReturnType<typeof see>][] = [
  [
    "env not loaded: the core alone, nothing guessed",
    undefined,
    {
      anchor: "Home",
      modules: CORE,
      nav: [...CORE_NAV, "Studio"],
      home: ["Focus"],
      system: SYSTEM,
    },
  ],
  [
    "ADO active, Tier 1, no modules: Focus | Board | Sprint | Actions; System has Test Health",
    env({ status: "active", tier: 1, tracker: "ado" }),
    {
      anchor: "Home",
      modules: CORE,
      nav: [...CORE_NAV, "Studio"],
      home: ["Focus", "Board", "Sprint", "Actions"],
      system: [...SYSTEM, "test-health"],
    },
  ],
  [
    "ADO active, Tier 2 (Azure DevOps unreachable): no Actions, Sprint only with sprint awareness",
    env({ status: "active", tier: 2, tracker: "ado" }),
    {
      anchor: "Home",
      modules: CORE,
      nav: [...CORE_NAV, "Studio"],
      home: ["Focus", "Board"],
      system: [...SYSTEM, "test-health"],
    },
  ],
  [
    "ADO active, Tier 2, sprint awareness on: Sprint comes back",
    env({ status: "active", tier: 2, tracker: "ado", features: { sprintAwareness: true } }),
    {
      anchor: "Home",
      modules: CORE,
      nav: [...CORE_NAV, "Studio"],
      home: ["Focus", "Board", "Sprint"],
      system: [...SYSTEM, "test-health"],
    },
  ],
  [
    "ADO active, Tier 3 (no az at all): Focus and Board; System loses Test Health",
    env({ status: "active", tier: 3, tracker: "ado" }),
    {
      anchor: "Home",
      modules: CORE,
      nav: [...CORE_NAV, "Studio"],
      home: ["Focus", "Board"],
      system: SYSTEM,
    },
  ],
  [
    "local space (Demo), Tier 3: the Board alone -- one tab, no strip",
    env({ status: "local", tier: 3, tracker: "none" }),
    {
      anchor: "Home",
      modules: CORE,
      nav: [...CORE_NAV, "Studio"],
      home: ["Board"],
      system: SYSTEM,
    },
  ],
  [
    "GitHub space, Tier 1: Issues | Board | Backlog | Stats | Design | Docs -- Design reads the repo's design/ and spec/ (Studio S2), Docs its README and docs/",
    env({ status: "active", tier: 1, tracker: "github" }),
    {
      anchor: "Home",
      modules: CORE,
      nav: [...CORE_NAV, "Studio"],
      home: ["Issues", "Board", "Backlog", "Stats", "Design", "Docs"],
      system: [...SYSTEM, "test-health"],
    },
  ],
  [
    "GitHub space, Tier 2 (gh signed out): the Board and the Backlog list -- its cards are a folder read",
    env({ status: "active", tier: 2, tracker: "github" }),
    {
      anchor: "Home",
      modules: CORE,
      nav: [...CORE_NAV, "Studio"],
      home: ["Board", "Backlog"],
      system: [...SYSTEM, "test-health"],
    },
  ],
  [
    "archived space: Focus holds the retrospective, no Board, no Daily",
    env({ status: "archive", tier: 1, tracker: "ado" }),
    {
      anchor: "Home",
      modules: CORE,
      nav: ["System", "Studio"],
      home: ["Focus"],
      system: [...SYSTEM, "test-health"],
    },
  ],
  [
    "every module switched on, ADO active Tier 1: the whole nav but Team Agile (the Space is on a team); Decks hides under Growth, Meetings under Organize",
    env({
      status: "active",
      tier: 1,
      tracker: "ado",
      features: { ...ALL_ON, solitaireAgile: false },
    }),
    {
      anchor: "Home",
      modules: ["ado", "growth", "communication", "deck", "organize", "studio", "lounge"],
      nav: [...CORE_NAV, "Growth", "Organize", "Studio", "Lounge"],
      home: ["Focus", "Board", "Sprint", "Actions"],
      system: [...SYSTEM, "test-health"],
    },
  ],
  [
    "growth alone: its nav entry, nothing else changes",
    env({ status: "active", tier: 1, tracker: "ado", features: { growth: true } }),
    {
      anchor: "Home",
      modules: ["ado", "growth", "studio"],
      nav: [...CORE_NAV, "Growth", "Studio"],
      home: ["Focus", "Board", "Sprint", "Actions"],
      system: [...SYSTEM, "test-health"],
    },
  ],
  [
    "communication alone: Meetings shows (Organize is off, so nothing hides it)",
    env({ status: "active", tier: 1, tracker: "ado", features: { communication: true } }),
    {
      anchor: "Home",
      modules: ["ado", "communication", "studio"],
      nav: [...CORE_NAV, "Meetings", "Studio"],
      home: ["Focus", "Board", "Sprint", "Actions"],
      system: [...SYSTEM, "test-health"],
    },
  ],
  [
    "deck alone: Decks shows (Growth is off, so nothing hides it)",
    env({ status: "active", tier: 1, tracker: "ado", features: { deck: true } }),
    {
      anchor: "Home",
      modules: ["ado", "deck", "studio"],
      nav: [...CORE_NAV, "Decks", "Studio"],
      home: ["Focus", "Board", "Sprint", "Actions"],
      system: [...SYSTEM, "test-health"],
    },
  ],
  [
    "organize alone: Organize shows",
    env({ status: "active", tier: 1, tracker: "ado", features: { organize: true } }),
    {
      anchor: "Home",
      modules: ["ado", "organize", "studio"],
      nav: [...CORE_NAV, "Organize", "Studio"],
      home: ["Focus", "Board", "Sprint", "Actions"],
      system: [...SYSTEM, "test-health"],
    },
  ],
  [
    "lounge alone: Lounge shows, LAST; System is unchanged (the Face card lives in the room)",
    env({ status: "active", tier: 1, tracker: "ado", features: { lounge: true } }),
    {
      anchor: "Home",
      modules: ["ado", "studio", "lounge"],
      nav: [...CORE_NAV, "Studio", "Lounge"],
      home: ["Focus", "Board", "Sprint", "Actions"],
      system: [...SYSTEM, "test-health"],
    },
  ],
  [
    "the Studio is core (D-S13): a features.studio left in config, true or false, changes nothing -- the tab is there either way",
    env({ status: "active", tier: 1, tracker: "github", features: { studio: false } }),
    {
      anchor: "Home",
      modules: CORE,
      nav: [...CORE_NAV, "Studio"],
      home: ["Issues", "Board", "Backlog", "Stats", "Design", "Docs"],
      system: [...SYSTEM, "test-health"],
    },
  ],
  [
    "the Studio on an ADO Space, with a leftover features.studio true: the same tab, and Home's strip is unchanged (the foyer is its own tab)",
    env({ status: "active", tier: 1, tracker: "ado", features: { studio: true } }),
    {
      anchor: "Home",
      modules: CORE,
      nav: [...CORE_NAV, "Studio"],
      home: ["Focus", "Board", "Sprint", "Actions"],
      system: [...SYSTEM, "test-health"],
    },
  ],
  [
    "solitaireAgile alone, on a GitHub Space answered With agents: Team Agile shows, after the Studio's place and before the Lounge's; Home's strip is unchanged (the standup is its own tab, reading the Space's issues and its cards, joined on the id)",
    env({ status: "active", tier: 1, tracker: "github", features: { solitaireAgile: true } }),
    {
      anchor: "Home",
      modules: ["ado", "studio", "solitaireAgile"],
      nav: [...CORE_NAV, "Studio", "Team Agile"],
      home: ["Issues", "Board", "Backlog", "Stats", "Design", "Docs"],
      system: [...SYSTEM, "test-health"],
    },
  ],
  [
    "solitaireAgile switched on, on an ADO Space: the Space is on a team, so the agent serves the flag off -- no tab; their board holds the rituals",
    env({ status: "active", tier: 1, tracker: "ado", features: { solitaireAgile: false } }),
    {
      anchor: "Home",
      modules: CORE,
      nav: [...CORE_NAV, "Studio"],
      home: ["Focus", "Board", "Sprint", "Actions"],
      system: [...SYSTEM, "test-health"],
    },
  ],
  [
    "a flag answered NO is the same as absent: off means absent",
    env({
      status: "active",
      tier: 1,
      tracker: "ado",
      features: {
        growth: false,
        lounge: false,
        deck: false,
        organize: false,
        communication: false,
        solitaireAgile: false,
      },
    }),
    {
      anchor: "Home",
      modules: CORE,
      nav: [...CORE_NAV, "Studio"],
      home: ["Focus", "Board", "Sprint", "Actions"],
      system: [...SYSTEM, "test-health"],
    },
  ],
  [
    "modules on a local space: the add-ons are the engineer's, so they show on Demo too -- all but Team Agile, which a Space with no tracker answers alone",
    env({
      status: "local",
      tier: 3,
      tracker: "none",
      features: { ...ALL_ON, solitaireAgile: false },
    }),
    {
      anchor: "Home",
      modules: ["ado", "growth", "communication", "deck", "organize", "studio", "lounge"],
      nav: [...CORE_NAV, "Growth", "Organize", "Studio", "Lounge"],
      home: ["Board"],
      system: SYSTEM,
    },
  ],
  [
    "modules on a GitHub space: the same add-ons, the gh strip -- and Team Agile, the Space answered With agents",
    env({ status: "active", tier: 1, tracker: "github", features: ALL_ON }),
    {
      anchor: "Home",
      modules: [
        "ado",
        "growth",
        "communication",
        "deck",
        "organize",
        "studio",
        "solitaireAgile",
        "lounge",
      ],
      nav: [...CORE_NAV, "Growth", "Organize", "Studio", "Team Agile", "Lounge"],
      home: ["Issues", "Board", "Backlog", "Stats", "Design", "Docs"],
      system: [...SYSTEM, "test-health"],
    },
  ],
];

describe("the scenario grid: what each configuration shows", () => {
  it.each(rows)("%s", (_name, e, expected) => {
    expect(see(e)).toEqual(expected);
  });

  it("turning a module on and off is one flag, and the product follows at once", () => {
    const off = env({ status: "active", tier: 1, tracker: "ado", features: { lounge: false } });
    const on = env({ status: "active", tier: 1, tracker: "ado", features: { lounge: true } });
    expect(see(off).nav).not.toContain("Lounge");
    expect(see(on).nav).toContain("Lounge");
    expect(see(off).system).toEqual(see(on).system);
  });

  // The Claude Code burn tile follows /env's claudeUsage (consts.json usage.envFlag,
  // the CLI's Claude Code usage inventory row): on, it is System's last card on any
  // Space and tier; off or absent, there is no tile and nothing asks /usage/burn.
  // The Organize tab's second page, Reference (#441): one flag gives the page and
  // the document's reading room as routes; off, neither exists.
  it("Organize's Reference page and reading room are routes only where organize is on", () => {
    const routes = (features: Record<string, boolean>) =>
      moduleRoutes(
        activeModules(modules, env({ status: "active", tier: 1, tracker: "ado", features })),
      )
        .map((r) => r.path)
        .filter((p) => (p ?? "").startsWith("/organize"));
    expect(routes({ organize: true })).toEqual([
      "/organize",
      "/organize/reference",
      "/organize/reference/:name",
    ]);
    expect(routes({ organize: false })).toEqual([]);
  });

  it("System's tabs: Overview holds the at-a-glance cards, Agents the burn, and an empty tab is absent", () => {
    const withUsage = (e: EnvStatus, on: boolean) => ({ ...e, [USAGE.envFlag]: on }) as EnvStatus;
    const ado1 = env({ status: "active", tier: 1, tracker: "ado" });
    expect(seeSystemTabs(withUsage(ado1, true))).toEqual([
      "Overview:env+modules+log+test-health",
      "Agents:burn",
    ]);
    expect(seeSystemTabs(withUsage(ado1, false))).toEqual(["Overview:env+modules+log+test-health"]);
  });

  // The real cards' own declarations, laid out by the real grid: each card the
  // module returns is stood in for by a stub that keeps only whether the card
  // declares itself short, so the rows are the page's without a store.
  it("System's layout at 900px and up: Modules last, beside Test Health or alone; the burn on its own tab", () => {
    const win = window as unknown as { matchMedia: unknown };
    const before = win.matchMedia;
    win.matchMedia = (query: string) => ({
      matches: true,
      media: query,
      addEventListener: () => {},
      removeEventListener: () => {},
    });
    try {
      const rowsOf = (e: EnvStatus, tab: string) => {
        const cards = moduleSystemTabs(activeModules(modules, e), ctxFor(e)).find(
          (t) => t.label === tab,
        )!.cards;
        const { container } = render(
          <PageGrid>
            {cards.map((c) =>
              isShortPanel(c) ? (
                <ShortStub key={String(c.key)} id={String(c.key)} />
              ) : (
                <TallStub key={String(c.key)} id={String(c.key)} />
              ),
            )}
          </PageGrid>,
        );
        return Array.from(container.querySelectorAll("[data-panel-row]")).map((row) =>
          Array.from(row.children).map(
            (el) =>
              el.getAttribute("data-stub") ??
              el.getAttribute("data-short-stub") ??
              Array.from(el.children).map((c) => c.getAttribute("data-short-stub")),
          ),
        );
      };
      const withUsage = (e: EnvStatus) => ({ ...e, [USAGE.envFlag]: true }) as EnvStatus;
      const tier2 = withUsage(env({ status: "active", tier: 2, tracker: "ado" }));
      const tier3 = withUsage(env({ status: "local", tier: 3, tracker: "none" }));
      expect(rowsOf(tier2, "Overview")).toEqual([
        ["env", "log"],
        ["test-health", ["modules"]],
      ]);
      expect(rowsOf(tier3, "Overview")).toEqual([["env", "log"], [["modules"]]]);
      expect(rowsOf(tier2, "Agents")).toEqual([[["burn"]]]);
    } finally {
      win.matchMedia = before;
    }
  });

  it("System's Claude Code burn tile is there where the usage flag is on, and absent where not", () => {
    const withUsage = (e: EnvStatus, on: boolean | undefined) =>
      ({ ...e, [USAGE.envFlag]: on }) as EnvStatus;
    const ado1 = env({ status: "active", tier: 1, tracker: "ado" });
    const local3 = env({ status: "local", tier: 3, tracker: "none" });
    expect(see(withUsage(ado1, true)).system).toEqual([...SYSTEM, "test-health", "burn"]);
    expect(see(withUsage(local3, true)).system).toEqual([...SYSTEM, "burn"]);
    for (const off of [false, undefined]) {
      expect(see(withUsage(ado1, off)).system).toEqual([...SYSTEM, "test-health"]);
      expect(see(withUsage(local3, off)).system).toEqual(SYSTEM);
    }
  });

  // The Stats cell on a GitHub Space: the Issue Report, the Milestones
  // card beside it, then the deploys. An ADO Space has no Stats tab to hold
  // one, and a Tier 2 GitHub Space no tab at all -- so nothing fetches there.
  it("Stats on a GitHub Space, Tier 1, holds the Issue Report, Milestones and Deploys", () => {
    const stats = (e: EnvStatus) => {
      const ctx: CardContext = {
        env: e,
        filterValue: "",
        stateFilter: "All",
        stateOptions: ["All"],
        activeRepo: null,
        typeFilter: "All",
        linkFilter: "All",
        activeSkillTag: null,
        setActiveSkillTag: () => {},
      };
      const tab = moduleHomeTabs(activeModules(modules, e), ctx).find((t) => t.id === "sprint");
      return tab ? tab.cards.map((c) => String(c.key)) : [];
    };
    expect(stats(env({ status: "active", tier: 1, tracker: "github" }))).toEqual([
      "issue-report",
      "milestones",
      "deploys",
    ]);
    expect(stats(env({ status: "active", tier: 2, tracker: "github" }))).toEqual([]);
    expect(stats(env({ status: "active", tier: 1, tracker: "ado" }))).not.toContain("milestones");
  });

  // The Backlog cell: a GitHub Space's ranked list, its own tab after the Board at
  // every tier (its cards are a folder read). A local Space and an Azure DevOps
  // one have no such tab -- no strip entry, no card, so nothing reads GET /api/backlog.
  it("the Backlog list is a GitHub Space's alone: absent on a local Space and on Azure DevOps", () => {
    const ranked = (e: EnvStatus) => {
      const ctx: CardContext = {
        env: e,
        filterValue: "",
        stateFilter: "All",
        stateOptions: ["All"],
        activeRepo: null,
        typeFilter: "All",
        linkFilter: "All",
        activeSkillTag: null,
        setActiveSkillTag: () => {},
      };
      const tab = moduleHomeTabs(activeModules(modules, e), ctx).find((t) => t.id === "ranked");
      return tab ? [tab.label, tab.path, ...tab.cards.map((c) => String(c.key))] : [];
    };
    const want = ["Backlog", "/ranked", "backlog-list"];
    expect(ranked(env({ status: "active", tier: 1, tracker: "github" }))).toEqual(want);
    expect(ranked(env({ status: "active", tier: 2, tracker: "github" }))).toEqual(want);
    expect(ranked(env({ status: "local", tier: 3, tracker: "github" }))).toEqual([]);
    expect(ranked(env({ status: "local", tier: 3, tracker: "none" }))).toEqual([]);
    expect(ranked(env({ status: "active", tier: 1, tracker: "ado" }))).toEqual([]);
    expect(ranked(env({ status: "archive", tier: 1, tracker: "github" }))).toEqual([]);
  });

  // The filters, by tab: ToolKit's card filters wherever cards are
  // drawn, the ADO repo row on an Azure DevOps Space, the GitHub issue filters
  // on a GitHub Space's Issues tab -- and nothing where no section reaches a card.
  it("the filters hold what reaches the tab: cards, ADO's repos, or the Issues", () => {
    const ado = env({ status: "active", tier: 1, tracker: "ado" });
    const gh = env({ status: "active", tier: 1, tracker: "github" });
    expect(drawerSections(ado, "cards")).toEqual(["search", "cards", "ado"]);
    expect(drawerSections(ado, "board")).toEqual(["search", "cards", "ado"]);
    expect(drawerSections(gh, "backlog")).toEqual(["search", "issues"]);
    expect(drawerSections(gh, "board")).toEqual(["search", "cards"]);
    // Design filters by kind, Docs by folder; Stats by nothing, by design.
    expect(drawerSections(gh, "design")).toEqual(["search", "kind"]);
    expect(drawerSections(gh, "docs")).toEqual(["search", "folder"]);
    expect(drawerSections(gh, "sprint")).toEqual([]);
    expect(drawerSections(ado, "sprint")).toEqual([]);
  });

  // "The choices are the address's": the card filters on every Space, a GitHub Board's
  // included, once /env has answered.
  it("the card choices are the address's on every Space", () => {
    for (const tracker of ["ado", "github", "none"] as const) {
      expect(cardFiltersInAddress(env({ status: "active", tier: 1, tracker }))).toBe(true);
    }
    expect(cardFiltersInAddress(undefined)).toBe(false);
  });

  // The Board's cells: its Release, Sprint and Tag are the bar's axes on every Space, in
  // the address beside the other card choices, each drawn only where a card carries one.
  it("the Board's release, sprint and tag are the bar's axes, in the address", () => {
    expect(CARD_URL_AXES.map((a) => a.key)).toEqual(
      expect.arrayContaining(["release", "sprint", "tag"]),
    );
    const card = (sprint: string, milestone: string, tags: string[]) =>
      ({ file: "Task1-a.prompt.md", status: STATUS.active, sprint, milestone, tags }) as never;
    expect(boardPlanAxes([card("Sprint 9", "M2", ["docs"])]).map((a) => a.label)).toEqual([
      "Release",
      "Sprint",
      "Tag",
    ]);
    expect(boardPlanAxes([card("--", "", [])])).toEqual([]);
    // The Board row's Why: type, link, project and lane are Focus's too; release, sprint
    // and tag are the Board's alone, so Focus's bar neither reads nor clears them.
    const focus = FOCUS_BAR_URL_AXES.map((a) => a.key);
    expect(focus).toEqual(expect.arrayContaining(["type", "link", "project", "lane"]));
    for (const k of ["release", "sprint", "tag"]) expect(focus).not.toContain(k);
  });

  // Every page leads with the search-and-filters bar, above the strip, on every tab: a
  // GitHub Space's, an Azure DevOps Space's (Focus and the rest), a local Space's Board.
  // No drawer anywhere.
  it("every Space's page has the search-and-filters bar on every tab, and no drawer", () => {
    expect(filterControl(env({ status: "active", tier: 1, tracker: "github" }), "backlog")).toBe(
      "bar",
    );
    expect(filterControl(env({ status: "active", tier: 1, tracker: "ado" }), "cards")).toBe("bar");
    expect(filterControl(env({ status: "active", tier: 1, tracker: "ado" }), "board")).toBe("bar");
    expect(filterControl(env({ status: "active", tier: 1, tracker: "ado" }), "sprint")).toBe("bar");
    expect(filterControl(env({ status: "active", tier: 1, tracker: "ado" }), "actions")).toBe(
      "bar",
    );
    expect(filterControl(env({ status: "local", tier: 3, tracker: "none" }), "board")).toBe("bar");
  });

  // Team Agile's played standup is Team Agile's route, not the deck
  // module's: it plays with features.deck off, and it is absent with
  // features.solitaireAgile off whatever the deck flag says.
  it("the played standup follows Team Agile's flag, not the deck's", () => {
    const at = (features: Record<string, boolean>) => {
      const active = activeModules(
        modules,
        env({ status: "active", tier: 1, tracker: "github", features }),
      );
      return {
        route: moduleRoutes(active).some((r) => r.path === "/deck/ritual/standup"),
        chromeless: isChromeless(active, "/deck/ritual/standup"),
      };
    };
    expect(at({ solitaireAgile: true, deck: false })).toEqual({ route: true, chromeless: true });
    expect(at({ solitaireAgile: false, deck: true }).route).toBe(false);
    expect(at({ solitaireAgile: false, deck: false })).toEqual({ route: false, chromeless: false });
  });

  // The joined source (source: both) puts cards among the issues, and the page
  // and the played deck read an item one way: a number is an issue (#n, linked),
  // otherwise a card (its id, no link). Held in full by stage/standupDeck.test.tsx.
  it("the played standup names an issue #<n> and a card by its id, never #null", () => {
    const issue = { number: 143, title: "A", url: "https://example.test/143" };
    const card = { number: null, id: "2HNU", title: "B", url: "", path: "current/x.md" };
    expect([itemRef(issue), itemRef(card)]).toEqual(["#143", "2HNU"]);
    expect([itemSpoken(issue), itemSpoken(card)]).toEqual(["issue 143, A", "card 2HNU, B"]);
    expect(itemFacts(issue).url).toBe("https://example.test/143");
    expect(itemFacts(card)).toEqual({ title: "B", label: "2HNU", path: "current/x.md" });
  });

  // The played standup's room (docs/SCENARIOS.md, "Team Agile's standup"): nine windows
  // whatever the Space's size -- the chair, the round the response carries in its
  // order (the members, then the invented cast members that fill the seats the size
  // counts), and an empty desk in every other window, each with its own mug -- and
  // the page's door to the size is the settings entry's own anchor. Held in full by
  // stage/standupDeck.test.tsx ("no silent face").
  it("the played standup seats the round and an empty desk in the rest", () => {
    const worker = (label: string, present?: boolean) => ({
      label,
      name: label,
      yesterday: [],
      today: [],
      blockers: [],
      empty: true,
      excuse: "",
      status: [],
      ...(present === undefined ? {} : { present }),
    });
    const spoken = (label: string, cast: boolean) => ({
      label,
      name: label,
      yesterday: [],
      today: [],
      blockers: [],
      prose: [],
      cast,
    });
    const room = (workers: StandupResponse["workers"], invented: string[] = []) => {
      const r = dealRoom({
        asOf: "2026-10-02T09:00:00-04:00",
        workers,
        work: {
          queue: { walk: [], decide: [], look: [] },
          workers: [
            ...workers.filter((w) => w.present !== false).map((w) => spoken(w.label, false)),
            ...invented.map((id) => spoken(id, true)),
          ],
          queueProse: [],
          text: "",
        },
      });
      return [r.members.length, r.desks.length, new Set(r.desks.map((d) => d.look)).size];
    };
    // A room of three: two present, six desks, six mugs.
    expect(room([worker("a", true), worker("b", false), worker("c", true)])).toEqual([2, 6, 6]);
    // The size fills the room: one member and the invented cast members after it --
    // six desks at three, three at six, none at nine.
    const cast = RITUALS.room.windows.map((w) => w.id).filter((id) => id !== RITUALS.room.chair);
    for (const size of RITUALS.teamSizes)
      expect(room([worker("a", true)], cast.slice(1, size - 1))).toEqual([
        size - 1,
        ROOM_WINDOWS - size,
        ROOM_WINDOWS - size,
      ]);
    // No worker at all and no round: the chair alone, eight desks.
    expect(dealRoom({ asOf: "2026-10-02T09:00:00-04:00", workers: [] }).desks).toHaveLength(
      MEMBER_SEATS,
    );
    // An older agent (no present, no round): everyone, capped at the room.
    expect(
      dealRoom({
        asOf: "2026-10-02T09:00:00-04:00",
        workers: Array.from({ length: 10 }, (_, i) => worker(`w${i}`)),
      }).members,
    ).toHaveLength(MEMBER_SEATS);
    expect(ROOM_WINDOWS).toBe(MEMBER_SEATS + 1);
    const entry = WORKFLOW_ENTRIES.find((e) => e.id === "team-size")!;
    expect(entryAnchor(entry, "x")).toBe("spaces.x.features.teamSize");
  });

  // Team Agile's Triage is a page under the ONE Team Agile
  // entry: the nav does not grow, the page has the chrome, and it is absent
  // with features.solitaireAgile off.
  it("Triage is a page under Team Agile's one nav entry, there only with the flag", () => {
    const at = (features: Record<string, boolean>) => {
      const e = env({ status: "active", tier: 1, tracker: "github", features });
      const active = activeModules(modules, e);
      const ctx = { env: e } as CardContext;
      return {
        route: moduleRoutes(active).some((r) => r.path === "/solitaire-agile/triage"),
        chromeless: isChromeless(active, "/solitaire-agile/triage"),
        nav: moduleNavSplit(active, ctx)
          .tabs.filter((n) => n.match("/solitaire-agile/triage"))
          .map((n) => n.label),
      };
    };
    expect(at({ solitaireAgile: true })).toEqual({
      route: true,
      chromeless: false,
      nav: ["Team Agile"],
    });
    expect(at({ solitaireAgile: false })).toEqual({ route: false, chromeless: false, nav: [] });
  });

  // The chair's suggestion (docs/SCENARIOS.md, "Team Agile's standup"): the
  // agent attaches it only where the Space's switch is on (spaces[].features.
  // suggestions, unset is on), and the brief's Next line is it only when nothing
  // waits. The page draws a suggestion row exactly when the brief's last line IS
  // the first candidate's line -- over the suggestion table's three generated goldens.
  it("the chair's suggestion: a row where the switch is on and nothing waits; today's line otherwise", () => {
    const dir = path.resolve(__dirname, "../../../Tests/fixtures/suggestion");
    const brief = (name: string) =>
      fs.readFileSync(path.join(dir, `suggestion-${name}.brief.txt`), "utf8");
    const last = (text: string) => text.split("\n").filter(Boolean).pop() ?? "";
    const first = {
      ref: "#141",
      number: 141,
      id: null,
      kind: "issue" as const,
      shape: "delegate",
      sentence: "",
      command: "StartWork 141",
      line: last(brief("suggested")),
    };
    const at = (name: string, on: boolean) =>
      chairSuggestion(
        {
          brief: brief(name),
          suggestions: on ? [first] : [],
          suggestion: on ? first : null,
        } as unknown as StandupResponse,
        [],
      ).standing;
    expect([at("suggested", true), at("waiting", true), at("switched-off", false)]).toEqual([
      true,
      false,
      false,
    ]);
    expect(last(brief("switched-off"))).toBe("Next: nothing is waiting on you.");
  });

  // The PM Corner (docs/SCENARIOS.md, "Team Agile's standup"): the agent attaches it
  // where the suggestion is on, as the brief's LAST line; the page draws it at the
  // head instead. Reached is the line and a link to the Releases tab -- the Corner
  // throws no confetti (PmCorner.test.tsx holds that); the award dialog does.
  // Over corner.json's generated goldens.
  it("the PM Corner: reached is the line and a way to Releases; several left the chevron; no Corner off GitHub", () => {
    const dir = path.resolve(__dirname, "../../../Tests/fixtures/rituals");
    const brief = (name: string) =>
      fs.readFileSync(path.join(dir, `corner-${name}.brief.txt`), "utf8");
    const last = (text: string) => text.split("\n").filter(Boolean).pop() ?? "";
    const reachedCorner = {
      shape: "reached",
      milestone: "B",
      remaining: 0,
      ref: "",
      number: null,
      id: null,
      kind: "",
      noun: "",
      line: "milestone B reached",
      command: "",
      brief: last(brief("reached")),
    };
    const data = { brief: brief("reached"), corner: reachedCorner } as unknown as StandupResponse;
    const corner = cornerOf(data)!;
    expect(corner.brief).toBe("Corner: milestone B reached");
    expect([isReached(corner), hasChevron(corner)]).toEqual([true, false]);
    // The page writes it as a sentence, the link after it: "Milestone B reached: see Releases."
    expect(cornerSentence(corner, false)).toBe("Milestone B reached");
    // The brief the page draws below the Corner stops above its line.
    expect(briefSansCorner(data).includes("Corner:")).toBe(false);
    // A release reached by cards alone: the same shape, so the same link; its line
    // says release (corner.json's row, as both halves derive it).
    const table = JSON.parse(fs.readFileSync(path.join(dir, "corner.json"), "utf8")) as {
      rows: { name: string; expected: Record<string, unknown> }[];
    };
    const byCards = table.rows.find((r) => r.name === "reached-by-a-card")!.expected;
    const release = { ...reachedCorner, ...byCards, brief: `Corner: ${String(byCards.line)}` };
    expect(release.line).toBe("release B reached");
    expect(cornerSentence(release as typeof corner, false)).toBe("Release B reached");
    expect([isReached(release as typeof corner), hasChevron(release as typeof corner)]).toEqual([
      true,
      false,
    ]);
    // Several left: the line and its chevron.
    expect(last(brief("many-left"))).toBe(
      "Corner: 3 more issues to get milestone B - start #5 now > (tkStartWork 5)",
    );
    // ...which the page writes as a sentence; the brief keeps the terminal's line.
    expect(
      cornerSentence({
        ...corner,
        shape: "manyLeft",
        line: "3 more issues to get milestone B - start #5 now",
      }),
    ).toBe("3 more issues to get milestone B — start #5 now.");
    // The switch off -- or an Azure DevOps Space, where the agent attaches nothing --
    // no Corner, and the brief is today's.
    expect(
      cornerOf({ brief: brief("switched-off"), corner: null } as unknown as StandupResponse),
    ).toBeNull();
    expect(brief("switched-off").includes("Corner:")).toBe(false);
  });

  // The Agenda (docs/SCENARIOS.md, "Team Agile's standup"): the page opens on it.
  // Two lanes the agent derives (agent/solitaire/agenda.py) -- what moved since the
  // window's day, and what is waiting on you -- each tile one fact with a long date,
  // never a relative day, and at most one action: none on what moved, Work it now
  // on what waits, Review it on what waits on a review.
  it("the Agenda: Since <day> and the queue's heading; one fact a tile, a long date, no Yesterday or Today", () => {
    const tile = (over: Partial<AgendaItem>): AgendaItem => ({
      ref: "#1",
      number: 1,
      id: null,
      kind: "issue",
      title: "",
      url: "",
      path: "",
      file: "",
      lane: "",
      day: "2026-10-23",
      review: false,
      cover: null,
      checked: 0,
      total: 0,
      progress: "--",
      ...over,
    });
    expect(sinceHeading("2026-10-23T00:00:00-04:00")).toBe("Since Friday 23 October");
    const facts = [
      agendaFact(tile({}), true),
      agendaFact(tile({ kind: "card", number: null, id: "K7M2", lane: STATUS.done }), true),
      agendaFact(tile({ kind: "card", lane: STATUS.active }), false),
      agendaFact(tile({ lane: STATUS.codeReview, review: true, day: "2026-10-24" }), false),
      agendaFact(tile({}), false),
      agendaFact(tile({ lane: STATUS.codeReview, review: true, day: "" }), false),
    ];
    expect(facts).toEqual([
      "Closed Friday 23 October",
      "Archived Friday 23 October",
      "Active since Friday 23 October",
      "In review since Saturday 24 October",
      "Open since Friday 23 October",
      "In review",
    ]);
    for (const f of facts) expect(f).not.toMatch(/yesterday|today/i);
    expect([agendaArg(tile({})), agendaArg(tile({ number: null, id: "K7M2" }))]).toEqual([
      "1",
      "K7M2",
    ]);
  });

  // Team Agile's Releases (docs/SCENARIOS.md, "Team Agile's releases"): a third
  // page under the ONE Team Agile entry, absent with the flag off; over the shared
  // table (Tests/fixtures/rituals/milestones.json) a reached milestone first seen in
  // this browser is the award -- once -- and then reads awarded; an empty one, and
  // one closed on GitHub with issues still open, is never awarded.
  it("Releases: a page under Team Agile's one entry; one release per page, opening on the one in progress; reached is the award once, then awarded; empty and not reached never", () => {
    const at = (features: Record<string, boolean>) => {
      const e = env({ status: "active", tier: 1, tracker: "github", features });
      const active = activeModules(modules, e);
      const ctx = { env: e } as CardContext;
      return {
        route: moduleRoutes(active).some((r) => r.path === "/solitaire-agile/releases"),
        chromeless: isChromeless(active, "/solitaire-agile/releases"),
        nav: moduleNavSplit(active, ctx)
          .tabs.filter((n) => n.match("/solitaire-agile/releases"))
          .map((n) => n.label),
      };
    };
    expect(at({ solitaireAgile: true })).toEqual({
      route: true,
      chromeless: false,
      nav: ["Team Agile"],
    });
    expect(at({ solitaireAgile: false })).toEqual({ route: false, chromeless: false, nav: [] });

    const table = JSON.parse(
      fs.readFileSync(
        path.resolve(__dirname, "../../../Tests/fixtures/rituals/milestones.json"),
        "utf8",
      ),
    ) as { expected: Milestone[] };
    localStorage.clear();
    resetCelebrateMemory();
    const reached = pendingAwards("widgets", table.expected);
    expect(reached.map((m) => m.title)).toEqual(["M4b -- 1.5.0", "M2 -- 1.3.0"]);
    localStorage.setItem(AWARD_SEEN_KEY, JSON.stringify(["widgets:M4b -- 1.5.0"]));
    expect(awardStage("widgets", reached[0])).toBe("awarded");
    expect(pendingAwards("widgets", table.expected).map((m) => m.title)).toEqual(["M2 -- 1.3.0"]);
    const empty = table.expected.filter((m) => m.open + m.closed === 0);
    expect(empty.map((m) => awardStage("widgets", m))).toEqual(["empty", "empty"]);
    // Closed on GitHub with issues still open: not reached, and never an award.
    const notReached = table.expected.filter(
      (m) => m.state === "closed" && m.open > 0 && m.open + m.closed > 0,
    );
    expect(notReached.length).toBeGreaterThan(0);
    expect(notReached.map((m) => awardStage("widgets", m))).toEqual(
      notReached.map(() => "not reached"),
    );
    expect(pendingAwards("widgets", notReached)).toEqual([]);
    localStorage.clear();
    resetCelebrateMemory();

    // Above the panel, the releases (docs/SCENARIOS.md, "Team Agile's releases"): one
    // per page over the shared table (Tests/fixtures/rituals/releases.json), oldest
    // first and the release in progress last, which the page opens on; a read that
    // could not happen -- no clone here -- has no page, only its sentence.
    const reads = (
      JSON.parse(
        fs.readFileSync(
          path.resolve(__dirname, "../../../Tests/fixtures/rituals/releases.json"),
          "utf8",
        ),
      ) as { reads: Record<string, ReleasesResponse> }
    ).reads;
    const opens = (name: string) => {
      const pages = releasePages(reads[name]);
      const at = pageIndex(pages, null);
      return { pages: pages.map((p) => `${p.label}:${p.state}`), opens: pages[at]?.label ?? "" };
    };
    expect(opens("shipped")).toEqual({
      pages: ["v1.0.0:shipped", "v1.9.0:shipped", "v1.10.0:shipped", "Unreleased:inProgress"],
      opens: "Unreleased",
    });
    // A plan titled with a tag names the release in progress, and the tab opens on it.
    expect(opens("planned")).toEqual({
      pages: ["v1.0.0:shipped", "v1.9.0:shipped", "v1.10.0:shipped", "v1.11.0:inProgress"],
      opens: "v1.11.0",
    });
    expect(opens("noTags")).toEqual({ pages: ["Unreleased:inProgress"], opens: "Unreleased" });
    expect(opens("noClone")).toEqual({ pages: [], opens: "" });
    // A timeline: every plan after the next release is a page of its own after it,
    // Planned; a checkpoint is never a page; the tab still opens on the next release.
    expect(opens("timeline")).toEqual({
      pages: [
        "v1.0.0:shipped",
        "v1.9.0:shipped",
        "v1.10.0:shipped",
        "v1.11.0:inProgress",
        "v1.12.0:planned",
        "v2.0.0:planned",
      ],
      opens: "v1.11.0",
    });
    // A plan that wraps GitHub milestones: their issues in its one list, the frame each
    // milestone; the tracker not read, the cards alone and one sentence in the frame.
    const inProgress = (name: string) => releasePages(reads[name]).find((p) => p.key === "next")!;
    const wrapped = inProgress("wrapped");
    expect(wrapped.cards.filter((c) => c.kind === "issue").map((c) => c.id)).toEqual([
      "150",
      "152",
      "310",
    ]);
    expect(wrapped.milestones.map((m) => m.line)).toEqual([
      "1 of 3 issues closed",
      "1 of 1 issue closed",
      "No GitHub milestone titled M9 -- not yet made in acme/widgets.",
    ]);
    const unread = inProgress("wrappedUnread");
    expect(unread.milestones).toEqual([]);
    expect(unread.milestonesLine).toBe(
      "The GitHub milestones this plan wraps were not read, so only its cards show.",
    );
    expect(unread.milestonesWhy).toBe("gh is not installed here");
    expect(inProgress("planned").milestones).toEqual([]);
    // A shipped release: its cards by what was planned -- planned and shipped, planned
    // and carried forward, shipped without being planned -- and the GitHub milestones
    // reached in its window; the tracker not read, one sentence in its frame.
    const shipped = (name: string, tag: string) =>
      releasePages(reads[name]).find((p) => p.key === tag)!;
    const ids = (rows: { id: string }[]) => rows.map((c) => c.id);
    const v110 = shipped("timeline", "v1.10.0").shippedGroups!;
    expect([ids(v110.plannedShipped), ids(v110.carried), ids(v110.unplanned)]).toEqual([
      ["K7M2", "128"],
      ["Q4R9"],
      ["130"],
    ]);
    // No card was planned for v1.0.0: no groups, its rows the one flat list, no sentence.
    expect(shipped("timeline", "v1.0.0").shippedGroups).toBeNull();
    expect(shipped("timeline", "v1.0.0").shippedRows?.map((c) => c.id)).toEqual(["101"]);
    expect(shipped("timeline", "v1.0.0").plannedLine).toBe("");
    expect(shipped("timeline", "v1.10.0").theme).toBe("Releases as a timeline");
    expect(shipped("timeline", "v1.9.0").milestones.map((m) => [m.title, m.reachedLine])).toEqual([
      ["M2 -- shipped in", "reached 2026-11-26"],
    ]);
    expect(shipped("wrappedUnread", "v1.9.0").milestonesLine).toBe(
      "The GitHub milestones reached in this release were not read.",
    );
    expect(shipped("wrappedUnread", "v1.9.0").milestonesWhy).toBe("gh is not installed here");
  });

  // Team Agile's Org (docs/SCENARIOS.md, "Team Agile's org chart"): a fourth page
  // under the ONE Team Agile entry, with the chrome, and absent with the flag off --
  // the chart rides the module's gate, whatever org.json says.
  it("Org: a page under Team Agile's one entry, there only with the flag", () => {
    const at = (features: Record<string, boolean>) => {
      const e = env({ status: "active", tier: 1, tracker: "github", features });
      const active = activeModules(modules, e);
      const ctx = { env: e } as CardContext;
      return {
        route: moduleRoutes(active).some((r) => r.path === "/solitaire-agile/org"),
        chromeless: isChromeless(active, "/solitaire-agile/org"),
        nav: moduleNavSplit(active, ctx)
          .tabs.filter((n) => n.match("/solitaire-agile/org"))
          .map((n) => n.label),
      };
    };
    expect(at({ solitaireAgile: true })).toEqual({
      route: true,
      chromeless: false,
      nav: ["Team Agile"],
    });
    expect(at({ solitaireAgile: false })).toEqual({ route: false, chromeless: false, nav: [] });
  });

  it("a card's page: Team Agile's Shipped in line in its card-line slot, there only with the flag", () => {
    const at = (features: Record<string, boolean>) => {
      const e = env({ status: "active", tier: 1, tracker: "github", features });
      const active = activeModules(modules, e);
      return moduleSlot(active, { env: e } as CardContext, CARD_LINE_SLOT).map((el) =>
        String(el.key),
      );
    };
    expect(at({ solitaireAgile: true })).toEqual(["solitaireAgile.shippedIn"]);
    expect(at({ solitaireAgile: false })).toEqual([]);
  });

  // "How do you want to work in <Space>?" (docs/SCENARIOS.md, the "How do
  // I…" section): one row per kind of Space, Team Agile's own switch on. The
  // agent resolves the answer and serves features.solitaireAgile with the gate
  // applied (Tests/fixtures/how-i-work/table.json, both halves); the web draws
  // the radios from /env howIWork and mounts the tab from the flag it is served.
  it("How do you want to work in <Space>?: the tracker says which answers there are, and the tab follows", () => {
    const entry = WORKFLOW_ENTRIES.find((e) => e.id === "solitaireAgile")!;
    const cases: [string, Tracker, string, boolean][] = [
      ["GitHub, nobody has answered", "github", "alone", false],
      ["GitHub, With agents", "github", "agents", false],
      ["GitHub, Alone", "github", "alone", false],
      ["Azure DevOps", "ado", "team", true],
      ["no tracker", "none", "alone", true],
    ];
    const grid = cases.map(([name, tracker, answer, locked]) => {
      const e = env({
        status: "active",
        tier: 1,
        tracker,
        // What the agent serves: the switch is on, the gate is applied.
        features: { solitaireAgile: answer === "agents" },
      });
      const checked = entry.answers!.find((a) => a.value === answer)!.label;
      const live = entry.answers!.filter((a) => answerLive(a, tracker, locked)).map((a) => a.label);
      const writes = live.length ? `${answerTarget(entry, "x")}=<answer> -Hub` : "nothing";
      return [name, checked, live, entry.why?.[tracker], writes, see(e).nav.includes("Team Agile")];
    });
    expect(grid).toEqual([
      [
        "GitHub, nobody has answered",
        "Alone",
        ["With agents", "Alone"],
        "On a team in Azure is an Azure DevOps Space's answer; this Space's tracker is GitHub.",
        "spaces.x.howIWork=<answer> -Hub",
        false,
      ],
      [
        "GitHub, With agents",
        "With agents",
        ["With agents", "Alone"],
        "On a team in Azure is an Azure DevOps Space's answer; this Space's tracker is GitHub.",
        "spaces.x.howIWork=<answer> -Hub",
        true,
      ],
      [
        "GitHub, Alone",
        "Alone",
        ["With agents", "Alone"],
        "On a team in Azure is an Azure DevOps Space's answer; this Space's tracker is GitHub.",
        "spaces.x.howIWork=<answer> -Hub",
        false,
      ],
      [
        "Azure DevOps",
        "On a team in Azure",
        [],
        "Their board holds the rituals; Team Agile is off here.",
        "nothing",
        false,
      ],
      [
        "no tracker",
        "Alone",
        [],
        "Connect a tracker to unlock working with agents.",
        "nothing",
        false,
      ],
    ]);
  });

  // "How many are in my standup in <Space>?" (docs/SCENARIOS.md, the "How do I…"
  // section): Default first, the way back to unset, checked while the Space's own
  // spaces[].features.teamSize is unset (the room is then nine), else the size's
  // own radio -- and every radio is live where Team Agile's standup runs, a GitHub
  // Space. Default writes an unset. The web never re-reads the size for the
  // standup: the response says team.size and who is present.
  it("How many are in my standup in <Space>?: the Space's size is checked, live on GitHub", () => {
    const entry = WORKFLOW_ENTRIES.find((e) => e.id === "team-size")!;
    const unset = `Default (${RITUALS.teamSizeDefault})`;
    const choices = answerChoices(entry);
    const cases: [string, Tracker, number | undefined][] = [
      ["GitHub, nothing set", "github", undefined],
      ["GitHub, 6", "github", 6],
      ["Azure DevOps", "ado", undefined],
      ["no tracker", "none", undefined],
    ];
    const grid = cases.map(([name, tracker, size]) => {
      const space = { slug: "x", features: size === undefined ? {} : { teamSize: size } };
      const stored = answerStored(entry, space) ?? "";
      const checked = choices.find((a) => a.value === stored)?.label;
      const live = choices.filter((a) => answerLive(a, tracker, false)).map((a) => a.label);
      const target = answerTarget(entry, "x");
      const writes = live.length
        ? `${target}=<size> -Hub; Default: -Unset ${target} -Hub`
        : "nothing";
      return [name, checked ?? "none", live, entry.why?.[tracker] ?? "", writes];
    });
    const writes =
      "spaces.x.features.teamSize=<size> -Hub; Default: -Unset spaces.x.features.teamSize -Hub";
    expect(grid).toEqual([
      ["GitHub, nothing set", unset, [unset, "3", "6", "9"], "", writes],
      ["GitHub, 6", "6", [unset, "3", "6", "9"], "", writes],
      [
        "Azure DevOps",
        unset,
        [],
        "Team Agile's standup is a GitHub Space's; this Space's tracker is Azure DevOps.",
        "nothing",
      ],
      [
        "no tracker",
        unset,
        [],
        "Team Agile's standup is a GitHub Space's; connect a tracker to hold one.",
        "nothing",
      ],
    ]);
  });

  it("every module with a flag is named by the Modules card's list, on or off", () => {
    const flagged = modules.filter((m) => m.feature).map((m) => m.feature);
    expect(flagged).toEqual([
      "growth",
      "communication",
      "deck",
      "organize",
      "solitaireAgile",
      "lounge",
    ]);
  });
});

// The avatar menu's Space entry, by how many Spaces there are
// (docs/SCENARIOS.md, "The avatar menu's Space entry, by count"). The detail --
// typing, Enter, View all, Escape -- is AvatarMenu.test.tsx's.
describe("the scenario grid: the avatar menu's Space entry, by count", () => {
  const at = async (n: number) => {
    const spaces = Array.from({ length: n }, (_, i) => ({ slug: `s${i}`, name: `Space ${i}` }));
    const view = render(
      <AvatarMenu
        unsaved={0}
        spaces={spaces}
        activeSpace="s0"
        onSwitchSpace={() => {}}
        links={[]}
        onOpenSettings={() => {}}
        onOpenWhatsNew={() => {}}
        restoreFocusTarget={{}}
      />,
    );
    fireEvent.click(screen.getByRole("button", { name: /you and your settings/i }));
    fireEvent.click(await screen.findByRole("menuitem", { name: /^Space/ }));
    await screen.findAllByRole(n > SPACE_QUICK_MENU_THRESHOLD ? "combobox" : "menuitemradio");
    const seen = {
      submenu: screen.queryAllByRole("menuitemradio").length,
      quickMenu: screen.queryByRole("combobox") !== null,
      rows: screen.queryAllByRole("option").length,
      viewAll: screen.queryByRole("button", { name: "View all" }) !== null,
    };
    view.unmount();
    return seen;
  };

  it("at the threshold: today's submenu, one radio row per Space", async () => {
    expect(await at(SPACE_QUICK_MENU_THRESHOLD)).toEqual({
      submenu: SPACE_QUICK_MENU_THRESHOLD,
      quickMenu: false,
      rows: 0,
      viewAll: false,
    });
  });

  it("past it: the quick menu, a short list of the threshold's rows and View all", async () => {
    expect(await at(SPACE_QUICK_MENU_THRESHOLD + 1)).toEqual({
      submenu: 0,
      quickMenu: true,
      rows: SPACE_QUICK_MENU_THRESHOLD,
      viewAll: true,
    });
  });
});

// What's new, by the running version and the browser's mark
// (docs/SCENARIOS.md, "What's new, by the running version ..."). The dialog and
// the menu item are WhatsNew.test.tsx's; this is the rule's table.
describe("the scenario grid: what's new, by version and mark", () => {
  const file = ["1.7.0", "1.6.0", "1.5.0", "1.4.0"].map((version) => ({
    version,
    date: "",
    groups: [],
  }));
  const names = (rs: { version: string }[]) => rs.map((r) => r.version);
  it.each<[string, string, string | null, string[], string[]]>([
    ["no mark", "1.7.0", null, ["1.7.0"], ["1.7.0"]],
    ["the version before", "1.7.0", "1.6.0", ["1.7.0"], ["1.7.0"]],
    ["skipped versions", "1.7.0", "1.4.0", ["1.7.0", "1.6.0", "1.5.0"], ["1.7.0"]],
    ["already shown", "1.7.0", "1.7.0", [], ["1.7.0"]],
    ["a downgrade", "1.5.0", "1.7.0", [], ["1.5.0"]],
    ["an unreleased build", "1.8.0", "1.6.0", [], ["1.7.0"]],
  ])("%s", (_label, running, seen, onItsOwn, menu) => {
    expect(names(onLoadReleases(file, running, seen))).toEqual(onItsOwn);
    expect(names(menuReleases(file, running))).toEqual(menu);
  });

  it("the menu item is in the Settings group after All settings, with no links and no module", async () => {
    const view = render(
      <AvatarMenu
        unsaved={0}
        spaces={[]}
        activeSpace=""
        onSwitchSpace={() => {}}
        links={[]}
        onOpenSettings={() => {}}
        onOpenWhatsNew={() => {}}
        restoreFocusTarget={{}}
      />,
    );
    fireEvent.click(screen.getByRole("button", { name: /you and your settings/i }));
    const items = (await screen.findAllByRole("menuitem")).map((i) => i.textContent);
    const all = items.findIndex((t) => t?.startsWith("All settings"));
    expect(all).toBeGreaterThanOrEqual(0);
    expect(items[all + 1]).toBe("What's new");
    view.unmount();
  });
});

// The Studio's Spaces card, by kind of Space (docs/SCENARIOS.md, "The
// Studio's foyer"): which tag of the card's filter row lists a Space.
// One row per kind the rule tells apart; the card itself is FoyerCard.test.tsx's.
describe("the scenario grid: the Spaces card's filter, by kind of Space", () => {
  const sp = (o: Partial<SpaceInfo>): SpaceInfo => ({
    slug: "s",
    name: "S",
    status: "active",
    ...o,
  });
  it.each<[string, SpaceInfo, SpaceBucket]>([
    ["a GitHub Space of your own", sp({ tracker: "github" }), "products"],
    ["an Azure DevOps Space", sp({ tracker: "ado" }), "work"],
    ["your own cards, no tracker", sp({ tracker: "none", status: "local" }), "work"],
    [
      "a shipped demo, GitHub's included",
      sp({ tracker: "github", status: "local", example: true }),
      "outOfBox",
    ],
    ["an archived Space, of any kind", sp({ tracker: "github", status: "archive" }), "archive"],
  ])("%s", (_why, space, bucket) => {
    expect(spaceBucket(space)).toBe(bucket);
    // All lists it too, and no other entry does.
    for (const f of SPACES_FILTERS) {
      expect(filterSpaces([space], f.value)).toHaveLength(
        f.value === "all" || f.value === bucket ? 1 : 0,
      );
    }
  });
});

// The end of a Space's life, on its row (docs/SCENARIOS.md, "The Studio's
// foyer"): what the row's `...` offers. The confirm is SpaceLifecycleDialog.test.tsx's.
describe("the scenario grid: Retire and Remove in a Space's row menu", () => {
  const sp = (o: Partial<SpaceInfo>): SpaceInfo => ({
    slug: "s",
    name: "S",
    status: "active",
    ...o,
  });
  it.each<[string, SpaceInfo, boolean, SpaceLifecycleAction[]]>([
    ["another Space, active or local", sp({ status: "local" }), false, ["retire", "remove"]],
    ["the Space you are in", sp({}), true, ["retire"]],
    ["an archived Space you are not in", sp({ status: "archive" }), false, ["remove"]],
    ["an archived Space you are in", sp({ status: "archive" }), true, []],
  ])("%s", (_why, space, here, actions) => {
    expect(spaceLifecycleActions(space, here)).toEqual(actions);
  });
});

// A GitHub row's meta line, by its repository's visibility (docs/SCENARIOS.md,
// "The Studio's foyer"): the agent's word leads the line. One row per answer; an
// Azure DevOps row, or one with no tracker, is never given one (FoyerCard.test.tsx).
describe("the scenario grid: a GitHub row's line, by its repository's visibility", () => {
  it.each<[string, string, string]>([
    ["a public repository", VISIBILITY.public, "Public; 4 open"],
    ["a private one (gh's INTERNAL included)", VISIBILITY.private, "Private; 4 open"],
    ["a tracker that did not answer", VISIBILITY.unknown, "Visibility unknown; 4 open"],
  ])("%s", (_why, word, line) => {
    expect(githubRowLine(visibilityLabel(word), "4 open")).toBe(line);
  });

  // A GitHub Space not connected yet was never asked, so its line has no
  // visibility word at all; `Visibility unknown` is for a connected one.
  it.each<[string, SpaceInfo, boolean]>([
    [
      "connected (active): asked",
      { slug: "s", name: "S", status: "active", tracker: "github" },
      true,
    ],
    [
      "not connected yet (local): not asked, no word",
      { slug: "s", name: "S", status: "local", tracker: "github" },
      false,
    ],
  ])("%s", (_why, space, asks) => {
    expect(readsVisibility(space)).toBe(asks);
  });
});

// The Studio's Prompts card, by how you work on the Space (docs/SCENARIOS.md,
// "The Studio's Prompts card"): the Space's answer, as /env's howIWork carries
// it, picks the ToolKit filter's rows out of the REAL index, agentic/prompts.json;
// the rest are counted in the card's info tip. The add-ons' prompts follow their
// flags in the agent (Tests/test_studio_prompts.py), so the grid reads the core's.
describe("the scenario grid: the Studio's Prompts card, by how you work", () => {
  type Entry = { workflows: PromptWorkflow[]; module: string; sender: string };
  const index = JSON.parse(
    fs.readFileSync(path.join(__dirname, "..", "..", "..", "agentic", "prompts.json"), "utf8"),
  ).prompts as Record<string, Entry>;
  const rows = Object.entries(index)
    .filter(([, e]) => e.module === "core")
    .map(
      ([name, e]) =>
        ({ name, ref: name, group: "toolkit", workflows: e.workflows }) as unknown as PromptRow,
    );
  // A Space as /env serves it: its tracker, and the answer the agent worked out for it.
  const space = (
    tracker: Tracker,
    answer: HowIWork["answer"],
    source: HowIWork["source"],
    features: Record<string, boolean> = {},
  ): EnvStatus => ({
    ...env({ status: "active", tier: 1, tracker, features }),
    howIWork: { answer, source, tracker, locked: tracker !== "github" },
  });
  const ALONE = ["build", "new-issue", "pr-review", "pr-suggest"];
  const TEAM = [
    "ado-comments",
    "build",
    "new-bug",
    "new-user-story",
    "pr-publish",
    "pr-review",
    "pr-ship",
    "pr-suggest",
  ];

  it.each<[string, EnvStatus, string, string[], number]>([
    [
      "a GitHub Space nobody has answered for: alone",
      space("github", "alone", "default"),
      "alone",
      ALONE,
      5,
    ],
    ["a GitHub Space answered alone", space("github", "alone", "chosen"), "alone", ALONE, 5],
    [
      "a GitHub Space answered with agents",
      space("github", "agents", "chosen"),
      "agents",
      ALONE,
      5,
    ],
    ["an Azure DevOps Space: on a team in Azure", space("ado", "team", "derived"), "team", TEAM, 1],
    ["your own cards: alone", space("none", "alone", "derived"), "alone", ALONE, 5],
    [
      "Team Agile's switch on, a GitHub Space answered alone: the answer decides",
      space("github", "alone", "chosen", { solitaireAgile: true }),
      "alone",
      ALONE,
      5,
    ],
  ])("%s", (_why, e, workflow, shown, others) => {
    const sets = promptSets(rows, spaceWorkflow(e));
    expect(spaceWorkflow(e)).toBe(workflow);
    expect(sets.toolkit.map((r) => r.name).sort()).toEqual(shown);
    expect(sets.others).toBe(others);
  });
});

// A card's `...`, by the Organize flag (docs/SCENARIOS.md, "A card's menu, by the
// Organize flag"): the one action model the board and the list both draw. The
// dialog the item opens is Board.remind.test.tsx's.
describe("the scenario grid: a card's menu, by the Organize flag", () => {
  const card = {
    status: "Active",
    linked: false,
    ado_url: null,
    pr_url: null,
    billable: true,
    commits: 0,
  };
  it.each<[string, EnvStatus, string]>([
    [
      "organize off",
      env({ status: "local", tier: 3, tracker: "none", features: {} }),
      // The card's own moves end on its planning lines and its tags (Plan, Tag).
      "Tag",
    ],
    [
      "organize on",
      env({ status: "local", tier: 3, tracker: "none", features: { organize: true } }),
      "Remind me about this",
    ],
  ])("%s", (_why, e, last) => {
    const menu = cardActions(card, {
      adoEnabled: false,
      cliPrefix: "tk",
      organize: Boolean(e.features?.organize),
    }).secondary.map((a) => a.label);
    expect(menu[menu.length - 1]).toBe(last);
    expect(menu.filter((l) => l === "Remind me about this")).toHaveLength(
      e.features?.organize ? 1 : 0,
    );
  });
});

// The Space summary's tiles, by the growth flag (docs/SCENARIOS.md, "The Space summary's tiles,
// by the growth flag"): Reviews are growth's work reviews, so off -- or never configured -- the
// tile is absent, not a 0 that reads as "no reviews". The card draws summaryTiles().
describe("the scenario grid: the Space summary's tiles, by the growth flag", () => {
  const stats = { daysBilled: 0, workItemsClosed: 4, reviewsGenerated: 0, prsReviewed: 2 };
  it.each<[string, EnvStatus, string[]]>([
    [
      "growth not configured",
      env({ status: "active", tier: 1, tracker: "ado", features: {} }),
      ["Items closed", "PRs reviewed", "Repos"],
    ],
    [
      "growth off",
      env({ status: "active", tier: 1, tracker: "ado", features: { growth: false } }),
      ["Items closed", "PRs reviewed", "Repos"],
    ],
    [
      "growth on",
      env({ status: "active", tier: 1, tracker: "ado", features: { growth: true } }),
      ["Items closed", "Reviews", "PRs reviewed", "Repos"],
    ],
  ])("%s", (_why, e, labels) => {
    const tiles = summaryTiles(stats, 3, { growth: Boolean(e.features?.growth) });
    expect(tiles.map((t) => t.label)).toEqual(labels);
  });
});

// A card's menu, by its lane (docs/SCENARIOS.md, "A card's menu, by its pull
// request"): no item says Land, on any lane or tracker -- Land is the CLI's
// verb. Archive (move to Done) is there on every card not yet Done, and asks
// the board's Done question; whether the pull request merged is asked after
// Archive is pressed -- merged, the card is landed; otherwise it is archived.
describe("the scenario grid: a card's menu, by its pull request", () => {
  const card = (status: string, prUrl: string | null) => ({
    status,
    linked: true,
    ado_url: "https://github.com/o/r/issues/7",
    pr_url: prUrl,
    billable: true,
    commits: 1,
  });
  const GH = "https://github.com/o/r/pull/8";
  const ADO = "https://dev.azure.com/o/p/_git/r/pullrequest/8";
  it.each<[string, ReturnType<typeof card>, string, boolean]>([
    ["Code Review, a GitHub pull request", card("Code Review", GH), "github", true],
    ["Code Review, an Azure DevOps pull request", card("Code Review", ADO), "ado", true],
    ["Code Review by a Review line, no PR URL", card("Code Review", null), "none", true],
    ["In Progress", card("In Progress", null), "github", false],
    ["Active", card("Active", null), "ado", false],
    ["Backlog", card("Backlog", null), "github", false],
  ])("%s", (_why, c, tracker, landsIfMerged) => {
    const menu = cardActions(c, { adoEnabled: true, tracker, cliPrefix: "tk" }).secondary.map(
      (a) => a.label,
    );
    expect(menu.filter((l) => l === "Land")).toHaveLength(0);
    expect(menu.filter((l) => l.startsWith("Archive (move to"))).toHaveLength(1);
    // A Code Review card is the one whose Archive may land it; the menu is the same.
    expect(c.status === "Code Review").toBe(landsIfMerged);
  });
});

// The board's lanes, by a card's status (docs/SCENARIOS.md, "The board's lanes,
// by a card's status"): five lanes, Backlog first, and what a drop may do from
// each -- the one rule the drop targets and the "Move to" menu both read.
describe("the scenario grid: the board's lanes, by a card's status", () => {
  it("five lanes, Backlog first, Done last", () => {
    expect([...LANES]).toEqual(["Backlog", "Active", "In Progress", "Code Review", "Done"]);
  });

  // The tracker is /env's `tracker`, the agent's one derivation of the Space's address.
  it.each([
    ["ado", ["Active", "In Progress", "Code Review", "Done"]],
    ["github", ["Backlog", "Active", "In Progress", "Code Review", "Done"]],
    ["none", ["Backlog", "Active", "In Progress", "Code Review", "Done"]],
    [undefined, ["Backlog", "Active", "In Progress", "Code Review", "Done"]],
  ])("a %s Space draws these lanes", (tracker, lanes) => {
    expect([...lanesFor(tracker)]).toEqual(lanes);
  });

  it("on an Azure DevOps Space an Active card cannot be parked: there is no Backlog", () => {
    expect(legalMoves("Active", "ado")).toEqual(["In Progress", "Code Review", "Done"]);
    expect(legalMoves("Active", "github")).toContain("Backlog");
  });

  // Files outlive their templates: a card written to backlog/ before NewPrompt started ADO cards
  // in play is not lost on an Azure DevOps Space -- it is drawn in Active, its file unmoved.
  it.each([
    ["ado", "Backlog", "Active"],
    ["ado", "Active", "Active"],
    ["ado", "In Progress", "In Progress"],
    ["github", "Backlog", "Backlog"],
    ["none", "Backlog", "Backlog"],
  ])("on a %s Space a %s card is drawn in %s", (tracker, status, lane) => {
    expect(laneFor(status, tracker)).toBe(lane);
  });

  it("the Active lane's hint names no planned card on an Azure DevOps Space", () => {
    expect(laneHint("Active", "ado")).toBe(
      "A new card starts here, in play -- its first commit moves it on.",
    );
    expect(laneHint("Active", "github")).toContain("drop a planned card here");
  });

  it("the Move to menu offers no Backlog item on an Azure DevOps Space", () => {
    const labels = (tracker: string) =>
      cardActions(
        { status: "Active", linked: false, ado_url: "", pr_url: "", billable: true },
        { adoEnabled: true, tracker, cliPrefix: "tk" },
      ).secondary.map((a) => a.label);
    expect(labels("ado")).not.toContain("Move to Backlog");
    expect(labels("github")).toContain("Move to Backlog");
  });
  it.each<[string, string[], Array<[string, string]>]>([
    ["Backlog", ["Active", "In Progress", "Code Review", "Done"], []],
    ["Active", ["Backlog", "In Progress", "Code Review", "Done"], []],
    [
      "In Progress",
      ["Code Review", "Done"],
      [
        ["Backlog", "Threaded work is in play, not backlog."],
        ["Active", "A card travels one way."],
      ],
    ],
    [
      "Code Review",
      ["Done"],
      [
        ["Backlog", "Threaded work is in play, not backlog."],
        ["Active", "A card travels one way."],
        ["In Progress", "A card travels one way."],
      ],
    ],
    ["Done", [], [["Backlog", "A card travels one way."]]],
  ])("a %s card", (status, moves, refused) => {
    expect(legalMoves(status)).toEqual(moves);
    for (const [lane, why] of refused) {
      expect(whyNotAMove(status, lane as (typeof LANES)[number])).toBe(why);
    }
  });
  it("the foyer counts the cards in play, and says the planned ones after the count", () => {
    const st = {
      count: 3,
      prompts: [{ status: "Backlog" }, { status: "Active" }, { status: "Backlog" }],
    } as unknown as StatusResponse;
    expect(cardsPhrase(st)).toBe("1 card in play: 1 Active; 2 in Backlog");
  });
});

// The Demo board on a fresh Start (docs/SCENARIOS.md, "The Demo board on a fresh
// Start"): five tutorial cards, the first in Backlog and four in To do, each
// finished by a move the board already allows. The lanes' names are the sample
// hub's own (samples/hub/hub.json); the statuses are what the agent serves for
// an untouched copy (Tests/test_first_run.py) and the CLI derives
// (Tests/Test-Start.ps1, which also walks each act).
describe("the scenario grid: the Demo board on a fresh Start", () => {
  const sampleHub = JSON.parse(
    fs.readFileSync(path.resolve(__dirname, "../../../samples/hub/hub.json"), "utf8"),
  ) as { spaces: Array<{ slug: string; laneNames?: Record<string, string> }> };
  const field = sampleHub.spaces.find((sp) => sp.slug === "demo")?.laneNames ?? {};
  // /env serves laneNames keyed by the contract's word; the hub writes the field's.
  const names = Object.fromEntries(
    Object.entries(LANE_FIELD_KEY)
      .filter(([, key]) => field[key] !== undefined)
      .map(([word, key]) => [word, field[key]]),
  );
  it.each<[string, string, string, string, string]>([
    ["Start here: pull me onto the board", "Backlog", "Backlog", "Active", "To do"],
    ["Open me and tick my boxes", "Active", "To do", "Done", "Done"],
    ["Find out one thing and write it down", "Active", "To do", "Done", "Done"],
    ['Say "look at this"', "Active", "To do", "Code Review", "Waiting"],
    ["Drop me on Done", "Active", "To do", "Done", "Done"],
  ])(
    "%s: a fresh Start draws it in %s (%s); its move to %s (%s) is one the board allows",
    (_card, status, shown, to, toShown) => {
      expect(laneLabel(names, status)).toBe(shown);
      expect(legalMoves(status)).toContain(to);
      expect(laneLabel(names, to)).toBe(toShown);
    },
  );
});

// The WIP line on the board's Active column, by `limits.inPlay` and the cards in
// play (docs/SCENARIOS.md, "The board's Active column, by the WIP limit"): a line
// the board says, never a gate. The render is Board.inPlay.test.tsx's.
describe("the scenario grid: the Active column's WIP line, by the limit", () => {
  const inPlay = (n: number) =>
    Array.from({ length: n }, (_v, i) => ({
      status: ["Active", "In Progress", "Code Review"][i % 3],
    }));
  it.each<[string, number, number | null | undefined, string | null, boolean]>([
    ["no limit set", 7, undefined, null, false],
    ["under the limit", 4, 5, "in play 4", false],
    ["at the limit", 5, 5, "in play 5", false],
    ["past the limit", 7, 5, "in play 7 of 5", true],
  ])("%s", (_name, cards, limit, text, past) => {
    const line = inPlayLine(countInPlay(inPlay(cards)), limit);
    expect(line?.text ?? null).toBe(text);
    expect(line?.past ?? false).toBe(past);
  });
  it("the backlog and Done are not in play", () => {
    expect(countInPlay([{ status: "Backlog" }, { status: "Done" }, { status: "Active" }])).toBe(1);
  });
});

// The Decks card, by what this machine has archived (docs/SCENARIOS.md, "The
// Decks card, by what this machine has archived"): `deck.archived` is a machine
// list written through Config; the deck files are never edited. The three shipped
// decks, in the registry's order, which is the order the card lists them in
// (DeckPickerCard.shipped.test.tsx holds the registry to it); the rules are
// deckList.test.ts's, the render DeckPickerCard.archive.test.tsx's.
describe("the scenario grid: the Decks card, by what this machine has archived", () => {
  const TRAILER = "connected-deck-trailer";
  const TOOLKIT = "the-toolkit";
  const POET = "the-prompt-poet-works-the-board";
  const shipped = [TRAILER, TOOLKIT, POET].map((id) => ({ id, state: DeckState.Complete }));
  it.each<[string, string[], string[], boolean, string[]]>([
    // deck.archived, the default list, the archived chip drawn, the archived filter
    ["unset (the shipped config)", [], [TRAILER, TOOLKIT, POET], false, []],
    ["Introducing ToolKit archived", [TOOLKIT], [TRAILER, POET], true, [TOOLKIT]],
    ["all three archived", [TRAILER, TOOLKIT, POET], [], true, [TRAILER, TOOLKIT, POET]],
  ])("%s", (_name, archived, list, chip, underArchived) => {
    const all = deckListView(shipped, archived, null);
    expect(all.shown.map((d) => d.id)).toEqual(list);
    expect(all.showArchived).toBe(chip);
    // Every shipped deck is Complete, so no state chip is ever drawn.
    expect(all.showStates).toBe(false);
    expect(deckListView(shipped, archived, ARCHIVED_FILTER).shown.map((d) => d.id)).toEqual(
      underArchived,
    );
  });
});

// Home's first-run banner, by the flags and the Space (docs/SCENARIOS.md, "Home's
// first-run banner"): one banner at a time, and the Prompt Poet's only on the
// shipped Azure demo Space. The render is homeBanner.test.tsx's.
describe("the scenario grid: Home's first-run banner, by Space and flags", () => {
  const offered = (
    slug: string,
    welcome: boolean,
    poet: boolean,
    o: { org?: string; status?: Status; deck?: boolean } = {},
  ) => {
    const env = {
      spaceStatus: o.status ?? "local",
      features: { deck: o.deck ?? true },
      config: { activeSpace: slug, org: o.org ?? "", firstRunWelcome: welcome, firstRunPoet: poet },
    } as unknown as EnvStatus;
    // Through the registry, so a module that is off is never asked.
    const els = moduleSlot(activeModules(modules, env), ctxFor(env), HOME_BANNER_SLOT);
    return els.length === 0 ? null : String((els[0] as { key: string }).key);
  };
  const ADO = "https://dev.azure.com/acme";
  it.each<[string, string, boolean, boolean, { org?: string; status?: Status }, string | null]>([
    ["the sample, unconnected, fresh Start", AZURE_DEMO_SPACE, true, true, {}, "first-run-banner"],
    [
      "the sample, unconnected, commercial closed",
      AZURE_DEMO_SPACE,
      false,
      true,
      {},
      "first-run-poet-banner",
    ],
    ["the sample, unconnected, both closed", AZURE_DEMO_SPACE, false, false, {}, null],
    [
      "the sample connected to an address",
      AZURE_DEMO_SPACE,
      false,
      true,
      { org: ADO, status: "active" },
      null,
    ],
    ["the sample graduated with -As", "acme", false, true, { org: ADO, status: "active" }, null],
    ["another Azure DevOps Space", "other-ado", false, true, { org: ADO, status: "active" }, null],
    ["the GitHub demo", "github-demo", false, true, { org: "https://github.com/o/r" }, null],
    ["a local cards-only Space", "demo", false, true, {}, null],
    [
      "a GitHub Space, fresh Start",
      "acme",
      true,
      true,
      { org: "https://github.com/o/r" },
      "first-run-banner",
    ],
  ])("%s", (_name, slug, welcome, poet, o, shown) => {
    expect(offered(slug, welcome, poet, o)).toBe(shown);
  });
  it("with the deck module off there is no banner at all, whatever the flags", () => {
    expect(offered(AZURE_DEMO_SPACE, true, true, { deck: false })).toBeNull();
    expect(offered(AZURE_DEMO_SPACE, false, true, { deck: false })).toBeNull();
  });
});

describe("the scenario grid: the sign-in strip, by Space and sign-in state", () => {
  // The agent derives `needed` (Tests/test_signin.py holds the same rows); the web draws the
  // strip from it and the command is the contract's, never typed here.
  const sign = (needed: boolean, installed: boolean | null, signedIn: boolean | null) =>
    ({
      azSignIn: { needed, installed, signedIn, command: SIGN_IN.azCommand },
    }) as unknown as EnvStatus;
  it.each<[string, EnvStatus | undefined, boolean]>([
    ["Azure DevOps, active, az signed out", sign(true, true, false), true],
    ["Azure DevOps, active, az signed in", sign(false, true, true), false],
    ["Azure DevOps, active, az not installed", sign(false, false, null), false],
    ["Azure DevOps, local or archived (az not asked)", sign(false, null, null), false],
    ["GitHub, any status (az not asked)", sign(false, null, null), false],
    ["no tracker", sign(false, null, null), false],
    ["an older agent that serves no field", {} as unknown as EnvStatus, false],
  ])("%s", (_name, env, shown) => {
    expect(signInCommand(env)).toBe(shown ? SIGN_IN.azCommand : null);
  });
});
