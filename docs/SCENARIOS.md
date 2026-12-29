# Scenarios -- what each configuration shows, and the test that holds it

The grid of what each configuration shows -- Space status, tier, tracker, every module on or off --
and, beside each expectation, the test that holds it. Every row is an expectation a person can check
with their eyes, and beside it the test that checks it without eyes. Read it to know what a machine
should show, or when a tab, a nav entry or a card appears where it should not.
When a cell changes on purpose, change it here and in the test in the same commit; when a cell reads
wrong, the row says which suite should have caught it (AGENTS.md, "When something READS wrong").

## The axes

A machine is in exactly one cell of each axis at a time:

| Axis | Values | Where it is decided |
| --- | --- | --- |
| **Space status** | `active`, `local`, `archive` | `spaces[].status` in `hub.json` / config; `Start` makes a `local` one |
| **Tier** | 1 (the tracker answers), 2 (the tracker's CLI is there but not signed in or unreachable), 3 (no tracker CLI at all) | the agent's probe, `GET /api/env` -- `Tests/test_tier_parity.py` holds the CLI and the agent to one table |
| **Tracker** | `github`, `ado`, `none` | derived from the active Space's address (`Scripts/Resolve-Tracker.ps1`, `tracker()` in `agent/core/config.py`) |
| **Azure DevOps shown** | on, off | DERIVED: `features.ado` if set, else the status AND the tracker -- on only in an `active` Space whose address is Azure DevOps, so a connected GitHub Space reads off with its tracker named -- **the one shared table**, `Tests/fixtures/ado-enabled/table.json`, read by `tkTestToolkit -Setup` and `Tests/test_ado_enabled.py` |
| **Modules** | `growth`, `communication`, `deck`, `organize`, `solitaireAgile`, `lounge`, each on / off / not configured | top-level `features` in `config.local.json`; the engineer's, never an org's (`Tests/test_features.py`). The Studio is not on this axis: it is core (D-S13), and a `features.studio` left in a config is ignored |
| **Sprint awareness** | on, off | `spaces[].features.sprintAwareness` -- a Space-scoped flag |
| **Suggestions** | on (unset, or true), off | `spaces[].features.suggestions` -- a Space-scoped switch riding Team Agile: where Team Agile is on, unset is on; `false` takes the suggestion out of the standup -- the `switch` rows of `Tests/fixtures/suggestion/table.json`, read by `tkTestToolkit -Rituals` and `Tests/test_rituals.py` |
| **Team size** | 3, 6, 9 (unset reads 9) | `spaces[].features.teamSize` -- a Space-scoped NUMBER, how many people are in the standup, the chair counted: every seat the size counts is filled -- the engineer, the labelled workers with work, the idle ones, then invented cast members -- and the empty desks are the windows past it; the fill keeps every worker of the record and marks each `present`; the round (the work grain) speaks the room, the detail and the brief keep the record and never an invented member; the stage seats the same room, each speaker in the window the table names -- **the one shared table**, `Tests/fixtures/rituals/standup-team.json`, read by `tkTestToolkit -Rituals`, `Tests/test_rituals.py` and the stage's `seats.test.ts` |
| **How you work here** | `agents`, `alone`, `team` | `spaces[].howIWork` -- the other Space-scoped switch: asked on a GitHub Space (`alone` until answered), derived elsewhere (`team` on Azure DevOps, `alone` with no tracker). Team Agile is on only where its switch is on AND the answer is `agents` -- **the one shared table**, `Tests/fixtures/how-i-work/table.json`, read by `tkTestToolkit -Environment` and `Tests/test_how_i_work.py` |

**Off means absent** (AGENTS.md): a module that is off contributes no verb, no route (404, not 403),
no nav entry, no card and fetches nothing -- and is still NAMED by the inventory (`tkMenu -All`,
`tkEnv`, the System page's Modules card), because a machine has to be able to say what it is not
doing. `off` and `not configured` are different answers there; everywhere else they are the same.

## The web half -- `web/src/shell/scenarios.test.tsx`

The executable form of this section: the REAL module registry, one row per configuration, and what
you see. Turning a module on or off in a row is one flag, which is exactly what the settings drawer
writes. The suite runs in `cd web && npm test`.

### Home's strip, by status, tracker and tier

| Space | Tracker | Tier | Home reads | Why |
| --- | --- | --- | --- | --- |
| active | github | 1 | **Issues \| Board \| Backlog \| Stats \| Design \| Docs** | the gh strip; no Focus, no Actions on gh soil. The Board's cards wear "Pinned on GitHub" and sort first in their lane when their issue is pinned. Backlog (`/ranked`) is the ranked list: each release's cards in rank order, the cards with no release, then the open issues no card holds (`GET /api/backlog`); it opens read-only, and Reorder ranks a release's cards (`Plan -Rank`, each move held five seconds with Undo); a row with no release has a menu that places it in a release (`Plan`, after `NewPrompt` for an issue with no card); its "waiting for triage" link, and the line back from Triage, only where Team Agile is on. Design (Studio S2, D-S11; the lifecycle's reader L2) reads the repo's `design/`, `design/archive/`, `spec/` and `spec/archive/` through `gh` and draws one list grouped by state -- Design, Spec, Complete, Archived, the last two collapsed to a count -- a repo with none of the folders taught what they give, files with no id counted under the list; Docs (D-S12), last, lands on the repo's `README.md` with its `docs/` tree folded above it, through the same seam and gate. An ADO or local Space has neither tab |
| active | github | 2 | Board \| Backlog | `gh` signed out: the files, and the Backlog list of them -- its cards are a folder read, and in place of the open issues it says why the tracker was not read; no Issues, no Design, no Docs |
| active | ado | 1 | **Focus \| Board \| Sprint \| Actions** | the full Home |
| active | ado | 2 | Focus \| Board | no Actions without ADO answering; Sprint only with sprint awareness on |
| active | ado | 2, sprint awareness on | Focus \| Board \| Sprint | Sprint Velocity reads the file cache |
| active | ado | 3 | Focus \| Board | no `az` at all: the files, and the board of them |
| local (Demo) | none | any | **Board** alone -- one tab, no strip | the list is the ADO worklist; without ADO it is the same cards drawn worse (the owner's call). No Backlog list either: it is a connected GitHub Space's. The demo Spaces' tips are at the foot (below) |
| archive | any | any | Focus alone, the retrospective cards; **no Daily** in the nav | nothing is in flight, so no board and no timesheet |
| env not loaded | -- | -- | Focus alone | nothing guessed |

**Moving between Home tabs keeps the address's query, on every Space.** The tab you land on reads the
keys it has and ignores the rest, and an ignored key is still in the address when you come back: choosing PR
role "Author" on Focus, opening Board and returning to Focus still shows "Author". A Space switch is the one
reset, and it does not come through the strip (`web/src/modules/ado/routes.slot.test.tsx`). System's tab strip
is a different page and carries nothing.

The plan behind it, cell by cell, is `web/src/modules/ado/homeTabs.test.ts` (which card is on which
tab); the strip's order and addresses are `web/src/shell/registry.test.tsx`.

### Stats, on a GitHub Space

| Space | Tier | Stats holds | Why |
| --- | --- | --- | --- |
| github | 1 | **Issue Report, GitHub milestones, Deploys** | the ledger counted, where it is going (the GitHub milestones panel, the one Team Agile's Releases tab draws too: one card item per milestone, "reached" derived -- every issue closed and at least one -- and "reached, not closed" when GitHub still shows it open), and the last runs |
| github | 2 | no Stats tab | nothing is asked of `gh`, so no milestone is fetched |
| ado, local, archive | any | no Milestones card | the route answers `supported: false` and the plan never names the card: off means absent |

`scenarios.test.tsx`, "Stats on a GitHub Space"; the ordering and the sentence are
`web/src/modules/ado/MilestonesCard.test.tsx`, the rule `Tests/test_milestones.py`, and the one panel
both places draw `web/src/modules/solitaireAgile/MilestonesPanel.shared.test.tsx`.

### The filters, by tab

Every Space's page leads with the **search-and-filters bar**: a search box and a Filters button
above the tab strip, on every tab, the panel a card under them -- a GitHub Space's, an Azure DevOps
Space's and a local Space's alike. There is no drawer and no toggle at the top right. `filterControl` in
`homeTabs.ts` says `bar` once `/env` has answered, and nothing before; what the bar holds is the tab's.

| Space | Tab | The bar holds | Why |
| --- | --- | --- | --- |
| ado | **Focus** | **the bar**: search ("Card id, title or file"); the panel's groups **Type, Tracker link** (a mixed Space only), **Project, Card lane, Work state, PR role**, each default drawn selected -- Work state opens on **Active**, PR role on **Needs you** -- a chip per choice off its default, with Clear all; the count on Active Cards, My Work and My Pull Requests reads "2 of 9" while narrowed (PR Comments keeps its "N open"); every choice in the address (`?type=`, `?link=`, `?project=`, `?lane=`, `?workState=`, `?prRole=`), never written at its default; no dropdown in any panel | one control for every Focus panel: Type reaches Active Cards, My Work (the work item's own type, through `workItemTypes`) and PR Comments, not My Pull Requests, which has no type; Project reaches all four (a card with no ADO repository stays in view under it); Card lane reaches Active Cards; Work state My Work; PR role My Pull Requests |
| ado | Board | **the bar**: search ("Card id, title or file"); the panel's groups **Type, Tracker link** (a mixed Space only), **Project, Card lane** -- the axes the drawer's rows were -- then the Board's own **Release, Sprint, Tag**, each where a card carries one; each default drawn selected, a chip per choice off its default with Clear all, every choice in the address, so it survives a reload | the same frame and the same axes as Focus's card filters: a type, link, project or lane chosen on the Board is in force on Focus, and the other way round; a release, sprint or tag is the Board's alone -- Focus neither shows, counts nor clears it, and it is still there on the way back |
| github | **Issues** | **the bar**: search ("Issue number, title or label"); the panel's groups **Status, Assignee, Model, Type, Priority, Milestone**; a removable chip on the toolbar per choice off its default, with Clear all; the list's count reads "11 of 154" while narrowed; every choice in the address | the choices live in ONE place -- the address -- and a chip says a filter is on even with the panel closed; the list still says what they are set to in one line under its header |
| github | Board | **the bar**: search ("Card id, title or file"); the panel's groups **Type, Tracker link** (a mixed Space only), **Card lane**, then **Release, Sprint, Tag** where a card carries one -- the Azure DevOps Board's axes -- each default drawn selected, a chip per choice off its default with Clear all, every choice in the address, so it survives a reload -- **no Project** | the same frame and the same axes as every other Board; the Project axis matches a card's ADO link, so it is ADO furniture on gh soil |
| local | Board | **the bar**: search; **Type, Tracker link** (a mixed Space only), **Card lane**, and **Project** where the Space declares projects, then **Release, Sprint, Tag** where a card carries one; every choice in the address | the files, and the board of them |
| github | **Design** | **the bar**: search over the title, description, id and the note's and spec's file names; **kind** (design note, spec) (L2); with words in the box, **Search inside** on the tab's header runs them over the documents' text -- on disk in the Space's checkout where this machine names one, else through the tracker's code search -- on the button only (L2b) -- and the Archived group's **outcome** chips, shipped / dropped / nothing said | the list grows with every design; the kind is what a design HAS -- a spec, or a note alone -- and a search opens the collapsed Complete and Archived groups that have a match; search inside says its reason in a row when it cannot run, and which source it searched: the clone and its branch, or GitHub's default branch only |
| github | **Docs** | **the bar**: search over titles and paths; **folder** -- the folders the tree actually has (`docs/`, `docs/hub/`, ...) | narrows the FOLDED `docs/` tree only; the README and its Documentation table are untouched, so the landing page's index is unchanged |
| github | Stats | **the bar**, its Filters button disabled -- tooltip `No filters on this tab` -- and its search box disabled, with the same words as its placeholder | filters nothing, by design: a reader of Stats wants the whole picture |
| ado | Sprint, Actions | **the bar**, its Filters button disabled -- the same tooltip -- and its search box disabled | no section reaches a card there -- yet: a section is one name in `drawerSections` |

The **bar is on every tab** of a strip: the same filter control, in the same place
and at the same height, enabled where the tab has something to filter and disabled (still a tab stop, with
its tooltip) where it has nothing -- a tab with no sections, or a Board with no cards, whose axes are
counted from its cards -- so nothing on the page moves when a tab is switched. A Space with no strip -- the
local Demo's Board, an archived Space -- has nothing to keep level, and draws the bar only where it has
something in it. `web/src/modules/ado/routes.slot.test.tsx` renders the GitHub strip on all five tabs and
the Azure DevOps strip on Focus, Board, Sprint and Actions.

**The choices are the address's** on every Space but a GitHub one's Design and Docs, which keep their
own per browser (`docFilters.ts`): the card filters are `?type=`, `?link=` and `?lane=` on every Space, a
GitHub Board's included, the Board's own `?release=`, `?sprint=` and `?tag=` likewise -- a Board keeps no
filter control of its own -- and `?project=` on an Azure DevOps or local Space only (`web/src/shell/cardFilters.ts`)
-- Project matches a card's ADO link, so on a GitHub Space a `?project=` reads as All even where the Space
declares projects. Focus's own are
`?workState=` and `?prRole=`, the Issues' theirs. A default is never written, they travel with you from
tab to tab, and a reload opens on them. The search words are the shell's, not the address's. A value
the Space cannot name -- `?lane=Bogus`, `?lane=Backlog` on Azure DevOps (whose
Board has no Backlog lane and draws a Backlog-state card in Active), a type nobody configured or carries, a project the Space does
not declare (any project, on a Space that declares none), a release, sprint or tag no card carries -- reads
as All and hides no card. Focus ignores the Board's release, sprint and tag, and leaves them in the address. **Clear
all clears the tab's own choices**: on the Board, Sprint or Actions it empties the search and the card
filters and leaves Focus's `?workState=` and `?prRole=` in the address, so Focus opens on them again;
on Focus it clears the type, link, project and lane and Focus's two, and leaves the Board's `?release=`,
`?sprint=` and `?tag=`, which Focus does not read.

`scenarios.test.tsx`, "the filters hold what reaches the tab", "the Board's release, sprint and tag are
the bar's axes, in the address" and "every Space's page has the search-and-filters bar on every tab, and
no drawer"; `web/src/modules/ado/Board.planFilters.test.tsx` holds the Board's three on the real page; the table itself is
`web/src/modules/ado/homeTabs.test.ts` ("drawerSections"); Design's and Docs' filters are
`web/src/modules/ado/docFilters.test.tsx`.

**After a Space switch the filters are clear**: search, repo, state, type, link and skill tag are back
at their defaults, Design's and Docs' remembered filters are cleared with them, and every choice the
address holds -- the Issues', the card filters, Focus's -- is taken out of it in place -- a filter chosen in one
Space never narrows the next. The Spaces card's filter and Reminders' are not about one Space and
stay. The reset is the filters slice answering the successful switch (`web/src/shell/filtersSlice.test.tsx`),
and Home taking its choices out of the address when the Space changes (`routes.slot.test.tsx`).

### System's cards

Environment, Modules, Log -- and **Test Health at Tier 1 and 2 only** (it reads the test history the
file cache holds). Four cards on a connected machine, three on a Tier 3 one. Never the Face card: it
lives in the Lounge (spec D-L24). Never a Space switcher: the avatar menu is the one place.

**The Claude Code burn** comes last, on any Space and tier, **only where `/env`'s `claudeUsage` is true** --
the **Claude Code usage** inventory row's rule, Claude Code's projects folder on the agent's machine. Off or
absent, there is no tile and nothing asks `GET /api/usage/burn` (which is 404 there). So a connected machine
with Claude Code shows five cards and a Tier 3 one four
(`web/src/shell/scenarios.test.tsx`, "System's Claude Code burn tile").

**System's cards sit under in-page tabs**, the same tab row Home and Team Agile use, each tab an address:
**Overview** (`/system`) holds Environment, Log and Test Health, with Modules, a short panel, last: half height beside Test Health, or alone at half width without it (`web/src/shell/shortPanels.test.tsx`), and **Agents** (`/system/agents`)
holds the Claude Code burn. A tab with no cards is absent, and with fewer than two tabs there is no strip,
so a machine without Claude Code sees System exactly as before, with no pager (`web/src/shell/scenarios.test.tsx`,
"System's tabs").

| `claudeUsage` | Tier 1-2 | Tier 3 |
| --- | --- | --- |
| true | Environment, Modules, Log, Test Health, Claude Code burn | Environment, Modules, Log, Claude Code burn |
| false, or absent | Environment, Modules, Log, Test Health | Environment, Modules, Log |

### The nav, by module

Home is not a tab: it is the **Space anchor**, one pill at the left after the wordmark --
a home icon and the Space's display name (the slug where it declares none; `Home` with no Space at
all), its tooltip `name · slug · address`. It is the Home entry: it goes Home and is the active entry
there. A thin rule follows it, then the tabs below -- "this Space | yours". Every row of the grid
names the anchor `Home`; the shell test is `web/src/shell/SpaceAnchor.test.tsx`.

The header carries no visibility badge (the owner's call: the header stays as clean as possible). A Space's
`Public` / `Private` is on its row of the Studio's Spaces card, and a write to a public repository says so:

A write says so. The surfaces that write to the tracker carry one line, `This repository is public`,
when the Space's repository is -- said, never asked (`ActionDialog.titles.test.tsx`, `IssueDetailPage.test.tsx`):

| Where | Public | Private, unknown, or not GitHub |
| --- | --- | --- |
| the dialog's **New GitHub Issue**, **Close issue** and pull request doors | the line, above the result | nothing |
| the dialog's card door (**New ToolKit Card**, **Card from a GitHub Issue**) | nothing -- it writes to the hub. The New ToolKit Card door carries a picture field (C2): a visible drop zone with Choose a file and paste, and a checkbox for a snap that shows what is wrong (the before); the card page has the same zone in the cover's box until a cover lands, then Replace cover, Add before and Remove cover in its header | nothing |
| the issue room (severity, Close, Pin) | the line, under the issue's address | nothing |

| Modules on | Nav reads | Why |
| --- | --- | --- |
| none | [Space] \| System · Daily · Studio | the core -- the Studio is in it from the first run, with no flag (D-S13); Daily hides on an archived Space |
| growth | + Growth, before the Studio | |
| communication | + Meetings | -- unless Organize is on too: then Organize's tab carries the meetings and Meetings hides |
| deck | + Decks | -- unless Growth is on too: then the deck launcher sits under Growth and Decks hides |
| organize | + Organize, before the Studio | |
| a leftover `features.studio`, `true` or `false` | nothing changes | the Studio has no switch (D-S13); the line is ignored and is never an error |
| solitaireAgile | + Team Agile, after the Studio and before the Lounge's place -- **on a GitHub Space answered With agents** | today's standup (M0). The switch is the engineer's, the answer the Space's: on an Azure DevOps Space, a Space with no tracker, or a GitHub Space answered Alone (or not yet), the agent serves the flag off and there is no tab -- the "How do I…" table below. An active GitHub Space fills from its issues and its cards, joined on the id; a local one from its cards. A card's page header carries **Shipped in** where it is on, beside **Copy the file path** on the file line (`GET /api/ritual/releases`, the page's `card-line` slot drawn as the header's `fileTrail`; nothing, and no separator, where it is off, or while the read has no answer for the card) |
| lounge | + Lounge, **last** | you look up from the work, so the room stands apart |
| all six | [Space] \| System · Daily · Growth · Organize · Studio · Team Agile · Lounge | Meetings and Decks are carried, not lost |

**Organize's tab has two pages under in-page tabs**, the same tab row Home and Team Agile use: **Reminders**
(`/organize`) and **Reference** (`/organize/reference`, the hub's reference documents, listed and searched,
and `/organize/reference/<file name>` to read one). With organize off, none of the three is a route and
`GET /api/reference` is 404 (`web/src/shell/scenarios.test.tsx`, "Organize's Reference page").

The add-ons are the ENGINEER's, so the same nav shows on Demo (local) and on a GitHub space; only
Home's strip differs there -- and Team Agile, which the Space's answer gates: Demo has no tracker,
so it is absent there. A flag answered `false` reads exactly as one never set.

### A card's menu, by the Organize flag (`scenarios.test.tsx`; the dialog is `Board.remind.test.tsx`)

The board's card and the list's row draw one action model (`cardActions.ts`), so this holds for both:

| Organize | A card's own moves in its `...` end with (the link out, where there is one, comes after, last) |
| --- | --- |
| off, or not configured | the billable toggle, then **Plan release**, **Plan sprint** and **Tag** (on a card in play or planned) -- ending on **Tag**; no reminder item, and nothing of Organize is fetched |
| on | the same, then **Remind me about this**: Organize's New Reminder dialog, the card's title as what and its id as the ref (`docs/modules/organize.md`, "The web UI") |

### The Space summary's tiles, by the growth flag (`scenarios.test.tsx`; the model is `summaryTiles.ts`, the card `EngagementSummary.test.tsx`)

The Space card on Home counts the Space's cards. Reviews are the growth module's work reviews, so
that tile follows the flag; the agent counts 0 for it with growth off either way.

| Growth | The Space card's tiles |
| --- | --- |
| off, or not configured | **Items closed**, then **PRs reviewed** and **Repos** where each is above 0; no Reviews tile |
| on | **Items closed**, **Reviews** (0 included), then **PRs reviewed** and **Repos** where each is above 0 |

### A card's menu, by its pull request (`scenarios.test.tsx`; the dialog is `useArchiveCard.test.tsx`)

The same one action model, by the card's lane alone. No item says **Land** on any lane: `Land` is the
CLI's verb, and a card is finished by **Archive (move to Done)**, in the list and on the board alike.
The board's data is the files and asks no tracker, so nothing here knows whether the pull request
merged: it is asked after the confirm's **Archive** is pressed, as the board's drop on Done asks it.

| The card | **Archive (move to Done)** in its `...` |
| --- | --- |
| Code Review -- a GitHub pull request, an Azure DevOps one, or a person's `**Review:**` line | present: **Are you sure?** `Archive card "<title>"?`, with **Cancel** and **Archive**; on **Archive** a merged pull request runs `Land` -- the merge recorded, the issue closed, the card archived -- and anything else runs `Archive`. The result line says it: `Archived "<title>". Work item #<n> closed.` (or `... stays open.`), or the verb's refusal |
| any other lane but Done | present, the same question; with no pull request it runs `Archive` |

### The board's lanes, by a card's status (`scenarios.test.tsx`; the rule is `legalMoves.ts`)

Five lanes on a local or GitHub Space, in this order, and **four on an Azure DevOps Space, which has
no Backlog lane** (`/env`'s `tracker` is `ado`; the team's backlog lives in Azure DevOps, so `NewPrompt`
writes `current/` there and an Active card has no Backlog to be parked in). A card is drawn in the lane
its served `status` names, with one exception: on an Azure DevOps Space a card that already sits in `backlog/`
(written before `NewPrompt` started cards in play there) is drawn in **Active**, its file left where it is --
files outlive their templates (`laneFor`). Focus's Active Cards names each card's lane on its badge by the
same rule, so there that card's badge reads Active (or the Space's own name for the lane), and on a GitHub
or local Space Backlog. There the Active lane's hint reads `A new card starts here, in play
-- its first commit moves it on.`; elsewhere it still names dropping a planned card. Where Backlog exists it is first: a new card is planned there (`NewPrompt`
writes `backlog/` unless told `-Now`), and `/api/status` reads `backlog/` beside `current/`. The board's
footer sentence names the first lane the Space really has (`a new card is Backlog` / `a new card is Active`).
Done is a drop target, not a list. A drop, or the card's **Move to** item,
runs `Move` through the bridge -- the same verb for every lane (`docs/hub/cards.md`, "State is derived,
never stored"). The Done drop -- and the card's **Move to Done** item, which is the same move -- asks every
card one question, **Are you sure?** `Archive card "<title>"?`, with **Cancel** and **Archive**. On **Archive**,
a card with a pull request asks `Land -WhatIf` whether it merged: merged, `Land` runs (the merge recorded, the
issue or work item closed with a comment, the card archived); not merged, a tracker that does not answer, or
no pull request at all, `Archive` runs and the card keeps its `PR URL:` line, so `Land` can run later. The
result line says what became of the item: `Work item #<n> closed.` or `... stays open.`, in the tracker's own
word -- closed only when `Land` closed it; where `Land` skipped the close (the item already closed, a Space
with no tracker) the line gives `Land`'s own reason, `This Space has no tracker, so there is no issue to
close.`; an unlinked card says only that it was archived. The table is the five-lane board; on an Azure DevOps Space drop its Backlog row and
column entries:

| A card's status | Its lane | It may be moved to | Refused, and why |
| --- | --- | --- | --- |
| Backlog | **Backlog**, first | Active, In Progress, Code Review, Done -- each pulls it into `current/` first | -- |
| Active | Active | **Backlog** (nothing is threaded), In Progress, Code Review, Done | -- |
| In Progress | In Progress | Code Review, Done | Backlog: *Threaded work is in play, not backlog.* Active: *A card travels one way.* |
| Code Review | Code Review | Done | Backlog: *Threaded work is in play, not backlog.* Active, In Progress: one way |
| Done | not drawn (Done is `archive/`) | nothing | every lane: one way |

The Studio's foyer counts a row's cards **in play** and says the planned ones after the count, never in
it: `1 card in play: 1 Active; 2 in Backlog`.

### The Demo board on a fresh Start (`scenarios.test.tsx`; the agent's half is `Tests/test_first_run.py`, the CLI's `Tests/Test-Start.ps1`)

A fresh `Start` lands on Demo's Board. Its lanes carry Demo's own names (`laneNames` in
`samples/hub/hub.json`: To do, Doing, Waiting, Done -- none for Backlog, so it keeps the contract's word),
and five tutorial cards are the first run's *do*, each finished by a move the board already allows. The
RecipeBox samples sit in the other lanes, so the To do lane holds the tutorial and nothing else, and
empties as it is walked (`docs/QUICKSTART.md`, "The first run: one command"):

| Card | A fresh Start draws it in | It is done when | The move |
| --- | --- | --- | --- |
| *Start here: pull me onto the board* (`Task H3RE`) | **Backlog** (`demo/backlog/`), alone | it is in To do | drag to To do -- `Move -To Active`, the file to `current/` |
| *Open me and tick my boxes* (`Task T6CK`) | **To do** | its bar is full (every box ticked) | then Done |
| *Find out one thing and write it down* (`Spike F7ND`) | **To do** | its one box, "I wrote what I found under Findings", is ticked | then Done |
| *Say "look at this"* (`User Story R3VU`) | **To do** | it is in **Waiting** | drag to Waiting -- `Move -To CodeReview`, a `**Review:**` line |
| *Drop me on Done* (`Bug D9NE`) | **To do** | it is in `archive/` | drop on Done -- `Archive` |

Walked to the end, Backlog and To do are empty; the last card ends at the **+**.

### The board's Active column, by the WIP limit (`scenarios.test.tsx`; the render is `Board.inPlay.test.tsx`)

`limits.inPlay` is one number on this machine (`Config -Set limits.inPlay=5`), served once by `/api/env`
as `config.inPlayLimit`. The Active column's head carries the count of cards **in play** -- every lane of
`current/`, never the Backlog and never Done -- and goes amber (Fluent's warning badge) past the number.
It is a line the board says and never a gate: nothing is refused, no drop is blocked, no card is hidden,
and the count ignores the board's filters. `Status` opens with the same line (`docs/CLI.md`).

| `limits.inPlay` | Cards in play | The Active column's head |
| --- | --- | --- |
| unset (or below 1) | any | no line at all |
| 5 | 4 | `in play 4`, quiet |
| 5 | 5 | `in play 5`, quiet |
| 5 | 7 | `in play 7 of 5`, **amber** |

### The Decks card, by what this machine has archived (`scenarios.test.tsx`; the rules `deckList.test.ts`, the render `DeckPickerCard.archive.test.tsx`)

`deck.archived` is a machine list of deck ids, written by a deck's page (**Archive**, **Unarchive**)
through `Config` and served by `/env` as `config.deckArchived`; the deck files are never edited
(`docs/modules/deck.md`, "A deck's page"). With the deck module on, the three shipped decks, all
Complete, so no state chip is drawn in any row. The card lists them in the order the deck registry
states (`web/src/modules/deck/decks/index.ts`, `DECKS`):

| `deck.archived` | The Decks card lists | Its chips | Under **archived** |
| --- | --- | --- | --- |
| unset (the shipped config) | the Trailer, Introducing ToolKit, The Prompt Poet Works the Board | none | -- (no chip) |
| `["the-toolkit"]` | the Trailer, The Prompt Poet Works the Board; the header counts 2 | **All 2 · archived 1** | Introducing ToolKit, whose page says `archived on this machine` |
| all three ids | nothing: `Every deck is archived on this machine -- the archived filter shows them.` | **All 0 · archived 3** | all three |

### Home's first-run banner, by Space and flags (`scenarios.test.tsx`; the render is `homeBanner.test.tsx`)

The deck module's contribution to Home's banner slot. One banner at a time: `firstRun.welcome` is the
commercial's (set by `tkStart`), `firstRun.poet` is the Prompt Poet's (true until closed) and counts only
on the shipped Azure demo Space (`azure-demo`) while it is still the sample: `local`, with no address.

| The Space | `welcome` | `poet` | The banner |
| --- | --- | --- | --- |
| Azure demo | on | on | Introducing ToolKit -- the poet waits |
| Azure demo | off | on | **The Prompt Poet Works the Board** |
| Azure demo | off | off | none |
| Azure demo **connected** (`Connect azure-demo -Address <url>`: active, with an address) | off | on | none |
| the demo graduated with `Connect -As`, or another Azure DevOps Space | off | on | none |
| GitHub demo, a GitHub Space, or a local cards-only Space | off | on | none |
| any other Space | on | any | Introducing ToolKit |
| deck module off | any | any | none -- no banner, no chunk |

The Decks launcher lists the poet deck under Growth in every row.

### The sign-in strip, by Space and sign-in state (`scenarios.test.tsx`; the render is `SignInStrip.test.tsx`, the agent's rule `Tests/test_signin.py`)

"Sign in to Azure DevOps", with the one command (`az login --allow-no-subscriptions`, `consts.json` `signIn.azCommand`), **Copy** and **Check again**, above the page on every page you work from. The agent decides (`azSignIn.needed` in `GET /api/env`); the web reads it. Said and checked, never run -- the app never signs in for you -- and drawn in the neutral style, a status and never an alert.

| The Space | `az` | The strip |
| --- | --- | --- |
| Azure DevOps, **active** | installed, **signed out** | **shown** |
| Azure DevOps, active | installed, signed in | absent |
| Azure DevOps, active | not installed | absent -- a different next step, which the Environment card says |
| Azure DevOps, `local` or `archive` | any | absent -- `az` is not even asked |
| GitHub, any status | any | absent -- `gh`'s business; `az` is not asked |
| no tracker | any | absent |
| an older agent that serves no `azSignIn` | -- | absent |

### The settings drawer's "How do I…" (settings by workflow; `HowDoI.test.tsx`)

| Opened | What the section shows |
| --- | --- |
| from the avatar menu, no anchor | unfolded: every question, the CLI's state word as a chip (`on` / `off` / `not configured`), Change or Set it up where the entry has a key, nothing on a sentence |
| at an anchor (a Change link, a tip, the Connect card) | FOLDED to its heading, so the drawer lands on the key's row; one click unfolds it |
| the agent's inventory did not answer (no PowerShell) | the questions and sentences, no chips, one line saying the states are the CLI's |

**How do you want to work in `<Space>`?** is the one question that is also asked, and the answer is
the SPACE's: three radios under its sentence -- *With agents*, *Alone*, *On a team in Azure*, each with
its one sentence -- and the Space's tracker says which can be picked. A choice the Space cannot make is
disabled with one sentence saying why, never hidden. A pick writes `spaces.<slug>.howIWork` through
`PUT /api/config` -> `Config -Set -Hub`; Team Agile's own switch is the row's **Change**
(`scenarios.test.tsx`, "How do you want to work in `<Space>`?: the tracker says which answers there are, and
the tab follows"; the radios themselves in `HowDoI.test.tsx`). With the switch on:

| The Space | Checked | Can be picked | The sentence under the radios | A pick writes | Team Agile tab |
| --- | --- | --- | --- | --- | --- |
| GitHub, nobody has answered | Alone | With agents, Alone | On a team in Azure is an Azure DevOps Space's answer; this Space's tracker is GitHub. | `spaces.<slug>.howIWork=<answer> -Hub` | absent |
| GitHub, With agents | With agents | With agents, Alone | the same | the same | there, after the Studio |
| GitHub, Alone | Alone | With agents, Alone | the same | the same | absent |
| Azure DevOps | On a team in Azure | none -- locked | Their board holds the rituals; Team Agile is off here. | nothing | absent |
| no tracker (your own cards) | Alone | none -- locked | Connect a tracker to unlock working with agents. | nothing | absent |

The Saving state: a pick is checked at once, the other answers lock, a tiny **Saving…** spinner
stands beside the group and the group is `aria-busy` until `Config -Set` answers -- about three seconds
through the bridge. On success the spinner goes; a refusal puts the pick back and shows the CLI's sentence
under the radios. With *With agents* chosen and Team Agile's own switch off, one more line says the answer
waits for the switch.

**How many are in my standup in `<Space>`?** is the second question that is asked, and the answer is
the Space's too: four radios -- *Default (9)*, then *3*, *6*, *9*, the room with the chair counted -- live
where Team Agile's standup runs. What is checked is the Space's own `spaces.<slug>.features.teamSize`, read
off the entry `/env` declares, and *Default (9)* while it is unset (the 9 is `consts.json`
`rituals.teamSizeDefault`; the room is then nine; the row's chip says
`not configured` where Team Agile is on, and `off` where it is off -- the row rides Team Agile, as the
suggestion's does -- while the radios stay live by the tracker, as the suggestion's entry has no gate of its own). A pick writes it through `PUT /api/config` -> `Config -Set -Hub`, and Default through `Config -Unset -Hub`, with the same Saving
state; it asks for no how-we-work note and says nothing about Team Agile's switch (`scenarios.test.tsx`,
"How many are in my standup in `<Space>`?: the Space's size is checked, live on GitHub"; the radios in
`HowDoI.test.tsx`):

| The Space | Checked | Can be picked | The sentence under the radios | A pick writes |
| --- | --- | --- | --- | --- |
| GitHub, nothing set | Default (9) | Default (9), 3, 6, 9 | none | `spaces.<slug>.features.teamSize=<size> -Hub`; Default: `-Unset spaces.<slug>.features.teamSize -Hub` |
| GitHub, 6 | 6 | Default (9), 3, 6, 9 | none | the same |
| Azure DevOps | Default (9) | none | Team Agile's standup is a GitHub Space's; this Space's tracker is Azure DevOps. | nothing |
| no tracker (your own cards) | Default (9) | none | Team Agile's standup is a GitHub Space's; connect a tracker to hold one. | nothing |

### The Studio's Prompts card, by how you work (`scenarios.test.tsx`, "the Studio's Prompts card, by how you work"; the card in `PromptsCard.test.tsx`)

The card is core, on every Space, and it is three filters (the house's `FilterBadge` radios). Its **ToolKit**
filter is the Space's set out of `agentic/prompts.json`, by the active Space's answer to **How do you want to
work?** -- `/env`'s `howIWork`, the agent's `how_i_work()`, which the web reads and never re-derives; **Your
hub** is every prompt in the hub's `agentic/` and `agenticExtensionPath`, whatever the answer; the third,
named for the Space, is its repository's own `agentic/`, read by the agent through `gh`. The prompts an add-on
ships are absent while it is off (`Tests/test_studio_prompts.py`); the rows below are the core's.

| The Space | `howIWork` | ToolKit shows | Counted in the info tip |
| --- | --- | --- | --- |
| a GitHub Space nobody has answered for, or answered **Alone**; your own cards | `alone` | `build`, `new-issue`, `pr-review`, `pr-suggest` | 5 more, for working on a team in Azure |
| a GitHub Space answered **With agents** | `agents` | `build`, `new-issue`, `pr-review`, `pr-suggest` | 5 more, for working on a team in Azure |
| an Azure DevOps Space, connected or not | `team` | `ado-comments`, `build`, `new-bug`, `new-user-story`, `pr-publish`, `pr-review`, `pr-ship`, `pr-suggest` | 1 more (`new-issue`), for working with agents and alone |

Team Agile's switch does not change the set: a GitHub Space answered **Alone** with the switch on still shows
the `alone` set. The ways of working and their words are the question's answers in
`Config/settings-workflows.json`, so the card says `with agents`, `alone`, `on a team in Azure` as the drawer does.

The third filter is drawn from the agent's one answer, the response's `space` (`PromptsCard.test.tsx`):

| The active Space | `space` | The filter row |
| --- | --- | --- |
| a GitHub Space whose address names a repository that is not this package | `repo` set, `isToolkit: false` | **ToolKit**, **Your hub**, **\<Space name\>** -- the third's rows are that repository's `agentic/*.prompt.md`, and its empty state says that is what it would list |
| ToolKit connected to itself (the Space's repository is the package's own origin) | `repo` set, `isToolkit: true` | **ToolKit**, **Your hub** -- its folder is the first filter already |
| an Azure DevOps Space, a Space with no address, an owner-grained address, or a machine below Tier 1 | `repo: ""` | **ToolKit**, **Your hub** |
| an older agent that sends no `space` | absent | **ToolKit**, **Your hub** |

Switching Space changes the filter with it: a chosen third filter on a Space that has none reads as ToolKit.

### The avatar menu's Space entry, by count (the two rows here, the detail in `AvatarMenu.test.tsx`)

The threshold is one constant, `SPACE_QUICK_MENU_THRESHOLD` (8) in `web/src/shell/SpaceQuickMenu.tsx`.

| Spaces listed | The Space entry opens | Why |
| --- | --- | --- |
| 2 to 8 (at the threshold) | the plain submenu: one radio row per Space, in declaration order, the active one checked | a dropdown holds this many |
| 9 or more (past it) | a quick menu: a focused box, then the active Space first (checked) and the rest in declaration order, capped at 8, and **View all** at the foot. Typing narrows by name or slug; Enter or a click switches through the same call; **View all** lists every Space in the same scrolling box; `No Space matches '<text>'` when nothing does; Escape returns to the Space entry | past about eight a dropdown cannot hold them; the switcher people know from GitHub's branch picker and Slack's workspace list |

### What's new, by the running version and what this browser last showed (`WhatsNew.test.tsx`, `releaseNotes.test.ts`)

The account menu's **What's new** item sits in the Settings group after **All settings**, in every configuration -- it is core, with no feature flag, so it is there with every module off. It opens a dialog titled `What's new in <version>`: the `CHANGELOG.md` section's lines under its own headings, in the file's order. The same dialog opens on its own once per version per browser, from a mark in `localStorage`.

| The running version | This browser last showed | Opens on its own | The menu item shows |
| --- | --- | --- | --- |
| has a section in `CHANGELOG.md` | nothing (no mark) | that section alone | that section |
| has a section | the version before it | that section | that section |
| has a section | an older version, with released versions between | each section from the running version down to the one after the last shown, newest first; the title names the running version | that section alone |
| has a section | the running version | nothing, and the changelog is not even fetched | that section |
| has a section | a newer version (a downgrade) | nothing | that section |
| none (an unreleased build: only `## [Unreleased]`) | anything | nothing, and no mark written | the newest released section, titled with its own version |
| any, with storage refusing reads and writes | -- | once, then not again while the page lives | as above |

### The connect wizard, `/connect/<slug>` (settings by workflow W2; `ConnectPage.test.tsx`, `tkTestToolkit -Connect`)

| The Space | What the wizard says on step 1 | Step 3 writes | Step 4 |
| --- | --- | --- | --- |
| no address | "works from your cards alone -- a whole shape, not a missing step"; steps 2-4 wait | -- | -- |
| `https://github.com/<owner>` | "a GitHub owner -- pick the one repo this Space is" | `-Repo owner/name` -- the address becomes repo-grained | "milestones, not sprints" |
| `https://github.com/<owner>/<repo>` | "one GitHub repo" | already done | "milestones, not sprints" |
| `https://dev.azure.com/<org>` | "an Azure DevOps organisation, projects inside it"; the Space is active | `-Projects` (the ticked projects, first repo each) | the sprint switch |
| an address, but `local` -- the GitHub demo as shipped | the address, "local until you connect it"; step 1 not done; the button reads **Connect** and saves the same address, which makes it active | -- | -- |
| a shipped demo Space (the Azure demo, `azure-demo`, as shipped: no address) | any of the above, plus step 5: your slug, Make it mine | -- | -- |

### The demo Spaces' tips, at the foot of Home (`settingsWorkflows.test.ts`, "the demo Spaces' tips")

They rotate first, `connect-github` first of all, then `connect-azure`, then the Demo's; the discovery
tips (a module not configured) follow. The old "switch to Example" tip is gone: `connect-azure` says it.

| Machine | Tips the demo Spaces add | Retired by |
| --- | --- | --- |
| `tkStart`, in Demo | `connect-github` (Try it: `/connect/github-demo`), `connect-azure` (Try it: `/connect/azure-demo`), then the Demo's own: "This is the Demo Space: cards with no tracker." | connecting each demo, or any declared Space `active` on that tracker (Azure DevOps for `connect-azure`, GitHub for `connect-github`); leaving Demo |
| in the GitHub demo or the Azure demo, still `local` | its own connect tip (and the other's); the generic "connect a board" tip stands aside there | connecting it, or any declared Space `active` on Azure DevOps (the Azure tip) or GitHub (the GitHub tip) |
| a demo connected (`active`), or another Space `active` on its tracker | none from it | -- |
| another Space on that tracker that is `local` or `archive`, or an `active` one with no address | the tip stays: only an `active` Space on the tracker meets the goal | connecting it |
| **Hide Demo** on | none: a Space the list leaves out is not declared | turning it off |
| a hub without the demos | none; the drawer's "How do I connect…" questions walk the Space you are in | -- |
| a local Space of your own | the generic "connect a board to a GitHub repo or an Azure DevOps organization" (Try it: `/connect/<slug>`) | connecting it |

### The Studio's foyer (core, always there; `web/src/modules/studio/FoyerCard.test.tsx`, `foyer.test.ts`)

The foyer is the **Spaces** card. Every Space `/env` offers has a row (D-S13), with a badge naming its
kind -- `GitHub`, `Azure DevOps`, `Your own cards`.

| Spaces offered | The foyer shows |
| --- | --- |
| none at all | `No Spaces yet`, "A Space is where you work on one piece of software: your cards on a board, and the tracker's issues, designs and stats beside them once it is connected." under it, and the **+** at the foot |
| a cold `Start` (the three demo Spaces, no `gh`, no `az`) | Azure demo, Demo and GitHub demo, each with a line that teaches; nothing reads as an error |
| GitHub Spaces, connected, `gh` signed in | one row each: `Public; 4 open, 2 closed this week, 1 p1 open; last deploy 3 days ago, green`; the Space you are in marked `you are here` |
| ...its repository keeps designs (`design/`) | the line ends `; 3 designs in flight, 1 spec`, and `; 2 files not stamped with an id` when any have no `id:`; no `design/`, nothing about designs |
| ...its repository public | the line leads `Public;` |
| ...its repository private, or `INTERNAL` | the line leads `Private;` |
| ...the tracker did not answer its visibility (below Tier 1, `gh` signed out, a failed read) | the line leads `Visibility unknown;` -- said, never guessed or left out |
| a GitHub Space that is not connected yet (`local`) | `not connected yet -- connect it, and this row shows its open issues and last deploy` -- no visibility word: it was not asked |
| a connected GitHub Space with `gh` signed out | `Visibility unknown; not connected yet -- connect it, and this row shows its open issues and last deploy` |
| an Azure DevOps Space or one with no address, the one you are in | no visibility word (the rule is not asked there); its cards from `/api/status`: `3 cards in play: 2 Active, 1 Code Review` under the Space's lane names (or `no cards in play`) |
| an Azure DevOps Space or one with no address, another one | the same, counted in place from `/api/status?space=<slug>` under THAT Space's lane names; a read that fails says `Could not read this Space's cards -- the agent did not answer.` on that row only |
| ...archived, and not the one you are in | `go in to see its cards` -- not asked |
| ...and its tracker cannot answer | `; not connected yet -- connect it, and its board's work items come in beside its cards` (ADO, not `active`), or `; no tracker -- connect it to a GitHub repo and this row shows its open issues and last deploy` (no address) |
| an archived Space | its row, marked `archived`, with no connect teaching |
| any of these, while the reads are out | the card's own `Reading the Spaces...`, then the whole list at once -- never a row with a placeholder line |
| more than three after the filter | three a page, the pager at the foot's centre; the chip still the total |

**The card's filter**: one exposed row of tags above the list, the Reminders card's -- **All | Products | Work | Out of box | Archive**
-- each with its count (none for an empty bucket), opening on **All**, remembered per browser. One Space is in exactly one entry besides All, by the first
rule that fits (`spaceBucket` in `foyer.ts`; the executable rows are `scenarios.test.tsx`, "the Spaces
card's filter, by kind of Space"):

| A Space that is... | Is listed under |
| --- | --- |
| archived (`status: archive`), whatever its tracker | All, Archive |
| a shipped demo (`example: true`), the GitHub demo included | All, Out of box |
| a GitHub Space of your own | All, Products |
| an Azure DevOps Space, or your own cards with no tracker | All, Work |

The filter is honest: it lists only what matches, so **Archive** leaves out the Space you are in (the
nav's Space anchor still says where you are). The header's count chip is the total number of Spaces. A
filter that matches nothing says so under the tags -- `No archived Spaces`, `No product Spaces`,
`No work Spaces`, `No out-of-box Spaces` -- and the tags, the header and the chip stay where they were.

The card's foot carries a **+** in every configuration -- with or without `gh`, on any Space: the
New Space dialog, your repositories when `gh` can list them and an `owner/name` field when it cannot,
or your own cards (`NewSpaceDialog.test.tsx`).

A row's one action is **Open \<name>**: the avatar menu's switch, then that Space's Home (on GitHub, its
Issues). The title is plain text on every Studio row; the `...` holds the rest. A Space that is neither `active` nor `archive` has **Connect \<name>** in its `...`, the wizard at
`/connect/<slug>`. The end of a Space's life is in the same `...` (`scenarios.test.tsx`, "Retire and
Remove in a Space's row menu"; the confirm is `SpaceLifecycleDialog.test.tsx`), never on the avatar menu's
Space list:

| A Space that is... | Its `...` offers |
| --- | --- |
| another Space, not archived | **Retire \<name>** and **Remove \<name>** |
| the Space you are in, not archived | **Retire \<name>** only -- a Space is not removed from under you |
| archived, and not the one you are in | **Remove \<name>** only |
| archived, and the one you are in | neither |

Each opens the house confirm with the verb's own `-WhatIf` under the question -- for a Remove, the folder
that stays and its cards counted -- and the shipped Azure demo's Remove is refused there in the verb's
words. Under the
foyer, **Hub Designs**: the hub's `design/` notes, a note that names a Space carrying a badge, with **Go into** in its `...` to switch; a note with a thread that a declared GitHub Space can read
opens as the note and then its thread, in one viewer, whichever Space you are in
(`DesignsCard.test.tsx`). A hub with no `design/` folder -- one an older `Start` copied out; the sample hub
now carries the four folders -- says `No design/ folder yet`, not an error, and its + makes the folder.
`Tests/test_studio.py` holds the agent's half: the `space` argument on `/issue-report` and `/deploys`; `Tests/test_ledger.py` the one read every GitHub row now comes from, `GET /api/studio/ledger`.

### Team Agile's standup (on; `web/src/modules/solitaireAgile/StandupPage.test.tsx`)

Showing the standup is attending it: the page posts once to the attend route, which re-arms the `standup`
reminder when one is set (nothing with Organize off). With both flags on, the settings drawer carries a
Team Agile section (the reminder: a time and the days), saved through `POST /api/cmd/Standup`.

| The route answers | The page shows |
| --- | --- |
| the tracker read (`tracker.ok` true), a fresh browser | **the Agenda**, the first tab of **Agenda \| Detail \| Work \| Brief**: its one sentence (`Here you can see the work items you can in fact kick off now, with the Work it now button.`), a **Cards \| List** toggle (cards; remembered), the chair's suggestion row when it has one (the Agenda's first line, above the lanes; an unrouted pick, which no lane carries, is named only there, with **Open Triage**), and two lanes from the response's `agenda` -- **Since `<day>`** (`Since Friday 23 October`: the issues closed and the cards archived in the window, no action) and **Waiting on you** (Active and Code Review cards and routed open issues, the top tile the pick when the pick can be started, each with ONE button: **Work it now**, the hand-off box, or **Review it** on what waits on a review). No In Progress card, no `backlog/` card, no lane badge, no Yesterday or Today: each tile is the board's cover, title and progress and one fact with a long date (`Active since Friday 23 October`, `In review since ...`, `Closed Saturday 24 October`, `Archived ...`). No text and no brief on it; **Copy** carries the text it carried before (the last grain read, `text` in a fresh browser), **Play** plays the same standup, and **Team size** opens the settings drawer at the team-size entry (`scenarios.test.tsx`, "the Agenda") |
| the same, on Detail, Work or Brief | the standup's first line as the card's header, written `Standup — <date>` with an em dash as the other tabs write theirs, every line after it verbatim in a monospace block; each `#<n>` the response names links to its issue, and each item says what moved after its number where it adds to the slot (`(started)`, `(started, 2 commits)`, `(2 commits)`). Above it, the chair's reading -- the `brief`, one small line each, an em dash for each spaced `--` -- opens on the counts line, `Since <day>: ...`, so the velocity is at the top of the page. Besides the numbers: **Copy** (the grain on screen, exactly; "Copied!" for a moment), **Play** and **Team size**, quiet, in the header. The Agenda's **Work it now** opens the hand-off block in a copy box -- one `POST /api/cmd/StartWork`, the block verbatim, one **Copy**; a refusal shows the verb's sentence |
| the tracker and the cards read, joined (`source: both`, a GitHub Space) | the same page: each `#<n>` links to its issue, a card of its own shows its id with no link, and a `Check` line (a card and its issue disagreeing) is text like any other line |
| a suggestion, the Space's switch on (unset or true), and nothing waiting on you | the chair's reading's last line is the suggestion, drawn as its own row -- under the brief on Detail and Work, under the body on Brief, and on the Agenda as its first line above the lanes: the line verbatim but for its em dash (`Next: #141 is opus-sized and well defined — send it to the crew? (tkStartWork 141)`), its action -- **Work it now** (the hand-off box, the Agenda tiles' words) for a start or a delegation, **Open Triage** for a route -- and a dismiss. A dismiss shows the next candidate's line, and with none left today's `Next: nothing is waiting on you.`; it holds for the session, per item, in this browser only (`scenarios.test.tsx`, "the chair's suggestion") |
| something waiting on you, or `spaces.<slug>.features.suggestions=false` | no suggestion row: the brief as it came, its Next line the queue's (`Next: the walk -- 1 on the PC.`) or today's |
| the suggestion on (the PM Corner) | at the head of the page, above the card, the Corner's line written as a sentence (`3 more issues to get milestone B — start #5 now.`) and its chevron, which opens the same hand-off box as **Work it now**; the brief below stops above the Corner's line; with the switch off, on an Azure DevOps Space or with the tracker down, no Corner (`scenarios.test.tsx`, "the PM Corner") |
| a milestone reached in the window | the Corner reads `Milestone B reached: see Releases.`, no chevron; the link opens the Releases tab. The standup never throws confetti |
| a release reached in the window, by cards alone | the Corner reads `Release B reached: see Releases.`, the same shape and the same link -- the Releases tab shows GitHub milestones, so it has no row for it |
| no tracker (`tracker.ok` false) | the same page: the chair's two lines and the `Tracker` line with the reason -- the ritual happens anyway; no links; Play and Team size |
| nothing (the agent is away) | `Could not read today's standup` -- an error, never an empty standup; no Play |

**Play** opens `/deck/ritual/standup`, the same standup played on the Remote Standup's stage
(`docs/modules/solitaire-agile.md`, "The played view"): Team Agile's route, chromeless, there with
`features.deck` off and absent with `features.solitaireAgile` off whatever the deck flag says
(`scenarios.test.tsx`, "the played standup follows Team Agile's flag"). What it plays is held by
`stage/standupDeck.test.tsx` and `stage/StandupPlay.test.tsx`. On the joined source the stage reads an
item as the page does: an issue is `#<n>` (spoken `issue <n>`), linked; a card of its own is its id
(spoken `card <id>`), with no link (`scenarios.test.tsx`, "the played standup names an issue").

The stage is nine windows whatever the response: the chair, then the round the response carries, in its
order -- the engineer first, the labelled workers, then the invented cast members that fill the seats the
size still counts. A member is plated `PERSONA (label)`, with `fable`, `opus` and `sonnet` in their own
personas' windows and any other label by position; an invented cast member sits in its own window and
wears its persona alone. An **empty desk** -- a chair, a desk and a steaming mug, in full colour, plated
`EMPTY DESK`, a different mug each -- is in every window past the size: none at nine, three at six, six at
three. A Space with no worker labels plays the chair, the engineer and the invented cast members up to its
size. The chair opens the board, calls each speaker by name, the speaker answers, the chair gives its own
status and closes; a desk never speaks (`scenarios.test.tsx`, "the played standup seats the round";
`stage/seats.test.ts`, every row of the shared room table; `stage/standupDeck.test.tsx`, "no silent face").
A response whose round does not account for its present workers (an agent that predates the room) is
seated by its record: the workers marked present, in its order, capped at eight.

The Space's size (`spaces.<slug>.features.teamSize`) is its team. Work shows the round -- the seated
members, the engineer first, then the invented cast members that fill the seats left,
`standup-team-<case>.work.txt` -- while Detail and Brief keep every worker of the record and never an
invented one; the page draws what the response says and reads no setting of its own. The played view
seats the same round, each speaker in the window the shared table names.

The text is the shared fixture's golden (`Tests/fixtures/rituals/`), the same bytes the CLI's
`Standup` and `Tests/test_rituals.py` assert.

### Team Agile's triage (on; `web/src/modules/solitaireAgile/TriagePage.test.tsx`)

The tab carries a **Standup | Triage | Releases | Org** strip, each an address (`/solitaire-agile`, `/solitaire-agile/releases`, `/solitaire-agile/triage`, `/solitaire-agile/org`);
the nav keeps ONE Team Agile entry, lit on both, and Triage has the chrome (`scenarios.test.tsx`, "Triage
is a page under Team Agile's one nav entry"; `RitualPage.test.tsx`).

| `GET /api/ritual/triage` answers | The page shows |
| --- | --- |
| open issues (`tracker.ok` true) | ONE issue, the group with no milestone first, as an index card on a stack (two edges while two or more wait, one for one, none for the last); the header `Triage — <space>` with the card's group line muted beside it ("No milestone · 0 unrouted, 2 routed" -- routed is someone has it), and on its right **Undo** (always drawn, disabled while nothing is held) and Refresh, no count of cards left; on its face the number, the type pill, the `deep-water` pill when it carries it, `opened <age>`, who has it when someone does ("me", "@octo-crew", or a worker size as "size: Sonnet"; `nobody` not drawn), the grip, the title, the excerpt and **Open on GitHub** -- a field the read lacks left out; on the card the Priority stamps (`p1`-`p4`, the issue's own pressed) and the Target release (`Unscheduled`, the issue's own milestone even when closed, then the OPEN milestones from `/api/milestones`; `Unscheduled` writes nothing), each one `POST /api/cmd/Route`. Around the card, **Skip** on its left the stage's full height (`Back of the deck.` `Nothing changes on GitHub.` `or press ←`; once a severity or a release is saved on the card in front, **Next**, `Keeps what you chose. Back of the deck.`, and sending it on says `#377 sorted: p2 · Small fixes ✓` where Skip says `#377 skipped.`), **Close** under it (`a duplicate, or won't do · or press ↓`), every target a 2px dashed zone over a faint wash, and on its right `Hand off to a seat`: one button per position of the org chart in use (`GET /api/ritual/org`), in tree order, each its portrait, title, who sits there and its key (`1`-`6`, none past the sixth) -- a position with a seat per Space its active Space's seat -- then **Builder pool** (`Sonnet by default`) last. A seat is `Route <n> -Seat <position>.<seat>`; the keys are `1`-`6`, `←` (Skip), `↓` (Close) and ⌘Z or Ctrl+Z (Undo), on this page only and never in a field, named on the line under the card (`Drag the card to a seat, or press 1–N · ← skip · ↓ close · ⌘Z undo`, `← next` for a sorted card); **Split** under that line opens the new-issue dialog with the issue as its parent (`NewItem -Parent <n>`: each piece a sub-issue). No size chips, no Assign Fable, no **Next** button of its own, no InfoTips or key caps on Skip and Close |
| a vacant seat, or a person's other than the owner's | drawn all the same, disabled but focusable, its second line in the third neutral colour and its reason in a tooltip; its key does nothing |
| **Builder pool** pressed | `Build with` **Sonnet**, **Opus**, **Fable · deep water** and Cancel, in the pool's own box -- `Route <n> -Size sonnet`, `-Size opus`, `-Size fable -DeepWater`; the keys off while it asks |
| **Close** pressed | `Close #<n> as` **Duplicate**, **Won't do**, Cancel -- `CloseItem <n> -Comment <words> -Reason NotPlanned` |
| a stamp or a release sending | every target -- seats, pool, Skip and Close -- disabled and drawn disabled, its key cap still shown |
| a seat, a pool answer or a Close choice | held: the next card at once, with the focus; the header's pending pill `#<n> → <seat> · <sev> · <release> · sends in 5s` (then `· 2 more held` with several), heard once as it starts; **Undo** enabled. Nothing is sent for five seconds; Skip writes nothing and sends the card to the back of the deck |
| Undo (or ⌘Z / Ctrl+Z) inside the hold | the newest held card back on top with its stamps, the focus on it; nothing sent; `Undone. #<n> is back on top.` heard |
| the hold ends | the `Route` or `CloseItem` sent; the pill goes, `Sent.` heard; Undo disabled, its tooltip `#<n> has gone to GitHub.` |
| leaving the page with cards held | each held card sent at once -- on a tab close or reload with `keepalive` |
| the card dragged | the card lifted and tilted; every target that can take it 2px dashed brand over a stronger wash; the one under it solid brand with the brand tint, a seat's portrait ringed and larger, its hint as a third line of two at most (the role's description, else the position's `defaultModel` line, else none; the pool's by the same rule) and the whole hint its description at rest; a vacant seat grey, refusing the drop; a drop does what a press does |
| the org chart still being read | a small spinner labelled `Reading the org chart…` where the seats go, their keys off (Skip and Close still work); the seats numbered once the read lands |
| a chart that reads with no seated position | `The org chart in use has no seats to route to.`, empty; the builder pool alone on key `1` |
| no org chart in use (`/api/ritual/org` 404, `missing` or `no-hub`) | `No org chart is in use.` `Choose one on the Org tab.`, empty, not announced; the builder pool alone on key `1`, Skip and Close |
| the org read fails any other way | `Couldn't read the org chart, so the seats aren't shown.`, the failed-read tone (announced, grey, not red); the builder pool alone on key `1`, Skip and Close |
| a held send refused | the card back on top with the focus; the pending pill in the error form, `#<n> not sent: <the verb's sentence>`, with Dismiss |
| a stamp or a release refused | the card stays; its sentence in an error message under it, with Dismiss |
| every card handed off | `The deck is empty.`, `Every card in the deck is routed or closed.`; no targets; the focus on Refresh; Undo still there while a card is held |
| no open issue | `Nothing is open to triage` |
| no tracker (`tracker.ok` false) | `Triage reads a GitHub Space`, with the reason; no questions |
| nothing (the agent is away) | `Could not read the open issues` -- an error |

Nothing moves between issues: the card is one height (its title two lines, its excerpt four, either
box kept when empty), and the status line is a fixed two lines.

### Team Agile's releases (on; `web/src/modules/solitaireAgile/MilestonesPage.test.tsx`)

The strip reads **Standup | Triage | Releases | Org**; Releases is `/solitaire-agile/releases`, under the ONE
Team Agile entry, with the chrome, and absent with the flag off (`scenarios.test.tsx`, "Releases: a page
under Team Agile's one entry"). The old `/solitaire-agile/milestones` address redirects to it. The tab opens
with the releases, one per page, each a fieldset (`ReleasesPager.test.tsx`, `ReleaseFieldset.test.tsx`, over
`Tests/fixtures/rituals/releases.json`); below them is the core's GitHub milestones panel, the one the Stats
card draws, titled `GitHub milestones`. The page draws its own level-one heading, `Releases`, visually
hidden, as Standup, Triage and Org each draw theirs.

| `GET /api/ritual/releases` answers | The releases show |
| --- | --- |
| release tags and the release in progress | one release per page, opening on the release in progress, the last of `n`: a fieldset in the brand border, its legend `Unreleased` and an `In progress` pill, the line `<n> commits since <last tag>` · `<n> changelog entries` and Open on GitHub (named `Open on GitHub: Unreleased`) to the compare view, under it the verb's suggested version -- `Suggested version: v1.11.0 (minor, from 1 added and 2 fixed entries)`, the newest tag bumped by the largest kind waiting in `changelog.d/` (removed major, added minor, changed or fixed patch) -- the GitHub milestones frame, and `From <last tag> to the tip of main. The tag moves this release to Shipped.` Under it the pager -- `Previous: <the newest tag>`, `<i> of <n>`, `Next` (disabled) -- and the read's line that the tags may be behind the remote, `last fetched <when>` |
| a plan: an order file titled with the next tag (`v1.11.0`) | the same page named for its plan: its legend `v1.11.0` and `In progress`, Open on GitHub named `Open on GitHub: v1.11.0`, and under the line the plan -- `Theme: <theme>`, a bar with `1 of 4 cards done` beside it, then the list `Cards in v1.11.0`, one row a card in the plan's order: the id, the title, the state in a badge (`Backlog`, `Active`, `In Progress`, `Code Review`, `Done`), the state named as the board names it for the Space, a card that shipped with `Shipped in <tag>` beside it, and the carried first, with `Carried from v1.10.0`. Under them `Release notes so far`, the waiting entries under `Added`, `Changed`, `Removed` and `Fixed` (in that order, each only where it has entries). The pager's buttons name it, `Next: v1.11.0` |
| no plan for the next release | the legend stays `Unreleased`, and where the plan would be the verb's sentence, `No plan for the next release yet: tkPlan <id> -Milestone <major>.<minor>.<patch>, with or without a leading v, starts one.`, with no bar and no list; a plan no card names says `No card names <tag> yet.` With cards carried, the sentence says the cards below it were carried from releases already tagged, and the list follows it |
| the same, paged back | a shipped release in a quiet neutral border, its legend the tag and a `Shipped` pill, the line `Tagged <day>` · `<n> changelog entries` and Open on GitHub (named `Open on GitHub: <tag>`) to its GitHub Release; then `Theme: <theme>` where the plan it had names one (`timeline`'s `v1.10.0`); then its cards by what was planned (the shared table's `timeline` read), each group only where it has a card, a large gap between one group and the next (the first at the section's own spacing), headed with its name and count -- `Planned and shipped · 2 cards`, `Planned and carried forward · 1 card`, `Shipped without being planned · 1 card` -- over a list named `<group> in <tag>`, each row the id, the title, `Carried from <tag>` or `Shipped in <tag>` where they apply, and the state; where every card planned for it is in no group, the verb's muted line above them (`Every card planned for <tag> shipped in an earlier release.`), `No card shipped in <tag>.` where it shipped none; a release no card was planned for (`timeline`'s `v1.0.0`), the one flat list `Cards shipped in <tag>`, with no heading and no sentence, each row the groups' row with its state badge (from an agent that predates the groups, the id and title alone); then its notes, `Release notes`, its CHANGELOG.md section's entries under `Added`, `Changed`, `Removed` and `Fixed`; no suggested version, no plan and no last line. Each button names its neighbour (`Previous: v1.9.0`, `Next: Unreleased`); at the oldest, `Previous` is disabled |
| a timeline: `-rc` tags and plans after the next (the shared table's `timeline` read) | a checkpoint is never a page: inside its release, between the cards (or the plan) and the notes, a `Checkpoints` region with one row each, oldest first -- the `-rc` tag, `Tagged <day>`, `1 card`/`<n> cards`, and the cards first shipped at it; each `vX.Y.Z-rc.N` on `X.Y.Z`'s own page -- its release where tagged, else its plan (next or later, so a `Planned` page holds `v2.0.0-rc.1`), else the lowest release above it, else the release in progress -- listing only cards that page shipped; two columns every row shares, the tag, day and count, then the cards wrapping in their own column. After the release in progress, each plan above it, in version order, its own page: its tag and a `Planned` pill in a dashed neutral border, no line, no date and no link, its theme, its bar and its cards in order (none carried), and its GitHub milestones frame; a plan no card names says `No card names <tag> yet.` The tab still opens on the release in progress, its `Next` button named for the first later plan (`Next: v1.12.0`) |
| a plan that wraps GitHub milestones (its order file's `**GitHub milestone:** <title>` lines; the shared table's `wrapped` read) | the plan's one list holds each milestone's issues, open and closed, beside its cards: an issue no card is joined to is `#<n>`, its title as a link to the issue in a new tab (named `<title> (opens issue #<n> on GitHub in a new tab)`) and `Open` or `Closed`; a row a milestone brought wears one outline chip, the milestone's title (cut with an ellipsis past a width; only a chip cut off is a tab stop with the whole in its tooltip, named `GitHub milestone: <title>`); a card joined to an issue on its id is there once, as the card, with that chip and a `release line` chip (`release line <tag>` where its line names another release); a card held by its release line alone wears none. The GitHub milestones frame lists each one with its trophy tile, `<n> of <m> issues closed`, its bar and Open on GitHub; a title the repository has no milestone for shows `No GitHub milestone titled <title> in <repo>.`, with an empty tile (its place kept, hidden, no trophy and no `Locked`), no bar and no link |
| the same, the tracker not read (`wrappedUnread`) | the plan's cards as they are, with no chip, and in the frame the verb's one sentence, `The GitHub milestones this plan wraps were not read, so only its cards show.` -- plain, never an error, in the second neutral foreground -- and gh's own words under it on a caption line in the third neutral foreground (`gh is not installed here`), the rule a shipped release's frame follows |
| a plan that wraps no milestone, and a shipped release that reached none | the GitHub milestones frame says `No GitHub milestone is attached to this release yet.` on the release in progress and `No GitHub milestone was reached in this release.` on a shipped one |
| a shipped release that reached GitHub milestones (the `timeline` read's `v1.9.0`) | its frame lists each milestone whose last issue closed in its window -- after the release before it was cut, by its own tag -- with a reached trophy, `<n> of <n> issues closed, reached <day>`, its bar and Open on GitHub; each milestone under one release only. With the tracker not read (the `wrappedUnread` read), the frame holds `The GitHub milestones reached in this release were not read.`, plain, in the second neutral foreground, and gh's own words under it on a caption line in the third neutral foreground (`gh is not installed here`), and the cards' groups still show. A read that does not say its milestones (an older agent) draws no frame on a shipped release |
| a tag with no `CHANGELOG.md`, or none with its section | `no CHANGELOG.md at <tag>` / `no [x.y.z] section in CHANGELOG.md at <tag>` in place of the count |
| no release tag | one page, `1 of 1`: the release in progress is the whole of main, `<n> commits on main, and no release tag yet`, its link main's commits, and `From the first commit to the tip of main. ...`; with no `changelog.d/` on main, `no changelog.d/ on main`; under the line, `No suggested version: there is no release tag to count from.` |
| a tag, and nothing waiting in `changelog.d/` (the shared table's `nothingWaiting` read) | under the line, `No suggested version: nothing is waiting in changelog.d/.`; with no `changelog.d/` at all, or a branch behind its tag, no suggested-version line -- the line above already says why |
| no default branch, `main` or `master` in the clone | `no local main or master branch in this clone` · `no local branch to read changelog.d/ from`, nothing counted |
| the clone's main behind the newest tag (fetched, not pulled) | one sentence and no counts: `this clone's main is behind v1.11.0, so the release in progress cannot be read until main is pulled` |
| paged to an end | the end button reads `Previous` or `Next`, disabled and still focusable: the keyboard stays on it |
| a missing part (`ok` false: no clone here, a Space not on GitHub) | the verb's sentence and its hint, plain -- no release, no pager |
| the agent answers that the read failed (502, 503) | `Could not read the releases` with the agent's detail, else `The agent answered <status>, and nothing was read.` -- plain, not an error |
| nothing (the agent is away) | `Could not read the releases`, `The agent did not answer. Nothing was read.` -- a failed read: the error icon and announced, in the neutral colour, not red |

| `GET /api/ritual/milestones` answers | The page shows |
| --- | --- |
| milestones, none reached and not yet awarded | the panel `GitHub milestones` with its tile row (reached, in flight, issues left) and Refresh; one card item each, in flight first, paged: the title and its state (`in flight`, `awarded` with a trophy, `not reached`, `no issues yet`), a bar of closed over total with `5 of 8` beside it (`5 of 8 closed` its name), `GitHub milestone`, `due <day>` where there is one, `reached, not closed` or `closed <day>`, and Open on GitHub (named `Open on GitHub: <title>`); no dialog, no confetti |
| a reached milestone this browser has not awarded | the award dialog over the tab: `Congratulations: <title> reached!`, `12 issues closed, 1 October 2026 to 24 October 2026.`, a gold trophy, and confetti once over the whole app -- nothing rains under reduced motion. Close: the next one waiting, else the tab with it `awarded` |
| the same, a later visit (the browser's mark set) | the tab, the milestone `awarded`, no dialog, no confetti |
| a milestone with no issues | `no issues yet`, open or closed on GitHub; never reached, never awarded |
| a milestone closed on GitHub with issues still open | `not reached`, after the reached ones; in neither the reached nor the in-flight tile, its open issues still in issues left; never awarded |
| no tracker (`tracker.ok` false) | `Could not read the GitHub milestones`, with the reason |
| a Refresh that could not read (its answer `tracker.ok` false, or none) | `Could not read the GitHub milestones`, with the reason -- never the kept rows as though refreshed |
| no milestones (the read answered, none at all), and a release is drawn above | the panel is not drawn below the releases, and leaves no gap -- the release's own GitHub milestones frame already says so. With the releases read loading, failed or `ok` false (no frame on the page), or the milestones read waiting, failed or its Refresh failed, the panel is drawn, empty state included. The Stats card still says `No GitHub milestones yet`, with `GitHub milestones are made on GitHub; each one shows here with how far along it is.` |
| nothing (the agent is away) | `Could not read the GitHub milestones` -- an error |

### Team Agile's org chart (on; `web/src/modules/solitaireAgile/OrgPage.test.tsx`)

The strip reads **Standup | Triage | Releases | Org**; Org is `/solitaire-agile/org`, under the ONE Team Agile
entry, with the chrome, and absent with the flag off whatever `org.json` says (`scenarios.test.tsx`, "Org: a
page under Team Agile's one entry"). Two dropdowns sit at the header's right: **View** picks the org shown -- the
saved orgs, then the presets (`GET /api/ritual/org/presets`) as previews -- and **Active**, once an org is saved,
picks the one in use. The page's writes are `Staff`'s, through the bridge: "Use this org" saves a preset as a draft,
Active runs `Staff -Activate`, and the seat dialog runs `Staff -Seat` (`OrgPage.test.tsx`, "the presets", "with saved
orgs: View and Active", "Use this org: the steps", "the seat dialog: Assign and Change on a saved org").

| `GET /api/ritual/org` answers | The page shows |
| --- | --- |
| the tree in use | the tree's title as the heading (an older file's name; `Org chart` while there is no chart); one office a position, a row a level from the owner down, the walls coloured by level, lines from each office to its reports; over each office its sign, its title -- the one seat's `roleTitle` where it has one, else the position's -- with View where it has a role; a card a seat with a bust and a plate, who sits there -- the model by its model-map name (`Opus 5.5`) -- and the Space it serves (`alpha`), its session on hover, never a machine |
| a position with several seats | a row of cards in one office, the position's title on its sign, a seat's own `roleTitle` on its plate |
| a vacant seat | `vacant` on the plate, an empty desk in a dimmed door, the size of a staffed card |
| the owner's seat (a person) | `Owner` on the sign, the name on the plate, no model, no View |
| a position with no seats (the pool) | one wider card, `pool` on its plate, its default-model line under it, no View and no button |
| a position with a prompt | View on its sign, a link to the prompt in the Studio's reading room (`/studio/prompts/yours/<name>`); the card itself is never a link |
| a saved org (active, draft or inactive) | each seat's plate carries **Assign** (vacant) or **Change** (staffed), named for the seat (`Change VP of product, Fable 5.2`); a preview has neither. It opens the seat dialog, filled in: the model (the seat's own, else its position's default), the session name, the role title, a team lead's Space; the owner's seat the name alone. Save runs `Staff -Seat <position>.<seat> -Tree <id> ... -IfMatch <etag>`; a file changed since says `The org changed since you opened it. Reload to see it.` with a Reload button, plainly |
| any chart, any tree | over it at the content area's top right, a `Zoom` toolbar -- **Zoom out**, **Zoom in**, **Fit to width** -- and `Zoom <n>%` in a polite live region; the chart opens fitted to its box's width, capped at 100%, and only the chart scales; its box pans on both axes (`OrgPage.test.tsx`, "the zoom") |
| 404 `missing` (no `org.json`) or `no-hub` | `No org chart yet`, with the agent's sentence (`There is no org.json in the hub.`) |
| 409 (the file fails its checks) | `The org chart could not be read`, with the agent's sentence, said plainly; View opens on `Your org` and still offers the presets |
| nothing (the agent is away) | `Could not read the org chart` -- an error |
| and `GET /api/ritual/org/presets` serves presets | View at the right of the header: the saved orgs, then the presets, smallest first; picking a preset makes its title the heading with its size as a badge, puts its description under it, draws its chart and offers `Use this org` |
| no `org.json` yet, and presets served | View opens on the Executive Suite (Small) preview, with `A preview. Nothing is saved yet.` under the heading, and no Active dropdown -- there is nothing to choose |
| one or more saved orgs (`trees`) | View lists them first, each with its state beside its title in muted text (`Active`, `Draft`, `Inactive`); Active, beside it, lists them only, the active one chosen, no None; picking another runs `Staff -Activate <id>` through `POST /api/cmd/Staff`, with no confirmation, and shows that org |
| the org shown is not the active one | one line under the heading, no badge: `A draft. Your active org is <title>.` on a saved draft, `Inactive. Your active org is <title>.` on one that was in use before, `A preview. Your active org is <title>.` on a preset; nothing on the active org |
| `Use this org`, on a preview | a dialog with three questions, each answered with its default: who you are (`You`), the VP of engineering's model and the VP of product's, each Opus, Fable and Sonnet `(not recommended)` in that order, Opus chosen for the first and Fable for the second; Cancel writes nothing; Save runs `Staff -Preset <size> -Owner ... -VpEngineering ... -VpProduct ...` and then shows the saved org -- a draft, or, as the first org, the one in use |
| a write the verb refuses (`status: error`) | the verb's own sentence, said plainly -- in the dialog for a save, under the heading for Active; the agent away is the one error |

### The Lounge (on)

Face, Go, Words, Tic-tac-toe -- four cards, two by two; one action, Skins; no numerals, no inputs.
`web/src/modules/lounge/Lounge.test.tsx` and its siblings.

## The CLI half -- `tkTestToolkit`

`-Environment` step 5 holds settings by workflow's parity against the real resolver: every inventory
row has a question, every entry names a row, `promptsRoot` is first, and `Env` prints the question
before the row.

| Scenario | What you see | Suite |
| --- | --- | --- |
| Azure DevOps shown / hidden, every status × flag | `tkMenu` lists the ADO verbs or lists what is left as Cards; `tkSetup` states the tier; the inventory names Azure DevOps `off (features.ado ...)` when hidden | `-Setup`, over the shared table |
| a module on / off | its verbs resolve after `Import-Module` or are not recognised; `tkMenu -All` names it `on` / `off (Config -Set features.x=true)` / `not configured`; `-Help` exists or does not | `-ModuleCommands`, `-Menu`, `-Environment` |
| the two renderers agree | `tkMenu -All`'s foot and `tkEnv`'s block print one identical inventory | `-Environment` |
| a tracker verb, per Space | prints `In <Space> (<tracker>)` before it acts; refuses an id that belongs to the other tracker | `-Setup` |

## The agent half -- `python3 -m pytest Tests/` (Windows: `python` or `py -3`)

| Scenario | What you see | Test |
| --- | --- | --- |
| a module's route with the flag off | **404**, not 403; no data read | `test_growth.py` (`test_every_read_route_is_404`), `test_reminders.py`, `test_manager.py` |
| the pane's routes asked about another Space (`?space=<slug>`) | that Space's repos and tier; an ADO one `supported: false`; an undeclared slug **404** | `test_studio.py` |
| a Space's repository visibility (`/visibility`) | `public`, `private` (`INTERNAL` too) or `unknown`, once per repository and held; an ADO Space or no tracker `supported: false` with `gh` never asked; below Tier 1 `unknown`, `gh` not asked | `test_visibility.py` |
| the flag's scope | an engineer flag holds across every org and an org cannot override it; the one org flag switches with the org | `test_features.py` |
| the tier | the CLI's and the agent's tier rules are one table | `test_tier_parity.py` |
| Azure DevOps shown | the shared table, from the Python side | `test_ado_enabled.py` |
| `/env`'s org state | active / local / archive, and what identity means under each | `test_env_org_state.py` |

## In a browser -- `cd web && npm run smoke`

`--modules=off` (the default) and `--modules=on` drive the real pages against a running stack: the
off run asserts no Growth or Meetings nav entry, no growth page, no 1:1 page and **no module data
requested**; the on run asserts the entries, the pages and that the data was asked for. Organize is
read from `/env` in-page. The Lounge's on-run check is still owed (deferred on the M1 card).

### The walk, when the grid changes

For a change that touches the strip, the nav or System, walk this once with a fresh `tkWeb -Dev`;
it takes five minutes and needs no data:

1. On an ADO Space, Tier 1: the anchor at the left reads the Space's name and is lit; Home reads Focus | Board | Sprint | Actions; System has four cards, and the anchor takes you back.
2. Switch to Demo from the avatar menu: the anchor's face changes with it; Home is the Board alone, no strip; the demo Spaces' tips at the foot.
3. Switch to a GitHub Space: Issues | Board | Backlog | Stats | Design | Docs; Home lands on the Issues, Backlog lists the cards release by release in rank order with the open issues no card holds after them, Design lists the repo's designs grouped by state, and Docs opens on the README -- a link in it to `docs/` opens that document in the same room.
4. Settings, Modules: turn each add-on off and on. The nav entry leaves and returns at once, with no
   reload; the Modules panel on System, a tile per add-on with its own switch, says `on` / `off` as you go (a switch there turns an add-on on or off without the drawer; Team Agile's is disabled and drawn off, "Off in this Space", wherever the Space does not work with agents); Lounge on shows four cards.
5. With the Lounge on, wear a skin from its dialog: every page, the face picker and the charts take
   the skin's palette; pick a theme from the avatar menu and the skin comes off.
