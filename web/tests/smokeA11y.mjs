// `node tests/smoke.mjs --a11y` -- axe over every page the registry mounts,
//in a real browser.
//
// On servers the mode owns (smokeStack.mjs), against Tests/fixtures/hub, four
// passes: every module flag OFF and every module flag ON (each set through
// PUT /api/config, the one writer), each in the first light theme (seaglass)
// and the dark one (aurora). A theme is a persisted choice, so each pass is a
// new browser context whose localStorage holds it before the app's code runs --
// the way a person who chose it arrives. On every page of the pass it runs
// axe-core (@axe-core/playwright, its default rule set, Fluent's focus
// sentinels left out -- TABSTER_DUMMY below) and keeps every violation.
//
// The pages are the registry's routes: the core's (the ado module's table and
// the Studio's) in both passes, and each opt-in module's descriptor routes in
// the ON pass, a route with a parameter opened on the fixture hub's own file.
// A route the registry adds is a row to add to PAGES below.
//
// It prints the findings grouped by impact -- critical, serious, moderate,
// minor -- one line per rule on a page in a theme and a mode, with the selector
// of every element it named (and the element, cut short) and the rule's help
// URL, then one summary line:
//
//   smoke: a11y -- <n> critical, <n> serious, <n> moderate, <n> minor over <pages> pages
//
// IT IS A GATE ON SERIOUS AND CRITICAL (once the fix PRs had them at
// zero): one such finding, on any page in either theme and either mode, fails
// the run (exit 1). Moderate and minor are listed and counted, never failed.
// It also exits 1 when the run itself broke (the servers would not start, a
// pass threw). It is not part of the default `npm run smoke` -- ten minutes a
// run is too long for that -- and stays its own script, `npm run smoke:a11y`.
import { copyFileSync, cpSync, mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import {
  ADO_BAR_ROUTE,
  TWO_ACTIVE,
  adoBarState,
  answerWithAgents,
  launchChromium,
  openRoute,
  setConfig,
  setFlags,
  setTwoBarChoices,
  startStack,
  waitForActive,
} from "./smokeStack.mjs";

const FIXTURE_HUB = "Tests/fixtures/hub";
const SPACE = "test";
const VIEWPORT = { width: 1400, height: 900 };
// A tablet's width: the design's narrower one, for the states that name it.
const TABLET = { width: 820, height: 1180 };
const SETTLE_MS = 1500;
const LOADING_GRACE_MS = 60000;
// The shipped sample Azure Space, unconnected, with the deck module on: Home draws the Prompt Poet's
// first-run banner there (`firstRun.poet` defaults true), which the fixture's own Space never does.
const SAMPLE_SPACE = JSON.parse(
  readFileSync(join(dirname(fileURLToPath(import.meta.url)), "..", "..", "consts.json"), "utf8"),
).spaces.azureDemo;
const SAMPLE_HOME = [{ group: "deck", module: "deck", route: "/" }];
const IMPACTS = ["critical", "serious", "moderate", "minor"];

// Left out of every analysis: Fluent's own focus sentinels. Fluent UI v9 manages
// focus through tabster, which brackets its focus roots (the FluentProvider's
// root, each Mover and Modalizer) with an `<i tabindex="0" aria-hidden="true"
// role="none" data-tabster-dummy>` -- an invisible element that catches Tab at
// the edge and passes focus on, never where a person's focus stays. axe reads it
// as aria-hidden-focus (serious), on every page: 100 of the first audit's 132
// serious findings, and not a line of ours to change -- Fluent inserts it at
// runtime. Excluding the attribute is the decision (the shell step), and
// it is reversible: if a Fluent or tabster version stops inserting the
// sentinels, this line and its sentence in docs/TESTING.md go with them.
export const TABSTER_DUMMY = "[data-tabster-dummy]";

// axe's rule for content outside every landmark: held at zero on a pass that
// scans an open menu or popover (openSurface).
const REGION_RULE = "region";

// The six opt-in modules' feature keys -- the flags --matrix walks one at a
// time; this mode sets them all at once.
const FLAGS = ["growth", "communication", "organize", "deck", "lounge", "solitaireAgile"];

// The theme key and the two themes, read from the source rather than retyped:
// THEME_KEY in useCurrentTheme.ts, FIRST_LIGHT in themeList.ts, and aurora --
// the dark theme the issue names (theme.ts).
const WEB_SRC = join(dirname(fileURLToPath(import.meta.url)), "..", "src");
const themeKey = /const THEME_KEY = "([^"]+)"/.exec(
  readFileSync(join(WEB_SRC, "hooks", "useCurrentTheme.ts"), "utf8"),
)?.[1];
const firstLight = /FIRST_LIGHT = "([^"]+)"/.exec(
  readFileSync(join(WEB_SRC, "shell", "themeList.ts"), "utf8"),
)?.[1];
const THEMES = [firstLight, "aurora"];
// The PR comments page's how-to opens by itself on a first visit only, which is
// every visit of the passes above. One more visit per theme sets the key it
// remembers the visit under -- read from PRCommentsDetail.tsx, not retyped -- so
// axe sees the how-to closed as well.
const guideSeenKey = /PR_COMMENTS_GUIDE_SEEN_KEY = "([^"]+)"/.exec(
  readFileSync(join(WEB_SRC, "modules", "ado", "PRCommentsDetail.tsx"), "utf8"),
)?.[1];
const PR_COMMENTS_CLOSED = [
  { group: "the board and cards", route: "/pr-comments/402-timeout-on-large-files.prompt.md" },
];
const HOW_TO_TOGGLE = /How to triage PR comments/;
// Home with a filter in force: the Filters button draws its count only then, and
// no other pass sets one -- so the button's name, built from its content, is
// checked with the count in it as well. The filter is set the way a person sets
// it, on the search-and-filters bar every Home tab leads with: the search is on the
// toolbar and is not counted, so it is the first choice off its default in the
// panel's first group. The button must then be named "Filters 1 active".
const FILTER_ACTIVE = [{ group: "shell and Home", route: "/" }];
const FILTER_ACTIVE_NAME = /^Filters 1 active$/;
async function setOneFilter(page) {
  if ((await page.locator("[data-filter-bar]").count()) === 0)
    throw new Error("Home drew no search-and-filters bar, so the scan would not cover its count");
  const toggle = page.getByRole("button", { name: /^Filters\b/ });
  await toggle.click();
  // Type, a browser-side axis: it never refetches, so the step does not depend on fetch
  // timing. The panel's first group stands in on a tab that has no Type.
  const type = page.getByRole("radiogroup", { name: "Type" });
  const group = (await type.count()) > 0 ? type.first() : page.getByRole("radiogroup").first();
  await group.locator('[role="radio"][aria-checked="false"]').first().click();
  // The choice lands in the address and the button redraws after it: wait for the count,
  // so a slow runner cannot read the button before it has changed.
  await waitForActive(page, 1);
  await toggle.click();
  // The pointer is left off the bar, so the scan reads the page and not a hover tooltip.
  await page.mouse.move(0, 0);
  const named = await page.getByRole("button", { name: FILTER_ACTIVE_NAME }).count();
  if (named !== 1)
    throw new Error(
      'Home\'s Filters button did not read "Filters 1 active" with one filter set, so the scan would not cover its count',
    );
}

