/**
 * The contract file parses here, this half reads it, and the one piece of logic
 * in `consts.ts` -- turning a portable pattern into a JavaScript `RegExp` --
 * does what the other two halves' regex engines do with the same string.
 *
 * The guard at the bottom is the web's third of the three-sided parity check
 * (`Tests/Test-Consts.ps1` and `Tests/test_consts.py` are the others): a literal
 * that lives in `consts.json` must not be retyped in this half's source.
 */

import fs from "node:fs";
import path from "node:path";

import consts from "@consts";

import {
  ASSETS,
  BILLING,
  COMMUNICATION,
  DESIGN,
  AZURE_DEMO_SPACE,
  DOCS,
  FEATURES,
  FOLDERS,
  MODELS,
  ORG,
  RE,
  REMINDERS,
  RITUALS,
  STAMPS,
  STARTWORK,
  STATUS,
  STUDIO,
  TESTS,
  TOKENS,
  PR_ROLES,
  REPLY_STATUSES_BY_TRACKER,
  SIGN_IN,
  USAGE,
  BRIDGE,
  VISIBILITY,
  toRegExp,
} from "./consts";
import { isReleaseState, RELEASE_STATE_WORDS } from "./releaseStates";

const SRC_DIR = path.resolve(__dirname, "..");

