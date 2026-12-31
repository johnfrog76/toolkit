# The CLI

The CLI is the whole workflow as PowerShell verbs, `tkNewPrompt` to `tkCloseItem`: it makes a card,
threads the work into it, ships it and closes it, and nothing else has to be running. This document is
its manual -- the prefix, the workflow and the state it derives, every command, what works without a
tracker, how a command refuses, the log, AI review and the agentic workflows. The five verbs are on
the front page, the root [README](../README.md), and [a day in them](#a-day-in-the-cli) is below;
installing is [Quick start](QUICKSTART.md); settings are [Configuration](CONFIGURATION.md).

## The prefix

Every command is `{prefix}{Command}` -- `tkStatus`, `tkNewPrompt`, `tkArchive`. **The prefix is
data, not code.** It comes from `commandPrefix` in config and defaults to `tk`.

Change it by setting `commandPrefix` in `config.local.json`, or register additional prefixes at
runtime. A prefix is a letter, then letters or digits; `Config` and `Register-PromptAlias` refuse
anything else, and a file that holds one falls back to `tk` with a warning:

```powershell
Register-PromptAlias -Prefix gt                            # gtStatus, gtNewPrompt, ... every command
Register-PromptAlias -Prefix ab -Commands Status,Archive   # just these two
```

This is a **multiton**: any number of named prefixes over one shared implementation. Nothing is
duplicated and nothing is forked -- `tkStatus` and `gtStatus` are the same function. Prefixes may
carry different command subsets and are free to drift; there is nothing to keep in sync.

Registering a prefix will not silently steal a name that already points elsewhere. It warns and
skips unless you pass `-Force`. Registering the same prefix twice is silent.

That is the whole mechanism. There is no per-prefix data file and no registry of prefixes: a prefix
is a registration in the shell that made it, `Menu` prints the one config names, and nothing
reconciles two prefixes because nothing needs to -- they are the same functions. `tkTestToolkit
-Menu` holds the contract: every alias a second prefix registers resolves to the same function
the first one does, `-Commands` registers exactly what it lists, and a collision is a warning.

---

## The workflow

The loop, end to end. Everything accumulates in one file.

```powershell
tkNewPrompt 113        # ADO card 113 -> prompt file in {promptsRoot}/{org}/backlog/ -- planned
tkNewPrompt 113 -Now   # ...or in {promptsRoot}/{org}/current/ -- in play at once
```

**On an Azure DevOps Space there is no Backlog.** The team's backlog lives in Azure DevOps and work
is opened to you by assignment, so `NewPrompt` writes the card to `current/` as `-Now` does, and the
board draws four lanes. A local or GitHub Space is unchanged: `backlog/` first, five lanes. The Space's
tracker is the one resolver's answer (`Resolve-P20Tracker`; `/env`'s `tracker`).

Creates the file in the shape matching the work item type, seeded with the card's title,
repro, acceptance criteria, sprint and link -- plus a suggested branch name.

**A new card is planned, not in play.** It lands in the Space's `backlog/`, and `Status` lists it after
the cards in play. It is pulled into `current/` when you decide -- `tkMove 113 -To Active` -- or by its
first write: the first `tkThreadHash` into it, its `tkNewPR`, or `tkMove 113 -To InProgress`. Each of
those MOVES the file to `current/` before it writes, so the flow below is typed exactly as it always was
and the card arrives in play with its first commit on it. `-Now` skips the backlog. `tkMove <id> -To
Backlog` parks an Active card again -- one with nothing threaded; anything threaded is in play and the
verb refuses ([the card](hub/cards.md), "State is derived, never stored").

**With no `az`, the same verb takes a title instead of an id**, makes no ADO call, and produces the
same file with the board's fields marked not linked:

```powershell
tkNewPrompt -Title "Timeout on large files" -Type Bug
```

