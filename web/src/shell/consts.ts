/**
 * The web half's reader for `consts.json` -- the package's contract file.
 *
 * `consts.json` lives at the PACKAGE root, one level above `web/`, and holds the
 * literals that cross a half boundary: the strings and patterns the CLI, the
 * agent and this app must agree on to the character. It is imported at BUILD
 * time (Vite inlines JSON), so there is no fetch, no runtime dependency on the
 * agent, and a typo is a type error rather than a blank card.
 *
 * It sits outside `web/`, so the import goes through the `@consts` alias --
 * declared in `vite.config.ts`, `tsconfig.json` (`paths`) and `jest.config.mjs`
 * (`moduleNameMapper`), all three -- rather than a `../../..` climb.
 *
 * WHAT DOES NOT BELONG HERE: a label, a tooltip, a route, anything only this
 * half ever types. Those stay in the module that owns them (AGENTS.md, "One
 * place for magic strings"). This file is for the handful of values that stop
 * being true the moment PowerShell or Python changes its copy.
 */

import consts from "@consts";

/** The running version: what the package says it is (`consts.json`'s `version`). */
export const VERSION = consts.version as string;

/** The shipped Azure demo Space's slug (`consts.json` `spaces.azureDemo`): where the Prompt Poet deck is offered. */
export const AZURE_DEMO_SPACE = (consts.spaces as { azureDemo: string }).azureDemo;

/**
 * The derived state of a card. There is no status field -- these strings are it.
 * `backlog` and `done` are FOLDER states: a card in `backlog/` is planned, not in
 * play; one in `archive/` is done (docs/hub/cards.md, "State is derived, never stored").
 */
/** Where the agent's routes are mounted, and what its responses carry. */
export const AGENT = consts.agent as { apiPrefix: string; responseHeaders: Record<string, string> };

export const STATUS = consts.status as {
  backlog: string;
  active: string;
  inProgress: string;
  codeReview: string;
  done: string;
};

/** Stamps the CLI writes into a card and this app reads back out of one. */
export const STAMPS = consts.stamps as {
  closed: string;
  created: string;
  billable: string;
  /** Who takes a card with no issue behind it: `**Assigned:** me`, or a size (D-AR10). */
  assigned: string;
  /** The meeting record an agenda line came from: `**From:** <series>-YYYY-MM-DD` (NewPrompt -From). */
  from: string;
  /** A card's two planning lines, each its own: `**Release:**` (Plan -Milestone) and `**Sprint:**` (Plan -Sprint).
   *  `milestone` is the release line's older name, read forever; the agent reads the card, so this half reads neither. */
  release: string;
  milestone: string;
  /** An order file's line naming a GitHub milestone the release wraps; the agent reads it, so this half does not. */
  githubMilestone: string;
  /** A release plan file's line marking it a maintenance plan (`**Maintenance:** yes`); the agent and the CLI read it, so this half does not. */
  maintenance: string;
  sprint: string;
  /** Who did the work on a card an agent worked: `**Agent:** <model id>`, beside the Assigned line. */
  agent: string;
  /** A person's In Progress and Code Review -- for a card with nothing checked in, or no pull request. */
  started: string;
  review: string;
  /** The line a send writes under `## Sent`: "Sent to <recipient>: <date>". */
  sent: string;
  /** A reminder's footer lines (Organize): when it is due, and where it came from. */
  due: string;
  source: string;
  ref: string;
  /** A card's picture and the other half of a before/after proof (docs/hub/cards.md, "A card's pictures"). */
  cover: string;
  before: string;
  /** What became of a note archived without a spec: `**Outcome:** shipped|dropped` (design lifecycle 4.3). */
  outcome: string;
};

/**
 * The Organize add-on's reminders: the three derived buckets, in display order,
 * and the snooze words -Snooze takes. The agent works the bucket out; this half
 * filters and labels by it.
 */
export const REMINDERS = consts.reminders as {
  buckets: Array<"overdue" | "today" | "upcoming">;
  snooze: Array<"1h" | "tomorrow" | "nextweek">;
};

