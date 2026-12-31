# Roadmap -- what ToolKit builds next, now that it is public

ToolKit 1.0.0 left its private repository on 2026-10-15. The roadmap that got it there was a waterfall
of eight phases and a public bar, and every line of it is either done or carried below. This file is
what replaced it: **the road so far**, kept short because the record is the cards; **the releases**,
each a version -- or, once, a refactor that ships none -- with a named "done when"; and the rule for
keeping the file honest.

The owner's three sentences still set the direction. *"This is the core purpose of this software and it
can't be turned off -- ADO can be turned off."* *"Software is an offering."* And the front door: the
product is the answer to one question -- how do you want to work? -- by yourself, on a team in Azure,
or with agents, and the cards are the record either way.

## How the work is carried

- **Internal work is a card** in the hub's toolkit Space, never a public issue. GitHub issues are for
  what strangers report and ask for. A card names the release it belongs to on its `**Release:**`
  line (`**Milestone:**` on an older card) -- an older card still on its `**Sprint:**` line, which still reads the same -- so the board's Release
  filter shows a release's cards without a tracker.
- **A release is the tag it aims for**: a semantic version, its section in [CHANGELOG.md](../CHANGELOG.md),
  a tag on main. Before the tag it is the plan below; after it, the record. The one exception is the
  rename, a refactor that ships no user-visible change and gets no version of its own.