describe("consts.json", () => {
  // The web reads spaces.azureDemo to know the shipped sample; nothing else ties it to the Space
  // config.default.json declares, so this does (Tests/test_consts.py holds the same from the agent's side).
  it("spaces.azureDemo names the shipped example Space, local and with no address", () => {
    const shipped = JSON.parse(
      fs.readFileSync(path.resolve(__dirname, "../../../config.default.json"), "utf8"),
    ) as { spaces: Array<{ slug: string; example?: boolean; status?: string; org?: string }> };
    const space = shipped.spaces.filter((s) => s.slug === AZURE_DEMO_SPACE);
    expect(space).toHaveLength(1);
    expect(space[0].example).toBe(true);
    expect(space[0].status).toBe("local");
    expect(space[0].org || "").toBe("");
  });

  it("parses, and is the same object the app imports", () => {
    const raw = JSON.parse(
      fs.readFileSync(path.resolve(__dirname, "../../../consts.json"), "utf8"),
    );
    expect(consts).toEqual(raw);
  });

  it("exposes the values this half reads", () => {
    expect(STATUS.backlog).toBe("Backlog");
    expect(STATUS.active).toBe("Active");
    expect(STATUS.inProgress).toBe("In Progress");
    expect(STATUS.codeReview).toBe("Code Review");
    expect(STAMPS.closed).toBe("**Closed:**");
    expect(STAMPS.started).toBe("**Started:**");
    expect(STAMPS.review).toBe("**Review:**");
    expect(STAMPS.outcome).toBe("**Outcome:**");
    // The meeting record an agenda line came from (NewPrompt -From).
    expect(STAMPS.from).toBe("**From:**");
    // A card's two planning lines, each its own (Plan -Milestone, Plan -Sprint).
    expect(STAMPS.release).toBe("**Release:**");
    // The release line's older name, read forever.
    expect(STAMPS.milestone).toBe("**Milestone:**");
    // An order file's line naming a GitHub milestone the release wraps.
    expect(STAMPS.githubMilestone).toBe("**GitHub milestone:**");
    // A plan file's line marking it a maintenance plan, judged on its own line only.
    expect(STAMPS.maintenance).toBe("**Maintenance:**");
    expect(STAMPS.sprint).toBe("**Sprint:**");
    // Who did the work on a card an agent worked: its model id, beside the Assigned line.
    expect(STAMPS.agent).toBe("**Agent:**");
    expect(TOKENS.prUrl).toBe("PR URL:");
    expect(TOKENS.prReviewHeading).toBe("## PR Review Comments");
    expect(TOKENS.previousRound).toBe("> Previous round:");
    expect(TOKENS.design).toBe("> Design:");
    expect(TOKENS.spec).toBe("> Spec:");
    expect(TOKENS.tags).toBe("Tags:");
    expect(TOKENS.squashPhrase).toBe("squash-merged to");
    expect(TOKENS.posted).toBe("Posted:");
    expect(TOKENS.publishedLabel).toBe("Published:");
    expect(FOLDERS.current).toBe("current");
    expect(FOLDERS.archive).toBe("archive");
    expect(FOLDERS.backlog).toBe("backlog");
    // The org-scoped flags: the same list the CLI's OrgScopedFeatures and the
    // agent's ORG_FEATURES read, so a second one cannot be added to two halves only.
    expect(FEATURES.spaceScoped).toEqual([
      "sprintAwareness",
      "trainingHoursPerQuarter",
      "suggestions",
      "teamSize",
    ]);
    // Read by vite.config.ts (outside src/), not by the bundle: the name of the
    // variable Start-Web.ps1 sets and the dev proxy reads.
    expect(consts.env.agentPort).toBe("P20_AGENT_PORT");
    // The two the test runners and the engine share: every TEAMS_WEBHOOK_*
    // variable starts with the prefix, and while the marker is set nothing posts.
    expect(consts.env.teamsWebhookPrefix).toBe("TEAMS_WEBHOOK_");
    expect(consts.env.testRunMarker).toBe("P20_TEST_RUN");
    // Where the agent listens: Start-Agent.ps1 reads it, the web only states it.
    expect(consts.agent.bindHost).toBe("127.0.0.1");
    expect(consts.agent.apiPrefix).toBe("/api");
    expect(consts.agent.responseHeaders["X-Frame-Options"]).toBe("DENY");
    expect(consts.agent.framablePrefix).toBe("/lounge/");
    expect(consts.agent.framableHeaders["X-Frame-Options"]).toBe("SAMEORIGIN");
    // The two per-process stand-ins for config.local.json that `Web -Dev -Fixture`
    // hands the agent. The web never reads them -- it reads /api/env -- but
    // the contract is stated on all three sides.
    expect(consts.env.activeSpace).toBe("P20_ACTIVE_SPACE");
    expect(consts.env.promptsRoot).toBe("PROMPTS_ROOT");
    expect(consts.env.features).toBe("P20_FEATURES");
    // Where the agent's on-disk cache goes instead of the user cache folder: the
    // test runners set it, the agent reads it. Stated here for the same reason.
    expect(consts.env.agentCacheDir).toBe("P20_AGENT_CACHE_DIR");
    // Where the machine's test history goes instead of its per-machine folder:
    // the test runners set it, the CLI and the agent read it.
    expect(consts.env.testHistoryDir).toBe("P20_TEST_HISTORY_DIR");
    // The instant the CLI's Standup reads the clock as, in a test run only. The
    // web never reads it; the name is stated on all three sides.
    expect(consts.env.standupAsOf).toBe("P20_STANDUP_AS_OF");
    // The line a send writes under ## Sent, from the web button and from SendTeams -Session.
    expect(STAMPS.sent).toBe("Sent to");
    // Organize's reminders: the footer lines, the due pattern, and the two word lists.
    expect(STAMPS.due).toBe("**Due:**");
    expect(STAMPS.source).toBe("**Source:**");
    expect(STAMPS.ref).toBe("**Ref:**");
    // A card's pictures: the two footer lines, the Space's folder, and what Cover takes.
    expect(STAMPS.cover).toBe("**Cover:**");
    expect(STAMPS.before).toBe("**Before:**");
    expect(FOLDERS.assets).toBe("assets");
    // A release's order: one file per release, the Space's sibling of the card folders; milestones is its older name.
    expect(FOLDERS.releases).toBe("releases");
    expect(FOLDERS.milestones).toBe("milestones");
    expect(ASSETS.coverExtensions).toEqual(["png", "jpg", "jpeg", "webp", "gif"]);
    expect(ASSETS.coverMaxBytes).toBe(5242880);
    expect(consts.regex.sessionName).toBe(
      String.raw`^(?:([a-z0-9]+(?:-[a-z0-9]+)*)-)?([0-9]{4}-[0-9]{2}-[0-9]{2})\.md$`,
    );
    expect(consts.regex.dueLine).toBe(
      String.raw`(?m)^\*\*Due:\*\*[ \t]*([0-9]{4}-[0-9]{2}-[0-9]{2})(?:T([0-9]{2}:[0-9]{2})(?::([0-9]{2}))?(Z|[+-][0-9]{2}:[0-9]{2})?)?`,
    );
    // A card's Tags: line splits on a comma or an Azure DevOps semicolon (the agent reads it).
    expect(consts.regex.tagSeparator).toBe("[,;]");
    // The shapes of an Azure DevOps git remote and of its address (the checkout resolver, both halves).
    expect(consts.regex.adoOriginHttps).toBe(
      String.raw`^https://(?:[^/@\s]+@)?dev\.azure\.com/([^/\s]+)/([^/\s]+)/_git/([^/\s?#]+?)(?:\.git)?/?$`,
    );
    expect(consts.regex.adoOriginVisualStudio).toBe(
      String.raw`^https://(?:[^/@\s]+@)?([^/.@\s]+)\.visualstudio\.com/(?:DefaultCollection/)?([^/\s]+)/_git/([^/\s?#]+?)(?:\.git)?/?$`,
    );
    expect(consts.regex.adoOriginSsh).toBe(
      String.raw`^(?:ssh://(?:[^/@\s]+@)?(?:ssh\.dev\.azure\.com|vs-ssh\.visualstudio\.com)(?::[0-9]+)?/|(?:ssh://)?[^/@\s]+@(?:ssh\.dev\.azure\.com|vs-ssh\.visualstudio\.com):)v3/([^/\s]+)/([^/\s]+)/([^/\s]+?)(?:\.git)?/?$`,
    );
    expect(consts.regex.adoOrgDev).toBe(
      String.raw`^https?://(?:[^/@\s]+@)?dev\.azure\.com/([^/\s]+)`,
    );
    expect(consts.regex.adoOrgVisualStudio).toBe(
      String.raw`^https?://(?:[^/@\s]+@)?([^/.@\s]+)\.visualstudio\.com(?:[/:]|$)`,
    );
    // A commit's Co-Authored-By trailer, the key in any case: group 1 the name.
    expect(consts.regex.coAuthorTrailer).toBe(
      String.raw`(?mi)^[ \t]*Co-Authored-By:[ \t]*([^<\r\n]*?)[ \t]*<[^>\r\n]*>`,
    );
    // Land's last line: what became of its issue step, closed or skipped with Land's reason.
    expect(consts.regex.landClose).toBe(
      String.raw`(?m)^\[RESULT\] close=(closed|skipped)(?: reason=([^\r\n]*))?\r?$`,
    );
    // A card's Assigned value that ends in a seat (Route -Seat): group 1 who, group 2 the seat.
    expect(consts.regex.assignedSeat).toBe(
      String.raw`^(.*?)[ \t]*\(seat[ \t]+([^()\r\n]+?)[ \t]*\)$`,
    );
    expect(
      new RegExp(consts.regex.assignedSeat).exec("opus (seat team-lead.alpha)")?.slice(1, 3),
    ).toEqual(["opus", "team-lead.alpha"]);
    // A release tag: [v]<major>.<minor>.<patch> alone (Releases, and the Backlog's group line).
    expect(consts.regex.releaseTag).toBe(
      String.raw`^v?(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$`,
    );
    expect(new RegExp(consts.regex.releaseTag).test("v1.10.0")).toBe(true);
    expect(new RegExp(consts.regex.releaseTag).test("1.10.0")).toBe(true);
    expect(new RegExp(consts.regex.releaseTag).test("v1.10.0-rc.1")).toBe(false);
    expect(new RegExp(consts.regex.releaseTag).test("1.10.0-rc.1")).toBe(false);
    expect(new RegExp(consts.regex.releaseTag).test("V1.10.0")).toBe(false);
    expect(REMINDERS.buckets).toEqual(["overdue", "today", "upcoming"]);
    expect(REMINDERS.snooze).toEqual(["1h", "tomorrow", "nextweek"]);
    // A Teams recipient's type: channel and chat post through their webhook, person never posts.
    expect(COMMUNICATION.webhookRecipientTypes).toEqual(["channel", "chat"]);
    expect(COMMUNICATION.deferredRecipientTypes).toEqual(["person"]);
    // The three halves a test run covers, in run order.
    expect(TESTS.halves).toEqual(["agent", "cli", "web"]);
    expect(TESTS.legacyHalf).toBe("cli");
    // Where a machine keeps its test history: the CLI writes it, the agent reads
    // it, the web only states it (it reads /api/test-history).
    expect(consts.tests.summaryFile).toBe("test-summary.{machine}.json");
    expect(consts.tests.resultsFile).toBe("test-results.{machine}.log");
    expect(consts.tests.historyBase).toEqual({ windows: "LOCALAPPDATA", linux: "XDG_STATE_HOME" });
    expect(consts.tests.historyFallback).toEqual({
      windows: "AppData/Local",
      macos: "Library/Application Support",
      linux: ".local/state",
    });
    expect(consts.tests.historyPath).toEqual({
      windows: "ToolKit/TestHistory",
      macos: "ToolKit/TestHistory",
      linux: "toolkit/test-history",
    });
    // The Docs tab's roots: the agent's path rule and this half's link
    // resolver must agree on what is a doc.
    expect(DOCS.readme).toBe("README.md");
    expect(DOCS.root).toBe("docs");
    expect(DOCS.segment).toBe(String.raw`^[A-Za-z0-9_][A-Za-z0-9._-]*$`);
    // The public landing page's deployed address -- a different thing with a
    // similar name: not a Docs-tab file. Home's foot reads this same address.
    expect(DOCS.landingUrl).toBe("https://johnfrog76.github.io/toolkit/");
    // A shipped Space's old slug -> its new one. Both loaders read it;
    // the web reads /api/env, where the old slug has already become the new.
    expect(consts.spaces.renamed).toEqual({ test: "azure-demo" });
    // The shipped Azure demo Space: the Prompt Poet deck is offered on it.
    expect(AZURE_DEMO_SPACE).toBe("azure-demo");
    // The package's own repository: the agent's fallback for a Space that is
    // this package itself when a copy has no git origin; the web reads the
    // answer (`space.isToolkit`), never the address.
    expect(consts.repository.url).toBe("https://github.com/johnfrog76/toolkit");
    // A Space says whether its repository is public: the words the agent
    // serves and the CLI prints, and the line a public write carries.
    expect(VISIBILITY.public).toBe("public");
    expect(VISIBILITY.private).toBe("private");
    expect(VISIBILITY.unknown).toBe("unknown");
    expect(VISIBILITY.publicLine).toBe("This repository is public");
    // The Studio's notes (S2b): the name the three halves agree a note may have,
    // and the thread line the CLI writes and the agent reads.
    expect(STUDIO.noteName).toBe(String.raw`^[A-Za-z0-9][A-Za-z0-9._-]*\.md$`);
    expect(STUDIO.threadLine).toBe("> GitHub:");
    expect(STUDIO.promoteLabel).toBe("design");
    // The Prompts card: the agent's read.
    expect(STUDIO.promptsRoute).toBe("/api/studio/prompts");
    // The Spaces card: every GitHub Space's ledger in one read.
    expect(STUDIO.ledgerRoute).toBe("/api/studio/ledger");
    expect(STUDIO.threadRegex).toBe(
      String.raw`(?m)^>\s*GitHub:\s*(https://github\.com/([^/\s]+)/([^/\s]+)/issues/([0-9]{1,9}))\s*$`,
    );
    expect(toRegExp(STUDIO.noteName).test("board-ideas.md")).toBe(true);
    expect(toRegExp(STUDIO.noteName).test("../hub.json")).toBe(false);
    const thread = toRegExp(STUDIO.threadRegex).exec(
      "# Note\n\n> GitHub: https://github.com/o/r/issues/7\n",
    );
    expect(thread?.[4]).toBe("7");
    // The design lifecycle's identity (L1): the key, the id's shape, the words.
    expect(DESIGN.idKey).toBe("id");
    expect(DESIGN.idRegex).toBe(
      "^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$",
    );
    expect(DESIGN.states).toEqual(["Design", "Spec", "Complete", "Archived"]);
    expect(DESIGN.outcomes).toEqual(["shipped", "dropped"]);
    expect(DESIGN.docsLine).toBe("> Docs:");
    expect(toRegExp(DESIGN.docsRegex).exec("# S\n\n> Docs: docs/hub/design.md\n")?.[1]).toBe(
      "docs/hub/design.md",
    );
    expect(toRegExp(DESIGN.idRegex).test("ee925272-9564-4816-8944-e6b39c86339c")).toBe(true);
    expect(toRegExp(DESIGN.idRegex).test("EE925272-9564-4816-8944-e6b39c86339c")).toBe(false);
    // The design a card names: the same four groups .NET and Python read, CRLF included.
    expect(DESIGN.cardLineRegex).toBe(
      "(?m)^>[ \\t]*(Design|Spec):[ \\t]*(?:\\[([^\\]\\r\\n]*)\\]\\(([^)\\r\\n]*)\\))?[ \\t]*([^\\r\\n]*?)[ \\t]*\\r?$",
    );
    expect(
      toRegExp(DESIGN.cardLineRegex)
        .exec(
          "# T\r\n> Design: [Board ideas](../../design/board-ideas.md) ee925272-9564-4816-8944-e6b39c86339c\r\n",
        )
        ?.slice(1),
    ).toEqual([
      "Design",
      "Board ideas",
      "../../design/board-ideas.md",
      "ee925272-9564-4816-8944-e6b39c86339c",
    ]);
    expect(
      toRegExp(DESIGN.cardLineRegex).exec("> Spec: [P.spec.md](../spec/P.spec.md) (D4)")?.[4],
    ).toBe("(D4)");
    // Solitaire Agile's Ritual Engine (docs/modules/solitaire-agile.md, "The routes"):
    // the route the page fetches, and every fixed word of the text the CLI and
    // the agent render. The web shows the agent's text verbatim and types none.
    // (`_` is the key's own explanation, prose; every other key is stated.)
    const { _: ritualsDoc, ...rituals } = RITUALS as typeof RITUALS & { _: string };
    expect(ritualsDoc).toMatch(/Ritual Engine/);
    expect(rituals).toEqual({
      route: "/api/ritual/standup",
      triageRoute: "/api/ritual/triage",
      milestonesRoute: "/api/ritual/milestones",
      releasesRoute: "/api/ritual/releases",
      orgRoute: "/api/ritual/org",
      orgPresetsRoute: "/api/ritual/org/presets",
      assignMe: "me",
      ceremoniesFile: "Config/ceremonies.json",
      vocabularyFile: "Config/standup-vocabulary.json",
      workerLabelPrefix: "Routed to",
      walkLabel: "verify-close",
      labelWidth: 9,
      attendRoute: "/api/ritual/standup/attend",
      remindRoute: "/api/ritual/standup/remind",
      remindSource: "standup",
      remindTitle: "Standup",
      remindDays: "Mon-Fri",
      weekdays: ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"],
      grains: ["detail", "work", "brief"],
      numberWords: [
        "zero",
        "one",
        "two",
        "three",
        "four",
        "five",
        "six",
        "seven",
        "eight",
        "nine",
        "ten",
        "eleven",
        "twelve",
      ],
      workHeadRegex: "^(?:[A-Za-z]+:\\s+)?(.+?)(?:\\s+--\\s+|:\\s+|$)",
      workThreadRegex:
        "(?m)^>\\s*GitHub:\\s*<?(?:https://github\\.com/[^/\\s>]+/[^/\\s>]+/issues/|#)([0-9]{1,9})(?![0-9])",
      workDesignRegex: "design/([A-Za-z0-9][A-Za-z0-9_-]*)\\.md",
      workSmallWordRegex: "^[a-z]{1,3}$",
      proseFoldNames: 4,
      dressGuards: [
        "empty",
        "ref-added",
        "ref-dropped",
        "number",
        "count-dropped",
        "kind",
        "name-dropped",
        "name",
      ],
      dressRefRegex:
        "#[0-9]+|(?<![\\w#])(?=[A-Z0-9]{0,3}[0-9])(?=[A-Z0-9]{0,3}[A-Z])[ACDEFGHJKMNPQRTUVWXY234679]{4}(?!\\w)",
      dressNumberRegex: "(?<![\\w#])[0-9]+(?!\\w)",
      dressNameRegex: "(?<![\\w'-])[A-Z][A-Za-z0-9'-]*",
      dressPronounRegex: "^I(?:'[a-z]+)?$",
      motions: ["closed", "started", "inProgress"],
      // A release title's state: the Backlog's group line says it.
      releaseStates: ["inProgress", "planned", "shipped"],
      releaseCarried: "Carried from {tag}",
      releaseCardShipped: "shipped",
      releaseWalkFailed:
        "The commits of {tags} could not be read, so a card that shipped there is not recognised; those releases are read by their tag names alone.",
      releaseHashesUnread:
        "The clone could not be asked about some cards' commits, so those cards are not recognised as shipped.",
      suggestShapes: ["start", "delegate", "route", "place"],
      suggestOwnerSeat: "fable",
      cornerShapes: ["oneLeft", "manyLeft", "reached", "nothingInReach"],
      // The standup room's sizes, the chair included, and what unset reads as.
      teamSizes: [3, 6, 9],
      teamSizeDefault: 9,
      // The standup's room: the nine windows in grid order (a cast id and its
      // plate), the chair's, the windows three labels keep, and the engineer's.
      room: {
        windows: [
          { id: "dev-hero", plate: "DEV-HERO" },
          { id: "ops-dev", plate: "OPS-DEV" },
          { id: "minimalist", plate: "MINIMALIST" },
          { id: "new-hire", plate: "NEW HIRE" },
          { id: "vibemancer", plate: "AI VIBEMANCER" },
          { id: "ultrawide", plate: "ULTRAWIDE OVERLORD" },
          { id: "qa", plate: "QA ALCHEMIST" },
          { id: "pm", plate: "PM (TREADMILL)" },
          { id: "designer", plate: "DESIGNER" },
        ],
        chair: "pm",
        kept: { fable: "dev-hero", opus: "vibemancer", sonnet: "minimalist" },
        engineer: "dev-hero",
      },
      suggestExclusions: ["notBillable", "waiting", "inFlight", "theirs", "dismissed"],
      text: {
        title: "Standup -- {date}",
        dateFormat: "dddd d MMMM yyyy",
        queueHeading: "Waiting on you",
        queueEmpty: "Nothing is waiting on you.",
        walk: "Walk",
        tracker: "Tracker",
        yesterday: "Yesterday",
        today: "Today",
        blockers: "Blockers",
        mug: "Status",
        yesterdayEmpty: "nothing closed",
        todayEmpty: "nothing in flight",
        blockersEmpty: "no blockers",
        blockerSuffix: " (verify-close)",
        noWorkers: "No worker labels in this Space.",
        adoTracker:
          "Azure DevOps is the human team's board, and its standup is the one the team holds; Team Agile reads a GitHub Space's issues and cards, or a local Space's cards.",
        trackerNotGitHub:
          "This Space's tracker is not GitHub -- {ritual} reads a GitHub Space's issues.",
        trackerNotAsked: "This Space is {status}, so its tracker is not asked.",
        trackerTier: "The tracker is not reachable from here (tier {tier}).",
        trackerNoRepo:
          "This GitHub Space names no repository -- give its address a repository, or add one to its projects.",
        trackerManyRepos: "Issue numbers are per-repository, and this board has {n}: {repos}.",
        trackerGhMissing: "gh is not installed, so the tracker was not asked.",
        trackerGhNoAnswer: "gh did not answer for {repo}: {error}",
        trackerGhSilent: "gh did not answer for {repo}",
        trackerRepoUnreadable:
          "gh cannot read {repo} -- it does not exist yet, or it is private to an account this gh login is not",
        trackerNotJson: "gh answered for {repo} with something that is not JSON",
        trackerReadFailed: "The tracker read failed: {error}",
        check: "Check",
        checkCardArchived: "{item} -- the card is archived, but the issue is still open.",
        checkIssueClosed: "{item} -- the issue is closed, but the card is not archived.",
        briefWalkOne: "walk",
        briefWalkMany: "walks",
        briefDecideOne: "decision",
        briefDecideMany: "decisions",
        briefLookOne: "look",
        briefLookMany: "looks",
        briefAllPc: "all on the PC",
        briefWhoPc: "the PC",
        briefWhoYou: "you",
        briefClosed: "{n} closed yesterday",
        briefClosedNone: "nothing yesterday",
        briefOpen: "{n} open",
        briefOpenNone: "nothing open",
        briefInFlight: "none in flight",
        briefBlocker: "{n} blocker",
        briefBlockers: "{n} blockers",
        briefWorkerNone: "nothing today",
        briefInFlightUnknown: "In flight is not yet known: every routed issue reads as open.",
        briefNext: "Next: the {kind} -- {n} on {who}.",
        briefNextNone: "Next: nothing is waiting on you.",
        suggestNext: "Next: {sentence} ({command})",
        suggestStart: "{ref} is {why} -- start it?",
        suggestDelegate: "{ref} is {size}-sized and well defined -- send it to the crew?",
        suggestRoute: "{ref} is {why}{nobody} -- route it?",
        suggestNobody: " and nobody has it",
        suggestPlace: "{ref} is {size}-sized but has no milestone -- place it?",
        suggestPlaceCard: "{ref} is {size}-sized but has no release -- place it?",
        suggestWhyLast: "the last open {noun} in milestone {milestone}",
        suggestWhyLastRelease: "the last open {noun} in release {milestone}",
        suggestWhyMilestone: "the oldest open {kind} in milestone {milestone}",
        suggestWhyRelease: "the oldest open {kind} in release {milestone}",
        suggestWhyOldest: "the oldest open {kind}",
        suggestNounCard: "card",
        suggestNounIssue: "issue",
        suggestCommandStart: "StartWork {arg}",
        suggestCommandLaunch: "StartWork {arg} -Launch",
        suggestCommandRoute: "Route {arg} -Assign <me|size>",
        suggestCommandPlace: "Route {arg} -Milestone <title>",
        suggestCommandPlaceCard: "Plan {arg} -Milestone <title>",
        cornerOneLeft: "one more {noun} {ref} to get milestone {milestone} - start it now",
        cornerOneLeftRelease: "one more {noun} {ref} to get release {milestone} - start it now",
        cornerManyLeft: "{n} more {noun} to get milestone {milestone} - start {ref} now",
        cornerManyLeftRelease: "{n} more {noun} to get release {milestone} - start {ref} now",
        cornerReached: "milestone {milestone} reached",
        cornerReachedRelease: "release {milestone} reached",
        cornerNothingInReach:
          "no milestone or release in reach - place an issue with Route or a card with Plan",
        cornerNounCards: "cards",
        cornerNounIssues: "issues",
        cornerNounItems: "items",
        cornerChevron: ">",
        cornerBrief: "Corner: {line}",
        cornerBriefCommand: "Corner: {line} {chevron} ({command})",
        workYesterday: "{name}, {n} closed",
        workToday: "{name}, {n}",
        workBlockers: "{name}, {n} to walk",
        workWalk: "{name}, {n} to walk",
        workGroup: "{name}, {n}",
        proseSentence: "{lead} {body}.",
        proseYesterday: "Yesterday I closed",
        proseYesterdayAlso: "I also closed",
        proseToday: "Today I'm on",
        proseTodayAlso: "I'm also on",
        proseBlockers: "Blocked on",
        proseBlockersAlso: "Also blocked on",
        proseBlockersNone: "No blockers.",
        proseYesterdayNone: "Yesterday I picked up where I left off.",
        proseYesterdayWorked: "Yesterday I worked on {refs}.",
        proseYesterdayWorkedMany: "Yesterday I worked on {n} items.",
        proseTodayNone: "Today I'll pick up the next item from the board.",
        turnOpen: "Good morning.",
        turnClose: "That's it for me.",
        chairYesterday: "Yesterday I walked {refs}.",
        chairYesterdayMany: "Yesterday I did {n} walks.",
        chairToday: "Today I'll {body}.",
        chairTodayNone: "Today I'll keep the board moving.",
        chairWalk: "walk {refs}",
        chairWalkMany: "do {n} walks",
        chairDecide: "decide {refs}",
        chairDecideMany: "make {n} decisions",
        chairLook: "look at {refs}",
        chairLookMany: "look at {n} items",
        chairClauseSeparator: ", ",
        chairClauseLast: ", and ",
        proseWalk: "Waiting on you to walk",
        proseWalkAlso: "Also to walk",
        proseDecide: "Waiting on you to decide",
        proseDecideAlso: "Also to decide",
        proseLook: "Waiting on you to look at",
        proseLookAlso: "Also to look at",
        proseOne: "{n} in {name}: {item}",
        proseTodayOne: "{name}: {item}",
        proseMany: "{n} in {name} ({refs})",
        proseBare: "{item}",
        proseItem: "{ref}, {clause}",
        proseRefSeparator: ", ",
        proseTodayFold: "{n} more: {names}",
        proseTodayFoldCount: "{n} more designs",
        proseNameSeparator: ", ",
        proseNameLast: " and ",
        itemMotion: "{ref} ({motion}) {title}",
        motionStarted: "started",
        commitOne: "{n} commit",
        commitMany: "{n} commits",
        countsTotal: "Since {date}: {counts}.",
        countsNone: "nothing moved",
        countsSeparator: ", ",
        countsClosed: "{n} closed",
        countsStarted: "{n} started",
        countsInProgress: "{n} in progress",
        countsUndated: "({n} undated)",
      },
    });
    // StartWork's hand-off block (D-AR5): the CLI types the four headings and the
    // copy box finds the block's title by the head line's shape.
    const { _: startWorkDoc, ...startWork } = STARTWORK as typeof STARTWORK & { _: string };
    expect(startWorkDoc).toMatch(/hand-off block/);
    expect(startWork).toEqual({
      launchEnvFlag: "startWorkLaunch",
      howWeWorkNote: "agentic/how-we-work.md",
      howWeWorkLine: "How we work here: {path}",
      text: {
        head: "# Start work: {kind} {id} -- {title}",
        howWeWork: "## How we work in {space} ({source})",
        work: "## The work: {kind} {id} ({source})",
        prompt: "## The prompt ({source})",
      },
    });
    // The gh read limits the CLI and the agent share; the web reads none, so the
    // contract's values are held here as the third half's statement of them.
    const { _: ghDoc, ...ghKeys } = (consts as unknown as { ghReads: Record<string, unknown> })
      .ghReads;
    expect(ghDoc).toMatch(/Standup and Triage/);
    expect(ghKeys).toEqual({
      openIssues: 500,
      allIssues: 500,
      labels: 500,
      repoMissing: ["could not resolve to a repository", "not found (http 404)", "http 404"],
    });
    // The backup endings of a card file: the CLI and the agent read them; the web reads none, so the
    // contract's value is held here as the third half's statement of it.
    const { _: cardFilesDoc, ...cardFilesKeys } = (
      consts as unknown as { cardFiles: Record<string, unknown> }
    ).cardFiles;
    expect(cardFilesDoc).toMatch(/never a card/);
    expect(cardFilesKeys).toEqual({
      backupSuffixes: ["~", ".orig", ".bak", ".rej", ".swp", ".tmp"],
      primaryKind: ".prompt.md",
      kinds: [".prompt.md", ".md"],
      notSuffixes: [".notes.md"],
    });
    // The bridge's refusal contract: the error id the CLI raises a stated refusal with, and bridge.ps1's exit code for it.
    const { _: bridgeDoc, ...bridgeKeys } = BRIDGE as typeof BRIDGE & { _: string };
    expect(bridgeDoc).toMatch(/pre-flight/);
    expect(bridgeKeys).toEqual({ refusalErrorId: "P20StatedRefusal", refusalExitCode: 3 });
    // Claude Code usage: /env's flag (the CLI inventory row's key) and the burn route.
    const { _: usageDoc, ...usageKeys } = USAGE as typeof USAGE & { _: string };
    expect(usageDoc).toMatch(/Burn -AsJson/);
    expect(usageKeys).toEqual({
      envFlag: "claudeUsage",
      burnRoute: "/api/usage/burn",
      readingsFolder: "readings",
      unpricedPhrase: "not counting",
    });

    // The Azure DevOps sign-in: the one command all three halves name, and /env's field for the strip.
    const { _: signInDoc, ...signInKeys } = SIGN_IN as typeof SIGN_IN & { _: string };
    expect(signInDoc).toMatch(/Said and checked, never run/);
    expect(signInKeys).toEqual({
      azCommand: "az login --allow-no-subscriptions",
      envField: "azSignIn",
      // A refused sign-in: the CLI's Env row and the agent's /env read one rule.
      refusalCodeRegex: String.raw`\b(TF400813|AADSTS[0-9]+)\b`,
      refusalStatusRegex:
        String.raw`(?:\bHTTP(?:/[0-9.]+)?:? |\bHTTP Error |\b[Ss]tatus(?: [Cc]ode)?:? '?|\()401\b` +
        String.raw`|\b401 (?:[Ss]tatus|Unauthorized|\(Unauthorized\)|Client Error)` +
        String.raw`|\b[Ss]tatus code '?Unauthorized\b`,
      refusalStatusLabel: "HTTP 401",
      // The one sign-in page rule, the probe's and the REST path's; the CLI and the agent read it ignoring case.
      refusalPageRegex: String.raw`<title>\s*sign in|<!doctype\s+html|^\s*<html`,
      refusalPageLabel: "the sign-in page",
      refusalDoc: 'docs/modules/ado.md, "Signing in with a personal Microsoft account"',
      refusalNextStep:
        "sign in again ({azCommand}), check spaces.{slug}.tenant, or az devops login with a personal access token -- {doc}",
      refusalDetail: "refused the sign-in ({org}, {code}) -- {nextStep}",
      // The tracker row when the org answered and when it did not: the tracker card reads its line from them.
      connectedDetail: "connected ({org})",
      unreachableDetail: "unreachable ({org})",
      // The Tier line and a refused sign-in's reason: /env serves the tierLabel built from them.
      refusalTierWhy: "{space} is active but Azure DevOps refused the sign-in ({code})",
      tierTwoLabel: "Working from your cards (Tier 2) -- {why}",
    });
    // The next step names the sign-in command through {azCommand}: the command is
    // typed once, in signIn.azCommand, and never retyped in a sentence.
    expect(SIGN_IN.refusalNextStep).toContain("{azCommand}");
    expect(SIGN_IN.refusalNextStep).not.toContain("az login");

    // The org chart's hub file (docs/hub/org.md): the name all three halves type from here.
    const { _: orgDoc, ...orgKeys } = ORG as typeof ORG & { _: string };
    expect(orgDoc).toMatch(/docs\/hub\/org\.md/);
    expect(orgKeys).toEqual({
      file: "org.json",
      rolesFolder: "org",
      presetsFolder: "samples/org-presets",
      steps: {
        owner: "You",
        vpEngineering: "opus",
        vpProduct: "fable",
        families: ["opus", "fable", "sonnet"],
        recommended: ["opus", "fable"],
      },
      roles: {
        vpEngineering: "vp-of-engineering.prompt.md",
        vpProduct: "vp-of-product.prompt.md",
        teamLead: "team-lead.prompt.md",
      },
      roleDefaults: {
        "team-lead.prompt.md": "opus",
        "intern.prompt.md": "haiku",
        "butler.prompt.md": "haiku",
      },
      changedSince: "changed since you read it",
      // The ids a seat may carry as its portrait; no key is the default.
      portraits: [
        "minimalist",
        "pm",
        "dev-hero",
        "designer",
        "ultrawide",
        "ops-dev",
        "new-hire",
        "vibemancer",
        "qa",
      ],
      // The candidate characters, offered after every person while listed (may be emptied).
      portraitCandidates: ["robot", "alien", "kubernetes-wizard"],
      // The executive seats, by the rule's entry, and the face each draws with no portrait.
      executivePortraits: { root: "owner", vpEngineering: "ultrawide", vpProduct: "designer" },
      // The one rule naming the seats that take a portrait: every seat today.
      portraitSeats: ["all"],
    });

    // The model map a card's Agent id is looked up in (docs/hub/cards.md).
    const { _: modelsDoc, ...modelsKeys } = MODELS as typeof MODELS & { _: string };
    expect(modelsDoc).toMatch(/Config\/models\.json/);
    expect(modelsKeys).toEqual({
      file: "Config/models.json",
      // The order a card's agent is worked out in: the first source that answers wins.
      agentSources: ["line", "assigned", "trailer", "none"],
      // The ids no model produced: not a model, known or unknown.
      notModels: ["<synthetic>"],
    });

    // The statuses a reply may set, per tracker.
    expect(REPLY_STATUSES_BY_TRACKER.ado).toEqual([
      "fixed",
      "active",
      "pending",
      "byDesign",
      "wontFix",
      "closed",
    ]);
    expect(REPLY_STATUSES_BY_TRACKER.github).toEqual(["fixed", "closed", "active"]);
    // The pull request role words: the agent writes them, My Pull Requests compares against them.
    expect(PR_ROLES).toEqual({ author: "Author", reviewer: "Reviewer" });
    // Daily's window: the sentences a window is refused with, in all three halves.
    const { _: billingDoc, ...billingKeys } = BILLING as typeof BILLING & { _: string };
    expect(billingDoc).toMatch(/Resolve-BillingWindow/);
    expect(billingKeys).toEqual({
      text: {
        halfWindow:
          "-Since and -Until go together: pass both (YYYY-MM-DD), or neither for this week.",
        notADay: "{name} '{value}' is not a day: yyyy-MM-dd.",
        backwards: "-Since {since} is after -Until {until}.",
      },
    });
  });

  // Every key of the contract is stated by this half, so a key added to
  // consts.json fails here until the web says what it resolved for it -- the
  // same rule Tests/Test-Consts.ps1 and Tests/test_consts.py hold.
  it("states every key the contract has", () => {
    expect(Object.keys(consts).sort()).toEqual(
      [
        "_README",
        "agent",
        "assets",
        "billing",
        "bridge",
        "cardFiles",
        "communication",
        "design",
        "docs",
        "env",
        "features",
        "folders",
        "ghReads",
        "models",
        "org",
        "prRoles",
        "regex",
        "reminders",
        "replyStatuses",
        "repository",
        "reviews",
        "rituals",
        "spaces",
        "signIn",
        "stamps",
        "startWork",
        "status",
        "studio",
        "tests",
        "tokens",
        "usage",
        "version",
        "visibility",
      ].sort(),
    );
  });

  // The product's version, typed once in consts.json. web/package.json carries
  // its own literal and the module manifest carries another, so each is held to
  // the contract by name: a partial bump fails here naming the file left behind.
  describe("shared patterns read ASCII digits", () => {
    const found: [string, string][] = [];
    const walk = (node: unknown, trail: string[]): void => {
      if (typeof node === "string") {
        if (
          trail.length > 0 &&
          (trail[0] === "regex" || trail[trail.length - 1].endsWith("Regex"))
        ) {
          found.push([trail.join("."), node]);
        }
      } else if (Array.isArray(node)) {
        node.forEach((item) => walk(item, trail));
      } else if (node && typeof node === "object") {
        for (const [k, v] of Object.entries(node)) {
          if (k !== "_") walk(v, [...trail, k]);
        }
      }
    };
    walk(consts, []);

    it("found the shared patterns", () => {
      expect(found.length).toBeGreaterThanOrEqual(20);
    });

    it.each(found)("%s writes [0-9], never \\d or \\D", (_key, pattern) => {
      expect(pattern).not.toMatch(/\\[dD]/);
    });
  });

  // MUST match Tests/Test-Consts.ps1's and Tests/test_consts.py's.
  describe("one version", () => {
    const EXPECTED_VERSION = "1.11.0";
    const pkgRoot = path.resolve(__dirname, "../../..");

    it("is stated by the contract", () => {
      expect(consts.version).toBe(EXPECTED_VERSION);
      expect(consts.version).toMatch(/^\d+\.\d+\.\d+$/);
    });

    it("web/package.json carries the same version", () => {
      const pkg = JSON.parse(fs.readFileSync(path.join(pkgRoot, "web/package.json"), "utf8"));
      expect(`web/package.json says ${pkg.version}`).toBe(
        `web/package.json says ${consts.version}`,
      );
    });

    it("Prompt20Toolkit/Prompt20Toolkit.psd1 carries the same version", () => {
      const manifest = fs.readFileSync(
        path.join(pkgRoot, "Prompt20Toolkit/Prompt20Toolkit.psd1"),
        "utf8",
      );
      const found = /^\s*ModuleVersion\s*=\s*'([^']*)'/m.exec(manifest)?.[1];
      expect(`Prompt20Toolkit/Prompt20Toolkit.psd1 says ${found}`).toBe(
        `Prompt20Toolkit/Prompt20Toolkit.psd1 says ${consts.version}`,
      );
    });
  });
});