/**
 * The words a Teams recipient's type may be: channel and chat post through
 * their webhook alike; person is accepted and never posts. The web shows the
 * type /env carries and branches on none of them, so this is the contract
 * stated, not a rule this half applies.
 */
export const COMMUNICATION = consts.communication as {
  webhookRecipientTypes: string[];
  deferredRecipientTypes: string[];
};

/**
 * The three halves a test run covers, in the order `{cliPrefix}Test` runs
 * them, and what a summary entry with no `half` is read as. The Health card
 * draws a machine's halves in this order.
 */
export const TESTS = consts.tests as {
  halves: Array<"agent" | "cli" | "web">;
  legacyHalf: "cli";
};

/** Card lines whose exact text is a state gate or a section anchor. */
export const TOKENS = consts.tokens as {
  prUrl: string;
  prReviewHeading: string;
  previousRound: string;
  /** The line a card carries naming its design, and the corpus's hand-written form. */
  design: string;
  spec: string;
  /** The card's `Tags:` line, which Tag writes. */
  tags: string;
  /** The words in the bullet Land writes between the pull request's number and the base branch. */
  squashPhrase: string;
  /** The line under a review thread's `Reply:` that ReplyPR fills with the day it posted the reply. */
  posted: string;
  /** The line in a review comment's block carrying the date it was published. */
  publishedLabel: string;
};

/** The folders a card lives in -- in play, done, planned -- the Space's folder for its pictures, and its folder of release orders
 *  (`releases`, and its older name `milestones`, read forever). */
export const FOLDERS = consts.folders as {
  current: string;
  archive: string;
  backlog: string;
  assets: string;
  releases: string;
  milestones: string;
};

/**
 * A card's pictures (docs/hub/cards.md, "A card's pictures"): the image types the
 * CLI's Cover accepts and the agent serves, and the largest it copies. The web
 * reads a cover as the URL the agent serves; it attaches none in this cut.
 */
export const ASSETS = consts.assets as { coverExtensions: string[]; coverMaxBytes: number };

/**
 * Which feature flags are the ORG's rather than the engineer's. `/env` serves the
 * merged view already; this is for anything that has to tell the two scopes apart
 * on the client, so the list is the same one the CLI and the agent read.
 */
export const FEATURES = consts.features as { spaceScoped: string[] };

/**
 * The Docs tab's two roots (D-S12): the README at the repo root and the
 * folder whose markdown sits under it. The agent's /api/docs routes refuse any
 * other path; the reading room's link resolver opens exactly these in the room
 * and sends every other relative link to github.com -- the same rule.
 */
export const DOCS = consts.docs as {
  readme: string;
  root: string;
  segment: string;
  /** The public landing page's deployed address (GitHub Pages) -- a different
   *  thing with a similar name: not a Docs-tab file, the page Home's foot links. */
  landingUrl: string;
};

/**
 * Whether a GitHub Space's repository is public: the three words the
 * agent serves a Space's visibility as (GET /api/visibility), and the one line
 * a write to a public repository carries. The CLI prints the same words.
 */
export const VISIBILITY = consts.visibility as {
  public: string;
  private: string;
  unknown: string;
  publicLine: string;
};

/**
 * The Studio's design notes (S2b): what a note's file name may be -- the agent's
 * /api/studio/design/{name} refuses any other, and the reading room opens exactly
 * these -- the `> GitHub:` line that names a note's thread, which the CLI
 * writes on Promote and the agent reads back, and the label Promote applies.
 * The Prompts card: the agent's read it asks; the Spaces card's one read of
 * every GitHub Space's ledger.
 */
export const STUDIO = consts.studio as {
  noteName: string;
  threadLine: string;
  threadRegex: string;
  promoteLabel: string;
  promptsRoute: string;
  ledgerRoute: string;
};