- **The Azure DevOps way of working is not legacy.** The owner expects to work that way again -- an
  organisation's board, its sprints, its 1:1s and its accounting against Azure DevOps cards -- so every
  release keeps that path first-class: its verbs stay registered and tested, an Azure DevOps Space
  stays in the sample hub and in the owner's, and a release is not cut on the GitHub path alone. Where
  the Azure path can only be proved against a live organisation (VERIFY.md's gates), the release walks
  them or says it did not.
- **The GitHub milestones group the open issues by theme**, so a visitor sees what is being worked on
  and what is next. A release is a version and a tag on main, and it names the milestones it reached; a
  milestone is not a version.

## The road so far

Where it started, in the owner's words: an Azure-based system -- agile, prompt engineering, 1:1s and
accounting, all against Azure DevOps cards, for one engineer in one organisation. Every row below is a
step from that to a studio with Spaces, where the card is the engineer's own record and Azure DevOps is
one tracker of two.

| Date | What changed |
| --- | --- |
| 2026-09-19 | Azure DevOps can be absent: a `local` org runs the product from its files |
| 2026-09-20 | A card no longer needs Azure DevOps. One id rule, a short id of its own, the Spike type, the board with lanes, Billable, Daily from the cards' own dates -- "a huge milestone" |
| 2026-09-22 | Meeting agendas, not manager agendas: the communication add-on's series and carry-forward |
| 2026-09-27 | The second tracker: GitHub Issues through the same seam as Azure DevOps, dogfooded on the product's own backlog |
| 2026-09-28 | The Lounge: the room and the skins |
| 2026-09-29 | The Studio: every product a Space with its ledger, its designs and its specs |
| 2026-10-02 | Team Agile: the standup and triage over a repository's issues, the engine as text first |
| 2026-10-09 | The front door: how do you want to work? Core is ToolKit alone; Azure DevOps and orchestration are the add-ons |
| 2026-10-15 | **1.0.0, public.** The bar met, one squashed commit, CI on every push, the landing page, Dependabot |

The waterfall's phases 0 to 4 and 7 are in that table. Phase 5 (the first run), phase 6 (ledgers) and
phase 8 (the rename) are below, under the releases they now belong to. The four post-flip features F1
to F4 are there too, by their cards.

## The releases

```text
M1  1.1.0  The bar, held            done 2026-10-18: the defect queue dry, two refactors in, verify green
        |
M2  1.2.0  The standup sees the work    done 2026-10-22: both records joined, what moved, the agent in the room, the backlog
        |
M3  1.3.0  The Studio opens in a second   done 2026-10-22: one gh call cold and none warm, per Space, repository and tab
        |
M4  1.4.0  Ten minutes to your own board   cut 2026-10-24: the first run, the word, how we work, the landing page
        |
M4c 1.5.0  Team Agile says what it is   cut 2026-10-26: the Agenda, the Milestones tab and the award, every theme its own accent
        |
M1b 1.6.0  The bar, held again   cut 2026-11-09: the request gate, names are names, 5.1 reads every script, the Docker refresh, and the Backlog
        |
M2b 1.7.0  The standup seats the team   cut 2026-11-22: team size and the room, the org chart, the Agent line, the refined cast, one list shape, the settings drawer, the sign-in strip
        |
M2c 1.8.0  The org                     cut 2026-11-25: the shipped roles, the butler as a weekly bot, What's new, one record header
        |
M2d 1.9.0  The staffed org             cut 2026-11-27: the Org tab's presets, save and activate, zoom and the seat dialog, the Staff verb, the Prompt Poet in Decks
        |
M2e 1.10.0 The org at work            cut 2026-11-30: one seat prompt, vacate and the owner's portrait, the shared Copy the file path, front matter on every record, the hub read in place
        |
M2f 1.11.0 Triage and the backlog     cut 2026-12-14: Triage hands a card to a seat with a hold, Undo and drag, the Backlog tab and its reorder, the line back from Triage, the Releases timeline
        |
M2g 1.12.0 Releases read true         cut 2026-12-31: priorities p1 to p4, a release's planned, carried and milestones, the Growth quarter history, a refusal said once
        |
M4b 1.13.0 The tour                   Kit's narrated tour, and the ten-minute walk on a machine that has never seen the product
        |
M5         The rename                 a cards core and an ado module; no version
        :
M6  2.0    ToolKit installs itself    the big-picture session decides what the product becomes
```

### M1 -- 1.1.0, the bar held -- done 2026-10-18

The first release after the flip is the one that proves the public bar was not a one-day event.
**Done when:** the defect queue is dry, the two refactors that belong to it are done, and main's verify is
green on both hosts. **Met 2026-10-18**, the day 1.1.0 was cut: the defect queue was empty, both refactors were
in, and the verify run on the release commit completed green on Ubuntu and on Windows PowerShell 5.1.

- The defect cards: every bug in the toolkit Space's `current/`, including the raw `git` sweep behind
  the widened Portability clause.
- Two of the three refactors from the hub's quick-wins note (2026-10-16): the standalone shims folded into
  one prelude, and `Menu` split into its four jobs. The third, one skeleton for the Team Agile rituals, is
  M2's first item by the agent-in-the-room spec's build order, so the rituals are built on it rather than
  copied again; it is not part of this release.
- The two quality passes, the Muse pass (2026-10-15, 27 findings) and the Fable pass (2026-10-16): each
  finding a card, worked or closed with a reason. The bugs already in the queue came out of them.
- The two public issues the flip left open, the landing page's links and the Docker image on Linux, were
  not in this release; they are the first patch after it, 1.1.1, and need no entry of their own here.
- The public bar was the gate the flip was held to, met at 1.0.0; every release after it is held to
  [Contributing](CONTRIBUTING.md), "How a pull request is reviewed", and the release section in
  [AGENTS.md](../AGENTS.md), which is where those rules now live.
- The counts pasted from full runs, once, at the end.

The CHANGELOG's Unreleased section already holds Added and Changed lines a user would notice, so by the
versioning rule this is a minor release; the quality batch was first planned as 1.0.1, and the owner
picks the number when the section is renamed. After the first post-flip release, a tag ruleset (`v*`,
no deletion or update) is the natural next protection beside main's.

### M2 -- 1.2.0, the standup sees the work -- done 2026-10-22

Now that the team's own work runs on cards and the issues are the public's, Team Agile is blind to the
work that actually happens. **Done when:** on a GitHub Space the standup says the cards being worked as
well as the issues, says what moved and how many commits it took, and can answer for a stretch of days.

1. *Team Agile reads both records on a tracker Space* -- issues and cards joined on the id; a card
   checked not billable is not a standup row. (The card carries the Definition of Done.)
2. *The standup says what moved* -- closed, started, in progress, a counts line with the commits, and a
   `-Since <date>` window.
3. *The agent in the room* -- the old F2, the mirror points, grown into a spec: the hand-off block and the
   `StartWork` verb, triage assigning who, the suggestion rule as a shared table, the PM Corner's one derived line
   with the chevron that sends the work, and the launch through the bridge. The spec is written from the hub's
   `design/the-agent-in-the-room.md` before its cards build.
4. One skeleton for the rituals comes first, so the three above are built on it, not copied again.

**Met 2026-10-22**, the day 1.2.0 was cut: all four items on main, and beside them the backlog folder, `Plan`
and the in-play count, which the release did not name and the work demanded.

### M3 -- 1.3.0, the Studio opens in a second -- done 2026-10-22

Every GitHub Space costs the same on every machine: the foyer fires three `gh` reads per Space on
every mount, a repository's design notes are read one `gh` call per note, the Docs tab one call per
folder, and the standup re-reads the tracker and re-dresses unchanged facts through the model on every
open. Measured on 2026-10-17 against a hub with thirteen Spaces; each is a card with its numbers.
**Done when:** the foyer, the Design tab, the Docs tab and the standup each read GitHub in one call
cold and none warm, through one cache helper on disk keyed by what GitHub already hands back (shas,
updated-at), with the GUI untouched; the browser's own cache already holds a session. Its own release
because it is new scope since the flip and should not be judged as part of the quality batch; it follows the
standup release because the cards are small and independent and can be interleaved, while the standup is the
product's edge.

**Met 2026-10-22**, the day 1.3.0 was cut, measured on the Mac mini's real hub: the Design tab lists the Wasteland
Space's 190 design files in 2 s cold with one `gh` call, down from 91 s and 194 calls, and in 0.6 s after a restart;
the Studio's foyer reads every GitHub Space in 11 processes cold, down from 60, and in none warm; the status route
reads every card's day from one `git log`, down from 46 calls; and the standup and triage, re-opened within the
minute, make no tracker call and no model call. One cache on disk (`agent/core/disk_cache.py`), keyed by what GitHub
hands back, serves them all, capped by one rule; and the tier probe, the issue report, the counts paste and the web
lint were tightened on the way.

### M4 -- 1.4.0, ten minutes to your own board -- cut 2026-10-24

A stranger clones the repository, runs three lines, and ten minutes later has used the whole system on
their own board, without being asked for an account. **Done when:** that sentence is tested on a machine
that has never seen the product, and the tour is narrated. **Cut 2026-10-24** with the first run, the word,
how we work and the landing page on main and the nightly Windows run green; the two things that make the
sentence true for a stranger, the narrated tour and the ten-minute walk on a cold machine, carry to M4b so
the release is not held on a deck.

- The first run: watch, do, make your own -- the tutorial cards on the Demo board, with no Welcome page
  (the board is the progress). This is the old phase 5.
- Kit's guided tour, built and baked in the Wasteland studio and shipped into the deck module.
- The word for a Space and its one-sentence definition, now that a Space is a connection to software.
- New Space asks how you want to work, and the orchestrating answer writes the team's files. The old F4.
- The landing page's links back and forth, and its look at banner size.

### M4c -- 1.5.0, Team Agile says what it is -- cut 2026-10-26

Team Agile's page says what it is for, and what it shows has a place of its own. **Cut 2026-10-26** with all
three on main and green, ahead of the tour, which carries to 1.9.0 unchanged.

- The standup page opens on an **Agenda**: what moved since the last standup, and what is waiting on you,
  as cards with one action, Work it now; the suggestion's row above them; the text stays on its own tabs (C6VH).
- A **Milestones** tab with the tracker's progress bars, and the award dialog as the one place confetti
  fires, once per GitHub milestone per machine; the corner line links to it instead of celebrating (29QA).
- **Every theme keeps its own accent** again; the product's rose and wine are the landing page's and the
  wordmark's default only (U6FU).

### M1b -- 1.6.0, the bar held again -- cut 2026-11-09

The second release on the bar: the security and Windows review passes, worked to the end.
**Done when:** each finding from the two review passes is a card, worked or closed with a reason, and every
fix is proved on the host that broke it, Windows-1252 included. **Cut 2026-11-09.**

- **The request gate:** the agent accepts requests only from its own pages and the origins you configure.
- **Names are names:** a command prefix and a shortcut's name are each a plain name, read by one rule, and
  a hub, package or home folder whose name holds `[` or `]` works.
- **5.1 reads every script:** request bodies and card text are UTF-8 on Windows PowerShell 5.1, and no
  shipped script holds a byte that 5.1 could misread.
- **The Docker refresh:** a page refreshed in the Docker image stays on the page.
- **The Backlog:** `Backlog` and `GET /api/backlog`, a Space's waiting cards as one ranked table.

Carries to the next quality release: the rest of the review queue.

### M2b -- 1.7.0, the standup seats the team -- cut 2026-11-22

The standup stops reading as a report about a tracker and becomes a team in a room. **Done when:** a Space
says how many are in its standup and every seat is filled, the org has a chart with a seat for each model or
person, and a card names the model that works it. **Cut 2026-11-22.**

- **The room:** `spaces.<slug>.features.teamSize` seats 3, 6 or 9 with the chair counted, the work grain goes
  round the room one frame each, an idle worker gives an honest line about the day, and the played standup is
  nine windows in the refined cast, the empty desks only the windows past the size.
- **The org:** `OrgChart`, `GET /api/ritual/org` and the Org tab draw the hub's `org.json` as offices; a card's
  `**Agent:**` line names the model that works it, written by `Route -Assign`, and the standup seats by it.
- **One list shape:** every list in the web UI is one height with a plain title, one Open and a `...` menu;
  the System page has tabs; Team Agile's Milestones tab is Releases.
- **The settings drawer:** a setting with allowed values is a dropdown that opens on Default, a hub-held unset
  reaches the hub, the drawer opens loaded, and a signed-out Azure DevOps Space shows the sign-in command to copy.
- **The desk:** `Daily` in the terminal, `Burn -Reading` and the weekly burndown, `Test -Isolated`, the Python
  requirements floors, and the Windows PowerShell 5.1 fixes from the review queue.

Carries on: the tour (M4b), unchanged, now 1.9.0; and two `VERIFY.md` Gate 12 rows wait for the Windows host, the
requirements floors under a real `py -3` and the sign-in strip against a real signed-out `az`.

### M2c -- 1.8.0, the org -- cut 2026-11-25

The org's seats get roles of their own, and each one reads the work at hand before it does its job.
**Done when:** every office in the sample hub's `org.json` names a shipped role, and the butler runs weekly
on its own. **Cut 2026-11-25**, ahead of the tour, which carried on unchanged.

- **The roles:** `agentic/org/` ships the PM, the team lead, the VPs of engineering and product, the intern
  and the butler; each opens by reading its situation -- the Space, the tracker, the open cards, what waits on
  whom -- and a role of the hub's own under the same name wins.
- **The butler as a weekly bot:** a routine you schedule stamps every design with no id and reports what
  looks finished, with the evidence and the `MoveDesign` call that would archive it; it archives nothing itself.
- **What's new:** the web UI opens the release's notes the first time it runs a new version, and again from
  the account menu.
- **One record header:** every page that shows one record draws the same header, its File line a button
  that copies the path or the link.

### M2d -- 1.9.0, the staffed org -- cut 2026-11-27

The org chart stops being a file you edit by hand: you pick a starting org, save it, put it in use and staff
its seats, from the Org tab or from the terminal. **Done when:** an org can be started from a preset, saved,
made the one in use and staffed seat by seat without opening `org.json`. **Cut 2026-11-27**, ahead of the
tour, which carried on unchanged.

- **The presets:** the Org tab previews three starting orgs that ship with the toolkit -- Executive Suite (S),
  Branch Office (M) and Corporate Headquarters (L) -- each with its description and how the work flows in it.
- **Save and activate:** **Use this org** saves a preset to the hub as a draft beside the org in use, the
  Active dropdown chooses which saved org is in use, and every saved org says its state: Active, Draft or
  Inactive.
- **The seat dialog:** Assign on a vacant seat and Change on a staffed one, already filled in; a save made
  after `org.json` changed underneath it is refused rather than written over.
- **`Staff`:** the one writer of `org.json` -- `-Preset`, `-Activate` and `-Seat` -- which keeps hand edits
  to the file.
- **The shape:** a seat carries its own title, its session and whether it holds the merge, and
  `Config/org.schema.json` describes the whole file.
- **Zoom:** a large org opens fitted to the page's width, and a zoomed-in chart pans inside its own box.
- **The Prompt Poet Works the Board:** a third narrated deck in the Decks launcher.

### M2e -- 1.10.0, the org at work -- cut 2026-11-30

The org stops being a chart and starts running the work: any seat starts from one prompt with only its
session's name, and the record pages it reads all draw the same way. **Done when:** a seat can be started from
`agentic/org/seat.prompt.md` with its session's name alone, and every record page carries the shared **Copy the
file path** control. **Cut 2026-11-30**.

- **One seat prompt:** `agentic/org/seat.prompt.md` finds a seat in `OrgChart -AsJson`, its role, the seats
  beside it and the seat that merges; the merge is one duty file, `agentic/org/the-merge.md`.
- **Vacate and the owner's portrait:** `Staff -Seat <seat> -Vacate` or **Vacate this seat** empties a seat in one
  step, and the owner chooses their portrait from the cast.
- **One record header:** the docs viewer, a design note, a design document and a pull request's review comments
  carry the shared **Copy the file path** control, and every record page with front matter shows it as a small
  table under one title.
- **The hub read in place:** every hub route reads a file the same way, and a link that leads out of the hub is
  not served.
- **Smaller fixes:** the Sprint Velocity card draws the record as it is, five board lanes fit, the Org page keeps
  the org you were viewing, Check again fills the tracker cards after a sign-in, and two decks stop drawing a
  scrollbar beside their copy.

### M2f -- 1.11.0, triage and the backlog -- cut 2026-12-14

A GitHub Space's issues are triaged, ranked and released from the web UI.

- **Triage:** the Triage page hands the card in front to a seat of the org chart, the builder pool, Skip or
  Close, with a key per seat; each hand-off is held for five seconds with Undo before it reaches GitHub, the
  card can be dragged onto any seat, Skip or Close, and the page matches its design.
- **The Backlog:** a GitHub Space's Home has a Backlog tab after the Board, release by release in rank order,
  then the cards with no release and the open issues no card holds. Reorder ranks a card by its rank, its grip,
  Alt+Up and Alt+Down or its menu, and an item with no release can be placed in a release; each move is held with Undo
  and written to the hub's order file, never to GitHub.
- **Back from Triage:** coming back to the Backlog shows a green line saying how many issues were routed and
  which release they are in, and the rows that landed are marked new.
- **Releases:** `Releases` and the Releases tab say which release each card shipped in, page through shipped
  releases with their notes and release candidates as a timeline, open on a planned release with its cards
  and any GitHub milestones it wraps, and suggest the next version number.

### M2g -- 1.12.0, releases read true -- cut 2026-12-31

Triage's severities became priorities p1 to p4; a shipped release splits its cards into planned, carried and
unplanned and lists the GitHub milestones it reached; the Growth page shows the quarters before this one; and a
command that refuses says so once, with exit code 2, on the command line and in the web UI.

### M4b -- 1.13.0, the tour

**Done when:** Kit's guided tour is narrated and in the launcher, and the ten-minute walk has been timed on a
machine that has never seen the product (the `VERIFY.md` Gate 12 row 4D77 added, with the time on it).

- Kit's guided tour, built and baked in the Wasteland studio by the owner and the VP of product, shipped into
  the deck module by a crew card (X7V9).
- The walk: a fresh clone, three lines, the Demo board's To do lane empty, the stopwatch time on the row.

### M5 -- the rename, no version

One structural change that ships no user-visible difference and is cleaner done in public than held:
a `cards` core and `ado` a module beside growth, communication and deck. The invisible half of the
carve, the old phase 8, done alone when nothing else is in flight.

### M6 -- 2.0, ToolKit installs itself

The owner's "ultimate milestone": ToolKit delivered as an app that installs itself, rather than a
PowerShell module, a Python agent and a Node build a person assembles. It is a major version because
it changes what a user does to get the product. **It is not designed yet.** It waits on the big-picture
session, below, and nothing in M1 to M5 builds toward it or away from it.

## Not placed

Kept as cards, fitted in when a release has room, none of them scheduled: the ritual engine in its
own repository (the old F3; "refine what exists" first, said on 2026-10-16, so it waits for the features
talk); a backlog of cards (plan one for later); local sprints' write side; flights that protect unfinished work; Daily paging back
past last week, and a week that is not one engagement; Teams as a connection; a real stress-check verb;
the review archive's averages and exceptions; meet the team; the standup's voices; the Electron
question's smaller cousins. The known gaps a reader can trip over are in [Known gaps](KNOWN-GAPS.md).

## The big-picture session

After M1, before M4 is built, one session with the owner answers three questions, and the answers
go into this file:

1. **Who is the user now?** The front door says a studio developer orchestrating agents, and the owner
   is also the engineer who will work the Azure way again. Both are first-class (above); the question
   left is only which of them the first run walks first, since a ten-minute tour cannot do both.
   **Answered 2026-10-23: the studio developer walks first.** The ten minutes are cards on a board with
   no account anywhere -- five tutorial cards on the Demo board, each finished by doing what it teaches,
   ending at the **+** ([the first run](QUICKSTART.md#the-first-run-one-command)). The engineer on Azure
   DevOps finds the Connect card on Home and the Azure demo Space exactly as before, and the first run
   never asks how you work; the three demo Spaces show all three answers.
2. **What does "installs itself" mean?** An Electron shell around the three halves, a single binary, or
   a better three-line install. This decides whether M5 exists.
3. **Is the ritual engine a feature or a product?** Its own repository with ToolKit as one consumer
   changes who files its issues and where its design lives.

## Keeping this file honest

When a release's "done when" is met, mark it with the date, here, in the same commit as the tag's
release pull request or the refactor's merge. When the order changes, change it here and say why. A card
names its release on its `**Release:**` line (`**Milestone:**` on an older card, and an older one still on its `**Sprint:**` line); this file names
the releases. This is the only place their order is written down; the GitHub milestones group the open
issues by theme and carry no order of their own.