That is the Tier-2 entry point to everything below -- see
[Creating a card with no ADO](#creating-a-card-with-no-ado).

**`current/` is protected: a card travels one way.** Run `tkNewPrompt 113` again while card 113 is
still in `current/` or `backlog/` and you get *that card back* -- its path, exit 0, nothing written, and no ADO
call, so the board card is not reassigned or moved either (with `-Now` on a planned card, it also names
`tkMove 113 -To Active`). A day's notes, commits and review rounds
are never scaffolded over. The card is found by **id**, through the same rule `Archive` uses, so `Task113-an-older-title` is
still card 113. There is no switch that overwrites; to start a card over, move or delete the file.

A card that has already gone to `archive/` does not block anything: `tkNewPrompt 113` then scaffolds
a fresh card in `current/` -- the bug came back -- and archiving *that* one keeps both, the earlier
round renamed `-r1` and the new one filed `-r2`, then `-r3` -- by the card's ID, so a card whose title
was edited between rounds is still the same card and each round keeps its own slug. Nothing in `archive/` is ever
overwritten either (`tkArchive -Help`, "Round history").

The new card **links back, and quotes nothing**. When `NewPrompt` scaffolds a card (the board form or
`-Title`) whose id already has rounds in the Space's `archive/` -- matched by id, the rule `Archive`
counts rounds with -- it writes one line under `> Template:`, `> Previous round: ../archive/<latest round>`,
and prints `[*] Round N of this card; previous round: archive/<file>` (N is the earlier rounds plus one).
There is no `-Round` switch: the number is `Archive`'s to assign, at archive time. No `## Outcome` or any
other text is carried forward, and a card already in `current/` is still returned untouched.

Work the card. Write your diagnosis and decisions **into the prompt file** as you go; that is the
whole point of it. Commit as normal, then:

```powershell
tkThreadHash           # run IN the code repo -- every commit on this branch lands in the Git section
tkStatus               # every active card and its derived state
tkNewPR                # opens the PR, moves the ADO card to Code Review, writes PR URL back
```

**`ThreadHash` reads the repository you run it in, and only that one.** It asks git for every commit
on the current branch that is not yet on the project's `defaultBranch` -- the same branch `NewPR`
will target -- and writes each as its own `- {short-hash} {message}` bullet under `Commits:`, oldest
first. Run it once after the last commit, not once per commit: a hash the card already carries is
skipped, so re-running adds nothing and the `- (pending)` placeholder goes the moment a real commit
lands. The card is found from the branch name when you do not name one. A `[commit]` placeholder in a
review reply takes the **newest** commit the run adds -- in a second review round, the fix, not the
branch's first commit -- or the hash `-Hash` names. A run that adds nothing leaves the placeholder and
says so: commit the fix and run it again, or fill it in by hand.

The hub is **not** the code repo -- it need not even be a git repository (`storeSync: none`) -- and
reading the hub's history here would record the hub's own commits as the work's and report success.
So **a location that is not a git repository is a refusal**, not a guess, and it names the way round
it:

```powershell
tkThreadHash -Hash abc1234    # thread one explicit hash, from anywhere
```

Then review:

```powershell
tkGetPRComments        # fetch PR review comments, append them to the file
tkReplyPR <pr> <thread> -Reply "..."
tkReplyPR <pr> <thread>      # post the reply already drafted in the card
```

**A thread is a conversation, and the card gets all of it.** `GetPRComments` is append-only and
idempotent -- run it as often as you like; a comment the card already holds is never written twice
-- and it deduplicates by **comment**, not by thread. So when a reviewer comes back inside a thread
the card already has ("that fix is not enough, see line 40"), the next run appends that reply as a
triage item of its own, with its own `Decision:` and `Reply:` slot, marked
`Follow-up: (Thread 874 / Comment 3)`. Your own replies arrive the same way -- and `tkReplyPR` also
fills the thread's `Reply:` slot, and the `Posted:` line under it, the moment it posts, so the card is the record before the next fetch
as well as after it.

**Each comment's `Published:` line is ISO 8601 in UTC** -- `Published: 2026-12-04T20:15:45.123Z` -- on
every host and in every culture, so the PR Comments page can say how old a comment is. Cards fetched
before carry `Published: 12/04/2026 20:15:45`, month first; the page reads those too, and leaves the
age empty for a date it cannot read rather than guess one ([the card](hub/cards.md), "Inside the file").

**The side record.** Besides the card, a run writes one small file per PR, repository and day,
`<promptsRoot>/<promptsFolder>/pr-comments/<date>-<repository>-PR<id>.md` (the PR title, its URL, the fetch
time, the repository and the count of new comments; the repository is made safe for a file name, so
`acme/widgets` is `acme-widgets`). The repository is in the name because a PR number is per repository.
**Nothing overwrites one:** a second fetch the same day adds its own `Fetched:` and `Comments:` lines to
the record already there. Nothing reads it today: the review count, `prsReviewed`, counts `LogPeerReview`'s
`reviewed-` records. **With `-OutputFile <path>` it is not written at all** -- the named file is the only file
that run writes, and the verb prints one line saying the side record was skipped -- so a run aimed at a
scratch file leaves nothing behind in the hub.

**On a GitHub board** `GetPRComments` reads through `gh api`, and reads all three places GitHub keeps a
review: the inline review comments (a reply joins the thread of the comment it answers), the
conversation tab, and each review's own summary text. Each becomes a thread in the same block shape,
under GitHub's own id -- the root comment's, the comment's, the review's -- so a later reply has
something to answer. What does not carry over is not invented: GitHub has no severity or category
on a comment, and its REST API does not say whether an inline thread is resolved, so a block's
`Status:` says what the thread IS (`review comment`, `review comment, outdated`, `review, changes
requested`, `conversation`). Kept whoever wrote it: every inline comment (it is anchored to code) and
every review with text. Not triaged: an empty comment, a review with no text (an approval is a vote),
and a conversation-tab comment from a Bot account (CI, coverage, deploy previews) -- which the card
still NAMES, on its `Non-actionable threads` line, so nothing is dropped unseen. **The repository**
comes from the card first: the one in `current/` whose `PR URL:` names this pull request (`NewPR` wrote
it) names the repository too, so the browser, with no checkout, needs nothing else. Then `-Repository`
(`owner/name`, or a name under the board's owner), then this checkout's GitHub remote (never the
Toolkit's own), then the board's one repository. A board with several and none of those is refused,
naming them -- a read, but it writes a card, and the same number on the wrong repository is someone
else's review. **The card** is the one whose `PR URL:` names it, else the head branch's, else the issue
the pull request's body names (`NewPR`'s `Issue: #n` line, or a closing keyword such as `Fixes #n`).

### Answering on a GitHub board

`ReplyPR <pr> <thread>` takes the `(Thread N)` the card shows and finds
the repository the same way, in the same order. The id is one of the three kinds above, and each is
answered the way GitHub allows. An **inline thread** gets a real reply, through REST
(`pulls/<n>/comments/<root>/replies`, to the thread's first comment -- GitHub replies to a top-level
comment only, so a follow-up's id answers through its root). A **conversation comment** or a **review's
summary** has no thread on GitHub, so the reply is a new comment on the pull request that opens with a
link to the one it answers (`In reply to <url>:`, or `In reply to comment <id>:` when GitHub gives no
URL). The next `GetPRComments` reads that comment back into the thread it answers, as a follow-up -- a
reply to that reply lands there too -- and a reply whose comment is gone, or is a bot's, stays a thread
of its own. A card that already holds such a reply as a thread of its own keeps it, and does not get it
twice. Bodies travel as a JSON file (`gh api --input`), never in an argument --
Windows PowerShell 5.1 drops a bare `"` from a native command's argv. **`-Status`** keeps Azure DevOps'
words and maps the ones GitHub has: a review thread is only resolved or unresolved, and REST cannot set
either, so the status goes through GraphQL. `fixed` and `closed` run `resolveReviewThread`; `active`, the
state a reopened thread returns to on Azure DevOps, runs `unresolveReviewThread`. GraphQL names a thread
by a node id REST never shows, so the thread is first found by its first comment's REST id
(`reviewThreads`, a hundred at a time, paged). A thread already in that state is said and left alone.
`byDesign`, `pending` and `wontFix` carry a reason GitHub has nowhere to keep, so each is **refused by
name, before anything is asked or posted**, exit 2 -- say it in the reply instead. The statuses each
tracker accepts are one list in `consts.json` (`replyStatuses`): `ReplyPR` checks `-Status` against Azure
DevOps' six on either tracker (a word that is not one of them is refused, exit 2, its hint naming the six and the key,
`consts.json` `replyStatuses.ado`, before anything is asked or posted), its GitHub refusal reads GitHub's three, and
the PR Comments page offers only those on a GitHub Space (`fixed`, `closed`, `active`), mapping a
suggested reject or modify to `active` and saying in the draft that the thread is left open. On a conversation
comment or a review summary there is no thread to resolve: the reply is posted and the line says
`-Status` was not applied. The card's `Status:` line reads `resolved` or `unresolved` afterwards.

### When it ships

Archive the card:

```powershell
tkArchive <ID>         # move current/ (or backlog/) -> archive/, and commit if storeSync is 'git'
tkArchive <filename>   # the long form; a partial name is named before it moves
tkArchive -Relink      # rewrite every card's package links from where things are now
```

### A day in the CLI

```powershell
tkMyWork                     # Coffee in hand -- what's assigned to you
tkNewPrompt 12345            # Work item 12345 blooms into backlog/ -- yours, planned
# ... code, commit, push ...
tkThreadHash                 # From the CODE repo: the card moves to current/, its commits thread in; In Progress
tkNewPR                      # Open the PR; the card walks itself to Code Review
tkGetPRComments              # Pull every review thread into the prompt file
tkReplyPR 140123 1342185 -Reply "Fixed in abc1234." -Status fixed
tkArchive 12345              # Your ledger says Done -- the file moves to archive/
tkCloseItem 12345 -Comment "Shipped."   # ...and the board agrees
```

Or, once the pull request is merged, the last two in one: `tkLand 12345` asks the tracker whether it
merged, records the merge commit on the card, closes the work item with a comment naming that commit
and archives the card -- and refuses, writing nothing, while the pull request is still open.

Nothing in that sequence asks you where anything is. The active Space is assumed, the prompt file is
found from the branch, and the PR is found from the card. Switch context any time -- `tkSwitchSpace
demo` for a presentation, `tkSwitchSpace globex` to come back -- and every query and prompt re-scopes.

A shell that is already open follows the file. `config.local.json` and the hub's `hub.json` are read once, at import, and their write times are remembered; the next verb you type (and `Env`) compares them and, if either changed -- the GUI's switch, `Config -Set` or `SwitchSpace` from another window, a hand edit -- re-reads the config before it runs, saying `Space changed to <slug> since this shell loaded (it was <slug>); re-read.` once (`Config changed since this shell loaded; re-read.` when it was not the Space, a module flag for one). So `NewPrompt` never files a card into a Space you already left. `P20_ACTIVE_SPACE` still wins for the process it is set in -- and the two environment overrides, `PROMPTS_ROOT` and `P20_ACTIVE_SPACE`, are compared the same way, so one exported after the shell loaded the toolkit is seen on the next verb like a changed file (`Hub changed to <path> since this shell loaded (it was <path>); re-read.`), and `Env`'s `Hub` check and its `Your hub` row cannot name two hubs in one report.

**Those last two lines are one event, posted twice.** `tkArchive` writes to your ledger; the tracker
is the organisation's. Neither is a copy of the other, and nothing reconciles them automatically, so
if you run only the first, your files say Done while the board still says Code Review. `Land` is the one
verb that posts to both on purpose, and only after the merge: it runs `CloseItem` and `Archive` as they
are, in that order.
[The two can disagree](#3-the-two-can-disagree-and-nothing-notices) explains why that separation is
deliberate rather than a missing feature.

### The other day: triage

Not every card earns a prompt file. Working a queue of accessibility bugs, most of the answer is
"not reproducible on the current build" -- no branch, no PR, nothing to archive:

```powershell
tkMyWork -State New
tkCloseItem 232271 -Comment "No repro on iOS 18 / VoiceOver 17.6." -Reason CannotReproduce
tkCloseItem 232284 -Comment "Host app sets role=application; see 232271." -Reason AsDesigned
tkCloseItem 232290 -Comment "Superseded by the 4.2 control rewrite." -Reason Obsolete
```

`-WhatIf` prints the transition it would make and calls nothing, which is worth using on the first
one of a batch. On Azure DevOps, bugs go to **Resolved** with the reason; stories, tasks and features
go to **Closed**. The reason list the tool knows is a convenience, not a limit -- anything else is
passed to ADO verbatim and the project's process template decides.

### State: three machines, not one

This trips people up, so it is worth being exact. There are **three** states in play and they are
kept in different places by different things.

| | Lives in | Changed by | Can go backwards |
| --- | --- | --- | --- |
| **Prompt file** | derived from the file's own text | writing a token into the file | Yes -- delete the line |
| **ADO work item** | stored in ADO | `NewPrompt`, `NewPR` | Only by hand |
| **Pull request** | stored in ADO | ADO itself, when merged or abandoned | No |

#### 1. The prompt file -- derived, never stored

No status field exists. `tkStatus` re-reads the file every time, in **this order** (the rule and
the fixtures that hold both halves to it are [docs/hub/cards.md](hub/cards.md), "State is derived,
never stored"):

| Check | State |
| --- | --- |
| File is in `backlog/` | **Backlog** -- planned, not in play |
| File is in `archive/` | **Done** |
| A line starts `PR URL: https://`, or a footer line `**Review:**` | **Code Review** |
| A line is a bullet with a 7+ character hex hash -- `- 80e2168 message` -- or a footer line `**Started:**` | **In Progress** |
| None of the above | **Active** |

**Order matters.** `PR URL:` is tested first, so a card with a PR URL and no commit bullets still
reads Code Review. And the hash must be **its own bullet line** -- an inline or comma-separated
list is not detected.

Writing the token *is* the state change. That is why the commands that write to the file are the
state machine rather than conveniences, and why editing the file by hand is a legitimate way to
correct state.

**Two writers per lane.** Git's tokens move a card by themselves; for the card that has
nothing checked in or no pull request -- a PowerShell script written on a bench, a spike that ends in a
finding -- a person writes the line instead, with `Move`: `-To InProgress` writes `**Started:** <today>`
into the footer, `-To CodeReview` writes `**Review:** <today>` ("look at this thing"), and `-To Done` is
`Archive`, exactly. The state rule (`Scripts/Get-PromptFileStatus.ps1`, its own file, dot-sourced by
`Status` and `Move` alike) reads a person's line exactly as it reads git's; the `**Review:**` line outranks
a commit bullet as `PR URL:` does. A card travels one way: `Move` refuses a lane behind the card, and the
way back is to remove the line by hand. Dropping a card on the board runs this verb through the bridge.
The org may CALL its lanes what it likes (`spaces[].laneNames`, [Configuration](CONFIGURATION.md)); `Status`
prints the contract's five words, because it is the ledger.

**Two lanes are folders.** `Move -To Active` moves a planned card from `backlog/` to `current/`, and
`Move -To Backlog` moves an Active card back -- refused, exit 2, for a card with a commit bullet, a
`PR URL:`, `**Started:**` or `**Review:**` (threaded work is in play, not backlog). Either move is a
rename: the card's bytes are not touched. `-To InProgress` and `-To CodeReview` on a planned card pull it
into `current/` first and then write their line, as `ThreadHash` and `NewPR` do -- one helper,
`Scripts/Move-CardFolder.ps1` (`Invoke-P20PullIntoPlay`), so a card in `backlog/` never carries an
in-play token.

**`Status` lists the cards in play, then the backlog folded.** The numbered list is `current/`; after it,
one block names `backlog/`: `Backlog (3), planned -- not in play:`, the file names on one line, and the
`Move <id> -To Active` hint. A planned card is never a numbered row.

**`Status` opens with the WIP line when `limits.inPlay` is set.** One number per machine
(`{prefix}Config -Set limits.inPlay=5`, [Configuration](CONFIGURATION.md#limitsinplay----the-wip-line)): the list
opens with `in play: 4` at or under it and `in play: 7 of 5` past it (amber). The count is every card in
`current/` -- Active, In Progress and Code Review -- and never `backlog/` or `archive/`. "of N" is said only
past the limit. It is a line the product says, never a gate: nothing refuses, nothing blocks a pull and no
card is hidden. Unset, there is no line. The board's Active column head says the same thing.

#### The two dates a card carries, and the cards that never got them

A card is stamped `**Created:** yyyy-MM-dd` when it is scaffolded and `**Closed:** yyyy-MM-dd` when
it is archived. The pair is what lets an archived corpus be reported over -- billing included --
**without reading git**, and an existing stamp is never rewritten: re-archiving a card does not
change when it closed. A `**Closed:**` line with nothing after it is no date: closing writes the day on that
same line, and every reader takes the date from that line only.

#### The third line: Billable

Daily -- the week, a day at a time, that a timesheet is filled in from -- is **built from the cards'
own dates**: a card is on every working day from its `**Created:**` to its `**Closed:**`, or to today
while it is open. Git, when the hub has it -- as a repository of its own or as a folder inside one --
only **enriches** that: it says which of those days a card
was actually touched and lends a date to a card that has none. It never adds a day outside a card's
own interval, so reorganising the hub never brings an archived card back onto the timesheet. A hub with **no git at all** -- the first-run hub is one -- is billed the same way.
**A weekend belongs to the week after.** Only weekdays render, and time is in by Friday, so anything
dated Saturday or Sunday -- a `**Closed:**`, a commit, a `**Review:**` -- is billed on the Monday
after: a card closed on Saturday reads active through Friday and `resolved` on Monday.
Daily is in the browser and in the terminal, for any week. The page opens on this week and steps back
a week at a time; `Daily` prints this week, `Daily -LastWeek` the week before, and
`Daily -Since <yyyy-MM-dd> -Until <yyyy-MM-dd>` any window -- the same text the page's Copy All copies,
built by the same script (`agent/ado/Get-WeeklyBilling.ps1`) from the same Space folder, on the output
stream so it pipes. A window is both ends or neither, each a `yyyy-MM-dd` day, the first not after the
last; anything else is refused, exit 2, in the sentence the page shows for it (`consts.json`
`billing.text`, one rule in `Scripts/Resolve-BillingWindow.ps1`).

One line takes a card off it:

```text
**Billable:** no
```

**No line means billable**, so a card written before the line existed, and a card that came from a
work item, is billable without anyone saying so. `Billable <id|file> -No` writes the line, directly above
`**Created:**`; `Billable <id|file>` **removes** it rather than writing "yes", so a card that was
marked and unmarked is byte for byte what it was. The card is looked for in `current/` and then in
`archive/` -- the usual moment to notice is Friday, when it is often already closed -- by its exact id
(typed in any case) or its filename; a name that matches two cards is refused with both named (the "A card id that names its repository" row of the messages table). It
writes through `Set-P20CardLine` (`Scripts/Set-CardLine.ps1`), the one way a verb adds a footer line to
a card that already exists: the card keeps its own line endings, and a card that already says what was
asked is **not written**, so its modified time does not move. Daily says what it left off -- "1 card
marked not billable is left off" -- because a card missing from a timesheet without a word reads as a
bug. A card with **no date at all** and no git to lend one is counted and never guessed at. The same
line keeps the card off Team Agile's standup ([`docs/modules/solitaire-agile.md`](modules/solitaire-agile.md),
"The two sources, joined"), read by the same reader, `Test-P20CardBillable` in
`Scripts/Get-PromptFileStatus.ps1` (`card_billable` in the agent).

Cards written before the stamps existed carry neither, and their dates live in exactly one place,
the hub's commit history -- which is not permanent: a repo gets squashed, re-homed or archived.
`Scripts/Backfill-CardStamps.ps1` is the one-time repair. It is **not a verb**; run it once per hub:

```powershell
pwsh -NoProfile -File Scripts/Backfill-CardStamps.ps1 -WhatIf     # what it would write
pwsh -NoProfile -File Scripts/Backfill-CardStamps.ps1             # write; it does NOT commit
git -C <hub> commit -am "backfill: Created/Closed stamps from git history"
```

It follows each file through its renames. **Created** is the oldest commit that is still that card;
**Closed** is the day the file most recently *entered* an `archive/` folder. Three rules: a folder reorganisation is not an event (a move *of* `archive/` is not a move
*into* it); a "copy" git detects from another card lends this card no history; and a stamp that is
already there is never touched, so it is idempotent. Every day it writes is the commit's AUTHOR
instant read on this machine's clock (`git log --format=%at`, converted by `ConvertTo-P20LocalDay` in
`Scripts/ConvertTo-LocalDay.ps1`) -- never `%ad`/`%ai`, which is the day where the commit was made. Every
reader of a date from git uses that one helper (the agent's twin is `agent/core/clock.py`), and
`Tests/Test-BackfillStamps.ps1` fails if a script asks git for a zoned date. Dated PR records and
`growth/` are not cards and are skipped; a hub that is not a git repository is a stated refusal.

**Commit it with a subject that starts `backfill:`.** Billing skips the commits the toolkit itself
makes for mechanical reasons -- that one, and `sync: refresh package links` -- because they touch
cards nobody worked on.

#### A card's picture: Cover

A card can carry a picture -- the snap of what was wrong, and of what landed. Nothing is configured and
nothing is required; a card without one is a complete card.

```powershell
tkCover K7M2 ./snap.png              # the cover: assets/Spike-K7M2/cover.png, and one footer line
tkCover 214 ./before.png -Before     # the other half of a before/after proof
tkCover K7M2 ./snap.png -WhatIf      # what it would copy and write; changes nothing
tkCover K7M2 -Remove                 # deletes the picture and its line
tkCover -Samples -WhatIf             # an older Demo: which sample cards would be dressed; changes nothing
tkCover -Samples                     # ...and dress them
tkNewPrompt -Title "Tags overlap in search" -Type Bug -Before ./snap.png   # born with it
```

The picture is copied into the Space's `assets/<card key>/` -- beside `current/` and `archive/`, never
among the cards -- and the card names it with one line written through `Set-P20CardLine`, above
`**Created:**`: `**Cover:** ../assets/Spike-K7M2/cover.png`. The card key is the filename's type prefix and
id (`US-467`, `Task211`, `Spike-K7M2`, `214`). The card is found in `current/` and then `archive/` (proof
often arrives after a card is Done), by its exact id or its filename.

- **Refusals, exit 2, one sentence each:** no such card; a path that is not a file; a type that is not
  png, jpg, jpeg, webp or gif; a picture over 5 MB, with the limit in the sentence.
- **Attaching again replaces that card's own picture** and says so. A file the verb did not write -- a
  mock someone put in the folder -- is never touched.
- **Rounds share a folder.** A card that came back takes the first name no other round's line holds:
  `cover`, `cover-r2`, `cover-r3`. The archived round keeps drawing its own picture.
- **With `storeSync: git`, the picture and the card are one commit**, the way `Archive` commits a move;
  otherwise nothing is committed and the verb says so.
- **`-Samples` is the upgrade path for a Demo copied out before the sample cards had covers**. For
  every card the package's `samples/hub` ships with a cover, in a Space of the same folder name in your
  hub, it attaches that picture -- through the same writer, one card at a time -- when the card has no
  `**Cover:**` line. It never touches a card that has a cover line (even one whose file is gone), a card
  the sample does not ship (matched by exact filename), or a Space that is not a sample's, and it copies
  no `assets/` in bulk. It takes no card, no image, `-Before` or `-Remove` (exit 2 if given one);
  `-WhatIf` lists the cards and writes nothing; a second run finds nothing to do. `Update` prints the
  count and this command when there is something to dress, and never writes it itself
  (`Scripts/Get-SampleCoverGaps.ps1` is the one list both read).

The board draws the cover as the top of the card's face, the Home list as a thumbnail, the card page under
its header (Before and After side by side). The rule a reader applies to the line is in
[the card's own document](hub/cards.md#a-cards-pictures----spaceassets).

#### 2. The ADO work item -- stored, changed as a side effect

| Transition | Done by | Only when |
| --- | --- | --- |
| `New` -> `Active` | `tkNewPrompt <id>` | The card is **exactly** `New`. Any other state is left alone with a warning. |
| `Active` -> `Code Review` | `tkNewPR` | That work-item **type** has a `Code Review` state in that project -- some Bug definitions do not, and it says so and skips. Already `Code Review`, `Resolved` or `Closed` is also skipped. |
| anything -> `Closed` | `tkCloseItem`, or `tkLand` | `tkArchive` never contacts ADO. Closing the card is a verb you type: `CloseItem`, or `Land` once the pull request is merged, which runs `CloseItem` and then `Archive`. |

#### 3. The two can disagree, and nothing notices

`tkArchive` marks the file **Done** and leaves the ADO card wherever it was. Archive a month of
work and ADO may still show every card in Code Review.

That is deliberate rather than an oversight -- the file is the record
([docs/hub/cards.md](hub/cards.md)), and the tracker is a place the organisation looks. So **"Done"
locally does not mean "Closed" in ADO**, and **no command reconciles the two behind your back** (`Land`
closes and archives together, but only when you type it): `Archive` never contacts
ADO, and nothing writes the board for you. If the board matters to someone else, close the card yourself.

What notices is **`tkStatus -Board`**, an opt-in, read-only join. For every card in `current/` linked to a
work item it reads the item's `System.State` once (`az boards work-item show`) and adds `Board: <state>`
to the card's line; a card with no work item (a lettered id, or `(not linked)`) has no Board cell. It
flags, with `(differs)`, only a **definite** mismatch -- a card in `current/` whose item is Closed, Done,
Removed or Resolved -- and ends with a one-line count. Everything else is shown, not judged: there is no
defined mapping between a local Code Review and an ADO state, and none is invented. The other definite
mismatch, a card in `archive/` whose item is still open, is part of the rule
(`Get-P20BoardMismatch` in `Scripts/Get-WorkItemRecord.ps1`) but `Status` lists `current/` only, so it is
not read yet. `-Board` is **refused** -- one stated `Error:` and exit 2, naming what is missing -- when
Azure DevOps is off for the Space, the Space's board is GitHub, there is no board address, `az` is not
installed, or `az` is not signed in; plain `Status` is unchanged and works with no ADO at all. It never
writes, to a card or to the board.

#### Every tracker verb names the space it acts in

`NewPrompt`, `CloseItem`, `NewPR`, `GetPRComments`, `ReplyPR`, `AddPRReview`, `Land`, `MyWork`, `MyPRs` and
`Dashboard` each print one header line
before they contact a tracker -- `[*] In <Space> (<tracker>)`, the active space's display name and
`ado`, `gh` or `local`. An id is unambiguous **within** a space; across two configured tenants the
same number names two different cards, and the active space decides which one silently. A guard
refuses a wrong-tenant write, but a refusal is read after the fact; the header line is read before
the number even resolves, so the product says where it stands rather than leaving a person to work
it out from an email string. `Scripts/Resolve-Tracker.ps1`'s `Write-P20TrackerHeader` is the
one place this is written.

#### A write to a public repository says so

On a GitHub Space, the verbs that write to the tracker -- `NewItem`, `EditItem`, `CloseItem`, `Route`
`NewPR`, `ReplyPR` and `AddPRReview` -- print one line before they write when the repository they write to is public:

```text
[!] This repository is public
```

A public repository is read by strangers, and GitHub keeps an edited issue's first wording. The line
comes after the verb's reads and before its write, so the dry run shows it too -- `-WhatIf`, and
`NewItem`'s `-ReadOnly`. It is the line only: nothing is asked, so a script or the web's bridge runs
exactly as before. A private repository (gh's `INTERNAL` too), or one `gh` did not answer about,
prints nothing. An Azure DevOps Space, or one
with no tracker, has no visibility and `gh` is not asked. The rule is `Scripts/Get-RepoVisibility.ps1`
-- one `gh api repos/<owner>/<name>` per verb -- and the words are `consts.json` `visibility`, the same
three the agent's `GET /api/visibility` serves: `public`, `private`, `unknown`.

---

## Command reference

**49 always on, 67 with every opt-in module switched on.** The 49 are `config.default.json`'s
`commands`, and are below -- the Studio's `NewDesign`, `StampDesign`, `MoveDesign`, `NewSpace`, `RetireSpace`, `RemoveSpace` and `HowWeWork` among them, because the Studio is
core ([Studio](modules/studio.md); D-S13); the eighteen the growth,
communication, organize and Team Agile modules contribute have their own table further down, each marked
with the flag that produces it.

As `{prefix}Command`. `tkMenu` lists them live; `tkMenu -All` shows everything;
`tkMenu -Markdown` emits these tables. Every command takes `-Help`, module verbs included.

### Cards and prompt files

| Command | Does |
| --- | --- |
| `NewPrompt <id>` | Create a prompt file from the board's tracker: an ADO work item, or on a GitHub board an issue (`gh issue view`; the repo comes from a repo-grained address or the board's one `projects[]` entry -- several repos refuse, because issue numbers are per-repo; a label naming a card type sets the type, else Task; assignment and a closed issue's reopen prompt mirror the ADO flow). The card is written to the Space's `backlog/` -- planned, not in play -- and with **`-Now`** to `current/`; on an Azure DevOps Space always to `current/`, which has no Backlog lane. On a GitHub board `<id>` may be `<repo>#<n>` or `<owner>/<repo>#<n>` (typed unquoted: a `#` inside a word is not a comment), which fetches the issue from that repository, one the Space reads. If card `<id>` is already in `current/` or `backlog/` it is **returned, not overwritten** -- found by id, in either card kind (`.prompt.md` or `.md`; a `.txt` file, a file with no extension, a backup copy, a `.notes.md` note or a dot file does not count), before any tracker call; on a board reading several repositories a bare number that more than one card carries is refused instead, naming each, and `<repo>#<n>` returns only that repository's card. On an Azure DevOps board it also reads the work item's comments, which needs an `az` token: with none (`az login` has not been run, or `az` printed nothing) it is a stated refusal (exit 2, naming `az login`) before any card is written or the work item assigned or moved |
| `NewPrompt -Title "..." [-Type <t>] [-Id <n>]` | The same file with **no ADO call** -- the Tier-2 way to start a card ([Tiers](#creating-a-card-with-no-ado)) |
| `NewPrompt -Title "..." -Description <text>` | Offline only: fills `## Context` (a Task) or `## Summary` (everything else) with that text in place of `(TBD)` -- the same slot an ADO-linked card fills from the work item's own description. Multi-line is kept. Omitted, the card reads `(TBD)` there exactly as it always has |
| `NewPrompt ... -Cover <image>` / `-Before <image>` | Make the card **with its picture**, attached by the same code `Cover` runs -- for a GUI issue the snap is the report. The picture is checked first, so a refused one writes no card; on a card that is already in `current/` (returned, not overwritten) nothing is attached and the line says to use `Cover` ([A card's picture](#a-cards-picture-cover)) |
| `NewPrompt ... -Design <name\|id>` | Make the card **bound to the design it is worked against**: one header line under `> Template:` (after `> Previous round:` when there is one), `> Design: [<title>](<link>) <id>` -- the design's own title (a square bracket in it written round) and its whole id, the link relative to the card for a hub design and its page on GitHub (`/blob/HEAD/<path>`) for a repo design; a design with a spec links the spec. Resolved before anything is written or fetched, against the hub's `design/`, `spec/` and their archives, and the repository you stand in when its `origin` is one of the active Space's GitHub repos and it has `design/` -- one id in both is one design, and the repo's copy is named. What you type is read by the lifecycle's one rule (`Select-P20Design`, which `MoveDesign` asks too): a file name, its stem, or an id prefix of four or more. Nothing, or more than one, is a stated refusal (exit 2) and no card is written. A design file it cannot read is named in one line, `Note: <path> could not be read (<reason>); it was skipped.`, and the rest are matched; when nothing else answers the name and that file does, it refuses (exit 2), `<path> could not be read (<reason>). No card was written.` On a card already in `current/` (returned, not overwritten) no line is written either. The corpus's hand-written `> Spec:` lines are read as written and never rewritten ([the card](hub/cards.md#2-the-sections----by-type-from-the-template)) |
| `NewPrompt -Title "..." -From <record>` | Make the card **from an agenda line**: one more footer line, `**From:** <record>`, directly above `**Created:**` -- the meeting record it came from, by its file name as `MeetingAgenda` writes it (`YYYY-MM-DD` for the 1:1, `<series>-YYYY-MM-DD` for a series; `.md` accepted and dropped). Resolved before anything is written or fetched, in the meeting folder's `current/` and `archive/` (the folder is the hub's `folders.manager`); a record that is not there, or a name that is not a record's, is a stated refusal (exit 2) naming the stem and the folders, and no card is written; its hint names `MeetingAgenda` while the communication module is on, and the meeting folder while it is off, when that verb is not registered. It rides the `<id>` form too -- the footer is the same for every card -- and on a card already in `current/` or `backlog/` (returned, not overwritten) no line is written. The agent serves it as `from_record` ([the footer](hub/cards.md#3-the-footer----one-fact-per-line); [communication](modules/communication.md#an-agenda-line-becomes-a-card)) |
| `NewItem <title>` | Create a work item (UserStory/Task/Bug/Feature) -- on a GitHub space, an issue: Bug/Feature fold to labels, `-Tags` become labels, `-Sprint` is the milestone, AC/repro join the body; `-Parent <n>` makes the new issue a sub-issue of `#n` -- GitHub's sub-issues route (`POST repos/<repo>/issues/<n>/sub_issues`, by the new issue's id) after the create, or, where GitHub refuses that route, a `- [ ] #<new>` line appended to `#n`'s body, the output saying which; the parent is read first, so a wrong number is refused (exit 2) with nothing created, and `-WhatIf` prints both calls and makes neither; `-Priority`/`-Points` are refused by name. `-FromDesign <note>` promotes a hub design note (the Studio's): the issue is the note's title and body, labelled `design` where the repository has that label, and its URL is written back as the note's `> GitHub:` line, under the title the title rule finds (as the `> Docs:` line goes) -- only where the repository is private is the body the whole note; to a public repository, or one whose visibility gh cannot answer, the body is the note's lead paragraph (the plain text under `## What is it` up to the first line that opens another block, comments taken out; else its frontmatter description) and a line `Design: <short id>` (the first eight characters of its `id:`), and nothing else -- a note with no `id:` is refused there (exit 2) until `StampDesign -Hub` stamps it; `-WhatIf` prints the body in full; a note it cannot read is a stated refusal (exit 2), `design/<note> could not be read (<reason>), so it cannot be promoted.` ([Studio](modules/studio.md#the-verbs)) |
| `NewItem -FromCard <id>` | **Publish a card** made with no tracker, once its Space is on GitHub: one issue on the Space's repo, titled by the card's name (its heading after `<Type> <id>:`), its body the card's `## Summary` (template comments dropped; a `(TBD)` one leaves nothing) ending with the line `Toolkit card: <id>`; a Bug or Feature card folds to its label. The issue's URL is then written into the card's `**ADO Link:**` line through `Set-P20CardLine` -- nothing else in the card moves, and it keeps its line endings -- so the card reads `linked` and wears its **gh** badge from then on, and keeps its own id. Found in `current/`, then `archive/`, by the one id rule. Refused, exit 2 in one sentence, before anything is asked of GitHub: a card already linked, an id that is not a card, `-Title`/`-Description` beside it, a Space with no tracker, an Azure DevOps Space (publishing to Azure DevOps is not built). `-WhatIf` (the same dry run as `-ReadOnly`) prints the whole issue and writes nothing ([the card](hub/cards.md#3-the-footer----one-fact-per-line)) |
| `MyWork` | List work items assigned to you -- from the board's own tracker: WIQL through `az` on an ADO board, your assigned issues through `gh search issues` on a GitHub one (`-State open\|closed\|all` there, default open) |
| `MyPRs` | List your active pull requests across the org -- on a GitHub board, PRs you authored and PRs awaiting your review (`gh search prs`), owner-wide |
| `Dashboard` | Morning view -- PRs across projects, assigned items with staleness, recent pipeline runs. On a GitHub board the pipeline rows are Actions runs per repo (`gh run list`). A project's runs answer is read only when it is a JSON list: nothing, text that is not JSON, or an object is named as not answering and the next project is read, and an empty list is a project with no runs. Below Tier 1 it is the local view instead, and asks no tracker: the cards in `current/`, the hub's git state, and the last 24 hours' errors from the toolkit's log |
| `Status [-Board]` | With `limits.inPlay` set, opens on `in play: 4` (`in play: 7 of 5` past the number); then the active prompts with progress and last-modified (the day of the newest commit naming the card, from one `git log` for `current/`; the file's time for a card never committed or a hub that is not a repository), then the backlog folded to a count and its names (`Backlog (N), planned -- not in play:`). `-Board` is an opt-in, read-only join against the board: each linked card's work item state, `(differs)` on a `current/` card whose item is closed ([the two can disagree](#3-the-two-can-disagree-and-nothing-notices)); refused with ADO off, no `az` or no sign-in |
| `Archive <name>` | Move a prompt to `archive/` -- from `current/`, or from `backlog/` for a planned card retired without being in play -- and commit if the store is a git repo (`storeSync`). The commit stages the two folders the move touched (the one it left and `archive/`), plus the card's own old path in the other lane when git still tracks it there and the file is gone (a backlog card `Land` put in play just before), and nothing else in the hub, so a card created and archived before it was ever committed commits cleanly, and a tracked one is a rename. If git refuses the commit (a hook, say), the file has still moved: `Archive` states git's own sentence, exits 2 and says to commit it yourself or run `Sync`. A card that comes back for a second round first commits a rename of the earlier archived copy to `-r1`; if git refuses that commit, `Archive` stops before moving the card, names the rename, states git's own sentence and exits 2. A card that is already there answers `[=] Already archived: <path>` and exit 0: Archive touches no tracker, so twice is harmless. `CloseItem` and `NewPR` act on Azure DevOps and are not idempotent in this way |
| `Move <id\|file> -To Backlog\|Active\|InProgress\|CodeReview\|Done` | Move a card to a lane **by hand**, for a card with nothing checked in or no pull request: In Progress writes `**Started:**`, Code Review writes `**Review:**`, Done is `Archive` exactly. Active and Backlog move the FILE: `-To Active` pulls a planned card from `backlog/` into `current/`, `-To Backlog` parks an Active card -- refused, exit 2, when anything is threaded. A planned card moved to In Progress or Code Review is pulled into `current/` first. Found in `current/` or `backlog/`. A card travels one way; moving back is refused ([State](#state-three-machines-not-one)) |
| `Daily [-LastWeek] [-Since <yyyy-MM-dd> -Until <yyyy-MM-dd>] [-Compact]` | Print a week's timesheet from the active Space's cards -- the text the web UI's Daily page copies, built by the same script, on the output stream (`Daily \| Set-Clipboard`). This week by default; `-LastWeek` the week before; `-Since`/`-Until` any window, which wins over `-LastWeek`; `-Compact` the page's Short lines. Cards left off -- marked not billable, or with no date -- are counted after it, on the host. Half a window, a value that is not a `yyyy-MM-dd` day, or a window that ends before it starts is a stated refusal (exit 2). Read-only: nothing is written and the clipboard is not touched ([below](#the-third-line-billable)) |
| `Billable <id\|file> [-No]` | `-No` keeps a card **off Daily** and off Team Agile's standup; without it the card is billable again. A card is billable unless it says otherwise ([below](#the-third-line-billable)) |
| `Plan <id\|file> [-Milestone <title>] [-Sprint <title>] [-Rank top\|up\|down\|<n>]` / `Plan <id\|file> -Remove [-Only Milestone\|Sprint]` | Plan a card into a release, a sprint, or both -- the write side of the card's two planning lines, the release line and `**Sprint:**`, each its own line ([the card](hub/cards.md#milestone-and-sprint-two-lines)). A card that gets a release line for the first time gets `**Release:**`; an older card's `**Milestone:**` line is its release line too, read forever and rewritten in place, never joined by a second line. The `-Milestone` switch keeps its name from before the toolkit called its own plan a release; a GitHub milestone is the tracker's, set with `Route -Milestone`. `-Milestone` and `-Sprint` write the title **whole, never truncated**, through `Set-P20CardLine`, and each leaves the other line reading as it was. A card with no release line -- every card written before the two were separate -- reads its release from its `**Sprint:**` line, as it always did (an Azure DevOps card excepted: there that line is the iteration path), so `-Sprint` on such a card first writes a `**Release:**` line carrying that release (or `(none)`). `-Remove` deletes both lines (a card's `**Release:**` and `**Milestone:**` lines both), as it always deleted the one; `-Remove -Only Milestone` or `-Only Sprint` takes the card out of one and keeps the other. A call that changes neither reading writes nothing. Never touches the tracker: the different, tracker-bound `-Sprint` on `NewItem`/`EditItem` sets a GitHub milestone (or an Azure DevOps iteration) on the work item itself, through `gh`/`az`. Found in `current/` or `backlog/`, and **never** pulls a planned card into play first -- being planned before being pulled into play is the point. Sprints and releases stay opt-in at every grain: no verb here ever requires one. **A release is also an order**, one file per release, `<Space>/releases/<slug>.md` ([releases](hub/milestones.md)) -- an older hub's `<Space>/milestones/<slug>.md` is read and edited where it is, never moved -- and `Plan` is its one writer: `-Milestone` appends the card's id at the bottom of that release's order (creating the file in `releases/`, UTF-8 with no BOM and LF, if there is none) and takes it out of the order of the release it left; `-Remove` and `-Remove -Only Milestone` take it out; `-Rank top`, `up`, `down` or a position from 1 moves it within its release's order -- one line removed and one inserted, no card touched -- counting only the cards the order ranks, and a card the order does not list yet joins it at the bottom first. Before anything is written, `-Milestone` refuses (exit 2) a title with no letter or digit to name its order file with, and a title that slugs to a file already holding another release's order (`releases/<slug>.md is the order of 'X', not 'Y'.`, or the `milestones/` file that holds it), and one that slugs to a file with no `#` heading (`releases/<slug>.md has no '# ' heading, so it is not read as the order of 'Y'.`); every mode that would touch such a file refuses the same way before anything is written -- `-Rank`, `-Remove`, `-Remove -Only Milestone`, and moving a card out of that release -- and leaves the file and the card untouched. `-Rank` refuses (exit 2) on a card with no release (`<id> carries no release, so it is in no order to rank.`), naming `Plan <id> -Milestone`, and on an Azure DevOps Space, naming `MyWork`: there the board keeps the order and no order file is written by any switch. With nothing to do it refuses with `no release or sprint given.` |
| `Tag <id\|file> <tag>[,<tag>] [-Remove]` | Write the card's `Tags:` line, under `## Work Item Info`, through `Set-P20CardLine` ([the card](hub/cards.md#the-tags-line)): tags added after the ones already there, joined by a comma and a space, one it already carries (in any case) not added twice; `-Remove` takes them off, the last one leaving the template's `Tags: (None)`. A card with no line gets one under `Priority:`. A call that changes no tag writes nothing and says so. Several arguments or one with commas. Never touches the tracker. Found in `current/` or `backlog/` |
| `Backlog [-Milestone <title>] [-Tag <tag>] [-Type <type>] [-AsJson]` | The Space's waiting cards as one ranked table ([releases](hub/milestones.md#the-backlog-the-order-as-a-table)): every card in `backlog/` -- rank, state, id, type, release, tags, age and title, the column headed `Release` -- release by release, releases with an order file first by the day the file was made, then the rest by title; inside each, its order; then the cards with no release, oldest first. A release's cards in play sit in their place, marked `in play` in the State column, so the ranks read 1, 2, 3 -- the place in the release's order, the count `Plan <id> -Rank` uses. The count line says the waiting and the in-play cards apart, and a filter after them (`Backlog -- 2 cards waiting, 1 in play -- release 'm2'`). A card whose release line names a release already tagged in the Space's clone on this machine (its local tags, never fetched) is carried, as `Releases` carries it: the Release column reads `v1.2.0 (Carried from v1.1.0)`, the release in progress, the card unranked and first among that release's unranked cards, its file untouched; with no clone, no tag or no release in progress nothing is carried ([a card carried](hub/milestones.md#a-card-carried-from-a-tagged-release)). A release whose commits could not be read (its range read failed, or the clone could not be asked about some cards' hashes) is read by its tag name alone and said, plainly, in a note under the table -- the words `GET /api/backlog` sends as `releases_reason`. `-Milestone` (the release, the switch keeping its name; it matches the release a row sits in, so a carried card answers to the release in progress), `-Tag` and `-Type` go together and match ignoring case (`-Type` ignoring spaces, so `UserStory` is `User Story`); a filtered row keeps its rank. An empty `backlog/`, or a filter nothing matches, says so in words. Read-only, a folder read: it works offline and with no tracker. `-AsJson` prints what `GET /api/backlog` serves -- the rows joined to the Space's open GitHub issues (each card's issue number, severity, opened day, state and release, the release a GitHub milestone wraps it into marked `from_milestone`, and `carried_from` and `carried_line` on a carried card) and the open issues no card holds, then `releases_reason`, that note's sentence (`""` when every read answered; the route's `releases`, the group line's words, is the page's alone) -- and that one asks the tracker, one `gh issue list`; where it cannot, `tracker` says why and the rows still come ([the tracker half](hub/milestones.md#the-tracker-half-each-cards-issue-and-the-issues-with-no-card)). On an Azure DevOps Space it refuses (exit 2), naming `MyWork` |
| `Cover <id\|file> <image> [-Before] [-Remove] [-WhatIf]` / `Cover -Samples [-WhatIf]` | Give a card a picture: copied into the Space's `assets/<card key>/`, named by a `**Cover:**` line (or `**Before:**`). Found in `current/` or `archive/`; attaching again replaces the card's own picture; a card that came back takes `cover-r2`; `-Remove` deletes the picture and the line; with `storeSync: git` the two are one commit, and a commit git refuses is a stated refusal (exit 2) that says the picture and the line are already written; `-Samples` dresses the sample cards of an older Demo that have no cover ([below](#a-cards-picture-cover)) |
| `CloseItem <id> -Comment "..."` (formerly `CloseWorkItem`; `NewItem` was `NewAdoItem`, `EditItem` was `EditWorkItem` -- the old names still answer, with a one-time hint) | Close or resolve the tracker's card (`-Reason`, `-WhatIf`). On a GitHub board: `gh issue close`, where GitHub knows exactly two reasons -- the default and `Completed`/`Fixed` close as **completed**, the not-doing-it shorthands (`WontFix`, `Obsolete`, `Duplicate`, ...) close as **not planned**, and a word mapping to neither is refused with both named. The comment stays markdown there; GitHub renders it |
| `EditItem <id>` | Change what a work item says or wears -- title, description, sprint, assignee, tags (`-AddTag`/`-RemoveTag`, merged read-modify-write on ADO). On a GitHub space the words translate: tags are labels (a triage priority is written as the configured name, `-AddTag sev2` adding `p2`, and the label is created from the triage row if the repo lacks it; `-RemoveTag p2` removes whichever spellings of that priority the issue carries, and asks `gh` for nothing when it carries none), `-Sprint` is the milestone, `-Description` is the body. `-Pin` / `-Unpin` are GitHub's own pin (`gh issue pin` / `gh issue unpin`), so a pinned issue sorts first on the Issues tab on every machine; GitHub pins three per repository and a fourth is refused as "GitHub pins three issues per repository; unpin one first"; on an Azure DevOps Space both are a stated refusal (exit 2) -- a work item has no pin. `-WhatIf` prints the exact edit, the pin included |
| `Connect <slug>` | Connect a Space to its tracker in four steps, each named as whose it is (settings by workflow W2, D-W12 to D-W17): `-Address <url>` is yours and we write it through `Config` (an address implies active; a Space shipped with an address and still `local`, the GitHub demo, reports step 1 not done until the same `-Address` connects it); signing in (`az login` / `gh auth login`) is yours, said and checked, never run; `-Discover` lists what the address holds and `-Projects` (Azure DevOps: the organisation's projects) or `-Repo` (GitHub: the one repo the Space IS) writes what you pick; `-Sprint true` is the last step, and only sets the Space's `sprintAwareness` switch (it shows the Sprint Velocity card from the hub's recorded sprint files and reads nothing from the tracker). With no step it reports where the Space stands; `-AsJson` is the web wizard's form (`/connect/<slug>`); `-As <slug>` graduates a shipped demo Space (the Azure demo, `test`) into your own Space (its folder moved, made active); `-WhatIf` says the `Config` lines it would run. |

#### The bytes a card is written with

A card is a file in **your** store, so the tool owes it byte stability across the hosts that write
it. One contract, in one writer -- `Write-CardText`, in
[`Scripts/Write-CardText.ps1`](../Scripts/Write-CardText.ps1), dot-sourced by everything that puts a
file in the hub:

- **UTF-8, never a BOM.** Through `[System.IO.File]::WriteAllText` with a BOM-less `UTF8Encoding`,
  the same pattern `Prompt20Toolkit/Update-ToolkitManifest.ps1` uses, and for the same reason:
  `Set-Content -Encoding UTF8` means two different things -- Windows PowerShell 5.1 emits a BOM and
  PowerShell 7 does not, so the same verb on the same card produced different bytes depending on
  which shell ran it.
- **A file the tool CREATES is LF** -- `Write-CardText -New`, which normalises CRLF to LF once, in
  the writer. The switch is the contract: a create says so at the call site, and nothing else in the
  package normalises. The package's own `.gitattributes` checks every text file out LF
  (`* text=auto eol=lf`), templates and the `.ps1` files whose here-strings build card bodies
  included, so on a current clone the content already arrives LF. The writer still normalises,
  because a clone that predates that line keeps its CRLF files until they are checked out again, and
  a writer that "wrote the string it was given" would then produce CRLF on one machine and LF on
  another for the same verb into the same hub.
- **A file the tool EDITS keeps the line ending it already has** -- the same writer with no `-New`,
  which reads the bytes on disk and writes the new content in the terminator the file already uses
  (a file with any CRLF in it is CRLF; a mixed file comes out consistent). The writer decides, not
  the caller, so no caller can forget the rule and leave a CRLF card with one bare-LF line, or a
  `> Template:` line the link repair cannot match.
  A card you edited in Notepad stays CRLF.
- **Every reader tolerates both.** The PowerShell parsers, `agent/core/parsers.py` and
  `agent/ado/reporting.py`'s stamp parse are multiline regexes, asserted CRLF-against-LF on both
  sides (`tkTestToolkit -Archive`, `Tests/test_parsers.py`).
- **A card is READ as UTF-8 too** -- `Read-CardText`, beside the writer, reads a hub file as UTF-8
  (a BOM, where a file has one, still wins and is not part of the text), and `-Lines` splits on LF
  or CRLF and nothing else. `Get-Content` with no `-Encoding` reads a file with no BOM in the ANSI
  code page under Windows PowerShell 5.1 and as UTF-8 under 7, so a verb that read a card that way
  and wrote it back -- `NewPR`, a `MeetingAgenda` stage change -- turned every accented letter and
  dash into two or three characters, for good, on 5.1 alone. Every `Get-Content` in shipped code
  names its `-Encoding` (`tkTestToolkit -Portability`, Clause 19).
- **A path is a name, never a pattern.** `-Path` reads `[` and `]` as a wildcard, so a hub, a package or
  a home folder named `Work [old]` matched nothing: `hub.json` read as absent and the Space went unknown,
  `Status` found no folder, `Archive` threw, and a creator that asked "is a card there?" first was told
  no. Every path a script computes is handed to a cmdlet as `-LiteralPath`; a real pattern enumerates a
  folder literally, `Get-ChildItem -LiteralPath <folder> -Filter <pattern>`. `Test-Portability`'s
  Clause 20 walks shipped PowerShell by AST, with PowerShell's own parameter binding, and fails naming
  the line; `tkTestToolkit -NewPrompt` types the verbs against a hub under such a folder.
- **A script is plain ASCII, or carries a BOM.** Windows PowerShell 5.1 reads a `.ps1` with no BOM in
  the ANSI code page too, so a raw symbol in one is a different script on 5.1: `Backlog`'s emoji class,
  written as raw characters, read on a Western code page as ranges in reverse order, and the pattern threw
  on every card. A character a script needs is written as an escape -- `\u2600` in a regex, `[char]0x2014`
  in a string. `Test-Portability`'s Clause 21 fails on any `.ps1`, `.psm1` or `.psd1` in the package,
  `Tests/` included, that holds a non-ASCII byte without a BOM, and on any shipped one that holds one at
  all but the four it names, which carry a BOM and print the characters.
- **A request body is SENT as UTF-8 bytes** -- `ConvertTo-P20Utf8Body` (`Scripts/ConvertTo-Utf8Body.ps1`)
  turns the JSON into its UTF-8 bytes, and every `-Body` a script hands `Invoke-RestMethod` (or
  `Invoke-P20AdoRest`, through which every Azure DevOps call goes -- "Sign-in refused" under
  [Errors](#errors)) is one: the
  Azure DevOps writes (`NewItem`, `NewPR`, `PublishPR`, `ReplyPR`, `CloseItem`, `AddPRReview`'s threads),
  the model call `AddPRReview` makes, and `SendTeams`' call to the agent. Windows PowerShell 5.1 (and
  pwsh before 7.4) does not send a string body as UTF-8 -- with no charset in the content type, and on
  5.1 not with `charset=utf-8` in the headers either -- so a
  title, a description or a comment with an accent reached the organisation altered, and the model call
  carried text that was not UTF-8. Every content type the tool sends says `charset=utf-8`
  (`Get-P20AdoHeaders` for Azure DevOps). `Test-Portability`'s Clause 18 refuses any other `-Body`, and
  `tkTestToolkit -CloseWorkItem` reads what a request puts on the wire off a listener on the loopback
  address, from a child of each host on the machine.
- **The agent has one writer too.** `agent/core/cards.py`'s `write_card_text` is the edit half of
  this contract in Python: it reads the card's terminator and writes with it, UTF-8, no BOM. No
  route in the ADO core edits a card today -- the PR comments `save` that did was retired,
  because `ReplyPR` through the bridge already fills the same slot -- so the writer waits for the
  next native edit, held to the rule by `Tests/test_card_writer.py`. It has no create, on purpose.

Why it is worth a rule: with `storeSync: git`, a BOM that depends on the host, or a mixed ending the
next editor normalises, turns an archive commit into a whole-file diff that carries noise besides
the stamp.

**It is not only cards.** Every file the tool writes into the hub goes through the one writer:
the `manager/` session writers (`New-Meeting.ps1` and both of `Get-MeetingAgenda.ps1`'s), so a
session's first bytes do not depend on which verb touched it last and a close is not a whole-file
diff -- which is why the writer is its own file rather than part of `Add-ClosedStamp.ps1`;
the review scaffold `NewWorkReview` writes (`reviews/<slugs>/<year>/<range>/review.md`), through
`Write-CardText -New`;
and `New-PromptFromWorkItem.ps1`, `New-GrowthItem.ps1` and `Write-PeerReviewLog.ps1`, with no
`WriteAllText` of their own. A session is **not** an exception: it is a file the tool creates, so it
is LF like everything else, whatever `templates/ManagerSession.template.md` checked out as.

### Ship it

| Command | Does |
| --- | --- |
| `NewPR [<card>]` | PR + move card to Code Review + comment + write PR URL back to the file. `-WhatIf` resolves everything and calls nothing. On a GitHub board: `gh pr create` (repo from the checkout's github remote, else the board's one repo; `-Draft` and `-AutoComplete` map to draft and auto-merge), the PR body references the issue PLAINLY -- never `Closes #n`, because closing is `CloseItem`'s job -- and the ledger entry is a markdown comment on the issue; GitHub has no Code Review state to move, and the card's lane comes from the `PR URL:` line as ever. A card in `backlog/` is found too, and is moved to `current/` before its `PR URL:` is written |
| `PublishPR [<card>]` | Stage 2 of the ship flow: flip the card's draft pull request on Azure DevOps to ready. Reads the card's `PR URL:` line (the card by id or filename, else the one for this branch from the code repository), refuses an address not on the active Space's tracker (`Test-P20UrlOnTracker`), takes the token `NewPR` takes, confirms the pull request is an active draft, sends `PATCH .../pullrequests/{id}?api-version=7.1` with `{"isDraft":false}`, and writes one line under `PR URL:` -- `PR published: <url>`, once, not a dated stamp and not state. `-WhatIf` prints the exact call and sends nothing. Refused, exit 2 and nothing written: no `PR URL:` line, a pull request already ready or not active, and a GitHub pull request, whose hint is `gh pr ready <url>` |
| `GetPRComments [<id>]` | Fetch PR review comments and append to the prompt file -- every comment of every thread, a reviewer's follow-ups included, each with an empty `Decision:`, `Reply:` and `Posted:` slot; append-only and idempotent. On Azure DevOps, with no `-Project`, it reads the pull request where Azure DevOps says it lives, and a branch is looked for only in projects that hold a repository -- never a boards-only one (`hasRepo: false`), and with `-Repository` only in those whose repository has that name; a pull request Azure DevOps does not have is refused with a hint naming `-Project` and `-Repository` -- below, "Which project `GetPRComments` reads". On a GitHub board it answers through `gh` (below, "On a GitHub board") |
| `ReplyPR <pr> <thread> [-Comment <n>] [-Reply "..."]` | Post a reply to a PR thread (`-Status` to set its state) and fill that thread's `Reply:` slot and its `Posted:` line (today, yyyy-MM-dd) in the card -- `GetPRComments` writes the `Posted:` line empty, and `ReplyPR` inserts it on an older card that has none. With `-Reply` left off it posts the reply already drafted in the slot, and `-Reply` wins over a draft. A thread that appears in more than one round has one block per round, each numbered on the card (`### Comment N (Thread T)`): `-Comment <n>` names the block, and the reply, the status and the `Posted:` line go there; without it the first unposted block of the thread is filled. `-Comment` needs the card, and is refused, exit 2, nothing sent, for a number under 1, a number the card does not have, one whose block belongs to another thread, a block with no `Reply:` line to record into, no card found to check it against, or a block already posted (`Comment <n> (thread <t>) was already posted on <date>.`). Without `-Comment` the unposted block is the one whose drafted `Reply:` matches the reply, else the first with an empty `Reply:`, else the first unposted. The PR Comments page always passes it. A thread whose `Posted:` line has a value is refused, exit 2, `Thread <id> was already posted on <date>.`, nothing sent. The card is the one in `current/` whose `PR URL:` names the PR, else the branch's. On a GitHub board it answers through `gh`: `fixed` / `closed` resolve, `active` reopens, `byDesign` / `pending` / `wontFix` are refused (above, "Answering on a GitHub board") |
| `ThreadHash [<id\|file>] [-Hash <h>]` | Thread **this repo's** branch commits into the Git section and PR replies. Run it from the code repo. A card in `backlog/` is found too, and its first thread moves it to `current/` before writing |
| `Land <id\|file> [-Pr <n>] [-Comment <text>] [-WhatIf]` | The end of a card, after its pull request merges. It asks the tracker first -- `gh pr view <n> --repo <owner/repo> --json state,mergeCommit,mergedAt,baseRefName` for a GitHub `PR URL:`, `az repos pr show --id <n> --org <org>` for an Azure DevOps one, the active Space's tracker for `-Pr` on a card with no `PR URL:` line. The line only names the pull request: one not on the active Space's tracker (`Test-P20UrlOnTracker`: a GitHub Space's own repositories, an Azure DevOps Space's organisation) is a stated refusal and nothing is asked, a Space with no tracker may still land a GitHub pull request by its line, and the card is named by its id or filename in the active Space, never by a path (a path could name another Space's card, and close this Space's issue of the same number) -- and a pull request that is open, closed without merging or abandoned is a stated refusal (exit 2) naming its state, with nothing written. Merged, three steps in order: (1) the bullet `- <short merge hash> #<n> squash-merged to <base> <yyyy-MM-dd>` under `Commits:`, by the rule `ThreadHash` writes by ([the card](hub/cards.md), "The landed bullet"); (2) the issue or work item behind the card -- its `**ADO Link:**` number when the link is on the active Space's tracker (on GitHub, one of the Space's own repositories), else its id when that is a number -- closed through `CloseItem` as it is, with a comment naming the commit and the pull request, then `-Comment`; (3) `Archive`, as it is. A card with no issue behind it (a `-Title` card) and a Space with no tracker skip step 2 and say so. **A re-run is safe**: each step already done is skipped -- the hash anywhere in the card, the issue already closed (asked first, so no second comment is posted), the card already in `archive/`, where `Land` finds it and writes into it without ever making a round. A run after a full `Land` changes nothing and says so. A refusal from `CloseItem` stops before the archive, with the merge recorded; run `Land` again. A run that lands ends with one line saying what became of step 2, for a caller that is not a person: `[RESULT] close=closed` when it closed the issue, else `[RESULT] close=skipped reason=<sentence>`, the sentence its `[2/3] Skipped:` line printed (`consts.json` `regex.landClose`; the web's result line reads it). The already-closed sentence is the tracker's item and its state in one shape on both trackers: `issue #146 is already closed` on GitHub, `work item #141 is already closed` on Azure DevOps, where a work item in another done state is named by it, lowercased (`... is already done`, `resolved`, `removed`). `-WhatIf` prints the three writes and makes none. The web offers it on every Code Review card, on either tracker; the merged check is this verb's, so an unmerged pull request comes back as its refusal, in the confirm ([Azure DevOps and the board](modules/ado.md)) |
| `AddPRReview <pr>` | Post an AI code review to a PR as inline comments (`-DryRun` to preview). On a GitHub board: one review, the diff read from GitHub ("AI review (optional)") |
| `Sync` | Pull with rebase, then push, on the prompt store -- when `storeSync` is `git` (the hub's `hub.json`, or `config.local.json` per machine). The hub must be the **root** of its own repository: a hub sitting inside some other repository is refused before anything is committed, because `git add -A` from a subfolder stages that whole repository. A hub in the middle of a rebase, a merge, a cherry-pick or a revert is refused the same way, before anything is staged, because staging would mark the conflict resolved, markers and all; finish or abort it, then sync. While a test run is in progress (the run marker, `P20_TEST_RUN`) a hub inside a Toolkit checkout (a git root with the module manifest at it), the running package's own git root, or a folder git has no work tree for is refused before any git command, exit 2, so a suite cannot commit and push a developer's checkout; outside a test run nothing differs. An auto-commit that git refuses (a hook, an unset identity, a lock) is a stated refusal with git's own line, exit 2, and the hub is left as it was. Sync does not stage or commit an untracked `*.p20tmp` temp file, the leftover of a settings save or a `Staff` save killed before its rename (one can sit beside `hub.json` or `org.json` in the hub), and it leaves the file on disk; a temp file git already tracks is committed as any tracked file is, so deleting or editing it never blocks the pull. Sync relies on git's default pathspec handling (it does not set `GIT_LITERAL_PATHSPECS` or `GIT_GLOB_PATHSPECS`, and a shell that does changes what it leaves out). The pull does not infer folder renames (`git -c merge.directoryRenames=false pull --rebase`): with that inference on, a machine's `Archive` that empties `current/` reads to git as `current/` renamed to `archive/`, and a card another machine created in `current/` meanwhile conflicts as if it should have followed. A single card's move is still followed, so an edit made on one machine to a card another machine archived lands on the card in `archive/`. Two machines editing the same card is a real conflict, and the rebase is still aborted with nothing synced. After the pull, a `hub.json` still spelled `orgs` is rewritten to `spaces` and committed. If the settings writer cannot replace that file (on Windows, while another program holds it open), `Sync` does not stop: the file is left exactly as it was, the card link repair and the push still run, and then `Sync` says `The hub is synced, but <path> was not updated; the next Sync tries again.` with the writer's own sentence and hint, last, and exits 2. The next `Sync` tries the file again. Only that writer refusal is handled this way; any other failure there stops `Sync` as before, and if the refusal leaves `hub.json` missing, `Sync` stops before committing or pushing, so your other machines still have it, and the hint says to restore it with `git checkout -- hub.json`. The push is plain `git push`. The System page's **Sync the hub** runs this verb through the bridge and shows what it printed ([`CONFIGURATION.md`, "Syncing the hub from the web app"](CONFIGURATION.md#syncing-the-hub-from-the-web-app)) |

**Where `NewPR` gets its facts.** From the code repository, on the work branch, everything is inferred:
the branch finds the card, and the card gives the work item, title and described changes. Named from
anywhere else -- `tkNewPR 119`, or *Create PR* in the browser, whose verbs run in the Toolkit's own
folder -- on a GitHub board `NewPR` first looks for the **card's own checkout**: a clone of the
board's repository, at `<wsRoot>/<repo>` or a nav shortcut's path (`aliases.<Name>.path`), accepted
only when its `origin` is that repository -- the one lookup `MoveDesign` uses
(`Scripts/Resolve-SpaceCheckout.ps1`). Found, `NewPR` works from it as if run there: the repository
is its `origin`, the source branch is the card's `## Branch`, or -- when the card names none -- the
checkout's branch, but only if that branch leads back to this card; and a branch that is not on
GitHub is refused saying whether the checkout holds it unpushed (with the `git -C <checkout> push` to
run) or does not hold it at all. With no such checkout, an Azure DevOps board, or `-Project` or
`-Repository` passed, the **card** answers instead: its `ADO Link:` footer line (the one line, the same the work item id is read from; prose above it is never read) names the project -- the path segment before `_workitems`, percent-decoded, on either the `dev.azure.com/<org>/<project>/` or the older `<org>.visualstudio.com/<project>/` address, a collection segment allowed before it, the rule the web's Project filter uses -- and the first
line of its `## Branch` section is the source branch. The Toolkit's own checkout is never read as a
card's code repository, even when it is a clone of the board's repository. A project or repository it cannot tell is a stated refusal naming `-Project` and
`-Repository`; it never defaults to the first configured project, which for a write is a guess that
opens a pull request somewhere unrelated. `GetPRComments` with no id and no branch refuses in the
Toolkit's folder for the same reason.

**Which project `GetPRComments` reads, on Azure DevOps.** A Space's project with `hasRepo: false` is
boards-only: it has work items and no repository, so it holds no pull request, and `GetPRComments`
never asks it for one. With a pull request number and no `-Project`, the verb asks Azure DevOps where
that pull request lives and reads it there; `-Repository` without `-Project` is overridden by that
answer. With a branch and no `-Project`, it searches each project that holds a repository, in the
Space's order, and "No PR found" names only those; with `-Repository` as well, it searches only the
projects whose repository has that name. Its default project is the first of them -- My
Work's rule, `Get-P20RepoProjects` in `Scripts/Resolve-Tracker.ps1`, one copy. `-Project` and
`-Repository` name the place outright; the web's "Fetch PR comments" on a My Pull Requests row sends
both, from the row. A `-Project` without `-Repository` takes that project's repository from the Space,
and only from that project: it never borrows another project's. When the verb cannot tell, it refuses,
exit 2: `Could not tell which project and repository to read the pull request from: <why>.`, with the
hint `Name them: {prefix}GetPRComments <PullRequestId> -Project <project> -Repository <repository>.`
The why is one of:

- `<Space> has no project with a repository, so there is nowhere to look for a branch's pull request`
  -- a branch, and no project that holds a repository;
- `<Space> names no repository for the project '<project>'` -- a `-Project` without `-Repository` that
  the Space does not list, or whose entry is `hasRepo: false`, even when that entry carries a `repo`;
- `<Space> has no project whose repository is '<repository>'` -- a branch and a `-Repository` that no
  project holding a repository has, refused before any call;
- `Azure DevOps did not name the repository of PR #<id>` -- the lookup answered without one.

A pull request Azure DevOps does not have -- a 404 from the lookup or from the threads read -- refuses,
exit 2: `PR #<id> not found in <org>.` (the lookup) or `PR #<id> not found in <project>/<repository>.`
(the threads), with the hint `Check the PR number, or name where it lives: {prefix}GetPRComments <id>
-Project <project> -Repository <repository>.` Nothing is written to the card.

A Space with an empty `projects` list refuses before any of these, a pull request number included, with
`No projects configured for the active Space.`, unless `-Project` is given.
Before it creates anything, `NewPR` asks Azure DevOps whether the source branch exists there. From the
browser there is no checkout to push from, so a branch that was never pushed is refused with the
`git push` to run, instead of Azure DevOps' bare `400 (Bad Request)`. Any other rejection shows the
sentence Azure DevOps sent back, not just the status code.

**The Toolkit and the hub must each be the root of their own repository, or not be in one at all.**
`git rev-parse --is-inside-work-tree` searches UPWARD, so a plain folder anywhere under another
repository answers "yes" and every git command afterwards would run against that other repository:
`Update` would fast-forward a monorepo and `Sync` would commit and push a dotfiles repo, reporting
success. So both compare `rev-parse --show-toplevel` with the folder itself (`Scripts/Test-GitRoot.ps1`) and refuse with a hint naming the repository they found instead.
`BackfillStamps` asks a different question on purpose: it READS history, a hub that is a tracked
subfolder of its own repository is legitimate, and what it refuses is a repository that tracks none
of the hub's files.

### Environment

| Command | Does |
| --- | --- |
| `Menu` | Discover commands (`-All`, `-Markdown`, `-Help`). **It shows what this machine can use:** with Azure DevOps not in use -- `features.ado`, else the status of the org you are in -- the ADO verbs' rows are not listed, what is left of "Pull Requests" and "Work Items" is listed with the rest under **Cards**, and `NewPrompt` describes making a card. In an `active` org nothing changes. `-All` names Azure DevOps in its opt-in inventory either way, with the line that changes it. The verbs stay registered: typed by name they still answer, with their tier sentence ([Azure DevOps](modules/ado.md), "Tiers: what happens when ADO does not answer") |
| `Env` | `Version:` (the product's, `consts.json`'s `version`), machine, OS, tier, hub (`[--] Hub  not configured -- run {prefix}Start` as a note until someone SAID where it is -- `PROMPTS_ROOT` or `promptsRoot`, the test `Start` uses -- rather than a green tick on the folder above the package), active org, az identity, and which commands the tier allows. On a GitHub Space, `Visibility:` under the org -- `public`, `private`, or `unknown` when the tracker did not answer. It reports and refuses nothing, so it always exits 0, in a git repository or out of one -- and so does the `-Startup` line an import prints Its `az login` row, where `az` is installed and not signed in, names the same command (`az login --allow-no-subscriptions`, from `consts.json` `signIn.azCommand`). The tracker row of an `archive` or a `local` Space (`ADO Add-on  not configured (expected)`, `not contacted -- archived`) is a note (`[--]`), not a pass: a check that cannot run is information, as `/env` marks it (#689). On an active Azure DevOps Space whose probe `az` answers with a refusal (`TF400813`, `AADSTS<digits>`, a 401 said as a status -- never a 401 that is only a number in the words -- or the sign-in page; `consts.json` `signIn`, the rule `/env` reads too), the row names it and the next step instead of `unreachable`: `ADO Add-on  refused the sign-in (<org>, <code>) -- sign in again (az login --allow-no-subscriptions), check spaces.<slug>.tenant, or az devops login with a personal access token -- docs/modules/ado.md, "Signing in with a personal Microsoft account"`, and the tier line ends `Azure DevOps refused the sign-in (<code>)`. |
| `Setup` | Check what the tool NEEDS and **state the tier** this machine runs at. What is optional is a note (`[--]`), never a warning or a failure: `az` is looked for only when Azure DevOps is in use, and a machine working from its cards is told nothing is missing. Where `az` is installed and not signed in, the check says to run `az login --allow-no-subscriptions` -- the one command, from `consts.json` `signIn.azCommand`, which `Env` and `Connect` say too: said and checked, never run |
| `SwitchSpace <slug>` | Change the active Space (`SwitchSpace Status` to check: it names each GitHub Space's repository visibility -- `(public)`, `(private)`, `(unknown)` for one not `active` or not answered); a slug that names no Space is refused, exit 2, with the slugs it knows. A Space's display name works too, matched exactly and ignoring case, never as a wildcard, and only when one Space has it: a name two Spaces share is refused, naming both slugs. The switch is written through `Config`. `SwitchOrg` still answers, with a one-time hint |
| `Config` | Read and write this machine's configuration -- the one writer for `config.local.json` and the hub's `hub.json` (`-List`, `-Set <key>=<value>`, `-Unset <key>`, `-Schema`, `-AsJson`, `-Local`, `-Hub`). `-Unset spaces.<slug> -Hub` un-declares a whole Space -- its entry leaves `hub.json`; refused for the Space you are in and for one `config.default.json` ships -- and `-Unset spaces.<slug>` drops this machine's patch for it; neither touches the Space's folder (the two lines `RemoveSpace` runs). A successful write of a `features.*` key ends with one note -- open shells keep their menu until they re-import; the agent and the web UI see it on the next request. A value is checked against the setting's type before a file is touched; a whole number with a short list of values -- a Space's `features.teamSize`, 3, 6 or 9 -- takes only those, and any other is a stated refusal whose hint names them. [Configuration](CONFIGURATION.md) |
| `InstallAutoload` | Install the module shim so commands autoload everywhere. `-Remove` takes it back out of every Modules folder it is in (link or copy; never the checkout), prints each path, says `nothing to remove` when there is none, and checks in a cold `-NoProfile` shell that the commands no longer resolve; `-WhatIf` prints and removes nothing; `-Remove -Force` is refused (exit 2). [Quick start](QUICKSTART.md), "Removing ToolKit" |
| `Start` | The first run. Copies the sample hub (`samples/hub`) to a folder you own -- `-Path`, default `~/toolkit-hub` -- points this machine at it (`promptsRoot`, `activeSpace=demo`, the four opt-in modules on -- growth, communication, deck and organize --, all through `Config`), re-imports, and opens the web UI (`-NoWeb` to skip). The sample org is `local`: no ADO, no login. **Never overwrites**: a machine that already has a hub keeps it; a folder with anything in it, a folder inside the Toolkit, and a configured hub that has gone missing are refusals (exit 2) that change nothing. `-WhatIf` says what it would do |
| `Update` | Bring this machine's Toolkit up to date: pull it, **fast-forward only**, re-import it into this shell, and say what else moved -- the autoload shim, the web UI's lockfile, the agent's requirements. `-Sync` then syncs the prompt store: software first, then data. `-WhatIf` fetches and reports. Never commits, rebases or pushes the Toolkit. The package must be the **root** of its own checkout; a copy inside another repository is refused rather than fast-forwarding that one |
| `Log` | Diagnostic log (`-Errors`, `-Today`, `-Days <n>`, `-Count <n>`, `-Command`, `-Type`, `-Clear`; `-Tail` follows live; `-Ack` dismisses `Menu`'s error indicator) |
| `Burn [-AsJson] [-At <yyyy-mm-dd HH:mm>]` | **The current Claude Code burn**: today (from local midnight) and this week (from `burn.weekStarts`, Friday 05:00 local by default), this machine's session files read live plus the day records the other machines logged into the hub's `usage/` -- tokens by model, a cost marked derived, never a plan percentage -- opened by **the weekly burndown**, the plan readings typed with `-Reading`. `-AsJson` prints the same as one JSON object, what the System page's tile reads through the agent; `-At` reads it as it stood at a past local time. [The current burn](#the-current-burn-burn) below |
| `Burn -Reading <bucket=percent,...> [-At <yyyy-mm-dd HH:mm>]` | Record **the plan's weekly usage** as Claude's usage page shows it -- whole percents by bucket, `general=43,premium=54`, one bucket or several (`burn.buckets`) -- appended to this machine's record for the week, `usage/readings/<week start>-<machine>.json` in the hub, then print the burndown. Typed, never estimated. `-At` says when it was read. A bucket the plan does not have, a percent that is not a whole number from 0 to 100, and `-Reading` with `-Log`, `-Date` or `-AsJson` refuse, exit 2, writing nothing. [The weekly burndown](#the-weekly-burndown-burn--reading) below |
| `Burn -Log [-Date <yyyy-mm-dd>]` | Write **the day's Claude Code usage** on this machine into the hub: `usage/<yyyy-mm-dd>-<machine>.json`, read from Claude Code's own session files (read-only), with tokens by model and by session and a cost derived from `Config/claude-prices.json`. Today by default; `-Date` logs a past day. A second run that day replaces the record. `-Date` without `-Log`, and `-Log` with `-AsJson`, refuse, exit 2; a machine with no session files writes nothing and says so. [The day's Claude Code usage](#the-days-claude-code-usage-burn--log) below, and the record's shape in [`hub/usage.md`](hub/usage.md) |

#### The day's Claude Code usage: `Burn -Log`

```powershell
tkBurn -Log                    # today, on this machine
tkBurn -Log -Date 2026-11-02   # a past day
```

`Burn -Log` reads the transcripts Claude Code keeps for every session -- `~/.claude/projects/`, or the
`projects/` folder of `CLAUDE_CONFIG_DIR` where that is set -- and writes ONE record for the local day and
this machine into the hub's `usage/`. It never writes in Claude Code's folder. What it counts is in
[`hub/usage.md`](hub/usage.md), "Where the numbers come from"; the short version:

- **A response is counted once.** Claude Code writes one API response as several lines that repeat its
  usage; the reader takes each response once, by its message id, with the largest numbers its lines carry.
- **A response belongs to the local day of its first line**, so a session that runs past midnight is split
  there, and a subagent's tokens count to the session that started it.
- **The cost is derived, and says so.** `costUsdDerived` is the tokens priced from one table,
  `Config/claude-prices.json` -- list prices, dated in the record as `cost.priceTableAsOf` -- never a share of
  a plan's allocation. A model the table does not price is counted, named under `unpriced`, and has no cost; the cost line itself then ends `, not counting <model>`
  (`Burn`, `Burn -Log` and the System page's burn tile), so the figure is never read as the whole.
  Haiku is priced at its lower rate card (prompts up to 100K tokens) only, and the record says so in
  `cost.priceNotes`.
- **No path and no name.** A session is its id, a project its last folder name (`~` for a home folder), the
  machine its short host name.

It prints where it wrote the record and one line per model. Run it again later the same day and it
**replaces** the record -- one file per day per machine, and over the same session files the same bytes. The
inventory names whether this machine has anything to read: **Claude Code usage**, `on` or `not configured`
(`tkEnv`). Nothing schedules it. `Burn` alone reads the records back, below.

#### The current burn: `Burn`

```powershell
tkBurn           # today and this week
tkBurn -AsJson   # the same, as one JSON object
tkBurn -At '2026-11-06 04:59'   # as it stood then
```

Two blocks, **Today** and **This week**, each with its messages, its derived cost, one line per model
(messages, input, output, cache write, cache read, cost) and which machines it counted. This machine is read
from its session files, live; every other machine from the day records it logged into the hub's `usage/`, so
another machine is as current as its last `Burn -Log`. This machine's own records are not read, so nothing is
counted twice.

**The week starts at `burn.weekStarts` -- Friday 05:00 local by default**, when the allocation resets; a plan
that resets at another time sets it once, `tkConfig -Set burn.weekStarts="Monday 09:00"`
([Configuration](CONFIGURATION.md#burnweekstarts----when-the-burns-week-starts)). A value the verb cannot read
is refused, exit 2, naming the key. This machine's lines are split at the week's start exactly. **Another
machine's day record counts toward the week it starts in**: a record starts at 00:00 on its date, so with the
default a record dated Friday counts toward the week that ends that Friday at 05:00, not the one that begins
then. `-At <yyyy-mm-dd HH:mm>` reads the burn as it stood at a past local time; it is refused with `-Log`,
and for a time to come. The long version, and the JSON's fields, are in [`hub/usage.md`](hub/usage.md), "Today
and this week". The System page's **Claude Code burn** tile shows the same answer -- the agent runs
`Burn -AsJson` and keeps it for an hour -- and is there only where this machine has Claude Code session files.

#### The weekly burndown: `Burn -Reading`

```powershell
tkBurn -Reading general=43,premium=54                 # as the usage page shows it now
tkBurn -Reading premium=54 -At '2026-11-10 09:10'     # one bucket, read earlier
```

```text
  Weekly burndown, claude plan -- resets Fri 13 Nov 05:00 (2d 16h left)
      General           #########...........   43%   behind pace by 17 (pace 60% at Tue 09:10)
      Premium (Fable)   ############........   58%   behind pace by 4 (pace 62% at Tue 12:30)
      *cached as of Tue 10 Nov 12:30 - renews Tue 10 Nov 16:30 (burn.cacheHours 4)
```

The plan's percentages are on Claude's usage page and on no file on this machine, so they are **typed**:
nothing estimates one from tokens or cost. A reading is whole percents by bucket -- `general` and `premium`
by default (`burn.buckets`, the team's config) -- and one bucket alone is a reading. Each is appended, with
its time, to this machine's record for the week in the hub; the week's readings are every machine's.
`Burn` opens with the burndown: per bucket the latest reading this week, its bar, and how far it is
**ahead of** or **behind pace** -- an even line from 0% at the week's start (`burn.weekStarts`) to 100% at the
reset, read at the reading's own time. The last line says when the latest reading was taken and when it
**renews**, `burn.cacheHours` later (4 by default,
[Configuration](CONFIGURATION.md#burncachehours----how-long-a-reading-is-current)); past that it says
`renewal due since`, with no colour. A new week starts empty. `-AsJson` carries it as `burndown`. The rule,
the record and the fields are in [`hub/usage.md`](hub/usage.md), "The weekly burndown".

#### Navigation shortcuts

The menu's first category is **Navigation**, and it ships empty on purpose: the four shortcuts in
`config.default.json` -- `Hub` (your prompt hub), `Home`, `Repos` (the workspace root) and `Prompt`
(this package) -- carry no path, because a path is personal and
belongs in the gitignored `config.local.json`. Until one has a path the category renders its title
and `not configured`, with the line that fills it in:

```text
  Navigation
    not configured
      tkConfig -Set aliases.Home.path=<path>
```

Set one and it registers as `{prefix}Home`, listed like any other command. **The keys are bare.**
`Home`, not `tkHome`: the prefix is applied when the alias is registered and again when the menu
renders it, so changing `commandPrefix` moves the shortcuts with the verbs instead of leaving a
frozen `tk` behind -- and `Register-PromptAlias -Prefix gt` yields `gtHome` from the same config. A
`config.local.json` that still spells a key with the prefix keeps working: it is read as the bare
name, once, with a warning naming the canonical spelling. `Config -Set aliases.tkHome.path=<path>` is
refused -- exit 2, one `Error:` with a `Hint:`, nothing written -- typed at a prompt or from a script
the module launched, where the prefix it compares against is read the same way. Such a key stays
manageable by its bare name: `Config -Set aliases.Home.path=<path>` renames it (the other fields come
along, the bare entry's own fields win, and `Renamed aliases.tkHome to aliases.Home.` is printed), and
`Config -Unset aliases.Home.path` removes the field from whichever spelling holds it, a legacy entry
left with no fields going with it. `-Unset aliases.tkHome.path` is accepted too; a `-Set` of the
prefixed spelling is not.

**A shipped name autoloads; a name of your own does not.** The autoload manifest is committed, so it
exports only the names `config.default.json` declares -- which is why they ship with empty paths
rather than not at all. `tkHub` typed first in a brand-new shell loads the module and goes. A name
that exists only in your `config.local.json` works once any other command has loaded the module.
It is shown as soon as it has a path: `tkConfig -Set aliases.Bowling.path=~/Repos/BowlingApp` writes
`"display": true` beside it in the same write and says, once, that the name answers after the module
has loaded. `"display": false` hides it (a hidden alias is skipped, not merely left off the menu).
Add your own with any name:

```jsonc
// config.local.json
{ "aliases": { "Bowling": { "path": "~/Repos/BowlingApp", "display": true, "description": "Bowling app" } } }
```

A shortcut that must survive a profile-less shell needs its name in `config.default.json` (an empty
path is enough) -- the autoload manifest is generated from the committed config, so one that exists
only in `config.local.json` is, by construction, local.

#### Working in the package and the hub at once

The package and the hub are two repositories, and a lot of real work involves both. For example,
you notice something in the hub, such as a `tkSync` warning or a card with a broken link, and the
fix for it belongs in the package. If you open one repo per editor window,
the other repo is out of reach: search doesn't cover it, a relative link into it gets no
completion, and nothing warns you when such a link is broken.

**Open both as one VS Code workspace.** Save a `.code-workspace` file in the folder above the two
repos (the one `tkRepos` goes to). Keep it outside both repos, because the folder names are yours:

```jsonc
// <workspace root>/toolkit.code-workspace
{
  "folders": [
    { "path": "toolkit",     "name": "package" },
    { "path": "toolkit-hub", "name": "hub" }
  ],
  "settings": { "markdown.validate.enabled": true }
}
```

Open it with File > Open Workspace from File. The two repos then share one explorer, one search and
one git view. Markdown path completion (`](../`), ctrl+click and broken-link checking reach from a
card into the package and back. With `markdown.validate.enabled` on, a card's `> Template:` link
that points nowhere is flagged in the editor, so you don't only find out when a sync prints a
warning.

**An assistant needs the same reach.** Claude Code sessions start in one folder. List the other repo
in that repo's `.claude/settings.local.json`, and do the same in the other repo pointing back. That
file is gitignored because the path is specific to one machine:

```json
{ "permissions": { "additionalDirectories": ["<workspace root>/toolkit-hub"] } }
```

**Issues don't link across repos.** An issue names package files as repo-relative paths in backticks
(`Scripts/Repair-CardLinks.ps1:87`). It names hub files by their path and the hub commit, because a
link into the hub is only correct on the machine where it was written. The
only links that cross between the repos are the two in a card, and the Toolkit writes those itself
and repairs them on `Sync`.

### Keeping a machine current: `Update`, and why it is not `Sync -All`

```powershell
tkUpdate              # pull the Toolkit, re-import it, say what else moved
tkUpdate -Sync        # ...then sync the prompt store
tkUpdate -WhatIf      # am I stale? fetch and report, change nothing
```

Updating a machine by hand is three things to remember -- `git pull` in whatever folder the checkout
is in, re-import the module in the open shell, and re-run `tkInstallAutoload -Force` if the alias set
moved -- and the third is the one that fails quietly: a verb that works after an explicit import and
is "not recognized" in a profile-less shell. `Update` does the first two and **notices** the third,
along with a changed `web/package-lock.json` (`npm ci`), changed agent requirements (`pip
install`), and an assistant's copy of `AGENTS.md` that is behind its source
(`Scripts/Update-AgentDocs.ps1`, which regenerates every copy -- the one in the checkout and the one in
your home folder, each checked on its own; it reads `AGENTS.md` as UTF-8 and writes through `Write-CardText`, so Windows PowerShell 5.1 and 7 render and accept the same bytes). It names the command; it does not run it. The `pip install` line names the Python that answers on
this machine (`python` on Windows, where `python3` is the Store stub); if none answers, it says
`python3 is a guess` and why, rather than guessing quietly. `Setup` reports the same copy check. It also notices a Demo copied out before the sample cards had covers
and names `Cover -Samples` (a count and the command, once; it writes nothing).

**It refuses rather than guesses.** The Toolkit is software, so this verb never auto-commits it,
never rebases it and never pushes it -- it fast-forwards or it stops. Uncommitted changes to tracked
files, a detached HEAD, a branch with no upstream, local commits that have diverged from the remote,
and a Toolkit that was installed as a copy are each a stated refusal (exit 2) that changes nothing.
An untracked scratch file is not a reason to refuse, and local commits with nothing to pull are
mentioned rather than pushed. It finds its repository from where the script sits, never from the
current directory, and never from `promptsRoot`.

**Why `-Sync` is here and not an `-All` on `Sync`.** `Sync` is the *data* verb: it auto-commits your
cards, pulls with rebase and pushes the hub. The rules for the *software* are the opposite, and one
command running two repositories under opposite rules is how a bad afternoon starts -- "data separate
from software" is this tool's oldest rule. So the two stay two verbs, and the one whose name already
says "change this machine" may call the other: after the re-import, so the sync runs the code that
was just pulled, and **never after a refusal** -- a refused update is a stop, not a detour. It goes
through the `Sync` verb, not around it, so `storeSync`, the refusal contract and the log are the
verb's own.

### The other two halves

| Command | Does |
| --- | --- |
| `Web` | Start, stop or check the web UI. Bare: the Docker production build. `-Dev`: Vite and the agent on the host, hot reload. `-Restart`: stop both, start again (production unless `-Dev` is given too). `-Stop`: the server, any dev server left on its port, and the agent. `-Status`: what is up, on which port. `-NoBrowser`: do not open the URL. `-Dev -Fixture [-Modules on\|off]`: the smoke's servers -- this checkout's agent restarted against a temporary copy of `Tests/fixtures/hub` as a test run, Space and flags through its environment, no webhook, neither `config.local.json` nor the tracked fixture hub ever written; `-Stop` removes the copy |
| `Agent` | Start, stop or check the agent alone, on `web.agentPort`. `-Dev` reloads on edit. `-Stop` ends the one this command started. `-Status`: running, healthy, which hub -- and any listener that is not ours. `-Port <n>` overrides the port for one run |

**It opens the UI.** All three start paths -- production, `-Restart` and `-Dev` -- open the URL in
the default browser once the server answers, because bringing the UI up for the person who typed the
command is what the command is for. The URL is the one the server actually printed (Vite takes the
next free port silently) or, in production, the one `web/docker-compose.yml` publishes. It is
skipped in three cases, and then the URL is printed to open by hand instead: `-NoBrowser`, a `CI`
environment variable, and a non-interactive session -- no `UserInteractive`, or a redirected stdout,
which is what an agent tool call and a CI step look like. "No popup ever, unless I act on it":
typing the command is that act, a script running it is not.

`Web -Dev` starts both halves and returns, rather than holding the terminal, so `Web -Status`
reports each of them and `Web -Stop` ends both. The port the agent listens on is
`web.agentPort` in config ([Configuration](CONFIGURATION.md#what-tkconfig-writes-and-where)), not a number in either script.
Vite asks for 5174 and takes the next free port, so `Web -Status` reads the URL back out of
`web.log` rather than printing one that is merely likely.

**`Web -Dev -Fixture` starts the servers `npm run smoke` asserts, and writes nothing**.
The fixture hub, its Space and the module flags reach the servers through their environment and
nothing else, so a smoke run never rewrites the machine's own `config.local.json`. The hub they get is
a **copy** of `Tests/fixtures/hub`, made in the OS temp folder at each start, so a setting saved in the
drawer, or any verb the browser runs, changes the copy and leaves the checkout clean. Its path is
recorded in `.web.fixture` at the repository root, the way `.web.pid` records the dev server, and
`Web -Stop` (or `-Restart`, or the next `-Fixture` start) removes that folder after the agent has
stopped -- only a folder in the temp folder whose name starts `p20-fixture-hub-`; a record naming
anything else is reported and left alone. And the run marker
keeps a webhook in `.env` -- which the module reads into the shell at import, out of reach of any
`unset` -- from arming a live send button. How to run the smoke itself is
[Testing](TESTING.md); what the switch sets is this:

| Variable | Value | What it does |
| --- | --- | --- |
| `P20_TEST_RUN` (`consts.json` `env.testRunMarker`) | `fixture` | The Teams engine refuses a POST, and every bridge child skips `.env` at import |
| `PROMPTS_ROOT` | a fresh copy of `Tests/fixtures/hub` in the temp folder | The hub, as it has always been overridable; the copy is what keeps the tracked folder unwritten |
| `P20_ACTIVE_SPACE` (`env.activeSpace`) | `test` | Stands in for `config.local.json`'s `activeSpace` |
| `P20_FEATURES` (`env.features`) | `{}`, or growth and communication with `-Modules on` | Stands in for its top-level `features` block |
| every `TEAMS_WEBHOOK_*` | removed | Not handed to either server, whatever the shell holds |

This checkout's agent is **restarted**, never reused -- a running agent's environment can be neither
read nor changed, and a fixture agent started with the other `-Modules` is indistinguishable from
outside -- and `Agent -Stop` still ends only this checkout's. The variables are applied to the
launcher's own process for the length of the start, so `Agent`'s hub check asks the same question
its child will, and put back afterwards: the shell keeps its webhooks. A running dev server is
reused; Vite reads none of this. `-Modules` without `-Fixture`, and `-Fixture` without `-Dev` (or
with `-Stop` / `-Status`), are stated refusals. Plain `Web -Dev` afterwards goes back to your own
hub: it sees an agent of this checkout serving the fixture hub and restarts it
([Configuration](CONFIGURATION.md) has the two overrides; `web/README.md`, "The smoke test", the run).

**`-Stop` stops the process tree, and `-Status` trusts the port as well as the PID file.** The PID
recorded at start is `npm`; the process holding the socket is its `vite` child. Killing the parent
alone would leave a live server on 5174 that `-Status` denies and `-Stop` will not touch -- and
`npm run smoke` defaults to that port, so the orphan could quietly serve a *stale* tree to a passing
test run. So `-Stop` walks the descendants (`pgrep -P` on macOS and Linux,
`Win32_Process` children on Windows), and both verbs probe the dev port -- the one
`web/vite.config.ts` asks for **and** the one Vite actually took.

**The sweep stops this checkout's dev server and nothing else.** A listener the toolkit did not
start is named with its PID either way, but it is only *stopped* if its image is `node`, which is
what Vite runs in, **and** it belongs to this checkout: its command line or working directory is
under this package's `web/` (on Windows the command line alone, since the working directory is not
readable there; a listener whose owner cannot be read counts as not this checkout's). The image is
the executable on every platform: on Linux it is read from `/proc/<pid>/exe`, because `ps -o comm=`
there names the main thread, which Node calls `MainThread`; where that link cannot be read (another
user's process) the `ps` name stands, and such a listener is not stopped. A `node`
serving that port from another checkout is named -- `Port 5174 is held by a node (PID <n>) that
belongs to another checkout; not stopping it` -- and left running, from `-Status`, `-Stop` and
`-Restart` alike. Anything that is not `node` gets `Port 5174 is held by <name> (PID <n>) -- not a dev server; not stopping it`
from both `-Status` and `-Stop`. In production mode the only listeners on that port are Docker
Desktop's own forwards, and force-killing them takes the Docker backend down, which makes the
`docker compose down` about to run impossible: the container is left defined and every other
container goes with it. For the same reason `-Stop` and
`-Restart` run `docker compose down` **first** -- the container's forward has to be gone before
anything looks at the port. Being unrecognised is not evidence of being an orphan.

**`Agent -Status` looks at the port, not only at its own PID file.** Before starting, and in
`-Status`, it asks who is listening on `web.agentPort` and -- if anything answers `/api/health` --
which hub that listener reports. Three outcomes: an agent on **this** hub that this command did not
record is **reused** and named (a lost PID file, or another shell's; `-Stop` will not stop it, and
the message says so); anything else is a **stated refusal** naming the PID, the process and the hub
it serves, suggesting `Agent -Port <n>`; and `-Status` reports the same listener rather than "not
running". The case is real: on a machine migrating from the predecessor package, its agent sits on
`0.0.0.0:4100`, Windows lets this one bind `127.0.0.1:4100` beside it, and `localhost` resolves to
the more specific socket -- so the browser, the Vite proxy and `npm run smoke` read whichever hub
wins, and a PID-file check denies a listener `curl` can reach.
**Ours is a question about the checkout, not the PID file**: `/api/health` reports
`package_root` -- which checkout the process runs from -- beside `prompts_root`, whose hub it
serves, so `-Stop` stops this checkout's agent wherever it was started (including from another
shell) and names anything else without touching it. An agent of this checkout serving a different
hub from the one the caller's environment asks for (`PROMPTS_ROOT` set after it started) is
**restarted**, not reused, because the override can only win in a process started with it. Every
reuse prints `Serving hub:`. An agent started from an older build reports no `package_root` and
reads as foreign until it is restarted once.

**Both launchers return, including through a pipe.** `Agent` and `Web -Dev` hand back a PID and a
URL and end; the servers keep running. (So does `StartWork -Launch`, a third caller of the same
launcher: it hands back a session's PID and its log.) That has to hold when the caller reads the output through a
pipe -- `pwsh -c "tkAgent" | Out-String`, an agent tool call, a CI step. On Windows a child started
the plain way inherits every inheritable handle the caller holds along with the two log files -- its
stdout, the second copy of stdout Windows PowerShell 5.1 keeps, any pipe the caller itself inherited --
so the reader never sees EOF and the call sits until the agent is stopped. Both start their child through
`Scripts/Start-Detached.ps1`, the one place that owns "start it, log it, return", and it keeps every
pipe but stdin from crossing.

**And on macOS and Linux, a server gets a session of its own.** .NET starts a child in the caller's
process group with the caller's stdin, so a server started that way from a terminal shares that
terminal with the shell that started it. Vite, finding a TTY on stdin, binds its keyboard shortcuts
there and puts the terminal into raw mode, and the shell's readline goes quiet -- "pwsh freezes when I
start `tkWeb -Dev`"; a Ctrl+C in that terminal reaches both servers; and a server started from an agent
tool call dies when the tool call's shell is reaped, still being in its session. `Start-Detached.ps1`
wraps the command, off Windows, in a session leader (`Resolve-SessionLeader`): a perl one-liner
that starts a new session, opens `/dev/null` as stdin -- or the file a launch names (`-StdInFile`,
how `StartWork -Launch` hands a session its prompt, and with `-RemoveStdInFile` unlinks that file as soon
as it is open, so the session reads it whole and nothing of it stays on disk) -- opens the two log files as
its stdout and stderr,
and execs the command in place, so the PID the launcher records is the server's own. The log files are
opened by the child on purpose: `Start-Process`'s redirection off Windows is a pipe that pwsh copies
into the file only while pwsh lives, so everything a server wrote after `tkAgent` or `tkWeb -Dev`
returned used to be lost, and the log stopped at its startup lines. `Web -Dev` also hands Vite `CI=true` in the child's environment
only (`-Environment`), Vite's documented switch for not exiting when stdin ends and not binding
shortcuts -- the launcher itself never exports it, because `Test-BrowserAllowed` reads `$env:CI` as
"no person is here". Windows keeps its own console handles and gets the `CI=true` half.

**And on Windows, `npm` is not a program.** A current Node install ships `npm.ps1`, `npm.cmd` and a
bash `npm` side by side, and PowerShell's `Get-Command npm` answers the `.ps1` -- which
`Start-Process` cannot use as a process image, and neither can it use the `.cmd`; handed either, it
fails with `%1 is not a valid Win32 application`. `Scripts/Start-Detached.ps1` owns both halves of the answer: `Resolve-LaunchExecutable` asks
for an **Application**, never an ExternalScript, and `Resolve-DetachedCommand` launches a `.cmd` or
`.bat` through `cmd.exe /d /s /c "<shim> <args>"` with each argument quoted. Anything that is
already a process image -- `python.exe`, the Mac's `npm` -- is passed through untouched, so this is
a Windows widening rather than a change of launch method. A `.cmd` shim costs one extra process
between the launcher and Vite, which `-Stop` already handles because it stops the tree rather than
the PID.

### The Studio: Spaces and design notes

The Studio is part of the core, from the first run (D-S13): there is no
`features.studio`, and `Config -Set features.studio=...` is refused with one sentence saying so -- a line
left in `config.local.json` is ignored. Its verbs are core verbs, in the autoload manifest, `Menu`
(under **Studio**), `-Help` and the bridge like every other ([Studio](modules/studio.md)). `NewSpace`
sits with them because the Studio's Spaces card is where a Space is added, with its **+** --
and `RetireSpace` and `RemoveSpace` because a Space's row on that card is where it ends. `HowWeWork` is
the Studio's too: it writes the team's page for a Space worked with agents, which the Prompts card lists.

| Command | Does |
| --- | --- |
| `NewSpace [<slug>] [-Repo <owner/name>] [-Address <url>] [-Name <text>] [-Discover] [-Owner <owner>] [-AsJson] [-WhatIf]` | Add a Space. **`-Repo owner/name`** is a GitHub Space (status `active`, address `https://github.com/owner/name`; a pasted `https://github.com/owner/name(.git)` reads the same): the slug is the repository's name lowercased with every run of anything else one dash, the name is it with dashes, underscores and dots as spaces and each word capitalised (`juggling-engine` -> `Juggling Engine`); `<slug>` and `-Name` change either. **`<slug> -Address <url>`** is an Azure DevOps organisation (`active`); its projects are not discovered here -- the output names `Connect <slug> -Discover` as the next step. **`<slug>` alone** is your own cards, no tracker (`local`). Every key is written **through `Config`** into the hub's `hub.json` (one in-process call, `-Hub`), then `<hub>/<slug>/current` and `archive` are made; a folder already there is **adopted, never touched**, and its cards are counted (removing a Space never deletes its folder, so adding it again brings them back). With `gh` signed in the repository is checked and `PUBLIC` or `PRIVATE` said, followed by `ARCHIVED` when GitHub has archived it (the same one `gh repo view` call reads both, and the Space's status stays `active` -- it is the engineer's word, not GitHub's) and `READ-ONLY` when the account can read the repository and not write to it (`viewerPermission` `TRIAGE` or `READ`, from the same call; still added -- you can keep cards for a project you contribute to); a repository the login cannot see is added anyway and the line says it was `not visible to this login`, with the line `gh` answered; with no `gh`, or `gh` signed out, the Space is added anyway and the line says the repository was not checked. It does **not** switch: the last line is `SwitchSpace <slug>`. Refused, exit 2, one sentence each: no arguments (the three forms named), a slug or folder already declared (or the hub's own folder, `growth` and the like), a slug that is not `^[a-z][a-z0-9-]*$`, `-Repo` not `owner/name`, `-Repo` with `-Address`, a repository that is already a Space (named), an Azure DevOps address with no slug. `-WhatIf` prints every `Config` line and the folder, and writes nothing; `-AsJson` answers one object (slug, name, status, address, folder, adopted, cards, visibility, isArchived, viewerPermission, readOnly) for the bridge. **`-Discover`** lists the signed-in account's repositories (`gh repo list`), marks the ones already Spaces and the ones GitHub has archived (an `ARCHIVED` tag before the line; each row carries `isArchived` in `-AsJson`) and prints the exact `NewSpace -Repo` line for each -- the + dialog's picker reads it as `GET /api/spaces/candidates`; with no `gh` it says what is unavailable and why. **`-Discover -Owner <owner>`** lists someone else's: a user's or an organisation's (`gh repo list <owner>`), or, with the word `collaborator`, the repositories shared with you (`gh api user/repos`, the affiliation, `per_page` and `page` sent as `-f` fields, a page of 100 at a time); every row says `READ-ONLY` where you can only read, and the list ends with the owners you can name (`Owners: you (yours), your organisations, collaborator`, from `gh api user/orgs`). An owner `gh` cannot see is refused, exit 2, with the line `gh` answered; an owner that is not letters, digits and dashes, and `-Owner` without `-Discover`, are refused too. **A list is read to 1000** -- an owner's, the ones shared with you, your organisations: past that the first 1000 are listed, the count says `(the first 1000)` and a line says there are more and how to reach one past them (`ceiling` and `more` in `-AsJson`). **`-Discover -Repo owner/name`** reads one repository before it is added -- the same `gh repo view` the Add makes -- and prints its visibility, its marks and the line that adds it; a repository the login cannot see is printed all the same, `unknown`, with `not visible to this login: gh answered '...'` and that it can still be added, exit 0 (in `-AsJson` one row, `visibility` `UNKNOWN` and a `note`). It is what the dialog's **Add owner/name** row reads. `-Discover -Repo` with `-Owner` is refused, exit 2. A repository you know the name of needs no listing: `-Repo owner/name` takes any repository the login can read ([Configuration](CONFIGURATION.md#adding-a-space), [Studio](modules/studio.md)) |
| `RetireSpace <slug> [-WhatIf]` | Retire a Space: the engagement is over, keep the record. The Space stays declared with status `archive` -- its cards stay where they are and stay readable, Daily and reviews still count them, its row on the Studio's Spaces card moves under **Archive**, it is left off the avatar menu's Space switcher unless it is the Space you are in (`SwitchSpace <slug>` still reaches it), and nothing asks its tracker again (an archived Space is never Azure DevOps-enabled). Written **through `Config`** (`Config -Set spaces.<slug>.status=archive -Hub`, in process); a `status` this machine overrides in `config.local.json` is unset with it, so the retire holds here too. The output names the folder and its cards, and the `Config` line that brings the Space back to the status it had. A Space already archived is said, exit 0, nothing written. Any declared Space may be retired, the shipped Azure demo and the one you are in included. Refused, exit 2, one sentence each: no slug, a slug that is not declared. `-WhatIf` prints the `Config` lines and the folder that stays, and writes nothing ([Configuration](CONFIGURATION.md#retiring-or-removing-a-space), [Studio](modules/studio.md)) |
| `RemoveSpace <slug> [-Force] [-WhatIf]` | Remove a Space: it should never have been one, or it is truly gone. The Space is **un-declared**: its entry leaves `hub.json` (`Config -Unset spaces.<slug> -Hub`) and this machine's `config.local.json` patch for it goes too (`Config -Unset spaces.<slug>`), both through `Config`, in process. **Removing never deletes a card**: the folder stays in the hub exactly as it was, and the output says where it is, how many cards it holds (current and archive), and the line that brings them back -- `NewSpace <folder>` with the Space's own `-Repo` or `-Address` and `-Name`, which adopts the folder untouched (or the `Config` line, for a folder that is not a slug). Deleting the folder is a person's act, in their own file manager. Refused, exit 2, one sentence each: no slug; a slug that is not declared; the Space you are in (switch first); a Space `config.default.json` ships (the team's -- hide it with `isDemoDismissed` or retire it). A Space with cards in `current/` asks first, naming the count (`[y/N]`; anything but yes changes nothing); a caller that cannot answer -- the bridge, a script, redirected input -- is refused without **`-Force`**, which removes without asking. `-WhatIf` prints the keys that would go and the folder that would stay, with its cards counted, and writes nothing ([Configuration](CONFIGURATION.md#retiring-or-removing-a-space), [Studio](modules/studio.md)) |
| `HowWeWork <slug> [-WhatIf]` | Write a Space's **how-we-work note**, once: `<space folder>/agentic/how-we-work.md` in the hub (`consts.json` `startWork.howWeWorkNote`), from the package's `agentic/how-we-work.template.md` with the Space's name and tracker filled in, through `Write-CardText -New` (UTF-8, no BOM, LF). The note names roles and loops, never a model, a machine or a plan: the seats (product, engineering, crew), the loop (card, branch, pull request with proof lines, merge on green, archive with the hash), and the hand-off, relay and stand-in rules. Only the orchestrating answer to **How do you want to work in `<Space>`?** has one: for a Space whose answer is `alone` or `team` ([`spaces[].howIWork`](CONFIGURATION.md#spaceshowiwork----how-you-work-in-this-space)) it says so, names the `Config` line that answers `agents` where the Space can be asked, exits 0 and writes nothing. It prints the one line to paste into the repository's `AGENTS.md`, `How we work here: <path>` -- ToolKit never writes into a product's repository. `StartWork` quotes the note as section one of the hand-off block. **Never over a file that is there**: refused, exit 2, naming the path -- the note is the team's to edit, and starting it over is moving or deleting the file, on purpose. Refused too, exit 2: no slug, a slug that is not declared, a hub that is not there. `-WhatIf` prints the path and the text, and writes nothing ([Studio](modules/studio.md#the-verbs), [Team Agile](modules/solitaire-agile.md)) |
| `NewDesign -Title <t> [-Description <text>] [-Space <slug>]` | Scaffold a design note into the hub's `design/` from `templates/DesignNote.template.md`: the frontmatter `id:` (a fresh UUID v4), description (and the Space it is for), the title, the lead section `## What is it` holding the description in full, the template's other headings, a `**Created:**` stamp. The file is the title's slug; never overwrites ([Studio](modules/studio.md), [the shape](hub/design.md)) |
| `StampDesign [-Hub] [-WhatIf]` | Give every design note and spec an `id:` (design lifecycle L1; the identity rule is [the shape](hub/design.md), "The file"): walks `design/`, `design/archive/`, `spec/` and `spec/archive/` of the git root of the current directory (printed on the first line; it must hold `design/`) and adds `id: <uuid>` to the frontmatter of every markdown file that has none, creating the block where there is none. A spec takes the id of the note whose stem it shares (`design/x.md` and `spec/x.spec.md`); an id already there is never changed, a file that needs nothing is not written, a second run writes nothing, each file keeps its own line endings, `README.md` is skipped. A file it cannot read (a permission, a lock) gets one line, `Note: <path> could not be read (<reason>); it was skipped.`, is left alone, and is counted in the summary (`1 could not be read.`); the other file of its stem is left alone too, `Note: <path> was left alone: the other file of its design could not be read.`, so it never takes an id the unreadable one may disagree with. `-Hub` works on the hub's `design/` and `spec/` (and a declared Space folder's own) instead. `-WhatIf` names every file and writes none. It stamps; it does not commit ([Studio](modules/studio.md), [the shape](hub/design.md)) |
| `MoveDesign <name\|id> -To Spec\|Archive\|Complete [-Dropped] [-Reason <text>] [-Doc <path>] [-Hub] [-Space <slug>] [-WhatIf]` | Move a design along its road (design lifecycle L3; the states are [the shape](hub/design.md), "State -- derived, never stored"). The design is a note's or spec's file name, the stem both share, or any unique prefix of its id (four characters or more); its state is read from where its files are, and the verb refuses by that rule, exit 2 and one sentence. `-To Spec` scaffolds `spec/<stem>.spec.md` from `templates/Spec.template.md` with the note's id, description and thread, the description also the body of its `## What is it` (the note stays); refused for a spec standing alone, a design that already has its spec, or an archived note. `-To Archive` moves the note to `design/archive/` and stamps `**Closed:**` and `**Outcome:** shipped`, or `dropped` with `-Dropped`, which needs `-Reason`; refused while the spec is live -- except `-Dropped`, which on a Spec archives the spec to `spec/archive/` and the note to `design/archive/` together, as `-To Complete` does, stamps both `**Closed:**` and `**Outcome:** dropped`, needs no `-Doc`, and reads as Archived (dropped), not Complete. `-To Complete` moves the spec to `spec/archive/` and the note to `design/archive/` in one go, stamps both and writes `> Docs: <path>` into the spec, under its title (the leading `#` heading or the line under `## Title`) or else first after its frontmatter; On a design whose spec is already in `spec/archive/` and whose note is still live (the tree reads it Complete with a mismatch), it moves only the note, after its spec: no `-Doc` is needed, the note is stamped `**Closed:**` with the spec's own date (today, with a `Note:` line, when the spec has none), the Journey line says the note followed its spec, and the spec is not touched; a `-Doc` given there must be the path the spec's `> Docs:` line already names, else it is refused, and `-To Archive` of that design, shipped or `-Dropped`, is refused naming `-To Complete`. Otherwise `-Doc` must exist in the same tree -- except with `-Hub -Space <slug>`, where it is looked for in the Space's own repository (a clone of the repository its address names, found as the Space's configured checkout `spaceCheckouts.<slug>.path`, the folder you stand in, a nav shortcut's path or `<wsRoot>/<repo>`) and refused naming that clone when it is missing there, or taken as written with one `Note:` line when no clone is on this machine ([the shape](hub/design.md), "The file"). Every move appends one dated, self-contained line to the note's `## Journey` (the first move adds the note's birth line, dated from `**Created:**`); `-Reason` joins any line. In a repo it names the git root first, STAGES (`git mv`, `git add`) and never commits, printing the commit line it suggests. `-Space <slug>` without `-Hub` does the same in THAT Space's own repository, in its checkout on this machine -- `spaceCheckouts.<slug>.path` first ([configuration](CONFIGURATION.md#spacecheckoutsslugpath----a-spaces-checkout-on-this-machine)), then the folder you stand in, then a nav shortcut's path, then `<wsRoot>/<repo>`, each counted only when its `origin` is the Space's repository; the first line names the root and the Space, and with no checkout here it refuses (exit 2) naming the setting -- it never clones, and never commits through the API. That is the road the Design tab's product rows take through the bridge, which always runs in the package. `-Hub` works on the hub's folders, `-Hub -Space <slug>` on that Space's own, and follows `storeSync` the way `Archive` does, so a commit git refuses is a stated refusal (exit 2) that says the files are already moved. A design file it cannot read is named in one line, `Note: <path> could not be read (<reason>); it was skipped.`, and the move goes on; when that file is the one named, or the other file of the design named, it refuses (exit 2): `<path> could not be read (<reason>), so it cannot be moved.` A design missing a half (a note with no spec, or a spec with no note) is refused too while the other half's folder holds an unreadable file, since halves pair by id and that file's id cannot be read: `... could not be read, so whether it is this design's <note\|spec> cannot be checked.` A move whose own word contradicts a line the file already has is refused, exit 2, before anything is moved or stamped (`-WhatIf` too): the note or spec already says `**Outcome:** dropped` and the move would stamp shipped, or the spec already says `> Docs: docs/a.md` and `-Doc` names `docs/b.md`. Where the line agrees -- the same leading word, whatever its case or a date after it, or the same path with its separators normalised -- it is kept as written and the move goes on. An empty `**Outcome:**` or `> Docs:` line reads as no line: the move writes its value on that same line and leaves the next line as it was. Never overwrites; `-WhatIf` prints every move and stamp and writes nothing ([Studio](modules/studio.md), [the shape](hub/design.md)) |

### The opt-in modules' verbs

These eighteen exist **only** when their module's flag is on. With the flag off there is no alias, no
command row in `tkMenu`, no `-Help` and nothing for the bridge to call -- they are absent, not
refused ([the modules guide](modules/README.md)). The one place an off module is *named* is the
`Opt in by configuration` block at the foot of `tkMenu -All` and in `tkEnv` -- each row led by the
question it answers, in the person's words, from `Config/settings-workflows.json` (settings by
workflow, [CONFIGURATION.md](CONFIGURATION.md#settings-by-workflow-the-questions-and-the-one-list-behind-them);
`Get-P20SurfaceInventory` is the same inventory as one JSON, for the agent) -- which say the module
exists and which key switches it on; naming a surface is not mounting it
([AGENTS.md](../AGENTS.md), "Opt in by configuration"). Flags below are the ones each script's
`param()` block declares. Team Agile's verbs are the one case with a second condition: its flag
resolves on only where the Space you are in answers `agents` to "How do you want to work in \<Space>?"
(`spaces[].howIWork`, [CONFIGURATION.md](CONFIGURATION.md#spaceshowiwork----how-you-work-in-this-space)),
so in a Space worked alone -- or on Azure DevOps, or with no tracker -- they are absent like a module that
is off, and `SwitchSpace` brings them back in one that works with agents.

| Command | Flag | Does |
| --- | --- | --- |
| `NewGrowth -Title <t> [-Type training\|presentation\|goal] [-Date <d>] [-DueDate <d> (required for a training)] [-Provider <p>] [-Hours <h>] [-Notes <n>]` | `features.growth` | Create a training, presentation or goal artifact under `growth/current/`. `training` is the **default** type and a training **needs** `-DueDate`, so the shortest form the usage suggests is the one that is refused. `-Close <file>` archives an item to `growth/archive/`, stamped **Closed:**; `-Complete <file>` writes a goal's Outcome Status line as `Achieved` and nothing else; `-WhatIf` names the file and writes nothing |
| `NewWorkReview -StartDate <d> -EndDate <d> [-Slugs <csv>]` | `features.growth` | Generate a work review scaffold for a date range from local history. Answers JSON on stdout, because the agent parses it; every refusal -- a date left out, malformed or not on the calendar, a backwards range, an empty one, a review that already exists -- is stated, with a hint, exit 2, and prints no JSON |
| `PublishWorkReview [-NoPush] [-Preview]` | `features.growth` | Stage and commit `reviews/`, then sync the hub; a sync that refuses is the verb's own refusal (exit 2). `-Preview` emits the pending diff as JSON instead |
| `WorkReview <slug-set>/<start>_<end> -Archive\|-Delete [-WhatIf]` | `features.growth` | Put a review away. `-Archive` moves the review's folder to `reviews/archive/<slug-set>/<year>/<start>_<end>/` and stamps `**Closed:**` into **its `review.md`** -- the one file every review has; `summary.md` moves untouched. `-Delete` removes the folder. With `storeSync: git` either is committed, scoped to that review's paths. `-WhatIf` names the folder and writes nothing. An archived review is named `archive/<slug-set>/<start>_<end>`. The Reviews card's row offers both, Delete behind a confirm ([Growth](modules/growth.md#tkworkreview)) |
| `UpdateResume [-NoPush] [-Preview]` | `features.growth` | The same three for `resume/` |
| `LogPeerReview <id> [-Title <t>] [-Notes <n>]` | `features.growth` | Log a completed review of someone else's PR. The one thing growth writes that is **org**-scoped: it lands in the active Space's `pr-comments/` |
| `SendTeams <recipient> <message> [-Session <file>] [-WhatIf] [-AsJson]` | `features.communication` | Post one line to a Teams recipient through the communication engine. `-Session` names the meeting record in `manager/current/` the send is for, and a sent message is noted under its `## Sent` |
| `NewMeeting [-Date <YYYY-MM-DD>] [-Type <series>]` | `features.communication` | Scaffold a 1:1 session from `templates/ManagerSession.template.md`. `-Type <series>` makes the record for another meeting series instead -- a lower-case, dashed name (`client-weekly`) that goes in front of the date in the filename ([Where it lives](hub/manager.md#where-it-lives)); any other name is refused, exit 2. Never overwrites, and refuses a date already closed into `manager/archive/`. Created out of order, it prints a `Check:` line naming the later session whose `## Carried from` heading is now stale ([Which session a record carries from](hub/manager.md#which-session-a-record-carries-from)) |
| `MeetingAgenda [-Plan] [-Prep] [-Retro] [-Close] [-Date <d>] [-Type <t>] [-DryRun]` | `features.communication` | Drive a session through its stages -- plan, prep, retro -- and `-Close` it: the file moves to `manager/archive/` and is stamped `**Closed:**`. A `Check:` line says when a session's `## Carried from` heading no longer names the latest earlier session; nothing rewrites it |
| `NewReminder -Title <t> [-Due <when>] [-Source <tag>] [-Ref <ref>]` | `features.organize` | Create a reminder in `reminders/current/` with a fresh short id. `-Due` takes a date, a date and time on your clock (written with its offset, so it is one moment on every machine), or `1h` / `tomorrow` / `nextweek`. Never overwrites |
| `Reminders [<id>] [-Snooze 1h\|tomorrow\|nextweek] [-Archive] [-Due <when>] [-NoDue] [-Title <text>] [-Source <tag>] [-Ref <ref>] [-All]` | `features.organize` | No id: the open reminders grouped overdue / today / upcoming. `-Snooze` rewrites the due time and nothing else; `-Due`, `-NoDue`, `-Title`, `-Source` and `-Ref` correct the entry, each rewriting its own line; `-Archive` moves it to `reminders/archive/` and stamps `**Closed:**` ([Organize](modules/organize.md)) |
| `Standup [-Space <slug>] [-AsJson] [-Brief] [-Grain <detail\|work\|brief>] [-Since <yyyy-MM-dd>] [-Remind <HH:mm>] [-Days <Mon,Tue,...>] [-Walk]` | `features.solitaireAgile` | Today's standup for the Space you are in; each item says what moved after its number where that adds to its slot -- `started` (its card began in the window) and its card's commits (`#141 (started, 2 commits) Count the commits`, `#143 (2 commits) Rename the slug`); closed under Yesterday and in progress under Today are the slot's own word and not repeated -- and the brief opens on the counts line (`Since <day>: 3 closed, 1 started, 2 in progress, 7 commits.`, a hash counted once however many cards thread it); on a GitHub Space one more read, `gh api graphql`, dates each counted commit, so only commits authored inside the window count and a hash it cannot date is said, not counted (`7 commits (2 undated)`), and an issue with no card reads `started` when its timeline gave it a worker label or an assignee in the window; `-Since <yyyy-MM-dd>` widens yesterday back to that day, so everything closed or archived since then is said and counted -- today and the blockers stay what is open now, and it is not `-Days`, which is the reminder's cadence (a day that is not one, one after today, or `-Since` with `-Remind` is a stated refusal); `-Grain` picks the register of detail: `detail`, the default, every item with its number; `work`, the ritual's grain -- each worker's items grouped by milestone, else the design card the issue names, else the titles' common stem, spoken as standup prose, one sentence a group, no model, each worker's turn in one frame (`Opus: Good morning. Yesterday I closed two in Team Agile (#<n>, #<n>). Today I'll pick up the next item from the board. No blockers. That's it for me.`) -- every turn has a yesterday and a today: real facts where there are any, a fixed line for a slot with none beside a real one (`Today I'll pick up the next item from the board.`; for yesterday, the open items begun or committed in the window, `Yesterday I worked on #<n>.`, else `Yesterday I picked up where I left off.`), and only a worker with nothing at all on the tracker says its two made-up items in the same frame, and the chair gives its own status last, in its own first person and never the board again -- what it walked yesterday (a `verify-close` issue closed in the window, else a made-up line), then what it will do today (`Today I'll walk #<n> and #<n>.`, or `Today I'll keep the board moving.`); the room speaks in it, as many people as the Space's `spaces.<slug>.features.teamSize` says (3, 6 or 9, the chair counted; unset 9) -- the seats go to the engineer, then the workers with work, then the idle, in label order; workers past the size are absent and silent, and seats still open are filled by invented cast members who report made-up status -- while `detail` and `brief` keep every worker and never an invented one ([the team size](modules/solitaire-agile.md#the-team-size-who-is-in-the-room)); `brief`, the same as `-Brief` -- a word that is not a grain, or `-Brief` with another, is a stated refusal; `-Walk` prints only the walk list -- each open `verify-close` issue by number with the VERIFY.md Gate 12 row that names it under it, or `no VERIFY row -- close on the issue's own words` (`-AsJson`: `walk[]` of `number`, `title`, `url`, `verifyRow`; not with `-Remind`; a read, it does not re-arm the reminder); `-Remind <HH:mm> [-Days ...]` writes the Organize reminder that wakes the bell before it (source `standup`, needs `features.organize`), and opening the standup re-arms it for the next day in the cadence -- archive the reminder in Organize to stop it. Also: (or the declared Space `-Space` names): what is waiting on you -- every open `verify-close` issue -- then one block per worker label ("Routed to \<Name> -- ..."), yesterday, today and blockers from the Space's GitHub issues. An issue with no card stays with its label's worker; once a card exists the card decides who reports it -- the model its `**Agent:**` line names, else an older card's `**Assigned:** <size>` worker, else the model its commits' `Co-Authored-By` trailers credit (read in the same `gh api graphql` call), else you -- and a model no label routes to gets a block of its own, its family in capitals on its plate where it keeps no window (`GROK`; `-AsJson` carries it as the worker's `plate`) ([where the room's members come from](modules/solitaire-agile.md#where-the-rooms-members-come-from)). A local Space (no tracker address, or status `local`) fills from its own cards instead -- the tile named for the Space, and a block for each model a card's Agent or Assigned line names, Code Review waiting on you. An Azure DevOps Space, or a tracker that does not answer, still prints, the reason on its `Tracker` line, exit 0. `-AsJson` prints the agent's response shape, `text`, `work` and `brief` included, with the room as `team.size` and each worker's `present` -- all but `spoken`, the agent's model dress: the CLI calls no model, and `-Grain work` prints the prose. `-Brief` prints only the chair's reading: a few lines, each a count or a derived fact -- what waits on you by kind, each worker as closed / open / in flight / blockers, the one thing next -- with no model, and it does not re-arm the reminder. With nothing waiting, the one thing next is the suggestion: one derived next move -- the item, the rule that chose it and the command that acts on it (`Next: 23A3 is the last open card in milestone B -- start it? (tkStartWork 23A3)`) -- in place of `Next: nothing is waiting on you.`; `-AsJson` carries every candidate as `suggestions` and the first as `suggestion`; off where the Space says `spaces.<slug>.features.suggestions=false` ([the suggestion](modules/solitaire-agile.md#the-suggestion-one-next-move-derived)). Wherever the suggestion is on, the brief's last line is the PM Corner -- the nearest milestone, what is left in it and the item to start, or a milestone reached in the window (`Corner: 3 more issues to get milestone B - start #5 now > (tkStartWork 5)`, `Corner: milestone B reached`) -- and `-AsJson` carries it as `corner` ([the PM Corner](modules/solitaire-agile.md#the-pm-corner-the-line-the-chevron-the-confetti)). Writes nothing ([Team Agile](modules/solitaire-agile.md)) |
| `Triage [-Space <slug>] [-AsJson]` | `features.solitaireAgile` | The Space's open GitHub issues grouped by milestone: the ones in **no** milestone first, then each milestone with most open first, under its context line "N open, M routed, K unrouted" (routed: someone has it -- an assignee or a worker label). One line an issue -- number, title, who has it (`me` when its GitHub assignee is the signed-in `gh` user, `@<login>` for another assignee, else its worker -- the size: the worker label is the size -- else `nobody`), severity or `--`, `deep-water` marked. An Azure DevOps or local Space, or `gh` not answering, prints a `Tracker` line and exits 0. `-AsJson` is `GET /api/ritual/triage`'s shape. Writes nothing ([Team Agile](modules/solitaire-agile.md)) |
| `Route <n\|id> [-Size <label>] [-Assign <me\|size>] [-Seat <position[.seat]>] [-Milestone <title>] [-Priority <p1\|p2\|p3\|p4>] [-DeepWater] [-Space <slug>] [-WhatIf]` | `features.solitaireAgile` | Answer triage's three questions for issue `<n>`, **one `gh issue edit` per switch**: `-Size` adds that worker label and removes the other sizes, `-Assign me` makes you the assignee (`gh issue edit <n> --add-assignee @me`) and `-Assign <size>` is the `-Size` write, `-Seat <position>[.<seat>]` names who takes it by a seat of the org chart in use (`org.json`, addressed as `Staff -Seat` addresses one; a position alone is its one seat, or the seat whose `space` is the Space being routed) -- a model's seat is the `-Size` write of its family (`Config/models.json`) and takes you off as assignee (`--remove-assignee @me`), the owner's seat is the `-Assign me` write and removes every worker label, one `gh` write either way, so a re-route leaves one answer, and the issue's own card in `current/` or `backlog/` gets one `**Assigned:** <size\|me> (seat <address>)` line (an issue with no card is routed, and Route says no line was written) ([by seat](modules/solitaire-agile.md#by-seat-route--seat)), `-Milestone` sets an open milestone by title (every page of the repository's open milestones is read, so one past the first hundred is found), `-Priority` (`-Severity` still works) adds `p1`/`p2`/`p3`/`p4` (the earlier `sev1` to `sev4` read as the same priority) and removes the other severities the issue carries, in either spelling, `-DeepWater` adds `deep-water` and prints deep water's two moves -- Fable (`Route <n> -Size fable`) or split (`NewItem -Parent <n> -Title <text>`, each piece a sub-issue). On a **card** -- an id of its own (`K7M2`), or any card in a Space with no tracker or a local one -- `-Assign me` writes one `**Assigned:** me` footer line and `-Assign <size>` writes (or rewrites) the card's one `**Agent:**` line with the size's current model id from `Config/models.json` -- who is working it, or did -- leaving Assigned as it is, and nothing else (the sizes: the repo's worker labels on a connected GitHub Space; a Space with no connected repository has no labels to read, so there a card takes `-Assign me` alone). A severity or deep-water label the repo lacks is created first (`gh label create`, colour and description from `Config/ceremonies.json` `triage.labels`; no other label is ever created, and `-WhatIf` prints the creation). `-WhatIf` prints every write and makes none. Refused with exit 2 and nothing written: no number, no switch, an unknown severity, a severity label the repo lacks and ceremonies.json does not define, a size that is no worker label on the repo, `-Assign` and `-Size` that disagree, a milestone that is not open there (the hint lists them), an undeclared or non-GitHub Space (an Azure DevOps Space refuses `-Assign` too), a card given any switch but `-Assign`, an `-Assign` that is neither `me` nor a size, a size on a card in a Space with no connected GitHub repository, a size with no `current` entry in the model map; with `-Seat`: `-Assign` as well, a `-Size` that is not the seat's family, a card id, no `org.json` or one its reader refuses, a seat the tree does not have (the hint lists them), a pool, a vacant seat, a person's seat other than the owner's (`org.json` keeps a name, not a login), a model the map does not know, a family that is no worker label, an issue two cards carry. Writes nothing else to the hub ([Team Agile](modules/solitaire-agile.md)) |
| `StartWork <id> [-Clip] [-Prompt <path>] [-Space <slug>] [-Launch] [-WhatIf]` | `features.solitaireAgile` | Print **one markdown block** a cold agent can start the work from, and nothing else: `# Start work: <Kind> <id> -- <title>`, then how we work in this Space (its `agentic/how-we-work.md`, which `HowWeWork` writes -- or a `how-we-work.md` at the Space's folder root when that is not there -- else one sentence from `spaces[].howIWork`), the card whole -- commit bullets, `PR URL:` and footer included, CRLF read as LF -- and the kind's prompt from `startWork.prompts`, each heading naming the file it came from. `<id>` is a card in `current/` (an id is never a substring), else the Space's GitHub issue of that number. On a GitHub Space, `<repo>#<n>` (or `<owner>/<repo>#<n>`) reads issue `n` from the repository it names, checked against the repositories of the Space asked for (`-Space`); with `-Launch` that repository is the one the clone's origin must be. A bare number, with or without its `#`, on a Space that reads more than one repository is refused with the `Name the repository:` hint. `-Clip` copies it and says so in one line; `-Prompt` carries another prompt for this call. Refused with exit 2: no id, nothing matching, an archived card, a card in `backlog/` (naming `Move <id> -To Active`), a closed issue or a pull request, an Azure DevOps Space, a partial name from the bridge, a kind with no prompt row or a row whose file is missing (naming `startWork.prompts.<kind>`). Writes nothing. `-Launch` hands the same block to a session: from a clone whose `origin` is the Space's GitHub address, with `claude` on the PATH (the derived surface `startWorkLaunch`), it adds a detached worktree under `.claude/worktrees/`, writes the block to `startwork-<ref>-<stamp>.block.log` in the repository's own git folder (`git rev-parse --git-path startwork`, never the working tree) and starts `claude --print --model <size> --output-format stream-json --verbose` there with that file as stdin, output to `startwork-<ref>-<stamp>.log` and `.err.log` beside it, removes the block once the session has it open (on Windows as soon as Windows allows, else at the next launch after that session ends; at once when the launch fails), prints the PID, the worktree and the log, and returns. **It writes one line into your repository's local `.git/info/exclude`**, `/.claude/worktrees/`, so the worktree stays out of `git status` -- once, and only where no rule already ignores that folder; the file is never committed, and nothing touches the repository's `.gitignore`. The model is the item's size, `sonnet` or `opus`; refused with exit 2: `fable` (the owner's own seat), assigned to you, no size or a size with no model (each naming `Route <id> -Assign sonnet`), not in a git repository, another repository's origin, no `claude`, a failed worktree add, `-Clip` with `-Launch`, `-WhatIf` without it. `-WhatIf` prints the commands and the exclude line, and writes and starts nothing ([Team Agile](modules/solitaire-agile.md#the-launch-the-block-handed-to-a-session)) |
| `OrgChart [-Tree <id>] [-AsJson]` | `features.solitaireAgile` | Print the org as a tree, one line per seat, `Position · model [space] (session)`, indented by level, from the hub's `org.json` ([the file](hub/org.md); its name is `consts.json` `org.file`). A seat's own `roleTitle` stands in for the position's title, and `· merges` ends the line of the seat that holds the merge; the model is printed as the file writes it. A vacant seat -- one with no model and no person -- says `vacant`, its session after it where it names one; the owner's line shows the person and no model; a position with no seats is a pool, one line with its default-model text. The text ends with an empty line and one count, `staffed: <n> of <seats>`: every seat of every position, the owner's included, a pool counting none, and a seat staffed where it names a model or a person -- the state the Org tab draws a vacant desk from ([the three shapes](hub/org.md#positions-seats-and-the-three-shapes)); `-AsJson` carries the same facts, each seat's `state` and `session`. An org has exactly one seat that merges ([The merge: one seat](hub/org.md#the-merge-one-seat)): where the tree has none or more than one, the text ends with one more line after the count, `Warning: <sentence>`, naming the seats that hold it and the `Staff -Seat <position>.<seat> -Merges` call that fixes it, and `-AsJson` carries the tree's `merging` (the seats' addresses, in tree order) and `mergingWarning` (the sentence, `null` where exactly one seat merges). The first line names the tree by its title (an older file's `name`). No machine is printed: `machines`, `machine` and `active` are retired, read without a warning and never shown. `-Tree <id>` prints another tree of the file (the header says it is not the one in use); `-AsJson` prints the response the agent serves at `GET /api/ritual/org`, less the fields only the agent adds -- the two prompt fields and a seat's `modelName` ([The response](hub/org.md#the-response)). The whole file is checked first -- every tree -- and a file that fails is a stated refusal. Refused with exit 2, each naming the file in the `Hint:`: no hub configured (`No hub is configured, so there is no org.json to read.`), no `org.json` at the hub root (`There is no org.json in the hub: <path> would hold the org chart.`), an invalid file (`<path>: <the sentence>`, the thirteen of [What is checked](hub/org.md#what-is-checked)), an unknown `-Tree` (naming the trees there are). A key the tool does not read is a warning, not a refusal. Writes nothing, and rides Team Agile: with Team Agile off in the Space you are in there is no verb ([the scope](hub/org.md#the-scope----where-it-is-and-is-not-there)) |
| `Staff [-Preset <S\|M\|L>] [-Tree <id>] [-Title <text>] [-Owner <name>] [-VpEngineering <model>] [-VpProduct <model>] [-Seat <position[.seat]>] [-Model <model>] [-Person <name>] [-Session <name>] [-Space <slug>] [-RoleName <file>] [-RoleTitle <text>] [-Portrait <id>] [-Merges] [-Vacate] [-IfMatch <sha256>] [-Activate] [-WhatIf]` | `features.solitaireAgile` | The org file's one writer ([the one writer](hub/org.md#the-one-writer-staff)). `Staff -Preset S\|M\|L` saves a tree in the hub's `org.json` from the package's preset of that size (`consts.json` `org.presetsFolder`), creating the file when there is none: the preset's tree under its new id, with `preset` set to the preset's id and the default models filled in as [`Config/models.json`](../Config/models.json) ids -- a family through `current`, an id as it is, never parsed: the VP of engineering and every team lead Opus, the VP of product Fable with `merges: true`, the intern and the butler Haiku, every builder pool's `defaultModel` Sonnet -- each default by the role a position names (its `prompt`), not its id, so every team's lead starts at Opus, every other seat vacant. `-VpEngineering <model>` and `-VpProduct <model>` take a family or an id; `-Owner <name>` names the owner (the root's seat, a person, never a model; `You` otherwise); `-Title <text>` names the tree. The id is `-Tree <id>`, else the preset's id, then `<id>-2` and `<id>-3`. A saved tree is a draft and never changes the tree in use: `Staff -Activate <tree-id>`, alone, chooses it. The first tree of a new file is the only one and so the one in use (`Saved '<id>'; it is the only org, so it is the one in use.`); a second sets `activeTree` to the tree already in use (`Saved '<id>' as a draft; '<active>' stays active.`). Every write keeps every other tree, key and note in its order, is checked with `OrgChart`'s checks before it lands, and goes out as two-space JSON, UTF-8 with no BOM, through `Write-CardText` (a created file LF, an edited one keeping its line ending). Refused with exit 2, writing nothing: no `-Preset` and no `-Activate`; `-Activate` with `-Preset`; `-Title`, `-Owner`, `-VpEngineering` or `-VpProduct` without `-Preset`; a size that is not a preset; a model that is not an id or a family in the map; a `-Tree` that is not a plain word (letters, digits, `-` and `_`); an id that is already a tree (`'<id>' is already a tree in org.json, and a tree is never overwritten.`); a fourth tree (`org.json already holds 3 trees (...)`); an `-Activate` id that is not a tree (listing the trees); a file that fails its checks now (`<path> is not valid now, so nothing was written: <the sentence>`); a write that fails (`Could not write <path> (...); the file is as it was.` -- the bytes go to a temp file beside it and are renamed over it); no hub configured. `-Activate` on the tree already in use, the file's `activeTree` or its one tree, writes nothing and exits 0. **`Staff -Seat <position>.<seat>`** edits one seat of a saved tree, the tree in use or the one `-Tree` names -- or `-Seat <position>`, the position's id alone, where the position has exactly one seat (every preset's offices do); a two-part address that names a real seat is read as one first, as it always was: `-Model` (a family or an id, stored as the id), `-Person`, `-Session`, `-Merges` and `-Space` (a team lead's seat only, a Space the toolkit knows) are the seat's; `-RoleName` and `-RoleTitle` are the position's, for every seat of it; an empty value takes the key away. **`-Merges` moves the merge** ([The merge: one seat](hub/org.md#the-merge-one-seat)): it sets `merges: true` on the seat and takes the key off every other seat of the same tree that has it, and the change line ends `(the merge moved from <seat>)`, naming each -- so one call brings a tree from none or two merging seats to exactly one; it is never refused for another seat holding the merge. `-Merges:$false` takes the flag off the seat. A stand-in covers the merge by the same move: `Staff -Seat merge-stand-in -Merges`, then `Staff -Seat vp-product -Merges` to give it back. Any write that leaves its tree with no merging seat or more than one prints `OrgChart`'s `Warning: <sentence>` on the line after its change line, `-WhatIf`'s included. **`-Portrait <id>`** chooses the seat's picture on the Org page, an id of `consts.json` `org.portraits` (the cast's people) or of `org.portraitCandidates` (characters offered while that list holds them), on a seat `consts.json` `org.portraitSeats` names -- today every seat ([a seat's portrait](hub/org.md#a-seats-portrait)); `-Portrait ''` takes it away, back to the seat's own default, on any seat (so a hand-written portrait the reader ignores can be removed). The owner's seat (the root's) takes `-Person` and `-Portrait` only. It prints `<position>.<seat>: <before> -> <after>`, the whole address however it was typed (each id quoted, `'x.y'.'z'`, where either holds a dot); a call that changes nothing writes nothing and exits 0. **`-Vacate`** empties the seat: it takes its `model` and `session` away and nothing else -- a `person`, the seat's Space, its own `roleTitle`, its merge and every other key stay, so a seat a person holds still reads staffed -- with the same change line, `-WhatIf` and `-IfMatch`; a seat with no model and no session writes nothing and exits 0; `-Vacate:$false` is `-Vacate` not given. `-IfMatch <sha256>` is the SHA-256 of `org.json`'s bytes as read (the route's `etag`): a file changed since is refused, `org.json changed since you read it; reload and try again.`, and nothing is written. Refused too, writing nothing: no `-Seat` value, nothing to change, `-Seat` with `-Preset` or `-Activate`, a seat-only switch without `-Seat`, a seat the tree does not have (listing its seats), a position's id alone where the position has several seats (`'<position>' is a position of <n> seats in the tree '<id>', so it does not say which. Its seats: ...`) or none (a pool), an address that starts with a dash and names no seat (stated like any unknown seat, never read as a switch), `-Vacate` on the owner's seat (`The owner's seat cannot be vacated: ...`), `-Vacate` with `-Model`, `-Person` or `-Session` (`-Vacate and -<switch> contradict each other: ...`) or beside `-Space`, `-RoleName`, `-RoleTitle`, `-Merges` or `-Portrait`, `-Model` or any switch but `-Person` and `-Portrait` on the owner's seat, `-Portrait` with an id that is not one of `org.portraits` (`-Portrait '<id>' is not a portrait this tool draws. Portraits: ...`) an id another seat of the tree reserves, staffed or vacant -- its own chosen portrait, or an executive seat's default face (`-Portrait '<id>' is taken: <seat>, the <title>'s seat, reserves it, and a portrait is one seat's own.`; `consts.json` `org.executivePortraits`; the id the seat already stores is a re-choice that writes nothing), and any `-Seat` or `-Preset` write -- a `-RoleName` included -- after which a portrait would be reserved by two or more seats and by more than before (`This would leave <n> seats of the tree '<id>' reserving the portrait '<face>': <seat> (<title>), <seat> (<title>) and <seat> (<title>), ...`; the hint names the seat that stores the face to give another portrait, or, for a face that comes with a role file, the position that already holds the role to give another, or the position not to give it), or an id on a seat the rule does not name (`-Portrait does not go on '<seat>', a <title>'s seat: in the tree '<id>', the seats that take one: owner.owner.`), an empty owner, `-Space` on a seat that is not a team lead's or naming a Space nobody declared, an `-IfMatch` that is not 64 hex digits, a role file in none of the role folders, a value holding a newline, a tab or another control character (naming the switch). `-IfMatch` with no `org.json` is refused as no file, not as a change. The change line shows the whole seat -- title (a seat's own `roleTitle` first), model and person, `[space]`, `(session)`, `· merges`, `· portrait: <id>`, `{role file}` with `-RoleName` -- so every field set shows. `-WhatIf` prints the file it would write and writes nothing. Never prompts; rides Team Agile like `OrgChart` |
| `Releases [-Space <slug>] [-Card <id>] [-CardsOnly] [-AsJson]` | `features.solitaireAgile` | Print which release each card shipped in, read from git: each release tag (`[v]<major>.<minor>.<patch>`, no prerelease) of the Space's clone on this machine (`spaceCheckouts.<slug>.path` first, the one checkout resolver), newest version first, with its day, its changelog entry count (the dash lines of its `## [x.y.z]` section of `CHANGELOG.md` at the tag, or `no CHANGELOG.md at <tag>`) and its cards by what was planned for it -- `Planned and shipped`, `Planned and carried forward` (each with its state) and `Shipped without being planned`, each with its count and only where it has a card, from the cards' release lines as they stand (a card carried into it marked `Carried from <tag>`; where every card planned for it is in no group, `Every card planned for <tag> shipped in an earlier release.` or `... was archived with nothing to ship.`; a release no card was planned for keeps the one flat list, no heading and no sentence, its rows in `unplanned`), under `Theme: <theme>` where the order file titled with its tag names one -- then its checkpoints -- each `-rc` tag (`v<major>.<minor>.<patch>-rc.<n>`, never a release) of its own version (one with no release of its own goes to its plan, next or later, else the lowest release above it, else the release in progress), `Checkpoint <tag>  <day>  <n> cards` with the cards first shipped at it that the release shipped under it -- then its notes, `Release notes`, that section's entries under `Added`, `Changed`, `Removed` and `Fixed`, then under `GitHub milestones` each one reached in its window -- every issue closed, the last after the release before it in time was cut and by its own tag, where a lightweight tag ends at the last second of the day its `CHANGELOG.md` heading dates the release (in its commit's own offset), capped at the next release's moment and never before its own commit, else at its commit -- with `-- reached <day>` (read through `gh`, never written, the repository's milestones listed once for the whole read; when the tracker was not read, no release says so, but one sentence under the releases does, `The GitHub milestones the releases reached were not read.`, with gh's words on the next line); before them, first each plan after the next release, the furthest first, `<tag>  Planned` with its theme, `n of m cards done`, its cards in order, its GitHub milestones and its own checkpoints (no dates; nothing carried unless it is the lowest ordinary plan in progress), then one line for the release in progress (`Unreleased`: the commits since the newest tag -- of its own `major.minor` line where the release in progress is a maintenance plan -- on the clone's local default branch -- `origin/HEAD`'s, else `main`, else `master` -- and the entries waiting in `changelog.d/` and under `## [Unreleased]` there, counted by their dash lines as a shipped release's are -- the whole branch with no tag; one sentence and no counts when the branch is behind that tag, a sentence and no count for a read that fails, `no local main or master branch in this clone` with neither; named for its plan's tag where a release's order file is titled with one, `v<major>.<minor>.<patch>` -- the lowest plan not passed (no release tag of its own major at or above it, and none in the next major; a plan marked `**Maintenance:** yes` is judged on its own line) -- with the plan's theme, `n of m cards done` and its cards in order, each with its state, the cards a cut tag did not contain first -- into the lowest ordinary plan in progress, never a plan marked `**Maintenance:** yes` -- marked `Carried from <tag>`, and with no plan the sentence that says how to start one; where the plan's order file names GitHub milestones (`**GitHub milestone:** <title>`, one line each, written by hand), their issues, open and closed, in the same list -- `#<n>`, `Open` or `Closed`, a row a milestone brought followed by its title (`-- Sprint 4`), an issue a card is joined to on its id shown once as the card with that and `-- release line` (`-- release line <tag>` where the card's line names another release, which then is not counted in the progress), a card held by its release line alone with nothing after it -- then under `GitHub milestones` each one's `n of m issues closed` (or `No GitHub milestone titled <title> in <repo>.`), read through `gh` and never written, and one sentence instead when the tracker was not read, `The GitHub milestones this plan wraps were not read, so only its cards show.`, with gh's words on the line under it; under that first line the version it suggests, `Suggested version: v1.3.0 (minor, from 2 added entries)` -- the newest release tag bumped by the largest kind waiting in `changelog.d/`, removed major, added minor, changed or fixed patch, a suggestion only; entries written by hand under `## [Unreleased]` are listed in the notes but not counted toward it, on purpose, a hand-written breaking or removed entry being the owner's to weigh -- or `No suggested version: ...` with why; where the release in progress is a maintenance plan (`**Maintenance:** yes`) it suggests patch releases only, the next patch after the newest tag on its own `major.minor` line (`x.y.0` where the line has none, even with no release tag at all), and where the entries waiting would call for more, `Suggested version: v1.7.1 (patch, from 1 added entry; a maintenance line takes patch releases only)`, its commits counted from the newest tag of that line, else from the newest tag below the plan, else from the start of the branch; then the checkpoints cut since the newest tag, then the waiting entries themselves, `Release notes so far`, under `Added`, `Changed`, `Removed` and `Fixed`), then the cards not in a release yet, the cards whose commits are not in this clone (`Commits not in this clone`) and the cards with no commit bullet (`No commit`) -- never dropped. The hashes that stand for a card are `Land`'s `squash-merged to` bullets when the clone has any, else the card's other bullets the clone has; each is in its earliest release, and the card shipped in the latest of those (a card ships when its last commit ships). A card is its folder and its file, so a fresh card in `current/` beside an archived round of its name is two. Local tags only, never a fetch; the output always says the tags may be behind the remote and when the clone last fetched (its `FETCH_HEAD`). `-Card <id>` prints one card's line, the card read from `current/`, `backlog/` or `archive/` (`Shipped in v1.7.0`, `Not in a release yet`, `Commits not in this clone`, `No commit`); `-Card` and `-CardsOnly` (`-Card` is what the agent passes for a card page's line) ask `gh` nothing, so no milestone is read; `-AsJson` prints what `GET /api/ritual/releases` serves, each tag with its GitHub Release `url`, `entries`, `notes` and `checkpoints` (`tag`, `date`, `cards`), its groups `plannedShipped`, `carried` and `unplanned` (plan card rows; where no card was planned for it the first two `null` and `unplanned` every card it shipped) and `plannedLine`, its plan's `theme`, and its `milestones` (with `reachedAt` and `reachedLine`), `milestonesLine` and `milestonesWhy`, `later`, the plans after the next release (each its `tag` and the plan's fields), and `next`, the release in progress, with its compare `url`, its `notes`, its `checkpoints`, its `suggested` version (`version`, `bump`, `counts` by kind, `line`), and its plan (`tag`, `theme`, `planFile`, `planLine`, `cards` -- each with `kind`, `issue`, `url` and `sources` --, `done`, `total`, `progressLine`, `milestones`, `milestonesLine`, `milestonesWhy`). No clone here (naming the key), a clone with no release tags and a Space not on GitHub are each a sentence and exit 0; an undeclared `-Space` and a `-Card` that names no card are refused, exit 2. A release whose commits could not be read (its range read failed) is read by its tag name alone and named in a sentence under the header; when the clone could not be asked about some cards' hashes, a second sentence says those cards are not recognised as shipped. `-AsJson` carries the sentences as `releasesReason`. Writes nothing ([Releases](modules/solitaire-agile.md#releases-what-shipped-read-from-git)) |

> **`SendTeams` posts to a real webhook.** Use `-WhatIf` first: every gate runs, the markdown is
> formatted, and the would-be payload comes back unsent. See
> [Communication](modules/README.md#communication) for the two gates and where the URL lives.

### Tests

| Command | Does |
| --- | --- |
| `Test [-Half cli\|agent\|web] [-Fast] [-Isolated] [-Keep]` | Run the three halves -- the agent's `pytest`, the CLI runner, the web UI's `npm test` -- in that order, then one summary (per half its counts and time) and one verdict. A half that cannot run is skipped with its reason and the verdict names it SKIPPED, not passed. `-Half` runs one; `-Fast` is the CLI runner's `-Fast`. Exit 0 when every half that ran passed, exit 2 when one failed or none ran. Prints expected (`docs/TEST-COUNTS.md`, as of the last release) vs actual per half as information, ends a full run with the block a release writes that page from ([Testing](TESTING.md), "The counts"), and writes all three halves into `test-summary.<machine>.json`, in the machine's test-history folder whichever checkout ran ([Testing, "Where the record lives"](TESTING.md#where-the-record-lives)). `-Isolated` (macOS only) runs the same halves with a home, temp folder, PowerShell caches and test history of their own, in a fresh folder under `/tmp`, so two runs can start at once, and removes the folder after; `-Keep` leaves it and prints its path. On another platform `-Isolated` is refused, and `-Keep` without `-Isolated` is refused everywhere, exit 2 ([Testing, "Two runs at once: -Isolated"](TESTING.md#two-runs-at-once--isolated)) |
| `TestToolkit` | Run every suite (`-List` to enumerate, `-<Suite>` to run one, including `-Portability`) |
| `TestCompat` | PowerShell 5.1 compatibility suite only |
| `TestMenu` | Menu system suite only |
| `TestSync` | `Sync` auto-commit / pre-commit hook suite only |

The Portability suite -- "could a stranger clone and use this", see [Contributing](CONTRIBUTING.md) --
runs inside `TestToolkit`, is listed by `TestToolkit -List`, and can be selected alone like every
other suite: `tkTestToolkit -Portability`. The suites themselves, their counts and the other three
runners are [Testing](TESTING.md).

`tkTestToolkit -Help` renders its **usage from `config.default.json`**, through the same
`Show-ConfigHelp` renderer `tkWeb` and `tkAgent` use, and generates its **suite list from the suite
table** -- the one thing config cannot hold, because adding a suite is a code change in the runner.
No `-Help` in the package is hand-written: a hand-written one is how the runner's help once named the
**legacy system's** runner and offered switches that matched no suite.

---

## Tiers: what works without ADO

The toolkit degrades by capability rather than failing:

| Tier | Means | Available |
| --- | --- | --- |
| 1 | the board's tracker tool present, authenticated, the tracker reachable | Everything |
| 2 | Repo + git, no tracker | `NewPrompt -Title`, `Archive`, `Billable`, `Daily`, `Cover`, `Status`, `Sync`, `Menu`, `Log`, `Env`, tests |
| 3 | Repo or git missing | `Menu`, tests |

**Which tool tier 1 means follows the board's address**
(`Scripts/Resolve-Tracker.ps1`; the rule is [Configuration](CONFIGURATION.md), "The `org` address also decides the TRACKER"): on an Azure DevOps
board it is `az`, signed in, with ADO answering; on a GitHub board
it is `gh`, signed in (`gh auth login`), with GitHub answering, and `Env`'s rows, `Setup`'s checks
and the tier sentences all say gh and GitHub there. A local board has no tracker and no tool to
miss.

Tracker commands check tier **once**, before running, and say what is unavailable and why -- never a
silent empty result, never a raw API error.

**The tier is worked out on first need, never at import.** Importing the module calls neither `gh`
nor `az`, so a program that loads it for one function opens no connection, and an offline machine
does not wait. The first verb that needs the tier -- a tracker verb, `Dashboard`, or `Menu`, which
marks what the tier rules out -- runs the probe once, quietly, and the session keeps the answer
until a Space switch or a re-read config clears it; `Env` makes the live check every time it runs.
A bridge child (`TOOLKIT_QUIET_STARTUP`) works the same way, so its first verb gets the same answer
a terminal would. The line an import prints says only what is known without the network: `[!]
Minimal mode` when the hub or git is missing, and `[*] '<space>' is active but gh is not installed`
(or `az`) when an active Space's tool is not on the PATH. Otherwise it says nothing.

**The invariant:** a Tier-2 machine still produces and maintains prompt files. Losing the tracker
degrades the workflow; it must not break the discipline.

### Creating a card with no ADO

`NewPrompt` has two forms and only the first one needs a board:

```powershell
tkNewPrompt 113                                        # Tier 1: read card 113, assign it, scaffold
tkNewPrompt -Title "Timeout on large files" -Type Bug  # Tier 2: scaffold from nothing, no az call
```

`-Title` is what makes it offline. Nothing about the resulting file is second class: it is built by
the same code, in the same shape, with the same house-style filename and branch
(`K7M2-timeout-on-large-files.prompt.md`, `you/K7M2-timeout-on-large-files`), and `Status` lists it under
**Backlog** the moment it lands (**Active** with `-Now`). `ThreadHash`, `Archive` and the rest work on it
unchanged -- the first `ThreadHash` pulls it into `current/`.

- **`-Type`** is `Task` (the default), `Bug`, `User Story` (or `UserStory`), `Feature`, **`Spike`**,
  **`Meeting`**, or any key a team has added to `workItemTypes`. An unknown one is refused by name
  and the known ones listed. A **Spike** is work that ends in a finding, not in code -- a proof of
  concept, a design, a question: its card has Question, Findings, Recommendation and "Done when", and
  no Described Changes or Implementation Details, because there may be no pull request at all. A
  **Meeting** is one you attended -- it took time, it is billable, it is on Daily -- with When,
  Where, Who, Purpose, Notes, Outcomes and Follow-ups; a meeting you run is the Meeting Agenda
  Planner's, under `manager/`.
- **`-Description <text>`** fills `## Context` (a Task) or `## Summary` (everything else) with that
  text -- the same slot an ADO-linked card fills from the work item's own description. Multi-line is
  kept, as a quoted string already carries embedded newlines. Omitted, the card reads `(TBD)` there
  exactly as it always has.
- **`-Date YYYY-MM-DD`** sets `**Created:**` to the day the work WAS -- a meeting attended yesterday
  -- so Daily lands the card on that day rather than on the day the card was typed. Daily also reads
  a person's `**Started:**` and `**Review:**` lines the way it reads git's days.
- **The id.** A card with no work item gets a **short random id of its own: four characters, at least
  one letter and one digit, no look-alike characters** (no `0 O 1 I L B 8 S 5 Z`) -- `K7M2`. Never all
  digits, so it can never be mistaken for a work item number; never all letters, so never for a type
  prefix. It is unique across the org's `current/` and `archive/`, and it is RANDOM, not a counter: a
  counter collides with a real work item number sooner or later, and two machines generate the same
  one before a sync. The file is house style with the id in it: `Spike-K7M2-...`, `US-K7M2-...`,
  `TaskK7M2-...`, bare `K7M2-...` for a Bug; the branch is `{user}/K7M2-{slug}`. A card that carries a
  number keeps it. **`-Id`** takes a work item number you already know, or a lettered id of your own,
  and is validated: `-Id TASK` is refused. `NewPrompt K7M2` with no `-Title` returns that card if it
  is in `current/`, and is otherwise a stated refusal: a lettered id is not a work item, so there is
  nothing to fetch.
- **What a card is, and what an id is.** "Card" is the house-style filename and only that: an
  optional type prefix from `workItemTypes`, the id, then the dash that starts the slug (`140-`,
  `Task139-`, `US-142-`, and the same with an `-rN` re-archive suffix). **An id is a work item
  number, or four characters with at least one letter and one digit (`K7M2`)**; its shape is
  `regex.cardId` in `consts.json`, read by all three halves. Every verb reads an id with the **same**
  rule, from the same file (`Scripts/Resolve-CardName.ps1`): `tkArchive 39` matches the card whose id
  **is** 39 and never `Task139-...`, and `tkArchive k7m2` -- typed in any case -- matches
  `TaskK7M2-...` and never a card that merely mentions K7M2. `CloseItem` and `NewPR`, and the branch
  resolver `ThreadHash` and `NewPR` share, read ids through that one file too; the first two act on a
  NUMBER only, because only a work item has a board to move.
  A dated file such as the `2026-05-14-PR141415.prompt.md` the PR-comment flow writes into
  `archive/`, or a slug that merely contains a year, is not a card -- reading the first run of digits
  in any name would take a date for an id.
- **A card's full path is that card, whichever Space is active.** `Move`, `Plan`, `Tag`, `Billable`, `Cover`
  and `Archive` -- the verbs whose usage says `<id|file>` -- also take a path to the card file
  (absolute, or relative to where you stand), and act on that file in the Space its path names:
  `tkMove <hub>/<space>/backlog/TaskK7M2-....prompt.md -To Active` works with any other Space active,
  and the card moves between that Space's `backlog/`, `current/` and `archive/`, never the active
  one's. Before this the folders of the active Space were the only ones searched, and the same
  command was refused with `No card matching '<path>'`. A path counts only when it carries a
  directory separator, names a file that exists, and sits in a folder of the kind the verb reads
  (`Move` reads `current/` and `backlog/`, so a path into `archive/` is still refused) **inside the
  hub** -- under the resolved `promptsRoot`, compared whole folder by whole folder (so
  `<hub>-other/` is not inside `<hub>/`), ignoring case on Windows only. A folder elsewhere on disk
  that happens to be called `current/` or `backlog/` is not a Space's, and a path into one is refused
  with `No card matching` like any other: `Archive` never moves or stages a file the hub does not
  hold. Nothing else
  is loosened: an id is still read as an id in the active Space only, a bare filename or partial
  name is matched exactly as before, and a partial name still refuses a non-interactive caller.
  `ThreadHash`, `NewPR` and `PublishPR` already took a path. The other card verbs (`StartWork`,
  `Route`, `Reminders`) still read the active Space: set `P20_ACTIVE_SPACE` for the shell to act in another one.
  So does `Land`, whose `<id|file>` is a filename and never a path: it closes an issue on the active
  Space's tracker, so a path is refused. `Plan` takes a path, and keeps a release's order by the
  tracker of the card's own Space, the Space it writes the order beside.
- The fields a card would have got from ADO say so: `**Sprint:** (not linked)` and
  `**ADO Link:** (not linked -- created offline with -Title)`. Fill them in by hand if the work
  later gets a card; nothing reconciles them for you.
- `-AssignTo`, `-ReadOnly` and `-Force` are about the board. Passing them with `-Title` prints a
  line saying they were ignored.

**A card's links back into the package are refreshed, not frozen.** A card carries two: the
`> Template:` line, and the `ado-comments workflow` line `GetPRComments` appends. Both are relative
paths from the card to a file that ships with the Toolkit. The hub need not contain the package
([Configuration](CONFIGURATION.md)), the hub is synced across machines whose clones sit in different
places, and folders get reorganised -- so a path computed once at write time is wrong on the next
machine, with no warning and no fix but counting `../` by hand.

`Scripts/Repair-CardLinks.ps1` is the one place that knows which links a card has: it **builds**
both lines (so `NewPrompt` and `GetPRComments` cannot write them two ways) and **rewrites** them
from wherever the card sits now. `Archive` refreshes the card it moves, and `Sync` refreshes
**every declared org's** `current/` and `archive/` after a pull and before the push -- so the machine
that pulls a move is the machine that publishes the repair. `tkArchive -Relink` does the same whole
hub at once, for a reorganisation that never goes through `Sync`. Both walk every org the hub and the
config declare (`Get-P20CardFolders`), not only the active one, so an org nobody switches to -- an
archived one -- is repaired too. A line the repair does not recognise as its own (a hand edit that added text after the link) is left
exactly as it is. So is a link that already reaches the same file in **another checkout** of the
Toolkit: run from a second, temporary checkout (a git worktree made to try a branch), `Sync` and
`Archive` leave the hub's links pointing where they did, rather than aiming every card at a folder
that is about to be removed. A copy counts as a checkout when it holds the module manifest, so a
`templates/` folder inside a hub (the old single-repo layout) is still moved onto the package. A link
that reaches nothing is rebuilt from the package that is running, and so is one that reaches that
package's own file by a roundabout path. `tkArchive -Relink` rebuilds every link from the running
package whatever it reaches: it is how a hub is aimed at a new checkout while the old one is still there. The pass is idempotent and does not write an
unchanged card, so it produces no diff and no line-ending churn. When the package cannot be found
at all, the line carries the file's **name and no link** -- a `../../templates/` guess is the
legacy single-repo layout and is wrong for every toolkit hub. The same holds when the hub and the
package are on different drives, or the hub is on a network share: no relative path exists there,
and `Resolve-Path -Relative` would answer with the absolute one (Windows PowerShell 5.1 spells it
`.\C:\...`), so the builder returns its `-Fallback` and the card keeps the name, never a machine
path. A card that already holds a drive-letter, share or leading-slash path in either line is
rewritten to the same form by the repair, and a second pass changes nothing.

For the same reason a card writes `{cliPrefix}`, not the prefix registered on the machine that
wrote it: the prefix is config, and a card that spelled out one machine's prefix would tell the next
reader to run commands that may not exist on theirs.

**The `templates/` folder is reference, not the generator.** A generated card *links* to
`templates/<Type>.template.md` and the body is built in `Scripts/New-PromptFromWorkItem.ps1`, which
is why both forms cannot drift apart. If you do scaffold one by hand from a template, these are the
placeholders in the files: `{ID}`, `{Title}` and `{branch-name}` everywhere;
`{parent-id}` and `{parent-ado-url}` on `Task.template.md`; `{emoji}`, `{cliPrefix}`, `{username}`
and `{slug}` on `UserStory.template.md` (the emoji is the large-story marker the generator adds at
5+ points, and the rest are inside a comment describing the branch shape). Put the result in
`{promptsRoot}/{promptsFolder}/current/` and `Status` will pick it up -- but `NewPrompt -Title` is
the supported path and fills all of them.

---

## Errors

Commands fail with a stated reason and a hint, not a stack trace:

**One refusal, one block.** A command that refuses says why **once**. The exit code is what carries
that across the boundary between a script and the wrapper that ran it:

| Exit code | Means | What the wrapper adds |
| --- | --- | --- |
| `0` | it worked | nothing; one `CMD` line in the log |
| `2` | a **stated refusal** -- the script has already printed its own `Error:`/`Hint:` block | **nothing.** The log records the stated reason, not "exit code 2", and `$LASTEXITCODE` stays `2` so a script that checks it sees the failure |
| any other non-zero | a failure that said nothing | the generic `Error: exit code <n>` block and the hint that points at `tkLog -Errors` |
| none -- the script ended **without an `exit`**, with a non-zero `$LASTEXITCODE` left by a native call it tolerated | a success, not a failure: only an `exit` with a non-zero code is a verdict | nothing printed. The wrapper resets `$LASTEXITCODE` to `0`, writes a `WARN` line to the log naming the script and the leftover code (`tkLog -Type WARN`), then the one `CMD` line |
| none -- the script **threw** | a terminating error the script did not catch | one `Error:` block with the error's own message and the same hint, and `$LASTEXITCODE = 2`: the wrapper has stated it now. Left at `0`, it once let `tkNewSpace` print an error and report success |

Through the agent (`TOOLKIT_QUIET_STARTUP`), every row but the first is `status: error` with the
sentence: a stated refusal, a silent non-zero exit and a throw are each re-raised after the block. A stated
refusal is raised with the error id `consts.json` `bridge.refusalErrorId`, and `bridge.ps1` exits with
`bridge.refusalExitCode` for it (a throw is exit 1; its own pre-flight failures are 2 and 127), which is how the agent
tells a refusal (a caller's to fix, 400) from a failure (500).

`tkArchive` on a name that matches nothing, `tkNewGrowth` without the `-DueDate` a training needs,
`tkNewPrompt -Type` on a type that does not exist -- each exits `2` and prints one block, never the
readable sentence followed by a generic `Error: exit code 1` that says less than the line above it.

A refusal is a failure the caller can see. `tkArchive does-not-exist` leaves `$LASTEXITCODE = 2`,
and through the agent it is `status: error` with the stated sentence -- never `success`.

The same holds when a verb is typed from a script the module itself launched (`& (Get-Module utilities) { & ./probe.ps1 }`):
the guard and a wrapper's own refusal read the code `2` from one function, `Get-P20StatedRefusalExitCode`
(`Scripts/Invoke-CommandScript.ps1`), not from a `$script:` variable, which such a script would read as empty --
leaving `$LASTEXITCODE` blank after a wrapper refusal and printing a second `Error: exit code 2` block after a
script's own. `tkTestToolkit -Environment` drives a refusing verb in both call shapes.

**A script that tolerates a failed `git`, `gh` or `az` call resets the code straight after it, and the wrapper backs that up.**
The wrapper reads `$?` on the statement right after it runs the script, before it reads the code. `$?` is false when the
script ran `exit <n>` with a non-zero `n` itself (inside a function and under `[CmdletBinding()]` too), so a clean `$?`
with a non-zero `$LASTEXITCODE` is a leftover from a tolerated native call: it is treated as success, the code is reset
and a `WARN` line names the script and the code (`tkLog -Type WARN`). Before this, such a leftover was read as a silent
failure, `Error: exit code 1` printed after the work succeeded and, through the agent, `status: error`.

The per-script reset stays the rule all the same: a script that tolerates a native failure sets
`$global:LASTEXITCODE = 0` right after the call, with a line saying why, which keeps the log free of `WARN` lines. A call
whose failure the script refuses on does not: that path ends in `exit 2`. The repository-visibility read
(`Get-P20RepoVisibility`, behind the one line a write to a public repository prints) does it for its callers, because a
failed read is an answer there -- `unknown` -- and no caller reads the tool's code after it.

**One limit: a script that runs another script and means its code passes it on.** `$?` stays true when the code came
from a child script run with `& child.ps1`, or from a dot-sourced file whose top level ran `exit`, because it is the
outer script that finished cleanly. A script that delegates this way and means the child's verdict ends with
`exit $LASTEXITCODE`, or checks the code; otherwise the guard reads the code as a leftover and reports success.

**A number a person types is checked by the wrapper, with one stated refusal.** A `[int]` or `[long]`
parameter handed `abc` fails at parameter binding, which a function cannot catch: the shell would get one raw
"Cannot process argument transformation" line, nothing logged, and `$LASTEXITCODE` still `0`; through the
agent, .NET's own message. So a wrapper takes a number as a `[string]`, and `Resolve-P20NumberArguments`
(`Scripts/Invoke-CommandScript.ps1`) checks it as the wrapper's first statement, with PowerShell's own
conversion -- a value that bound before (`' 5 '`, `0x10`, `+5`, `3.5`, which rounds) binds the same -- and hands
the script the typed value it always had. A value that is not a number, or is past the type's range, is one
block, logged `ERR`, with `$LASTEXITCODE = 2` and, through the agent, `status: error` with the sentence:

```text
Error: 'abc' is not an item number.
Hint:  -Parent takes a whole number -- for example -Parent 123.
```

The hint names a bound (`of 1 or more`, `of 0 or more`) only where the script already refuses below it, and the
script's own refusal stays the script's. This covers `CloseItem` and `EditItem` `<Id>`, the pull request number of
`AddPRReview`, `GetPRComments`, `ReplyPR` and `LogPeerReview`, `ReplyPR`'s `<ThreadId>` and `-Comment`, `Land -Pr`,
`Log -Days` and `-Count`, `Agent -Port`, and `NewItem -Parent`, `-Priority` and `-Points`; a typed number on a
command wrapper is a failure of `Test-Portability`'s Clause 26.

`Agent -Port` is the one row with a range of its own: a whole number outside 1 to 65535 -- `0`, a negative
number, `70000` -- is refused at the start, not when the agent tries to listen. An empty or blank `-Port` still means the configured port. The verb quotes
what was typed; the script, run directly, states the same refusal but quotes the number as it was bound
(`-Port 0x10000` reads `'65536'`):

```text
Error: '70000' is not a port.
Hint:  -Port takes a whole number from 1 to 65535 -- for example -Port 4100.
```

The same range holds for the port in configuration. `Config -Set web.agentPort=<n>` refuses a number outside 1 to 65535
(`web.agentPort is a whole number from 1 to 65535 -- got '70000'.`), `0` included, and writes nothing. A file that already holds a
bad value still loads -- the module imports -- and `Agent` (and `Web`, which resolves the same port for its proxies) with no `-Port`
refuses when a mode needs the port, naming the key and the value it read, with the configured prefix in the hint: a negative number,
one above 65535, or anything that is not a whole number. A `0` already in a file is read as unset, as it always was: the shipped
default stands. `-Stop` never needs the port -- it ends the agent the PID file names, so a bad configured port cannot leave one
running. `SendTeams` refuses such a value the same way -- `Agent`'s sentence and hint, exit 2, before gate 2 and before any request, `-WhatIf` included -- while the inventory (`Menu -All`, `Env`) shows the Web UI row as `off` with that same sentence instead of refusing, and the help -- `Agent -Help`, `Web -Help` and the script-rendered ones alike, all read through one rule -- says so: the Agent switch line reads `'abc' is not a port, so tkAgent will not start until one is set`, the Agent URLs note is labelled `URLs (default port):`, and Web's health URL ends `(default port; 'abc' is not a port)`. A port, or no value, keeps `(<port> as configured)` and `URLs:`. Reading such a value at import prints nothing: no error, no warning. A port that is nowhere in configuration is still `web.agentPort is not set in config.default.json or config.local.json`.

```text
Error: web.agentPort is 70000, which is not a port.
Hint:  Set a whole number from 1 to 65535 -- for example tkConfig -Set web.agentPort=4100.
```

**A message or a hint may run to several lines.** The block has one `Error:` label and one `Hint:`
label. A message of several lines prints its first line after `Error:` -- the sentence -- and each
further line, the cause, indented under it, aligned with the text; a hint of several lines prints
the same way under `Hint:`, so a next step with an address and an alternative still reads as one
hint. A one-line message or hint prints as it always has. The stated reason -- the log's `ERR`
line, and the sentence a non-interactive caller is handed -- is the message's first line, never the
cause under it. That holds for a refusal the wrapper states itself as for one a script states, and a message whose first line is empty is stated as `<verb> refused the request.`

**A script run on its own refuses the same way.** A script in `Scripts/` can be run with no module
loaded (`pwsh -File Scripts/<name>.ps1`, a test, a `-Help` before the first import). It then takes
`Get-CliPrefix` and `Write-CliError` from `Scripts/Initialize-CliFallbacks.ps1`, which it dot-sources
at the top and which defines each one only when the module has not: the same `Error:`/`Hint:` block,
the same exit 2, and the stated reason recorded in `$global:P20StatedError` as the module records it.
That file is the one copy; `Tests/Test-Portability.ps1` refuses a script that carries its own.

**A verb is two `param()` blocks, and they are held in step by a test.** The wrapper in
`utilities.psm1` owns the alias and forwards `$PSBoundParameters`; the script in `Scripts/` does the
work. A switch the wrapper does not declare is rejected by the **binder**, before the script runs --
and a binding error sets no `$LASTEXITCODE`, so the failed call reports **success** with nothing
started -- a switch in the help and not in the wrapper does exactly that.
So a switch goes in three places: the script's `param()`, the wrapper's, and the verb's `usage` in
`config.default.json`. `tkTestToolkit -Menu` checks every script-backed verb in every direction --
usage to wrapper, wrapper to script, and script to usage and wrapper (`-Help` excepted: the wrapper
answers it and returns; composition parameters nobody types are named per verb in the test). Add a
switch to a script and its help, and that suite tells you the wrapper is missing it.

| Condition | Message |
| --- | --- |
| Work item not found, or not fetchable | `Could not fetch work item <id>.` -- check the id and that `az` is signed in to this org; what ADO said is in the `Hint:`. Like every refusal in `CloseItem` and `NewItem`, it exits 2 |
| Not authenticated | `Failed to get ADO access token.` with the hint `Run 'az login' first.` and what `az` said -- every verb that calls the Azure DevOps API, before any call is made; exit 2. `az` exiting non-zero is this refusal even when it printed something, and so is `az` printing no token. One helper, `Scripts/Get-AdoToken.ps1`, asks every time (`NewPrompt <id>` words its own sentence, about the comments it could not read) |
| Sign-in refused | `Azure DevOps refused the sign-in (<code>) for <what was asked>.`, then, when the service said one, `It said: <its sentence>`. `<code>` is `TF400813` or `AADSTS<digits>` when the answer quotes one, else `HTTP 401`, or `the sign-in page` (with its status when it is a redirect or a 203) when Azure DevOps answered with its sign-in page instead of JSON. The hint: `Sign in again with 'az login --allow-no-subscriptions'. If the Space names a tenant, check spaces.<slug>.tenant (AADSTS50020 means the account is not in that directory). A personal Microsoft account in a directory-backed organization needs a personal access token: run 'az devops login --organization <org>'. See docs/modules/ado.md, "Signing in with a personal Microsoft account".` Every Azure DevOps REST call a verb makes goes through one rule (`Invoke-P20AdoRest`, `Scripts/Get-AdoToken.ps1`), so such an answer is never read as an empty one -- `GetPRComments` never says `out of 0 total` for it; exit 2. After `NewPR` has opened the pull request, a refusal on its later steps is a warning on that step, and the card still gets its `PR URL:` line. A token request `az` answers with an `AADSTS<digits>` code reads `Failed to get ADO access token: the sign-in was refused (<code>).` with the same hint and what `az` said The verbs that read through `az` rather than the REST API -- `MyWork`, `MyPRs`, `EditItem`, `Land` and `NewPrompt <id>` -- say the same sentence with `az said: <its words>` in place of `It said:`, when what `az` printed quotes a refusal by `Env`'s rule (a code, a 401 said as a status, the sign-in page), and the same hint; exit 2. An `az` failure that quotes none reads as it always did |
| Pull request not found, on Azure DevOps | `PR #<id> not found in <org>.` when the org-wide lookup answers 404, or `PR #<id> not found in <project>/<repository>.` when the threads read does, with the hint `Check the PR number, or name where it lives: {prefix}GetPRComments <id> -Project <project> -Repository <repository>.`; the usage log's `ERR` line carries the sentence; exit 2 (`GetPRComments`) |
| Access denied | `Access denied (HTTP 403) by Azure DevOps`, then the fix: `az login`, and if that is not enough, sign in to the org once in a browser (or `az devops login --organization <org>`). Said for a 403 by `GetPRComments` and `AddPRReview`; a 401 is a refused sign-in, above; exit 2. When `GetPRComments` searches for a branch's pull request and every project refuses, the error is `Could not query PRs - access denied for branch '<branch>'.` with the `Access denied (HTTP 403)` cause on the line under it, and the fix is its `Hint:`, a line each for `Run 'az login'`, the org and `az devops login`; the usage log's `ERR` line carries the sentence alone |
| Tier too low | `<command> needs ADO (Tier 1); currently Tier <n>.` -- on a GitHub board the sentence says `needs GitHub` and the hint names `gh` (`gh auth login`); either way the hint says why (the org is `local`, the tool is not signed in, the tracker did not answer); exit 2, so the bridge reports it as an error. `-Help` answers on any tier |
| Branch matches no prompt file | `No prompt file matches branch '<branch>'.` -- the hint names the folder it looked in; `-File` names the card |
| Branch matches several | `Branch '<branch>' matches <n> prompt files.` -- the candidates are listed; `-File` picks one. Never the first of them |
| Prompt file already exists | Not an error. `[=] Card <id> is already in <folder>/ -- nothing was written, and ADO was not contacted.`, naming `current/` or `backlog/`, whichever holds the card, then the card's path, exit 0. There is no switch that overwrites: move or delete the file to start it over |
| Archiving with no argument | `no card given.` -- pass the card's ID, or `tkArchive -List` |
| A card id that names its repository | On a GitHub Space, `<repo>#<n>` or `<owner>/<repo>#<n>` is an id in every verb that takes one: the card whose `**ADO Link:**` issue URL names that repository (ignoring case), never a partial name. A bare number that matches more than one card is refused, exit 2: `'<id>' matches <n> cards: <file> (<owner/repo>), <file> (no repository).` with the hint `Name the repository: <cmd> <repo>#<n>, where <repo> is one of: a, b.` (`<cmd>` is the verb with its prefix). A repository the Space does not read, in every verb that takes an id (`NewPrompt`, `Archive`, `Move`, `Plan`, `Tag`, `ThreadHash`, `Billable`, `Cover`, `Land`, `NewItem -FromCard`, `NewPR`, `PublishPR`, `StartWork`, `Route`, `Releases -Card`): `'<arg>' names a repository this Space does not read.` with the same hint, exit 2, nothing read or written. On Azure DevOps and on a local Space `x#12` is not an id |
| Archiving an ID no card carries | `No card with id '<id>' in current/ or backlog/.` -- an argument with the shape of an ID (`141`, `k7m2`) is an ID, not a partial name. Only when it is in none of `current/`, `backlog/` and `archive/`: an archived one is success |
| Archiving a name that matches nothing | `No file matching '<name>' found in current/ or backlog/.` -- `tkArchive -List` shows the candidates |
| Archiving a name that matches several | `'<name>' matches <n> files in current/ and backlog/.` -- be more specific |
| Archiving a partial name through the bridge | `'<name>' is not a card in current/ or backlog/; it matches '<file>' only by partial name.` -- pass the ID or the full filename |
| Hub not found | `Hub not found: '<root>' -- is the drive connected? promptsRoot in config.local.json` -- said once at import, and by every verb that reads the hub |
| `OrgChart` with no hub configured | `No hub is configured, so there is no org.json to read.` -- the hint names `Config -Set promptsRoot=<folder>` and the file; exit 2 |
| `OrgChart` with no org file | `There is no org.json in the hub: <path> would hold the org chart.` -- the hint says to create it at the hub root, beside `hub.json`, and points at [the file's document](hub/org.md) and `samples/hub/org.json` to copy; `Staff -Preset S\|M\|L` starts one; exit 2 |
| `OrgChart` on an invalid org file | `<path>: <one sentence>` -- a repeated id, a `reportsTo` that names no position, a loop, no root or several, an unknown `activeTree`, a `prompt` that is not in the agentic folder, an unknown `-Tree`, and the rest of [what is checked](hub/org.md#what-is-checked); the hint says to fix the file and run it again; exit 2. A key the tool does not read is a warning and the chart still prints |
| `Releases` with no clone of the Space's repository here | `No release can be read here: <why the checkout resolver found none>.` and `Name the clone with {prefix}Config -Set spaceCheckouts.<slug>.path=<the folder of your clone>.` -- a sentence, exit 0, not an error |
| `Releases -Card` naming no card | `No card <id> in <Space>'s current/, backlog/ or archive/.` -- the hint says an id is never a partial name; exit 2 |
| A hub folder or file that is a link leading out of the hub | `<path> is a link that leads out of the hub; not followed.` -- a warning where a verb reads (`Status`, `Dashboard`, `Backlog`, `Reminders`, `MeetingAgenda`'s and `NewMeeting`'s sessions, `NewGrowth -Close`'s item, `Standup`'s reminders (a reminder linked out of the hub is left out without a warning, since every Standup read lists them; `Reminders` names it), the cards `NewPrompt` checks `current/` for and `GetPRComments` matches by linked issue or pull request, the cards `RetireSpace`, `RemoveSpace` and `NewSpace` count, the card `ReplyPR` on Azure DevOps matches by its PR URL line and the one `CloseItem` auto-detects with no id (each then not found, naming the link), the earlier rounds `Archive` counts (a round linked out is not counted or renamed, and a link whose name belongs to the card is named; every name there is still taken, so the card is archived as the next round past a link or a broken link that holds one, and never throws), the pictures in a card's assets folder (a name held by a link out of the hub or a broken link is taken, so `Cover` picks the next free name, and refuses only a write that would land through a folder that leads out of the hub, exit 2, nothing copied; `Cover -Remove` never deletes a picture folder that is a link), `Standup`'s card rows, the milestone order and the relink pass's earlier rounds (left out without a warning, as `Standup`'s reminders are; `Status` and `Backlog` name them), the card a verb is asked for by id or name, which is then not found; `NewWorkReview` names its cards in its JSON's `outside_hub` (in its refusal's message when nothing is left to review), not in a warning, and `NewPrompt` refuses to write a card whose name is such a link, or a broken one, with nothing written; `WorkReview` finds no review behind such a link, and does not enter a review's folder that is a link at all, and `-Delete` refuses a review folder that holds a link; `PublishWorkReview -Preview` and `UpdateResume -Preview` leave such a file out), a `Note:` line where a design verb reads the hub's designs (`MoveDesign -Hub`, `StampDesign -Hub`, `NewPrompt -Design`; `Env` and `Menu -All` count it in the design row as `leading out of the hub not read`) or `Burn` its readings, and the `Error:` of a refusal where a verb would act on it: `Archive` into such an `archive/`, `MoveDesign -Hub` moving a design out of the hub or into such a folder, a broken link included (asked before anything moves, `-WhatIf` too), `NewWorkReview` writing a review into a reviews folder that leads out of the hub (asked before the folder is made), `NewItem -FromDesign` on such a note (asked before it is read, so nothing reaches the tracker), `MeetingAgenda -Close`, `NewGrowth -Close` and `WorkReview -Archive` moving into such an archive folder or through a broken link, and `MeetingAgenda -Plan`, `NewMeeting` and `NewGrowth` creating a record there (each asked before anything moves or is made; a move under `-DryRun` or `-WhatIf` too), `UpdateResume` on such a `resume.md`, `OrgChart` on such an `org.json` (after `There is no org.json in the hub:`), `Reminders -Archive`; exit 2. A repository's or a Space's checkout's `design/` is outside the hub by design and is read as the disk gives it. A link inside the hub is followed, and a file that is a relative link to one, moved into an archive folder by `Archive`, `MoveDesign -Hub`, `MeetingAgenda -Close`, `NewGrowth -Close` or `Reminders -Archive`, is linked again there with its target re-written relative to the archive folder's real path (an absolute target is moved as it is); a host that cannot make the link refuses before anything moves, `<path> is a relative link, and a link to it could not be made in its new folder: <why>`, exit 2 (the other reasons: `its target cannot be written relative to the archive folder`, `the old link could not be removed: <why>`, and a target the host made absolute). The rule is the agent's ([the hub](hub/README.md), "The hub's folders are read in place, by one rule in both halves") |
| A tracker tool is missing, or will not start | `<tool> is not installed, or not on the PATH, so it was not run.` (code `127`), or `<tool> could not be started: <reason>` (code `126`; a command line longer than the host will start is the usual reason) -- `Invoke-P20TrackerRead`'s answer, and nothing runs. Each verb then says it in its own words instead of reporting a write: `EditItem` and `CloseItem` refuse, exit 2 (`EditItem`'s hint carries the sentence); `NewPR` warns that the issue comment failed and goes on, the pull request made; `MyPRs` names the project that did not answer, with the sentence (Azure DevOps), or refuses, exit 2 (GitHub); `MyWork` and `Dashboard` warn for the read that failed (`MyWork` then exits 0, not 127, on either tracker) |
| `MyWork`'s query fails on Azure DevOps | `Azure DevOps did not answer the work item query in <org>: <what az said> <prefix>Env shows the tier.` -- a warning, as the GitHub path says its own, then exit 0 whatever `az` exited with (a failed read is reported, not refused); never read as `No assigned work items found.` Exit 0 with nothing on stdout, output that is not JSON, or JSON that is not a list (an error object) is a failed read too -- an empty answer is `[]` -- said with az's own first line where it printed one (`... query in <org>: Please run 'az login' ... <prefix>Env shows the tier.`) and as `... query in <org>. <prefix>Env shows the tier.` where it printed nothing or answered JSON that is not a list. A row with no `id` is skipped and the rest are listed, with a `WARN` line in the log saying how many were skipped. |
| `MyWork`'s search fails on GitHub | `GitHub did not answer for <owner> -- <prefix>Env shows the tier.` -- a warning, then exit 0 whatever `gh` exited with (1, or 127 with no `gh` on the PATH): a failed read is reported, not refused, as on Azure DevOps; never read as `No assigned issues found.` |
| A `MyPRs` read fails on Azure DevOps | Each `az repos pr list` -- the creator query and the reviewer query alike -- that exits non-zero, answers nothing at exit 0, or answers something that is not JSON or is JSON but not a list names its project: `Project '<name>' (repo '<repo>') did not answer in <org> -- az: <what az said>`, the project counted once however many of its queries failed. A failed read with no PRs found anywhere is a stated refusal, exit 2: `No configured project answered in <org> (<names>).` when every project failed, `Not every configured project answered in <org> (<names>), and no PR was found in the rest.` when some did -- never `No active PRs found.` PRs found beside a failure still print, under the project's line, exit 0. A row with no `pullRequestId` is skipped and the rest are listed, with a `WARN` line in the log |

Ambiguity is never guessed at.

---

## The log

A **diagnostic** log: environment, command, failure, and when. Nothing else -- no prompt bodies,
no card content.

```powershell
tkLog -Errors            # failures only
tkLog -Today
tkLog -Days 7
tkLog -Count 50          # how many entries to show (default 20)
tkLog -Command NewPR
tkLog -Type ERR
tkLog -Tail              # FOLLOWS the log live, like tail -f -- Ctrl-C to stop
tkLog -Clear             # archive every usage.*.log to a dated .bak, start fresh
tkLog -Ack               # dismiss the error indicator in tkMenu
```

It lives beside the module as `usage.<MACHINE>.log`, one file per machine, and is gitignored.
An entry is one line of tab-separated columns (time, type, machine, source, detail). Both writers --
`Write-ToolkitLog` and the agent's `POST /api/log` -- turn a tab or a line break in the source or the
detail into one space before writing, so a work item title or an error message with a newline in it
cannot start a second entry or move a column. `Write-P20TestResult` does the same for
`test-results.<MACHINE>.log`.

**A test run does not write into it.** `P20_USAGE_LOG_DIR` moves the log -- a **directory**, read by
both halves (`Get-P20ToolkitLogDir` in `utilities.psm1`, `log_dir()` in `agent/core/log_writer.py`),
and by the readers as well as the writers, since `tkLog`, the scoring engine, the error count and
the web UI's Log card all glob `usage.*.log`. Unset, the log is beside the module.
`tkTestToolkit` points it at a temp directory for the length of the run and restores it afterwards,
and `Tests/conftest.py` does the same for pytest -- at **import** time, because pytest runs
module-level code during collection and one file starts a child PowerShell there. (Importing the
module in the shell you run it from can still log one `INFO tkEnv` row -- where the hub or git is
missing, or the tracker's tool is not installed -- as any shell that imports the toolkit does, and the
first tier check logs one where the tier is below 1. That is the shell, not the run.) So a suite's failing assertions never show up as
the engineer's own errors on the Log card.

`test-results.<MACHINE>.log` and `test-summary.<MACHINE>.json` do **not** follow it: they live in the
machine's test-history folder, one for every checkout and git worktree, which `P20_TEST_HISTORY_DIR` moves
and the test runners point at a scratch folder of their own ([Testing, "Where the record lives"](TESTING.md#where-the-record-lives)).

---

## AI review (optional)

```powershell
tkAddPRReview 34 -DryRun    # print what it would post, send nothing
tkAddPRReview 34            # post up to 3 inline comments on the PR
```

Reads the PR's diff, asks a model for up to three real problems, and posts each as an inline
comment anchored to a file and line.

**Run it from the repository the PR belongs to** -- it computes the diff locally. If you run it
somewhere else the command stops and says so rather than sending you a review of nothing.

**On a GitHub board it needs no checkout.** The repository is found as `GetPRComments` finds it (the card
whose `PR URL:` names the pull request first), the diff comes from GitHub (`gh api` with the
`application/vnd.github.diff` media type -- the same unified diff), the same prompt and model review it,
and the findings are posted as **one review** (`event: COMMENT`). Each finding is an inline comment
positioned by path and new-side line (`side: RIGHT`) -- the numbering the review prompt already asks the
model for, so nothing is translated. GitHub refuses the whole review when one position is not a line the
diff shows, so each is checked against the diff's hunks first: a finding on a line the diff does not
show is named in the review's body instead, as the Azure DevOps path falls back to a general comment.
If GitHub still refuses the inline positions, the review is sent once more with every finding in its
body. Every comment and the body start `[AI Code Review]`, which is how `GetPRComments` reads them back
as the bot's. With no PR number it finds the open pull request whose head is the current branch.

With no PR number it finds the PR for the current branch, asking each of the Space's projects in
turn. A project that answers 404, or with no PR, is simply not the one and the search goes on. An
answer of 401 or 403 is the token or the permission, not a missing PR, so the search stops there: a
401 is a refused sign-in, `Azure DevOps refused the sign-in (HTTP 401) for the PR search in '<project>'.`
("Sign-in refused" under [Errors](#errors)), and a 403 is `Azure DevOps refused the PR search in
'<project>' (HTTP 403)`, with a hint to `az login`; either way exit 2. Only when every project answered
"not here" does it say `No open PR found for branch`.
The fetch of the PR's details (with or without a number) reads the status the same way: a 401 is the
refused sign-in, `... for PR #N.`, and a 403 prints `Access denied (HTTP 403)` with the `az login` fix
("Access denied" under [Errors](#errors)); exit 2. Any other failure there is unchanged.

**It is optional and nothing depends on it.** Without `ANTHROPIC_API_KEY` the command declines and
names the fix; every other command is unaffected. The key is read from the environment, or from a
`.env` beside this package -- copy [`.env.example`](../.env.example) to `.env` and fill it in. That
file is gitignored and must never be committed; `.env.example` is the committed record of what it
may contain, and the test suite fails the build if a credential reaches a tracked file. The module
reads `.env` at import, and not at all while a test run's marker (`P20_TEST_RUN`) is set -- a suite
sees nothing the file holds.

### The prompt is the part that matters

The reviewing is done by [`agentic/pr-review.prompt.md`](../agentic/pr-review.prompt.md), not by the
script. The PowerShell is transport: fetch a diff, call the API, post the findings back.

Edit that file to change what gets reviewed -- what counts as a real problem, how many findings,
how they are worded -- with no code change. It is also what makes the model replaceable: point the
transport at a different API and the reviewing logic travels unchanged. The model it sends is
`ai.model` in config -- the one provider profile the CLI and the agent's `suggest` and `rewrite`
routes share, shipped in `config.default.json` and overridden per machine with
`tkConfig -Set ai.model=<id>` ([docs/CONFIGURATION.md](CONFIGURATION.md)); `-Model` overrides it
for a single run.

That split is deliberate. A prompt welded into a script can only be changed by editing code, and
cannot travel at all.

### Useful for testing, not just review

It is also the practical way to produce realistic PR-comment data. The ADO comment commands are
hard to test because hand-writing threads is tedious; this generates real, file-anchored,
multi-thread reviews on demand. `-DryRun` costs an API call and posts nothing.

---

## The agentic workflows

The commands move a card between states. [`agentic/`](../agentic/) holds the part that decides *what
to do* at each one -- prose, run by an assistant, no runtime of its own.

These ship as the **card-workflow** set, and the bar for that set is deliberately high:

| Prompt | What it drives |
| --- | --- |
| `build` | Build a card that already exists: its branch, the work, each commit threaded in, its sections written as you go, then `pr-ship`. It is the prompt `tkStartWork`'s hand-off block carries |
| `new-bug` | Draft a Bug, create it with `tkNewItem`, create its card with `tkNewPrompt`, fill in the repro |
| `new-user-story` | The same for a User Story: scope, implementation details, described changes, acceptance criteria |
| `ado-comments` | Two-pass PR comment triage -- the agent prepares every comment, then you decide one at a time |
| `pr-ship` | Stage 1: verify the card's context is real, commit, open a **draft** PR |
| `pr-publish` | Stage 2: draft → ready, plus comms. Deliberately separate from stage 1 |

`pr-review` and `pr-suggest` ship beside them, and are not run by hand: they are the instructions the
tools send to a model.

| Prompt | What it drives |
| --- | --- |
| `pr-review` | The prompt behind `tkAddPRReview` |
| `pr-suggest` | The prompt behind the agent's `POST /api/pr-comments/{filename}/suggest`, which the PR Comments page's **Suggest a reply** calls |

`new-issue` ships beside them too, for a different reason: it is the front end of
the GitHub issue list ([Contributing, "Start with an issue"](CONTRIBUTING.md#start-with-an-issue)), and a triage rule that says "an
issue before a fix" is only real if filing one is a single command.

The rest ship here as **module content** -- they are part of growth and communication the way a
script in `Scripts/` or a template in `templates/` is, and they come with their module rather than
through the bar above:

| Prompt | Module | What it drives |
| --- | --- | --- |
| `generate-review` | growth | Turn a `NewWorkReview` scaffold into a shareable work review for one or more orgs over a date range |
| `growth-create-training` | growth | Write a training artifact into the hub's `growth/current/` |
| `growth-create-presentation` | growth | The same for a talk, demo, brown bag or workshop |
| `manager1on1` | communication | Work a 1:1 session file end to end, deciding from the file's own contents which stage it is in. It is what `MeetingAgenda -Plan` and `-Retro` point at |

They ship because a module's prose is part of the module: turning growth on and finding no prompt
to run would be the same defect as turning it on and finding no help text. `MeetingAgenda -Prep`
deliberately points at nothing -- it is a state check, not a writing pass.

They were selected on evidence rather than on looking useful. They come out of roughly 180 worked
cards -- including a full sprint on a ten-developer AI-delivery engagement, worked by an engineer
outside their primary language and keeping pace with the review that came back. Across those, the
thing that separated them was **scar tissue** -- a Safety Contract, or a note recording
something that broke in real use with the workaround beside it. `new-bug` and `new-user-story` have
less of it; they are in the set as its front door, and because they drive the two commands that
create an item and its card rather than writing a card by hand. Nothing else is kept in reserve.
Every prompt opens with one header shape -- frontmatter (`description`, `argument-hint`, `agent`),
the prefix note, one `#` title -- which [`agentic/README.md`](../agentic/README.md), "The shape of
a prompt", states and `Tests/test_agentic_index.py` holds.

Two details worth not "simplifying", because they are the expensive part:

**`ado-comments` carries a Safety Contract** -- an explicit table of who may do what, in which
`Commit` and `Push` are *never* the agent's. The two-pass shape matters just as much: the agent
prepares **all** comments before you see any, so triage is a series of decisions rather than a
conversation. Bot and human comments get different default trust, which is the difference between
a useful triage and a rubber stamp.

**`pr-ship` refuses to write your PR description.** It checks that `Summary`, `Described Changes`
and `Implementation Details` are not still template placeholders, and stops if they are -- with the
diff alongside so filling them in is quick. It will not write them for you: the engineer's voice
belongs in the PR. Its whole job is making that step harder to skip than to do.

Where a tool they drive still has a gap, a prompt says what to do in one line and links to
[Known gaps](KNOWN-GAPS.md), which carries the gap and its issue. A gap that is fixed leaves the
prompt: the prompt says the rule, and the story of how it came about is the commit's.

**Where the line falls.** A prompt ships here when it moves a *card*
through the workflow, and it ships **generic** -- no org, no client, no engagement. Anything else
stays in the engineer's own hub, under `agentic/` beside the cards: deck authoring, publication
review, and any tuned variant of one of the six above. That is the same line templates fall on,
and it is the reason these read blandly compared to the ones on a working machine.

The four module prompts do not bend that rule, they come in through the other door. They are not
card-workflow prompts and they were not selected on scar tissue; they are a module's own content,
held to the same **generic** bar as the rest of it -- no org, no client, no employer, nobody's
name. An engineer's own copy of a workflow is not a module's, and does not ship.

The other half of that arrangement is the **extension folder**:
`tkConfig -Set agenticExtensionPath=<folder>` names a folder of your own, absolute or relative to
the hub, and a shipped prompt's copy in it wins on this machine while the package stays generic for
everyone else. One resolver, `Scripts/Resolve-AgenticPrompt.ps1`, so the search order cannot differ
per caller: the folder's copy when it has the file, the package's `agentic/` otherwise, and nothing
changes when no folder is set. `AddPRReview` reads `pr-review.prompt.md` through it and prints
which copy it chose; `MeetingAgenda` names the copy it hands you. The `ado-comments workflow` link
a card carries points at the package's copy: a card is a file in the hub, synced across
machines, and the link is repaired from the package's position, not from one machine's folder.

Commands appear with the default `tk` prefix; substitute yours if you changed it.

---