/**
 * The design lifecycle's identity (docs/hub/design.md, "The file"):
 * the frontmatter key a design's id lives under, the id's shape (a UUID v4,
 * lowercase, hyphenated -- compile it with `toRegExp`), the four state names in
 * road order (the Design tab's groups, L2), the two outcomes, and the `> Docs:`
 * line a Complete spec carries (its regex: group 1 the path).
 */
export const DESIGN = consts.design as {
  idKey: string;
  idRegex: string;
  states: string[];
  outcomes: string[];
  docsLine: string;
  docsRegex: string;
  /** A card's `> Design:` / `> Spec:` line: group 1 the
   *  word, 2 the link's text, 3 its target, 4 the id or a person's words. The
   *  agent serves it parsed as the card's `design`; this half states it. */
  cardLineRegex: string;
};

/**
 * Solitaire Agile's Ritual Engine (docs/modules/solitaire-agile.md, "The routes"):
 * the standup route the agent serves, and every fixed word of the rendering.
 * The CLI's Standup and the agent's route both render the text; this half
 * shows the agent's `text` verbatim and types none of these words itself.
 */
export const RITUALS = consts.rituals as {
  route: string;
  /** Triage's read: the open issues by milestone. */
  triageRoute: string;
  /** The Releases tab's read: the tracker's milestones with its own counts. */
  milestonesRoute: string;
  /** The Releases read: which release each card shipped in, from the CLI's `Releases -AsJson`. */
  releasesRoute: string;
  /** The org chart's read: the tree in use, with each position's prompt title and reading-room ref. */
  orgRoute: string;
  /** The org presets' read: the starting orgs the toolkit ships, each with its chart. */
  orgPresetsRoute: string;
  /** "me": the one answer to who takes an item that is not a size (D-AR10) --
   *  what the Triage page sends as `Route -Assign`, and an item's `who` when it is yours. */
  assignMe: string;
  ceremoniesFile: string;
  vocabularyFile: string;
  workerLabelPrefix: string;
  walkLabel: string;
  labelWidth: number;
  /** The reminder to attend: POST it when the standup is shown. */
  attendRoute: string;
  /** GET: the standup reminder as it stands, for the settings row. */
  remindRoute: string;
  remindSource: string;
  remindTitle: string;
  /** The cadence `Standup -Remind` writes when no days are given. */
  remindDays: string;
  /** The day names a cadence is written in, Monday first. */
  weekdays: string[];
  /** The three registers of detail (D-TA20): detail, work, brief. */
  grains: string[];
  /** A count as the voice says it, by index (the work grain's phrases). */
  numberWords: string[];
  /** The work grain's grouping patterns, read by the CLI and the agent. */
  workHeadRegex: string;
  workThreadRegex: string;
  workDesignRegex: string;
  workSmallWordRegex: string;
  /** The also-ons fold (D-SA9): the most groups a folded sentence names. */
  proseFoldNames: number;
  /** The standup room's sizes, the chair included (spaces[].features.teamSize):
   *  the CLI and the agent read them; the web states them only, as the drawer's
   *  answers (Config/settings-workflows.json) must be these. */
  teamSizes: number[];
  teamSizeDefault: number;
  /** The standup's room (docs/modules/solitaire-agile.md, "The team size: who is
   *  in the room"): the nine windows in grid order, each a cast id and the plate
   *  its persona wears; the cast id whose window is the chair's; the window a
   *  worker label keeps; and the window the engineer takes when no member owns
   *  it. The CLI and the agent seat the room from it, and the stage draws it
   *  (modules/solitaireAgile/stage/seats.ts). */
  room: {
    windows: { id: string; plate: string }[];
    chair: string;
    kept: Record<string, string>;
    engineer: string;
  };
  /** The dress guard: its checks in order, and the patterns it reads a
   *  model's sentence with. The agent and the CLI run it; the web reads `spoken`. */
  dressGuards: string[];
  dressRefRegex: string;
  dressNumberRegex: string;
  dressNameRegex: string;
  dressPronounRegex: string;
  /** What moved: a slot item's motion -- closed, started, inProgress --
   *  and the card bullet whose hash it counts. The agent and the CLI read them. */
  motions: string[];
  /** A release title's state -- inProgress, planned, shipped: what GET /api/backlog's
   *  `releases` answers with, and the Releases tab's pill names. */
  releaseStates: string[];
  /** The mark on a card a release tag was cut without, `{tag}` the plan it came from:
   *  the Releases read's and the Backlog row's own words, which the agent sends. */
  releaseCarried: string;
  /** A card's state when a release tag holds every commit of it the clone has (the agent's alone). */
  releaseCardShipped: string;
  /** The sentence for release tags whose commit walk failed, `{tags}` joined with ", " (both halves read it). */
  releaseWalkFailed: string;
  /** The sentence for cards' hashes the clone could not be asked about (both halves read it). */
  releaseHashesUnread: string;
  /** The suggestion's shapes (start, delegate, route, place): what its action is --
   *  the Team Agile page opens the hand-off box for the first two and Triage for the rest. */
  suggestShapes: string[];
  /** The worker label that is the owner's own seat (D-AR10): a start, never the crew. */
  suggestOwnerSeat: string;
  /** The suggestion's exclusions, in the order an item meets them. */
  suggestExclusions: string[];
  /** The PM Corner's shapes (oneLeft, manyLeft, reached, nothingInReach): which line
   *  it reads -- the first two carry the chevron, reached throws the confetti. */
  cornerShapes: string[];
  text: {
    title: string;
    dateFormat: string;
    queueHeading: string;
    queueEmpty: string;
    walk: string;
    tracker: string;
    yesterday: string;
    today: string;
    blockers: string;
    mug: string;
    yesterdayEmpty: string;
    todayEmpty: string;
    blockersEmpty: string;
    blockerSuffix: string;
    noWorkers: string;
    briefWalkOne: string;
    briefWalkMany: string;
    briefDecideOne: string;
    briefDecideMany: string;
    briefLookOne: string;
    briefLookMany: string;
    briefAllPc: string;
    briefWhoPc: string;
    briefWhoYou: string;
    briefClosed: string;
    briefClosedNone: string;
    briefOpen: string;
    briefOpenNone: string;
    briefInFlight: string;
    briefBlocker: string;
    briefBlockers: string;
    briefWorkerNone: string;
    briefInFlightUnknown: string;
    briefNext: string;
    briefNextNone: string;
    /** The chair's Next line when the suggestion stands; the web shows each
     *  suggestion's `line` verbatim and falls back to briefNextNone once dismissed. */
    suggestNext: string;
    suggestStart: string;
    suggestDelegate: string;
    suggestRoute: string;
    suggestNobody: string;
    /** suggestPlace / suggestWhyLast / suggestWhyMilestone name a GitHub milestone;
     *  suggestPlaceCard / suggestWhyLastRelease / suggestWhyRelease a release. */
    suggestPlace: string;
    suggestPlaceCard: string;
    suggestCommandPlace: string;
    suggestCommandPlaceCard: string;
    suggestWhyLast: string;
    suggestWhyLastRelease: string;
    suggestWhyMilestone: string;
    suggestWhyRelease: string;
    suggestWhyOldest: string;
    suggestNounCard: string;
    suggestNounIssue: string;
    suggestCommandStart: string;
    suggestCommandLaunch: string;
    suggestCommandRoute: string;
    /** The PM Corner's lines; the page shows the served `line` verbatim, and the
     *  chevron is cornerChevron. cornerBrief / cornerBriefCommand are the brief's
     *  last line, which the page sets aside because it draws the Corner itself. */
    cornerOneLeft: string;
    cornerOneLeftRelease: string;
    cornerManyLeft: string;
    cornerManyLeftRelease: string;
    cornerReached: string;
    cornerReachedRelease: string;
    cornerNothingInReach: string;
    cornerNounCards: string;
    cornerNounIssues: string;
    cornerNounItems: string;
    cornerChevron: string;
    cornerBrief: string;
    cornerBriefCommand: string;
    /** The work grain's phrases: a slot's first group, then the rest. */
    workYesterday: string;
    workToday: string;
    workBlockers: string;
    workWalk: string;
    workGroup: string;
    /** The prose: the work grain spoken as standup language -- a lead
     *  (prose<Slot>, prose<Slot>Also) and a body (proseBare, prose<Slot>One or
     *  proseOne, prose<Slot>Many or proseMany) joined by proseSentence. */
    proseSentence: string;
    proseYesterday: string;
    proseYesterdayAlso: string;
    proseToday: string;
    proseTodayAlso: string;
    proseBlockers: string;
    proseBlockersAlso: string;
    proseBlockersNone: string;
    /** A slot with nothing in it, beside a slot with something: the fixed honest line
     *  (prose<Slot>None), or for yesterday the open items worked inside the window
     *  (proseYesterdayWorked, proseYesterdayWorkedMany past proseFoldNames). */
    proseYesterdayNone: string;
    proseYesterdayWorked: string;
    proseYesterdayWorkedMany: string;
    proseTodayNone: string;
    turnOpen: string;
    turnClose: string;
    chairYesterday: string;
    chairYesterdayMany: string;
    chairToday: string;
    chairTodayNone: string;
    chairWalk: string;
    chairWalkMany: string;
    chairDecide: string;
    chairDecideMany: string;
    chairLook: string;
    chairLookMany: string;
    chairClauseSeparator: string;
    chairClauseLast: string;
    proseWalk: string;
    proseWalkAlso: string;
    proseDecide: string;
    proseDecideAlso: string;
    proseLook: string;
    proseLookAlso: string;
    proseOne: string;
    proseTodayOne: string;
    proseMany: string;
    proseBare: string;
    proseItem: string;
    proseRefSeparator: string;
    /** The also-ons fold (D-SA9): the groups after today's first, one sentence. */
    proseTodayFold: string;
    proseTodayFoldCount: string;
    proseNameSeparator: string;
    proseNameLast: string;
    /** What moved: a detail line's motion after its ref, and the counts
     *  line that opens the brief. Already rendered into `text` and `brief`. */
    itemMotion: string;
    motionStarted: string;
    commitOne: string;
    commitMany: string;
    countsTotal: string;
    countsNone: string;
    countsSeparator: string;
    countsClosed: string;
    countsStarted: string;
    countsInProgress: string;
    /** Commits the dates read could not date, said after the commits. */
    countsUndated: string;
  };
};