// An Azure DevOps tab's bar with two choices in force: closed, the toolbar carries both
// chips and Clear all; open, the panel's card sits under it as well. The fixture's Space
// is Azure DevOps, and its Board is the tab. Scanned in both themes at the desktop width
// and at a tablet's.
const ADO_BAR = [{ group: "shell and Home", route: ADO_BAR_ROUTE }];
async function setTwoAdoChoices(page, { open }) {
  const tracker = await page.evaluate(() =>
    fetch("/api/env")
      .then((r) => r.json())
      .then((e) => e?.tracker ?? "")
      .catch(() => ""),
  );
  if (tracker !== "ado")
    throw new Error(
      `${ADO_BAR_ROUTE} was opened on a ${tracker || "trackerless"} Space, so the scan would not cover an Azure DevOps tab's bar`,
    );
  const before = await adoBarState(page);
  if (before.bars !== 1 || before.filterButtons !== 1)
    throw new Error(
      `${ADO_BAR_ROUTE} drew ${before.bars} search-and-filters bar(s) and ${before.filterButtons} Filters button(s), so the scan would not cover the bar`,
    );
  await setTwoBarChoices(page);
  if (open) await page.locator("[data-filter-bar] [data-filter-button]").first().click();
  const after = await adoBarState(page);
  if (!TWO_ACTIVE.test(after.name) || after.panelOpen !== open)
    throw new Error(
      `${ADO_BAR_ROUTE}'s Filters read "${after.name}" with the panel ${after.panelOpen ? "open" : "closed"}, so the scan would not cover two choices with the panel ${open ? "open" : "closed"}`,
    );
}

// The Focus tab with tracker data: Home's list at Tier 1 on an active Azure DevOps Space, every
// panel drawn with rows -- the fixture's own Space reaches no tracker, so its panels draw their
// empty states and axe never reads a row's controls. The tracker's answers are mocked in the
// browser, example data only: /api/env names Tier 1, and the pull requests and work items come
// back with rows; the cards and their checklists are the fixture hub's own. Before axe runs it
// checks every panel drew its rows and Active Cards drew a checklist bar, or the scan would not
// cover them.
const FOCUS_DATA = [{ group: "shell and Home", route: "/" }];
const FOCUS_PR = "Example pull request for the upload retry";
const FOCUS_WORK = "Example work item for large files";
const FOCUS_ROUTES = [
  [
    /\/api\/prs(\?|$)/,
    () => ({
      count: 1,
      ok: true,
      reason: null,
      prs: [
        {
          pull_request_id: 9001,
          title: FOCUS_PR,
          role: "author",
          project: "ExampleProject",
          repo: "ExampleProject",
          created: "2026-12-01T09:00:00Z",
          source_branch: "refs/heads/user/401-add-retry-to-upload",
          target_branch: "refs/heads/main",
          url: "https://dev.azure.com/example-org/ExampleProject/_git/ExampleProject/pullrequest/9001",
          reviewers: [
            { name: "Example User", unique_name: "user@example.com", vote: 0, has_declined: false },
          ],
          my_vote: 0,
          my_declined: false,
          is_draft: false,
          open_threads: null,
        },
      ],
    }),
  ],
  [
    /\/api\/work-items(\?|$)/,
    () => ({
      count: 2,
      ok: true,
      reason: null,
      items: [
        { id: 402, title: FOCUS_WORK, type: "Bug", state: "Active" },
        { id: 401, title: "Example task for the upload retry", type: "Task", state: "New" },
      ].map((w) => ({
        ...w,
        project: "ExampleProject",
        sprint: "Sprint 1",
        updated: "2026-12-01",
        url: `https://dev.azure.com/example-org/ExampleProject/_workitems/edit/${w.id}`,
      })),
    }),
  ],
];
async function mockFocusData(ctx) {
  await ctx.route(/\/api\/env(\?|$)/, async (route) => {
    const response = await route.fetch();
    const env = await response.json();
    await route.fulfill({
      response,
      json: { ...env, tier: 1, tracker: "ado", spaceStatus: "active" },
    });
  });
  for (const [url, body] of FOCUS_ROUTES)
    await ctx.route(url, (route) => route.fulfill({ json: body() }));
}
async function checkFocusData(page) {
  for (const text of [FOCUS_PR, FOCUS_WORK]) {
    const drawn = await page
      .getByText(text)
      .first()
      .waitFor({ timeout: 30000 })
      .then(
        () => true,
        () => false,
      );
    if (!drawn)
      throw new Error(
        `the Focus tab did not draw "${text}", so the scan would not cover its panel with rows`,
      );
  }
  const bars = await page.getByRole("progressbar").count();
  if (bars === 0)
    throw new Error(
      "the Focus tab drew no checklist bar on Active Cards, so the scan would not cover one",
    );
}