describe("a release's state words", () => {
  // The shell types the state names as its words' keys; the contract names them.
  it("name exactly the states consts.json rituals.releaseStates names", () => {
    expect(Object.keys(RELEASE_STATE_WORDS).sort()).toEqual([...RITUALS.releaseStates].sort());
    for (const state of RITUALS.releaseStates) expect(isReleaseState(state)).toBe(true);
    expect(isReleaseState("closed")).toBe(false);
  });
});

describe("toRegExp", () => {
  it("lifts a leading (?m) out of the pattern and into a real flag", () => {
    const re = toRegExp("(?m)^PR URL:");
    expect(re.flags).toContain("m");
    expect(re.source).toBe("^PR URL:");
    expect(re.test("# Title\nPR URL: https://x")).toBe(true);
  });

  it("leaves a pattern with no inline flag alone", () => {
    const re = toRegExp("^abc");
    expect(re.flags).toBe("");
    expect(re.source).toBe("^abc");
  });

  it("merges the lifted flag with the caller's", () => {
    expect(toRegExp("(?m)x", "g").flags.split("").sort().join("")).toBe("gm");
  });

  it("throws on an inline flag JavaScript has no equivalent for", () => {
    // A pattern that cannot be expressed in all three engines has stopped being
    // portable, and saying so at build time is the point of keeping it here.
    expect(() => toRegExp("(?x) a b c")).toThrow(/not portable to JavaScript/);
  });

  it("compiles the contract's own patterns and they match real card text", () => {
    expect(RE.prUrlLine.test("# Card\nPR URL: https://dev.azure.com/x")).toBe(true);
    expect(RE.prUrlLine.test("# Card\nPR URL: not-a-url")).toBe(false);
    expect(RE.commitBullet.test("Commits:\n- 80e2168 add grid")).toBe(true);
    expect(RE.commitBullet.test("Commits:\n- (pending)")).toBe(false);
    // The hash is group 1: the standup's commit count reads the lane rule's own bullet.
    const bullet = new RegExp(RE.commitBullet.source, RE.commitBullet.flags.replace("g", ""));
    expect(bullet.exec("Commits:\n- `80e2168` add grid")?.[1]).toBe("80e2168");
    // The trailer pattern lifts (?mi) into real flags, and reads the key in any case.
    expect(RE.coAuthorTrailer.flags).toContain("i");
    expect(RE.coAuthorTrailer.flags).toContain("m");
    const trailers = new RegExp(RE.coAuthorTrailer.source, RE.coAuthorTrailer.flags + "g");
    const names = [
      ..."Fix\n\nCo-Authored-By: Claude Opus 5.5 <a@b>\r\nco-authored-by:  A Person  <p@q>\nCo-Authored-By: no email".matchAll(
        trailers,
      ),
    ].map((m) => m[1].trim());
    expect(names).toEqual(["Claude Opus 5.5", "A Person"]);
    // Land's last line, on either line ending: closed, or skipped with its reason.
    expect(RE.landClose.exec("[+] Landed x.\n[RESULT] close=closed\n")?.slice(1, 3)).toEqual([
      "closed",
      undefined,
    ]);
    expect(
      RE.landClose
        .exec("[+] Landed x.\r\n[RESULT] close=skipped reason=issue #8 is already closed\r\n")
        ?.slice(1, 3),
    ).toEqual(["skipped", "issue #8 is already closed"]);
    expect(RE.landClose.test("[RESULT] workItemType=Issue targetState=closed")).toBe(false);
  });

  // The shape of a card's id crosses all three halves: a work item number, or the
  // four-character id of a card with no work item. JS has to compile the same
  // string .NET and Python do -- the two lookaheads are the subset they share.
  it("compiles the card-id shape, and agrees with the shared table", () => {
    const table = JSON.parse(
      fs.readFileSync(
        path.resolve(__dirname, "../../../Tests/fixtures/parsers/card-ids.json"),
        "utf8",
      ),
    ) as { arguments: [string, boolean][] };
    for (const [argument, isId] of table.arguments) {
      // The table's arguments are what a person TYPES; the CLI trims and
      // uppercases before it asks, and so does this.
      expect([argument, RE.cardId.test(argument.trim().toUpperCase())]).toEqual([argument, isId]);
    }
    expect(RE.cardId.test("k7m2")).toBe(false); // the shape itself is case-sensitive
    expect(RE.prReviewHeading.test("## PR Review Comments -- Round 2 (PR 35)")).toBe(true);
  });
});