/**
 * Team Agile's hand-off block (docs/modules/solitaire-agile.md, "StartWork: the
 * hand-off block"): the head line and the three section headings the CLI's
 * `StartWork` types. The copy box shows the block verbatim and finds its title
 * by the head line's shape (D-AR5); it builds none of it.
 */
export const STARTWORK = consts.startWork as {
  /** The name of /env's top-level boolean for StartWork's launch (D-AR13): the copy
   *  box draws its Launch button only when `env[launchEnvFlag] === true`. */
  launchEnvFlag: string;
  /** The Space's own how-we-work note, relative to its folder in the hub: the CLI
   *  writes and quotes it, the agent lists it, and the How do you want to work?
   *  answer asks whether the Prompts listing already carries it. */
  howWeWorkNote: string;
  /** The line HowWeWork prints for the repository's AGENTS.md ({path} the note's
   *  path); the answer shows it after the verb runs through the bridge. */
  howWeWorkLine: string;
  text: {
    head: string;
    howWeWork: string;
    work: string;
    prompt: string;
  };
};

/** A card's derived state, as a union built from the contract's own values. */
export type PromptStatus = string;

/**
 * Compile one of the contract's patterns for JavaScript.
 *
 * The patterns travel as strings so all three halves can hold the same one, and
 * they are written in the subset .NET, Python and JS agree on -- with one
 * exception that cannot be: a LEADING INLINE FLAG. `(?m)` is how .NET and
 * Python spell multiline inside a pattern; JS has no inline flag syntax at all
 * and `new RegExp("(?m)...")` throws `Invalid group`. So the flag is lifted out
 * of the pattern and passed as a real flag, which is the same expression by
 * another spelling.
 *
 * Only the flags the three agree on are lifted (`m`, `i`, `s`). Anything else
 * left in a leading group is a pattern that has stopped being portable, and
 * throwing here is how that is noticed at build time rather than in a card.
 */