// The Backlog list with rows: Home's Backlog tab is an active GitHub Space's, and the ON pass has
// given the fixture's Space its GitHub address but left it local, so /api/env is answered as active and /api/backlog and the triage
// read come back with example rows -- a ranked release (one row placed by its GitHub milestone),
// a card with no release and more issues with no card than one page holds, so the pager is drawn
// too. In the ON pass, where Team Agile is on, so its Triage link is drawn. Before axe runs it
// checks the two tables, the lines with no release, the Triage link and the pager drew; two more passes scan it with the
// card with no release's row menu open, and with its release picker open.
const BACKLOG_LIST = [{ group: "shell and Home", route: "/ranked" }];
const BACKLOG_ISSUES = "https://github.com/example-org/example-repo/issues/";
function backlogRow(rank, id, number, title, extra) {
  return {
    rank,
    id,
    title,
    type: "Task",
    milestone: "",
    tags: [],
    age: 5,
    created: "2026-11-20",
    file: `${id}-example.prompt.md`,
    in_play: false,
    number,
    url: number ? `${BACKLOG_ISSUES}${number}` : "",
    severity: "",
    opened: "2026-11-20",
    state: "Backlog",
    release: "v1.2.0",
    from_milestone: false,
    ...extra,
  };
}
const BACKLOG_DATA = () => ({
  space: "test",
  count: 4,
  rows: [
    backlogRow(1, "K7M2", 12, "Example card for the upload retry", {
      severity: "sev1",
      state: "In Progress",
      in_play: true,
    }),
    backlogRow(2, "H3RE", 13, "Example card for large files", { type: "Bug" }),
    backlogRow(null, "P7NX", 14, "Example card its milestone placed", { from_milestone: true }),
    backlogRow(null, "Q4R9", null, "Example card with no release", { release: "" }),
  ],
  issues: Array.from({ length: 28 }, (_, i) => ({
    number: 100 - i,
    title: `Example issue ${100 - i}`,
    url: `${BACKLOG_ISSUES}${100 - i}`,
    severity: i % 3 === 0 ? "sev2" : "",
    opened: `2026-11-${String(28 - i).padStart(2, "0")}`,
    milestone: "",
    release: "",
    from_milestone: false,
  })),
  severities: ["sev1", "sev2", "sev3"],
  tracker: { ok: true, reason: "" },
});
async function mockBacklogList(ctx) {
  await ctx.route(/\/api\/env(\?|$)/, async (route) => {
    const response = await route.fetch();
    const env = await response.json();
    await route.fulfill({
      response,
      json: { ...env, tier: 1, tracker: "github", spaceStatus: "active" },
    });
  });
  await ctx.route(/\/api\/backlog(\?|$)/, (route) => route.fulfill({ json: BACKLOG_DATA() }));
  await ctx.route(/\/api\/ritual\/triage(\?|$)/, (route) =>
    route.fulfill({
      json: { tracker: { ok: true, reason: "" }, groups: [{ milestone: "", unrouted: 3 }] },
    }),
  );
}
async function checkBacklogList(page) {
  const drawn = await page
    .getByRole("table")
    .nth(1)
    .waitFor({ timeout: 30000 })
    .then(
      () => true,
      () => false,
    );
  if (!drawn)
    throw new Error(
      "the Backlog tab did not draw its two tables, so the scan would not cover its rows",
    );
  if ((await page.getByRole("list", { name: "Cards with no release" }).count()) === 0)
    throw new Error("the Backlog tab drew no lines for its card with no release");
  for (const [what, part] of [
    ["the Triage link", page.getByRole("link", { name: /waiting for triage/ })],
    ["the pager", page.getByRole("button", { name: "Next page" })],
  ]) {
    if ((await part.count()) === 0)
      throw new Error(`the Backlog tab drew no ${what}, so the scan would not cover it`);
  }
}
// The row menu on the card with no release, opened from the keyboard and left open, so
// the scan covers the popover: Enter on the row's `...` opens it on its first item.
const BACKLOG_NO_RELEASE = /^Actions for Q4R9 /;
async function openBacklogMenu(page) {
  const trigger = page.getByRole("button", { name: BACKLOG_NO_RELEASE });
  if ((await trigger.count()) === 0)
    throw new Error("the Backlog tab drew no menu on its card with no release");
  await trigger.focus();
  await page.keyboard.press("Enter");
  const door = page.getByRole("menuitem", { name: "Choose its release…" });
  await door.waitFor({ timeout: 10000 }).catch(() => {
    throw new Error("Enter on the row's menu did not open it on Choose its release…");
  });
  return door;
}
async function checkBacklogMenu(page) {
  await checkBacklogList(page);
  await openBacklogMenu(page);
}
// The picker under that row, opened from the menu with the keyboard: the focus lands on
// its select, Esc gives it back to the row's menu, and it is opened again for the scan.
async function checkBacklogPicker(page) {
  await checkBacklogList(page);
  const focused = () =>
    page.evaluate(() => {
      const el = document.activeElement;
      return { tag: el?.tagName ?? "", label: el?.getAttribute("aria-label") ?? "" };
    });
  const open = async () => {
    await openBacklogMenu(page);
    await page.keyboard.press("Enter");
    await page
      .getByRole("combobox", { name: "Release" })
      .waitFor({ timeout: 10000 })
      .catch(() => {
        throw new Error("Choose its release… did not open the picker under the row");
      });
    await page.waitForTimeout(SETTLE_MS);
    const at = await focused();
    if (at.tag !== "SELECT")
      throw new Error(`the picker should open on its release select; the focus was on ${at.tag}`);
  };
  await open();
  await page.keyboard.press("Escape");
  await page.waitForTimeout(SETTLE_MS);
  const back = await focused();
  if (!BACKLOG_NO_RELEASE.test(back.label))
    throw new Error(
      `Esc in the picker should give the focus back to the row's menu; it was on ${back.tag} "${back.label}"`,
    );
  await open();
}

