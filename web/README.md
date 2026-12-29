# The web UI

The Toolkit in a browser: a React + Fluent UI front end that shows your cards, the board, the
tracker's issues and whichever add-ons are on, and changes nothing except by running a CLI verb
through the agent. It is built in two parts: a **shell** that owns the chrome, and **modules** that
own everything else -- `ado`, the always-on core, `studio`, core too and with no flag
(D-S13), and the opt-in `growth`, `communication`, `organize` and
`solitaireAgile`, plus the web-only `deck` and `lounge`, each switched by its `features.*` flag.

This is one of the Toolkit's three halves. It reads through the agent (`../agent/`, port
4100) and nothing else: no file access, no `az`, no direct ADO call.
[`docs/ARCHITECTURE.md`](../docs/ARCHITECTURE.md#the-web-ui) is the short version of this file; this
one is the detail. The root [`README.md`](../README.md) is the map of every document.

The shared components -- `PanelFrame` and the panel kinds, `CardActions`, the dialog parts, `EmptyState` and the rest -- have
one document, [`COMPONENTS.md`](COMPONENTS.md): what each is for, when to use it, its props and its
test.

## Quick start

```bash
npm ci
npx playwright install chromium   # once per machine, and only for `npm run smoke`
npm run dev          # http://localhost:5174 -- or the next free port, which Vite prints
```

`npm ci` asks nothing about install scripts: `package.json` `allowScripts` records a decision for every
dependency that has one, all three denied because the prebuilt binaries cover each platform. A new one is
reviewed with `npm install-scripts ls` -- [Contributing](../docs/CONTRIBUTING.md) has the rule.

`tkWeb -Dev` does both of those in one command and **opens the browser** when a person typed it;
`npm run dev` here is the half without the launcher. `tkWeb -NoBrowser` (or a `CI` variable, or a
redirected stdout) skips the opening and prints the URL instead -- see the `Web` row in [the command reference](../docs/CLI.md#command-reference).

The agent must already be running, because `vite.config.ts` proxies `/api` to it -- on
`web.agentPort`, 4100 as shipped -- and every card in the app is a query against it:

```bash
cd .. && python3 -m uvicorn agent.app:app --port 4100   # Windows: python or py -3
```

Without it, the shell hangs on `Loading toolkit...` -- that spinner is the `/env` gate, and `/env`
is what the whole registry is filtered on.

## Scripts

What each `npm run` script does:

| Script | Runs | Notes |
| --- | --- | --- |
| `npm run dev` | `vite` | Port 5174, HMR, `/api` proxied to the agent on `web.agentPort` -- `P20_AGENT_PORT` when `tkWeb -Dev` set it, else read from the two config files |
| `npm run build` | `vite build` | Output to `dist/client` -- **not** `dist`. The agent serves that exact path in production. It asks for **no** configuration: the `/api` proxy is the dev server's, so `vite.config.ts` resolves `web.agentPort` for `command === "serve"` only, and the image can build without a config file |
| `npm run build:landing` | `vite build --mode landing` | The landing page alone, to `dist/landing` with `index.html` as its page -- see [The landing page](#the-landing-page). It reads `README.md` and `THIRD-PARTY-NOTICES.md` from the package root, which is why `npm run build` leaves it out |
| `npm run preview` | `vite preview` | Serve the build locally; `vite preview --mode landing` serves the landing page's |
| `npm run lint` | `eslint src` | 0 errors, 0 warnings on this commit, and a warning is a finding too ([Contributing, "Lint"](../docs/CONTRIBUTING.md#lint)). State that follows a prop or a query is adjusted while rendering, not in an effect -- `hooks/useUserRefetch.ts` is the shared case, the Refresh button's spinner; the one effect that mirrors an external system (`PresenterNotes`' audio) carries a disable with its reason |
| `npm run lint:fix` | `eslint src --fix` | |
| `npm run type-check` | `tsc --noEmit` | Clean on this commit |
| `npm run format` | `prettier --write src` | |
| `npm run format:check` | `prettier --check src` | |
| `npm test` | `node tests/viteconfig.mjs && jest` | The build contract first -- checks with no browser, and the `web.agentPort` rule's table -- then the shell's suites |
| `npm run test:config` | `node tests/viteconfig.mjs` | `vite.config.ts` alone: a build declares no `/api` proxy, serving resolves one and prefers `P20_AGENT_PORT`, the dev port stays a literal the PowerShell readers find, and `web.agentPort`'s rule is held to the table the CLI suite also reads |
| `npm run test:watch` | `jest --watch` | |
| `npm run smoke` | `node tests/smoke.mjs` | Playwright, flags off. Needs `npx playwright install chromium` once, and two servers -- see below |
| `npm run smoke:modules` | `node tests/smoke.mjs --modules=on` | The same, with both module flags on |
| `npm run smoke:mobile` | `node tests/smoke.mjs --viewport=mobile` | The same at 430x932 -- see "A second axis" below |
| `npm run smoke:landing` | `node tests/smokeLanding.mjs` | The built landing page: its links, the banner at 390 px and at 1280x640. Builds the page and serves it itself; no agent, no dev server, no network |
| `npm run smoke:studio` | `node tests/smoke.mjs --studio` | The Studio's contract, on servers it starts and stops itself -- see "A mode with its own servers" below |
| `npm run smoke:matrix` | `node tests/smoke.mjs --matrix` | Each module flag alone, the flip, fresh and storage-refusing contexts, on its own servers too |
| `npm run smoke:a11y` | `node tests/smoke.mjs --a11y` | axe on every page the registry mounts, flags off and on, `seaglass` and `aurora`, on its own servers; lists findings by impact and fails on any serious or critical one |
| `npm run smoke:first-run` | `node tests/smoke.mjs --first-run` | The first run's first move: on a copy of `samples/hub`, the first tutorial card dragged from Backlog to To do and the moved file read back, on its own servers |
| `npm run smoke:org` | `node tests/smoke.mjs --org` | The Org tab's writes: on a copy of `samples/hub`, axe on the saved org and the seat dialog, a vacant seat Assigned through the dialog, then the Small preset saved as a draft through Use this org and made active through the Active dropdown, `org.json` read back after each, on its own servers |
| (flag) `--shots=<dir>` | | One PNG per route per viewport, under the gitignored `web/shots/` |

`npm run build` does **not** run the tests or the type-check. Run `npm run type-check && npm run
lint && npm test` yourself; nothing in this package does it for you.

## Layout

```text
web/
├── vite-rules/           the `web.agentPort` rule `vite.config.ts` imports, pure so a table can drive it
├── vite.config.ts        dev server on 5174, /api -> the agent on web.agentPort (P20_AGENT_PORT,
│                        else the two config files), outDir dist/client, and the @consts
│                        alias -> ../consts.json (the contract file), and @changelog ->
│                        ../CHANGELOG.md as text (what's new); --mode landing builds the
│                        landing page instead
├── landing.html          the landing page's entry -- the second entry, see "The landing page"
├── jest.config.mjs       ts-jest + jsdom, matches src/**/*.test.ts(x)
├── Dockerfile            build the SPA, serve it from nginx -- context is the PACKAGE ROOT,
│                        because the bundle inlines ../consts.json and ../CHANGELOG.md
├── nginx.conf.template   static + /api -> host.docker.internal:${P20_AGENT_PORT}, substituted
│                        by the nginx image's entrypoint at container start
├── docker-compose.yml    127.0.0.1:5174 -> container 5173; passes P20_AGENT_PORT in
├── tests/smoke.mjs       Playwright, two modes (28 checks off / 32 on), raw `playwright` not @playwright/test
├── tests/smokeStudio.mjs   its --studio cases; smokeStack.mjs starts the servers that mode owns
├── tests/smokeMatrix.mjs   its --matrix cases, on the same kind of servers
├── tests/smokeA11y.mjs     its --a11y audit, on the same kind of servers
├── tests/smokeFirstRun.mjs  its --first-run drag, on the same kind of servers and a copy of samples/hub
├── tests/smokeOrg.mjs       its --org seat, save and activate on the Org tab, on the same kind of servers and a copy of samples/hub
├── tests/jest.setup.cjs   jest setupFiles: Node's TextEncoder/TextDecoder for jsdom, which React Router 8 needs
├── tests/jest.layout.cjs  jest setupFiles: an offsetParent and a <body> size, so Fluent's focus layer sees what can take focus
├── tests/jest.afterEnv.cjs jest setupFilesAfterEnv: Testing Library waits up to 5 s for an element
├── tests/routeModules.jest.cjs  jest only: a stub for react-router's one file that reads import.meta
└── src/
    ├── shell/            the composition root -- owns chrome, owns no decisions
    │   ├── App.tsx         theme, nav, the /env gate, Home's tabs, System's tabs, the <Routes> table
    │   ├── SpaceAnchor.tsx the Space pill at the left of the nav, which IS the Home entry
    │   ├── SettingsDrawer.tsx  the one settings surface; the avatar in the nav bar opens it
    │   ├── WhatsNew.tsx    what's new: the hook that opens it once per version and from the menu, and the dialog as a lazy part
    │   ├── WhatsNewDialog.tsx  the release notes drawn by MarkdownBlock, a chunk of its own
    │   ├── releaseNotes.ts which sections open, and the browser's mark (p20.whatsNew.seen)
    │   ├── changelogParse.ts   CHANGELOG.md as data: a pure parser
    │   ├── changelog.ts    the one reader of CHANGELOG.md (the @changelog alias), loaded only on demand
    │   ├── main.tsx        Provider + BrowserRouter + ConfettiProvider + App
    │   ├── ConfettiProvider.tsx  the app's one confetti mount: the burst over the viewport, a lazy part, thrown through useConfetti()
    │   ├── layers.ts       the stacking layers, named once: Fluent's portal layer and the confetti's above it
    │   ├── portalMount.ts  where an open menu, popover or dialog is drawn: a node at the end of <main>, so it sits inside a landmark
    │   ├── themeList.ts    the named themes, as plain data -- adding one is adding a record
    │   ├── theme.ts        a named theme made into a Fluent theme (the accent ramp, the surface roles), and the noise overlay
    │   ├── themeRoles.ts   the surface roles: their names, where each comes from, and `roleTokens`
    │   ├── ThemePicker.tsx the first section of the settings drawer
    │   ├── store.ts        one Redux store: the api slice and the filters slice
    │   ├── filtersSlice.ts the filters' six values; a successful Space switch clears them, and the Docs and Design filters with them
    │   ├── cardFilters.ts  the card filters (type, link, project, lane) in the address on every Space
    │   ├── api.ts          createApi, and the shell's own endpoints: /env and /switch-mode
    │   ├── registry.ts     ToolkitModule, CardContext, and the functions that read them
    │   ├── registry.test.tsx
    │   └── cards.tsx       ShellContext: the card pages and the filter tuple, passed down;
    │                       PageGrid and PanelRow, a page's rows of panels
    ├── modules/ado/      the ADO prompt-engineering module -- always on, no flag
    │   ├── index.tsx       the ToolkitModule export: routes, nav, homeCards, systemCards
    │   ├── routes.tsx      AdoHome and AdoSystem -- what sits around the shell's card grid
    │   ├── api.ado.ts      the module's endpoints, injected into the shell's slice; tag types Status, PrComments, Config, Billing, Issues, Issue, Connect
    │   └── *.tsx           every card and detail page (see "The module's surface")
    ├── modules/growth/    opt-in, features.growth
    │   ├── index.tsx       export growthModule, plus ReviewArchive and SkillsSnapshot by name
    │   ├── api.growth.ts   tag types Growth, Resume, Reviews
    │   └── GrowthPage, Goals, GoalDetailPage, SkillsPage, ReviewArchive, SkillsSnapshot (Goals and ReviewArchive are list panels; their dialogs are files beside them)
    ├── modules/communication/   opt-in, features.communication
    │   ├── index.tsx       export communicationModule, the four routes and three redirects
    │   ├── paths.ts        every route path of this module, in one place
    │   ├── api.communication.ts   tag type Manager, and /env's communication block typed here
    │   ├── sendButton.ts   the send button's rule, as a pure function
    │   ├── sessionDate.ts  a session's date and title, formatted in one place
    │   └── OneOnOne, NewMeetingDialog, ManagerDetailPage, ManagerSessionPage, Timer
    ├── modules/organize/   opt-in, features.organize -- the Organize tab
    │   ├── index.tsx       export organizeModule: its routes, one nav entry, the header bell, no cards elsewhere
    │   ├── paths.ts        the module's route path, and the router state that opens a bucket
    │   ├── ReminderBell    the header bell: asleep (zz) or awake with the past-due count
    │   ├── useOverdueReminders  the past-due slice of the reminders read, polled each minute
    │   ├── api.organize.ts tag types Reminders and Reference; GET /api/reminders, GET /api/reference and the two verbs via the bridge
    │   ├── OrganizePages   the tab's pages under its in-page tabs: Reminders | Reference
    │   ├── ReferenceCard   a list panel of the hub's reference documents: search, Open; read only
    │   ├── ReferencePage   one document's reading room, rendered as markdown
    │   ├── reminderEntry   a stored due split into the Edit dialog's date and time, and joined back
    │   └── RemindersCard   a list panel: bucket chips, archive, the snooze menu, edit, the quick add
    ├── modules/solitaireAgile/   opt-in, features.solitaireAgile -- today's standup, read and played, triage, releases and the org chart
    │   ├── index.tsx       export solitaireAgileModule: its routes (the standup, triage, releases, org, the old milestones address, the played view, chromeless), one nav entry, no cards elsewhere
    │   ├── paths.ts        the module's route paths and the played deck's id
    │   ├── api.solitaireAgile.ts   GET /api/ritual/standup, /triage and /milestones ?space=<slug>, and /org, read through @consts; POST /api/cmd/Route
    │   ├── RitualPage      the Standup | Triage | Releases | Org strip, each tab an address, and the page under it (Org a chunk of its own)
    │   ├── StandupPage     Agenda first, then the agent's text verbatim on Detail | Work | Brief: line one the header, the rest monospace, #<n> linked; Copy and Play in the header
    │   ├── AgendaLanes     the Agenda: Since <day> and Waiting on you, tiles from the board's face pieces (or rows), one button a waiting tile
    │   ├── agenda.ts       the Agenda's words: the long day, the lane heading, each tile's one fact
    │   ├── TriagePage      one open issue at a time, unplaced first, as an index card (TriageCard): severity stamps and target release on it, size under it; each answer one Route
    │   ├── MilestonesPage  one row per milestone, its bar the tracker's numbers; the award queue (award.ts)
    │   ├── AwardDialog     the award -- congratulations, what it took, the trophy -- and useConfetti()'s one caller
    │   ├── Trophy          the award's picture: a gold trophy, an inline SVG
    │   ├── OrgPage         the org chart: offices by level, walls by level, a card a seat, View on each office's sign; View and Active
    │   ├── SeatDialog      Assign and Change: the model by its current name (a held older one kept), session, Space, title behind a link
    │   ├── UseOrgDialog    "Use this org": the three steps, answered with their defaults, saved through Staff -Preset
    │   ├── orgChart.ts     the chart's rules: the position-to-face map, the walls, the plates' words, the tidy-tree layout
    │   ├── OrgParts        an office door (frame, wall, sill) and the plate under it
    │   ├── VacantSeat      a seat nobody sits in -- today a placeholder; the empty desk scene replaces its inside
    │   └── stage/          the played view: one lazy chunk with the deck engine
    │       ├── cast.tsx        the Remote Standup's tiles, bubbles and nine scenes, by copy from the Wasteland (no bios), drawn in the refined cast; reduced motion stills them
    │       ├── refined.tsx     the refined style for the stage's own drawings: the shade, the wall's light, the one shadow
    │       ├── seats.ts        the room, from consts.json rituals.room: nine windows, the response's round seated in turn order -- a member in its kept or dealt window plated PERSONA (label), an invented cast member in its own -- empty desks and their mugs
    │       ├── EmptyDesk.tsx   the eight mug looks and the day's deal of them, and the desk the Org page draws in a vacant seat
    │       ├── RefinedDesk.tsx a window with nobody in it, in the refined cast and full colour: a flat-backed chair, a shut laptop and a steaming drink
    │       ├── standupDeck.tsx the standup response -> an audiobook Deck: the board, the open, a call and a turn a member, the chair's status, the close
    │       └── StandupPlay     /deck/ritual/standup: the resolver, handed to the deck engine's GeneratedDeckHost
    ├── modules/deck/      opt-in, features.deck -- web-only, the presentation engine (docs/modules/deck.md)
    │   ├── index.tsx       export deckModule: the deck, notes, list and deck-page routes, the Growth page's launcher slot, Home's first-run banner; every part lazy
    │   ├── DeckPickerCard  the launcher: the decks in the order decks/index.ts states them, and this machine's archived ones under a filter
    │   ├── DeckPage        one deck's page: what its file says, Play, Archive
    │   ├── DeckHost        the player; GeneratedDeckHost beside it plays a deck built from data
    │   └── engine/         carried code: Connected Deck's engine (see "The deck module")
    ├── modules/studio/    core, no flag (D-S13) -- the foyer, one row per Space (docs/modules/studio.md)
    │   ├── index.tsx       export studioModule: /studio, a design note's and a prompt's reading rooms, one nav entry; its pages lazy
    │   ├── api.studio.ts   the ledger, the hub's design notes and the prompts, read; the Space verbs through the bridge
    │   ├── StudioPage      the foyer, the Designs card and the Prompts card
    │   └── FoyerCard, DesignsCard, PromptsCard, NewSpaceDialog, SpaceLifecycleDialog, MoveDesignDialog
    ├── modules/lounge/    opt-in, features.lounge -- web-only, the ambient room (docs/modules/lounge.md)
    │   ├── index.tsx       export loungeModule: /lounge and a Lounge nav entry, last by module order
    │   └── Lounge, GoBoard, TicTacToe, WordRing, SkinsDialog
    ├── landing/          the landing page: no router, no store, no agent (see "The landing page")
    │   ├── main.tsx        the entry: the page, or the commercial playing
    │   ├── words.ts        the page's words, read from README.md and THIRD-PARTY-NOTICES.md
    │   ├── Landing.tsx     the five bands, drawn from the words
    │   ├── Commercial.tsx  the deck's poster and player, the app's own engine and clips
    │   └── people.ts       band 3's three lines -- empty, and the band held, until they are written
    ├── shared/           reusable UI: PanelFrame (the private base of the panel kinds -- "Panels and card items"), Pagination, FilterBadge (and FilterBadgeGroup, a row of them as one radio group: one tab stop, the arrow keys within), listRowStyles (the house list row), MarkdownViewer, ImageDropZone (one picture in: drop, paste, or a file; C2; a short empty box on the card page),
    │                     DropTarget (one drag type taken, an enter/leave count, data-over; the Board's lanes and Triage's targets),
    │                     useHeldSends and HoldLine (a write held five seconds with Undo, sent on leaving; the pending pill),
    │                     StatusMessage (a live region: role=status, role=alert for an error), StatTile (the one way a card counts), CardActions,
    │                     ConfirmDialog and CreateButton (one grammar for acting), ToolKitLogo over Wordmark (the SVG mark, its outlines in wordmarkPaths.ts),
    │                     usePersistedState, faces, health, Confetti (the one wrapper over react-confetti; the root mounts it),
    │                     refinedFaces (the refined cast's busts: the landing page's portraits and the org chart's offices),
│                     thinScrollbar (the one themed scrollbar -- spread it, never retype it), ...
    ├── hooks/            reusable logic: useWornTheme (and the store's useCurrentTheme), usePagination, useFacePref,
    │                     chartPalette, useUserRefetch, useConfetti (the one way to throw confetti)
    └── utility/          formatters: abbreviate, and dates -- the ONE place the clock is read
                          (Luxon: local day, days ago, next weekday, last month, due in words,
                          timeAgo, formatDate); never toISOString for a day -- a test greps for it
```

`shared/` and `hooks/` are not the ADO module's. They are the shell's common ground, and a second
module will use them as they are.

## The `ToolkitModule` interface

One export per module, in `src/shell/registry.ts`:

```ts
export interface ToolkitModule {
  id: "ado" | "growth" | "communication" | "deck" | "organize" | "studio" | "solitaireAgile" | "lounge";
  /** absent = always on (core) */
  feature?: keyof NonNullable<EnvStatus["features"]>;
  /** mounted verbatim; chromeless?: true hides nav */
  routes: RouteObject[];
  nav?: NavEntry[];
  homeCards?: (ctx: CardContext) => ReactElement[];
  systemCards?: (ctx: CardContext) => ReactElement[];
  headerItems?: (ctx: CardContext) => ReactElement[];
  // ...and settingsSections, settingsLinks, slotCards, chromeless: see registry.ts
}
```

| Field | What it does |
| --- | --- |
| `id` | The module's name, from a closed union. The union is the list of modules the Toolkit plans to have, so adding one is a deliberate edit here rather than a string appearing somewhere |
| `feature` | The `features.*` key in `/env`'s merged map that switches this module on. The default scope is the engineer: a top-level flag holds across orgs; only the ADO core's org-scoped keys (`sprintAwareness`) come from the active Space. **Absent means always on** -- that is the ADO module. |
| `routes` | `RouteObject[]`, mounted verbatim by the shell. The shell reads `path` and `element` and nothing else; it does not wrap, guard or rename them |
| `nav` | Nav-bar entries. Each carries its own `match(path)` predicate, so a module decides when its own entry looks active -- the shell does no path parsing on a module's behalf |
| `homeCards` | Builds this module's cards for `/`, given the shared `CardContext`. The shell concatenates every active module's output in module order and pages it four at a time |
| `systemCards` | The same for `/system` |
| `headerItems` | Small keyed controls for the header, left of the avatar and 1rem from it, on every page -- a signal worth seeing wherever you are. Organize's reminder bell is the one there is |

Two additions to the shape the spec sketched, both forced by real content:

**`NavEntry.hidden?: (ctx: CardContext) => boolean`.** One nav entry is conditional -- Daily, which
an archived org has nothing left to bill -- and that had to be said somewhere. A predicate on the
entry keeps `nav` a plain array instead of turning the whole field into a function of context.

**`feature?: keyof NonNullable<EnvStatus["features"]>`.** `features` is optional on `EnvStatus`,
because `/env` may not send it; `keyof` over an optional property is not a usable key type, so
`NonNullable` is what makes the field mean "a key of the features map" rather than "a string".

`CardContext` is the tuple the shell hands every card builder: `env`, `filterValue`, `stateFilter`,
`stateOptions`, `activeRepo`, `activeSkillTag` and its setter -- the values `App.tsx` holds, read
from one place rather than captured by each builder.

### The registry array is the list of modules

```ts
export const modules: ToolkitModule[] = [adoModule, growthModule, communicationModule, deckModule, organizeModule, studioModule, solitaireAgileModule, loungeModule];
```

That array is the whole list, and its order is the order cards and nav entries come out in. What
the first two opt-in modules put into it (deck, organize and lounge are below the table):

| | `growthModule` | `communicationModule` |
| --- | --- | --- |
| `feature` | `"growth"` | `"communication"` |
| `routes` | `/growth`, `/growth/goals/:filename`, `/skills` | `/communication`, `/communication/1on1/:filename`, `/communication/sessions/new`, `/communication/sessions/:filename`, plus three redirects |
| `nav` | one entry, **Growth**, matching `/growth*` and `/skills` | one entry, **Meetings**, matching `/communication*` |
| `homeCards` | none | none |
| `systemCards` | none | none |
| tag types, via `enhanceEndpoints` | `Growth`, `Resume`, `Reviews` | `Manager` |

Growth contributes no cards of its own and still gets two onto a home page: it exports
`ReviewArchive` and `SkillsSnapshot` **by name**, and the ADO module's archive-mode home imports
them. A module may import another module's card; it may not fork one. The import is what the
registry gates, so an install without growth renders that branch's two ADO cards and nothing breaks.

Communication contributes no cards at all, on purpose -- a 1:1 workflow is something you go to, and
the home page is for what needs doing today.

The other modules each have a document that owns their detail:

- **deck** (`features.deck`, [`../docs/modules/deck.md`](../docs/modules/deck.md)) -- the player at
  `/deck/:deckId` and its notes window, both `chromeless`; a **Decks** nav entry that is `hidden` while
  growth is on, because the launcher then goes into growth's slot as a card; and the first-run banner in Home's `home-banner` slot (`HOME_BANNER_SLOT`, `shell/slots.ts`), asked for
  only while `/env` says `firstRunWelcome` -- or, once that is closed, `firstRunPoet` on the shipped Azure demo Space (`AZURE_DEMO_SPACE`).
- **organize** (`features.organize`, [`../docs/modules/organize.md`](../docs/modules/organize.md)) --
  `/organize` and an **Organize** nav entry. The page renders an `organize` slot, which communication
  fills with its Meetings card; communication's own **Meetings** nav entry is `hidden` while organize
  is on.
- **studio** (core, no flag -- D-S13; [`../docs/modules/studio.md`](../docs/modules/studio.md)) -- `/studio` and a
  **Studio** nav entry, always there, before Team Agile's and the Lounge's: the foyer, one row per Space
  `/env` offers -- a GitHub row (by `config.spaces[].tracker`) read through `?space=<slug>` on the pane's
  own routes, any other row its cards counted in place from `/api/status` (`?space=<slug>` for a Space you
  are not in, under that Space's own `laneNames`; an archived one is not asked); a row switches in. The
  card is titled **Spaces**, with one filter in its header -- All, Products, Work, Out of box, Archive,
  derived by `spaceBucket` in `foyer.ts` and remembered per browser. Its foot **+** opens the New
  Space dialog (`NewSpaceDialog.tsx`): your repositories from `GET /api/spaces/candidates`, or a typed
  `owner/name`, or your own cards; Add is `POST /api/cmd/NewSpace`, and `/env` is read again so the row
  appears. A row's `...` holds **Retire** and **Remove** (`SpaceLifecycleDialog.tsx`): the house
  confirm showing the verb's own `-WhatIf`, then `POST /api/cmd/RetireSpace` or `RemoveSpace -Force`.
  Its pages are still lazy parts.
- **solitaireAgile** (`features.solitaireAgile`, served on only where the active Space answers `agents`;
  [`docs/modules/solitaire-agile.md`](../docs/modules/solitaire-agile.md)) -- `/solitaire-agile`
  and a **Team Agile** nav entry after the Studio's and before the Lounge's. Today's standup opens on its
  **Agenda** -- what moved since the last standup, and what is waiting on you as tiles built from the
  board's card face, each waiting one with **Work it now** or **Review it** -- and its Detail, Work and
  Brief tabs show the agent's `text` verbatim, its first line as the card's header and the rest in a
  monospace block, each `#<n>` the response names linked to its issue. Under the tab, a Standup | Triage |
  Releases | Org strip: Triage (`/solitaire-agile/triage`) asks the open issues one at a time -- milestone,
  severity, size -- and each answer is the CLI's `Route` through `POST /api/cmd/Route`.
- **lounge** (`features.lounge`, [`../docs/modules/lounge.md`](../docs/modules/lounge.md)) -- web-only,
  like deck: `/lounge` and a **Lounge** nav entry, last by module order, and no cards anywhere else.

`slotCards` is how a module fills another's page without importing it, and the slot's name is the
whole contract between the two.

Each module also adds its own tag types to the shell's single slice with `enhanceEndpoints`, so the
shell never learns the names of a module's tags. `growthApi.util.invalidateTags` is what growth's
refresh buttons dispatch; the shell's `api` object does not know those tags exist.

### Off means absent

The rule the whole design exists for. `activeModules()` filters the list by
`env.features[module.feature]`; a module that does not survive that filter contributes **no route,
no nav entry, no card**, and nothing fetches its data. Not hidden, not disabled, not a 403.
`registry.test.tsx` asserts each half directly, and the smoke test proves the data half from
outside the app: visiting `/growth` with `features.growth` false, nothing requests `/api/growth`,
`/api/reviews`, `/api/resume` or `/api/review-preview`.

**And it means no bytes.**
`registry.ts` imports each module's DESCRIPTOR statically: `index.tsx`, which names the id, the flag,
the route paths and the nav entry and imports no component. Every page, card and header item an
opt-in module contributes is a `lazyPart` (`src/shell/lazy.tsx`): a dynamic `import()` Vite splits into
a chunk of its own, behind a Suspense boundary that belongs to the part rather than to the shell, so
a card still loading shows its own small spinner in its own place. The deck module drew the shape
first; growth, communication, organize, the Studio, Team Agile and the Lounge follow it, and the ADO core stays in the first
load on purpose -- it is always on. The Studio is always on too, and lazy anyway: lazy is about bytes,
not about being optional. `lazyModules.test.ts` reads each descriptor's source and refuses a
static import from its own folder that is not `paths`; `lazy.test.tsx` holds the fallback-then-content
order. The smoke test's off mode asserts that no module SOURCE was requested, and its on mode that
drawing `/growth` is what fetches growth's parts.

### Every registry test mocks every module

`src/shell/registry.test.tsx` and the six per-module registry tests --
`src/modules/growth/registry.growth.test.tsx`,
`src/modules/communication/registry.communication.test.tsx`,
`src/modules/organize/registry.organize.test.tsx`, `src/modules/studio/registry.studio.test.tsx`,
`src/modules/solitaireAgile/registry.solitaireAgile.test.tsx` and
`src/modules/lounge/registry.lounge.test.tsx`
-- each `jest.mock()` **every** module, including the siblings of whichever one they are about, and
including that module's own page components.

That is not tidiness. A registry test is about the registry's *filtering*, so a one-line stand-in
(`{ id: "growth", feature: "growth", routes: [] }`) is the correct subject. And the practical reason
is sharp: a sibling's real tree left to load pulls in `react-markdown` -- ESM, which ts-jest takes only
through the `transformIgnorePatterns` allow-list in `jest.config.mjs`, there for the one suite that renders
it for real (`markdownPlugins.test.tsx`), and slow to transform -- so the suite pays for a tree that has
nothing to do with the registry.

**Adding a module means adding a mock line to every one of these files.**

## How a module injects its endpoints

There is **one** Redux store and **one** `createApi`. The shell owns the slice and the two
endpoints every module is gated on; a module adds its own:

```ts
const adoApi = api.enhanceEndpoints({ addTagTypes: ["Status", "PrComments", "Config", "Billing", "Issues", "Issue"] });
export const adoEndpoints = adoApi.injectEndpoints({ endpoints: (builder) => ({ ... }) });
```

`enhanceEndpoints` is how a module adds tag types to a slice it did not create. Declaring `Status`
and `PrComments` on the shell's `createApi` would put every module's vocabulary in the shell, which
is the thing being avoided. A module that is switched off is never imported, so its endpoints, its
cache entries and its tags do not exist -- not "exist but go unused".

**A write names what it changed, and the store refetches** (in the owner's words, "if I close
issue it should update the store"). The tracker's reads carry tags -- `Issues` on the work-items
list and the Issue Report, `Issue` by number on a reading room -- and the three verbs that change
them invalidate them: `NewItem` the list and the report; `EditItem` and `CloseItem` those plus the
one issue they touched (`CloseItem` also `Status`, since a linked card reads its state from the
ledger). So the Issues tab, the report and an open reading room are never a reload behind the
ledger, and no page calls `refetch()` by hand after a write. `api.ado.tags.test.ts` pins it at the slice, over a stubbed `fetch`, by counting what the
store asked for again.

## How a card changes something

Reads are native agent routes, one per card. **Writes are not.** Nothing in this half changes a
prompt file or an ADO work item itself -- every mutation is `POST /api/cmd/{name}`, which runs the
Toolkit's own PowerShell function. There is one write path, and it is the CLI.

`{name}` is a key of the CLI's `$script:CommandMap` -- `NewItem`, `CloseItem`, `Archive`,
`NewPrompt`, `GetPRComments`, `NewPR`, `ReplyPR`, `Log`, `TestToolkit`. Not a `tk*` alias: the
bridge is prefix-agnostic, so a command added to the CLI is reachable from here with no backend
edit.

**One write does not post to `/cmd` and is not an exception.** The Configuration card puts to
`PUT /api/config`, and the agent runs `Config` through the same bridge on its behalf -- a
typed body is a better shape for a form than a raw argv array, and the argv it becomes is pinned on
both sides (`buildConfigEdit` here, `build_params` there). It still ends in the CLI.

### The argv rule

The body is `{ "params": ["...", "..."] }` and those strings reach PowerShell **as argv** -- one
array element is one argument. A value with spaces or punctuation is a single element, unquoted:

```jsonc
{ "params": ["-Type", "Bug", "-Title", "Fix the upload timeout"] }   // four arguments
{ "params": ["-Type Bug -Title \"Fix the upload timeout\""] }        // wrong -- one argument
```

Quoting and escaping are the bridge's problem, not the browser's. Pre-joining a command string is
exactly what the retired native routes did server-side, and it is what this rule exists to stop
reappearing on the client.

### The four statuses

The reply is always `CommandResponse`, and `status` is one of four. They are not two:

| `status` | What happened |
| --- | --- |
| `success` | The command ran and exited 0. `output` is its stdout |
| `error` | The command ran and failed. `error` says how, and `output` may still hold what it printed first -- the CLI's own `[!]` line usually lives there |
| `rejected` | The bridge refused before running anything: not a `CommandMap` key, or a gate said no |
| `timeout` | It ran and was cut off at the command's timeout |

`commandResultMessage` in `modules/ado/cliBridge.ts` is the one place that turns any of the four
into text; both dialogs render through it, so a refusal is never shown as a failure.

### The worked example: the two dialogs

`CreatePrompt` (the card) and `ActionDialog` (the modal) offer the same four actions, and two of
them create or close ADO work items. Both mutations post to `cmd/NewItem` and `cmd/CloseItem`;
there is no native route for either (History, below).

What the dialog collects becomes argv in `cliBridge.ts`, and **the script's `param()` block is the
contract** -- flags spelled and ordered as `Scripts/New-AdoItem.ps1` and `Scripts/Close-WorkItem.ps1`
declare them, nothing invented:

```text
New ADO Item  ->  -Type UserStory -Title <t> [-Description] [-Project] [-Parent] [-Sprint]
                  [-Priority] [-Points] [-AcceptanceCriteria] [-ReproSteps] [-Tags]
Resolve       ->  <id> -Comment <text> [-Reason <r>]
```

Three things the builders do on purpose:

- **A blank field is omitted, not sent empty.** `-Parent 0` and `-Priority 0` are the script's own
  "unset" values; restating them says nothing.
- **`-Reason` is omitted when there is none to state.** `Close-WorkItem.ps1` branches on whether
  `-Reason` was *bound*, not on its value, so sending the default `Fixed` would ask ADO to close a
  User Story with a reason its process need not accept. Unsent means Fixed for a Bug and Completed
  for everything else. `ActionDialog` knows the work item's type and so sends nothing for a non-Bug,
  which is what its read-only "Completed" field promises; `CreatePrompt`'s tab is typed by hand and
  has no type to go on, so it sends whatever the reason dropdown shows.
- **Two parameters have no UI and are never sent.** `-AssignTo` is left to the script's
  `Resolve-P20Identity` (the configured identity -- what the dialog means by "me"), and `-ReadOnly`,
  a dry run, has no control.

The communication module's one bridge call is built here too: `buildMeetingAgendaParams` is
`-Date <date> [-Type <series>] -<Plan|Prep|Retro|Close>` for `Scripts/Get-MeetingAgenda.ps1`, with
`-Type` sent only for a series that is not the 1:1 (the script's default). `CloseMeeting.tsx` runs
the `Close` form behind a confirm, because it moves a file, and names the act with the row
vocabulary's **Archive**; a stated refusal is the dialog's message.

**Closing asks first.** Resolve is the one tab a person may regret -- the item
leaves every list -- so it is not a generic form: the title names the act and the item ("Close
issue #N", "Resolve work item #N" on ADO), one sentence says what happens and what does not (the
thread stays, it can be reopened), and the button is named for the act ("Close issue"). That
button opens `shared/ConfirmDialog`: "Are you sure?", the act as a question (`Close issue "#N"?`,
`Resolve work item "#N"?` on ADO), Cancel (secondary) and **Close** or **Resolve** (primary, read as
"Close issue" or "Resolve work item" so it never shares a name with the dismiss, which is "Close"), the
house dismiss top right -- and only that verb runs it. Afterwards the form's result line says what
happened in the same words (`Closed issue "#N".`). `ActionDialog.resolve.test.tsx` holds it: Cancel
and the dismiss run nothing, the verb runs it once. Every other door's button names its act too --
**Create card**, **Create issue** (**Create work item** on ADO), **Create PR**, and the close door's
**Close issue** (**Resolve work item** on ADO) -- from a `Record`
over the doors, so a door without its word does not compile (`ActionDialog.titles.test.tsx`).
`ConfirmDialog` is the shared shape for any act worth a second thought, and the only one (see "One
grammar for dialogs and row actions").
A refusal the verb stated (the bridge's `bridge.refusalExitCode`) is drawn plainly in the dialog, announced politely; a
failure -- the agent not answering, a command that failed without saying why -- keeps the error colour
(`shared/refusal.ts`, `ConfirmDialog.test.tsx`).

`cliBridge.test.ts` asserts the exact array for each, so a flag renamed in either `.ps1` fails a
Jest run rather than an `az` call. It stays the cheapest check with the bridge real: a Jest run costs nothing and does not need ADO, whereas proving the same thing end to end
needs a live agent and a Tier-1 machine.

### One grammar for dialogs and row actions

An audit of the dialogs and the row actions, from the owner's acceptance testing ("New card dialog
flow card actions etc"), converged on this:

- **A row: one exposed action, the menu for the rest.** `shared/CardActions` draws the exposed action
  as a flat button and EVERY other action in the `...` menu -- even when there is only one, so every
  row reads the same. The exposed action goes somewhere in the app (Open the card, Open the issue, Open
  the goal, Open the review, Open the resume); where the tracker has no page of ours for the thing -- an
  ADO work item or PR -- it is the tracker's page; a reminder has no page, so it is the act it exists
  for, **Archive**. The external link is LAST in the menu, behind a divider. A row's title is plain text, never a link
  or a button: opening goes through Open, and every list panel holds it (`expectListPanelShape`, [Panels and card items](#panels-and-card-items)). The trigger's name is
  `Actions for <the row's title>`. Every word, icon and tooltip comes from one vocabulary --
  [One vocabulary for row actions](#one-vocabulary-for-row-actions).
- **A card that makes something has one +.** `shared/CreateButton`: the footer's subtle **+**, and
  its words are the title of the dialog it opens. An icon-only + takes that title word for word as its
  tooltip and accessible name -- New Growth Item, New 1:1, New Reminder, Generate Review. A `labelled`
  button shows the same words beside the icon in sentence case, because a visible button reads as a
  sentence and a dialog title is title case: My Work's +, which makes an item on the tracker rather
  than a card and sits beside Active Cards' bare +, reads **New ADO item** and opens **New ADO Item**,
  or on a gh space reads **New GitHub issue** and opens **New GitHub Issue** (`NEW_TRACKER_ITEM` in
  `MyWork.tsx`; `MyWork.test.tsx` holds the pairing). It wears the subtle button's neutral colour and
  never truncates. The Cards list's + is **New card**, because its dialog has doors and every default
  door makes a card; Home's floating + is **Create**, for the same dialog on every tab.
- **Focus's filters are one bar, and no panel has a dropdown.** On an Azure DevOps Space the Focus tab
  draws the shared frame (`FocusFilterBar.tsx`), as its other tabs do (`CardFilterBar.tsx`): the search, then
  Filters with the axes `focusFilterAxes.ts` gives as data -- Type, Tracker link (a mixed Space only),
  Project, Card lane, Work state, PR role. Card lane offers every lane the Space's Board draws but Done
  (`filterLanesFor`, `legalMoves.ts`), in the Board's order and at 0 where no card is in it, as Type
  offers every type. A lane counts and keeps the cards the Board draws in it, by the Board's one
  placement rule (`laneFor`), so on an Azure DevOps Space, which draws a Backlog-state card in Active,
  choosing Active keeps it and Active's count includes it, and Active Cards' lane badge names it Active
  (by the Space's name for that lane); `?lane=Backlog` there, a lane its Board
  places no card in, reads as All (`cardChoicesOf`). The choice that filters nothing reads **All states** and **All
  roles**, never a bare "All"; its value stays `All`, which every filter rule reads (`axisOptions.ts`).
  Type, link, project and lane are the shell's card filters, which the Board reads too, and like Work
  state and PR role they are the address's (`shell/cardFilters.ts`). Every card row counts cards, Project's
  included: a project's count is what choosing it shows. Type is the exception on Focus: a type narrows
  Active Cards, My Work and PR Comments, which count different things, so no Type chip carries a number,
  All included (`countTypes: false`); the Board's Type chips, which narrow the cards alone, keep theirs. The header count on Active Cards, My Work and My Pull Requests reads "x of y"
  while narrowed (`narrowedCount`); PR Comments keeps its "N open" badge.
- **Focus opens on what is live, and the choice is the address's.** On an Azure DevOps Space My Work opens
  on **Active**, the Agile and CMMI processes' state name, and My Pull Requests on **Needs you**, first in
  the bar's PR role before Author, Reviewer and All roles. A pull request needs you when you are a reviewer who has not voted
  (not on a draft, and not once you declined it), or its author and a reviewer voted waiting for author or rejected, or the card that fetched its review
  comments has open threads; comments never fetched are not counted, and the panel says how many of yours
  that leaves out, in one quiet line (`needsYou.ts`, the rule, pinned by the table in `needsYou.test.ts`).
  Both choices live in the address as `?workState=` and `?prRole=` -- keys the Issues' never use -- and a
  default is never written, so a bare Focus link and arriving from the nav open on Active and Needs you, a
  changed choice survives a reload, and a Space switch resets them with the Issues' in one step
  (`focusChoices.ts`). No per-browser key holds them. Each default view's empty state says what it
  filtered -- **Nothing needs you right now**, **Nothing active right now** -- with how many the All choice
  holds ("2 pull requests across all roles.", "5 work items in all states.") and a small outline **Show
  all roles** / **Show all states** button that sets the bar's axis through the same address setter and
  moves the focus to the bar's Filters button (`focusFilterButton`), and under it,
  as its own paragraph (`EmptyState`'s `note`), the line naming what Needs you could not count; a project filter that empties the list first keeps the filter's own state. Fetching a pull
  request's comments, and a reply through `ReplyPR`, refetch `/prs` (the `Prs` tag). Every one of these words is in `focusWords.ts`.
- **The page's Filters button says it is one.** On Home's bar, the icon and the word **Filters**, then
  a round brand badge with the number of filters in force, drawn only when there is one. A filter counts
  when it is off its default -- the "All" of the type, link, lane and repo rows and an empty search are
  defaults, and so are the Issues tab's open issues assigned to anyone -- and only on a row the tab's
  panel draws: one per chip where the filters are axes, and `activeFilterCount` in `filterCount.ts`, the
  one rule, held as a table in `filterCount.test.ts`, where they are a slot's rows. Its accessible name is its content -- the word, the count and a word only a
  screen reader hears, `Filters 2 active` -- so it holds the visible text (WCAG 2.5.3); with nothing in
  force it is `Filters`.
- **A form dialog**: the title names the thing (title case), the house dismiss (`DialogDismiss`) top
  right, **Cancel** (secondary) and one primary named for its act: the item dialog's **Create card**,
  **Create issue** (**Create work item** on ADO), **Create PR** and **Close issue** (**Resolve work
  item** on ADO), **Save** to edit, **Generate** for the review scaffolds, **Create training** (or the
  goal or presentation chosen) for a new growth item, **Create 1:1** (**Create meeting** for another series)
  for a new meeting, **Add reminder** and **Create design note**. No form ends on **Submit**. A
  refusal stays in the dialog in the verb's words.
- **An act worth a second thought**: `shared/ConfirmDialog` and nothing else -- **Are you sure?**, the
  act as a question naming the thing (`Delete review "2026 Q3" for Acme?`), with one sentence after it
  only when the act reaches outside the thing or cannot be undone and that is not obvious, then
  **Cancel** and the act's own verb. `confirmLabel` is required, with no default, so no confirm says
  Submit, OK or Yes. Afterwards the page's existing result line (a panel's status, a
  `StatusMessage`) says what happened in the same words (`Deleted review "2026 Q3" for Acme.`).
  The dialog is named by the question and described by the act (`aria-describedby`), so a screen
  reader announces both. Where the verb is also the dismiss's name (**Close**), `confirmName` reads
  the act button with its thing ("Close issue"), starting with the visible word.
  `archiveWhat` and `archivedSentence` in `modules/ado/confirmWords.tsx` are a card's archive, shared
  by Active Cards' Archive and the board's drop on Done. `busy` holds both buttons while the verb
  runs; `message` shows a stated refusal in place, and the dialog stays open. A card's Archive is the
  exception: whatever its verb said, the dialog closes and the list's or the board's result line says
  it -- an error-tone line for a refusal.

`CardActions.test.tsx`, `ConfirmDialog.test.tsx`, `RetireGoal.test.tsx` and `MyWork.test.tsx` pin it.

### One vocabulary for row actions

The same move reads the same on every page: one word, one icon, one tooltip. `shared/CardActions.tsx`
defines each standard move once, in `ROW`, and every row's menu in the product builds its actions from
those entries -- `ROW.archive.action({ onClick })`, `ROW.external.action({ detail: "GitHub", href })`.
`CardAction.move` is required, so an action typed by hand does not compile. A detail, where the move
takes one, follows the word: **Open the note**, **Archive as shipped**, **Move to In Progress**,
**Copy reference**, **Open on Azure DevOps**. Where one row holds several of the same move -- a list of
GitHub milestones, each with its link out -- the action may also name a `subject`, which joins its
accessible name after the label and changes nothing a person sees: `ROW.external.action({ detail:
"GitHub", href, subject: m.title })` is drawn **Open on GitHub** and named "Open on GitHub: M2". An action
with no subject is named by its label alone, as before.

| Move | Word | Icon | Tooltip |
| --- | --- | --- | --- |
| `open` | Open *the thing* | `DocumentTextRegular` | Open {detail} here, in ToolKit -- inside the product, never another site |
| `archive` | Archive *(as what, where there are two)* | `ArchiveRegular` | Move it to the archive, stamped closed |
| `complete` | Complete | `CheckmarkRegular` | Mark it complete |
| `delete` | Delete *the thing* | `DeleteRegular` | Delete {detail} for good |
| `move` | Move to *where* | `ArrowRightRegular` | Move it to {detail} |
| `copy` | Copy *what* | `CopyRegular` | Copy the {detail} to the clipboard |
| `external` | Open on *the system's name* | `OpenRegular` | Open it on {detail}, outside ToolKit |

Where each one is drawn: **Open** -- the card (list and board), an issue, a design's note, spec,
document and thread, a goal, a review, the resume, a prompt, the Space you are in, a deck's page. **Archive** -- a
goal (it said Retire), a deck on this machine (its page; `deck.archived` through `Config`, the deck
file untouched), a reminder (it said Done; the verb is `Reminders <id> -Archive`), a card's Done
lane (**Archive (move to Done)**), and a hub design, **Archive as shipped** and **Archive as dropped**
(it said Drop), a review (`WorkReview <review> -Archive`; at once, no confirm), and a product design
on the Design tab, where this machine names the Space's checkout. **Complete** -- a hub design's
spec, a product design's on the same terms, and a goal that is not complete yet (row and page).
**Delete** -- a card's cover (it said Remove cover; the picture is deleted), and a review, **Delete
the review** (`WorkReview <review> -Delete`, behind `shared/ConfirmDialog` naming the range and the
Spaces). **Move to** -- a card's lanes, and a ranked row of the Backlog list in Reorder (**Move to top** and
**Move to bottom**, and the same move a place at a time, worded **Move up** and **Move down**). **Copy** -- a prompt's reference and
text. **Open on** -- every row's link out, whatever it said before (Open in ADO, Open in Azure
DevOps, Open the thread on GitHub, Its history on GitHub). The verbs behind the menus keep their
names: a goal's Archive still runs `NewGrowth -Close`, and its Complete runs `NewGrowth -Complete`.

**The order is one rule.** The row's one exposed action first, the record's own moves next, the external
link last. The last is the component's: an action built from `ROW.external` is drawn at the end of the
menu behind a divider whatever order it was given in. Where the record has no page in ToolKit -- an
Azure DevOps work item, a pull request -- the external link IS the exposed action, and the menu does
not repeat it.

**A module's own moves** are declared once, in a `defineRowMoves("<record>", { ... })` table beside the
row that draws them, and listed here. Two kinds, both named:

- **A move on one kind of record only** keeps its own word and icon (snoozing a reminder, graduating a
  design).
- **A move that is a different thing** keeps its different word even where it sounds like a vocabulary
  move, and says why in `differentMove`: retiring a Space writes its `status: archive` through
  `Config` and moves no file, so it is not an archive; removing a Space un-declares it and deletes
  nothing, so it is not a delete; closing an issue or resolving a work item happens on the tracker, and
  nothing in ToolKit completes.

| Move | Word | Icon | Kind | Where |
| --- | --- | --- | --- | --- |
| `card.createPr` | Create PR | `ArrowUploadRegular` | one record | a card, list and board |
| `card.markNotBillable` | Mark not billable | `MoneyRegular` | one record | a card |
| `card.makeBillable` | Make billable again | `MoneyRegular` | one record | a card |
| `card.planMilestone` | Plan release | `FlagRegular` | one record | a card in play or planned: a form over `Plan -Milestone` / `-Remove -Only Milestone`, the card's release line |
| `card.planSprint` | Plan sprint | `CalendarLtrRegular` | one record | a card in play or planned: a form over `Plan -Sprint` / `-Remove -Only Sprint` |
| `card.tag` | Tag | `TagRegular` | one record | a card in play or planned: a form over `Tag` / `Tag -Remove` |
| `card.remind` | Remind me about this | `AlertRegular` | one record | a card, while organize is on |
| `cover.replace` | Replace cover | `ImageEditRegular` | one record | a card's cover, on its page |
| `cover.addBefore` | Add before | `ImageAddRegular` | one record | a card's cover |
| `cover.replaceBefore` | Replace before | `ImageAddRegular` | one record | a card's cover |
| `pr.fetchComments` | Fetch PR comments | `CommentRegular` | one record | My PRs: `GetPRComments` with the row's number, `-Project` and `-Repository` (`buildPrCommentsParams`), so a boards-only first project is never read |
| `issue.makeCard` | Make a card | `DocumentAddRegular` | one record | the Issues tab, on a row whose item has no card (one that has reads `open` as **Open card**) |
| `backlog.chooseRelease` | Choose its release… | `FlagRegular` | one record | the Backlog list, on a card with no release: opens the picker under the row, `Plan -Milestone` |
| `backlog.makeCardAndChoose` | Make a card and choose its release… | `DocumentAddRegular` | one record | the Backlog list, on an issue with no card: the same picker, `NewPrompt <n> -ReadOnly` then `Plan -Milestone` |
| `issue.close` | Close issue | `CheckmarkCircleRegular` | different move: it closes the issue on GitHub | the Issues tab |
| `issue.resolve` | Resolve work item | `CheckmarkCircleRegular` | different move: it resolves the work item on Azure DevOps | the Issues tab |
| `issue.pin` | Pin on *the tracker* | `PinRegular` | one record | the Issues tab |
| `issue.unpin` | Unpin | `PinOffRegular` | one record | the Issues tab |
| `reminder.snooze` | Snooze: *when* | `SnoozeRegular` | one record | Reminders |
| `reminder.edit` | Edit | `EditRegular` | one record | Reminders |
| `meeting.edit` | Edit or send | `EditRegular` | one record | Meetings: the session page, where the notes are edited and the retro is sent |
| `deck.play` | Play | `PlayRegular` | one record | a deck, its row's menu and its page's exposed action |
| `deck.unarchive` | Unarchive | `ArchiveArrowBackRegular` | one record | a deck's page, once it is archived on this machine |
| `resume.generate` | Generate resume scaffold | `AddRegular` | one record | the resume |
| `resume.howItWorks` | How resume updates work | `InfoRegular` | one record | the resume |
| `design.graduate` | Graduate to a spec | `HatGraduationRegular` | one record | a hub design (Studio), and a product design (the Design tab) where its Space's checkout is named |
| `design.promote` | Promote | `ShareRegular` | one record | a design note's page |
| `space.enter` | Go into *the Space* | `ArrowEnterRegular` | one record | the Studio's Hub Designs rows (a note's Space) |
| `space.connect` | Connect *the Space* | `LinkRegular` | one record | the Studio's Spaces |
| `space.retire` | Retire *the Space* | `HistoryRegular` | different move: a status written through `Config`, no file moved | the Studio's Spaces |
| `space.remove` | Remove *the Space* | `SubtractCircleRegular` | different move: un-declared, nothing deleted | the Studio's Spaces |

Completing a goal is not on this list yet: a goal's row offers Open and Archive today.

**Adding to it.** A new standard move is an entry in `ROW`, a synonym list in `ROW_SYNONYMS` and a row in
the first table. A module's new move is an entry in its `defineRowMoves` table and a row in the second.
`shared/rowVocabulary.test.ts` reads every source file under `src/` and fails on an action typed by
hand; on an own move whose word is a vocabulary word, or a synonym of one (Retire, Drop, Done, Remove,
View...) without `differentMove`; on an own move wearing a vocabulary icon; on one word on two records'
tables (it belongs in the vocabulary); and on either table here disagreeing with the source. It also
runs itself over rows written wrong on purpose, so the check cannot quietly stop checking.

### Every sentence says where you are and what you are looking at

A string pass over the whole UI, in the owner's words "where are they and what are they looking at".
One test per rendered sentence: does it name the PLACE (which Space,
which tracker, which tab) and the THING (cards or issues, file or ledger)? A string that answers
with a word its tracker does not own -- "work item" or "Azure DevOps" on a gh space -- is a D-G13
defect, not a style question. What the pass settled, beside the intro lines and doors it followed:

- **The Issues tab speaks its tracker in every state.** Not set up, failed, empty, filtered: GitHub and
  issues on a gh space, Azure DevOps and ADO work items on an ADO one. The gh header with the
  assignee chip on **me** reads **Issues assigned to me**; an empty closed view says **No closed
  GitHub issues**. The row's pickup is **Make a card** on both.
- **The single dialog's pickup title names the card and its source**: **Card from a GitHub Issue**,
  **Card from an ADO Work Item**.
- **Stats' intro line names what it counts** -- "The repo's GitHub issues, counted"; the Issue Report's spinner is "Counting the GitHub issues...", not "the ledger".
- **Deploys says "No GitHub Actions runs yet"** in the house empty state.
- **The board's repo-filter note** says "no GitHub issue ... the GitHub link" on a gh space.
- **The card list is Active Cards**, the word the UI uses for a card everywhere else; the CLI's `Daily`
  dashboard keeps its own heading.
- **The settings and system surfaces.** The Environment panel names the hub and its checks
  (**Hub folder**, **Hub is writable**, **Hub git history**, **Settings files**), and its tracker tile wears the Space's tracker
  (**GitHub**, **Azure DevOps**, or **Tracker** on a Space with none);
  its **Store sync** tile is `HubSyncRow.tsx` -- under `git`, ahead and behind and **Sync the hub**, one
  fetch when the page opens; under `none`, `Off` -- and the cards that write into the
  hub share one foot line, `HubSyncLine.tsx`, through `PanelFrame`'s `footNote`, both worded by `hubSync.ts`
  (`docs/CONFIGURATION.md`, "Syncing the hub from the web app");
  its badge's sentence names the tracker too ("this Space's GitHub answered", never "az CLI, and ADO" on gh;
  `envBadge.ts`, shared with the Build card). The drawer's Configuration says "the Space you are working
  in", not "the active org"; the Space's address is the **Tracker address**, its status hint names both trackers, and sprint awareness speaks of a
  team with no sprints, not "a board with no iterations"; the add/archive row says **Archive Space** and
  its boxes say what goes in them; the restart note names **Agent port** and **Allowed page addresses**,
  not their keys. Test Health is **Test Health**, its last run names the machine and the time and no Space, and its empty lines say what is missing. The first-run banner's close button is
  named for what it hides. Read and passed as they stand: the avatar menu (Theme, Space, Settings and
  its links), the drawer's title, the Log card -- named for the `Log` verb it shows -- and the banner's
  **Get Started** (the owner's copy; the slide it sits on names the deck).

`MyWork.test.tsx` holds the Issues tab's states as a table, tracker by state, and asserts no ADO word on
gh soil; `ActionDialog.titles.test.tsx` holds the dialog's titles door by door; `envBadge.test.ts` holds the
Environment card's words by tracker, and `configLabels.test.ts` the Space's address and status.

## Panels and card items

Three words, and the code, the docs and the tests use these and no others:

| Word | Means | Lives in |
| --- | --- | --- |
| **panel** | The container on a page. A panel is one of the **kinds** -- `ListPanel` today; `StatusPanel`, `StatPanel`, `ChartPanel` and `ScenePanel` as their panels move -- each built on `PanelFrame`, the private base only the kinds wrap. Every kind has a minimum height; a list panel is exactly that height. | `src/shell/kinds/`, with the minimum heights in `src/shell/panelHeight.ts`; `src/shared/PanelFrame.tsx` |
| **card item** | One entry inside a list panel: the clamped, uniform entry `CardItem` draws from data, with no tooltip. | `src/shell/CardItem.tsx`, with its tokens (the item height, the clamp lines) in `src/shell/cardItemTokens.ts` |
| **prompt file** | The Markdown file a work item keeps in the hub, which the CLI also calls a card ([`docs/hub/cards.md`](../docs/hub/cards.md)). Active Cards shows each one **as a card item**. Where the two meet, say "prompt file" for the file and "card item" for its entry on screen. | the hub |

"Module" is neither: it already means a feature module. Titles on screen do not change -- Active Cards
is still Active Cards.

**A panel picks a kind and fills its slots.** It does not configure a general-purpose frame:

- **A panel has no way to set a height, a class or an item style.** A kind's props are an exact
  interface, so filling a slot the kind does not have -- `height`, `className`, `pageSize`, a body --
  is a compile error (`ListPanel.test.tsx` holds nine of them with `@ts-expect-error`).
- **A list panel is 600 px (`PANEL_HEIGHT_PX`): its minimum and its maximum.** `PANEL_MIN_HEIGHT_PX` in `panelHeight.ts`
  names a floor per kind and `PANEL_MAX_HEIGHT_PX` a cap for the list kind, the same figure -- on the
  4 px grid, holding four full card items under one row of filter chips with a few px to spare -- both
  applied above the two-column breakpoint (`PANEL_GRID_MIN_WIDTH_PX`, which a page's rows read
  too). The bounds are on the panel, and its row still stretches its neighbour. The
  other kinds (status, stat, chart, scene) have the floor only. The reference is the Azure DevOps
  dual-entry row -- Active Cards beside My Work: two 600 px columns 16 px apart, a 24 px header, a
  32 px foot with the pager centred in it, 12 px of padding and 12 px between the parts.
- **A short panel is half a row tall, and on a wide page short panels stack at the end.** A component
  declares it with `Panel.shortPanel = true` (`SHORT_PANEL_PROP`, `isShortPanel` in `panelHeight.ts`) and
  wears the `stat` floor, `SHORT_PANEL_HEIGHT_PX`: half of 600 px less the panels' gap, so two stacked are
  exactly one panel. The flag must sit on the component handed to the page: a `memo`, `forwardRef` or
  `lazyPart` wrapper hides it, and a wrapped panel reads as tall. Above 900 px `PageGrid` takes the short
  panels out of the order and stacks them in one slot after the tall panels, which pair first;
  below 900 px (`useWideGrid`) nothing moves, so the DOM order is the visual order at every width. On the
  System page, Overview is Environment with Log, then Test Health with Modules beside it at half height
  (Modules alone at half width, ending the page, without Test Health), and on Agents the Claude Code burn is half
  height. `shortPanels.test.tsx` holds the grid rule and `scenarios.test.tsx` the System page's cells.
- **The foot holds the bottom.** `PanelFrame` is a column whose body grows, so a panel's foot sits at
  its bottom edge however short its content is, and the empty room is between the body and the foot.
  It is one rule in the frame that every kind inherits; no divider is drawn above the foot, and no
  panel pins one of its own. Environment's version line is its foot.
- **A panel reads as named slots.** `PANEL_SLOTS` in `panelHeight.ts` names them once, in order:
  `header`, `info`, `actions`, `filters`, `body`, `foot`. On `PanelFrame` they are filled today by
  `headerLeft` (the header and its info icon), `headerRight` (the actions), `body`, and `footerLeft`,
  `footerCenter`, `footerRight` and `footNote` (the foot); a list panel's filters are the top of its
  body. `body` is a named slot like the others, and `children` is the default slot that fills it:
  pass one or the other, never both -- the types refuse both, and so does the frame when drawn. A
  kind fills the body by name: `ListPanel` hands the frame its card list.
- **What does not fit has two forms, chosen by the kind and never ad hoc.** A list panel **pages**:
  its page is sized to fit, so nothing scrolls inside it and nothing is cut off. A panel whose body
  is one block rather than items -- a set of checks, a long status body -- **scrolls** it in
  `PanelFrame`'s own `scrollable` area, the header and foot fixed. `PANEL_BODY` names each capped
  kind's form (`list: "paged"`); a kind that gains a cap gains an entry, and a typed `body` prop if
  its panels differ. No panel sets an overflow of its own.
- **`item` returns data.** `ListPanel`'s `item: (entry) => CardItemData` hands the kind an object --
  `title`, `description`, `badges`, `meta`, `thumb`, `progress`, `primary`, `menu` -- and the kind
  draws the card item. A panel cannot draw its own, so one item shape and one clamp hold by
  construction.
- **A card item: a plain title, one exposed action, the rest in the menu.** In `full` density, three
  bands: the title on one line with its status badges and the controls at the right, the description
  on two lines, and a meta band. In `compact` density, the title line and the meta band, with no
  description band. In `line` density, one band. The title is plain text, never a link; `primary` is
  the one exposed action, Open from the [row vocabulary](#one-vocabulary-for-row-actions), and every
  other action is in `menu`. Text is clamped and stays whole in the DOM; **clamped text has no
  tooltip** -- Open is how a person sees more. A badge or a short word in the meta band may carry a
  native `title` for what it stands for. A `line` item that opens nothing (a log entry) has no action.
- **Every length in an item is a token, and its height is their sum.** `src/shell/cardItemTokens.ts`
  names the outline (1), the one vertical padding (`CARD_ITEM_PADDING_Y_PX`, 12 -- Fluent's
  `tokens.spacingVerticalM`, which the styles use; a test holds the number to it), the title band
  (24), a description line (15, two of them), the meta band (16), the 8 between a full item's
  description and its meta band (`CARD_ITEM_META_GAP_PX`, a track of the item's grid, so the meta
  band has the same room under a one-line description as under two) and the 8 between a compact
  item's two bands. Each size's height is worked out from those -- 104 full, 74 compact, 28 line --
  so no fixed height can cancel a change to a padding, a band or that gap. **The space under the last band is the
  space over the first**: one padding serves both, the title's line is its band and the meta band is
  a badge's height, so there is 13 px over the title and 13 px under the badges. `CardItem.tsx`
  types no length of its own.
- **The space between items is the collection's.** A card item has no margin. A list panel draws its
  items in one `<ul role="list" class="cardList" data-card-list>`, each alone in an `<li>`, and that
  list owns the gap between them and the space over the first: `cardListGap` (8 for a full or a compact
  item, 0 for a line) and `cardListPaddingTop` in `src/shell/layoutTokens.ts`. The rule holds at every level:
  spacing comes from the wrapper's gap, never from a margin on a card item, a `PanelFrame`, a row
  or a list ([A page is rows of panels](#a-page-is-rows-of-panels)).
- **The item size is the panel's, never an item's.** `density: "full" | "compact" | "line"` is a
  prop on `ListPanel`, and the three sizes are named in `src/shell/cardItemTokens.ts`
  (`CARD_ITEM_HEIGHTS_PX`). A panel whose items never have a description -- My Work and GitHub
  Issues -- is `compact`, so no item keeps an empty two-line band; its `item` returns
  `CompactItemData`, which has no `description` field, and no item data has a `density` field. Within
  a panel every item is the same height. **The item size never moves the panel's floor**: a compact
  panel has its kind's minimum height like any other, 600 px for a list, so one with two items still
  lines up with its neighbours. The item size changes how many fit on a page, nothing else.
- **Every spacing value is a Fluent token on the 4 px grid.** In the panel layer -- the card item,
  the kinds, `PanelFrame` and `layoutTokens.ts` -- every gap, padding and margin is one of Fluent's
  spacing tokens whose length is a multiple of 4 (XS 4, S 8, M 12, L 16...), never a typed length
  and never an off-grid token (XXS 2, SNudge 6). Where a sum needs the number, it sits beside its
  token (`cardListGapPx`, `filterRowGapPx`, `CARD_ITEM_PADDING_Y_PX`) and a test holds the pair
  equal. The bands are not spacing but content sizes -- the title's line (24), a description line
  (15), a badge's height (16) -- and are not held to the grid.
- **`CardItem` is not a Fluent `Card`.** It is a plain element styled with Fluent tokens. Fluent's
  `Card` is imported by `PanelFrame`, as its outline box, and by nothing else.
- **`ListPanel` owns paging.** A panel passes `items` and nothing about pages: no page-size prop, no
  pager slot, no page state. **The page size is measured.** Once the list is laid out, the kind reads
  the room it really has -- from the list's top down to where the foot begins (`measureListRoom`,
  `src/shell/kinds/listRoom.ts`) -- and the page is `max(1, floor((room + gap) / (item + gap)))`
  (`pageSizeForRoom`, `src/shell/pageSize.ts`), with the density's derived item height and
  `cardListGap`. So whatever sits above the list takes its real height -- a status line, a second row
  of chips, a header that wrapped -- and the last item always ends above the foot: nothing scrolls
  and nothing is cut off. A `ResizeObserver` on the panel and on what sits above the list measures
  again when any of them changes size. The foot row's room is kept free while no foot is drawn, so a
  pager appearing never changes the page. The page is held as the index of its first item: when a
  resize changes the page size, the item at the top of the page stays in view.
  The same answer worked out from the tokens (`listPageSize`: the frame 117, a row of chips 26 with
  `filterRowGap` between two, a lead chart 153, a foot note 32, a status line 48) is the first
  paint's page, so nothing jumps, and the page wherever there is no layout to measure -- a narrow
  page, where a panel grows with its items, and the tests. Under a chip row the list drops its own top
  padding, so the sum takes it off the chrome there. From `listPageSize`: four full items with no chip
  row or under one, three under two chip rows or where a foot note or a status line takes room as
  well; five compact; seventeen log lines, eleven under the chart. The pager is in
  the foot's centre, drawn only when there is a second page: Previous and Next, `Page 2 of 5`, and
  the arrow keys while it has focus. The kind sends the page back to the first when a filter chip, a
  picker or the search changes, and clamps it when the list shrinks.
- **One way to filter: `filters`.** A panel that splits its items hands the kind rows of chips, each
  chip with its count; a row is one line and scrolls sideways where it cannot fit. The rows sit in
  one wrapper, a column whose gap (`filterRowGap` in `layoutTokens.ts`, Fluent's XS, 4 px) spaces them, and which owns
  the space under them (`filtersSpaceBelow`, 12 px, matching the frame's 12 px over them): a row has
  no margin, so the space between two rows is there only while both are drawn, and every row looks
  alike -- a chosen chip in a second row is drawn as one in the first. An inline subhead
  used as a split ("Design (5)") is not allowed. A choice from a longer list (a period, a tag, a
  state) is a `pickers` entry in the header, or in a row at the top of the body
  when the panel sets `controlsInBody` (the Log card).
- **One way to explain: `info`.** A sentence about what a panel holds goes behind the info icon
  beside its title. No helper sentence sits in the body.
- **The header and the foot have one order.** Header: icon, title, info; then pickers, search, the
  panel's one `action`, refresh, the count chip. Foot: `footLeft` words, the pager, the **+**
  (`create`), and a `footNote` line under them. `status` says what the last write came to;
  `loading` and the required `empty` (with `filteredEmpty` for a filter that hid everything) are the
  only other things a body can be.

### A page is rows of panels

A page's panels sit in real row elements, so a row can be selected in the browser's developer tools
with the gap that belongs to it and the panels it stretches together:

```html
<div data-page-rows>                       <!-- the page: a flex column, gap pageRowGap -->
  <div class="panelRow" data-panel-row>    <!-- a row: a grid, gap panelGap, stretch -->
    <!-- panel -->
    <!-- panel -->
  </div>
  <div class="panelRow" data-panel-row>
    <!-- panel -->
  </div>
</div>
```

- **`PageGrid` (`src/shell/cards.tsx`) is the page.** A page wraps its panels in it and declares no
  columns of its own. The panels pair two to a row, in the order given. `ModuleCardGrid`, the System
  page's cards, is a `PageGrid` with the cards' pager under it.
- **A row holds at most two panels**: side by side above 900 px (`PANEL_GRID_MIN_WIDTH_PX`), stacked
  below it, and stretched to the taller. The row element is there at every width.
- **A lone panel keeps half the width**, like every other panel. `PageGrid full` is the list
  exception -- the Backlog, Design and Docs tabs -- with one panel to a row, across the window.
- **A page that groups its panels itself passes `PanelRow`.** The Studio tab is
  `<PanelRow>` Spaces, Hub Designs `</PanelRow>` then `<PanelRow>` Prompts `</PanelRow>`. Panels beside
  a `PanelRow` pair up on either side of it. A `PanelRow` handed more than two draws further rows,
  two at a time, and one with nothing in it draws no row.
- **A card the page leaves out leaves no slot.** `null`, `false`, `undefined` and an empty list are
  dropped before pairing, and a list or a fragment of panels is laid flat, so a slot's cards pair with
  the page's own. A panel that is mounted and then draws nothing keeps its place: its neighbour stays
  where it was, at half width, and a row whose panels all drew nothing takes no room.
- **Every space is a wrapper's gap, and each is a Fluent spacing token that is a multiple of 4 px.**
  `src/shell/layoutTokens.ts` names them side by side: `pageRowGap` (the page, between rows;
  `spacingVerticalL`, 16 px), `panelGap` (a row, between its panels; `spacingHorizontalL`, 16 px),
  `cardListGap` (a list, between its items) and `filterRowGap` (a panel's filters, between chip
  rows). Nothing has a margin: not a panel, a card item, a row or a list. The cards' pager is spaced
  from the rows by a gap too.

`src/shell/pageRows.test.tsx` holds it with `expectPageRowsShape` (`src/shell/pageRowsAssert.ts`):
every panel is directly inside exactly one `[data-panel-row]`, the page holds rows and nothing else,
a row holds at most two, the page and each row wear their gap token, and no page, row, panel, list or
item has a margin. It draws the Studio page, the System page's grid and the Growth page with its
slot, and real list panels for the margins inside.

**A page's tab rows sit in one wrapper too.** `TabRows` (`src/shared/TabRows.tsx`,
`data-tab-rows`) holds Home's view strip, Team Agile's ceremony strip and the Standup panel's
Agenda and grain tabs. It owns the space: `tabRowsPadding` above and below (`controlRowsSpace`, `spacingVerticalM`, 12 px,
the same as the space under a list panel's chips) and `tabRowGap` between two rows stacked in it
(`spacingVerticalS`, 8 px), all in `src/shell/layoutTokens.ts`. A `TabList` takes no className and no style, so a tab row has no margin
of its own. `src/shared/TabRows.test.tsx` holds every `TabList` in the app to that.

**The structural test holds the panel's rules**, in two halves:

- `src/shell/kinds/panelStructure.test.ts` reads every source file and refuses: Fluent `Card`
  imported anywhere but `PanelFrame`; `PanelFrame` imported by a feature module; `ScenePanel` outside
  the Lounge; `Pagination` or `usePagination` outside `ListPanel`; and, in a file that fills a kind, a
  `height`, `min-height` or `max-height`, a `density` on an item, a px or vh length, a page size, a `Tooltip`, a link, a
  heading, a `<section>`, a `CardItem` or `CardActions` of its own, or a body handed to the kind.
- `expectListPanelShape` (`src/shell/kinds/panelShapeAssert.ts`), called from each panel's own test,
  asserts on the DOM: the root carries `data-panel-kind` and both of its kind's bounds;
  every item is a card item with the same band classes, a plain-text title, exactly one exposed action
  besides the `...` menu, and its text whole with no tooltip; no more than one page is drawn, with a
  pager exactly when there is more. It asserts that the items sit alone in the `<li>`s of one
  `ul.cardList` in the body, which wears the gap tokens, and that no item has a margin; that the
  frame's body grows so the foot is the last thing in it; the kind's bounds whatever the item size, the
  density's own height on every item, no description band on a compact item, that the body is the
  paged form with no `overflow-y` scroll on the panel, its frame, its body or an item, and that the
  chrome it drew plus its items come to no more than the panel's height.

The static half also pins the item's tokens -- each height the sum of its outline, padding and bands,
the padding equal to Fluent's token, no length typed in `CardItem.tsx`, no margin on an item or the
frame, one `<ul>` owning the gap -- the slot names, and the item sizes: the three heights, that a `density` is never set in an
item's data, that a file whose panel is `compact` gives no item a description, and that `ListPanel`
asks for one height class, its kind's, with nothing about density in it; that the list kind has both
bounds and every other kind a floor only; and that a capped kind names its form and `ListPanel`
never asks for the frame's scroll area.

**The migration's to-do is that test's named lists.** A panel not yet on its kind is on
`FRAME_NOT_YET_MOVED` (with the kind it becomes), `CARD_NOT_YET_MOVED` or `PAGER_NOT_YET_MOVED`; a
page that is not a panel -- a detail or document page, the Docs reader, the Actions forms, the
Connect, Standup and Triage pages -- is on `FRAME_EXEMPT` with its reason. Each list is held exact: a
file that moves comes off its list, and a new one cannot join quietly. On the kinds today: Active
Cards, My Work / GitHub Issues, the Log, Decks, and the Studio's Spaces, Hub Designs and Prompts. The
Environment panel wears the status kind's minimum height and is still on the frame; the one thing in
it that scrolls is its own body, pinned at the height it had while the checks are open in place. The
body keeps 2px clear on its top and sides, taken back from its margins, so a focused tile's ring, which
Fluent draws outside the tile, is not clipped while it scrolls.

## The settings drawer

**The connect wizard is a page, `/connect/:slug`** (`src/modules/ado/ConnectPage.tsx`, settings by workflow W2,
D-W12 to D-W17): four steps, each named as whose it is, over ONE verb -- `Connect <slug> -AsJson` reports the
steps and each step is the same verb with one switch through the bridge (`getConnectState` is a POST used as a
query, `connectStep` a mutation that invalidates the report, `/env` and the inventory). Step 1 says the grain: an
Azure DevOps Space is an organisation with projects inside it, a GitHub Space is one repo, no address is your
cards alone. Step 2 shows `az login` / `gh auth login` and a Check again button, never a sign-in of its own.
Step 3 lists what the address holds and writes `-Projects` (ADO) or `-Repo` (GitHub). Step 4 is the sprint
switch. A shipped demo Space's page (the Azure demo, the GitHub demo) adds Make it mine (D-W15); one that
shipped with an address and is still local (the GitHub demo) says so on step 1 and its button reads
Connect. The How do I rows, the Connect card and the connect tips (`connect-github`, `connect-azure`, the
generic one on a local Space of your own) all land here, and the drawer closes when the address changes (App.tsx). `ConnectPage.test.tsx` holds it.

**It opens with "How do I…"** (`src/shell/HowDoI.tsx`, settings by workflow), then the theme, then the
granular keys -- a descent, and the theme is the divider on purpose (D-W18; the owner: "I like you use theme as
natural divider between workflows and granular settings"): every question of
`Config/settings-workflows.json` -- imported through the `@workflows` alias, the `@consts` shape -- as a
row with the CLI's state word (`on` / `off` / `not configured`, from `GET /api/surfaces`, never
re-derived here), one sentence, and the door: **Change** opens the drawer at the entry's anchor with
the active Space filled in (`spaces.{slug}.org`), **Set it up** is a journey's door (its own page when it has one -- the connect
wizard above -- else the drawer at the journey's first key), and a sentence has no button. The tooltip
carries the key and the CLI line. The section FOLDS when the drawer opened at an anchor (D-W11), so a
deep link lands on its row; the fold is a button. The tips at the foot of Home draw from the same
list: an entry with a `tip` is offered while every surface it names reads `not configured`
(`tippableEntries`, `src/shell/settingsWorkflows.ts`). `HowDoI.test.tsx` and
`settingsWorkflows.test.ts` hold it; `tkTestToolkit -Environment` holds the other half of the parity.

**The avatar in the nav bar opens it.** `src/shell/SettingsDrawer.tsx` is the Toolkit's one settings
surface: a Fluent `OverlayDrawer` on the right at every width, so the same component reads as a
drawer on a tablet and as a blade on a desktop. The model is the wasteland's settings drawer, taken
as written wherever the reasoning carries:

- a scrim click or Escape closes it -- a settings panel never traps you;
- body scroll is locked while it is open, restoring whatever value was there. It is the real fix
  for the scrollbar-width sliver a fixed drawer otherwise leaves at its edge;
- the surface is the page's own two layers (flat base, translucent gradient) plus a left border,
  so it reads as the same room sliding open rather than a lighter panel pasted over it;
- 460px, never wider than the viewport. The wasteland's 320px holds a switch and a sentence; this
  one has to hold a label, a source badge and a control on one row.

The avatar is a real button -- focusable, `aria-label="Settings"`, `aria-expanded`, a ring while
the drawer is open -- and closing hands focus back to it (`useRestoreFocusTarget` in `App.tsx`,
`useRestoreFocusSource` in the drawer). Without that pair Escape drops focus on `<body>`.

It is a frame, not a settings framework: each section keeps owning its own storage, and this is
only where they surface.

**It opens with its settings already read.** The settings list is read through the CLI and the first
read is slow, so once `/env` has answered the shell starts each active module's `prefetch`
(`usePrefetchModules`, `src/shell/prefetchModules.ts`) -- the ado module's asks for `GET /api/config`
and `GET /api/config/schema` and nothing waits on it; a module that is off asks for nothing, and a
read that fails is silent, because the drawer shows its own error when it opens. Both reads are kept
for the session (`SESSION_CACHE`). Opening the drawer draws the stored list at once and reads it again
in the background, so a change made from the command line still shows, and a refresh that fails
leaves the stored list in place; a save still writes the re-read list straight into the store. **A
link to a setting lands on its row because the row is drawn**, not because a timer found it: the
drawer looks once it has settled, and if the row is not there yet it watches the page until it is,
for as long as the drawer stays open at that place. `SettingsDrawer.arrive.test.tsx`,
`prefetchModules.test.tsx` and `settingsStore.test.tsx` hold it.

**The Face card is NOT in it, on purpose.** The drawer holds what you *configure*; the faces are for
fun, and `FacePicker` is drawn by the Lounge (spec D-L24).

## Intro text

**A line that explains a page is `Body1` (14px) with `spacingVerticalL spacingHorizontalS` of padding
-- 1rem and 0.5rem.** The owner's rule: "the general rule is Body1 for these intro texts or
14px and same padding." Three lines are this: the one above the board's lanes (`Board.tsx`,
`barText`), the one under Home's tabs (`routes.tsx`, `explain`, one per tab), and the tips row at Home's
foot (`Tips`, `shared/Tips.tsx`, which replaced a local org's connect line). The `homeFoot` line under the
tips is the landing page's link, not an intro text.

Fluent's `Link` draws at 14px whatever the sentence around it does, so a `Caption1` intro line puts
two sizes on one row. **The size comes from the typography component, never from a number** -- `Body1`, not
`fontSize: "14px"` -- and the padding from the spacing tokens, which are exactly those values.

**A link inside a line of text is underlined at rest, in every theme; a link that stands on its own is
not.** A theme's link colour clears AA on its page (`link`, under Themes), which puts it close to the
text colour, so colour alone cannot tell a link in a sentence from the words around it (WCAG 1.4.1).
Running text -- a sentence, the tips row and the "What is ToolKit?" line at Home's foot, a help or
hint line, a `#<n>` in the standup -- draws `TextLink` (`shared/TextLink.tsx`), which is Fluent's
`Link` with `inline`. Every link in rendered markdown is a `DocLink`, which underlines every kind. A
control that is a link -- navigation, a title, a chip, a row, a button drawn `as="a"` -- keeps a plain
`Link`, underlined on hover only, as Fluent draws it; the design chip passes that hover underline
through its flex box to its words. `TextLink.test.tsx` holds both, and names every file that draws a
plain Fluent `Link` with what its links are, so a new one has to say which it is.

`Caption1` (12px) keeps the jobs it is good at: a label under a heading, a card's metadata, a pager's
words, a lane's one-line hint (indented `spacingHorizontalL` under its lane title, so it reads as a
sentence about the lane rather than a second heading).

## Themes

A theme is like a Face: not a setting to get right but a mood to pick. So there is a **flat list of
named themes**, each dark or light, and **no "Auto"** -- you choose by where you are sitting, not by
what the operating system says. (A browser that has never chosen follows the system, until it does.)

| Dark | | Light | |
| --- | --- | --- | --- |
| **Atlantis** | glass -- blue into teal | **Seaglass** | glass -- teal into lilac (the original light) |
| **Aurora** | glass -- violet and green (the original dark) | **Sunny** | glass -- warm cream, a plum accent |
| **Basement** | flat -- charcoal, one amber lamp, a mauve accent | **Office** | flat -- paper, one teal accent |

Two **kinds**, because both are wanted. *Glass* is translucent cards over a gradient and paper grain.
*Flat* is opaque cards on a plain page: functional, classic, right for a projector. Every card in the
app is `colorNeutralBackgroundAlpha` (`shared/PanelFrame.tsx`), so that one token is the whole
difference -- no component knows which kind it is in.

**Every theme keeps its own accent.** Atlantis's cyan, Sunny's plum, Basement's mauve, Office's teal: the
accent is part of the mood, and a theme is its page, its grain, its cards and its accent together.
No accent is a status colour -- not red, orange, amber, yellow or green -- because it fills every
primary button, checked switch and selected chip; Sunny's sun and Basement's lamp stay amber in the
logo alone.
The product's own accent (rose, below) is worn in exactly two places, the landing page and the
wordmark's default blob, and by no theme.

- **`shell/themeList.ts`** is the themes as data: name, mode, kind, page colour and gradient, grain,
  the logo's colour, the card, five accent colours, and `chips`. It imports nothing from Fluent, because
  `useCurrentTheme` reads it and that hook is pulled into vite-node by the deck voice-bake.
  **Adding a theme is adding a record**, and checking three things by eye: white on the primary
  button (a test holds it to AA), links on a card, and the logo's word over its face. The button's
  `brand.hover` is not chosen by eye: it is the midpoint of `brand.background` and `brand.pressed`,
  so rest, hover and pressed step darker in turn and the white label holds AA under the pointer, and
  the same test holds all three in all eight themes. A dark theme also states `brand.compoundHover`,
  the hover of a checked switch, checkbox or slider: their glyph is dark, so that hover steps lighter
  than rest, as Fluent's dark ramp does, and a test holds it; a light theme leaves it out and those
  controls take `brand.hover`. Where a dark theme's `brand.background` is too dark for a checked
  switch or checkbox, `brand.compound` is its colour at rest instead: `themeList.test.ts` holds the
  dark thumb or mark on the track, and the track on the card at every point of the page and on a
  dialog's surface, to 3:1 at rest, on hover and pressed, and fails an override where none is
  needed. Each
  value is found, not chosen -- `background`'s hue and saturation, its lightness raised a point at a
  time until both pairs pass. Where rest moves, `brand.compoundHover` moves with it and keeps the step
  it stood above rest before (its own hue and saturation, the new rest's lightness plus the old
  offset), which the test holds per theme. A dark theme's `brand.compoundPressed` is the same
  control while pressed, found from `brand.pressed` the same way: its hue and saturation, the
  lightness offset it stood from rest, raised a point at a time until both pairs pass, and no
  further, which the test holds too. Fluent's `colorCompoundBrandBackground` and its hover and
  pressed take these, and so does the compound stroke (a selected tab's indicator, a checked radio's
  ring, a mixed checkbox's border, a focused input's underline), so "on" is one accent; the primary
  button keeps `background` and `pressed`. The stroke stands on the page itself too, under a tab
  strip, and where compound misses 3:1 on a gradient stop there a dark theme states `brand.stroke`
  and `brand.strokePressed`, found the same way from compound and its pressed (Atlantis and Aurora,
  on their `#0f548c8a` stop); hover stays `brand.compoundHover`, still the lightest. The test holds
  every stroke state to 3:1 on the card, the dialog and every point of the page, a stated stroke
  in order under its hover, and a theme with no `compound` -- every light one -- on Fluent's own
  stroke. A fourth is
  held by number: `brand.foreground2` is a brand tint badge's text, and `themeList.test.ts` holds it
  to AA on the ramp's tint background in every theme. The same file snapshots every named theme --
  its record and the whole Fluent theme made of it -- against `shell/fixtures/themes-364.json`,
  the six themes and the two skins as rendered with their chip colours, so a theme changes only on
  purpose (regenerate the fixture and say so in the commit).
- **A theme's `chips`** are the colours of the filter chip's four slots (`tabColorOne` to
  `tabColorFour`; `FilterBadge`, `COMPONENTS.md`). A record declares three, its `tabColors`, and
  `defineTheme` takes slot one from `brand.foreground1`, so the default chip is the theme's
  interactive colour and cannot drift from its links and tab strip. The test holds a fifth thing by
  number: each slot clears 4.5:1 on the theme's page and card, and the four stay well apart.
- **A theme's `icon`** overrides the dots of a subtle button -- a row menu's trigger -- while it is
  hovered or held open (`colorNeutralForeground2BrandHover` and `colorNeutralForeground2BrandPressed`)
  where the brand ramp's step sits on the button's own fill. `themeList.test.ts` holds every theme to
  3:1 against `colorSubtleBackgroundHover` and `colorSubtleBackgroundPressed`; a state still under it
  is listed in the test by theme and issue, and fails once it passes, so the list only shrinks. A
  theme without `icon` keeps Fluent's derived colours.
- **A theme's `link`** overrides Fluent's link colour (`colorBrandForegroundLink`, its hover and
  pressed; selected follows rest) where the brand ramp's step misses AA on the theme's own page or
  on its card face. `themeList.test.ts` measures every link state on every point of the page -- its
  colour, each gradient stop painted over it, and an opaque card -- and on the card face
  (`colorNeutralBackground1`, which an agenda tile and a popover are drawn on, and in a dark theme
  lighter than the page), and fails on the worst one under 4.5:1. The issue popover's trigger
  wears these as any Fluent `Link` does, with no colour of its own. A card's id, which has no
  address, is not drawn as a link: its trigger takes the font and colour of the words around it,
  dotted-underlined at rest and solid on hover, with Fluent's own focus underline
  (`IssuePopover.tsx`, the `card` style). An override is found, not
  chosen: the ramp step's hue and saturation, its lightness moved a point at a time away from the
  page until the worst point passes, hover and pressed keeping their order around
  rest. A state that passes keeps the ramp's step. Seaglass's is a deep teal because its page ends
  in lilac; Aurora's and the Zen Temple skin's are light because their pages are dark.
  `theme.ts` writes them onto the Fluent theme as `toolkitChipTabColorOne` and so on, which the
  provider turns into CSS custom properties, so a chip reads its colour from whatever theme it is
  drawn under, a worn skin included.
- **`shell/theme.ts`** makes a record into a Fluent theme. Fluent derives some forty tokens from a
  sixteen-step brand ramp; overriding the five obvious ones left the rest Fluent's blue, so the ramp
  is generated from the theme's accent (`brandRamp`) and the five are set on top.
- **The surface roles** (`shell/themeRoles.ts`) are the vocabulary a page draws a surface with
  that no theme names: an index card and the stack behind it, a pressed stamp, a drop target, an undo
  countdown, a new mark, a release trophy and the progress toward it. A page names a ROLE, never a
  colour, and a role means the same thing, with the same weight, in every theme; only the hue and
  the tonal step change. No theme states one: each is derived from what a theme already has, so
  adding a theme is still adding a record.

  | Role | What it is | Light theme | Dark theme |
  | --- | --- | --- | --- |
  | `paperFace` | the card's face, and the surface most roles sit on | `colorNeutralBackground1` | the same token, dark |
  | `paperLine` | a rule on the card | `colorNeutralStroke2` | the same |
  | `paperEdge` | the stack's edge, behind the card | `colorNeutralBackground2` | the same |
  | `stampIdle` | a stamp not pressed | `colorNeutralForeground3` | the same |
  | `stampInk` | a stamp pressed: its text and border, on its fill | tone 32 (`onTint`) | tone 94 (`onTint`) |
  | `stampInkTint` | a stamp pressed: its fill | tone 88 | tone 38 |
  | `onTint` | text or a border on a tint (Material's on-container colour) | tone 32 | tone 94 |
  | `zoneRest` | a drop target with nothing dragged | `colorNeutralStroke1Pressed` | the same |
  | `zoneArmed` | a drop target while a card is dragged | `brand.foreground1` | the same |
  | `zoneHot` | the target under the pointer: its edge | `brand.foreground1` | the same |
  | `zoneHotFill` | the target under the pointer: its fill | tone 80 | tone 44 |
  | `holdSurface` | an action held for undo | `colorNeutralBackground1` (the paper face) | the same |
  | `holdCountdown` | the hold's countdown | `brand.foreground1` | the same |
  | `markNew` | a new mark: its ink, on its fill | tone 32 (`onTint`) | tone 94 (`onTint`) |
  | `markNewFill` | a new mark: its fill | tone 88 | tone 38 |
  | `trophyLocked` | a release not yet reached | `colorNeutralForeground3` | the same |
  | `trophyReached` | a release reached | gold ramp 80 | gold ramp 140 |
  | `progressTrack` | a progress bar's track | tone 88 | tone 38 |
  | `progressFill` | a progress bar's fill | `brand.foreground1` | the same |

  "Tone" is a step of the theme's TONAL ramp (`tonalRamp` in `shell/theme.ts`): a second ramp from
  the same accent, its hue and chroma at a fixed OKLCH lightness, the step's number in percent
  (`TONES`, every two from 10 to 98), with the maths in `shared/oklch.ts`, which the product's accent
  ramp uses too. The brand ramp (`brandRamp`) fixes an HSL lightness, which is not a perceived one
  -- a step of it is bright in cyan and near black in indigo -- so it stays as it was for Fluent's
  brand tokens and the roles draw from the tonal ramp. Its steps are chosen by the contrast they land
  at on the paper face, the same step for every theme of a mode: about 1.4:1 for a tint, a track and
  a new mark's fill, about 1.8:1 for the hot fill; `onTint` at least 4.5:1 on the tint and about
  the same in both modes (about 9:1). Ink on a tint is `onTint`; ink on paper is the theme's
  `brand.foreground1`. The reached gold is a step of the ramp built from `REACHED_GOLD` in
  `shell/theme.ts` (`#ca8a04`), one step per mode: 80 in a light theme, a deeper gold at about
  3.4:1 on white, and 140 in a dark one, a pale gold at about 10:1. The two modes differ in contrast
  on purpose -- the owner's pick -- and both clear the 3:1 floor for a shape. The award trophy's cup
  keeps its own gold, `TROPHY_CUP_GOLD`.
  A paper card casts Fluent's own shadows (`shadow4` at rest, `shadow28` lifted), so the shadow is
  not a role. A refused action is not a role: it is Fluent's
  error red in every theme. `theme.ts` resolves every role where a record becomes a Fluent theme and
  writes it as a token of that theme (`toolkitRoleStampInk`), as it does the chips' colours. The
  built theme is typed as Fluent's `Theme` plus every role (`ToolkitFluentTheme`), and the sources
  are a `Record` over the role names, so a role with no source does not compile.

  **A component reads a role through `roleTokens`**, as it reads Fluent's `tokens`:
  `roleTokens.stampInk` is `var(--toolkitRoleStampInk)`, the colour of whichever theme it is drawn
  under; `roleToken("stampInk")` is the bare name. Both take the typed union, so a misspelt role
  fails to compile rather than drawing nothing. A component never reads a ramp step or types a hex.
  `themeRoles.test.ts` resolves every role in all six themes and measures each against its surface
  (the paper face, or the fill an ink sits on) as log-contrast, the natural log of the WCAG ratio;
  a theme fails, naming the role and the theme, when it is more than twice or less than half the
  median theme's, or when a role is invisible in every theme. Beside parity are floors, which fail the
  same way: text at 4.5:1 (`onTint`, and so `stampInk` and `markNew`, on the tint; `holdCountdown` on
  the hold) and a shape at 3:1 (`zoneArmed`, `trophyReached`, `progressFill` on its track,
  `stampIdle`). Every role passes in all six themes, and there is no exception list.
- **A spinner's tail is the brand's foreground ink.** Fluent draws a primary `Spinner`'s moving
  tail in `colorBrandStroke1`, which misses 3:1 on the panel in several themes; `shell/spinnerTail.ts`
  is a `customStyleHooks_unstable` hook on every `FluentProvider` in `App.tsx` that draws it in
  `colorBrandForeground1` instead, so no call site changes. The track and an `inverted` Spinner keep
  Fluent's colours, and `colorBrandStroke1` itself is untouched, because Avatar, Divider, Tag and the
  theme picker read it. `spinnerTail.test.tsx` holds the tail at 3:1 on the page colour, the panel and
  the dialog surface in every theme, and that the hook reaches a Spinner under the provider.
- **No hex colour in a component.** `shell/noHexColours.test.ts` parses every `.ts` and `.tsx` under
  `src/` but the tests and `shell/theme.ts` and `shell/themeList.ts`, and fails on a hex colour in a
  string, a template or JSX text, naming the file and the line; comments are not read, so an issue
  number is not a colour. The colours already there are listed once, by file and count. The test
  holds each count to exactly what its file holds (a file off the list holds none, a count above
  its file's fails until lowered, and a file down to none leaves the list), the list's files to a
  second, frozen list (`LISTED_FILES`), and the counts' sum to `FIRST_TOTAL`, so lowering a count
  lowers that constant in the same diff. Raising a count or adding a file therefore shows as
  `FIRST_TOTAL` going up or `LISTED_FILES` growing, which review refuses: the test makes the raise
  visible, it cannot forbid an edit to itself. A new surface reads a role, a chip appearance or a
  Fluent token.
- **`shared/accent.ts`** is the product's accent, and the one place it is typed. One key colour,
  `ACCENT_KEY` (rose, `#c0285e`), is the ramp's 80, and `accentRamp` generates the other fifteen
  steps from it, dark at 10 and light at 160, in OKLCH -- no step is edited by hand; wine is its
  deep end. Where it shows reads the ramp by mode (`ACCENT_STEPS`); the landing page and the
  wordmark's default wear the dark steps: the face is the 40 (wine), the dots and links the 110, the
  call to action the key, its text the page's own ink chosen by `readableOn` (4.63:1). Change
  `ACCENT_KEY` and the landing page and the default wordmark change together, and nothing else;
  `accent.test.ts` holds the ramp's shape, that every landing accent property follows the key (it
  builds the page's properties from a cyan ramp and checks each), that no app theme wears a step of
  the ramp, and that no ramp hex is typed anywhere else in `src/`. The app's own logo wears the
  worn theme's `logo`, not this.
- **`shell/ThemePicker.tsx`** is the first section of the settings drawer -- the shell's own, above
  the modules'. **Choosing is the preview**: it applies at once and there is nothing to save. A theme
  is this browser's preference (`localStorage["toolkit-theme"]`, the theme's id), never config, so
  it is outside the drawer's batched Save and never reports "unsaved". A browser that refuses
  storage (a private window with site data blocked) still takes the choice: it holds for the
  session and is gone on reload. The old values `dark` and
  `light` still mean Aurora and Seaglass.
- `useWornTheme()` is what a chart, a face, a card -- ANY consumer -- reads: `theme` (`"dark" |
  "light"`), `active` (the theme record actually on screen: the chosen theme, or the worn skin's own
  record while a grant is on) and `setThemeId`. `useCurrentTheme()` is the store's own hook, the
  chosen theme with no skin over it; only the ThemePicker, the avatar menu and `useWornTheme` call
  it, and `hooks/useWornTheme.test.ts` fails any other caller -- the skin owns the palette
  everywhere (D-L22; the face picker under a skin was the first drift). The deck stage is
  always dark and asks for its theme by name.

## The shell's frame

- **Landmarks.** `<header>`, `<nav aria-label="Main">`, `<main id="main">`, and a **Skip to content**
  link that is the first Tab stop on every page.
- **One element per nav item**: a Fluent `Button as="a"` with `aria-current="page"` -- one tab stop,
  not a `Button` inside a `Link`. A plain click routes in place; a modified click
  opens a tab, as a link should. The same shape holds wherever a button goes somewhere: the page for an
  address nothing answers to has **Go to Home** as that one element (`ShellStates.tsx`), and each run on the
  Build panel opens from a `Button as="a"` of its own (`Dashboard.tsx`), never a button inside a link.
  The current page's tab and the Space pill keep a 1px edge in `colorCompoundBrandStroke` (hover and
  pressed in its own steps) beside the fill, through `currentEdge.ts`; the border is the one a primary
  button already has, transparent at rest, so nothing shifts. `themeList.test.ts` holds each stroke at 3:1
  on every dark theme's page.
- **Home is the Space anchor, not a tab**: `SpaceAnchor.tsx` draws the core module's first
  nav entry (`moduleNavSplit` in the registry) as one pill after the wordmark -- a home icon and the
  Space's display name, else its slug, else `Home` -- that goes Home and wears the tabs' active
  treatment there, with `name · slug · address` in its tooltip and the face truncated on a phone. A
  1px rule in the theme's stroke follows it, then the engineer's tabs; the data model still lists Home.
- **A title per page**, from the nav entry that owns the path: `Daily · ToolKit`. A path with no
  entry is just `ToolKit`.
- **The header holds what is true on every page** -- brand, org, nav, you; no pager. No page has one for its cards. System's cards sit under in-page tabs,
  **Overview** (`/system`) and **Agents** (`/system/agents`): `SYSTEM_TABS` in the registry, grouped by
  `moduleSystemTabs`, each tab an address and showing all of its cards. The strip is placed as Team
  Agile's is, in a `TabRows` above the cards, and with fewer than two tabs there is no strip. Home has
  named tabs too (below).
- **Home is named tabs -- Focus | Board | Sprint | Actions** on an Azure DevOps Space, and on a
  GitHub space the strip wears that tracker's words and its own order: **Issues | Board | Backlog |
  Stats | Design | Docs** (Sprint is an ADO word; the issues come first because the board ceremony is optional on a
  GitHub space, so the issues are what the space is for). `HOME_TABS` in the registry is the
  list, and `homeTabLabel` and `homeTabOrder` decide the word and the order; ids never change. A home
  card belongs to ONE tab, by declaration: `homeTabs` on `ToolkitModule` (cards with no tab, from
  `homeCards`, land on Focus), grouped by `moduleHomeTabs` in the tracker's order, and the ADO
  module's membership is `homeTabPlan` in `modules/ado/homeTabs.ts` -- data, pinned by a
  tier-by-status table; a gh space plans status on the Board, the issue list on Issues and the Report
  on Stats, and no ADO card or word crosses in; its Board tab always draws the BOARD, and there is no
  list view on gh (`homeViewFor`, beside the `local` rule: the list reads worse than the board).
  **Each tab is an address** -- `/`, `/board`, `/backlog`, `/sprint`, `/actions`, `/design`, `/docs` -- so a
  tab can be linked and Back walks between them; there is no memory of the last tab. **`/` is the
  strip's first tab**: on a GitHub space Home lands on the Issues, and the Board keeps `/board`;
  everywhere else `/` is Focus.
- **The Issues tab reads the whole ledger**: six groups in the page's Filters panel (next bullet), each
  one control -- **Status** `[all issues] [open] [closed]`, **Assignee** `[assigned to all] [me]`,
  **Model** `[all] [opus] [fable] [sonnet]`, **Type**, **Priority** and **Milestone**. Status and
  assignee are asked of the agent (`GET /api/work-items?state=&all=`, the path from `issueAxes.ts`); the
  other four and the search filter the answered list in the browser, so they never refetch. The Priority choices (`SEV_AXIS_LABEL`; the address parameter stays `?sev=`) are the ceremony's names in its order (`/env`'s `triageSeverities`, through `useSeverityNames()` in `severityNames.ts`; the shipped `p1` to `p4` for an older agent), the issue page's badge and picker and My Work's badges read the same list, and each is coloured by rank (`severityNames.ts`, the one rule the Issue Report's tiles draw by too). An address naming a severity the list lacks reads as any priority. The default
  is open, assigned to all -- and **closed or all issues is the opt-in** that pulls the closed ones. The
  Model chips are the worker labels the list carries -- the agent reads a worker from a label whose
  description starts `Routed to`, so a fourth is a label away -- with opus, fable, sonnet first in that
  order; a worker the list no longer carries reads as all. Every row wears its worker's label and, when
  closed, `closed <date>`; closed rows sort after open ones, newest-closed first, and open the reading
  room like any other. `MyWork.test.tsx`, "the Issues tab's chip groups".
- **A GitHub Space's page leads with a search bar, and the filters open in a card beside it.** The
  bar belongs to the PAGE (`filterControl(env, tab)` in `homeTabs.ts` says `bar` on every tab of every
  Space, and nothing until `/env` answers, so nothing is drawn and then replaced;
  `PageFilterBar.tsx` draws it on a GitHub Space): above the tab strip, left-aligned to the content's edge, on every tab,
  in place of the top-right funnel. It is the shared frame, `FilterBar` ([`COMPONENTS.md`](COMPONENTS.md#filterbar)):
  a 360 px search, a secondary **Filters** button with its count and a chevron, the active choices as
  dismissible chips with **Clear all**, and the panel, a card under the toolbar that pushes the tabs and
  the list down. What it holds is the tab's, by `drawerSections(env, tab)` -- the SECTIONS, named for the
  drawer that held them first: a section shows only where it reaches a card. **The count on Filters is the choices off
  their default** -- the one rule, `activeFilterCount`, with `searchOnToolbar`: the search sits on the
  toolbar showing its own words, so it is neither a chip nor counted. Clear all still empties it, and
  is offered while only the search holds words.
  - **Issues** gets the whole design. Its filters are AXES, data (`issueFilterAxes.ts`): key, label,
    choices, default and a count, or none for status and assignee, whose chips carry no count because
    only the answer to the one asked is held. The frame draws them as labelled radio groups, works out
    the chips (`bug ×`, `p2 ×`) and the count from the choices, and leaves the defaults out. While
    the list is narrowed in the browser its header count reads **"11 of 154"** (`narrowedCount`), the
    second number what the agent's query returned.
  - **Board** is the bar an Azure DevOps Space's Board has (`CardFilterBar.tsx`): the card filters as
    axes -- Type, Tracker link (a mixed Space only), Card lane (Backlog first, at 0 while nothing is planned); no Project -- with their chips, Clear all
    and every choice in the address (`src/shell/cardFilters.ts`). Its search hint is `CARD_SEARCH_HINT`
    (`axisOptions.ts`), the one constant every bar over the cards reads.
  - **Design and Docs** each have one axis of the bar (`docFilterAxes.ts`) -- Design's **Kind**, Docs'
    **Folder** -- a labelled row of the panel's grid like every other tab's, each with its own search and
    its count less the search. They have no chips or "x of y" yet (`chips={false}` keeps the toolbar
    clear); each gets those on a card of its own.
  - **Stats** keeps the bar, with Filters disabled but focusable and the "No filters on this tab"
    tooltip, and the search box disabled with the same words as its placeholder: Stats has nothing to
    search, so the box takes no words.

  **The address is the one source of the Issues' choices**: `?state=closed&kind=bug&q=auth`, read and
  written by `useUrlFilters` (`src/shared/useUrlFilters.ts`) through `useIssueChoices`. A default is
  never written. On an axis with a fixed list of choices (status, assignee, type, severity), a value
  that is not a choice is ignored and read as the default, and dropped the next time the choices are
  written; worker and milestone, whose choices come from the list itself, keep a value until it is
  cleared. An axis change **pushes** a history entry; the search **replaces** the current entry and
  adds none, so typing never grows the history and Back steps through real filter changes. The box is
  local state (`useSearchInput`), the list filters on `useDeferredValue` of the address's words, and the
  box takes the address's words back only on Back, Forward or a reset. Whether the panel is open is the
  frame's own state, never the address's. Only status and assignee reach the agent, as one stable
  `queryArg` object -- the same reference while only the browser-side axes or the search change -- so
  each combination is one cache entry. The choices travel with the tab strip on a GitHub Space, and a
  successful Space switch resets them in place, so one Space's filter never narrows the next. The
  per-browser keys the choices had before (`ado.issues.*`) are no longer read.
  **The list still says what is set** in one line under its header (`issueFilterSummary`:
  `open issues · assigned to all · p2`). **Search includes the Issues**: on that tab the box reads
  "Issue number, title or label", a number is that issue only (`12`, with or without its `#`, never 112 -- an id is not a
  substring), and words match the title, the labels, the worker and the milestone in any order
  (`issueMatches`). The shell's lane and repo filters are card filters with no control on the Issues
  tab, so they do not reach the GitHub list: a lane chosen on the Board cannot silently empty the
  Issues. An Azure DevOps Space's tabs lead with the same bar over their own axes: Focus's
  (`FocusFilterBar.tsx`), and the card filters on the Board, Sprint and Actions -- and a local Space's
  Board -- (`CardFilterBar.tsx`), every choice in the address (`shell/cardFilters.ts`); the Board's bar
  adds its own Release, Sprint and Tag, which every other tab ignores. A value the Space
  cannot name reads as All (`cardChoicesOf`), and Clear all clears the tab's own choices: on the Board it
  leaves Focus's `?workState=` and `?prRole=` in the address, and on Focus the Board's `?release=`,
  `?sprint=` and `?tag=` (`SHARED_CARD_URL_AXES` against `BOARD_URL_AXES`).
  `PageFilterBar.test.tsx`, `FilterBar.test.tsx`, `useUrlFilters.test.tsx`, `filterAxes.test.ts`,
  `routes.slot.test.tsx` ("the GitHub Space's search-and-filters bar", "the Azure DevOps Space's filter control"), `Board.planFilters.test.tsx`, `cardFilters.test.tsx`, `homeTabs.test.ts`
  ("drawerSections", "filterControl"), `MyWork.test.tsx` ("the Issues filters, in the bar").
- **An issue can be pinned -- the tracker's own pin.** The row reads `pinned` from
  `GET /api/work-items` (GitHub's `isPinned`), so a pin set on github.com or on the other machine shows
  here, and "stays pinned" needs no store of ours. Pinned rows sort first **within what the chips
  show** (`pinnedFirst` in `issueAxes.ts`, applied after the filters: a pinned issue routed to Opus is
  not under Sonnet). A pinned row wears a pin and **Pinned on GitHub** where a closed row wears its
  date -- the tracker's NAME from `trackerName` (`TrackerBadge.tsx`), never a literal, so a second
  tracker with a pin would say its own. The row's menu reads **Pin on GitHub** or **Unpin**, before the
  external link, through `POST /api/cmd/EditItem` (`-Pin` / `-Unpin`, `buildEditWorkItemParams`), which
  invalidates the list; a closed issue still pinned keeps its Unpin. A refusal -- GitHub's fourth pin
  among them -- is the verb's own sentence in the card's toast slot; nothing in the row moves or grows
  while the write runs, the refetch is what moves it. The reading room says **Pinned on GitHub** beside
  the state and carries the same Pin / Unpin in its header controls. An ADO row has no pin.
  `MyWork.test.tsx`, "a pinned issue"; `IssueDetailPage.test.tsx`.
- **A row whose item already has a card says so.** My Work on Azure DevOps and the Issues tab on a
  GitHub Space read the card list the app already holds (`useGetStatusQuery`, the cached
  `GET /api/status` Active Cards uses -- no new fetch). A row whose item has a card wears a **card**
  chip beside its type badge -- the shared badge, outline and informative, the tracker chip's family,
  with Open card's document icon before the word (decorative, so it does not read as a second type
  badge), its title naming the card's file -- and its menu's **Make a card** becomes **Open card**, which opens
  the card's page (`cardPath`, as Active Cards does); a row with no card keeps Make a card, and the
  primary action does not change. The match is **by id** (`cardForItem.ts`): the card's `id` as the
  agent read it from the FILENAME with the one card-id rule, so a type prefix (`Task1410-`, `US-144-`)
  is not part of it, card 1410 is not row 141 and card 141 is not row 1410, and a number in a slug or a
  title matches nothing. On Azure DevOps the id is the whole match. **On a GitHub Space the repo must
  match too**, because one Space may read several repos and owner/a#12 is not owner/b#12: the card's
  issue URL (its own link) must name the row's owner/repo, compared ignoring case. A GitHub card with no
  issue URL matches nothing: `NewPrompt` always writes the URL, so only a hand-written card misses the
  chip, and its row's Make a card still returns it.
  The cards that count are the ones `/api/status` serves, the Space's `current/` and `backlog/` -- a
  planned card is still the item's record, and on a GitHub Space it is where a new card lands -- never an
  archived one; where two share an id, the one in `current/` wins over a backlog copy. One table pins it, `src/modules/ado/fixtures/card-for-item.json`:
  `cardForItem.test.ts` row by row, and `MyWork.test.tsx` ("a row whose item has a card") drawn as rows.
- **A card whose issue is pinned says so on the Board.** The agent serves `pinned`
  on the card (`GET /api/status`, GitHub Space at Tier 1 only); the Board's card face wears the pin and
  **Pinned on GitHub** (the name from `trackerName()`) in its meta line, so the card keeps its box, and
  `byLane` puts pinned cards first within a lane, each group in the order it had. Read only: Pin and
  Unpin stay on the Issues row and the reading room, and an `EditItem` that pins or unpins
  invalidates the `Status` tag so the cards refetch. A pinned issue with no card stays on the Issues
  tab. `Board.pinned.test.tsx`, `api.ado.tags.test.ts`.
- **The Board's and the Design tab's intro sentences name what they are.** The Board says
  "ToolKit cards move by themselves: ..." on every Space and, on a tracker Space, ends with where a card
  comes from ("An issue gets a card from the Issues tab: Make a card."; Azure DevOps: "A work item gets a
  card from the Focus tab: Make a card."). A GitHub Space's intro lines are functions of the tracker's
  name (`ghExplain.ts`), so the Design and Docs lines' "GitHub" is read from the Space, not typed.
- **Stats has a GitHub milestones card on a GitHub Space**: `MilestonesCard.tsx`, beside
  the Issue Report and before Deploys in `homeTabPlan`'s GitHub branch at Tier 1, so an ADO or local
  Space never mounts it and nothing fetches `GET /api/milestones` there. It draws the **GitHub
  milestones panel**, `MilestonesPanel.tsx` -- ONE panel, which Team Agile's Releases tab draws too
  (#321), so a milestone reads the same in both places; the module imports the core's panel and the core
  imports nothing of the module. A compact `ListPanel`: a lead tile row -- reached, in flight, issues left
  -- then one card item per milestone from the one mapping, `milestoneItem`: the title, a stage badge
  (`in flight`, `reached`, `not reached`, `no issues yet`, and `awarded` with a trophy in `trophyReached` where Team
  Agile answers the panel's `stageOf`), a bar of closed over total in the release roles
  (`progress.tone: "release"`, `progressTrack` and `progressFill`), `GitHub milestone`, the due day, the
  state words, and Open on GitHub, its one action. Titled `GitHub milestones`, never a release. The rules
  are pure, in `milestones.ts`: `orderMilestones` (in flight most complete first, then reached -- still
  open on GitHub first, then newest closed -- then not reached, closed on GitHub with issues open, newest closed first, then
  empty), `milestoneStateWords` ("reached, not closed",
  `closed <day>`), `dayWords` and `countWords`. No milestones is the shared empty state, saying they are
  made on GitHub. Its read and the Releases tab's provide ONE tag, the core's `MILESTONES_TAG`
  (`milestones.ts`, a plain string the module reads without importing anything else of the core's
  pages): each page's Refresh -- a mutation asking `?refresh=1`, past the agent's one kept read -- and
  every write that can move an issue between milestones (NewItem, EditItem, CloseItem, Route) invalidate
  it, so the two pages refetch together (`solitaireAgile/api.milestonesTag.test.ts`). A Refresh whose
  answer says it could not read shows the error with its reason, not the kept rows. Each row's link is
  `ROW.external` with the milestone as its `subject`: named "Open on GitHub: M2". `MilestonesCard.test.tsx` pins
  the order, the tiles and the sentence against this repo's own seven; `MilestonesPanel.shared.test.tsx`
  holds the card and the tab to one panel over `Tests/fixtures/rituals/milestones.json`.
- **A GitHub Space has a Design tab** (Studio S2, D-S11): `design` in `HOME_TABS`, filled
  only by `homeTabPlan`'s GitHub branch at Tier 1, so an ADO or local Space never shows it -- no flag,
  it is the core's tab. `DesignList.tsx` lists `GET /api/design` in the agent's order, the repo's
  `design/` then `spec/`: each row the house row (title as text, **Open the document** exposed, the menu
  holding *Open the thread* when the file names one and then *Open on GitHub*), with the frontmatter
  description, the folder and the thread's `#n`. `/design/:folder/:name` is `DesignDocPage.tsx`, the
  house reading page -- `PanelFrame`, `DetailHeader` and ONE `MarkdownViewer`
  holding the document and then its thread (`designDocument`, reusing the issue page's
  `issueDocument` over `GET /api/issue/{n}`). The thread is read only when it lives in the Space's own
  repo -- the issue route resolves its repo among the Space's, so another repo's would be the wrong
  issue -- and is linked from the header either way. `DesignList.test.tsx` pins both. The room hands
  the viewer the document's place in the repo (`repoLinkBase`), so a spec's link to its design note
  opens the note here -- the same resolver the Docs tab uses, below.
- **A card and its design, both ways** (the Toolkit card's C3; `DesignBindings.tsx`). The card page
  draws the card's `design` -- the agent's parse of its `> Design:` line, the id resolved -- as a chip under
  the file path: the short id and the title, the design's state badge when the agent read it, and a click
  into the design's reading room (`/studio/design/<path>` for a hub design, `/design/<folder>/<name>` for a
  repo's). Unresolved, it is the line as last written: the short id and the title, a GitHub link opening
  github.com, the tooltip saying it was not read. A hand-written `> Spec:` line shows its title and its words,
  with no id. A design row on the Design tab ends with `BoundCards`: `N cards`, each
  card's id and state, a click opening the card when it is in the Space you are in and not archived,
  another Space's named with its slug in brackets. Hub Designs is a list panel, so its card item says
  `N cards` in the meta band and opens each card that can be opened from its `...` menu, by the same rule. Nothing reads the line here; the agent serves it parsed.
  `DesignBindings.test.tsx` pins the rooms, the words, the chip and the cards.
- **A GitHub Space has a Docs tab, last** (D-S12): `docs` in `HOME_TABS`, filled by
  `homeTabPlan`'s GitHub branch at Tier 1 beside Design -- the same gate, so Tier 2, an ADO and a
  local Space never show it. `DocsLanding.tsx` is the tab: the house detail page -- `PanelFrame`, the
  README's title on the left (the repository is the first row of the table at the top of the README), Refresh then **Open on GitHub** last on the right, ONE
  `MarkdownViewer` holding `README.md` -- with everything under `docs/` folded above the text
  (`DocsTree`, a `<details>`, closed, so nothing moves until it is asked for). `/docs/*` is
  `DocsDocPage.tsx`, one document's room, its repo path after the prefix (`/docs/docs/CLI.md`); the
  same frame with `DetailHeader`, so the File line holds the document's path on this machine where the Space's checkout is ready here and holds it (the agent's `file_path`), else its link. Between documents the room keeps the one it has until the next
  arrives, then swaps the text in place -- no spinner, no jump -- and starts at the top unless the
  address carries an anchor. Known gap: [The Docs tab reads one repository, and only reads](../docs/KNOWN-GAPS.md#the-docs-tab-reads-one-repository-and-only-reads).
- **Where a link in a repo's document goes is decided ONCE**, in `shared/docLinks.ts`, used by
  the shared viewer's `a` and `img` (`shared/DocLink.tsx`). A page that mounts the viewer for a repo
  file passes `links` -- a `DocLinkBase`: the document's own repo path and three answers about a repo
  path (`roomFor`, `assetFor`, `outside`), built by `repoLinkBase` in `modules/ado/docRooms.ts`.
  Then: a relative `.md` link with a room opens it in the app, its `#anchor` kept (`room`); a
  `#anchor` scrolls this page (`anchor`); an absolute link leaves in a new tab, as ever, and so does
  a relative link to a repo file with no room (`AGENTS.md`, `VERIFY.md`) -- on github.com, with a
  hover title that says it is not one of the documents this room reads (`out`). A relative image -- an `<img src>`, and each candidate of a `<picture>` `<source srcset>` -- is
  served from `/api/docs/asset/<path>` wherever the repository keeps it (a root path `/x.png` is
  the repository root; one that climbs out of the repository is never asked for), and from
  github.com's raw view only when the path rule refuses its name. Given `issues` (the agent's
  `DocDetail.issues`), the base also opens an issue of the repository in its room
  (`issueRoomPath`), and the viewer adds `remarkIssueLinks` (`shared/issueLinks.ts`, through
  `markdownPluginsWithIssues`) so a `#N` in the prose is that link -- never inside a code span, a
  code block or a link's own text. Which paths are docs is the contract's (`consts.json` `docs`, `DOCS` in
  `shell/consts.ts`), held to the agent's rule by the shared table `Tests/fixtures/docs/paths.json`.
  With `links` given, every heading wears the id **github.com** gives it (`githubSlug`,
  `headingIdsOf` in `prepareMarkdown.ts`: punctuation dropped, spaces to hyphens, a repeat `-1`), so
  the anchors the docs were written with land; a card keeps the house's ids. With no `links` -- a
  card, an issue -- a link behaves as it always did, except that a `#anchor` now scrolls instead of
  opening a tab. `docLinks.test.ts`, `DocLink.test.tsx`, `docRooms.test.ts`, `DocsLanding.test.tsx`
  and `prepareMarkdown.test.ts` ("GitHub's heading ids") pin it.
- **An issue gets the reading room**: on a gh space an Issues row's one exposed action,
  **Open the issue**, goes to `/issue/:num` (repo hint riding along). The row is the house row:
  the title is text, not a link, and the menu holds Make a card, Close issue, the pin
  (Pin on GitHub / Unpin) and then Open on GitHub -- consistency over the shortcut a linked title would be. An ADO row, with no
  reading room, still exposes Open in ADO. The page shows the body, the thread under it, then
  the timeline's high signal (commits, the linked PR, cross-refs) from `GET /api/issue/{number}`. **It is the
  house reading page, not a page of its own**: `PanelFrame`, `DetailHeader` and the title
  (badges and the issue's link under it, through `FilePath`, the line every detail page carries) on
  the left, every control on the right and compact as the 1:1 page's are -- severity, then Close
  issue and Pin / Unpin as icons with a title, Make a card the one with words, then Refresh, then Open on GitHub last -- and ONE `MarkdownViewer` holding body, thread and timeline as one document
  (`issueDocument`), so the page has one zoom, one "On this page" top right, one Top. Read, then act, one place: Make a card and
  Close issue open the same ActionDialog the rows use, so the bridge stays the one writer; Open on
  GitHub stays the escape hatch, never the requirement. An ADO space never links in -- the route answers
  `supported: false` and the page says so. **An empty tab is absent**, and **fewer than two tabs is no strip**: an
  archived org's retrospective is all Focus, a `local` org has only the Board (Sprint follows Azure DevOps),
  and an address for a tab Home lacks goes to `/`. Under the strip, each tab has one line saying what it
  is for; on Focus the line ends with **New card**, which is also in Active Cards' footer. The
  search-and-filters bar's Filters button is enabled only on a tab that holds a card its filters reach
  (`homeTabs.ts`'s `drawerSections(...).length > 0`, over the same plan that decides which
  cards are on the tab) -- Focus and the Board, and on a GitHub space also Issues, since that is where
  My Work lives there; Sprint and Actions hold no card the filters change, so there it is disabled, with
  its tooltip, and the bar stays so nothing moves between tabs (above).
- **The tab names the page; the page says what it holds.** The Daily tab's page is `/daily` and is
  headed "Daily Activity" -- the page is a record of activity, not a day; `/billing` redirects to
  it. The subtitle carries the one rule true of every hub -- the cards'
  dates decide -- and the sentence under the week (`billingNote`) carries what is conditional on the
  week that was built: whether git enriched it, and which cards were left off. A CLI instruction in
  the GUI uses the machine's prefix (`env.cliPrefix`). The week is a stepper -- *Earlier week*, a
  label, *Later week* -- that opens on "This week" and steps back a week at a time ("Last week",
  then "Week of 19 Oct"); *Later week* is disabled on this week. This week and last week ask the
  route `week=current|last`, so the script works them out; two or more back, the page sends that
  week's Monday to Friday as `since`/`until`, worked out in local time (`billingWeek.ts`, with a
  Sunday belonging to the week before, as the script has it). The CLI's `Daily -Since -Until` prints
  the same week's copy text.

## The avatar menu, and arriving at a setting

The avatar is "me and my settings": a menu (`shell/AvatarMenu.tsx`) rather than one long drawer to
hunt through -- in the owner's words, *"find a way to get the user there when they want to make a change."*

- **The button says what it shows.** It draws the initials of the display name `/env` sends
  (`displayName`: `branchUser`, else the local part of the email, else the agent's fallback), by
  Fluent's own rule: an aside in brackets and punctuation are left out, a name of four or more
  words gives one letter, and an all-digit name or one in a script Fluent draws no initials for
  (Japanese, Korean, Arabic) gives the person icon. Its accessible name starts with what is drawn
  -- `EU: Example User, you and your settings`, with `, 2 unsaved changes` after it while the
  drawer holds unsaved changes -- so a person who reads it aloud ("click EU") reaches it (WCAG
  2.5.3, Label in Name). Where the icon is drawn it is named `You and your settings`. The avatar
  is composed from Fluent's own hooks (`useAvatar_unstable`), and the name is built from the
  initials in that same state (`accountButtonLabel`), so the two never differ;
  `AvatarMenu.name.test.tsx` holds each state.
- **What changes often happens in the menu** and never opens the drawer: **Theme** (a submenu that
  stays open, so you can try one after another with the page changing behind it) and
  **Space** (shown when there is more than one). Up to `SPACE_QUICK_MENU_THRESHOLD` (8, in
  `shell/SpaceQuickMenu.tsx`) Spaces it is a plain submenu; past it, the same entry opens a **quick
  menu** -- the searchable switcher of GitHub's branch picker and Slack's workspace list. The
  box takes the focus and narrows by display name or slug (case-insensitive, anywhere in it); with
  nothing typed it shows the active Space first, checked, then the rest in declaration order, capped
  at the threshold, and **View all** at the foot lists every Space in the same box. Up/Down move the
  highlight, Enter or a click switches through the same call as the submenu, Escape closes it and
  hands focus back to the Space entry. The panel's width and the list's height are fixed (the list
  scrolls), so nothing moves as you type, and an empty result says `No Space matches '<text>'` in the
  list's place. It is ARIA's combobox-with-listbox: the box keeps the focus and points at the
  highlighted row with `aria-activedescendant`. No recency: the order is the config's.
- **Everything else is a destination.** A module lists places in its settings a person might want to
  go -- `settingsLinks: () => [{ label, anchor }]` on `ToolkitModule`, gated by its flag like
  everything else -- and its section marks the matching element `data-settings-anchor="<anchor>"`.
  The shell names no setting. The ADO core lists *This organisation*, *Modules* and *Shortcuts*;
  every row is also marked with its own config key.
- **`useOpenSettings()`** (from `shell/cards`) gives any page that REPORTS a setting the way to the
  place that changes it: `openSettings(anchor?)`. The Environment panel's tiles use it -- Identity to
  your email, Hub folder to the hub folder setting, a module's tile to its switch. The same one
  parameter opens the drawer on a How do I… question: `howDoIAnchor(<entry id>)`
  (`shell/settingsWorkflows.ts`) is the anchor every question's row is marked with, and the section
  arrives unfolded at it rather than folded, as it does for a key (the Teams messages tile uses it). "That page is switched off" uses it to land on
  that module's switch. The drawer scrolls the place to the top, puts focus in its first control,
  and washes it with the accent for a moment (`prefers-reduced-motion` respected). Rows come from a
  query, so it looks for the place for three seconds and then stays quietly at the top: an anchor
  nobody marks is not an error.
- The unsaved dot and count stay on the avatar, and Escape from the drawer returns focus to it.
- **What's new** closes the Settings group, after **All settings**, in every configuration: it is
  core, with no feature flag. It opens the release notes (below).

### What's new

A dialog titled `What's new in <version>` -- the running version, `consts.json`'s `version` -- holding that
version's section of the packaged `CHANGELOG.md`: its lines under the section's own headings (Added,
Changed, Fixed, Removed), in the file's order, their inline markdown (code, bold, links) drawn by
`shared/MarkdownBlock.tsx`. It opens on its own once per version per browser and from the menu item
at any time. It reads only the packaged file and the running version: no agent, no request.

- **The file is read at build time**, as `consts.json` is: the `@changelog` alias
  (`vite.config.ts`, with `?raw`; `jest.config.mjs`, a stub that reads the real file; and an ambient
  module in `vite-env.d.ts`) resolves `CHANGELOG.md` at the package root, `shell/changelog.ts` is
  the one module that imports it, and `shell/changelogParse.ts` (pure) turns it into releases.
  `web/Dockerfile` copies the file in beside `consts.json`, and `tests/viteconfig.mjs` fails a
  build alias outside `web/` the image does not copy.
- **Once per version.** The mark is one version string in `localStorage` under `WHATS_NEW_SEEN_KEY`
  (`p20.whatsNew.seen`), written when the dialog opens. A browser with no mark gets the running
  version alone; one that skipped released versions gets each section, newest first, with the running
  version in the title. A running version with no `## [x.y.z]` section (an unreleased build) never
  opens it on its own and writes no mark. Storage that throws falls back to the page's memory, so
  the dialog does not loop within a session.
- **Menu item on an unreleased build** shows the newest released section, titled with its own version.
- **No bytes until needed.** The changelog and the markdown stack are two chunks of their own, and a
  page load on a version already shown fetches neither; only a new version, or the menu item, does.

## What the shell says for itself

Two sentences no module can say, both in `src/shell/ShellStates.tsx`, where a blank page would
otherwise be.

Before either, the first load draws `src/shell/BootSpinner.tsx`: a progressbar named "Loading toolkit...", so
a screen reader says what the page is waiting for.

**The agent is not there.** The shell polls `GET /api/health` -- every 15s, every 4s while it fails.
If `/env` has never loaded, the routes are replaced by one panel: what is wrong, the command that
fixes it, and "this page fills in by itself", which it does, with no reload. If the agent is lost
mid-session, a banner sits over the last-known page and says nothing can be saved. The command is
`{prefix}Agent`, and the prefix is the last `cliPrefix` that `/env` served, remembered in
`localStorage` -- config comes from the agent, which is the thing that is down. A browser that never
heard one names the verb and points at the quick start. **A card must still tell a failed load from
an empty answer**: Daily said "No billing activity found" for a week it had not read.

**Sign in to Azure DevOps.** A third thing the shell says for itself, drawn by `src/shell/SignInStrip.tsx`
above the routes: a short, neutral strip -- a status, never an alert, in the page's own surface and
stroke -- with the command to copy and **Check again**, which is the System card's refresh
(`useRefreshEnvMutation`, `GET /api/env?refresh=1`). It draws only where `/env`'s `azSignIn.needed` is
true (an active Azure DevOps Space, `az` installed and not signed in); the agent derives it and the web
re-derives nothing. The command is `consts.json` `signIn.azCommand`; the app shows it and never runs it
(`SignInStrip.test.tsx`, and the grid row in `scenarios.test.tsx`). When Check again's answer is the first
signed-in one after a signed-out `/env`, the refresh resets the api's cache before it writes the answer, the
way a Space switch does, so every card read while signed out asks again with no reload; a refresh that
does not change the sign-in state writes `/env` and nothing else (`src/shell/api.signIn.test.tsx`).

**A page's word after it was left.** A fourth, drawn by `ShellNotices` in `src/shell/notices.tsx` under
the sign-in strip: a refusal that came back after the page that asked was left -- a held send flushed on
the way out, then refused -- has no page to say it, so the page hands its sentence to `postShellNotice`
and the shell shows it above whatever page is open, in an error message with Dismiss. The list lives in
the shell, so a module imports it and the shell imports no module (`TriagePage.test.tsx`, "a refusal
after the page was left is said by the shell").

**There is no such page.** A `path="*"` route. `dormantOwner()` in the registry hands back the
switched-off module that owns the path, so a bookmark to `/growth` with growth off says "That page is
switched off" and opens Settings, and a stray address says "There is no page here". The shell still
names no module.

## The board

`modules/ado/Board.tsx`. The same cards as the list, arranged by where they ARE -- in the owner's words, "cards
are prompts, and agile lanes are a better view for how multiple items flow for human development."

- **Where it lives.** The Board is a TAB of Home (the owner: "remove the toggle ... instead
  have in-page tabs: Focus | Board | Sprint | Actions"). **Focus** is the list -- "local cards and prompts",
  the card grid Home has always been -- and **Board** is the same cards as lanes; each is an address
  (`/`, `/board`), so a tab can be bookmarked, demoed or landed on, and nothing is remembered per
  browser: the address says which. The component knows nothing about where it is
  mounted ("a component that is just a route -- if it doesn't feel right, we move it"), so moving it is
  `AdoHome` and one line of the route table. **One view at a time:** on the Board tab Home shows the
  lanes and NOTHING else -- not the lanes above the worklists. The owner: "you toggle views, ADO
  or sprint lanes -- seeing both [is] too much ... users have limited ability to track things -- RAM."
  No layout, setting or split mode may put the two on screen together.
- **Which tabs a space has is the tab plan's business** (`homeTabPlan`, `modules/ado/homeTabs.ts`), and
  it carries the `homeViewFor` rule: an org with no Azure DevOps has one view, and it
  is the board -- the owner: "if you don't have ADO do you even need to see the other view -- no."
  The list is the ADO worklist; without ADO it is the same cards drawn worse, beside a PR-comments
  card that can never fill. So a `local` space plans the Board alone (one tab, no strip), a GitHub space
  Issues | Board | Backlog | Stats, a connected ADO space Focus | Board | Sprint | Actions, and an archived space
  its retrospective cards with no board, since nothing is in flight. Under a board-only Home the foot's
  tip carries the connect invitation -- its CTA opens Settings at the org, and plugging ADO in is what
  brings Focus. Because the board can be the ONLY view, **New card** is on the board's bar too.
- **The foot of every Home tab is the tips row** -- `shared/Tips.tsx`, in all orgs: a 24px brand-colored lightbulb,
  a **Tips:** label (`Body1Strong`), one sentence (`Body1`), and one CTA drawn as a link that DOES the
  thing (never a help page; optional, for a tip whose instruction is the sentence). Not a container:
  no card, no border, no fill -- the icon is the anchor, so the line stays peripheral enough to live
  there forever. There is no off switch, on purpose. Each tip's condition is a synchronous read of `/env`, and a tip retires by DOING --
  make a second board and the boards tip has nothing to say; nothing is written anywhere. With several
  eligible, one shows per visit and the next visit shows the next (decided once per mount, advanced
  once per session, nothing persisted -- a refetch cannot re-roll the line). Nothing shows at the foot
  until the first-run banner has been answered, and the gate is the SLOT being empty, not
  `firstRunWelcome` -- with deck off no banner ever renders or clears the flag, and the tips must not
  wait on it.
- **Lanes are the derived states** -- Active, In Progress, Code Review, Done -- from the contract's status
  vocabulary (`legalMoves.ts` `LANES`). Nothing is written to a card to put it in a lane. At the minimum
  deliverable there is no planning and no backlog (D-C12).
- **It owns no server state -- it is RTK Query's.** It reads the SAME cache entry the list reads
  (`getStatus`), so the two cannot disagree and opening the board costs no second fetch (measured: 0). It
  polls that entry while mounted (`pollingInterval` 15s, `skipPollingIfUnfocused`), because the point of
  the board is that cards move BY THEMSELVES and a board that needs a reload to notice is a poster. Its
  one write is the existing `archivePrompt` mutation, whose `invalidatesTags: ["Status"]` refetches.
  **No optimistic update and no local copy of a card**: state is derived from the file, so a card moves
  when the file says it has, and a refusal leaves it exactly where it was, with the CLI's own sentence.
- **One move a person makes**: drop a card on Done, or **Move to Done** from the card's menu -- confirm, then
  `Archive` through the bridge. `DoneConfirm` asks every card the same thing (`Archive card "<title>"?`,
  Cancel or Archive) and chooses the verb only after Archive: a card with a pull request asks `Land -WhatIf`,
  and a merged answer runs `Land`; anything else -- not merged, no answer, no pull request -- runs `Archive`.
  The result line says what became of the item (`itemOutcome`: closed, or stays open). Each path is an
  existing verb through the bridge. `legalMoves(state)` is one pure function that drives BOTH the drop target
  and the menu, so they cannot disagree; the other lanes are not targets and say why ("Entered by a
  commit, not by hand"). HTML5 drag and drop, no new dependency. The menu is mandatory: a board that only
  works by dragging is closed to a keyboard and to a touch screen. The outcome is announced (`aria-live`).
- **One set of predicates** (`promptFilters.ts`), lifted out of `PromptStatus.tsx` and used by the list and
  the board, plus the board's own Release, Sprint and Tag filters -- axes of the shared bar
  (`boardPlanAxes` in `focusFilterAxes.ts`, drawn by `CardFilterBar.tsx`), held in the address as
  `?release=`, `?sprint=` and `?tag=` (`shell/cardFilters.ts`, read by the Board through
  `useBoardPlanFilters`), each drawn only while some card
  names one, and read from the card model's `milestone`, the card's release (whole: its own line, else an old card's sprint
  line, never an Azure DevOps card's iteration path), `sprint` and `tags`. A card with no ADO link cannot match the repo filter, so
  the board SAYS how many it hid rather than letting them vanish.
- **A narrowed board never passes for the whole one.** While a choice or the search keeps cards back,
  each lane's head count reads **"1 of 3"** -- the cards shown of that lane's cards -- through the same
  `narrowedCount` Focus's panels and the Issues list use, and the lane's accessible name says the same
  (`Active, 1 of 3 cards`); with nothing in force it is the number alone. Done keeps no count, on a GitHub
  and an Azure DevOps Space alike.
- **A card's release, sprint and tags are set from its row menu** -- Plan release, Plan sprint, Tag
  (`PlanCardDialog.tsx`, titled `Release for <card>`, with **Clear release**): one small form over the CLI's `Plan` and `Tag` verbs through the bridge, one
  line at a time (`Plan -Remove -Only Milestone|Sprint` to clear one, never the bare `-Remove`). Offered on
  a card in play or planned; nothing writes the tracker.
- **Finding a card that is not code work.** The one box is dual entry -- an exact card id first, then a
  substring of the file, the title or the link -- and the **words typed in any order**, so `angular
  signals` finds "Signals in Angular"; no typo tolerance, because on a 250-file corpus a loose match mostly
  produces false hits. Its placeholder says what it matches (`Card id, title or file`), not Azure DevOps's `Work Item ID`. A **type row** -- one badge per
  configured type in config's order, then any type a card names that config does not, then **Untyped** for
  a card whose heading names no configured type -- **counted from the cards on screen** on the Board (`typeRowOf`, over
  the same `/api/status` the list reads), never from config; on Focus the badges carry no count, because a
  type there narrows panels that count different things. Type is a coarse cut, not a way to find one
  card: the measured payoff is "hide the half that are Bugs". Untyped is its own badge and inside All; only
  an active badge ever hides a card. The row means the same on every Focus panel that has a type to read:
  **Active Cards** reads the card's heading, **My Work** reads the work item's own type through the same
  configured table (`workItemTypes`, served as `cardTypes`; a type the table does not name, an Epic, is
  Untyped), and **PR Comments** reads each row's card from the card list Active Cards holds (a row whose card
  is not in that list shows under All only). **My Pull Requests is left out on purpose**: a pull request has
  no type, so it keeps filtering by search and project. A chip that empties a panel leaves it in its
  "filtered" empty state, which names the search and every filter that hides a row the search would show, by
  the bar's label and value -- `No work items with Type "Meeting"`, `No work items matching "login" with Work
  state "Resolved"`, a search alone as it always read, `No work items matching "login"` -- each over
  `N hidden by the filter.`, or `N hidden by the filters.` once the title names more than one. One helper says it for all four Focus panels (`filteredEmpty.ts`), so the words
  cannot drift between them (`promptFilters.ts`; the table is `src/modules/ado/fixtures/type-row-panels.json`). While a
  type is chosen the row stays drawn, the chosen chip at 0 if no card has that type any more, so the filter
  can always be cleared (`showTypeRow`, the linkedness row's rule). A **linkedness row** -- **All / Linked / Custom** --
  answers the question a mixed Space raises: which cards have a tracker's ledger behind them? It reads the
  card model's `linked` (the agent's one tracker-link rule; the web parses no link) and never asks WHICH
  tracker. It is drawn only in a MIXED Space: where every card is custom -- every `local` Space -- or every
  card is linked, it would be one badge equal to All and one at 0, so it is absent, unless a Linked or
  Custom filter is still active, which keeps the way back (`showLinkRow`; D-C15). Its sibling answers "which is which": **a card badges its tracker** -- **gh** or **ado**,
  first in the list row's meta line and on the board's card face, and nothing on a custom card. The agent
  serves the card model's `tracker` (the tracker rule over the card's OWN link, never the Space's
  address), and `TrackerBadge.tsx` is the one chip for it -- the Issues tab's rows wear the same one. And
  **the repo row's rule is stated**: it appears only when the org
  declares projects -- an Azure DevOps org.
  Its counts are cards, as every other row's are: All is every card, and a project
  counts the cards choosing it shows -- the filter's own rule (`matchesRepo` in `promptFilters.ts`): a card is a project's when its work
  item link names that project as the segment before `_workitems`, percent-decoded and compared ignoring
  case -- never when the name only appears in the link, so `AppX`'s cards are not `App`'s -- and a
  card with no Azure DevOps link is counted under every project, because no project hides it. Each
  project is offered once however many of its repositories are configured. Left alone on purpose: the
  state row mixes two vocabularies.
- **A second write, and it is not a move**: a card's menu also offers **Mark not billable** / **Make billable
  again** -- `setBillable`, a form over the CLI's `Billable` verb, shared with the Home list through
  `useBillableToggle`. It invalidates `Status` AND `Billing`, so the mark on the card and the week on Daily
  both come from the refetch; `archivePrompt` invalidates `Billing` too, because a Closed stamp is a day on
  Daily. A card says **Not billable** only when it is the exception.
- **Azure DevOps is something you plug in.** `/env` serves `ado: { enabled, explicit }` -- derived by the agent
  (`features.ado`, else the status of the org you are in) and never re-derived here. Where it is not in use
  the New card dialog has no source tabs at all, only "what is it called"; an agent too old to say reads as
  in use. In Settings the flag is labelled **Azure DevOps**, and because
  its usual answer is UNSET the switch shows what is in effect -- "off -- following this organisation" --
  rather than a bare "off" beside a tracker that is plainly working (`FieldRow`'s `effective`).
  [`../docs/modules/ado.md`](../docs/modules/ado.md) is the add-on end to end.
- **A person may move a card to any lane ahead of it, and the drop writes the line.** Every lane has
  two writers: git's token, and a person's. `legalMoves(state)` is every lane AHEAD of the
  card; dropping on In Progress or Code Review runs the `Move` verb through the bridge (`moveCard`,
  `buildMoveParams`), which writes `**Started:**` or `**Review:**` into the file, and the refetch moves the
  card; dropping on Done still asks first and archives. Lanes behind a card are not targets ("a card
  travels one way"), and `laneHint(lane)` under each heading says who puts a card there. Every lane keeps the room of
  `LANE_HINT_LINES` lines for that sentence, clamped there with the whole sentence as its title, and Done keeps
  the same room empty, so an empty lane's icon and title, or the first card, start level across the board. No optimistic
  update: the file is the record, and the board is one more thing that writes a line.
- **One action model for a card, in both views.** What a card offers is ONE pure
  function, `cardActions(card, { adoEnabled, cliPrefix, laneLabel })` in `modules/ado/cardActions.ts`, which
  names each answer's move from the vocabulary, and ONE renderer, `CardActionMenu.tsx`, which gives each
  answer a handler and hands it to `shared/CardActions`. The Home list's row and the board's card both draw it, so they cannot offer
  different things; the board keeps no `Menu` of its own. It answers on three axes -- the card's
  kind (`linked`), its state (the lane, `pr_url`, `commits`) and whether Azure DevOps is in use (`/env`
  `ado.enabled`) -- with the rule `sendButton.ts` draws: **absent** when the action cannot apply to this
  card at all, **disabled with a reason** (`CardAction.whyNot`, drawn as the menu item's `secondaryContent`
  and in the exposed button's tooltip) when it applies but not yet. The primary is *Open the card*. The
  menu: *Move to* each lane ahead (from `legalMoves`; the lanes behind are present, disabled, "A card
  travels one way."), *Archive (move to Done)* -- the board's drop on Done, in both views: the list's
  `useArchiveCard.tsx` draws the board's own `DoneConfirm`, `Archive card "<title>"?`, Cancel or
  Archive, and on Archive a card with a pull request asks `Land -WhatIf` whether it merged: merged,
  `POST /api/cmd/Land` runs (the merge recorded, the issue closed, the card archived); otherwise, or
  with no pull request, `Archive` runs. The result line says what became of the item, in the
  question's words. No item says *Land*: it is the CLI's verb --
  then *Create PR*, the
  billable toggle, *Remind me about this* while organize is on, and last *Open on GitHub* or *Open on
  Azure DevOps*, absent on a card with no work item and whenever ADO is off. **Create PR** is
  absent with ADO off, on a card with no work item and on a Done card; disabled while the file records no
  commit bullet ("thread them with `{prefix}ThreadHash` first" -- `commits` is served by the agent, and a
  `**Started:**` line is not a commit) or when a `PR URL:` is already there; otherwise it opens the Create
  PR dialog on its `pr` tab, where the work item id is TYPED -- the deliberate step, not pre-filled. The list's move writes through the same `moveCard` mutation as a drop on the board: no
  optimistic update, and a refusal is the verb's own sentence in the row's `StatusMessage`.
  `cardActions.test.ts` is the table -- one row per kind x state x ADO on/off.
- **The lanes are called what the org calls them.** `useLaneLabel()` maps a contract word to the org's
  display name from `/env` `config.laneNames` (`laneLabel`, pure and tested); the headings, the menu, the
  list's status badge and the filter's chips all print it, and the contract word is still what is
  compared. Demo reads To do / Doing / Waiting / Done; an org that says nothing reads the contract's words.
- **The tab row spans the centre block, flush both ends.** Home's row above the cards has the tabs at its left edge, level with the cards below. **New card
  follows the explain text** on both rows: on the board, at the row's end (its filters are the bar's); the
  text wraps inside itself so the buttons keep the row. The System page has a tab strip of its own above its cards, and no pager.
- **The board owns the height; a lane scrolls inside itself.** The owner: "they all expand to fill the
  space; if I have 20 cards in a single lane each lane has overflow-y." The lanes grid is
  `clamp(360px, 100vh - 290px, 1100px)` tall with `align-items: stretch`, so every lane is the same height
  whatever it holds; the lane head and its one-line rule stay put, and only the card list (`laneCards`,
  `flex: 1 1 auto; min-height: 0; overflow-y: auto`) scrolls. Measured with 20 cards in Active: the page is
  exactly the viewport tall on a laptop, the lanes 610px, the list scrolling; on a phone the lanes are 554px.
  One busy lane does not make the page as tall as its longest column, and there is no pagination.
- Empty lanes use `EmptyState`, titled with the lane's name as the Board draws it: "No cards in `<lane>`" in
  every lane that is really empty, Backlog included, and "No matches in `<lane>`" in the funnel's tone while
  a search or a card filter keeps cards back (the same `narrowed` rule the lane counts read), with no detail
  line and no clear action in the lane -- the bar above holds the way out. `Board.emptyLanes.test.tsx` pins
  both titles in every lane, on a GitHub, an Azure DevOps and a renamed-lanes Board; under ~1000px the lanes scroll sideways INSIDE the board and the page
  never overflows; tokens only, checked in Seaglass and Basement.
- **A lane's scrollbar is the app's scrollbar.** Both scrolls -- a lane's cards and the lanes sideways --
  spread `shared/thinScrollbar.ts`, the same fragment `PanelFrame`, `StatusMessage` and `TestHealth` use.
  The lane keeps `paddingRight: 2px`: the styled bar is a classic one that takes its 6px
  beside the padding, so the gap between a card's edge and the bar is unchanged.

## Making a card from the browser

The **+** on Home is **New card**. Its dialog (`modules/ado/ActionDialog.tsx`, the `create` tab) has two
sources: **New card** -- what it is called, and what kind of thing it is -- and **From a work item**, as
before. "New card" is the default wherever there is no ADO to ask (`spaceStatus` is not `active`, or the
tier is not 1), which includes the Demo org a first run opens on.

It goes through the bridge like every other change: `buildNewCardParams` (`cliBridge.ts`) builds
`-Title <text> -Type <name>` for `POST /api/cmd/NewPrompt`. **The id is never sent.** It comes from the
CLI's one id engine, so a card made here and a card made in a terminal come out of the same rule
([`../docs/hub/cards.md`](../docs/hub/cards.md), "The filename"). The types offered are `/env.cardTypes` -- the configured type names,
a team's own included -- never a hardcoded list. The new card appears on Home without a reload because
the mutation invalidates `Status`.

## A card is a model, not a title

`PromptInfo` (`modules/ado/api.ado.ts`) is the Card model ([`../docs/hub/cards.md`](../docs/hub/cards.md), "The model, as the agent serves it"), as
`/api/status` serves it: `id`, `type`, `name`, `linked`, beside the derived `status` and `progress`.
**Nothing in the web parses a filename or a heading to find a card's id or type** -- the agent does it
once, by the same rule the CLI uses. Home shows a card as its name, then `Type id` ("Spike K7M2",
"Bug 141"); the file name is the tooltip, because it is a fact about storage. The text filter finds a
card by its exact id. A card with no work item looks exactly like one with: you never see the word
"custom".

## Reading a card

**Every record page draws its header with `shared/DetailHeader.tsx`** -- back, the title as the page's one `h1`, a meta slot and an extra slot,
the File line, and the controls on the right in the house order (the page's own, then refresh, then the link out last) -- and
`shell/detailHeader.test.ts` fails on a module page that builds its own. The File line is `shared/FilePath.tsx`, compact: the label **Copy the file path** (a local file) or **Copy the file link** (a URL) and a copy icon, the address itself in the tooltip on hover and on keyboard focus -- the exact value a click copies -- so the line is the same width however long the address is. It is on the card page, the growth item page, the 1:1 session page, the review page, the Resume page, the design note page and the PR comments page with the file's absolute path, and on an issue with its link. The docs viewer and a repo's design document carry the path on this machine where the Space's checkout is ready here and holds the file, else the link; those four routes send it as `file_path`, because their `path` already names the file relative to the repo or the hub (the PR comments route sends the card's name as `file`). The line has two places, both the one `FilePath`: on its own line under the meta, or -- where the page gives `DetailHeader` a `metaLead`, the record's kind -- inside the meta row, after the kind and before the rest. The PR comments page (the open and total badges; the open count is `OpenCountBadge` in `shared/CountChip.tsx`, the grey count pill the panel headers wear, never the error colour and never the success colour, at zero as at any count) uses the second, and the control takes the place of the relative path it used to show. Every other record page keeps the line on its own -- and a page that shows a markdown document (the prompt page, the design note page, a repo's design document, the docs viewer, a review, a reference, the card page) passes its header nothing else under the title: its kind, its description and the rest are rows of the table at the top of the body, and where there is no File line to hold the address (no `file_path`, and for the docs viewer no link either) the relative path is a `path` row there instead (`COMPONENTS.md`, `DetailHeader`). A click swaps the label for "Copied!" inside the same button for two seconds, and a visually hidden live region says "Copied the file path to the clipboard.": nothing beside the control moves. The owner: "the most useful is
every detail view has the file where it lives, so I can share the path with an agent easily." The path
is what the agent resolved to read the file (`path` on each detail response, `file_path` on those four), so it is the agent's
machine's path -- normally this one; an older agent sends none and the line is absent. The copy itself is
`shared/copyText.ts`, lifted out of Daily's Copy Day so every copy in the app is the same copy.
On Daily Activity the outcome is also **announced**: the button's label flips to
"Copied!" for two seconds, but a label change on the control just pressed is not read aloud, so one
visually hidden `role="status"` live region says "Copied Tuesday to the clipboard." after every
copy on the page. And an empty day carries no count badge -- a "0" read as a number to check rather
than as nothing.

`src/shared/prepareMarkdown.ts` runs before every markdown render (`MarkdownViewer`, `MarkdownBlock`).
A card is written for a person AND an agent, and three things in it are not for the page: HTML
comments (template instructions; they no longer print since raw HTML is parsed, but the pass stays so a
comment cannot cut a list, and it leaves comments inside code alone), YAML front matter
(CommonMark reads it as a heading; it is lifted out and shown as a small key/value table above the prose), and consecutive
`**Label:** value` lines (one paragraph to CommonMark; each gets a hard break). It is a view: the
file is never changed, and code fences and inline code are left exactly as written.

**Simple HTML reads as it does on GitHub.** Every `ReactMarkdown` call spreads ONE configuration,
`src/shared/markdownPlugins.ts`: `remark-gfm`, then `rehype-raw` (parse the HTML) and `rehype-sanitize`
(a schema built from GitHub's own default, adding `align` on `p`, `div`, `h1`-`h6`, `img`, `td`, `th`,
`width`/`height`/`alt` on `img`, and `details`/`summary`). Nothing that executes survives -- no
`script`, `style` or `iframe`, no `on*` handler, no `javascript:` URL. `alignRules` in the same file
makes `align="center"|"right"` actually align under our CSS. A raw `<img>` and `<a>` arrive at the
viewer's `components` map like markdown's, so image resolution and link handling apply to them
too. A new `ReactMarkdown` takes the same spread; it keeps no plugin list of its own. A task-list
item's checkbox (GFM's bare `<input type="checkbox" disabled>`) is named by the item's own words in
`MarkdownViewer`'s `li` -- tight list or loose, a nested item's words left to it.
`markdownPlugins.test.tsx` renders the real pipeline: `jest.config.mjs`'s `transformIgnorePatterns`
lets ts-jest compile exactly the markdown stack's ESM packages and React Router 8's (registry tests still mock every module).

A markdown page's header is its title and its actions; everything else it knows of the document is a small
table at the top of the body (`COMPONENTS.md`, `DetailHeader`). A file that opens with front matter feeds that
table (`frontMatterOf`, `shared/frontMatter.ts`): the Studio prompt page, the design note and design document
pages, a review and the docs viewer lift it off and draw the keys they name themselves -- each page its own list
-- in the header (the `title`) or as the table's first rows (`leadRows`, beside the facts the header used to carry
-- a prompt's owner, category, sender, a design's kind and id, a review's `generated` date). The prompt and design
pages name the `title`, the `description` and the `tags`; a review names the `title`, the `period`, `generated`
and the `tags`; the docs viewer names the `tags` alone. The remaining keys (`argument-hint`, `agent`, `tools`; a
review's `description`; a doc's `title` and `description`) go to `MarkdownViewer` as the rows after them, so the
prose follows the table. `COMPONENTS.md`, `DetailHeader`, has the table of which page leaves out which key.

`MarkdownViewer` is the page a card is READ on:

- **A centred column of 72 characters**, so a wide card does not leave a third of itself empty with
  the zoom control floating in it.
- **"On this page"** in that third, for a card with three or more headings: sticky, the section
  being read marked in the accent, a click scrolls there and moves focus to the heading. Under
  1100px it folds into a `<details>` above the text. It lists **h2 and h3**: an h3 is
  drawn indented under its h2, in the same font, quieter, and the marker lights both the section
  and the part of it the reader is in. An h3 with no h2 above it is listed at the top level, so a
  file that starts at level three still gets a menu; h4 and below stay out -- a list is a menu, not
  an outline. `headingsOf()` (in `prepareMarkdown.ts`) gives each heading its `level`, its `line`
  and an id from its words, with `-2`, `-3` on a repeat (five review rounds each headed
  `### Response`); the h2 and h3 renderers take the id by the heading's line, so the list and the
  element agree even when the words do not differ. Sticky works because `PanelFrame` is
  `overflow: clip`, not Fluent's `hidden` -- `hidden` makes the card a scroll container that never
  scrolls, and sticky never sticks inside one.
- **100% is the comfortable size.** The scale is built in (`BASE_SCALE`), so the control means what
  it says. The choice is remembered
  (`toolkit-reading-zoom`).
- **The document keeps its own title.** A page that passes `pageTitled` holds the page's one `h1`, its
  header's title; the card's opening `# Title` stays in the body -- the first thing a reader scans for
  -- drawn as an H1 and read as a level-2 heading, like any other body h1 on such a page.
- `components` is memoised. A new object is a new component TYPE per tag, so an unmemoised one would
  remount the whole card on every re-render -- and drop the focus a contents link had just given a
  heading.

## The deck module's surface

`modules/deck/` is **web-only**, like the Lounge: no verbs, no agent routes.
[`docs/modules/deck.md`](../docs/modules/deck.md) is its short document, and it points at Connected
Deck's README for the engine itself. What matters to the shell:

| | |
| --- | --- |
| `feature` | `"deck"` |
| `routes` | `/deck/:deckId` (the player), `/deck/:deckId/notes`, `/decks`, and `/decks/:deckId` (a deck's page: what its file says, **Play**, and this machine's **Archive**, written as `deck.archived` through `Config`) -- every element is `lazy`, so no deck code is in the first load. The strings are `modules/deck/paths.ts`, the one file the descriptor imports statically |
| `nav` | one entry, **Decks**, and it is `hidden` while growth is on |
| `slotCards.growth` | the launcher card. **This is how it appears under the Growth tab**: `GrowthPage` renders `useShellSlot("growth")` and imports nothing from `modules/deck`. One module on another's page, neither importing the other |
| `slotCards["home-banner"]` | the first-run banner: Introducing ToolKit's first slide IS the banner (the Wasteland's home hero without the carousel), with **Get Started** bottom right and a label-less close **x** top right -- only while `/env`'s `config.firstRunWelcome` is true; once that is closed, The Prompt Poet Works the Board's first slide on the same banner (`FirstRunBanner.tsx`), while `config.firstRunPoet` is true and the active Space is the shipped Azure demo while it is still the unconnected sample (`local`, no address). Home (`modules/ado/routes.tsx`) renders `useShellSlot(HOME_BANNER_SLOT)` above its tabs; the name is `shell/slots.ts`, a file that imports nothing, because a module that read it from `registry.ts` would read it before the registry had run. `homeBanner.test.tsx` holds the gate |
| `chromeless` | `/deck/*` (the player, not a deck's page under `/decks/`) -- the shell draws no nav bar, no padding and no background around a deck. `isChromeless` only counts a module that is ON, so a flagged-off module cannot strip the chrome |

With growth off nobody renders the `growth` slot, which is why the module carries a tab of its own:
a flag that shows nothing when it is on was the defect this module was filed over.

**Two resolvers, one engine.** `DeckHost.tsx` finds a hand-written deck by the route's id in the
static `DECKS` list; `GeneratedDeckHost.tsx` plays a deck another module BUILT from data and handed
over as a resolution (deck, loading, error) -- Team Agile's played standup, at its own route
`/deck/ritual/standup`, which is that module's and works with `features.deck` off. Nothing is ever
pushed into `DECKS`. Both share `DeckRoom.tsx`. `DeckHost` keeps a listed deck's Paging or Audiobook
per browser; `GeneratedDeckHost` plays its deck in Audiobook (the player's `audiobook` prop), and a built deck sets the `audiobook` hint on the `Deck` type: the
browser's `speechSynthesis` reading a slide that has no clip (`engine/useSpeechNarration.ts`); a deck
without the hint is untouched (`DeckPlayer.audiobook.test.tsx`). Where each host offers Podium is
`offeredModes.ts` ([`docs/modules/deck.md`, "The player's two bars"](../docs/modules/deck.md#the-players-two-bars)).

`modules/deck/engine/` is carried code -- 28 files, Connected Deck 0.2.0's engine with this module's
own menu and differences -- and is excluded from nothing: it is type-checked, linted, scanned by
Portability and its 130 tests run with the rest.
`bakedVoices.ts` finds a deck's audio with `import.meta.glob`, which is why `src/vite-env.d.ts`
exists; the files sit under `src/`, not `public/`, so the build ships each once.

## The landing page

The page a visitor who has installed nothing reaches: the README's first screen with the commercial
playing, served by GitHub Pages and built from this repository. Its design note names
the shape: five bands, built from the repository.

**A second entry, not a page of the app.** `web/landing.html` loads `src/landing/main.tsx` and
nothing else of the shell: no router, no store, no agent, no `/env`, no module registry, so no
`features.*` flag applies to it (the deck module's switch gates the app's Decks tab and nothing
here). It imports the deck engine, the commercial and its baked clips as source. `npm run
build:landing` (`vite build --mode landing`) builds it on its own, to `dist/landing/`: relative asset
addresses, because Pages serves it from a subpath; no `public/`; and the entry's page renamed to
`index.html` once written. The app's `npm run build` is unchanged and never reads it.

**The page, top to bottom**, in the family's shape (the house's other public front pages: a dark
ground, one accent, one call to action). The accent is the product's (`shared/accent.ts`, under
"Themes") -- the landing page is one of the two places it shows, the app's themes keeping their own
-- worn as the dark mode wears it: wine behind the wordmark, rose on the call to action, the pale
rose for the bullets' dots and the links. `Landing.tsx` sets them on the page as custom properties
(`landingAccent`), so `landing.css` types none of them.

| Band | What it holds |
| --- | --- |
| The banner | The wordmark (`src/shared/Wordmark.tsx`: one SVG, the letters and the face as outlines so no font is asked for and every machine draws the same bytes; colours, size and the face are its arguments; named `ToolKit` for a screen reader), the offering, three bullets, the call to action **Play Introducing ToolKit**, and at right the many faces of ToolKit: every face the app's logo can wear as a grid of twelve small wordmarks, the blobs cycling through the palette (`src/landing/Faces.tsx`), with one line under them |
| The three ways | Under an eyebrow, each way of working in turn: its heading and copy on one side, one of the cast on a testimonial card on the other -- their portrait in the refined cast style, a dark plate with their title, and their line quoted under it; the sides alternate. `src/landing/people.ts` says who stands for which way, their title and their line; the portraits are the refined cast's, `src/shared/refinedFaces.tsx`, which the Team Agile org chart draws its offices' busts from too -- a change there reaches both pages, and `refinedFaces.test.tsx` holds these three to the markup they had before the faces were shared (the portrait is hidden from a screen reader, the plate and the line carry the meaning) |
| Quick start | A real heading over the five lines, coloured the way a terminal would colour them (verb, flags, strings, the comment after `#`; `src/landing/Code.tsx`) on the page's own ground, with Nimbus, the Azure Butler from the commercial's second window, standing beside the shell at about its height (`src/landing/Butler.tsx`, drawn by the deck's own exported function) |
| The footer | The repository, the documents, and the narration disclosure |

**The page's own words.** `src/landing/copy.ts` holds every word on the page, written for a visitor
and kept apart from the README on purpose: the README is the front door on GitHub and this is the
front door on the web, each crafted for its reader, and nothing reads the README at build (the design
note, D-LP1 as revised). The footer's links are `<repository>/blob/HEAD/<path>`, with the repository
named once in the copy, so the export's `repo-name` rule renames them.

**The commercial.** The banner's call to action plays it. Pressed, the deck plays over the whole window in its own room, in
audience mode with its baked voices and narration on (the press is the gesture a browser asks for
before it plays sound); its **Exit**, or Escape, brings the page back with focus on the call to action. The
player is `DeckPlayer` as `DeckHost.tsx` hands it over; because its controller pages and exits
through a router, it sits in an in-memory one holding the page and the deck, and the address bar is
never touched.

**Phone first.** Everything stacks at phone width; the banner's two columns start at 900px and each
way's two at 768px, the deck module's `md`. The page is dark in both system themes, as the family's
pages are; colours are tokens on `:root`.

**Deployed by `.github/workflows/pages.yml`**, on the Actions tab's button only until the repository is
public ([docs/TESTING.md](../docs/TESTING.md), "In CI").

`src/landing/landing.test.tsx` holds the page to its copy: the documents as files that exist, the
repository a GitHub address, five quick-start lines each a command with its comment, the people one
per way and each a member of the cast; and the page drawing exactly those words: the banner with the
many faces and their line, the call to action and its focus return, each way under the eyebrow with
its person and their line, quick start character for character with the butler, the footer's links in
order. It renders `Landing` without the player, so the suite loads no deck.

## Creating a card never overwrites one

`CreatePrompt` and `ActionDialog` create a prompt file one way: `POST /api/cmd/NewPrompt`, which runs
the CLI's own script. So the CLI's rule is the web UI's rule with no code here at all -- a card
already in `current/` comes back as `status: success` with `Card <id> is already in current/ --
nothing was written, and ADO was not contacted.` and its path in `output`, which the dialogs already
render -- proven through the real bridge: the card byte-identical, no commit in the hub. **Do not
add a native route that writes into `current/`.** It would be a second writer, and
"don't overwrite context while we are adding context" would have to be proved again for it
([AGENTS.md](../AGENTS.md), "`current/` is protected").

## The two hooks the shell calls through the registry

`App.tsx` calls two RTK Query hooks -- `useGetWorkItemsQuery`, `useGetStatusQuery` -- to derive
`CardContext.stateOptions`, the union of work-item and prompt states the filter dropdown offers.
It needs them while building that context during its own render, before any module route has
mounted, so there is no module code running yet to derive the list from. Removing them needs the
context built later or lazily, a change to the shell's render order rather than a rename. The ADO
core is always in the first load, so this does not hold back the opt-in modules' lazy parts.

The shell reaches for the two hooks through one door: `App.tsx` does not import them from
`modules/ado/api.ado` directly. `registry.ts` re-exports them --

```ts
// registry.ts
export { useGetWorkItemsQuery, useGetStatusQuery } from "../modules/ado/api.ado";
```

-- and `App.tsx` imports them from `"./registry"`, beside `activeModules`, `moduleCards` and the
rest. "The registry is the only import path from the shell into a module" holds literally: it
imports `adoModule` (which is what the registry importing modules IS) and it is the one place that
names `modules/ado/api.ado`. The re-export is still a special case -- the ADO module is the only
one the shell reaches into this way, and only for these two hooks -- but it is a documented,
single-door one rather than a second door the shell opened for itself.

## The module's surface

Routes: `/`, `/system`, `/pr-comments/:filename`, `/prompts/:filename`, `/review`,
`/review/:folder`, `/daily` (`/billing` redirects to it). Nav: Home, System, Daily -- Daily hidden when
`spaceStatus === "archive"`.

`/pr-comments/:filename` answers a thread in place: an open thread with no reply in the card
gets a reply box; **Suggest a reply** calls the agent's `suggest` route (offered only when `/env`
says `anthropicConfigured`; otherwise the box names the variable) and fills the draft and marks the
recommendation's status "(suggested)" in the status box, which opens on "no change" and sends no
`-Status` until one is picked; comments are listed oldest first; **Post reply** is `ReplyPR <pr> <thread> -Comment <n>` through `runCommand` (the comment's own number, so a thread in two rounds fills the round it was typed under), the one writer of the
card's `Reply:` slot, and the page re-reads the card. The page calls no native save route -- there is
none -- and `PRCommentsDetail.reply.test.tsx` holds all of it. The status box offers the statuses the
Space's tracker keeps (`consts.json` `replyStatuses`, by `/env`'s `tracker`): all six on Azure DevOps,
`fixed`, `closed` and `active` on GitHub, where a suggested reject or modify maps to `active` and the
draft says the thread is left open.
The page leads with the comments. The how-to is one line, "How to triage PR comments · N steps",
the count taken from the steps themselves, a disclosure button that opens the steps in place; it
starts open only on the first visit in this browser, remembered under `PR_COMMENTS_GUIDE_SEEN_KEY`
in localStorage. A comment's heading says where it is, semibold at body size, below the page title's
size: the file's base name and line (`upload.ts · line 42`), the full path in its tooltip, or
`General comment` for a thread on no file (the card's `(no file)`, `commentLocation`); its number
is said to a screen reader only. Each comment carries one status mark, the triage word at the top
right (Needs triage, Triaged, Resolved), with the tracker's thread status in that mark's tooltip,
and its text sits in the tinted box with no label above it. `PRCommentsDetail.layout.test.tsx`
holds this.

The home cards have three branches, one per org status (`homeTabPlan` in `modules/ado/homeTabs.ts`
also places each on a Home tab, and plans a GitHub Space's cards -- see "The shell's frame"). Which
cards a tier and an org status produce is settled behaviour carried from the predecessor, with a
year of use behind it.

| Branch | Cards |
| --- | --- |
| `archive` | `EngagementSummary`, `WorkBreakdown`, and -- when growth is on -- growth's `ReviewArchive` and `SkillsSnapshot`: a module may import another module's card, it may not fork one |
| `local` | `PRCommentsList`, `PromptStatus`, and `SprintVelocity` if `features.sprintAwareness` |
| active | Tier-gated: `PRCommentsList` (Tier ≤ 2), `MyPRs` (Tier 1), `PromptStatus` (always), `MyWork`, `EngagementSummary`, `WorkBreakdown`, `Dashboard`, `PromptActions` (all Tier 1), plus `SprintVelocity` on its flag |

`systemCards`: `EnvCard`, `ModulesCard`, `ToolkitLog`, `TestHealth` (Tier ≤ 2) -- four (the owner: "system tab four and lounge tab four"). `EnvCard` is the machine's story, drawn as tiles (#689): one summary tile for the checks that can fail -- `All N checks pass`, or the failure named in the check's own words (`Hub folder is read-only`) over `M of N checks pass` muted, the count read from `/env` (a row marked `info` is never counted, `envCards.ts`; an archived or local Space's tracker row is one, so it reads `All 6 checks pass` there), failures named and counted per tile (a missing hub fails its folder, its writability and its history and reads `Hub folder not found`), and at Minimal with every check passing the summary itself carries `No git on PATH` with the failing mark, because no check row owns a missing git -- whose `›` opens the checks in place, the body pinned at the height it had and scrolling, so the panel's height never moves (the Log's rule, #711); under it one muted line of information, `16 Spaces · 3 active cards`, which is never a check and never coloured; then a failing check's tile, the setting tile that owns it moved out of the grid (Hub folder owns both disk checks) or a tile of the check's own (Settings files, Hub git history), drawn with a red dot and its reason in the error colour -- the one place the panel uses it -- and named `Fix <title> in Settings`, except the tracker's: a tracker that did not answer, or refused the sign-in, is a warning (`cardTone`, `envCards.ts`), its dot the warning colour (`colorStatusWarningForeground1`, held to 3:1 against the tile at its worst point in every theme by `themeList.test.ts`, the ratios recorded in `themeList.ts` under "A WARNING") and its line in the tile's usual muted colour, and the summary takes the loudest tone of its failing tiles, so a tracker failing alone draws the summary's `!` in the warning colour with its title plain -- red stays for the agent not answering and for a failure on this machine (a failing Bridge host has no `›`: its line is the fix, `install PowerShell 7`; a tracker whose sign-in Azure DevOps refused reads the state alone, `Refused the sign-in (<org>, <code>)`, never the next step, and in the tile's slot under its body -- a sibling of the tile's button, never inside it, at the tile's text inset -- one link, `How to sign in again`, to the section `consts.json` `signIn.refusalDoc` names, its anchor that heading's GitHub id: the shared resolver (`resolveLink`) decides where it goes -- the toolkit's own repository on GitHub, in a new tab, because the Docs room reads the active Space's repository -- and Fluent's `Link` draws it, as the Home foot's `What is ToolKit?` is drawn, with Fluent's focus and Fluent's own link colours, `colorBrandForegroundLink` and its hover and pressed tokens, which each theme's `link` holds to 4.5:1 on the worst point of its page -- and the title `Opens docs/modules/ado.md on GitHub, in a new tab`; a Store sync whose local read failed, `hubSync.error`, is counted as a failing check and moves up with its `›` at `storeSync`, while behind, ahead and not yet fetched stay plain in the grouped row); then the setting tiles, Hub folder (the folder, home written `~`), the Space's tracker, Identity and Bridge host, each body a button into Settings at its key (Bridge host, which has no setting, at `web.agentPort`); every agent sentence drawn without its backticks, a key keeping its own spelling, and no machine path (the hub and the bridge host are written with home as `~`); then the grouped row, drawn only when it holds a card, **Store sync** (`HubSyncRow.tsx`: `git · <distance>` with **Sync the hub** beside its button, or `Off`) and, with communication on, **Teams messages** (`EnvRecipients`, its `›` the drawer on the How do I… question "Can it post to Teams for me?", `howDoIAnchor("teams")`, because a webhook is an environment variable no field writes); and the runtime line at the foot, under a hairline. The header's pill states the tier and never wears the error colour or a warning (`envPill`: Full green; Local, Archive and Minimal neutral). The three `›` destinations that have no setting of their own are named constants, `BRIDGE_HOST_OPENS` and `TEAMS_MESSAGES_OPENS` in `envCards.ts` and the summary's in-place list. `ModulesCard` is a two-column grid of tiles, one per add-on, named as the nav names it (Meetings, Team Agile -- the config ids stay in config and the CLI): an icon, a line on where it shows up (`Not configured · off until set` while nothing has set the flag, drawn as off), a Fluent `Switch` that writes `features.<id>` through the one config writer (`PUT /api/config`, which reads every setting back), and a body button that opens Settings at the flag. From the flip until `/env` shows the new value, the whole grid gives way to `PanelFrame`'s loading body, the same one the card draws on its first load and My Pull Requests draws while it fetches: `Reloading the settings...`, a polite live region (`loadingAnnounced`), held at the height the grid had (`loadingHeight`) so the card does not move, and no switch to flip in between. The grid comes back with focus on the switch that was flipped; a refused write brings it back with that switch where it was and the refusal's sentence as its subtitle, in the danger tone (`Tile`'s `tone`). Its header carries `N of M on`, the same `CountChip` the list kind draws (`shared/CountChip.tsx`) -- the CLI's `Opt in by configuration` block in web form. One write runs at a time: there is no switch on screen while one does. Team Agile's switch reads the flag as set (`/env` `howIWork.switch`, the drawer's own source), not the resolved `features.solitaireAgile`, which stays false unless the Space's answer is `agents`; where the Space's answer resolves to anything but `agents` (derived `team` on Azure DevOps, `alone` with no tracker, or chosen on GitHub) the switch is disabled and drawn off and the subtitle says `Off in this Space` (the whole sentence, `..., where you work alone` or `..., where you work as a team`, is its tooltip and its accessible description), and the card's info tooltip adds why; on a GitHub Space nobody has answered, the switch stays live and, when it is on and the module still off, the subtitle says `Waits on how you work` (`... in this Space` as its tooltip and description); the header count is of modules effectively on. Each subtitle's "where" follows the nav entry's own `hidden` rule (`Decks, under Growth`, `Meetings, under Organize`). Verb counts are not shown: nothing the agent serves carries them. What the panel holds is said behind the info icon beside its title, not in a sentence at its foot. There is no
Space dropdown here: the avatar menu is the one place a Space is switched. **Both panels draw one
shared tile, `shared/Tile.tsx`** (`Tile` and `TileGrid`): the bordered card, standing on the same surface as a list panel's card item (`shared/cardSurface.ts`: the card fill, glass where the theme is glass, the stroke and the small corner, read by both), the body button -- named by
what it shows, its title, with the words around it (`nameBefore` "Open ", `nameAfter` " settings")
said but not drawn and no `aria-label`, so the name holds the visible text (WCAG 2.5.3, #731), and
described by its subtitle from a span beside it rather than in it, and showing keyboard focus with
Fluent's own ring (`createFocusOutlineStyle`, the ring the switches and buttons beside it draw, given the
tile's corner and no hand-drawn outline) -- with its
title row (a boxed icon or a small marker) and its subtitle line with the `›`, a body with no `onOpen` drawn as
a plain box with no `›`, an optional `corner`
control beside the button (Modules' switch) and `children` under it (Sync the hub, the Teams rows) --
every variant a prop, never a per-panel copy, so an improvement lands in both. The grid is at most two
equal columns, judged from the panel's own width rather than the viewport -- `repeat(auto-fit,
minmax(max(TILE_MIN_WIDTH_PX, calc((100% - gap) / 2 - 0.5px)), 1fr))` (the half pixel is slack, so
sub-pixel rounding never drops it to one column), one column when half the panel is
narrower than `TILE_MIN_WIDTH_PX` -- with rows of one height (`grid-auto-rows: 1fr`). The Environment
panel's setting tiles and its grouped row are tile grids; its summary and its failing tiles are tiles
outside a grid, full width, because each is a single line of the panel's story rather than one of a set. `FacePicker` is drawn by the Lounge (spec D-L24) and nowhere else.
Configuration is a section of [the settings drawer](#the-settings-drawer), not a card.

Every card picks its own page size as a local constant, and nothing relates that number to the
height the grid gives the card -- grid children stretch, so a card beside a taller neighbour is as
tall as the neighbour. The Log's `PAGE_SIZE` is ten, tuned against Environment beside
it at desktop width, and the comment beside the constant says so; if the pair drifts, the next step
is to let the rows fill the space the grid gave the card, not another constant.

The Log's chart and Health's read the same way: oldest day on the left, straight
segments or bars for daily counts -- a spline through four daily points invents a dip no day had.
The agent serves entries newest first, and the chart's days are sorted in `logChart.ts` whatever
order they arrive in. The Log's badge is a count of what matches the filters, and reads
`latest 500` when the agent's answer was cut at `LOG_LATEST` (`api.ado.ts`, the number the query
asks for) and nothing narrows it, so a cap is never dressed as a count. Environment's
uptime goes through `shared/uptime.ts` (`4d 9h`).

### The Configuration section, and what it does not do

`ConfigSettings` is the Configuration section of [the settings drawer](#the-settings-drawer). It is
`EnvCard`'s pair: `EnvCard` reports what the machine resolved and this changes it, so a missing
`email` is named and fixed in the browser, rather than showing no pull requests with nothing to say
why and a text editor and an agent restart as the fix.

It writes nothing itself. Every save is `PUT /api/config`, which runs the CLI's `Config` verb
through the bridge, so the rules about what may be set, which file it lands in and what a legal
value is live in one place -- `Scripts/Get-ConfigSchema.ps1` -- and this section only renders them:

- **Three groups, because three files.** Machine keys (`config.local.json`), the active Space's
  fields (the hub's `hub.json`, labelled as such), and the two org **actions**: add, which takes a
  slug and lets the CLI fill in what an org must carry, and archive, which sets `status: archive`
  -- the value the shell already renders as the retrospective view. Nothing deletes an org.
- **A source badge per row** -- `default`, `hub`, `local`, `env` or `unset` -- from
  `GET /api/config`.
- **A row is a name, a sentence, a control, and the key.** The name and the sentence are this
  half's own words, in `src/modules/ado/configLabels.ts`, keyed by SCHEMA key (`spaces.<slug>.status`
  names that field for every org): "Your work email", and what it does for you, in sight -- not the
  raw key with its help behind an (i). The schema's help (`GET /api/config/schema`, cached for the
  life of the agent) is the CLI's voice -- "-Hub", "SwitchSpace" -- and is what a key nobody has named
  yet falls back to, under its own name: a new config key is never hidden, only plain. The key
  itself sits under the control as a caption, because it is what `Config -Set` takes. Every control
  is named by its label and described by its sentence (`aria-labelledby`, `aria-describedby`).
- **The control comes from the schema's type**: a text input, a toggle for a boolean, and a select
  for any field with allowed values, whatever its type -- an enum, or an int such as the standup's
  `spaces.<slug>.features.teamSize`. One rule for every select: a field that is not required opens
  on a **Default** entry that means unset, an enum's included (`spaces.<slug>.howIWork`); a required
  one (the schema's `required`, which `Config -Unset` refuses) has none. Default is named with what
  unset reads as where the contract fixes one value (**Default (9)** for the team size, from
  `consts.json` `rituals.teamSizeDefault`) and is plain **Default** where unset is derived, as How you
  work here is; `shell/settingDefaults.ts` is that one table, and the drawer's radios read it too.
  Choosing it is a cleared field, so the save sends an unset and the row's badge goes back to `unset`.
- **A key the drawer asks is labelled by its question.** A key `configLabels.ts` does not name, but
  an entry of `Config/settings-workflows.json` with answers asks -- "How many are in my standup in
  \<Space>?" -- reads as that question, the Space's name filled as the "How do I…" section fills it,
  with the entry's sentence under it and the key as its caption.
- **Edits are batched.** One Save is one `PUT`, one CLI call, one atomic write per file. The reply
  is a `CommandResponse` rendered through `commandResultMessage`, so `rejected`, `timeout` and
  `error` read as what they are rather than as a failed fetch.
- **A cleared field is an unset, not an empty value.** Every machine key overrides something, so
  emptying one means stop overriding; writing `""` would pin the empty value, which is the gap the
  section exists to close. `buildConfigEdit` in `modules/ado/cliBridge.ts` is that decision, and it is
  pure so `cliBridge.test.ts` can pin it. A Space field the hub holds is unset with `-Hub` -- without
  it `Config -Unset` removes only this machine's patch, and the save would succeed and change nothing
  -- so `splitHubUnsets` sends those in a second write with `hub: true`, after the rest; a refusal
  stops the batch and keeps every draft.
- **Save is pinned, and drafts survive a close.** The drawer's body scrolls and its foot does not:
  Save, Discard and the outcome of a save are portalled into the drawer's footer outlet
  (`shell/settings.ts`), and the foot takes no room while nothing is in it. The drafts live outside
  the component -- the drawer unmounts its content when it closes, and a scrim click must never
  throw away typing -- and their count is reported to the shell, which puts a dot on the avatar and
  says "Settings, 2 unsaved changes" in its label. Page-lifetime only, on purpose: a reload is a
  clean slate.
- **A row is two lines.** Name and source on one, the control full-width under it -- three columns
  across a 460px drawer would leave a path input about 170px wide with the path cut off.
- **A save shows at once.** The `PUT` reply carries the re-read list, and it goes straight into
  `getConfig`'s cache. Invalidating the tag instead would cost a second trip through the CLI, and a
  saved row would show its old value for those two seconds.
- **Restarts**: the section says none is needed, because the agent re-reads config per request and the
  write clears its two 45-second caches. The two exceptions are `web.agentPort` and
  `web.corsOrigins`, bound when the agent starts; the footer names them when you change one.

`config.default.json` is never offered: a `-Set` on `commands`, `workItemTypes`, `cliVersion` or
`managerWorkflow` is refused by the CLI with the sentence that says so, and the
card renders that refusal like any other. Navigation shortcuts are the exception: `aliases.<Name>.path`
is a machine key, so the section lists one path row per alias and a path typed there
lands in `config.local.json` like any other.

**Cross-half literals come from `src/shell/consts.ts`, never from a string in a card.** It imports
`consts.json` from the package root through the `@consts` alias -- declared in `vite.config.ts`,
`tsconfig.json`'s `paths` and `jest.config.mjs`'s `moduleNameMapper`, all three -- so the values
are inlined at build time with no fetch and no runtime dependency on the agent. The state names
`PromptStatus` sorts and colours by, the `**Closed:**` stamp, the `## PR Review Comments` heading
and the `current`/`archive` folder names are the CLI's and the agent's words too; a label, a
tooltip or a route is this half's own and stays where it is. `toRegExp` is the one piece of logic:
the contract's patterns carry a leading `(?m)`, which .NET and Python read inline and JavaScript
cannot, so it is lifted into a real flag -- and an inline flag with no JS equivalent throws at
build time rather than matching nothing. `src/shell/consts.test.ts` covers that and greps this
half for a retyped literal; ["The contract file"](../docs/CONFIGURATION.md#the-contract-file) in `docs/CONFIGURATION.md` is the long version.

**One way to say "nothing here": `shared/EmptyState.tsx`, in `PanelFrame`'s `empty` slot**, so an
empty page looks empty rather than half finished.

- **`PanelFrame` has an `empty` slot**: a `ReactNode`, like `headerLeft`, optional. `null` or
  `undefined` means the card has a body; anything else is shown INSTEAD of the body, with the header
  and footer kept -- a filter that hid everything has to stay reachable. Hand it an `<EmptyState>`.
- **`<EmptyState icon title detail? tone? action? />`** is the one component: the card's own icon, a
  title, and a second line that says why or what comes next. A card that is not a `PanelFrame` (Daily)
  renders it directly. A panel on a kind hands the kind an `EmptyMessage` -- the same fields, as
  data -- in its required `empty` slot, and a `filteredEmpty` for a filter that hid everything.
- **Tones that must not look alike** (`shared/EmptyState.tsx` lists them; `COMPONENTS.md` has the
  table). `empty` -- nothing, and that is fine. `filtered` -- there IS something and a filter is hiding
  it; it says how many. `unanswered` -- the tracker was asked and answered nothing: a cloud-off icon
  and a polite `role="status"`. `unread` -- nothing was READ because the agent did not answer: the
  error icon, grey, and `role="alert"`. `error` -- a write failed or work was lost, the one red tone.
  None is ever dressed as empty: a "No ... yet" for a request that FAILED is an untruth. A card's
  query hands over `isError`; use it before you say "none".
- A new card uses the slot, never a bare `<Body1>No things found.</Body1>`.

**One way to count: `shared/StatTile.tsx`.** The house style is the engagement summary's tile
-- **81** Items closed, **4** Reviews, **6** Repos: the number beside its caption in a hairline box, in a wrapping, centred `<StatTiles>` row.

- **`<StatTile count label color? />`** -- `count` arrives formatted (`3/5`, `42%`,
  `toLocaleString()`; a count that can run to thousands goes through `shared/formatCount.ts`, exact and
  grouped by the reader's locale, as Test Health's suite rows and y-axis do); `color` is for a count that is a VERDICT and nothing else; a row of verdicts is `<StatChips>` of `<StatChip label value? failures? tone? />` (Test Health's `Passed 100%`, `Web UI · 2 failures`); the danger colour
  is for a failure, never a count. Sprint Velocity draws its counts plain, with the days left in the warning
  colour at five or fewer, and none at all when the days left are not known. It forwards its ref, so a `Tooltip` wraps one directly.
- Every card that counts uses it: the Space summary, the Issue Report, Sprint Velocity,
  Milestones. A new counting card does too -- never a `Title3` over a `Caption1`.
  `StatTile.test.tsx` and `IssueReportCard.test.tsx` pin it.
- **The Issue Report's severity and kind counts are tiles too**: a SECOND `<StatTiles>` row,
  the identical component, GitHub's own words as the label (`p1`, `bug`, `feat`); the severity
  colour is `StatTile`'s own `color` prop, the foreground tokens of Badge's
  `tint-danger`/`tint-severe`/`tint-warning` presets. Pinned by
  `IssueReportCard.test.tsx` (both rows share the identical tile class) and
  `IssueReportCard.severityColor.test.tsx` (which sev gets which token, and that a kind tile gets
  none -- checked against the React prop, since jsdom's `cssstyle` drops a `var(...)`-valued `color`
  outright and never reflects it through `style.color`, `style.cssText` or `getAttribute("style")`).

**A `reason` on a response beats the card's own empty state.** `PRsResponse`, `WorkItemsResponse`
and `DashboardResponse` may carry one, and `MyPRs` and `MyWork` render it as the empty state's
second line, under "No active pull requests" / "No work items assigned to you". The agent sends one only when the emptiness is a gap the reader
can close -- today, an identity it could not resolve -- never for a Tier 2/3 org, where empty is
the honest answer and the card's badge already explains it. That badge is `envBadge()` over the tier AND
the org's status, word, colour and sentence together: an `archive` org reads **Archive** (neutral) and a
`local` one **Local**, in green -- working from cards is a choice, and it is shown as one;
only an `active` org that tried and failed is yellow, and it is **Offline**, so one word means one thing.
The Dashboard's **Build** header wears the same badge.
**A failed read is drawn as one.** `MyWork` and `MyPRs` have three states for a list they could not fill.
*The tracker answered nothing* (`ok: false`, Azure DevOps): the shared `unanswered` tone of `EmptyState` -- plain,
a cloud-off icon, a polite status -- titled *Could not load the ADO work items* or *Could not load your pull
requests*, with the agent's one sentence as its detail, a backticked command as inline code. *Not set up*
(the route answers 503: the Space has no address to ask): the plain empty state, the card's own icon and no
role, because a missing setting is not a failure. *The agent did not answer*: the `unread` tone, the same
title with *... did not answer. Nothing was read.*, grey and announced as an alert. The **Build** panel's
pipelines (`ProjectPipelines.ok`, per repo tab) draw *Could not load the builds* in the same `unanswered`
tone, because a read that answered nothing degrades the panel and loses nothing, and the error tone is kept
for a serious failure (the panel's own *Could not load the dashboard*, when the agent did not answer, is
`unread`). The command and its exit code are the agent's log, never the card's. An answer with nothing in it
is the plain empty state -- on the Build panel, *No builds yet* -- and never a chart of "0 runs".
`MyWork.test.tsx` and `MyPRs.test.tsx` hold the three; `Dashboard.test.tsx` holds the Build panel's.
The Build panel reads none of `/dashboard`'s own `ok` and `reason`. They describe its pull-request and
work-item reads, whose failure `MyPRs` and `MyWork` draw from their own routes, so the panel does not
tell it a second time; `pr_count` and `work_item_count` are drawn nowhere (`docs/modules/ado.md`).
**A short list says what it is short of.** When some of the Space's repositories answered with rows and
others did not, `/prs` names those projects in `unanswered`, and `MyPRs` draws the rows with one quiet line
under the list -- `UnansweredLine.tsx`, first in the notes under the rows and above the open-threads note
(the panel's `footNote` when a filter hides every row), neutral foreground, never the error tone,
because the rows that loaded are real: *YourProject didn't answer; its pull requests aren't shown.* The
words are `unansweredLine` in `focusWords.ts`. No line where every project answered, and none beside the
failed-read state. `MyWork` has no such line: `/work-items` asks once, org-wide, as the CLI does, so its
read answered or failed whole. `MyPRs.test.tsx` holds it ("rows beside a project that did not answer"). Because the badge reads the status as well as
the tier, an archived org never wears a warning for doing exactly what it is configured to do. `EnvCard`'s **Identity** row is the
standing version of the same fact: the address the ADO routes filter by, and whether it came from
`config`, `branchUser` or `az`. Rendering a config gap as "you have no pull requests" is the bug
these exist for.

`AdoHome` renders the search-and-filters bar above the shell's grid and pre-fetches the two engagement
queries an archived org's cards need, so the grid gates once instead of flickering card by card.
`AdoSystem` renders the grid and nothing else.

**This module's known gaps** --
[Create PR on Azure DevOps needs the branch pushed](../docs/KNOWN-GAPS.md#create-pr-on-azure-devops-needs-the-branch-pushed)
and [Azure DevOps verbs are hidden, not gone](../docs/KNOWN-GAPS.md#azure-devops-verbs-are-hidden-not-gone) --
are listed once, in Known gaps, rather than twice. The repo filter never hides a card with no Azure
DevOps link: such a card stays in view under every repository. Two things here that look like gaps are not:
`ReviewPage` is mounted **and** fed, by the growth module's `/api/reviews*` and
`/api/review-preview`. With growth off those 404 and the page reads "No reviews yet" -- which is the
design, not a missing route. And `SprintVelocity` offers no "Run"
button, because `StressCheck` is not a key in the CLI's command table and every press would come
back `status: rejected`. `SprintVelocity` is a read of `status` and
`activity` and keeps its charts, its repo dropdown and its refresh. The history's team count already includes mine, so each daily bar is drawn as
my commits and the rest of the team and stands as high as the team's count; the footer's "Recorded as of" is the last
recorded day whatever its count; and the active days are out of the calendar days elapsed. What a real `StressCheck` verb
would have to be is written down in an open issue on the tracker.

## The growth module's surface

Routes: `/growth` (`GrowthPage` = `ReviewArchive` + `Goals`), `/growth/goals/:filename`
(`GoalDetailPage`), `/skills` (`SkillsPage`). Nav: **Growth**, matching `/growth*` and `/skills`.
No cards of its own; `ReviewArchive` and `SkillsSnapshot` are exported by name for the ADO module's
archive-mode home.

`api.growth.ts` injects its endpoints into the shell's slice and adds the tag types `Growth`,
`Resume` and `Reviews`. Three of those endpoints are reads of a CLI verb run through the bridge on
the agent's side (`/api/review-preview`, `/api/resume-preview`, `POST /api/review/generate`), which
is invisible from here -- they are ordinary queries.

`GrowthPage` is `ReviewArchive` and `Goals`, plus whatever fills its `growth` slot -- the deck
module's launcher. The 1:1 workflow is the communication module's.

## The communication module's surface

Routes and nav, all of them spelled once in `paths.ts`:

| Path | Renders |
| --- | --- |
| `/communication` | `OneOnOne` -- the one-panel landing page the `Meetings` nav points at, a `ListPanel`: chips for All, Current, Past and Archive; each entry opens the read view, and its menu holds **Edit or send** and, on a complete session, **Archive**, behind a confirm, through `POST /cmd/MeetingAgenda` |
| `/communication/1on1/:filename` | `ManagerDetailPage` -- read view, with an `Edit / send` button to the session page and **Archive** on a complete session |
| `/communication/sessions/new` | `ManagerSessionPage` -- scaffold and edit |
| `/communication/sessions/:filename` | `ManagerSessionPage` -- edit, the stage ahead (`Prep` / `Retro` / `Plan` through `POST /cmd/MeetingAgenda`, saving the notes first), **Archive** on a complete session, and the send. Reached from **Edit or send** in a meeting entry's menu and from `Edit / send` on the read view |
| `/growth/1on1/:filename` | **redirect**, filename forwarded |
| `/growth/sessions/new` | **redirect** |
| `/growth/sessions/:filename` | **redirect**, filename forwarded |

**The three redirects are not decoration.** The `/growth/` paths are the 1:1 pages' old addresses
(see History): the growth module does not serve them, and without a redirect every bookmark to one
would break. Two of the three are
components rather than plain `<Navigate>` entries, because a `<Navigate>` cannot read a route
parameter for you -- `useParams()` has to hand the filename across.

Route paths live in `paths.ts` for the repo's magic-string rule: a path that moves is changed in
one place, not found by hand in every `navigate()` call.

`api.communication.ts` adds the `Manager` tag type. `/env`'s `communication` block is typed **here**,
not on the shell's `EnvStatus`, for the same reason the tags are added here: it is this module's
vocabulary.

### The send button, and the write-back

The send lives on `ManagerSessionPage`, and its rule is a **pure function** -- `sendButtonState` in
`sendButton.ts` -- because there is no other way to check it. The alternative to asserting the rule
is pressing a button that posts to a real webhook.

| State | When |
| --- | --- |
| **absent** | `postRetroSummary` is false. The workflow does not include a send, so there is nothing to explain |
| **disabled** | The stage is not Retro, the recipient has no webhook, sending is off on this server, `## Sent` already records a send, or the Agenda holds only its placeholder -- and every reason that holds is rendered on the line below it, the recipient's first, from the moment the page opens, before Retro as well as at it |
| **enabled** | Retro stage, recipient configured, an Agenda with content, nothing under `## Sent` |

Disabled-and-explained rather than hidden is the point: a button that vanishes teaches nobody what
to set. The recipient's reason is its state in a few neutral words -- `Webhook not set`, or
`Sending off on this server` where `/env` reports `sendingOff` -- and the fix, with the environment
variable's name, is in the info icon beside it. Those words are the Environment card's too: both
read `recipientState.ts` ([`docs/modules/communication.md`](../docs/modules/communication.md),
"`/env`'s `communication` block").

A click posts

```jsonc
{ "caller": "ManagerSessionPage", "recipient": "<retroChannel>", "subject": "<session title>",
  "sections": [{ "heading": "Agenda", "body": "<the Agenda section>" }], "tone": "personal" }
```

and renders the engine's outcome inline -- all six statuses, because `disabled` and `skipped` are
answers rather than failures. **What goes out is the Agenda section and nothing else.** The Retro
holds a self-assessment, which is private reflection rather than a manager-facing note; a send that
took "the session" would post it the first time someone wrote one. `sendButton.test.ts` pins that.

**On `ok` it writes back.** The page `PUT`s the session with `append_sent`, and
`Sent to manager: <ISO date>` is appended under `## Sent`. The file records that the send happened
-- not this component's state, not a tracker. That is the same premise the whole store rests on, and
it is why `append_sent` exists as a request field rather than the client reading the file back to
add a line to it.

**The send and the record are two requests with two answers.** The send's outcome is reported
first, and a failed write-back separately as `sent; could not record it`, with the line to add by
hand -- so a send that landed never reads as a failure that invites pressing it again. And the button
is **absent on a closed session**: `GET /api/manager/{f}` serves `archive/`, `PUT` writes only
`current/`, so the detail carries `folder` and `sendButtonState` returns `shown: false` for
`archive` -- a send the file could never say happened is not offered.

## Portability

Everything committed under `web/` is subject to the same rule as the rest of the repo: **a clone
must be usable by someone who is not you.** No real name, no email address, no ADO org URL or tenant
id, no absolute machine path, nobody's name as a default.

The nav bar's `Avatar` is the case in point: it names nobody in `App.tsx` and reads
`env.displayName`, served by `/env` -- `branchUser`, else the local part of
`email` (configured, or resolved from `az`), else the neutral string `Toolkit`. A fresh clone with no `config.local.json`
greets nobody.

The Portability suite holds it here as everywhere: it scans `web/src` and `web/tests` (`*.ts`, `*.tsx`, and the smoke's `*.mjs`)
and the whole `agent/` package beside the PowerShell tree, and a line that genuinely needs an
exception carries `// portability-ok: <why>` in TypeScript ([Contributing](../docs/CONTRIBUTING.md)).

The same rule covers ports. `corsOrigins` is config (`config.default.json`'s `web` block), not a
literal in `agent/app.py`, for exactly this reason: a fixed pair of port numbers in source decides
for the next person which ports they are allowed to use.

## Tests

```bash
npm test
```

How many suites and tests the shell had at the last release is
[`docs/TEST-COUNTS.md`](../docs/TEST-COUNTS.md); what each suite guards is
[`docs/TESTING.md`](../docs/TESTING.md), which lists them all. The ones whose contract is worth a
paragraph:

| Suite | What it guards |
| --- | --- |
| `src/shell/registry.test.tsx` | The registry contract: a module whose flag is false is dropped and contributes no routes, nav or cards; a missing `features` map reads the same as false; a module with no `feature` is always on; module order is preserved across routes, nav and cards; a `hidden` nav predicate is honoured; a module that contributes nothing is not an error. And Home's tabs: cards grouped by the tab they declare, in strip order; an empty tab absent; the tab read from the address, `/board` as Cards |
| `src/modules/ado/homeTabs.test.ts` | Which Home tab each ADO card is on, as a table: active at Tiers 1-3 with sprint awareness on and off, `local`, archived with growth on and off, and not loaded yet -- and no card on two tabs |
| `src/shell/homeTabRoutes.test.ts` | Every Home tab is mounted: each `HOME_TABS` address has a route in some module's descriptor, and Home's nav entry is marked on it -- read from the source, so a tab cannot reach the strip and then draw NotFound |
| `src/shared/escapeRegExp.test.ts` | The one regex escape: text with every character a pattern reads as syntax, a stamp, a token and the empty string each match only themselves once escaped |
| `src/shared/usePersistedState.test.ts` | Surviving a remount, falling back rather than throwing on corrupt stored values or a stale `isValid` shape, localStorage that throws, and the updater form composing two updates in one batch instead of clobbering |
| `src/modules/ado/cliBridge.test.ts` | The CLI parameter contract: the exact argv each of the two dialogs produces, that a value with spaces stays one element, that a field left blank is omitted rather than sent as the script's own default, and that each of the four statuses renders as its own message |
| `src/modules/communication/stages.test.ts` | The three stages in one place -- the file's word, the badge's label, what comes next, complete only at the last -- so no page keeps its own list; and the one switch the session page offers, the stage ahead |
| `src/modules/communication/sendButton.test.ts` | The send button's three states -- including that it is **absent** rather than disabled when the workflow has no send, and that what goes out is the Agenda and never the self-assessment |
| `src/modules/growth/registry.growth.test.tsx` | The registry contract from growth's side: off contributes no route, nav entry or card; on contributes its three routes and its one nav entry, and no home cards of its own |
| `src/modules/communication/registry.communication.test.tsx` | The same from communication's side: off contributes nothing; on contributes exactly its seven routes, including the three redirects |
| `src/modules/ado/cardActions.test.ts` | What a card offers in the list and on the board, as a table: an ADO card and a card with no work item at every state, with Azure DevOps on and off -- every action present, which are disabled, and each one's reason. Absent is not disabled: Open on the tracker and Create PR are absent where they can never apply, and Create PR is disabled, naming `ThreadHash`, while no commit is recorded; no item says Land on any card, on either tracker and with ADO on or off -- a card is finished by Archive (move to Done) |
| `src/shared/rowVocabulary.test.ts` | One vocabulary for every row's menu: reads every source file and fails on a row action typed by hand, an own move that is a vocabulary move under another word or wears its icon, a word on two records, and a README that disagrees -- and proves it on rows written wrong on purpose ([One vocabulary for row actions](#one-vocabulary-for-row-actions)) |
| `src/modules/ado/logChart.test.ts` | The Log card's chart puts the oldest day on the left whatever order the agent serves entries in, and its badge says `latest 500` only when the answer was cut at the cap and nothing narrows it |
| `src/modules/ado/promptFilters.test.ts` | The predicates the list and the board share: state -- a lane keeping the cards the Board draws in it, by tracker -- sprint, text -- an exact id, a substring, the words in any order and never a typo -- type with Untyped inside All, the type row counted from the cards, and the unlinked cards a repo filter hid; which project a card shows under, as a table -- an exact project, one whose name another starts with, an encoded name with a space, another case, the visualstudio.com address, a collection in the path, a project's name elsewhere in the link, no link, a GitHub link, a link with no `_workitems` part; and linkedness as a table: All / Linked / Custom over ADO-born, GitHub-born and custom cards, composed with the other filters, counted from the cards, and when the row is drawn -- a mixed Space, never an all-custom or all-linked one unless a filter is active |
| `src/modules/ado/typeRowPanels.test.tsx` | The drawer's type row, by panel, as one shared table (`fixtures/type-row-panels.json`): every chip -- each configured type, including the ones no fixture work item has (Feature, Spike, Meeting), and Untyped -- by Active Cards, My Work, PR Comments and My Pull Requests, through the predicates each panel filters with; and through the ado module's Focus tab, which hands the chip to every panel but My Pull Requests |
| `src/modules/ado/typeRowPanels.render.test.tsx` | The same table drawn in My Work, PR Comments and My Pull Requests, each panel built by the ado module's Focus tab under the chip: the rows each chip keeps, the filtered empty state where a chip keeps none (`No work items with Type "Meeting"`, `No PR comments with Type "Meeting"`), every pull request under every chip, and a review row whose card is not in the card list showing under All only |
| `src/modules/ado/TrackerBadge.test.tsx` | The card's tracker chip as a table: `github` wears **gh**, `ado` wears **ado**, and `none`, an absent field (an older agent) or an unknown word wear nothing |
| `src/modules/ado/Board.badge.test.tsx` | The board's card face in a mixed Space: a GitHub-born, an ADO-born and a custom card each wear their own chip, the custom one none |
| `src/modules/ado/Board.progress.test.tsx` | The board's checklist bar named after its card in the list rows' words -- `<title>: 2 of 3 checklist items completed`, `1 checklist item` for one, no bar with no checklist -- while the tile's visible count stays its terse `n/m` |
| `src/modules/ado/filterCount.test.ts` | The Filters count as a table, for a tab whose filters are a slot's rows: a choice counts only when it is off its default and only on a row the tab's panel draws -- the five card choices, the repo row alone, the Issues tab's six axes, Design's kind and Docs' folder; the search counts inside a panel, and on the bar's toolbar (`searchOnToolbar`) it does not |
| `src/modules/ado/needsYou.test.ts` | The "Needs you" rule as a table over votes, roles and thread counts: a reviewer with no vote (named, or through a team) needs you and one who voted does not; your own pull request needs you on a waiting-for-author or rejected vote or open fetched threads, and not when every thread is resolved; comments never fetched are not counted, and those rows are the ones the quiet line counts; both roles at once; a draft out for its reviewers and under the author rule for its author; a declined review out, unless the author rule holds; Azure DevOps's five votes by name |
| `src/modules/ado/focusWords.test.ts` | Focus's default-view words, singular, plural and none: the two empty states' titles and sub-lines, the Show all buttons, and the line naming the pull requests whose threads were not counted |
| `src/modules/ado/focusChoices.test.ts` | Focus's two choices in the address: no key shared with the Issues' axes, the card filters or the search, a bare address is Active and Needs you, a default is never written, a role that is not a choice reads as the default, and a Space switch's reset clears every set in one step |
| `src/modules/ado/filteredEmpty.test.ts` | A Focus panel's filtered empty state, as a table: the title for each combination of a search and the filters in force (a search alone reading `No work items matching "login"`, as before; then `with Type "Bug", Project "Web" and Work state "Resolved"`), `N hidden by the filter.` under it, plural once the title names more than one filter, and which filters are named -- each that hides a row the search shows, never one that hides none |
| `src/modules/ado/focusFilterAxes.test.ts` | The Focus tab's axes as data: the order (Type, Project, Card lane, Work state, PR role), an axis only for a panel the tab holds, every default with no chip, a chip only off the default, Work state's Active first and All states last, PR role's four choices, a Work state or a card lane in force that no row carries still offered (no cards at all included), Card lane offering every lane the board draws in its order, a GitHub board's Backlog first, then a lane a card is in that the board does not draw, an Azure DevOps board counting a Backlog-state card under Active, a project counting only its own cards when another's name starts with it, every choice counted, a zero included, but Type's: no Type chip carries a count on Focus, All included, while the Board's (`countTypes: true`) are counted and the other rows keep theirs |
| `src/shell/cardFilters.test.tsx` | Where the shell's card filters live, as a table: the address on every Space -- Azure DevOps, GitHub, local or tracker-less -- nothing read before `/env` answers; a GitHub Space reading and writing them there too; the projects the Project axis can name, a table -- a Space's declared ones on Azure DevOps or a local Space, none on GitHub or before `/env` (`cardFilterProjects`); every value read from the address (a reload opens on it), a bare address the defaults rather than the store's values, a value the Space cannot name read as All on each axis (`cardChoicesOf`, a table: a valid, a bogus and an empty value per axis, any project on a Space that declares none, and `Backlog` as All on an Azure DevOps Space, whose Board draws no Backlog lane), the setters writing the address with a default never written, and the setters keeping their identity while the address changes |
| `src/modules/ado/Board.planFilters.test.tsx` | The Board's Release, Sprint and Tag are the shared bar's axes, on the real Home page with the real Board under the shell's own hook: no combobox on the Board, a choice made in the bar goes to the address (`?release=`, `?sprint=`, `?tag=`), one in the address filters the Board, draws a chip and survives a reload, and Clear all and a Space switch take it out; a value no card carries reads as All, a tag matches ignoring case and its chip names the card's spelling, each choice's count is over all the cards, and carried to Focus the choice is ignored there -- not counted, and left in the address by Focus's Clear all -- and kept for the way back |
| `src/modules/ado/Board.address.test.tsx` | The address reaches the cards: the shell's `useCardFilters` hands the address's choices to the real Board through the shell's provider, and `?type=`, `?lane=`, `?project=` and type and lane together draw only the cards they keep, while values the Space cannot name draw every card -- and on a GitHub Space a project the Space declares is one of those, so `?project=` there hides no card |
| `src/modules/ado/Board.laneCounts.test.tsx` | A narrowed Board's lane counts, on a GitHub and an Azure DevOps Space, the Board beside its bar: with nothing in force each lane's head and accessible name carry the number alone; a choice in the address (`?type=`) or the search words make every lane read "`<shown> of <total>`", an empty lane "0 of 0" included; Done draws no count either way |
| `src/modules/ado/Board.done.test.tsx` | A drop on Done asks one question, Are you sure? `Archive card "<title>"?`, Cancel or Archive; Cancel runs nothing; on Archive a card with a pull request asks `Land -WhatIf`, then runs `Land` when it merged and `Archive` otherwise, and a card with none runs `Archive` without asking; a refusal from `Land` is the result line. The result line says the item closed only when `Land`'s last line says `close=closed` (`Work item #141 closed.`, `Issue #88 closed.`), stays open when the card was only archived, and gives `Land`'s own reason when it skipped the close: `This Space has no tracker, so there is no issue to close.`, `Work item #141 is already closed.` |
| `src/modules/ado/everyLane.test.tsx` | The Card lane row on a GitHub and an Azure DevOps Space's Board, drawn beside the real Board: every lane the Board draws but Done, in the Board's order, a lane no card is in at 0 (Backlog on GitHub, Code Review on both), and choosing that lane -- by its radio or by `?lane=` -- writes the address and shows the lane empty, its count "0 of 0"; and with a Backlog-state card, `?lane=Active` leaving the Active lane as it is with nothing chosen and the row counting the card where the Board draws it (under Active on Azure DevOps, its own Backlog on GitHub); and `?lane=Backlog` reading as All on Azure DevOps -- no chip, no count on Filters, every card drawn -- while it still chooses Backlog on GitHub |
| `src/modules/ado/projectCounts.test.tsx` | Project's counts on Focus and on the Board, drawn: cards -- All every card, each project once however many repositories, and each project's count the number the Board's own project filter (`filterPrompts`) keeps, a card with no tracker link under every project, and Type's chips drawn with no count on Focus, All included, and counted on the Board |
| `src/modules/ado/FocusFilterBar.test.tsx` | The Focus tab's bar: the search's words, the defaults drawn selected with no count and nothing in the address, a choice off its default written and counted, a choice read back from the address, Card lane and Type in the address as well, counts with a zero dimmed and never disabled, an address's Work state no item carries drawn selected, and Clear all -- with no history entry when the address holds no Focus choice |
| `src/modules/ado/PageFilterBar.test.tsx` | A GitHub Space's search-and-filters bar: on Issues the panel's groups in the design's order, the chips and the count drawn from the address, a value that is not a choice read as the default (a table, one row per axis), a radio writing its axis and never a default, × and Clear all taking choices out of the address, typing replacing `q` so Back steps over the letters and the box follows, the panel's open state never in the address, a per-browser key ignored, the agent asked with one stable object that only status and assignee change, a zero chip dimmed and still chosen; `activeFilterCount` on the bar being one per chip on every shape, the search never counted; the Board's card filters as axes -- Type, Tracker link in a mixed Space only and Card lane, no Project -- a radio writing its axis and never a default, the chips and the count drawn from the address, Clear all emptying it, a value the Space cannot name read as the default, and a lane in force with no card in it kept; Design's and Docs' rows in the slot with their own search, the search left out of their count, and Stats disabled |
| `src/shared/FilterBar.test.tsx` | The shared frame with axes as data: the toolbar's order, the panel the button controls and its chevron, the count as "Filters n active" with the search never in it, a page's own count, the active chips after the button, shown open or closed, absent at the default, × resetting one axis, Delete and Backspace removing a chip with focus moving to the next and back to Filters after the last, Clear all, Clear all offered for words alone, each axis a radio group named by its label, Close and Escape returning focus to Filters, the slot, a tab with nothing to filter, and the room below the bar, added at the panels' breakpoint and nowhere else |
| `src/shared/filterAxes.test.ts` | The frame's rules as tables: the active chips from the axes and their values -- the Filters count is one per chip -- defaults never a chip; and "x of y" |
| `src/shared/useUrlFilters.test.tsx` | The address as the one source: what is read (a value that is not a choice is the default), what is written (no default, no invalid value, other parameters kept), an axis change pushing and the search replacing, two writes with no render between them both landing, through one instance or through two under the same router (and never across two routers), a write the page never rendered left behind by a link away (to an empty search or the same one), the same values object while the address holds still, and a reset that replaces and, with nothing to reset, does not navigate |
| `src/modules/ado/Billing.test.tsx` | Daily Activity's week stepper: it opens on this week with *Later week* disabled, one step back asks `week=last`, three back ask that week's Monday to Friday as `since`/`until`; Monday found as the script finds it (a Sunday ends the week before) and a week in another year named with its year; the agent's `error` shown as the week that could not be built; a day's items, drawn without bullets, keep `role="list"` |
| `src/modules/ado/billingNote.test.ts` | The sentence under the week on Daily Activity: what it was built from, and the cards that are NOT on it and why -- singular and plural, silence for a count of zero, and the git clause only for a hub that has git |
| `src/modules/ado/useArchiveCard.test.tsx` | Active Cards' Archive asks the board's Done question -- Are you sure?, `Archive card "<title>"?` (the dialog described by it), Cancel and Archive, no Land or Submit button; merged, Archive asks `Land -WhatIf` then runs `Land` and the result line says the item closed; not merged, or a tracker that does not answer, it runs `Archive` with the card's file and says the item stays open; no pull request, it archives without asking the tracker; a refusal from `Land` is the result line, in the verb's words; Cancel runs nothing |
| `src/modules/ado/useBillableToggle.test.ts` | The toggle offers the opposite of what the card says now, and says what the change means for Daily |
| `src/hooks/useFacePref.test.tsx` | A browser that refuses storage: with `localStorage.getItem` throwing BEFORE the Face store is imported -- its read runs at module scope, in the shell, through the logo -- the store answers the default face and the logo renders; with `setItem` throwing, a chosen face holds for the session and nothing is kept |
| `src/hooks/useCurrentTheme.test.ts` | A theme choice in a browser that refuses storage: with every storage call throwing, a chosen theme holds for the session, and a fresh load of the store answers the default again; where storage keeps, a fresh load answers the choice |
| `src/landing/landing.test.tsx` | The landing page's words are the README's: each piece read out of `README.md` and `THIRD-PARTY-NOTICES.md` is found there as written, a README missing a piece is refused by name, and the page draws exactly those words, band by band, with band 3 absent while it is held ([The landing page](#the-landing-page)) |
| `src/shell/kinds/panelStructure.test.ts` | The panel rules over every source file: Fluent `Card` only in `PanelFrame`, `PanelFrame` only in the kinds, the pager only in `ListPanel`, `ScenePanel` only in the Lounge, and no height, page size, tooltip, link, subhead, item or body of its own in a file that fills a kind -- with the panels not yet moved on named lists held exact, and the checker run over sources written wrong on purpose |
| `src/shell/pageRows.test.tsx` | A page's rows of panels: every panel directly inside exactly one `[data-panel-row]`, the page holding rows only, a row of at most two, the gaps as Fluent tokens that are multiples of 4 px, and no margin on a page, a row, a panel, a list or an item -- for the Studio page, the System page's grid and the Growth page |
| `src/shared/TabRows.test.tsx` | A page's tab rows: `TabRows` one marked wrapper (`[data-tab-rows]`) with its rows directly inside, its padding the control rows' one space (`controlRowsSpace`, the same as under a list panel's chips) and its gap a Fluent token that is a multiple of 4 px, and every `TabList` under `src/` inside a `TabRows` with no className or style of its own |
| `src/modules/ado/systemPanels.test.ts` | The System page's panels, read from `systemCards`: each that draws a list is a `ListPanel` (Test Health and the Log, so a row's two panels are one height), and a panel that is not one and draws rows is named with its reason (Environment, Modules, Burn) |
| `src/shell/kinds/modulePanels.test.ts` | Every module's panels and pages, read for their kind with the reader `systemPanels.test.ts` uses (`panelKindFacts.ts`): a file under `src/modules/` that draws a panel or a page and maps entries to elements is a `ListPanel`, unless it is named with its reason on one of three lists held exact -- a fixed set of status, stat or chart rows; a page, a form or a scene whose rows are not records; a list of records not yet moved (Home's pull requests, review comments, milestones, deploys, builds and the matches inside a design search, and Team Agile's Releases). The twelve list panels are named, and the reader is tried on three shapes It cannot see a list split across files (the frame in one, the `.map()` in the other), so each such file is named on a fourth list, `ROWS_THROUGH_CHILDREN` (the Design tab's list and the Standup's agenda lanes), held exact. |
| `src/shell/kinds/listRoom.test.ts` | The room a list has, from boxes handed in: from the list's top under its padding down to the foot, what sits above it and a line under the foot each taking its height, the foot row's room kept free while none is drawn, and nothing where the panel has no fixed height or there is no layout |
| `src/shell/kinds/ListPanel.test.tsx` | The measured page size -- the formula at several rooms down to one item, the component following a handed-in room, watching the panel and what sits above the list, and keeping the page's first item in view when a resize changes the page; the page size as a sum over the panel's chrome, a full page always fitting and one more item never, four full items under one chip row at the one panel height, and more chrome never a bigger page; the pager at five and not at four, its `Page 2 of 5` and arrow keys; a chip, the search and a picker each returning to page 1, the page clamped when the list shrinks; `empty` against `filteredEmpty`; the header, foot, status and lead slots; the compact density (five a page, no description band), a smaller page under more chrome, and the panel's height the same at every density; and nine things a panel cannot say, as compile errors |
| `src/shell/CardItem.test.tsx` | One item shape whatever the text: the same classes with a long title, a long description and none; the title's one line, the description's two and the line item's one line each read from the rules of that element's own classes, so another component's clamp cannot stand in for it, and the text whole in the DOM; a plain element, not a Fluent `Card`; a plain-text title with no tooltip; one exposed action and the menu; the meta band's thumb, progress, badges and text; the meta band one gap under the description -- a track of the item's grid, the band on the row after it, no margin on a band, the same under one line, two or none; the compact item, the title line and the meta band at one shorter height; the one-band line item |
| `src/modules/ado/PromptStatus.test.tsx` | Active Cards as a list panel: four card items a page, the checklist's progress and the facts in the meta band, Open the way in, the state picker, and the two empty sentences |
| `src/modules/ado/PromptStatus.lane.test.tsx` | An item's lane badge names the lane the Board draws the card in (`laneFor`): a Backlog-state card reads Active on an Azure DevOps Space -- by the Space's own name for that lane where it renamed it -- and Backlog on a GitHub Space |
| `src/hooks/usePagination.test.ts` | Clamping a page that is out of range, paging independently of the filtered set's size, and controlled mode where the caller's `onPageChange` is the only writer |

The per-module registry tests mock **every** module, not only their own -- see
[Every registry test mocks every module](#every-registry-test-mocks-every-module).

### The smoke test

`npm run smoke` drives both halves together in a real browser, against the fixture hub, and is
what proves "off means absent" from outside the app. **How to run it** -- the one-time Chromium
download, the servers, the port it drives and the orphaned-dev-server trap -- is
[`docs/TESTING.md`](../docs/TESTING.md), "The smoke test needs a browser, two servers and a hub"; the
`-Fixture` switch is [the command reference](../docs/CLI.md#the-other-two-halves). In short, one
command per mode:

```powershell
tkWeb -Dev -Fixture                 # then: npm run smoke
tkWeb -Dev -Fixture -Modules on     # then: npm run smoke -- --modules=on (alias: npm run smoke:modules)
tkWeb -Dev                          # afterwards: back on your own hub
```

`-Fixture` restarts this checkout's agent as a test run and hands it a temporary copy of the fixture
hub (removed by `tkWeb -Stop`), its Space and the flags through its environment, with no
`TEAMS_WEBHOOK_*` -- neither `config.local.json` nor the tracked fixture hub is ever written. That matters to the web half because the send button's state is read from the
**agent's** environment (`/api/env` -> `communication.recipients[].configured`), which no `unset`
in your shell reaches. The smoke refuses before it starts, exit 2, if `/api/env` reports any
recipient `configured: true`, and it never presses the send button either way. The rest of this
section is what the web half asserts.

**Two modes, because "off means absent" has two halves.** `--modules=off` is the default: every
flag false, and the assertions are absences. `--modules=on` expects the agent to have been started
with `features.growth` and `features.communication` both true, and asserts the modules are there --
nav entries, pages, the fixture hub's own data, and the send button's disabled state. It does not
configure `features.organize`: it reads that flag off `/api/env`, and with Organize on it expects an
**Organize** nav entry and the fixture sessions on `/organize`, where communication's Meetings card
sits, rather than a Meetings entry.

The flag does **not** configure the agent. It says which configuration the run is asserting, and a
mismatch fails loudly. A smoke that silently adapted to whatever happened to be running would prove
nothing about either state.

**A mode with its own servers: `--studio`** (`npm run smoke:studio`). Some claims are about the
agent's configuration CHANGING -- a flag flipped under a running agent, read on the next request --
and a smoke must never change the configuration of servers someone else started. So this mode needs
nothing running: `tests/smokeStack.mjs` copies the package's runtime parts into a scratch folder,
copies `Tests/fixtures/hub-spaces/config.local.json` in (a leftover `"features": { "studio": false }`),
starts that copy's agent as a test run on `Tests/fixtures/hub-spaces/hub` and a Vite of this `web/`
proxying to it, and stops both and removes the scratch at the end. Every change after the start is
`PUT /api/config` -- the settings drawer's road, through the bridge -- never a file write. The cases
(`tests/smokeStudio.mjs`): the Studio tab and its Spaces card are there with the leftover line; a
module flag set true then false shows its nav entry on a reload and drops it on the next, the
agent's process the same throughout (`flipCase`, built to be shared); and the Spaces card's tags --
each count and the chip's total, each filter's rows, the tags and the header holding their boxes as
the filter changes, the choice kept after a reload, a fresh browser context opening on All.
`docs/TESTING.md` has the why at length, and the ports and interpreter switches.

CI runs this mode in the web job on Ubuntu, so every change that reaches the web half runs it; the
`--matrix` and `--a11y` modes run for the same changes in the browser job beside it on Ubuntu, and in the
Windows job (`docs/TESTING.md`, "In CI").

**`--matrix`** (`npm run smoke:matrix`) runs on the same kind of servers, over `Tests/fixtures/hub`:
each module flag alone on -- its nav entry, page, data and source there, every other module's absent and
never requested, one new browser context per pass, the cases being `docs/SCENARIOS.md`'s "The nav, by
module" rows; the board's lanes by tracker, four on the fixture's Azure DevOps address before the passes and
five, Backlog first, on the GitHub one after them; `flipCase` on the Lounge; and each choice kept in browser storage (the Spaces filter, the
Reminders filter, the theme, the Lounge's tic-tac-toe) in a fresh context and in one whose
`localStorage` and `sessionStorage` throw on access. Chromium only, and opt-in because every flag write
is a `Config` run through the bridge.

**`--a11y`** (`npm run smoke:a11y`) is the accessibility audit, on the same kind of servers: every
module flag off and then on, each in `seaglass` and `aurora` (the theme set in storage before the app
runs), axe-core (`@axe-core/playwright`) on every page the registry mounts in that mode. It prints the
findings grouped by impact -- page, theme, mode, rule, selector, help URL -- and a one-line count, and
exits 1 on any serious or critical finding: a gate, separate from the default smoke because a run
takes about ten minutes. `docs/TESTING.md` has the detail.

**`--first-run`** (`npm run smoke:first-run`) is the first tutorial card's move, on the same kind of
servers with a COPY of `samples/hub` as the hub (the way `Start` makes one): Demo's board shows the card
alone in Backlog, the drag lands it in To do, and the file is read back from `demo/current/`.

**`--org`** (`npm run smoke:org`) is the Org tab's writes, on the same kind of servers and a copy of
`samples/hub`: axe over the saved org and the seat dialog, a vacant seat Assigned through the dialog (focus back on
its new Change), the Small preset saved as a draft through **Use this org**, then made active through the **Active**
dropdown, with `org.json` read back after each.

**A second axis: the viewport.**

```bash
npm run smoke                          # desktop, 1400x900 (the default)
npm run smoke -- --viewport=mobile     # 430x932
npm run smoke -- --viewport=both       # desktop, then mobile; every line tagged
```

Every check runs in whichever viewport is current, and each route adds one more: **the document is
never wider than the window**. `document.documentElement.scrollWidth <= window.innerWidth`, asserted
per route, is the whole class -- the Face card's grid, the nav row, and whatever is added next. A
phone that scrolls sideways is the defect; scrolling to reach the content is not a workaround.

**And it can keep the picture.** `--shots=<dir>` writes one full-page PNG per route it visits, per
viewport, into `<dir>/<viewport>/<route>.png`:

```bash
npm run smoke -- --viewport=both --shots=shots/gate8
```

`web/shots/` is **gitignored**. A screenshot is evidence for a gate, not an artifact of the repo:
it belongs to the machine and the hub that produced it, and a committed one would be a stale picture
of a page that has changed. The file names are the routes (`home.png`, `system.png`, ...) with no
timestamp, so two runs of the same folder diff cleanly in an image viewer -- the folder is the run.

It is not a verb and it drives nothing extra: the smoke already visits every route the shell and the
enabled modules serve, and this saves what is on screen when it gets there. `VERIFY.md`'s Gate 8
names it as the way to keep a visual record of "your real cards render".

The layout rules that keep it true, so a new card does not lose them: a card and a grid child carry
`min-width: 0` (the default is the content's width, which is what pushed the page wide), a picker
wraps with `repeat(auto-fit, minmax(...))` rather than a fixed column count, and the themed
background is on `<body>` -- a background on a container is only viewport-wide, so any overflow
showed as a white band rather than as the page it belongs to.

The fixture hub is deliberately boring: two cards under `test/current/`, one Active and one Code
Review, no toolkit inside it and no `.git`. That last part is the point -- it is the arrangement
`promptsRoot` exists to support, and a hub that is not a git repository must still serve every
Tier-2 route. It also carries the two modules' fixtures, which the smoke test's growth checks prove
go **unread** while the flag is off: `growth/current/` (one artifact per type), `reviews/`,
`resume/resume.md` and `manager/current/` (three sessions, and deliberately no `archive/`).

**With the flags off**, what each check proves (the per-route width checks and the Home-tab checks
come on top of these; the totals are in [`docs/TESTING.md`](../docs/TESTING.md)):

| Check | Proves |
| --- | --- |
| `/` renders both fixture prompts | The chain works end to end: browser → Vite proxy → agent → a hub that contains no toolkit |
| `/` shows the Active and Code Review states | The Python parsers derive state from file content, and the card renders it |
| `/system` renders `EnvCard` with a tier badge | `/env` answered, tier resolved, and the system page is built from the module's `systemCards` |
| No Growth nav entry | A module that is not in the registry contributes no nav entry |
| `/growth` renders no growth page | An unmatched route renders nothing rather than erroring -- "off" is absence, not a 403 |
| No Meetings nav entry | The communication mirror of the same, from a browser rather than from `registry.communication.test.tsx` or the agent's 404s |
| `/communication` renders no 1:1 page | The route half of communication's absence |
| **No growth data was requested** | The data half of "off means absent", checked at the network layer: with the flag off, nothing asks the agent for `/api/growth`, `/api/reviews`, `/api/resume` or `/api/review-preview`. This is the one an in-app assertion cannot make |
| **No 1:1 data was requested** | The same, for `/api/manager` and `/api/comms` |
| **No growth / communication / organize / lounge source was requested** | The bytes half of "off means absent": with the flag off, nothing under `src/modules/<id>/` but the descriptor (`index.tsx`, `paths.ts`) is served in dev, and no chunk named after one of the module's parts is served from a build. The part names are read off the module's folder at run time, so a new page is covered the day it is added |
| No page errors across the routes | Nothing threw while proving the others |

**With `--modules=on`**, the first three checks are the same; the rest are the presences:

| Check | Proves |
| --- | --- |
| Growth nav entry is present | Turning the flag on adds the nav entry, not only the route |
| `/growth` lists the three fixture artifacts | By title -- so a page that renders against an empty or a different store fails rather than passing on the heading |
| growth data was requested | The data half from the other direction: something really asked the agent |
| `/skills` renders | The module's third route is mounted, not only its first |
| Meetings nav entry is present | Communication's nav entry appears with its own flag -- or, with `features.organize` on, the Organize entry does instead |
| `/communication` lists the three fixture sessions | The fixture hub's `manager/current/`, read through the agent (on `/organize` when Organize is on) |
| `/communication` shows each session's stage | Plan, Prep and Retro -- the **stage label**, not the raw value in the file, which is `draft` for the first one |
| 1:1 data was requested | `/api/manager` was actually called |
| The retro session has a send button | The third state of `sendButtonState`: shown, because `postRetroSummary` is on |
| The send button is disabled | And an **enabled** one here is a reason to stop: it means a live webhook is configured in the agent's environment |
| The send button says why | Its reason is the recipient's state in a few neutral words: `Sending off on this server` on a server started as a test run, which the fixture one is, or `Webhook not set` on any other. The button is never pressed |
| The send button's reason is not an instruction to set a variable | The variable's name and the how-to are behind the info icon beside the reason, not in the reason itself |
| Each meeting entry's menu offers Edit or send | The page the send button is on can be reached from the list: every entry of the Meetings panel has a `...` menu, and each menu holds **Edit or send** |
| The read view offers `Edit / send` | And from the page a row lands on |
| `Edit / send` lands on the session page | The button is pressed -- it navigates, it does not send -- and the URL is `/communication/sessions/2026-02-05.md` |
| Exactly the complete session offers Archive | Presence in one of three entries' menus, never chosen: choosing it and confirming runs `MeetingAgenda -Close` and moves a file in the committed fixture hub |
| No page errors across every route visited | Nothing threw while proving the others |

It uses raw `playwright`, not `@playwright/test` -- chromium, `domcontentloaded`, then wait for the
app's own `Loading toolkit...` gate to clear. Waiting on the app's gate rather than a timeout is
what keeps it from being flaky on a cold agent.

## Production

Two paths, both serving the same `dist/client`:

**Docker.** `docker compose up -d --build` builds the SPA and serves it from nginx: host port 5174, published on the loopback only (`127.0.0.1:5174`),
container 5173, with `/api/` proxied to `host.docker.internal:<web.agentPort>`. The agent is **not**
in this compose file -- it runs on the host, and `extra_hosts: host.docker.internal:host-gateway` is
what lets the container reach it. The port is not in the image: `nginx.conf.template`
carries `${P20_AGENT_PORT}`, the nginx image's entrypoint substitutes it at container start
(`NGINX_ENVSUBST_FILTER=^P20_` keeps it off nginx's own `$host` and `$uri`), and
`docker-compose.yml` passes the variable in from the shell that ran it -- `tkWeb` exports it from
the merged config first; a `docker compose up` typed by hand with nothing exported gets the shipped
default the compose file names.

It follows that **the BUILD must not need the port**: the builder stage has neither config file
(the context copies `consts.json` and `web/`; `config.local.json` is dockerignored) nor the variable
(compose passes it as `environment:`, read at container start, not as `args:`). So `vite.config.ts`
spreads the proxy block in for `command === "serve"` alone -- resolving the port while `vite build`
constructs the config would stop the image building -- and `npm run test:config` asserts both
halves.

**The container is not a dev server.** It serves a static production build. Editing source on the
host changes nothing until `docker compose up -d --build` runs again. This is the single most
common "why doesn't it see my edit".

**The agent.** If `web/dist/client` exists, `agent/app.py` mounts `/assets` from it and serves
`index.html` as the fallback for every non-API path -- and an unmatched `/api/...` path is a JSON
404 naming the path, not the page. One process, no nginx, no Docker. It is a
no-op in a dev checkout, because `dist/` is gitignored and nothing builds it for you. The directory
is checked at **import** time, so an agent started before `npm run build` serves no UI until it is
restarted.

**The build stage runs Node 24** (`node:24-alpine`), the same major the repository states everywhere else (`.nvmrc`, `web/package.json` `engines`, `docs/QUICKSTART.md`); the serving stage is `nginx:alpine`, which carries no Node. A bump of the repository's Node line moves the first `FROM` in `web/Dockerfile` with it. Built and smoked on Windows with Docker 29 and Compose v5: the image builds (105 MB) and `npm run smoke -- --port=5174` reads clean against the running container.

**This Docker path is for Docker Desktop (macOS, Windows), not for native Linux Docker Engine.**
Docker Desktop runs containers inside a VM whose networking gives `host.docker.internal` a special
resolution that reaches a listener bound to the host's loopback -- which is why the two runs below
work. A native Linux Docker Engine has no such VM: `host-gateway` resolves `host.docker.internal` to
the container's real bridge-network gateway address, a different network namespace from the host's
loopback interface, so the agent's loopback-only bind (`docs/ARCHITECTURE.md`, "Trust model") is not
reachable from the container through that route. This is how Docker's own bridge-network model works,
not something that needed a Linux host to discover -- nobody has run this image on one. On native
Linux, run the agent and the web UI directly on the host instead: `tkWeb -Dev`, which already works
there (`docs/QUICKSTART.md`, "Supported platforms"). An opt-in, non-default bind address that would
let the Docker path work on native Linux too is not built. Known gap:
[Docker does not reach the agent on native Linux](../docs/KNOWN-GAPS.md#docker-does-not-reach-the-agent-on-native-linux).

**Verified by a run (2026-09-16).** On a Mac with Docker Desktop 28.3.0 and Compose 2.38.1: the image builds (104 MB),
`http://localhost:5174/` serves the built `index.html` with the hashed asset the build emitted, the
deep link `/system` returns the app rather than an nginx 404, and `/api/env` through the container
returns a payload byte-identical to `curl` straight to 4100 -- so `host.docker.internal:host-gateway`
does reach an agent on the host. The rebuild claim was tested rather than inferred: changing
`index.html`'s `<title>` on the host changed nothing in the container until
`docker compose up -d --build`, and then it changed. The agent's own path serves the same
`dist/client` on 4100 with `/api/env` and `/api/status` still answering JSON, so the `/{path:path}`
fallback does not shadow a registered API route.

**The healthcheck asks for `127.0.0.1`, not `localhost`.** In this image `localhost` resolves to
`::1` as well as `127.0.0.1`, while `nginx.conf`'s `listen 5173;` binds IPv4 only, so a healthcheck
on `localhost` reports a container serving perfectly on the published port as `unhealthy`. And an
**unmatched** `/api/` path is a JSON 404, not the SPA with 200: the agent's catch-all is registered
after the API router and refuses the API prefix; `Tests/test_app_serving.py`
holds it with a scratch `dist/client`.

## Stack

React 19 · Fluent UI v9 (`@fluentui/react-components`, `makeStyles`/`tokens`) · Redux Toolkit +
RTK Query · React Router 8 (`react-router`) · Recharts · react-markdown 10 + remark-gfm + rehype-raw + rehype-sanitize · Vite 8 · Jest 30 +
ts-jest + Testing Library · Playwright (the raw package) · TypeScript 6.0, because ts-jest and typescript-eslint do not accept 7 ([The web UI is on TypeScript 6](../docs/KNOWN-GAPS.md#the-web-ui-is-on-typescript-6)). Node 24, the active LTS, from 24.22.0 (`.nvmrc`, `engines`): on 24.21 a jest worker is sometimes killed by a crash in V8 ([Contributing](../docs/CONTRIBUTING.md)); verified on 24.22.0. Lint is ESLint 10 with typescript-eslint; `eslint-plugin-react` still declares a peer range that ends at ESLint 9, so `package.json` `overrides` hands it the root's ESLint, and `eslint.config.js` reads React's version from its package because the plugin's `"detect"` calls an API ESLint 10 removed. `overrides` also pins `re2js` to 2.8.7, a patch release with a security fix, because `markdownlint` 0.42.0 (under `markdownlint-cli2`) pins 2.8.6 exactly; drop it when a `markdownlint` release allows 2.8.7. `minimatch` has no override: 11, the fixed release, is a major version, and `eslint-plugin-react` calls 3.x's default export as a function, which 11 does not have, so five of its rules would crash ESLint the day one is turned on.

Fluent and RTK Query are whole-app dependencies, not per-card ones. A fork that wanted a different
stack would be rewriting the views, not relocating files.

## History

What changed under a name, an address or a stored key that someone may still hold:

- **2026-09-16** -- the communication module took the 1:1 pages out of growth; their old addresses,
  `/growth/1on1/...` and `/growth/sessions/...`, are the three redirects to `/communication/...`.
- **2026-09-17** -- navigation shortcuts (`aliases.<Name>.path`) became machine keys, settable from
  the Configuration section.
- **2026-09-18** -- the communication nav entry was renamed from `1:1s` to **Meetings**; the
  Configuration card left `/system` for the settings drawer (it was `ConfigCard`, the fifth system
  card).
- **Before the bridge** -- `POST /api/create-ado-item` and `POST /api/resolve-bug` were native agent
  routes that built their own command strings; they were retired
  as duplicates of bridge calls, and the two dialogs' mutations kept their names and call sites.
- **2026-09-22** -- Daily's page moved from `/billing` ("Weekly Summary") to `/daily` ("Daily
  Activity"); `/billing` redirects.
- **2026-09-28** -- Home's List | Boards toggle, remembered in `localStorage["toolkit-home-view"]`,
  became the Focus and Board tabs; that key is no longer read. The Environment card's foot of
  add-on rows became `ModulesCard`, and `FacePicker` moved to the Lounge.