export function toRegExp(pattern: string, extraFlags = ""): RegExp {
  let body = pattern;
  let flags = extraFlags;
  const lead = /^\(\?([a-z]+)\)/.exec(body);
  if (lead) {
    for (const f of lead[1]) {
      if (f !== "m" && f !== "i" && f !== "s") {
        throw new Error(
          `consts.json: inline flag "(?${lead[1]})" is not portable to JavaScript -- ` +
            `only m, i and s are. Keep such a pattern in the half that needs it.`,
        );
      }
      if (!flags.includes(f)) flags += f;
    }
    body = body.slice(lead[0].length);
  }
  return new RegExp(body, flags);
}

/**
 * The bridge's refusal contract (docs/ARCHITECTURE.md, "The bridge"): the code
 * bridge.ps1 exits with for a verb's stated refusal, and the error id the CLI
 * raises it with. The browser never sees either; the agent maps the code to 400.
 */
export const BRIDGE = consts.bridge as {
  refusalErrorId: string;
  refusalExitCode: number;
};

/**
 * Claude Code usage (docs/hub/usage.md, "Today and this week"): the name of /env's
 * top-level boolean -- true where this machine has Claude Code session files, the
 * CLI inventory row's rule -- and the agent's route for the current burn. The
 * System page draws its burn tile, and asks the route, only when
 * `env[USAGE.envFlag] === true`.
 */