// Reorder on, with a move held: Reorder pressed (it reads Done, pressed), the first ranked row
// moved down a place with Alt+Down on its grip, so the scan covers the rank selects, the grips,
// the row menus, the held row's tint and the hold strip with its Undo. The Plan the hold would
// send is answered here and never reaches the bridge; the scan runs inside the five seconds.
async function mockBacklogReorder(ctx) {
  await mockBacklogList(ctx);
  await ctx.route(/\/api\/cmd\/Plan$/, (route) =>
    route.fulfill({
      json: {
        command: "Plan",
        status: "success",
        exit_code: 0,
        output: "",
        error: null,
        duration: 0,
      },
    }),
  );
}
async function checkBacklogReorder(page) {
  await checkBacklogList(page);
  const reorder = page.getByRole("button", { name: "Reorder" });
  if ((await reorder.count()) === 0) throw new Error("the Backlog tab drew no Reorder button");
  await reorder.click();
  const done = page.getByRole("button", { name: "Done" });
  await done.waitFor({ timeout: 10000 }).catch(() => {
    throw new Error("Reorder did not turn into Done");
  });
  if ((await done.getAttribute("aria-pressed")) !== "true")
    throw new Error("Done is not marked pressed (aria-pressed)");
  const grip = page.getByRole("button", { name: "Move #12" });
  await grip.waitFor({ timeout: 10000 }).catch(() => {
    throw new Error("Reorder drew no grip on the first ranked row");
  });
  await grip.focus();
  await page.keyboard.press("Alt+ArrowDown");
  await page
    .getByText(/^Moved #12 to 2 in v1\.2\.0\./)
    .first()
    .waitFor({ timeout: 10000 })
    .catch(() => {
      throw new Error("Alt+Down on the grip held no move on the strip");
    });
  await page.waitForTimeout(SETTLE_MS);
}

// The Triage page's deck, with its seats: the fixture's Space is not a GitHub one and its hub
// has no org.json, so the triage read and the org chart are answered here -- two open issues,
// and an org with the owner, a VP, a vacant seat, a team lead with a seat per Space, and the
// builder pool. Three states are scanned: the seats at rest, the builder pool's question open,
// and Close's line open. Each checks its part drew before axe runs; nothing is pressed that
// writes.
const TRIAGE_DECK = [{ group: "solitaireAgile", route: "/solitaire-agile/triage" }];
const TRIAGE_ISSUES = "https://github.com/example-org/example-repo/issues/";
function triageIssue(number, title, extra) {
  return {
    number,
    title,
    url: `${TRIAGE_ISSUES}${number}`,
    worker: "",
    size: "",
    assignee: "",
    who: "",
    severity: "",
    deepWater: false,
    type: "bug",
    opened: "2026-11-20T00:00:00Z",
    excerpt: "An example issue's first lines, as the agent cuts them.",
    ...extra,
  };
}
const TRIAGE_DATA = () => ({
  ceremony: "triage",
  space: SPACE,
  tracker: { ok: true, reason: "" },
  slots: ["milestone", "severity", "size"],
  severities: ["sev1", "sev2", "sev3"],
  deepWaterLabel: "deep-water",
  sizes: [
    { label: "fable", name: "Fable" },
    { label: "opus", name: "Opus" },
    { label: "sonnet", name: "Sonnet" },
  ],
  groups: [
    {
      milestone: "",
      open: 2,
      routed: 0,
      unrouted: 2,
      context: "2 open, 0 routed, 2 unrouted",
      issues: [
        triageIssue(21, "Example issue the deck opens on", { severity: "sev2" }),
        triageIssue(22, "Example issue under it", { deepWater: true, type: "enhancement" }),
      ],
    },
  ],
  text: `Triage -- ${SPACE}\n`,
});
function triageSeat(id, fields) {
  return {
    id,
    roleTitle: null,
    model: null,
    modelName: null,
    person: null,
    session: null,
    merges: null,
    space: null,
    state: fields.model || fields.person ? "staffed" : "vacant",
    ...fields,
  };
}
function triagePosition(id, title, reportsTo, level, seats) {
  return {
    id,
    title,
    prompt: null,
    reportsTo,
    defaultModel: null,
    recommend: [],
    level,
    seats,
    promptTitle: null,
    promptRef: null,
    promptDescription: null,
    defaultModelName: null,
  };
}
const TRIAGE_ORG = () => ({
  activeTree: "example",
  tree: {
    id: "example",
    title: "Example org",
    size: null,
    shortDescription: null,
    description: null,
    teamSize: null,
    preset: null,
    positions: [
      triagePosition("owner", "Owner", null, 0, [triageSeat("owner", { person: "Example" })]),
      {
        ...triagePosition("vp-engineering", "VP of engineering", "owner", 1, [
          triageSeat("vp-engineering", { model: "opus", modelName: "Opus 5.5" }),
        ]),
        // A role's description: the seat's hint, said at rest as its aria-description.
        promptDescription: "Own delivery across the org and decide who works on what.",
      },
      triagePosition("design-lead", "Design lead", "owner", 1, [triageSeat("design-lead", {})]),
      triagePosition("team-lead", "Team lead", "vp-engineering", 2, [
        triageSeat("other", { model: "opus", modelName: "Opus 5.5", space: "other" }),
        triageSeat(SPACE, { model: "opus", modelName: "Opus 5.5", space: SPACE }),
      ]),
      triagePosition("builder", "Builder", "team-lead", 3, []),
    ],
  },
});
async function mockTriageDeck(ctx) {
  await ctx.route(/\/api\/ritual\/triage(\?|$)/, (route) => route.fulfill({ json: TRIAGE_DATA() }));
  await ctx.route(/\/api\/ritual\/org(\?|$)/, (route) => route.fulfill({ json: TRIAGE_ORG() }));
  // A held hand-off is sent when its hold ends: answered here, so no scan ever writes.
  await ctx.route(/\/api\/cmd\/(Route|CloseItem)$/, (route) =>
    route.fulfill({
      json: {
        command: "Route",
        status: "success",
        exit_code: 0,
        output: "",
        error: null,
        duration: 0,
      },
    }),
  );
}
async function checkTriageSeats(page) {
  const pool = page.getByRole("button", { name: /^Builder pool/ });
  const drawn = await pool.waitFor({ timeout: 30000 }).then(
    () => true,
    () => false,
  );
  if (!drawn)
    throw new Error("the Triage page drew no seats, so the scan would not cover the seat stack");
  for (const [what, part] of [
    ["the vacant seat", page.getByRole("button", { name: /^Design lead/ })],
    ["Skip", page.getByRole("button", { name: "Skip" })],
    ["Close", page.getByRole("button", { name: "Close" })],
    ["Split", page.getByRole("button", { name: "Split" })],
  ]) {
    if ((await part.count()) === 0)
      throw new Error(`the Triage page drew no ${what}, so the scan would not cover it`);
  }
  return pool;
}
// The card mid-drag, as a screenshot catches it: a dragstart on the card lifts it and lights
// every zone, a dragenter on a seat makes it the zone under the card. Both are state on the page
// (data-lifted, data-lit, data-over), so the scan reads the drag states, not the browser's ghost.
async function dragTriageCard(page) {
  await checkTriageSeats(page);
  const state = await page.evaluate(() => {
    const card = document.querySelector('[data-testid="triage-card"]');
    const seat = document.querySelector('[data-testid="triage-target-builder"]');
    if (!card || !seat) return "no card or no builder pool";
    const dataTransfer = new DataTransfer();
    card.dispatchEvent(new DragEvent("dragstart", { bubbles: true, dataTransfer }));
    seat.dispatchEvent(
      new DragEvent("dragenter", { bubbles: true, cancelable: true, dataTransfer }),
    );
    seat.dispatchEvent(
      new DragEvent("dragover", { bubbles: true, cancelable: true, dataTransfer }),
    );
    return "";
  });
  if (state) throw new Error(`the Triage drag could not start: ${state}`);
  for (const [what, selector] of [
    ["a lifted card", '[data-testid="triage-card"][data-lifted]'],
    ["a lit zone", "[data-lit]"],
    ["the zone under the card", '[data-testid="triage-target-builder"][data-over]'],
  ]) {
    const drawn = await page
      .locator(selector)
      .first()
      .waitFor({ timeout: 10000 })
      .then(
        () => true,
        () => false,
      );
    if (!drawn) throw new Error(`the Triage drag drew no ${what}, so the scan would not cover it`);
  }
}
// A card held on its way to a seat: the pending pill and an enabled Undo in the header.
async function holdTriageCard(page) {
  await checkTriageSeats(page);
  await page.getByRole("button", { name: /^VP of engineering/ }).click();
  const held = await page
    .getByTestId("hold-line-pill")
    .waitFor({ timeout: 10000 })
    .then(
      () => true,
      () => false,
    );
  if (!held)
    throw new Error("the Triage page drew no pending pill, so the scan would not cover it");
}
async function openTriagePool(page) {
  const pool = await checkTriageSeats(page);
  await pool.click();
  const asked = await page
    .getByRole("group", { name: "Build with" })
    .waitFor({ timeout: 10000 })
    .then(
      () => true,
      () => false,
    );
  if (!asked)
    throw new Error("the builder pool did not ask Build with, so the scan would not cover it");
}
async function openTriageClose(page) {
  await checkTriageSeats(page);
  await page.getByRole("button", { name: "Close" }).click();
  const asked = await page
    .getByRole("group", { name: /^Close #21 as/ })
    .waitFor({ timeout: 10000 })
    .then(
      () => true,
      () => false,
    );
  if (!asked) throw new Error("Close drew no line, so the scan would not cover it");
}

// Opening the filters panel moves the focus to its first chip, on every open; the ring is
// :focus-visible's, so a mouse open draws none and a keyboard open does. jsdom does not track
// how the focus came, so this is checked here, in a browser: once, on Home, in one theme.
async function checkFilterOpenFocus(browser, base) {
  const firstChipFocus = async (how) => {
    const page = await browser.newPage({ viewport: VIEWPORT });
    try {
      await openRoute(page, base, "/");
      await page.waitForTimeout(SETTLE_MS);
      const toggle = page.locator("[data-filter-bar] [data-filter-button]").first();
      if ((await toggle.count()) === 0)
        throw new Error("Home drew no search-and-filters bar, so the filter focus was not checked");
      if (how === "mouse") {
        await toggle.click();
      } else {
        await toggle.focus();
        await page.keyboard.press("Enter");
      }
      await page.waitForTimeout(SETTLE_MS);
      return await page.evaluate(() => {
        const el = document.activeElement;
        const panel = el?.closest('[role="region"]');
        const first = panel?.querySelector('[role="radio"], [role="checkbox"]');
        return {
          onFirstChip: !!first && el === first,
          focusVisible: !!el && el.matches(":focus-visible"),
          what: `${el?.getAttribute("role") ?? el?.tagName} "${(el?.textContent ?? "").trim().slice(0, 24)}"`,
        };
      });
    } finally {
      await page.close();
    }
  };
  const mouse = await firstChipFocus("mouse");
  if (!mouse.onFirstChip || mouse.focusVisible)
    throw new Error(
      `a mouse click on Filters should focus the panel's first chip with no ring; the focus was on ${mouse.what}, :focus-visible ${mouse.focusVisible}`,
    );
  const keyboard = await firstChipFocus("keyboard");
  if (!keyboard.onFirstChip || !keyboard.focusVisible)
    throw new Error(
      `Enter on Filters should focus the panel's first chip with its ring; the focus was on ${keyboard.what}, :focus-visible ${keyboard.focusVisible}`,
    );
}

// The account button with a display name set. The fixture sets none, so the button draws
// one letter (the agent's fallback, or the local part of an email the machine resolves),
// which axe does not hold to its name; two initials it does (label-content-name-mismatch,
// serious). The name is set the way a person sets it -- Config -Set branchUser, through
// PUT /api/config -- on a stack over a COPY of the fixture hub, since the same stack
// archives a card next.
const DISPLAY_NAME = "Example User";
const DISPLAY_INITIALS = "EU";
const ACCOUNT_HOME = [{ group: "shell and Home", route: "/" }];
async function checkAccountButton(page) {
  const button = page.getByRole("button", { name: /you and your settings/i });
  await button.waitFor({ timeout: 30000 });
  const drawn = ((await button.textContent()) ?? "").trim();
  if (drawn !== DISPLAY_INITIALS)
    throw new Error(
      `the account button drew "${drawn}" with the display name "${DISPLAY_NAME}" set, so the scan would not cover its initials`,
    );
}

// The Board just after a card is archived from its Actions menu. The confirm dialog's
// close leaves #root aria-hidden for a moment, which axe reads as aria-hidden-focus when it
// scans at once; a person's next look is a beat later, and so is the scan's.
const ARCHIVE_CARD = "Task401-add-retry-to-upload.prompt.md";
const ARCHIVE_BOARD = [{ group: "the board and cards", route: "/board" }];
const AFTER_ARCHIVE_MS = 1000;
async function archiveFromMenu(page) {
  const card = page.locator('button[aria-label^="Actions for "][aria-label*="retry" i]').first();
  if ((await card.count()) === 0)
    throw new Error(
      `the Board drew no Actions menu for ${ARCHIVE_CARD}, so the scan would not cover an archive`,
    );
  await card.click();
  await page.getByRole("menuitem", { name: /^Archive/ }).click();
  const dialog = page.getByRole("alertdialog").or(page.getByRole("dialog"));
  await dialog.getByRole("button", { name: "Archive", exact: true }).click();
  await dialog.waitFor({ state: "detached", timeout: 30000 });
  const gone = await card.waitFor({ state: "detached", timeout: 30000 }).then(
    () => true,
    () => false,
  );
  if (!gone)
    throw new Error(
      `${ARCHIVE_CARD} was still on the Board after Archive, so the scan would not cover an archive`,
    );
  await page.waitForTimeout(AFTER_ARCHIVE_MS);
  await page.mouse.move(0, 0);
}

/** The display-name and archive states, on their own stack over a copy of the fixture hub. */
async function auditAccountStates({ browser, repoRoot, python, AxeBuilder, findings, notes }) {
  const scratch = mkdtempSync(join(tmpdir(), "p20-a11y-hub-"));
  const hub = join(scratch, "hub");
  cpSync(join(repoRoot, FIXTURE_HUB), hub, { recursive: true });
  let visited = 0;
  let stack;
  try {
    stack = await startStack({ repoRoot, hub, space: SPACE, python });
    const named = await setConfig(stack.base, { branchUser: DISPLAY_NAME });
    if (named.status !== "success")
      throw new Error(`Config -Set branchUser: ${named.error ?? named.status}`);
    for (const theme of THEMES) {
      console.log(`smoke: a11y -- the account button with a display name set, ${theme}`);
      visited += await auditPass(
        browser,
        stack,
        { mode: "off", theme, prepare: checkAccountButton },
        findings,
        notes,
        AxeBuilder,
        ACCOUNT_HOME,
      );
    }
    for (const theme of THEMES) {
      // Each theme archives the same card: the copy's original goes back into current/
      // first, and Archive keeps the earlier round beside it (-r1).
      copyFileSync(
        join(repoRoot, FIXTURE_HUB, SPACE, "current", ARCHIVE_CARD),
        join(hub, SPACE, "current", ARCHIVE_CARD),
      );
      console.log(`smoke: a11y -- the Board just after a card is archived, ${theme}`);
      visited += await auditPass(
        browser,
        stack,
        { mode: "off", theme, prepare: archiveFromMenu },
        findings,
        notes,
        AxeBuilder,
        ARCHIVE_BOARD,
      );
    }
  } finally {
    if (stack) await stack.stop();
    rmSync(scratch, { recursive: true, force: true });
  }
  return visited;
}

// Every page, by group (the fix PRs' groups) and the module that mounts it
// (null: core, mounted in both passes). Parameters are the fixture hub's files.
const PAGES = [
  // shell and Home -- Home's tabs and the System page
  { group: "shell and Home", route: "/" },
  { group: "shell and Home", route: "/sprint" },
  { group: "shell and Home", route: "/actions" },
  { group: "shell and Home", route: "/system" },
  { group: "shell and Home", route: "/daily" },
  { group: "shell and Home", route: "/connect/test" },
  // the board and cards
  { group: "the board and cards", route: "/board" },
  { group: "the board and cards", route: "/backlog" },
  { group: "the board and cards", route: "/prompts/Task401-add-retry-to-upload.prompt.md" },
  { group: "the board and cards", route: "/prompts/402-timeout-on-large-files.prompt.md" },
  { group: "the board and cards", route: "/pr-comments/402-timeout-on-large-files.prompt.md" },
  { group: "the board and cards", route: "/review" },
  { group: "the board and cards", route: "/issue/1" },
  // design and docs (Home's tabs and their reading rooms)
  { group: "design and docs", route: "/design" },
  { group: "design and docs", route: "/design/design/board-ideas.md" },
  { group: "design and docs", route: "/docs" },
  { group: "design and docs", route: "/docs/README.md" },
  // Studio (core)
  { group: "Studio", route: "/studio" },
  { group: "Studio", route: "/studio/design/board-ideas.md" },
  // the Prompts card's reading room: a shipped prompt, read from the package's agentic/
  { group: "Studio", route: "/studio/prompts/pr-ship" },
  // the opt-in modules
  { group: "growth", module: "growth", route: "/growth" },
  {
    group: "growth",
    module: "growth",
    route: "/growth/goals/goal-2026-improve-test-coverage-patterns.prompt.md",
  },
  { group: "growth", module: "growth", route: "/skills" },
  { group: "communication", module: "communication", route: "/communication" },
  { group: "communication", module: "communication", route: "/communication/1on1/2026-02-05.md" },
  {
    group: "communication",
    module: "communication",
    route: "/communication/sessions/2026-02-05.md",
  },
  { group: "communication", module: "communication", route: "/communication/sessions/new" },
  { group: "organize", module: "organize", route: "/organize" },
  { group: "deck", module: "deck", route: "/decks" },
  { group: "deck", module: "deck", route: "/deck/the-toolkit" },
  { group: "deck", module: "deck", route: "/deck/the-toolkit/notes" },
  { group: "lounge", module: "lounge", route: "/lounge" },
  { group: "solitaireAgile", module: "solitaireAgile", route: "/solitaire-agile" },
  { group: "solitaireAgile", module: "solitaireAgile", route: "/solitaire-agile/triage" },
  { group: "solitaireAgile", module: "solitaireAgile", route: "/solitaire-agile/releases" },
  { group: "solitaireAgile", module: "solitaireAgile", route: "/solitaire-agile/org" },
  { group: "solitaireAgile", module: "solitaireAgile", route: "/deck/ritual/standup" },
];

/** An element's markup, one line, no class list, cut short. */
const elementText = (html) =>
  html
    .replace(/\s+class="[^"]*"/g, "")
    .replace(/\s+style="[^"]*"/g, "")
    .replace(/\s+/g, " ")
    .slice(0, 200);

/** What a page showed that says it did not draw -- noted, never fixed here. */
const NOT_DRAWN = /\b(Not Found|404)\b|Something went wrong|Unexpected Application Error/i;

/** A browser context whose localStorage holds the theme, and any `storage` keys, before the app runs. */
async function auditContext(browser, theme, storage = {}, viewport = VIEWPORT, mock) {
  const ctx = await browser.newContext({ viewport });
  // A state whose data the fixture cannot give answers it in the browser (mockFocusData).
  if (mock) await mock(ctx);
  await ctx.addInitScript(
    (entries) => {
      try {
        for (const [key, value] of entries) localStorage.setItem(key, value);
      } catch {
        /* a context that refuses storage is the matrix's case, not this one */
      }
    },
    [[themeKey, theme], ...Object.entries(storage)],
  );
  return ctx;
}

async function auditPass(
  browser,
  stack,
  { mode, theme, storage, prepare, viewport, mock, openSurface },
  findings,
  notes,
  AxeBuilder,
  only,
) {
  const ctx = await auditContext(browser, theme, storage, viewport, mock);
  const page = await ctx.newPage();
  const errors = [];
  page.on("pageerror", (e) => errors.push(String(e).split("\n")[0]));
  const pages = only ?? PAGES.filter((p) => !p.module || mode === "on");
  try {
    for (const p of pages) {
      errors.length = 0;
      try {
        await openRoute(page, stack.base, p.route);
      } catch (err) {
        notes.push(
          `${p.route} [${theme}, modules ${mode}]: did not open -- ${String(err.message ?? err).split("\n")[0]}`,
        );
        continue;
      }
      // A pass that audits a state, not only a page, sets it here (setOneFilter).
      if (prepare) await prepare(page);
      // Settle before axe looks: a page draws in phases (a badge arrives with its
      // data, a transition runs), and a rule read mid-phase came and went between
      // two runs of the same tree. The network quiet, then a beat for the paint.
      await page.waitForLoadState("networkidle", { timeout: 8000 }).catch(() => {});
      await page.waitForTimeout(SETTLE_MS);
      // A page still loading is audited as its shell alone -- a whole pass once
      // came back with half its findings that way, on a busy machine. So give a
      // slow agent longer, and if the page never finishes, say so beside its
      // findings rather than let a short list pass as a clean one.
      const stillLoading = () => page.evaluate(() => /\bLoading\b/.test(document.body.innerText));
      if (await stillLoading()) {
        await page
          .waitForFunction(() => !/\bLoading\b/.test(document.body.innerText), null, {
            timeout: LOADING_GRACE_MS,
          })
          .then(() => page.waitForTimeout(SETTLE_MS))
          .catch(() => {});
        if (await stillLoading())
          notes.push(`${p.route} [${theme}, modules ${mode}]: still loading when axe ran`);
      }
      const text = await page.evaluate(() => document.body.innerText);
      if (NOT_DRAWN.test(text))
        notes.push(`${p.route} [${theme}, modules ${mode}]: drew "${NOT_DRAWN.exec(text)[0]}"`);
      if (errors.length > 0)
        notes.push(`${p.route} [${theme}, modules ${mode}]: page error -- ${errors.join(" | ")}`);
      let result;
      try {
        result = await new AxeBuilder({ page }).exclude(TABSTER_DUMMY).analyze();
      } catch (err) {
        notes.push(
          `${p.route} [${theme}, modules ${mode}]: axe did not run -- ${String(err.message ?? err).split("\n")[0]}`,
        );
        continue;
      }
      for (const v of result.violations) {
        findings.push({
          impact: v.impact ?? "minor",
          rule: v.id,
          help: v.help,
          helpUrl: v.helpUrl,
          group: p.group,
          route: p.route,
          theme,
          mode,
          openSurface: !!openSurface,
          // The selector, and the element itself cut short with its class list
          // dropped -- Fluent's generated class names make a selector alone hard to
          // read back to a component, and the attributes and text are what do.
          targets: v.nodes.map((n) => `${n.target.join(" ")}   <- ${elementText(n.html)}`),
        });
      }
    }
  } finally {
    await ctx.close();
  }
  return pages.length;
}

export async function runA11y({ repoRoot, agentPort, webPort, python }) {
  if (!themeKey || !firstLight) {
    console.error(
      "FAIL  could not read the theme key or FIRST_LIGHT from the web source -- nothing to set the theme with.",
    );
    return 1;
  }
  if (!guideSeenKey) {
    console.error(
      "FAIL  could not read PR_COMMENTS_GUIDE_SEEN_KEY from PRCommentsDetail.tsx -- nothing to close the how-to with.",
    );
    return 1;
  }
  // Imported here, not at the top: smoke.mjs imports this file for every mode,
  // and a checkout whose node_modules predates the package must still run the
  // others. This one says what to run instead.
  let AxeBuilder;
  try {
    ({ AxeBuilder } = await import("@axe-core/playwright"));
  } catch {
    console.error(
      "FAIL  @axe-core/playwright is not installed. Run `npm install` (or `npm ci`) in web/, then re-run.",
    );
    return 1;
  }
  const browser = await launchChromium();
  console.log(`smoke: a11y -- starting a scratch agent and Vite on ${FIXTURE_HUB}`);
  let stack;
  try {
    stack = await startStack({
      repoRoot,
      hub: join(repoRoot, FIXTURE_HUB),
      space: SPACE,
      agentPort,
      webPort,
      python,
    });
  } catch (err) {
    console.error(`FAIL  ${err.message}`);
    await browser.close();
    return 1;
  }
  console.log(`smoke: ${stack.base} (agent ${stack.agentPort}, scratch package ${stack.pkg})`);
  const findings = [];
  const notes = [];
  let visited = 0;
  let broke = false;
  try {
    for (const mode of ["off", "on"]) {
      if (mode === "on") {
        // Team Agile's pages mount only where the Space is answered With agents,
        // so the ON pass runs on the fixture's Space answered so.
        const answered = await answerWithAgents(stack.base, SPACE);
        if (answered.status !== "success")
          throw new Error(`answer the Space With agents: ${answered.error ?? answered.status}`);
      }
      const wrote = await setFlags(
        stack.base,
        Object.fromEntries(FLAGS.map((f) => [f, mode === "on"])),
      );
      if (wrote.status !== "success")
        throw new Error(`Config -Set every module flag ${mode}: ${wrote.error ?? wrote.status}`);
      for (const theme of THEMES) {
        console.log(`smoke: a11y -- modules ${mode}, ${theme}`);
        visited += await auditPass(browser, stack, { mode, theme }, findings, notes, AxeBuilder);
      }
      if (mode === "off") {
        // An Azure DevOps tab's bar with two choices in force, closed and open, in both themes
        // at the desktop width and a tablet's. In the off pass, before the on pass answers the
        // Space With agents -- which gives it a GitHub address, so its Board is then a GitHub
        // Space's (the same bar, checked in the matrix's GitHub board case).
        for (const theme of THEMES) {
          for (const [width, viewport] of [
            ["desktop", VIEWPORT],
            ["tablet", TABLET],
          ]) {
            for (const open of [false, true]) {
              console.log(
                `smoke: a11y -- the Azure DevOps Board's bar, two choices, ${open ? "open" : "closed"}, ${theme}, ${width}`,
              );
              visited += await auditPass(
                browser,
                stack,
                { mode, theme, viewport, prepare: (page) => setTwoAdoChoices(page, { open }) },
                findings,
                notes,
                AxeBuilder,
                ADO_BAR,
              );
            }
          }
        }
        // The Focus tab with tracker data, in both themes -- here too, while the Space is still
        // an Azure DevOps one.
        for (const theme of THEMES) {
          console.log(`smoke: a11y -- the Focus tab with tracker data, ${theme}`);
          visited += await auditPass(
            browser,
            stack,
            { mode, theme, mock: mockFocusData, prepare: checkFocusData },
            findings,
            notes,
            AxeBuilder,
            FOCUS_DATA,
          );
        }
      }
    }
    // The PR comments page with its how-to closed: the visit remembered, as on every visit after the first.
    const storage = { [guideSeenKey]: "1" };
    for (const theme of THEMES) {
      console.log(`smoke: a11y -- the PR comments page with the how-to closed, ${theme}`);
      const probeCtx = await auditContext(browser, theme, storage);
      const probe = await probeCtx.newPage();
      await openRoute(probe, stack.base, PR_COMMENTS_CLOSED[0].route);
      await probe.waitForTimeout(SETTLE_MS);
      const expanded = await probe
        .getByRole("button", { name: HOW_TO_TOGGLE })
        .getAttribute("aria-expanded");
      await probeCtx.close();
      if (expanded !== "false")
        throw new Error(
          `the PR comments page's how-to was not closed (aria-expanded ${expanded}), so the scan would not cover it`,
        );
      visited += await auditPass(
        browser,
        stack,
        { mode: "on", theme, storage },
        findings,
        notes,
        AxeBuilder,
        PR_COMMENTS_CLOSED,
      );
    }
    // Home with one filter in force, so the toggle's count is drawn.
    for (const theme of THEMES) {
      console.log(`smoke: a11y -- Home with a filter in force, ${theme}`);
      visited += await auditPass(
        browser,
        stack,
        { mode: "on", theme, prepare: setOneFilter },
        findings,
        notes,
        AxeBuilder,
        FILTER_ACTIVE,
      );
    }
    // The Backlog list with rows and its Triage link, in both themes.
    for (const theme of THEMES) {
      console.log(`smoke: a11y -- the Backlog list with rows, ${theme}`);
      visited += await auditPass(
        browser,
        stack,
        { mode: "on", theme, mock: mockBacklogList, prepare: checkBacklogList },
        findings,
        notes,
        AxeBuilder,
        BACKLOG_LIST,
      );
      console.log(`smoke: a11y -- the Backlog list's row menu, open, ${theme}`);
      visited += await auditPass(
        browser,
        stack,
        { mode: "on", theme, mock: mockBacklogList, prepare: checkBacklogMenu, openSurface: true },
        findings,
        notes,
        AxeBuilder,
        BACKLOG_LIST,
      );
      console.log(`smoke: a11y -- the Backlog list's release picker, open, ${theme}`);
      visited += await auditPass(
        browser,
        stack,
        {
          mode: "on",
          theme,
          mock: mockBacklogList,
          prepare: checkBacklogPicker,
          openSurface: true,
        },
        findings,
        notes,
        AxeBuilder,
        BACKLOG_LIST,
      );
      console.log(`smoke: a11y -- the Backlog list in Reorder, a move held, ${theme}`);
      visited += await auditPass(
        browser,
        stack,
        { mode: "on", theme, mock: mockBacklogReorder, prepare: checkBacklogReorder },
        findings,
        notes,
        AxeBuilder,
        BACKLOG_LIST,
      );
    }
    // The Triage page's deck: the seats at rest, the builder pool's question, Close's line, the
    // card mid-drag over a seat, and a card held with its pending pill and Undo.
    for (const theme of THEMES) {
      for (const [what, prepare] of [
        ["its seats", checkTriageSeats],
        ["the builder pool's question", openTriagePool],
        ["Close's line", openTriageClose],
        ["the card mid-drag", dragTriageCard],
        ["a card held", holdTriageCard],
      ]) {
        console.log(`smoke: a11y -- the Triage deck with ${what}, ${theme}`);
        visited += await auditPass(
          browser,
          stack,
          { mode: "on", theme, mock: mockTriageDeck, prepare },
          findings,
          notes,
          AxeBuilder,
          TRIAGE_DECK,
        );
      }
    }
    // Where the focus goes when the filters panel opens, and whether it draws a ring.
    console.log("smoke: a11y -- the filters panel's focus on open, mouse and keyboard");
    await checkFilterOpenFocus(browser, stack.base);
    // The stack is stopped before the account states start their own: a Vite dev server
    // refuses to start while another one serves the same project (Vite's command lock), so
    // no two stacks of this run are ever up at once.
    await stack.stop();
    // The account button with a display name set, and the Board just after an archive.
    visited += await auditAccountStates({
      browser,
      repoRoot,
      python,
      AxeBuilder,
      findings,
      notes,
    });
    // The Prompt Poet's offer, on the sample Space it is made on: the banner must be drawn there
    // for the scan to cover it.
    stack = await startStack({
      repoRoot,
      hub: join(repoRoot, FIXTURE_HUB),
      space: SAMPLE_SPACE,
      python,
    });
    const deckOn = await setFlags(stack.base, { deck: true });
    if (deckOn.status !== "success")
      throw new Error(
        `Config -Set features.deck on the sample Space: ${deckOn.error ?? deckOn.status}`,
      );
    for (const theme of THEMES) {
      console.log(`smoke: a11y -- the sample Space's Home with the first-run offer, ${theme}`);
      const probe = await browser.newPage({ viewport: VIEWPORT });
      await openRoute(probe, stack.base, "/");
      await probe.waitForTimeout(SETTLE_MS);
      const drawn = await probe
        .getByRole("button", { name: "Hide the Prompt Poet banner" })
        .count();
      await probe.close();
      if (drawn === 0)
        throw new Error(
          "the sample Space's Home did not draw the Prompt Poet's banner, so the scan would not cover it",
        );
      visited += await auditPass(
        browser,
        stack,
        { mode: "on", theme },
        findings,
        notes,
        AxeBuilder,
        SAMPLE_HOME,
      );
    }
  } catch (err) {
    broke = true;
    console.error(
      `FAIL  a11y: the run did not finish -- ${String(err && err.stack ? err.stack : err)}`,
    );
    console.error(stack.logs());
  } finally {
    await browser.close();
    await stack.stop();
  }

  for (const impact of IMPACTS) {
    const hits = findings.filter((f) => f.impact === impact);
    console.log("");
    console.log(`== ${impact} (${hits.length}) ==`);
    hits.sort(
      (a, b) =>
        a.group.localeCompare(b.group) ||
        a.route.localeCompare(b.route) ||
        a.rule.localeCompare(b.rule),
    );
    for (const f of hits) {
      console.log(
        `${impact}  ${f.group}  ${f.route}  [${f.theme}, modules ${f.mode}]  ${f.rule} -- ${f.help}`,
      );
      console.log(`    ${f.helpUrl}`);
      for (const t of f.targets) console.log(`    ${t}`);
    }
  }
  if (notes.length > 0) {
    console.log("");
    console.log(`== notes: pages that did not draw cleanly (${notes.length}) ==`);
    for (const n of notes) console.log(`NOTE  ${n}`);
  }
  const count = (i) => findings.filter((f) => f.impact === i).length;
  console.log("");
  console.log(
    `smoke: a11y -- ${count("critical")} critical, ${count("serious")} serious, ${count("moderate")} moderate, ${count("minor")} minor over ${visited} pages`,
  );
  const blocking = count("critical") + count("serious");
  if (blocking > 0)
    console.error(`FAIL  a11y: ${blocking} serious or critical finding(s) -- listed above`);
  // An open menu or popover is drawn inside the main landmark (the shell's
  // portal mount), so a pass that scans one open must find no content outside
  // every landmark. The rule is moderate, so the serious gate above misses it.
  const outside = findings.filter((f) => f.openSurface && f.rule === REGION_RULE);
  if (outside.length > 0)
    console.error(
      `FAIL  a11y: ${outside.length} ${REGION_RULE} finding(s) with a menu or popover open -- listed above`,
    );
  return broke || blocking > 0 || outside.length > 0 ? 1 : 0;
}