describe("no half retypes a contract literal", () => {
  // Only the DISTINCTIVE literals are grep-able. "Active", "current" and
  // "archive" are ordinary English that this half uses for labels, filters and
  // org status, so a text search for them would be noise rather than a guard --
  // those are held by the parity test instead, which asserts all three halves
  // resolve the same value.
  const GUARDED: Array<[string, string]> = [
    ["stamps.closed", STAMPS.closed],
    ["stamps.created", consts.stamps.created],
    ["stamps.billable", STAMPS.billable],
    ["stamps.assigned", STAMPS.assigned],
    ["stamps.from", STAMPS.from],
    ["stamps.release", STAMPS.release],
    ["stamps.milestone", STAMPS.milestone],
    ["stamps.agent", STAMPS.agent],
    ["stamps.started", STAMPS.started],
    ["stamps.review", STAMPS.review],
    ["stamps.cover", STAMPS.cover],
    ["stamps.before", STAMPS.before],
    ["stamps.outcome", STAMPS.outcome],
    ["tokens.prUrl", TOKENS.prUrl],
    ["tokens.prReviewHeading", TOKENS.prReviewHeading],
    ["tokens.posted", TOKENS.posted],
    ["tokens.publishedLabel", TOKENS.publishedLabel],
    ["tokens.previousRound", TOKENS.previousRound],
    // The agent serves a card's design line parsed; the page never reads the line itself.
    ["tokens.design", TOKENS.design],
    ["regex.commitBullet", consts.regex.commitBullet],
    // The agent serves a release title's state; the page never reads a tag itself.
    ["regex.releaseTag", consts.regex.releaseTag],
    ["env.agentPort", consts.env.agentPort],
    ["env.testRunMarker", consts.env.testRunMarker],
    ["env.standupAsOf", consts.env.standupAsOf],
    ["env.activeSpace", consts.env.activeSpace],
    ["env.features", consts.env.features],
    // Solitaire Agile: the route, and the distinctive words of the rendering --
    // the page shows the agent's text and must never assemble its own.
    ["rituals.route", RITUALS.route],
    ["studio.promptsRoute", STUDIO.promptsRoute],
    ["studio.ledgerRoute", STUDIO.ledgerRoute],
    // The burn tile's read: the System page asks the route by the contract's name.
    // The sign-in command: the strip shows what /env serves, and nothing types it.
    ["signIn.azCommand", SIGN_IN.azCommand],
    ["usage.burnRoute", USAGE.burnRoute],
    ["usage.unpricedPhrase", USAGE.unpricedPhrase],
    ["visibility.publicLine", VISIBILITY.publicLine],
    ["rituals.text.title", RITUALS.text.title],
    ["rituals.text.queueHeading", RITUALS.text.queueHeading],
    ["rituals.text.queueEmpty", RITUALS.text.queueEmpty],
    ["rituals.text.todayEmpty", RITUALS.text.todayEmpty],
    ["rituals.text.noWorkers", RITUALS.text.noWorkers],
    // The release read's two sentences: the agent sends the reason, and the page never says it.
    [
      "rituals.releaseWalkFailed",
      "could not be read, so a card that shipped there is not recognised",
    ],
    ["rituals.releaseHashesUnread", "could not be asked about some cards' commits"],
    // The hand-off block: the CLI builds it; the copy box shows it verbatim.
    ["startWork.text.head", STARTWORK.text.head],
    ["startWork.text.howWeWork", STARTWORK.text.howWeWork],
    // stamps.due is not guarded on this side: the web never parses a due line
    // (GET /api/reminders serves it parsed), and "**Due:**" is ordinary sample
    // markdown in the reading-room tests.
  ];

  // The allowlist, and why each entry is on it:
  //   consts.ts        -- the reader. It names the keys, not the values.
  //   consts.test.ts   -- this file, which asserts the values.
  //   toolkit-figures  -- Introducing ToolKit's slide art. It DRAWS a card open in
  //                       an editor, footer and all, as a picture a person reads;
  //                       it parses nothing. Templates keep their literal text
  //                       for the same reason (AGENTS.md, "One place for magic
  //                       strings").
  // A comment explaining a literal is fine; a comparison against one is not, so
  // the scan skips `//` and `/* */` lines rather than whole files.
  const ALLOWED = new Set([
    "shell/consts.ts",
    "shell/consts.test.ts",
    "modules/deck/decks/toolkit-figures.tsx",
    // Studio-made art that pictures a card, as toolkit-figures.tsx is: its card is
    // drawn with a "PR URL:" line. A played copy is never edited.
    "modules/deck/decks/the-prompt-poet-works-the-board.tsx",
  ]);

  function walk(dir: string, out: string[] = []): string[] {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      const full = path.join(dir, entry.name);
      if (entry.isDirectory()) walk(full, out);
      else if (/\.tsx?$/.test(entry.name)) out.push(full);
    }
    return out;
  }

  // The /env field for StartWork's launch (startWork.launchEnvFlag): the page reads it
  // as env[STARTWORK.launchEnvFlag]. An interface cannot take a computed name, so the
  // EnvStatus field in shell/api.ts spells it -- that one line, and no other.
  it("startWork.launchEnvFlag is read, not retyped -- but for EnvStatus's one field", () => {
    const value = STARTWORK.launchEnvFlag;
    expect(value).toBe("startWorkLaunch");
    const found: string[] = [];
    for (const file of walk(SRC_DIR)) {
      const rel = path.relative(SRC_DIR, file).split(path.sep).join("/");
      if (ALLOWED.has(rel)) continue;
      fs.readFileSync(file, "utf8")
        .split("\n")
        .forEach((line) => {
          const code = line.trim();
          if (code.startsWith("//") || code.startsWith("*") || code.startsWith("/*")) return;
          if (line.includes(value)) found.push(`${rel}:${code}`);
        });
    }
    expect(found).toEqual([`shell/api.ts:${value}?: boolean;`]);
  });

  // The /env field for Claude Code usage (usage.envFlag), the same shape: read as
  // env[USAGE.envFlag], spelled once, as EnvStatus's field.
  it("usage.envFlag is read, not retyped -- but for EnvStatus's one field", () => {
    const value = USAGE.envFlag;
    expect(value).toBe("claudeUsage");
    const found: string[] = [];
    for (const file of walk(SRC_DIR)) {
      const rel = path.relative(SRC_DIR, file).split(path.sep).join("/");
      if (ALLOWED.has(rel)) continue;
      fs.readFileSync(file, "utf8")
        .split("\n")
        .forEach((line) => {
          const code = line.trim();
          if (code.startsWith("//") || code.startsWith("*") || code.startsWith("/*")) return;
          if (line.includes(value)) found.push(`${rel}:${code}`);
        });
    }
    expect(found).toEqual([`shell/api.ts:${value}?: boolean;`]);
  });

  // The tracker row's sentences (signIn.connectedDetail, .unreachableDetail): the tracker
  // card reads its line through them. The suites state rows in those words as data,
  // so only the app's own source is scanned.
  it.each([
    ["signIn.connectedDetail", SIGN_IN.connectedDetail],
    ["signIn.unreachableDetail", SIGN_IN.unreachableDetail],
  ])("%s is read, not retyped, by the app's own source", (key, template) => {
    const words = template.split("{org}")[0];
    expect(words).toMatch(/^(connected|unreachable) \($/);
    const offenders: string[] = [];
    for (const file of walk(SRC_DIR)) {
      const rel = path.relative(SRC_DIR, file).split(path.sep).join("/");
      if (ALLOWED.has(rel) || /\.test\.tsx?$/.test(rel)) continue;
      fs.readFileSync(file, "utf8")
        .split("\n")
        .forEach((line, i) => {
          const code = line.trim();
          if (code.startsWith("//") || code.startsWith("*") || code.startsWith("/*")) return;
          if (line.includes(words) || line.includes("(connected|unreachable)"))
            offenders.push(`${rel}:${i + 1}`);
        });
    }
    expect(offenders).toEqual([]);
    expect(key).toBeTruthy();
  });

  it.each(GUARDED)("%s is read, not retyped", (key, value) => {
    const offenders: string[] = [];
    for (const file of walk(SRC_DIR)) {
      const rel = path.relative(SRC_DIR, file).split(path.sep).join("/");
      if (ALLOWED.has(rel)) continue;
      const lines = fs.readFileSync(file, "utf8").split("\n");
      lines.forEach((line, i) => {
        const code = line.trim();
        if (code.startsWith("//") || code.startsWith("*") || code.startsWith("/*")) return;
        if (line.includes(value)) offenders.push(`${rel}:${i + 1}`);
      });
    }
    expect(offenders).toEqual([]);
    expect(key).toBeTruthy();
  });
});