export const USAGE = consts.usage as {
  envFlag: string;
  burnRoute: string;
  readingsFolder: string;
  unpricedPhrase: string;
};

/**
 * The org chart's hub file (docs/hub/org.md): the name of the file at the hub
 * root, beside hub.json, that holds the org's trees, positions and seats. The CLI
 * reads it; the agent serves it and the web will draw what the agent serves.
 * `rolesFolder` is the folder inside an agentic folder that holds the org's role
 * prompts; the CLI and the agent look a position's prompt up through it.
 * `presetsFolder` is where the package keeps the org presets (the agent serves
 * them; Staff -Preset copies one into the hub). `steps` are the Org tab's "Use
 * this org" questions: the families each VP question offers, the ones offered
 * without a "not recommended" note, each default, and the owner's default
 * name -- Staff -Preset fills with the same defaults.
 */
export const ORG = consts.org as {
  file: string;
  rolesFolder: string;
  presetsFolder: string;
  steps: {
    owner: string;
    vpEngineering: string;
    vpProduct: string;
    families: string[];
    recommended: string[];
  };
  /** The role files (a position's prompt) asked about by name: each VP seat's,
   *  keyed as `steps` keys its default, and the team lead's, whose seat has a Space. */
  roles: { vpEngineering: string; vpProduct: string; teamLead: string };
  /** Every other role's default family, by its role file. A role in neither starts vacant. */
  roleDefaults: Record<string, string>;
  /** The words of Staff -Seat's -IfMatch refusal: the org file changed since it was read. */
  changedSince: string;
  /** The ids a seat may carry as its portrait, in the order the picker offers
   *  them after the default (no key: the face the seat always drew). */
  portraits: string[];
  /** Characters offered after every person while they are listed; may be empty.
   *  A portrait is an id of `portraits` or of these. */
  portraitCandidates: string[];
  /** The one rule naming the seats that take a portrait: `all` (every seat), or
   *  `root` (the root position's seat) or a key of `roles` (the seats of a
   *  position with that role). */
  portraitSeats: string[];
  /** The executive seats, by the same entries (`root` or a key of `roles`), each
   *  with the face it draws when it holds no portrait of its own. What an
   *  executive reserves, staffed or vacant, is unique among them. */
  executivePortraits: Record<string, string>;
};

/**
 * The model map's file (Config/models.json, relative to the package root): every
 * reader of a card's `**Agent:**` line takes provider, family and display name
 * from it, never from the id itself (docs/hub/cards.md, "The Agent line").
 */
export const MODELS = consts.models as {
  file: string;
  /** The shipped order a card's agent is worked out in: `line`, `assigned`, `trailer`, `none` -- never the label
   *  (docs/hub/cards.md, "How a card's agent is worked out"). The agent works it
   *  out and serves the answer; this half states it. */
  agentSources: string[];
  /** The ids Claude Code writes on a line no model produced (`<synthetic>`): not a model, known or unknown. */
  notModels: string[];
};

/**
 * The thread statuses a reply may set, per tracker. Azure DevOps keeps all six;
 * GitHub keeps what a review thread can be (resolved or unresolved), so the PR
 * Comments status box offers only these there, and ReplyPR refuses the rest.
 */
export const REPLY_STATUSES_BY_TRACKER = consts.replyStatuses as {
  ado: string[];
  github: string[];
};

/** The role words on a pull request in `GET /api/prs` (`consts.json` `prRoles`): what My Pull Requests compares against. */
export const PR_ROLES = {
  author: consts.prRoles.author,
  reviewer: consts.prRoles.reviewer,
} as { author: string; reviewer: string };

/**
 * Daily's window (docs/CLI.md, "The third line: Billable"): the sentences the
 * billing script, the CLI's Daily and GET /api/billing refuse a window with. The
 * page sends only whole windows it built itself and shows the agent's `error`
 * verbatim, so it types none of them.
 */
export const BILLING = consts.billing as {
  text: {
    halfWindow: string;
    notADay: string;
    backwards: string;
  };
};

/** The contract's patterns, compiled once for this bundle. */
export const RE = {
  prUrlLine: toRegExp(consts.regex.prUrlLine),
  prReviewHeading: toRegExp(consts.regex.prReviewHeading),
  commitBullet: toRegExp(consts.regex.commitBullet),
  startedLine: toRegExp(consts.regex.startedLine),
  reviewLine: toRegExp(consts.regex.reviewLine),
  /** A meeting record's name: an optional series, then the date. Group 1 the series, group 2 the date. */
  sessionName: toRegExp(consts.regex.sessionName),
  /** A WHOLE string that is a card id: a work item number, or the four-character
   *  id of a card with no work item. Anchored here; the contract's shape is not. */
  cardId: toRegExp(`^(?:${consts.regex.cardId})$`),
  /** One Co-Authored-By trailer line of a commit message, the key in any case:
   *  group 1 the name before the `<email>`, untrimmed. */
  coAuthorTrailer: toRegExp(consts.regex.coAuthorTrailer),
  /** Land's last line: group 1 `closed` or `skipped`, group 2 the reason it
   *  skipped the close, in Land's own words. */
  landClose: toRegExp(consts.regex.landClose),
};

/**
 * The Azure DevOps sign-in (docs/modules/ado.md, "Signing in"): the one command a
 * person types, and the name of the object /env carries for the sign-in strip.
 * Said and checked, never run -- this app only shows the command.
 */
/** The package's own repository, as an address (consts.json `repository`): where
 *  the toolkit's own documents are read when the app has no room for them. */
export const REPOSITORY = consts.repository as { url: string };

export const SIGN_IN = consts.signIn as {
  azCommand: string;
  envField: string;
  /** The rest is the CLI's and the agent's rule for a refused sign-in; the web shows
   *  what /env serves (`checks.adoReachable.refusal`) and reads none of it. */
  refusalCodeRegex: string;
  refusalStatusRegex: string;
  refusalStatusLabel: string;
  refusalPageRegex: string;
  refusalPageLabel: string;
  refusalDoc: string;
  refusalNextStep: string;
  refusalDetail: string;
  /** The tracker row's sentence when the org answered and when it did not; the
   *  tracker card's line is read from them (`{org}` the org, or a GitHub owner). */
  connectedDetail: string;
  unreachableDetail: string;
  refusalTierWhy: string;
  tierTwoLabel: string;
};
