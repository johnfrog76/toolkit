# Verifying an install

The manual runbook: the gates a person works through to prove a machine actually works, for
everything no automated suite can assert -- a live Azure DevOps or GitHub board, a real browser,
Windows PowerShell 5.1, a second machine. Run it after a fresh clone, after a move to a new laptop,
or after changing anything that touches command registration. A change is built and proved on one host and
walked from nothing on the other, and most of this file is that second walk on Windows;
Gate 12's "Rows added by a fix" is the ledger of checks a fix left for another machine to
confirm.

Work the gates **in order**. Each one's prerequisites are proven by the gate before it, so a
failure at gate 4 that skipped gate 2 tells you nothing.

Substitute your own prefix for `tk` throughout if you changed `commandPrefix`.

---

## Windows is verified last, and only there

The Toolkit's floor is Windows PowerShell 5.1, and nothing on macOS or Linux can run it -- the Compat suite
checks 5.1 syntax statically, which is not the same thing. So the build finishes on the host that
built the change, and a Windows machine runs one gate from nothing: [Gate 12, "Windows install and test"](#gate-12----windows-install-and-test)
-- clone by the README and [Quick start](docs/QUICKSTART.md) alone, autoload on both hosts, the full
suite in `powershell.exe`, agent and web cold start, one real card through the bridge, module flags
on and off. The Windows run is verification-only; every guess it has to make is a defect in the documentation.

**The verification run files defects, it does not fix them.** Anything Gate 12 turns up is filed as a GitHub issue
([Contributing, "Start with an issue"](docs/CONTRIBUTING.md#start-with-an-issue)); the diagnosis and the fix
happen on the machine that built the thing.

---

## Why this file exists

The suites prove what a machine can assert about itself: a rule over fixtures, a verb typed in a fresh
shell against a scratch hub, a stubbed `gh` or `az`. **VERIFY is for the checks no suite can make**: a
live Azure DevOps or GitHub board, a real browser, Windows PowerShell 5.1, a second machine, the two
halves talking to each other, and the flag that makes a whole module appear and disappear in all
three halves at once. A check that can be automated belongs in a suite; one that cannot is a gate here,
or it is not verified.

Every verb `config.default.json` defines is in the table below -- 49 always-on, and the 18 the modules
contribute through `Config/*.commands.psd1` (67 in all; `docs/CLI.md` prints both counts) -- with the
suite that types it and the gate that walks it. `Tests/Test-DocCounts.ps1` reads the table back, so a
verb added without a row fails a suite. **A row that says "neither" is a verb nothing verifies**; it is
left in the table rather than dropped, because a verb the reader cannot see in it is indistinguishable
from a verb that was never counted.

Suite names are `Tests/Get-ToolkitSuiteRegistry.ps1`'s keys (`tkTestToolkit -<Name>` runs one). "Typed"
means the suite runs the verb as a verb in a fresh shell; "script only" means it drives the script
behind it, or one rule inside it, and not the verb; "registration only" means it proves the verb is
present when its flag is on and absent when it is off, and nothing it does.

| Verb | Suite | Gate |
| --- | --- | --- |
| `Menu` | `Menu`, `ModuleCommands` (typed) | 2, 9, 10 |
| `Status` | `PromptStatus` (the state rule), `Move`, `Start` (typed) | 5, 6 |
| `Archive` | `Archive` (typed) | 5, 6 |
| `Start` | `Start` (typed) | 12 |
| `Update` | `Update` (typed) | 12 |
| `Sync` | `Sync` (typed, against a bare repo; hook cases skip where there is no `hooks/pre-commit`, and a skip is not a pass) | 6, 12 |
| `Move` | `Move` (typed) | neither |
| `Billable` | `Billable` (typed) | neither |
| `Daily` | `Billable` (typed: a past window byte for byte against the billing script's `raw`, `-Compact`, and the three refusals) | 12 (Windows PowerShell 5.1 and a real hub: the row under "Rows added by a fix") |
| `Plan` | `Plan` (typed) | neither |
| `Tag` | `Tag` (typed) | neither |
| `Backlog` | `Backlog` (typed) | 12 (a Western code page: the row under "Rows added by a fix") |
| `Cover` | `Cover` (typed) | 12 (the reader's paths on Windows and 5.1, and a picture on the board) |
| `NewPrompt` | `NewPrompt` (`-Title` offline form; `-Design` and `-From` typed in a fresh shell) | 6 (the ADO form); 12 (`-Design` and its chip on Windows) |
| `NewItem` | `EditItem` (typed, `-FromCard` only, with `gh` stubbed); `Tests/test_studio.py` (typed, `-FromDesign` only) | 6; 12 (`-FromCard` against the GitHub demo) |
| `NewPR` | `PullRequest` (script only: the Described Changes parser) | 6 |
| `PublishPR` | `PublishPR` (typed, with `az`, `gh` and the REST call stubbed) | 6; 12 (a real draft on a real Azure DevOps org: the row under "Rows added by a fix") |
| `GetPRComments` | `PRComments` (script: the thread filter, follow-ups, the side record; on a GitHub Space typed, with `gh` and `git` stubbed: the three channels, the repository from the card, a refusal on a board of several repositories, no `&` in any argument; on an Azure DevOps Space typed, with `az` and the REST call stubbed: a refused sign-in in each shape exits 2 with its sentence, and a Space whose first project is boards-only, where no call names that project) | 6; 12 (a real GitHub pull request, a refused Azure DevOps sign-in, and Fetch PR comments on a Space whose first project is boards-only: the rows under "Rows added by a fix") |
| `ReplyPR` | `PRComments` (script: the reply written into the card; on a GitHub Space typed, with `gh` and `git` stubbed: the reply to an inline thread's root, the GraphQL lookup paged and resolve / unresolve, a conversation comment and a review summary answered with a new comment, the three statuses GitHub has no word for refused before anything is asked, the body sent as a file); `ExitCodes` (the ADO success path, stubbed) | 6; 12 (a real GitHub pull request: the row under "Rows added by a fix") |
| `AddPRReview` | `ExitCodes` (the missing-key refusal; the branch search's and the details fetch's 401/403/404 with the REST call stubbed); `PRComments` (on a GitHub Space typed, with `gh` and the model call stubbed: the diff from GitHub, one review with an inline comment and an off-diff finding in its body, `-DryRun`, the retry, and `GetPRComments` reading it back as the bot's) | 12 (a real expired token; a real GitHub pull request) |
| `ThreadHash` | `ThreadHash` (script only) | 6 |
| `Land` | `Land` (typed, with `gh`, `az` and the REST calls stubbed: GitHub and Azure DevOps merged, a re-run, open, closed-unmerged and abandoned refused, a `-Title` card, a Space with no tracker, `-WhatIf`, a card archived by hand) | 12 (a real merged pull request, and Windows PowerShell 5.1: the row under "Rows added by a fix") |
| `CloseItem` | `CloseWorkItem` (the transition rule and error parsing; typed in a fresh shell with `az` and the REST calls stubbed: `-WhatIf`, a Task to Closed, a Bug to Resolved, an item already closed) | 6 (the live close on a real board), 12 |
| `EditItem` | `EditItem` (typed, with `gh` and `az` stubbed) | 12 (a real repository) |
| `MyWork` | neither | 6, 8c |
| `MyPRs` | neither | 8c |
| `Dashboard` | neither | 8c |
| `SwitchSpace` | `Config` (typed against a file that already says `activeSpace`, the file read back), `Menu` (registration and wording) | 2, 3, 8 |
| `Env` | `Environment` (typed, through the wrapper) | 3 |
| `Setup` | `Setup` (typed, with `az` off the PATH) | 3 |
| `Config` | `Config` (typed) | 3 |
| `Connect` | `Connect` (typed, with both CLIs stubbed) | 12 (real sign-in) |
| `NewSpace` | `NewSpace` (typed, with `gh` stubbed or off the PATH); `Tests/test_new_space.py` (typed in a fresh shell against a scratch hub, and `GET /api/spaces/candidates`); `Menu` (usage, wrapper and script agree) | 12 (under 5.1, with a real `gh`; a person adding a Space from the + and from the terminal) |
| `RetireSpace` | `NewSpace` (typed: `-WhatIf`, status `archive` through `Config`, a local status override unset, already retired, the refusals); `Menu` (usage, wrapper and script agree) | 12 (under 5.1, and from the Spaces card's row menu) |
| `HowWeWork` | `HowWeWork` (typed: alone and team write nothing, `-WhatIf` writes nothing, the write once in LF with no BOM, the second run refused naming the path, `StartWork` quoting the note); `Menu` (usage, wrapper and script agree) | 12 (under 5.1) |
| `RemoveSpace` | `NewSpace` (typed: `-WhatIf`, the `-Force` rule, the folder and its cards untouched, the line that adopts them back, every refusal); `Config` (the whole-Space `-Unset`); `Menu` (usage, wrapper and script agree) | 12 (under 5.1, and from the Spaces card's row menu) |
| `Log` | `ExitCodes` (`Log -Days` leaves no stale exit code) | 7 |
| `Burn` | `Burn` (typed, with `CLAUDE_CONFIG_DIR` pointing at scratch projects folders: the current burn's week over `Tests/fixtures/usage/week.json` and `Burn -AsJson`, the gate over `projects-root.json`, the table over `Tests/fixtures/usage/cases.json`, the documented record byte for byte, a re-run's bytes, no path or name in a record, the projects folders unchanged, the refusals and a machine with no session files) | 12 (Windows PowerShell 5.1 and a real Claude Code folder: the row under "Rows added by a fix") |
| `InstallAutoload` | `Autoload` (typed) | 1 |
| `Web` | `Web` (the guards only: no suite starts a real server) | 8 |
| `Agent` | `Agent` (the guards only) | 8 |
| `Test` | `TestAll` (script only, every half stubbed: the parsers, each skip, the exit codes, the summary file); `Menu` (usage, wrapper and script agree) | 4, 12 (the three real halves on both hosts) |
| `TestToolkit` | `DocCounts` (the runner's own verdict rule) | 4 |
| `TestCompat` | it is the `Compat` suite, run alone | 4 |
| `TestMenu` | it is the `Menu` suite, run alone | 4 |
| `TestSync` | it is the `Sync` suite, run alone | 4 |
| `NewGrowth` | `ModuleCommands` (registration only) | 9 |
| `NewWorkReview` | `Review` (script only: `Generate-Review.ps1`) | 9, 12 (a git-history read under 5.1) |
| `PublishWorkReview` | neither | 9 (registration and `-Help` only) |
| `WorkReview` | `WorkReview` (typed in a fresh shell over a scratch git hub) | 9, 12 (the move and the commit under 5.1) |
| `LogPeerReview` | `Archive` (script only: the record's bytes) | 9 (registration and `-Help` only) |
| `UpdateResume` | `ModuleCommands` (registration only) | 9 (registration and `-Help` only) |
| `SendTeams` | `SendTeams` | 10 |
| `NewMeeting` | `NewMeeting` | 10 |
| `MeetingAgenda` | `MeetingAgenda` | 10 |
| `NewReminder` | `Reminders` (typed) | neither |
| `Reminders` | `Reminders` (typed) | neither |
| `NewDesign` | `Tests/test_studio.py` (typed in a fresh shell: a core verb whatever a leftover `features.studio` says, and the file it writes); `Menu` (usage, wrapper and script agree) | 12 (the two writers under 5.1, Promote against a real repo; the Studio core in a profile-less shell) |
| `StampDesign` | `Tests/test_stamp_design.py` (typed in a fresh shell against a scratch repo and a scratch hub); `Menu` (usage, wrapper and script agree) | 12 (under 5.1, and on a CRLF checkout; the Studio core in a profile-less shell) |
| `MoveDesign` | `Tests/test_move_design.py` (typed in a fresh shell against a scratch repo and a scratch hub under `storeSync: git`: every road, every refusal, the journey, the stamps, the bytes, staging without a commit); `Menu` (usage, wrapper and script agree) | 12 (the hub road against a real synced hub, and the drawer's moves in a browser) |
| `Standup` | `Rituals` (typed, with `gh` stubbed) | neither |
| `Triage` | `Triage` (typed, with `gh` stubbed) | neither |
| `Route` | `Triage` (typed, with `gh` stubbed -- the exact argv per switch, never a real write) | 12 (one real write against a GitHub Space) |
| `StartWork` | `StartWork` (typed, the block byte for byte; `gh` stubbed for an issue) | 12 (the cold-agent walk) |
| `OrgChart` | `OrgChart` (typed in a fresh shell over a scratch copy of `samples/hub`: off means no verb, the text and `-AsJson` against `Tests/fixtures/org/`, every refusal exit 2 writing nothing) | 12 (Windows PowerShell 5.1: the row under "Rows added by a fix") |
| `Staff` | `OrgChart` (typed in a fresh shell over a scratch copy of `samples/hub`: off means no verb, the file created and added to with the defaults resolved through `Config/models.json`, a draft never put in use, a seat staffed by `-Seat` and refused by `-IfMatch` with a stale hash, hand edits and line endings kept, every refusal exit 2 writing nothing); `Tests/test_bridge.py` (through `POST /api/cmd/Staff`, `-Seat` with the etag and a dash-led name among it) | 12 (Windows PowerShell 5.1, the same bytes as 7: the row under "Rows added by a fix") |
| `Releases` | `Releases` (typed in a fresh shell over a scratch hub and a scratch clone with release tags: the earliest tag holding a card's squash hash, else a bullet hash the clone has, `-rc` tags never a release, a card whose commits the clone lacks reading "Commits not in this clone" and one with no bullet "No commit", neither dropped, the next release named for the lowest plan above the newest tag with its cards in order, the carried first and its notes so far grouped by kind, each shipped release's cards in its three groups by what was planned (one no card was planned for, its flat list), its plan's theme and the GitHub milestones reached in its window (unread, one sentence under the releases with gh's words on the next line), `-Card` asking gh nothing, each missing part a sentence and exit 0, `-AsJson`, a `-Card` that names nothing exit 2, nothing written); `Tests/test_ritual_releases.py` (the route through the bridge's runner, behind the gate) | neither |

Gate numbers are this file's `## Gate N` headings (8c is gate 8c). The four `Test*` verbs after
`Test` are the CLI runner itself, so their rows say what covers the runner.

A green suite means the covered half is sound. It says nothing about the other half. The same split
applies to the agent and the web UI: `pytest` and `npm test` cover their logic, and gate 8 is where the
two processes are proven to talk to each other.

---

## Gate 1 -- Install

```powershell
Import-Module .\utilities.psm1 -Force
tkInstallAutoload
```

**Expect:** an `[OK]` line per module directory installed. On Windows there are two -- PowerShell 7
and Windows PowerShell 5.1 -- and you need both.

Now prove it survives a shell that never runs a profile:

```powershell
pwsh       -NoProfile -c "tkStatus"
powershell -NoProfile -c "tkStatus"
```

**Expect:** both print the status table. Neither says "not recognized".

- [ ] pwsh 7, no profile
- [ ] Windows PowerShell 5.1, no profile

> Failing only in 5.1 almost always means the installer wrote to
> `Documents\PowerShell\Modules` but not `Documents\WindowsPowerShell\Modules`. The two hosts do
> not share a module path.

---

## Gate 2 -- The prefix is data

```powershell
Register-PromptAlias -Prefix gt
gtStatus
gtMenu -Markdown | Select-String SwitchSpace
```

**Expect:** `gtStatus` produces identical output to `tkStatus`, and the markdown row reads
`gtSwitchSpace` -- not `tkSwitchSpace`, and not a literal `{cliPrefix}`.

- [ ] A second prefix registers
- [ ] Both prefixes resolve to the same functions
- [ ] Help and menu text render the *calling* prefix

Then confirm that ONE shell owns ONE toolkit. The verbs are global aliases, so a second checkout
imported into the same session takes the names -- and a toolkit installed on the machine resolves
them in a shell that imported nothing at all. In a fresh shell:

```powershell
pwsh -NoProfile -Command "`$env:PSModulePath = (Resolve-Path .); Import-Module ./Prompt20Toolkit/Prompt20Toolkit.psd1 -Force; tkMenu -All"
```

**Expect:** every row is `tk*` and comes from THIS checkout. Setting `PSModulePath` inside the
child is the part that matters: `-NoProfile` does not stop module auto-loading, and pwsh puts the
user and system module paths back at startup, so a variable set in the parent shell is not
isolation.

- [ ] One shell, one toolkit, and it is this checkout

---

## Gate 3 -- Configuration and tier

```powershell
tkSetup
tkEnv
tkSwitchSpace Status
```

**Expect from `tkSetup`:** all checks `[ok]` except ones naming something you genuinely have not
configured. **A warning you have decided to live with is fine; a warning you cannot explain is a
finding.** Nothing should reference a tool this package does not use.

**Expect from `tkEnv`:** the right machine, OS and tier, the hub you configured, the active Space
(slug and name), and the `az` identity you expect on the `az login` row. This is where a
wrong-tenant login shows up. It reports no repo and no branch, by design: the prompt store is not
this repo, and the cwd's branch is not what this command is about.

- [ ] Prerequisites explained
- [ ] `az` identity is the expected one
- [ ] Active org is the one you meant

> `az devops configure -l` may show a default org/project pairing that does not exist. Harmless --
> every command passes org and project explicitly from config -- but do not debug from it.

### An org the hub declared

Only if your hub has a `hub.json` (it is optional; skip this block if it does not). Write one that
declares an org whose slug is **not** in `config.default.json`, with its own `promptsFolder`, then:

```powershell
tkEnv                       # the hub.json row: "read, N Spaces declared"
tkSwitchSpace <that-slug>     # selects it
tkSwitchSpace Status          # reports it as active
tkStatus                    # reads that org's folder in the hub
```

```bash
curl -s localhost:4100/api/env | python -m json.tool | Select-String -Context 0,3 '"hub"'     # macOS/Linux: python3 ... | grep -A3
```

**Expect:** the org is selectable and scoped to exactly like a shipped one, `hub.spaces` in `/api/env`
matches the number `hub.json` declares, and the `hubManifest` check row says the same thing in
words. A hub with no `hub.json` must report `"manifest": false` and behave exactly as it did before.

- [ ] A hub-declared org appears in `tkSwitchSpace` and scopes `tkStatus`
- [ ] `tkEnv` and `/api/env` agree on whether a manifest was read and how many orgs it declared

### Configuration, written rather than hand-edited

`tkConfig` is the one writer for configuration, and the web UI's settings drawer is a form over it. This
gate proves both ends of that, and needs no ADO.

```powershell
tkConfig                                   # every setting, with its source
tkConfig -Schema                           # what may be set, and which file each lands in
tkConfig -Set email=you@example.com        # creates config.local.json if it is not there
tkConfig -Set commands=nope                # a stated refusal, exit 2, nothing written
```

**Expect:** the `-List` table names a source per row -- `default`, `hub`, `local`, `env` or
`unset` -- and `email` moves to `local` after the `-Set`. `config.local.json` is a **sparse patch**:
the key you set and nothing else, no copy of the shipped table. The refusal says `'commands' is
defined in config.default.json, which this command never writes` and leaves `$LASTEXITCODE` at 2.

Then the same thing from the browser, with the agent up (`tkAgent`) and the web UI on
(`tkWeb -Dev`). Open **System**, then click the **avatar** at the right of the nav bar and choose **All settings**
-- the settings drawer slides in over it:

1. under **Configuration**, change **Your work email** (its key, `email`, is the caption under the
   box) and press **Save** at the foot of the drawer;
2. close the drawer and read the **Identity** row in the Environment card.

```bash
curl -s -X PUT localhost:4100/api/config \
  -H 'Content-Type: application/json' \
  -d '{"set":{"features.growth":true}}'
curl -s localhost:4100/api/env | python -m json.tool | Select-String -Context 0,2 '"identity"'     # macOS/Linux: python3 ... | grep -A2
```

**Expect:** `result.status` is `success`, and `/api/env` reports the new identity **without an
agent restart** -- within a second, not after the 45-second cache TTL, because the write clears it.
`features.growth` likewise shows in `/env.features` on the next call. The drawer says no restart is
needed; it says the opposite only for `web.agentPort` and `web.corsOrigins`, which the agent binds
at startup.

- [ ] `tkConfig` lists a source per setting, and `-Set` creates `config.local.json` as a patch
- [ ] A key that lives only in `config.default.json` is refused by name, exit 2, nothing written
- [ ] Setting `email` from the settings drawer changes `/env.identity` with no restart
- [ ] An edit left unsaved survives closing the drawer (Escape, or a click on the scrim), and the
      avatar shows a dot until it is saved or discarded
- [ ] An org edit -- `tkConfig -Set spaces.<slug>.status=archive` -- lands in the hub's `hub.json`,
      and the org is still there afterwards

> An org is never deleted. `status=archive` is how one is retired, and `-Unset` refuses to remove a
> required field even with `-Hub`.

---

## Gate 4 -- The suite

```powershell
tkTestToolkit
```

**Expect:** every suite green, exit code 0, and the PS 5.1 compatibility suite reporting zero
findings, with a `config.local.json`, every suite reporting. What the last release counted is
[`docs/TEST-COUNTS.md`](docs/TEST-COUNTS.md); a run on a later commit, or on another host, reads differently
on purpose, and the gate is the green, not the number. `Sync`'s hook-interaction cases skip on their own
where there is no `hooks/pre-commit`, and the total does not depend on whether `npm ci` has run in `web/`:
the Compat sweep does not descend into `web/node_modules`. A Windows run reads a few fewer on the same
commit, every suite green on both -- `docs/TESTING.md`, "The CLI total is per platform".

Then the other two halves -- or all three at once with `tkTest`, which runs these same three and
names any half it had to skip:

```bash
python -m pytest Tests/      # Windows (python3 is the Store stub there); macOS/Linux: python3 -m pytest Tests/
cd web && npm test           # the shell; the last release's counts are in docs/TEST-COUNTS.md
```

- [ ] All suites pass
- [ ] Exit code is 0
- [ ] **No suite is SKIPPED that you expected to run**
- [ ] `TEAMS_WEBHOOK_MANAGER` and `TEAMS_WEBHOOK_DEMO_CHANNEL` were **unset** before the run. The
      three communication suites unset them per process, but a run that starts from a shell holding
      a live webhook is one bug away from sending a real message

A skip is not a pass. Read the summary line, not just the total.

**What CI covers of this gate.** A pull request's check (`.github/workflows/verify.yml`, the Ubuntu jobs, one per half,
summed up by one check, `Verify`) runs these three
runners on Ubuntu, reads each one's summary line and fails a step on a failure, a skipped half or a run
that counted nothing ([docs/TESTING.md](docs/TESTING.md), "In CI"). A pull request runs only the halves
its files can reach, and the cross-half contract suites for the rest; a push to `main` runs all three. That is this gate on Linux under
`pwsh` 7. Its Windows job, which runs on a weekday-evening schedule against `main`, from the Actions tab's button and on a pull request labelled `ci` (adding the label to an open pull request starts a run on its head, with no push needed; for any branch, `gh workflow run verify.yml --ref <branch>`), not on an ordinary pull request or a push to `main`, adds the CLI half on Windows twice, in two jobs side by side: `tkTest -Half cli` typed in Windows PowerShell 5.1
after the one-manifest import, with the runner starting each suite in `pwsh` 7; and `Tests/Test-Toolkit.ps1`
with no suite switch started by `powershell.exe` (the `ps51` job), so every suite runs in 5.1. Both are read the same way.
The agent's and the web UI's runners on Windows are still walked here and in Gate 12.

---

## Gate 5 -- The local workflow, without ADO

This half must work on a machine with no `az` at all (Tier 2).

```powershell
tkStatus
tkArchive <name>          # on an unshipped card -- expect a refusal
tkArchive <name> -Force
```

**Expect:** `tkStatus` derives all four states from real files -- Active, In Progress, Code
Review, Done. `tkArchive` refuses a card with no `PR URL:` line, and says why, until `-Force`.

- [ ] All four states derive correctly
- [ ] Archive refuses unshipped work
- [ ] `-Force` overrides, moves the file, and commits

---

## Gate 6 -- The ADO round trip

**This is the gate the automated suite cannot reach.** It needs a real card in a real org.

```powershell
tkNewItem -Title "Verify install" -Type Task    # or use an existing card id
tkNewPrompt <id>
```

- [ ] File lands in `{promptsRoot}/{org}/current/`, **not** in the tool repo
- [ ] Title, type, sprint, acceptance criteria and ADO link all populated from the card
- [ ] Template link at the top resolves -- click it
- [ ] Suggested branch name uses `branchUser`, or your OS username if unset

Make **two** real commits on that branch, then -- **from inside the code repo, not the hub**:

```powershell
tkThreadHash
tkThreadHash          # deliberately twice
tkStatus
```

- [ ] Both commits appear, each its own `- {hash} {message}` bullet, oldest first
- [ ] The hashes are the **code repo's** -- check them against `git log` there, not the hub's
- [ ] The `- (pending)` placeholder is gone
- [ ] The second run adds nothing and says so
- [ ] `tkStatus` flips the card to **In Progress**

Then, from a folder that is not a git repository at all:

```powershell
tkThreadHash
```

- [ ] It refuses (exit 2), says it is not a git repository, and names `-Hash` as the way round it

```powershell
tkNewPR
```

- [ ] PR opens in the right repo
- [ ] ADO card moves to Code Review
- [ ] `PR URL:` is written back into the prompt file
- [ ] `tkStatus` now reads **Code Review**

```powershell
tkGetPRComments
tkGetPRComments          # deliberately twice
```

- [ ] Threads appended
- [ ] **The second run adds nothing and rewrites nothing** -- this is the one most likely to break

```powershell
tkReplyPR <pr> <thread> -Reply "verified"
```

- [ ] Reply visible on the PR
- [ ] Result threaded back into the prompt file

Then close a **test** work item -- a Task made for the purpose, never a real one -- dry run first:

```powershell
tkCloseItem <id> -WhatIf -Comment "verified"
tkCloseItem <id> -Comment "verified"
tkCloseItem <id> -Comment "verified"          # deliberately twice
```

- [x] `-WhatIf` names the work item, its current state and the planned transition (`Active -> Closed (Completed)` for a Task), and the board is unchanged afterwards
- [x] The real run sets the state to **Closed** (a Bug goes to **Resolved**) and ends with a `[RESULT]` line naming the type, state and reason
- [x] The board shows the new state, and the comment is in the item's discussion
- [ ] The second run says the item is already closed, changes no state, and still posts the comment
- [ ] A `-Reason` the project's process does not accept is refused (exit 2) with ADO's own sentence, and the item is left as it was

```powershell
tkMyWork
tkSync
tkArchive <name>
```

- [ ] `tkMyWork` returns *your* items (needs `email` set in `config.local.json`)
- [ ] `tkSync` pulls with rebase and pushes against the real remote -- it only does so when
      `storeSync` is `git`, which the hub declares in its own `hub.json` and `config.local.json`
      overrides per machine; on a `none` hub the expected result is `Nothing to sync`
- [ ] `tkArchive` moves to `archive/` and commits; `tkStatus` no longer lists it

---

## Gate 7 -- Diagnostics

```powershell
tkLog -Today
tkLog -Errors
```

- [ ] Today's commands are recorded
- [ ] Failures from this run appear under `-Errors`
- [ ] The log holds environment, command, failure and time -- **and no card content**

---

## Gate 8 -- The agent and the web UI

The automated suites cover the agent's logic and the shell's registry. They do not cover the two
processes actually talking to each other, or either one pointed at a real hub. That is this gate.

Start both. Once the prerequisites are installed, `tkWeb -Dev` is the whole of it:

```bash
python -m pip install -r agent/requirements-dev.txt    # Windows; macOS/Linux: python3. Runtime deps plus pytest and httpx
cd web && npm ci && npx playwright install chromium && cd ..   # the browser is for the smoke only
```

```powershell
tkWeb -Dev
tkWeb -Status
```

**Expect from `-Dev`:** the agent starts and prints its PID, then Vite starts and the command prints
the URL it actually took. It asks for 5174 and takes the next free one if that is busy -- note which
it printed, the rest of this gate needs it. The command **returns**; it does not hold the terminal.

**Expect from `-Status`:** both halves reported, the agent's health probe answering `ok`, and the
hub it is serving. That last line is the quickest check that `promptsRoot` is what you think.

- [ ] `tkWeb -Dev` brings up both halves and returns
- [ ] `tkWeb -Status` reports the dev server, its URL, and a healthy agent
- [ ] Dev server port noted

> The by-hand equivalent is `python -m uvicorn agent.app:app --port 4100` (`python3` on macOS/Linux) from the repo root and
> `npm run dev` in `web/`, in two terminals. Worth doing once if `-Dev` fails, because nothing is
> redirecting the output.

Now the fixture hub, which is what the smoke test asserts against. One command restarts the agent
on it as a test run, with its Space and no flags, through the environment -- **`config.local.json`
is not written**, so there is nothing to restore afterwards:

```bash
tkWeb -Dev -Fixture
curl -s localhost:4100/api/env
cd web && npm run smoke
```

**Expect from `/env`:** `promptsVolume` reads `<path> -- readable`, `activePrompts` reads
`2 active prompts` with `count` 2 and `info: true`, and `displayName` is `Toolkit` on a clone with no personal config -- not
anyone's name.

**Expect from the smoke:** every line `PASS` (the count for each mode is in `docs/TESTING.md`) and
`smoke: clean (modules=off, viewport=desktop)`. The default mode is flags-off, and `-Fixture` without
`-Modules` starts the agent with **no** flag set whatever your own `config.local.json` says -- several
of the checks are assertions about modules that are absent. The flags-on mode is Gate 9b.

Then the phone, which is a different layout: at 430px nothing may lay out wider than the viewport.

```bash
npm run smoke -- --viewport=both --port=<the port Vite printed>
```

**Expect:** every line tagged `[desktop]` or `[mobile]`, each check once per viewport, and
`smoke: clean (modules=off, viewport=both)`. The per-route `does not scroll sideways` lines are the
ones that matter at 430px.

**And keep the picture.** `--shots=<dir>` writes one full-page PNG per route it visits, per viewport,
under `web/shots/` -- which is gitignored, because evidence belongs to the machine that produced it:

```bash
npm run smoke -- --viewport=both --shots=shots/gate8 --port=<the port Vite printed>
```

That is this gate's visual record, and the answer to "your real cards render" below: run it again
against the real hub and the two folders are what you look at. It is not a new verb and it captures
nothing the smoke does not already drive.

- [ ] `/env` reports the fixture hub as readable, 2 active prompts
- [ ] `displayName` is nobody's name
- [ ] `npm run smoke` passes every check and prints `smoke: clean (modules=off, viewport=desktop)`
- [ ] `--viewport=both` passes every check in both viewports, and nothing scrolls sideways at 430px
- [ ] `--shots=shots/gate8` leaves a PNG per route per viewport under `web/shots/`, and git does not
      see them

Then point it at a **real** hub -- your own `promptsRoot`, your own `activeSpace`; `tkWeb -Dev` puts
the agent back on it, since it sees an agent serving the fixture hub and restarts it -- and open the
UI in a browser.

- [ ] `/` lists your real cards, with the same states `tkStatus` derives for them
- [ ] `--shots` run again against the real hub, so the gate leaves a picture of what you saw
- [ ] `/system`'s `EnvCard` reports the tier you expect, and says why if it is not Tier 1
- [ ] The avatar menu: **Theme** changes the page at once and the submenu stays open; **Modules**
      opens the drawer with the first module's switch at the top, focused
- [ ] The nav avatar shows *your* name, from `branchUser` or `email` in `config.local.json`
- [ ] Switching org in the UI changes what `tkSwitchSpace Status` reports in a terminal -- one
      `config.local.json`, two interfaces

Then stop both, which is the other half of the claim:

```powershell
tkWeb -Stop
tkWeb -Status
```

- [ ] `-Stop` ends the dev server **and** the agent
- [ ] `-Status` afterwards reports both as not running, and still exits 0

**What CI covers of this gate.** The check's web job on Ubuntu runs the Studio's smoke mode, `npm run smoke:studio`,
for every change that reaches the web half, and its browser job on Ubuntu runs the two smoke modes that start
their own servers, `npm run smoke:matrix` and `npm run smoke:a11y`, for the same changes. Its Windows job runs
those two modes on Windows. Each step fails a step on a failure, a serious or
critical axe finding, or a run that never reached its closing `smoke:` line ([docs/TESTING.md](docs/TESTING.md),
"In CI"). The modes above, against servers `tkWeb -Dev` started, the phone viewport, the pictures and the
real hub are still walked here. The landing page is in no smoke mode: `npm test` holds its words, and
`.github/workflows/pages.yml` builds and deploys it on every push to `main`. The page in a
browser is walked: `npm run build:landing`, then `npx vite preview --mode landing` in `web/`, at desktop
and phone width in both system themes, **Play Introducing ToolKit** playing the first slide aloud and
Escape bringing the page back.

---

## Gate 8b -- A write through the bridge

Gate 8 proves the two processes talk. This proves the third thing: that a write from the web half
goes through the CLI and lands as the CLI would leave it. It needs no browser and no ADO.

Point `promptsRoot` at a **copy** of `Tests/fixtures/hub` -- not the committed fixture, because this
moves a file -- and make sure the copy has a `test/archive/` folder and `activeSpace` is `test`, the fixture's own Space (the shipped default is `azure-demo`). With the agent up:

```bash
curl -s -X POST localhost:4100/api/cmd/Archive \
  -H 'Content-Type: application/json' \
  -d '{"params":["402-timeout-on-large-files.prompt.md"]}'
```

**Expect:** `"status":"success"`, `"exit_code":0`, and an `output` beginning `Moved:`. Then, in the
copy:

```bash
ls <copy>/test/archive/
grep '\*\*Closed:\*\*' <copy>/test/archive/402-timeout-on-large-files.prompt.md
```

- [ ] The file is in `archive/` and gone from `current/`
- [ ] It carries a `**Closed:** <today>` stamp -- the same thing `tkArchive` writes (G23)
- [ ] `POST /api/cmd/NotACommand` returns 200 with `"status":"rejected"`, and runs nothing
- [ ] `POST /api/cmd/Status` through the **dev server's** port, not the agent's, returns the same
      body -- which is the proxy the browser actually uses

> **A `success` is the CLI's definition of success.** A verb that catches its own failure prints
> `Error: ...` and still exits 0, so read `output`, not just `status`. AGENTS.md, "The refusal
> contract", is the rule that keeps a verb from doing it; an `Error:` line under a `success` is a
> finding.

---

## Gate 8c -- The Tier-1 routes, against a real org

**This is the agent's half of Gate 6.** Every Python test runs against fixtures at Tier 2, and
Gate 8 runs the two processes against a hub with no tracker -- so `/prs`, `/work-items`,
`/dashboard`, `/dashboard/pipelines/{project}`, the sprint routes and `suggest` were carried from a
package where they worked, and no suite runs them against a live tracker. "Carried intact" is an
assumption until this gate is run. This gate needs what Gate 6 needs: `az login`, an
org whose `status` is `active` and whose `projects` are declared, and at least one open work item
and one open pull request of your own in it.

With the agent up and `tkSwitchSpace` on that org, the claim is that **each Tier-1 card on `/` shows
what the CLI verb beside it prints** -- same rows, same count, from the same `az`:

```powershell
tkEnv                                   # Tier 1, and Identity resolved -- the routes filter by it
tkMyWork                                # against the My Work card
tkMyPRs                                 # against the My Pull Requests card
tkDashboard                             # against the dashboard's counts and pipeline runs
```

```bash
curl -s localhost:4100/api/env | python3 -c 'import json,sys; e=json.load(sys.stdin); print(e["tier"], e["identity"])'
curl -s localhost:4100/api/work-items | python3 -c 'import json,sys; b=json.load(sys.stdin); print(b["count"], b["reason"])'
curl -s localhost:4100/api/prs        | python3 -c 'import json,sys; b=json.load(sys.stdin); print(b["count"], b["reason"])'
curl -s localhost:4100/api/dashboard  | python3 -c 'import json,sys; b=json.load(sys.stdin); print(b["tier"], b["pr_count"], b["work_item_count"], b["reason"])'
```

- [ ] `/env` reports `tier: 1` and the same address `tkEnv` shows under Identity
- [ ] `/work-items` lists the ids `tkMyWork` lists, no more and no fewer, and `reason` is `null`
- [ ] `/prs` lists the PRs `tkMyPRs` lists, author and reviewer both, and `reason` is `null`
- [ ] `/dashboard`'s `pr_count` and `work_item_count` are those two counts, and
      `/dashboard/pipelines/<project>?repo=<repo>` returns the runs `tkDashboard` prints for that
      project -- open the project's tab on `/` and compare the rows
- [ ] On `/`, the My Work, My Pull Requests and dashboard cards show exactly those rows. The
      `Updated` column on My Work matches the work item's changed date in ADO
- [ ] `/daily` shows the week's cards, and every row is a card `tkStatus` lists for this org (Daily
      is built from the cards' own dates, not from `az`, so this is the one card on the page that
      must NOT change when `az` goes away below)
- [ ] If the org has `features.sprintAwareness: true`, `/stress-status` answers with the sprint
      rather than `enabled: false`, and the Sprint card on `/` renders it

Then the degradations the fixtures cannot reach, because they need a real `az` to fail in a real
way. Each is an empty card **with a stated reason**, never a silently empty one:

```powershell
az logout                               # then, in the SAME shell the agent runs in, or restart it there
```

- [ ] `/prs` and `/work-items` answer `count: 0` with a `reason` that names the `az` command and
      the project it was asked about, and the cards on `/` show that sentence under the empty state
- [ ] `az login` again: the next fetch (after the 45-second probe TTL, or `GET /api/env?refresh=1`)
      is back to the rows above, with `reason: null`
- [ ] On an org whose `hub.json` entry has no `projects` (an org added through `Config` or the
      Configuration card is one), the three routes
      answer `No projects configured for <slug>` and ask `az` nothing

And `suggest`, the one model call in the ADO core, with a card in `current/` that has an open
review thread (Gate 6 leaves one):

```bash
curl -s -X POST localhost:4100/api/pr-comments/<card>/suggest -H 'Content-Type: application/json' \
  -d '{"thread_id":<id>,"comment_text":"<the comment>","file_path":"<path>","line":1,"reviewer":"bot","code_suggestion":""}'
```

- [ ] With `ANTHROPIC_API_KEY` unset in the agent's environment: **412**, and the detail names the
      variable -- `/env`'s `anthropicConfigured` said `false` beforehand
- [ ] With it set: 200, and a `recommendation` of `take`, `reject` or `modify` with a `draft_reply`
      under forty words -- the prompt it sent is `agentic/pr-suggest.prompt.md`, so an edit to that
      file's rules changes the next answer without a restart; `/env`'s `aiModel` is the model it sent
      (`ai.model` in config)
- [ ] `POST /api/pr-comments/<card>/save` is **404**: the route is retired, and the page posts a reply
      as `ReplyPR`, through the bridge

Record the org, the date and the counts in the run record below. A row that could not be checked
because the org lacks the thing (no pipelines, no open PR) is written as **not checked**, not as
passed.

---

## Gate 9 -- The growth module, on and off

Everything here needs a `config.local.json` at the **repo root**. Set the flag **top-level**, never
inside an `spaces[]` entry:

```jsonc
{ "promptsRoot": "Tests/fixtures/hub", "activeOrg": "test", "features": { "growth": true } }
```

**On.** Start a *fresh* shell -- module verbs are not in the autoload manifest, so they resolve
after an import and not before:

```powershell
pwsh -NoProfile -Command "Import-Module ./Prompt20Toolkit/Prompt20Toolkit.psd1 -Force; tkMenu -All"
pwsh -NoProfile -Command "Import-Module ./Prompt20Toolkit/Prompt20Toolkit.psd1 -Force; tkNewGrowth -Help"
```

**Expect:** `tkMenu -All` lists six more commands than it did with no flag -- `NewGrowth`,
`NewWorkReview`, `PublishWorkReview`, `WorkReview`, `LogPeerReview`, `UpdateResume` -- and each one answers `-Help`
with a usage line carrying **your** prefix, not a literal `{cliPrefix}`.

- [ ] All six verbs appear in `tkMenu -All`
- [ ] All six answer `-Help`, in the calling prefix

Then the web half, with `tkWeb -Dev` up and the fixture hub configured:

```bash
curl -s localhost:4100/api/growth
curl -s localhost:4100/api/reviews
```

- [ ] `/api/growth` returns the fixture's three artifacts -- a training, a presentation and a goal
- [ ] `/api/reviews` returns the one fixture review
- [ ] A **Growth** nav entry is in the browser, and `/growth` renders the three artifacts
- [ ] `/skills` renders `resume/resume.md`
- [ ] `/review` renders the review archive rather than "No reviews yet"

**Off.** Delete the `features` block -- restart nothing, the agent re-reads config per request -- and
start one new shell for the CLI half:

```bash
curl -s -o /dev/null -w '%{http_code}\n' localhost:4100/api/growth      # expect 404
curl -s -o /dev/null -w '%{http_code}\n' localhost:4100/api/reviews     # expect 404
curl -s -o /dev/null -w '%{http_code}\n' localhost:4100/api/resume      # expect 404
cd web && npm run smoke
```

- [ ] Those three, plus `/api/review-preview` and `/api/resume-preview`, return **404 -- not 403**
- [ ] `tkMenu -All` is silent about all five verbs, and `tkNewGrowth` is **not recognised**
- [ ] No **Growth** nav entry in the browser, and no **Meetings** nav entry either
- [ ] `npm run smoke` passes every check and prints `smoke: clean (modules=off, viewport=desktop)`
- [ ] `/review` reads "No reviews yet" **without an error** -- that page is an ADO card whose data
      growth serves, and this is the design rather than a failure

> The agent needed no restart between the two halves of this gate. If it did, that is a finding:
> the gate is a per-request dependency, not a mount-time decision. The smoke makes this flip
> itself: `npm run smoke -- --studio` sets `features.growth` true then false through `PUT /api/config`
> under one running agent and asserts the Growth nav entry comes and goes on a reload.

## Gate 9b -- The same thing from a browser, with both flags on

Gate 9's "off" half is proven twice over -- by `curl`, and by the smoke's default mode. Its "on"
half is proven by `npm run smoke -- --modules=on`, the repeatable version of driving it by hand.

Restart the agent with both flags on, through its environment -- as a test run, so no
`TEAMS_WEBHOOK_*` reaches it even when this machine's `.env` holds one, and with
`config.local.json` untouched:

```bash
tkWeb -Dev -Fixture -Modules on
cd web && npm run smoke -- --modules=on        # or: npm run smoke:modules
```

Unsetting the webhooks in your shell is **not** the recipe: the agent is started by `tkWeb`, which
imports the module, which reads `.env`. If the agent does hold one, the smoke refuses before it
opens a browser and names it.

**Expect:** every line `PASS` (the count is in `docs/TESTING.md`) and
`smoke: clean (modules=on, viewport=desktop)`.

- [ ] A **Growth** nav entry, and `/growth` lists the fixture hub's three artifacts by title
- [ ] `/skills` renders
- [ ] A **Meetings** nav entry, and `/communication` lists the three fixture sessions with their
      stages -- Plan, Prep, Retro
- [ ] The retro session's send button is **present, disabled, and says `Sending off on this server`**
      (`Webhook not set` on a server not started as a test run)
- [ ] No page errors across the six routes

> The send button is never pressed, by the runner or by you. A press posts to a real webhook, and
> the engine takes whatever is in the environment at face value. The assertion is the disabled
> state and the variable's name -- an enabled button here means a live webhook is configured, and
> that is a reason to stop, not to continue.

---

## Gate 10 -- The communication module, and its second gate

```jsonc
{ "promptsRoot": "Tests/fixtures/hub", "activeOrg": "test", "features": { "communication": true } }
```

**On.** From a fresh shell:

```powershell
pwsh -NoProfile -Command "Import-Module ./Prompt20Toolkit/Prompt20Toolkit.psd1 -Force; tkMeetingAgenda -Help"
```

- [ ] `tkSendTeams`, `tkNewMeeting` and `tkMeetingAgenda` appear in `tkMenu -All`
- [ ] All three answer `-Help`, in the calling prefix
- [ ] `curl -s localhost:4100/api/manager` returns the fixture's three sessions, newest first
- [ ] A **Meetings** nav entry is in the browser, and `/communication` renders the card
- [ ] An old bookmark still works: `/growth/1on1/2026-02-05.md` redirects to
      `/communication/1on1/2026-02-05.md` with the filename intact

**The second gate -- the env var.** This is the one that is easy to mistake for a broken install.
With `TEAMS_WEBHOOK_MANAGER` **unset**:

```bash
curl -s localhost:4100/api/env | python -c "import json,sys; print(json.load(sys.stdin)['communication'])"     # macOS/Linux: python3
```

- [ ] `/env` has a `communication` block, and its one recipient reads `"configured": false`
- [ ] The block **names the variable** (`"webhookEnv": "TEAMS_WEBHOOK_MANAGER"`) and does not
      contain a URL anywhere
- [ ] On a Retro-stage session, the send button is **visible and disabled**, with the reason on the
      line below it reading `Webhook not set` and `TEAMS_WEBHOOK_MANAGER` named only in the info
      icon beside it -- not hidden, and not an error. The System page's Environment card reads the
      same phrase on that recipient's row, under *Teams messages*
- [ ] `tkSendTeams manager 'test' -WhatIf` prints the same refusal, names the variable, and
      **exits 0** -- an unset variable is a configuration fact, not a failure

Then set the variable to anything and re-read `/env`:

- [ ] `"configured"` flips to `true` and the button enables at the Retro stage

> **Do not press it, and do not run `tkSendTeams` without `-WhatIf`, unless you mean to send.**
> `POST /api/comms/send` posts to whatever URL that variable holds, at face value. `-WhatIf` (or
> `"dryRun": true` on the body) runs every gate and formats the markdown without posting.

If you do mean to send, once: the file records it. On `ok` the page appends
`Sent to manager: <ISO date>` under `## Sent` through the `PUT`.

- [ ] A real send appends one `Sent` line to the session file, and leaves the agenda untouched

**Off.** Delete the `features` block:

```bash
curl -s -o /dev/null -w '%{http_code}\n' localhost:4100/api/manager        # expect 404
curl -s -X POST -o /dev/null -w '%{http_code}\n' localhost:4100/api/comms/send \
     -H 'Content-Type: application/json' -d '{}'                           # expect 404
```

- [ ] `/api/manager` and `POST /api/comms/send` return **404 -- not 403**
- [ ] `/env` has **no** `communication` block at all
- [ ] `tkMenu -All` is silent about all three verbs, and `tkSendTeams` is **not recognised**
- [ ] No **Meetings** nav entry in the browser

---

## Gate 10b -- The deck module

Web-only, so there is no CLI half to this gate -- and it has the one check in this file that no
suite can ever make: whether it SOUNDS right.

```powershell
tkConfig -Set features.deck=true
tkEnv          # Deck module   on -- web UI only -- it adds no verbs
tkWeb -Dev
```

- [ ] **Growth** has a **Decks** card beside Reviews and Goals, listing one deck: *Trailer -- The
      Connected Deck Universe*, 19 slides, with an approximate length and the four state filters
- [ ] The arrow opens `/deck/connected-deck-trailer` **full screen** -- no Toolkit nav bar around it
- [ ] Arrow keys move through the slides; the counter reads `n / 19`
- [ ] **It speaks.** Press the sound at the bar's right end, and the slide is read aloud; in the
      gear's **Voice** sheet switch **Jenny** to **Brian** and the voice changes. No key, no
      server, no network call but the mp3
- [ ] In the same sheet, **Mode** reads **Paging**; choose **Audiobook** and close it: the counter
      becomes the play ring and the deck turns its own slides. Exit and open the deck again: it
      opens in Audiobook. Turn **Narration** off: the mode row goes dead and reads Paging
- [ ] **Exit** returns to Growth
- [ ] `/deck/connected-deck-trailer?present=1` is the podium: the presenter's bar (Exit, the
      arrows and counter, speaker notes, fullscreen -- no sound, no voice), notes open in a second
      window, and the deck window is silent
- [ ] `tkConfig -Set features.growth=false`: the Growth tab goes and a **Decks** tab appears in its
      place -- the flag never shows nothing. Set it back
- [ ] `tkConfig -Set features.deck=false`: no Decks card, no Decks tab, and `/deck/connected-deck-trailer`
      is not a route

> The first load fetches no deck code: the engine, the deck and its 38 voice files are a chunk
> requested when a deck card or route is shown. With the browser's network panel open on Home, there
> is no `DeckHost` or `.mp3` request until you go to Growth.

---

## Gate 11 -- Cold start

The real test, and the only one that proves the documentation.

On a machine that has never run this: clone, then follow **`README.md` and the documents it links**
alone -- no spec, no notes, no memory of how it works -- and take one real card from scaffold to
archive. Then bring up the web half the same way, from the README, `docs/QUICKSTART.md` and
`web/README.md` only.

- [ ] Clone and install using only the README
- [ ] Complete a full card without consulting anything else
- [ ] Bring up the agent and the web UI from the docs alone, and see your own cards in a browser
- [ ] Switch on a module from `docs/modules/README.md` alone -- find the flag, find that it is
      top-level, restart the right thing, and get the verbs, the routes and the nav entry
- [ ] Every point where you had to guess is a README defect -- fix it in the same session

## Gate 12 -- Windows install and test

Gate 11 run on Windows, from nothing, and then the parts only Windows can prove. This is the Windows
run's whole job: the host that built the change builds and records; the Windows host verifies here
and records each row in the run table at the foot of this file. It exists because the Compat suite
checks Windows PowerShell 5.1 *syntax* statically and nothing on macOS or Linux can *run* 5.1.

**Two hosts, every time.** Windows PowerShell 5.1 (`powershell.exe`) is the floor; PowerShell 7
(`pwsh`) is the daily shell. A gate that passes in one and not the other has failed.

**A row that sets `PROMPTS_ROOT` or `P20_ACTIVE_SPACE` starts a fresh shell with them already set**
-- `pwsh -NoProfile -Command "$env:PROMPTS_ROOT = '<scratch>'; tk..."`, and the same in
`powershell.exe` -- rather than exporting them into a window that has already loaded the toolkit. The
next verb does re-read a changed override the way it re-reads a changed `config.local.json`
([Configuration](docs/CONFIGURATION.md), "Overrides from the environment"), but a fresh shell is the one
shape where every line of the row was read from the same hub, and nothing in the walk can land in the
real one.

**The three runs are one line:** `tkTest` runs the agent's `pytest`, the CLI runner and the web UI's
`npm test` in order, each with its own environment, and prints one summary and one verdict -- a half
that cannot run is named SKIPPED, not passed -- and writes all three into `test-summary.<machine>.json`,
in the machine's test-history folder (`docs/TESTING.md`, at its head). The rows below that name `tkTestToolkit`,
`python -m pytest Tests/` or `npm test` are the one-half form of the same runs.

- [ ] **Clone from nothing.** A fresh clone, then `README.md` and the Quick start it links
      alone: install prerequisites they name, nothing they do not (`git`, `pwsh`, `az`, Node,
      Python -- `docs/QUICKSTART.md`, "Requirements", says which are optional and for what)
- [ ] **Autoload on both hosts.** `tkInstallAutoload` (or `Install-ToolkitAutoload.ps1` before the
      verbs exist), then open a fresh `powershell.exe -NoProfile` **and** a fresh `pwsh -NoProfile`:
      `tkMenu` answers in both. Gate 1's note about the two module directories is the usual failure
- [ ] **The suite on 5.1.** `tkTestToolkit` in `powershell.exe`, full pass, count read from
      `test-results.<machine>.log` in the machine's test-history folder (latest row per suite). Then again in `pwsh`. Both totals go in
      the ledger next to the other host's; a suite that passes only on 7 is a 5.1 defect, filed
- [ ] **Configure against the real hub.** `config.local.json` with `promptsRoot` at
      your real hub and your real `activeOrg`; `tkSetup` green; `tkStatus` lists the
      org's `current/`
- [ ] **One real card through the bridge.** `tkAgent`, then `POST /api/cmd/Archive` (or the
      Archive button in the web UI) on a card you want archived: the file moves and carries
      `**Closed:**`, exactly as `tkArchive` writes. `tkArchive` on a second card for the
      side-by-side
- [ ] **Agent and web cold start.** Python (`agent/requirements-dev.txt`), `npm ci` and
      `npx playwright install chromium` from `README.md` and `web/README.md`
      alone; `tkWeb -Dev`; `tkWeb -Status` reports both; your real cards render; `npm run smoke`
      clean against the fixture hub in **both** modes (see Gate 8 and Gate 9b); then `tkWeb -Stop`
      and confirm **nothing** is left on the dev port (`lsof -nP -i:5174`, or
      `Get-NetTCPConnection -LocalPort 5174` on Windows). Docker: `tkWeb`
      (no `-Dev`) if Docker Desktop is present -- Gate 12b below is the other host's transcript to compare
      against; record the result either way
- [ ] **Modules on and off, on 5.1.** Top-level `features` both true: `tkMenu` in
      `powershell.exe` lists the eight growth and communication verbs and each answers `-Help`,
      `/growth` and `/communication/...` render, and `npm run smoke -- --modules=on` passes every
      check; both false: none of the eight in `tkMenu`, 404s, and `npm run smoke` passes every
      check. `TEAMS_WEBHOOK_MANAGER` unset for all of it. *The smoke holds the browser half
      for every module flag, each alone on: `npm run smoke -- --matrix` (the 5.1 menu half is still walked
      by hand).*
- [ ] **Windows-only seams.** Paths with spaces and backslashes in `promptsRoot`; a hub on a
      different drive letter; **a git-history read under 5.1** -- `tkNewWorkReview -StartDate
      <YYYY-MM-DD> -EndDate <YYYY-MM-DD>` in `powershell.exe`, with `features.growth` on and
      `promptsRoot` pointing at a hub that **is** a git repository (`Tests/Test-GenerateReview.ps1`
      builds a throwaway one the same way: `git init`, cards under `<org>/archive/`, commits dated
      with `GIT_AUTHOR_DATE`/`GIT_COMMITTER_DATE`), asserting
      `reviews/<slug-set>/<year>/<start>_<end>/review.md` appears under the hub with the window's
      cards in it -- the scaffold is built from `git log`, which is the read this row is about;
      **the bridge under `powershell.exe` only** --
      remove `pwsh` from `PATH` for the agent's process, start `tkAgent`, confirm
      `/api/env`'s `bridgeHost.resolved` is `powershell`, and archive a card through the UI: the
      file must move and carry `**Closed:**` exactly as it does under `pwsh`. With **neither** host
      on `PATH`, `bridgeHost.resolved` is `null` and `POST /api/cmd/Env` answers `status: error`
      naming both names, never `rejected`; line endings in files the CLI writes (`**Closed:**`
      stamp, `Sent to manager:` line) -- CRLF must not break the parsers on either side
- [ ] **Every guess and every failed row is an issue, not a fix.** File it as a GitHub
      issue with `agentic/new-issue.prompt.md` -- what you saw, on which host, on which commit. The
      host that built the change triages; fixes come back the same way. The Windows run is verification-only from here: it files, it does not build

**Expect:** every row checked on both hosts, recorded in the run table below with the machine
name and both suite totals, and every defect filed as a GitHub issue.

### A cold-start walk on Windows

Three things a Mac or Linux walk never meets, and that cost a cold Windows walk time the first
time. Python as `python` or `py -3`, and the port check, are already above and in `docs/TESTING.md`.

- **Walk from a short path.** Clone into something like `C:\wt\p20cold` or `$env:TEMP\p20cold`, never
  a deep folder: `node_modules` under a long path hits the Windows path-length limit and `npm ci`
  fails partway. Set `$env:PSModulePath` to that folder **inside the shell that runs the walk** and
  import the manifest from it (AGENTS.md, "One toolkit per shell"). Forward slashes are fine in git
  and in pwsh. Use `pwsh` 7 for the walk itself; 5.1 is for the rows that name it.
- **Give the walk its own `web.agentPort` from the start.** Windows lets two processes bind the same
  port, and `localhost` then answers from the other one, so a cold walk can quietly talk to your real
  agent. Set `web.agentPort` in the walk's `config.local.json`, and check which agent answers
  `/api/health`: it names its package root, which must be the scratch folder. The agent prints its
  own hint when another agent already holds the port (`Scripts/Start-Agent.ps1`). To end a stray one,
  `Stop-Process -Id <pid>` takes the place of `kill`.
- **Stop the servers before removing the worktree.** Windows locks files in use, so
  `git worktree remove` fails with "permission denied" or "directory not empty" while the dev
  server, the agent or the shell itself is inside the folder. `tkWeb -Stop`, change directory out of
  the folder, then remove it.

### Rows added by a fix

A fix built and tested on one host that only another machine can CONFIRM leaves its check here, in
the same commit (AGENTS.md, "A fix its own host cannot confirm leaves its check in VERIFY.md"). Each row
names the command, what you should see, and the issue it closes. A row stays until a verification run confirms
it and records that on the issue. Then the row moves into the gate it belongs to, or goes if a suite
now covers it on Windows too. `tkStandup -Walk` is the way to read this gate on the verifying host: it prints each `verify-close` issue with the row below that names it, by issue number.

Since 12-2026 no Windows machine walks these rows. A row whose Windows proof is a suite both Windows CI jobs run is
closed on that run, and says which. A row's real-service half -- a real pull request, organization, session, model
or Docker -- needs no Windows console, and is under "Walked on a Mac: the real-service rows" at the end of this list.
The rows only a Windows console can prove stay open, and are a
[known gap](docs/KNOWN-GAPS.md#windows-only-verification-rows-have-no-host).

- [ ] **A relative link archived stays relative, and a host without the symlink privilege refuses first.** On Windows
  PowerShell 5.1 with a scratch hub, make `design/idea.md` a RELATIVE symbolic link to `../elsewhere/idea.md` (a note with an
  `id:`), run `tkMoveDesign idea -To Archive -Hub`, then `(Get-Item design/archive/idea.md).Target`: you should see
  `..\elsewhere\idea.md` (a RELATIVE target, never `C:\...`), the note readable and carrying `**Closed:**`. Then, on an account
  without the symlink privilege (Developer Mode off, not elevated), run the same move on a fresh relative link, and you
  should see `<path> is a relative link, and a link to it could not be made in its new folder: ...`, exit 2, the link still
  in `design/` and nothing in `design/archive/`; `tkArchive` of a card that is a relative link answers the same, with no
  `-r1` rename made first. Closes #698.
- [x] **The card-id table reads the same on Windows PowerShell 5.1.** On the Windows PC, in `powershell.exe`,
  `tkTestToolkit -Archive` passes, including its "The id rule agrees with the shared table" rows
  (`Tests/fixtures/parsers/card-ids.json`: digits of other scripts, a number past the 64-bit range, and the Kelvin sign, the
  dotted and dotless I and the long s in a type prefix, each no id), and `tkArchive 9223372036854775808` answers
  `No card with id '9223372036854775808' in current/ or backlog/.` with exit 2 and no conversion error. Closes #1114.
  Proved by CI rather than by hand: Verify on 77a2a3ea, the run #1183 (merged as bf2087fd) rested on, where both Windows
  jobs (PowerShell 7 and Windows PowerShell 5.1) passed the Archive suite whole -- every row of "The id rule agrees with
  the shared table", and `Archive 9223372036854775808` typed as a verb exiting 2 with the stated sentence and no
  conversion error. A row whose whole check is a suite both Windows jobs run closes at merge on that CI evidence; the
  row stays as the record.
- [ ] **The agent's reads on Windows, gh and az.** On the Windows PC, with the agent up and a GitHub Space active,
  `python Tests/test_child_windows.py` passes all three (the Windows CI job runs the same file), then open the Design
  tab and search for `a&b` and for `"quoted"`, and you should see an ordinary result or none, with the tab still
  answering. On an Azure DevOps Space, `tkDashboard` and the web UI's work items list as before; `az` still answers.

- [ ] **`Land` and `az.cmd` on Windows.** On the Windows PC, on an Azure DevOps Space, `tkTestToolkit -Land` passes,
  including its two `.cmd` rows, which run only there. Then `tkEditItem <id> -Title "R&D work"` with `-WhatIf` off on a test
  item: the title arrives whole, because an argument with a space is quoted. And `tkLand` on a real merged pull request of
  this Space still works.

- [ ] **`npm ci` asks nothing about install scripts on Windows.** On the Windows PC, in `web/`, `git diff package.json`
  first: a local `allowScripts` edit from approving `@parcel/watcher` or `unrs-resolver` by hand is thrown away with
  `git checkout -- package.json` before the pull. Then delete `node_modules`, run `npm ci`, and you should see no
  `npm warn install-scripts` lines. `npm install-scripts ls` prints `No packages with unreviewed install scripts.`,
  `git status` is clean, and `npm test` and `npm run lint` are green with the web line `docs/TESTING.md` states.
  Closes nothing on its own: #190 closes at merge. The Windows CI job runs the same `npm ci` (no install-scripts
  warning), the browser smoke, `npm test` and `npm run lint` (Refs #891); a local `allowScripts` edit and
  `npm install-scripts ls` on a machine that approved scripts by hand are what remain for this row.

- [x] **The web UI's Node floor holds on Windows.** On the Windows PC, `node --version` in a fresh shell. Below
  24.22.0, `cd web; npm ci` prints `npm warn EBADENGINE` naming `required: { node: '>=24.22.0' }`; then
  `nvm install 24` and `nvm use` with the version it installed, and `npm ci; npm test` on 24.22.0 or later: no
  `EBADENGINE`, and the web line matches `docs/TESTING.md`'s. Record the version in `docs/QUICKSTART.md`'s Node
  row. Follows #182, which closes at merge: the Mac proved the floor.
  CONFIRMED on Windows: `node -v` read 24.22.0, and a full `npm test` ran with no `SIGSEGV` and no "failed to
  run": 1775 of 1776 passed, the one failure a `findBy*` timeout at `MilestonesPage.test.tsx:211` (#192, which
  raises the wait); run alone, both MilestonesPage suites passed, 28/28 (20 + 8).

- [x] **A save from the browser keeps a session's line endings.** In a scratch hub with
  `communication` on, `NewMeeting -Date 2026-10-20` from a fresh shell writes an LF session. Make the hub a git
  repository with `core.autocrlf` off (with it on, git hides the difference) and commit it, start the agent,
  save that session once with `PUT /api/manager/2026-10-20.md` and `{"since": "notes"}`, then run
  `git diff --stat` in the hub. You should see only the edited lines changed (a few insertions and
  deletions), not every line of the file, and `git diff` shows no `^M`. Repeat on a session whose
  lines end CRLF: it stays CRLF.
  CONFIRMED on Windows: an LF session saved through the agent changed only its edited lines and gained no CR.
- [x] **A git refusal reads the same under Windows PowerShell 5.1: ThreadHash's script and Portability.** In
  `powershell` (5.1), with the module imported and `$ErrorActionPreference = 'Stop'` set in the shell, stand OUTSIDE
  any git repository (`cd $env:TEMP`) and run `tkThreadHash <id>` for a card in `current/`. You should see
  ThreadHash's own sentence (`Error: Not in a git repository` and its `Hint:`) with `$LASTEXITCODE` of 2 -- never a
  `NativeCommandError` naming `git`, and never the generic `Error: exit code` block. The Portability summary names
  no `D3J7 follow-up`. Status and the typed cases are the next row. Closes the git sweep merged as PR #78.
  Proved by CI rather than by hand: Verify run 47962227317, on a tree identical to main at dcbc47d8, where both
  Windows jobs ran these cases (the ThreadHash suite runs `Thread-CommitHash.ps1` in its own host from a folder that
  is no repository, so the `ps51` job read git's refusal, the sentence and exit 2 on 5.1; Portability's `no
  allow-list entry is left marked D3J7 follow-up` passed in both). A fix whose Windows proof is a suite both Windows
  jobs run needs no row here; the row stays as the record.
- [ ] **A git refusal reads the same under Windows PowerShell 5.1: Status and the typed verbs.** In `powershell`
  (5.1), with the module imported and `$ErrorActionPreference = 'Stop'` set in the shell, stand OUTSIDE any git
  repository (`cd $env:TEMP`) and run `tkStatus`: Status's table with exit 0, never a `NativeCommandError` naming
  `git`. Then `tkTestToolkit -GitRoot -ThreadHash -Update -Status` on that host: green. The Status, GitRoot and Update
  suites and ThreadHash's "typed as a verb" section start their verbs in `pwsh`, so the `ps51` job runs those verbs
  on PowerShell 7. This row closes on CI once those suites leave the list in Portability's Clause 22: they then type
  through `Invoke-P20TestHost`, so their verbs run on 5.1 under the `ps51` job. Refs the git sweep merged as PR #78.
- [x] **The joined standup reads the same under Windows PowerShell 5.1: the joined fill.** In `powershell` (5.1)
  run `tkTestToolkit -Rituals -Consts`: green, with every `joined-*` row passing -- the together case's
  `standup-joined-together.txt`, `.work.txt` and `.brief.txt` byte for byte. The typed Space is the next row, and
  the real Space a Mac row below. Closes Feature V2C7 (the standup reads both records).
  Proved by CI rather than by hand: Verify run 47962227317, on a tree identical to main at dcbc47d8, where both
  Windows jobs ran these cases (the `joined-*` rows fill and render in the Rituals suite's own host, so the `ps51`
  job read them and their goldens on 5.1). A fix whose Windows proof is a suite both Windows jobs run needs no row
  here; the row stays as the record.
- [ ] **The joined standup reads the same under Windows PowerShell 5.1: the typed Space.** In `powershell` (5.1)
  run `tkTestToolkit -Rituals -Billable`: green, the typed GitHub Space with scratch cards printing a `Widgets` tile
  and a `Check` line. The Rituals and Billable suites start their verbs in `pwsh`, so the `ps51` job runs them on
  PowerShell 7. This row closes on CI once those two suites leave the list in Portability's Clause 22: they then
  type through `Invoke-P20TestHost`, so their verbs run on 5.1 under the `ps51` job. Refs Feature V2C7.
- [x] **What moved, and the window, read the same under Windows PowerShell 5.1: the joined fill.** In
  `powershell` (5.1) run `tkTestToolkit -Rituals -Consts`: green, with `joined-counts`, `joined-not-billable-counts`
  and `joined-window-three-days` passing -- their motions, counts and goldens byte for byte. The typed `-Since` rows
  are the next row, and the real Space a Mac row below. Closes Feature RC6D (the standup says what moved).
  Proved by CI rather than by hand: Verify run 47962227317, on a tree identical to main at dcbc47d8, where both
  Windows jobs ran these cases (the three `joined-*` rows in the Rituals suite's own host, so on 5.1 in the `ps51`
  job). A fix whose Windows proof is a suite both Windows jobs run needs no row here; the row stays as the record.
- [ ] **What moved, and the window, read the same under Windows PowerShell 5.1: the typed `-Since` rows.** In
  `powershell` (5.1) run `tkTestToolkit -Rituals`: green, with the typed `Standup -Since` rows (a day forty days back
  saying the issue closed a month ago, a day after today and `-Since yesterday` each exit 2 with one `Error:`
  block). The Rituals suite starts its verbs in `pwsh`, so the `ps51` job runs them on PowerShell 7. This row closes
  on CI once the Rituals suite leaves the list in Portability's Clause 22: it then types through
  `Invoke-P20TestHost`, so its verbs run on 5.1 under the `ps51` job. Refs Feature RC6D.
- [ ] **A card's move between backlog/ and current/ keeps its bytes under Windows PowerShell 5.1.** In `powershell`
  (5.1), with `core.autocrlf=true` in a git hub, `tkNewPrompt -Title 'Plan it' -Type Task` (it lands in the Space's
  `backlog/`), then hash it -- `Get-FileHash <backlog path>` -- and run `tkMove <id> -To Active`, `tkMove <id> -To Backlog`
  and `tkMove <id> -To Active` again, hashing after each. You should see the same hash every time: a folder move is a
  rename, never a rewrite -- no BOM gained, no CRLF introduced into an LF card, no CRLF card turned LF. Then save the
  card in Notepad as CRLF and repeat the round trip: still one hash. Then `tkThreadHash <id> -Hash abc1234` on a card
  moved back to `backlog/`: it lands in `current/` with the bullet, still CRLF, no lone LF. Finally
  `tkTestToolkit -Move -ThreadHash -Status -Consts` on that host: green. Closes Feature 2A6G (a backlog of cards).
  No CI job closes this row: the Move suite holds a move to the bytes of an LF card, but has no CRLF round trip,
  and it types its verbs in `pwsh`, so the `ps51` job runs them on PowerShell 7.
- [ ] **StartWork -Launch returns through a pipe under Windows PowerShell 5.1.** With Claude Code installed
  (`claude` on the PATH -- `tkEnv` shows **StartWork launch** `on`), `features.solitaireAgile` on in a GitHub
  Space answered `agents`, and a card in `current/` whose `**Assigned:**` line says `sonnet`, `cd` into your clone
  of the Space's repository and run `powershell -NoProfile -Command "tkStartWork <id> -Launch" | findstr /n "^"`,
  then the same with `pwsh -NoProfile -c`. You should see each return within a second or two with
  `Launched ... on sonnet: PID <n>.`, the worktree under `.claude\worktrees\startwork-...` and the log under
  `.git\startwork\` -- never a wait for the session to end -- and `Get-Process -Id <n>` still running afterwards.
  Repeat with an npm-installed `claude.cmd` first on the PATH if you have one: it starts the same way (the prompt
  is the session's stdin, never an argument cmd.exe would cut at a newline). Then `tkTestToolkit -StartWork` on
  that host: green, its launch half named as a skip. Closes Feature MA6P (StartWork -Launch).
- [ ] **A server's log keeps filling after the launcher returns, on macOS and Linux.** `tkAgent` (or
  `tkWeb -Dev`), then load a page that makes the agent log a request, then read `agent.log` at the package root:
  you should see request lines written after `tkAgent` returned, not only its startup lines. Proved on macOS
  by the probe that found it (a child writing after its launcher exited); Linux is the other host.
  Closes the launcher half of Feature MA6P.
- [ ] **Status reads every card's day from one git log under Windows PowerShell 5.1.** From
  `powershell.exe` (not `pwsh`), in a hub that is a git repository, run `tkStatus` and then open Home in the
  web UI (or `GET /api/status`): every card in `current/` shows the same Modified day in both, the day of the
  newest commit naming it, and a card never committed shows today's file date. Then rename one card's file by
  hand to a name with a letter outside ASCII (`Task1-café.prompt.md`), commit it, and run `tkStatus` again from
  `powershell.exe`: that card shows the commit's day, not its file time. `tkTestToolkit -PromptStatus` proves
  the table under pwsh on both hosts; this row is the 5.1 parse of git's quoted names in
  `Scripts/Get-PromptStatus.ps1`. Closes Task 4EF6.
- [ ] **`tkTest` finds the test venv's pytest on Windows.** With a venv at `%USERPROFILE%\.venv-toolkit` (or
  `.venv` in the package) that has `pytest` and `httpx` (`agent\requirements-dev.txt`), and a PATH `python` that
  lacks pytest, run `tkTest -Half agent` from a shell without the venv on PATH. It runs pytest, and its summary
  row ends `[via ~/.venv-toolkit/Scripts/python.exe]` (`.venv/Scripts/python.exe` for a package venv; the code
  prints forward slashes and a leading `~`, never the machine's path). Rename the venv away and it falls back to
  `[via python (PATH)]`, or skips with the reason when that python lacks pytest. `tkTestToolkit -TestAll` stubs
  the venv case on POSIX only. Closes the pull request that added the venv search (#116).
- [ ] **Ten minutes to your own board, on a machine that has never seen the product.** The row the 1.4.0
  release is judged by (`docs/ROADMAP.md`, M4). On a machine with no ToolKit, no hub and no
  `config.local.json` -- never a clone of the builder's -- with a stopwatch running from the clone: clone the
  repository, and in the clone type the README's first three lines, `Import-Module ./utilities.psm1 -Force`,
  `tkInstallAutoload`, `tkStart`, and nothing else. No account is asked for anywhere. The browser opens on the
  Demo board: *Start here: pull me onto the board* alone in **Backlog**, and four tutorial cards in **To do**.
  Walk them in order, by the cards' own words and nothing else: drag the first to To do; tick every box on
  *Open me and tick my boxes*; write a finding on *Find out one thing and write it down* and tick its box;
  drag *Say "look at this"* to Waiting; drop *Drop me on Done* on Done, then the three finished ones. You
  should see the **To do** lane empty, and the last card's closing line pointing at the **+** -- inside ten
  minutes of the clone. Any step where the card's words were not enough is a defect, filed. The walker writes
  the time here: stopwatch, clone to empty To do: `____` min `____` s, on `________` (host and date).
- [ ] **A product design moves from the Design tab on Windows, staged in a configured checkout.** With a GitHub
  Space whose repository is cloned at a Windows path, run `tkConfig -Set spaceCheckouts.<slug>.path=C:\<clone>`
  (and once more with `~\<clone>` under your profile), then in `powershell` (5.1) and in `pwsh` stand in the hub
  and run `tkMoveDesign <a note> -To Archive -Space <slug> -WhatIf`. You should see `Git root: C:\<clone> (the
  <Space> Space's checkout)` first and nothing written. On the Design tab, the same note's menu offers **Archive
  as shipped**; choosing it shows the staged lines and the suggested `git commit -m "design: ..."`, and `git
  status` in the clone shows the rename staged with no new commit. Set the key to a folder that is not a clone of
  the Space's repository: the menu is **Open on GitHub** alone and the tab's foot says why, naming the key.
  Refs #146.
- [ ] **A review is put away the same under Windows PowerShell 5.1: the suite's half.** In `powershell` (5.1) run
  `tkTestToolkit -WorkReview`: green. The walk through the Reviews card is a Mac row below. Refs #148.
  No CI job closes this row yet: the WorkReview suite types every verb in `pwsh`, so the `ps51` job runs the
  archive, the delete and the `storeSync: git` commit on PowerShell 7 (both Windows jobs run them on Windows paths).
  It closes on CI once the WorkReview suite leaves the list in Portability's Clause 22: it then types through
  `Invoke-P20TestHost`, so its verbs run on 5.1 under the `ps51` job.
- [x] **Land reads the same under Windows PowerShell 5.1: the suite's half.** In `powershell` (5.1)
  run `tkTestToolkit -Land -ThreadHash`: green. The real merge is a Mac row below. Refs the pull request that
  adds `Land`.
  Proved by CI rather than by hand: Verify run 47962227317, on a tree identical to main at dcbc47d8, where both
  Windows jobs ran these cases (the Land suite starts its verbs through `Invoke-P20TestHost`, so the `ps51` job
  typed them in 5.1, its two `.cmd` rows among them; ThreadHash runs its script in its own host, and its "typed as a
  verb" section, which starts `pwsh`, is the open git-refusal row's above). A fix whose Windows proof is a suite both
  Windows jobs run needs no row here; the row stays as the record.
- [x] **Burn -Log reads the same under Windows PowerShell 5.1: the suite's half.** In
  `powershell` (5.1) run `tkTestToolkit -Burn`: green. A real Claude Code folder is a Mac row below. Refs the pull
  request that adds `Burn`.
  Proved by CI rather than by hand: Verify run 47962227317, on a tree identical to main at dcbc47d8, where both
  Windows jobs ran the Burn suite (it types `Burn -Log` in the host it runs in, so the `ps51` job wrote the record
  on 5.1: byte for byte, UTF-8 with no BOM, LF, no `C:\` or `\Users\` path, and every scratch projects file keeping
  its last write time). A fix whose Windows proof is a suite both Windows jobs run needs no row here; the row stays
  as the record.
- [x] **A hub under a folder with a non-ASCII name is found under Windows PowerShell 5.1 (review finding G3 f1).**
  On a Windows account or folder named with an accent (`C:\Users\José\toolkit-hub`, or any folder with `é` in
  it), `tkConfig -Set promptsRoot=<that folder>`, then a new `powershell` (5.1) window: `tkStatus` lists the
  hub's cards, with no `Hub not found` at import, and `tkEnv` names the same path. The `ps51` job proves it on a
  scratch package; the real profile and autoload are a Mac row below.
  Proved by CI rather than by hand: Verify run 47962227317, on a tree identical to main at dcbc47d8, where both
  Windows jobs ran these cases (the NewPrompt suite imports a scratch package whose `config.local.json` names a hub
  under `hub-José`, through `Invoke-P20TestHost`, so on 5.1 in the `ps51` job: `a hub path with a non-ASCII
  character is found (PowerShell 5)` and the card written there). A fix whose Windows proof is a suite both Windows
  jobs run needs no row here; the row stays as the record.
- [x] **A session's non-ASCII text survives its stage changes under Windows PowerShell 5.1 (review finding G4
  f2).** With `features.communication` on, in `powershell` (5.1): `tkMeetingAgenda -Plan`, add a line with
  `Zoë — “fine”` to the session, then `-Prep` and `-Retro`. The line reads as typed after both, in an editor and
  in the web UI's session view. The `ps51` job runs the same on a sandbox.
  Proved by CI rather than by hand: Verify run 47962227317, on a tree identical to main at dcbc47d8, where both
  Windows jobs ran these cases (the MeetingAgenda suite drives the verb in its own host: `two stage changes on a
  non-ASCII session reach retro (PowerShell 5)` and `the session's non-ASCII text is still itself`). A fix whose
  Windows proof is a suite both Windows jobs run needs no row here; the row stays as the record.
- [ ] **gh and az output keeps its non-ASCII text in a Windows terminal (review finding G2 f4).** In a plain
  `powershell` window and in `pwsh`, both on the console's default code page (`chcp` shows 437 or 850, not 65001):
  `tkGetPRComments` on a GitHub Space, on a pull request with a review comment holding `—` and `é`: the card shows both as
  written, not `ΓÇö` or `Ã©`. On an Azure DevOps Space, `tkNewPrompt <id>` for a work item whose title holds an
  `é`: the card's heading spells it. Afterwards `chcp` still shows the code page it showed before.
- [x] **A lone Build Service comment is not triaged under Windows PowerShell 5.1 (review finding G2 f19).** On an
  Azure DevOps Space, in `powershell` (5.1), `tkGetPRComments` on a pull request with a thread that holds one
  Build Service comment on a file: that thread is not among the actionable ones the command counts. The PRComments
  suite runs the filter on 5.1 in the `ps51` job; a real thread is a Mac row below.
  Proved by CI rather than by hand: Verify run 47962227317, on a tree identical to main at dcbc47d8, where both
  Windows jobs ran these cases (the PRComments suite calls the filter in its own host: `a one-comment Build Service
  thread on a file is dropped (PowerShell 5)` in the `ps51` job). A fix whose Windows proof is a suite both Windows
  jobs run needs no row here; the row stays as the record.
- [x] **Route -Assign takes a size under Windows PowerShell 5.1 (review finding G4 f4).** On a connected GitHub
  Space with worker labels, in `powershell` (5.1): `tkRoute <card> -Assign <size>` with `-WhatIf` off on a test
  issue. The size label is set, and the hint never says `is neither me nor a size`. The Triage suite runs the
  same against a stub on 5.1 in the `ps51` job; a real issue is a Mac row below.
  Proved by CI rather than by hand: Verify run 47962227317, on a tree identical to main at dcbc47d8, where both
  Windows jobs ran these cases (the Triage suite types `Route` through `Invoke-P20TestHost`, so in 5.1 in the `ps51`
  job: `-Assign <size> is the -Size write, byte for byte`, with `gh` stubbed). A fix whose Windows proof is a suite
  both Windows jobs run needs no row here; the row stays as the record.
- [ ] **StartWork -Launch leaves nothing of the card in the repository, on Windows with a real session (review
  finding G4 f11).** In a clone of a GitHub Space's repository whose `.gitignore` has no `*.log` line, in
  `powershell` (5.1) and in `pwsh`: `tkStartWork <id> -Launch` for a card sized `sonnet`. `git status
  --untracked-files=all` shows nothing new, and `dir .git\startwork` holds the `.log` and `.err.log`. Note
  whether the `.block.log` is already gone, or whether the launch printed `block: the session holds it open`.
  Once the session has ended, a second launch removes it. The StartWork suite runs the launch on both Windows jobs
  with a stub that exits at once; this row is a session that lives on.
- [x] **A hub under a folder whose name holds brackets works from Windows PowerShell 5.1 (review findings G1 f6,
  G2 f10 and G3 f12).** Copy a hub to `C:\Work [old]\hub` and, in `powershell` (5.1), set `PROMPTS_ROOT` to it in
  that shell. `tkEnv` says `hub.json read`, with the Spaces it declares; `tkStatus` lists the cards; `tkNewPrompt
  <id>` for a card in `current/` returns it unchanged; `tkArchive <id>` moves it. The NewPrompt suite types the same
  verbs against a scratch hub in such a folder on the two Windows jobs, one per host. The `~` path is the next row.
  Proved by CI rather than by hand: Verify run 47962227317, on a tree identical to main at dcbc47d8, where both
  Windows jobs ran these cases (the NewPrompt suite types `NewPrompt -Title`, `Env`, `Status`, `NewPrompt <id>` and
  `Archive <id>` through `Invoke-P20TestHost` against a hub under `Work [old]`, so in 5.1 in the `ps51` job). A fix
  whose Windows proof is a suite both Windows jobs run needs no row here; the row stays as the record.
- [ ] **A hub named by a `~` path is found from Windows PowerShell 5.1 (review findings G1 f6, G2 f10 and G3
  f12).** In `powershell` (5.1), with `promptsRoot` set to `~/...` in `config.local.json` and no `PROMPTS_ROOT`,
  `tkStatus` still finds the hub: `-LiteralPath` expands a leading `~` on pwsh 7, and this row is the check on 5.1.
  No suite types a `~` path on Windows, so no CI job closes it.
- [x] **Backlog reads every heading on a Western code page, from Windows PowerShell 5.1 (#260).** On the Windows
  PC, in `powershell` (5.1), check `[System.Text.Encoding]::Default.CodePage` first and note it: the row means most on
  1252. On a local Space, put four cards in `backlog/` whose headings are plain (`# Task W3R7: Plain`; any id no
  card in the hub has, and an id never holds 0, O, 1, I, L, B, 8, S, 5 or Z), start with an
  emoji outside the BMP (U+1F52C), start with a BMP symbol (U+2705 or U+26A0), and start with a lowercase accented
  letter (`# écrire le guide`). `tkBacklog` lists all four with their titles intact: the emoji and the symbol
  dropped, the accented letter kept, and no `is not valid` error. The `ps51` job runs the Backlog suite on 5.1 and
  prints the code page it ran on; this row is a real console and a real hub.
  CONFIRMED on Windows: walked in Windows PowerShell 5.1.26100 at 663ce6a, on 2026-11-13, on code page 1252, with
  four cards: plain, an emoji (U+1F52C), a symbol (U+2705) and an accented letter. Exit 0 and no `is not valid`;
  the emoji and the symbol were dropped from the titles and the `é` kept.
- [x] **A refresh of the Lounge in the Docker image draws the app (#226).** With Docker Desktop running, on the merged
  head, `tkWeb -Restart`, then open the Lounge and refresh the page: the room draws again, and the address bar still
  says `localhost:5174`, not `5173` (a browser that met the old redirect keeps it: refresh with Cmd+Shift+R). Then
  the four `curl` lines of Gate 12b for `/system`, `/lounge`, `/lounge/` and `/lounge/temple.html` each print `200`. `Tests/test_consts.py` holds the template to it; this row is the image.
  CONFIRMED on Windows: walked at 663ce6a, on 2026-11-13, with Docker 29.6.1. The Lounge drew on load and on two
  reloads, and the address stayed `:5174/lounge`. `/`, `/system`, `/lounge` and `/lounge/temple.html` each
  answered 200.
- [x] **A worktree's test run reaches the Health card on Windows, under Windows PowerShell 5.1 too (#317).** On the
  Windows PC, in `powershell` (5.1), from a git worktree of the package whose branch is not named after its folder
  (`git worktree add -b verify-317 ..\toolkit-wt-317`), run
  `tkTestToolkit -Consts` there. `%LOCALAPPDATA%\ToolKit\TestHistory` now holds `test-summary.<MACHINE>.json` and
  `test-results.<MACHINE>.log`, the summary's `checkout` reads `toolkit-wt-317`, the worktree folder's name and not
  the branch's, and its `commit` is the worktree's
  `git rev-parse --short HEAD`, and neither file is in the worktree. Then, with the agent started from the main
  checkout, the System page's Test Health card shows that run. The card mounts only at tier 2 or below, so the
  checkout needs a hub first, or the page shows no card at all: `tkStart`, or `PROMPTS_ROOT` pointing at a copy of
  `samples/hub`. On a machine that had a `test-summary.<MACHINE>.json`
  in the main checkout before the upgrade and no folder yet, the card's first read shows that old record, not "not
  run". `tkTestToolkit -TestAll` holds the rule over `Tests/fixtures/test-history/paths.json`, whose Windows rows
  only a Windows host reads live.
  CONFIRMED on Windows: walked in Windows PowerShell 5.1.26100 at 663ce6a, on 2026-11-13, with the runner started
  in `powershell.exe`. For the last clause, with a scratch `LOCALAPPDATA` and a copy of the sample hub, the first
  read of the System page showed the old root record, not "not run"; that read created the `TestHistory` folder
  and copied both files byte for byte, leaving the root files in place, and the next run wrote into the folder.
  The summary carried the worktree's folder name and its HEAD, and the Health card showed it.
- [x] **`Invoke-P20TestGit` hands git an empty argument, a double quote and a trailing backslash under Windows
  PowerShell 5.1 (#356).** On the Windows PC, in `powershell` (5.1), run `tkTestToolkit -Portability`. Every
  `Clause 23: git is handed ...` line passes, and there are 18 of them, each ending `as the host passes arguments`:
  5.1 has no `$PSNativeCommandArgumentPassing`, so its own passing is the only one run. The rows that only 5.1 on
  Windows reads live are `an empty value, and the one after it`, the four with a double quote, and `a trailing
  backslash after a space`. On macOS and Linux the same rows run a second time with `Legacy` passing, which is
  5.1's rule in PowerShell 7; this row is 5.1's own command line and git for Windows reading it. The `ps51` job
  runs the suite on 5.1 too.
  Proved by CI rather than by hand: Verify run 47962227317, on a tree identical to main at dcbc47d8, where both
  Windows jobs ran these cases (Portability calls `Invoke-P20TestGit` in its own host, so the `ps51` job ran every
  `Clause 23: git is handed ..., as the host passes arguments` line on 5.1 with git for Windows; the table has
  grown a row since this was written, #407's). A fix whose Windows proof is a suite both Windows jobs run needs no
  row here; the row stays as the record.
- [x] **Daily prints any week from Windows PowerShell 5.1 (#291).** On the Windows PC, in `powershell` (5.1), on a
  Space with cards, run `tkDaily -LastWeek`: the days print, with no `Error:` and nothing copied to the clipboard.
  Open the web UI's Daily page, step back three weeks with *Earlier week*, press Copy All, and compare it with
  `tkDaily -Since <that Monday> -Until <that Friday>`: the same text. `tkDaily -Since 2026-01-05` prints one
  `Error:` naming `-Since and -Until go together`, and `$LASTEXITCODE` is 2. The `ps51` job runs the Billable
  suite on 5.1; this row is a real console, a real hub and the page.
  CONFIRMED on Windows: walked in Windows PowerShell 5.1.26100 at 663ce6a, on 2026-11-13. `-LastWeek` printed,
  exit 0, the clipboard unchanged. `-Since` alone gave one `Error:` and its `Hint:`, exit 2. The page three weeks
  back, with Copy All, matched `-Since`/`-Until` line for line, 160 lines.
- [x] **A Space's checkout whose path has a space and ends in a backslash is found under Windows PowerShell 5.1
  (#407).** On the Windows PC, clone a repository a Space names into a folder with a space in its path, say
  `C:\My Repos\product`. In `powershell` (5.1), in that Space, run
  `tkConfig -Set "spaceCheckouts.<slug>.path=C:\My Repos\product\"` (the trailing backslash is the point), then
  `tkMoveDesign <id> -To Spec -Space <slug> -WhatIf` for a note in that product. It names the clone at
  `C:\My Repos\product` and the move it would make; it does not say `it is not inside a git repository`. Then run
  `tkTestToolkit -Design -Portability`: the line `a clone in a folder with a space, asked for with a trailing
  separator, is found (Desktop 5.1...)` passes, the one after it too, and so does every `Clause 23: the shipped
  reader hands git ...` line, `a checkout path with a space and a trailing backslash, and the arguments after it`
  among them. Those rows are `Invoke-P20TrackerRead` escaping for 5.1's own command line, which no other host
  builds; the `ps51` job runs both suites on 5.1 too.
  CONFIRMED on Windows: walked in Windows PowerShell 5.1.26100 at 3824c0c, on 2026-11-16. `tkMoveDesign -WhatIf`
  named the clone at `C:\My Repos\product` and the spec it would scaffold, exit 0. `-Design -Portability` in 5.1:
  518/518, the trailing-separator line and all nineteen Clause 23 reader lines passing.
- [x] **The agent's checkout tests pass under Python on Windows (#410).** On the Windows PC, from the package root,
  run `py -3 -m pytest Tests/test_space_checkout.py`. It reads `13 passed`, with no failure naming `/srv/clones/r`:
  the shared table's absolute-path rows carry `os`, and on Windows the `posix` rows are not run and the two
  `windows` rows (`C:\clones\r`, and the same with spaces around it) are. Then `tkTestToolkit -Design` in `pwsh` and
  in `powershell` (5.1): its lines `a path written 'C:\clones\r' reads as 'C:\clones\r'` pass and none names
  `/srv/clones/r`. The two Windows CI jobs run the Design suite; no CI job runs this pytest file on Windows, so this
  row is the only place the agent's half reads the `windows` rows live.
  CONFIRMED on Windows: walked at 3824c0c, on 2026-11-16. `py -3 -m pytest Tests/test_space_checkout.py`: 13 passed,
  nothing naming `/srv/clones/r`. `-Design` 267/267 in `pwsh` and in 5.1, the `C:\clones\r` line passing in both.
- [x] **`tkTestToolkit` typed in Windows PowerShell 5.1 runs the suites in 5.1 (#435).** On the Windows PC, in
  `powershell` (5.1), run `tkTestToolkit -Portability`. It prints 19 `Clause 23: git is handed ...` lines, each
  ending `as the host passes arguments`, and none ending `with Legacy passing`: the second pass exists only where
  `$PSNativeCommandArgumentPassing` does, which is PowerShell 7, so a line of it means the verb started the runner
  in `pwsh`. The four `Clause 22` lines about `TestToolkit` pass there too. In `pwsh`, the same command prints
  38. The suite holds the wrapper on every host; this row is the verb typed in 5.1.
  CONFIRMED on Windows: walked in Windows PowerShell 5.1.26100 at 3824c0c, on 2026-11-16. Portability 251/251, with
  19 Clause 23 lines, all `as the host passes arguments`, none `with Legacy passing`; in `pwsh`, 289/289 and 38.
  The row said 18 and 36 until the walk: #407 added one reader line, which runs on both passes.
- [x] **OrgChart reads the hub's `org.json` under Windows PowerShell 5.1 (Refs #456).** In `powershell` (5.1), run
  `tkTestToolkit -OrgChart`: green, and its shared-table half (`Tests/fixtures/org/table.json`) passing every case. Then,
  in a Space answered `agents` with `features.solitaireAgile` on, copy `samples/hub/org.json` to a scratch hub's root,
  point `PROMPTS_ROOT` at it and run `tkOrgChart`: you should see the header (`Org chart: My team (mine)`), the machines
  line, and one line per seat with the middle dot between the position and the model -- in a console set to UTF-8
  (`chcp 65001`) it reads `·`, never `Â·`; if the default code page garbles it, say so here. `tkOrgChart -AsJson |
  ConvertFrom-Json` parses, and its `tree.positions[0].seats[0].state` is `staffed`. Then break the file (point a
  `reportsTo` at a name that is not there): `tkOrgChart` exits 2 with the one sentence and no stack trace.
  CONFIRMED on Windows: walked in Windows PowerShell 5.1.26100 at 3824c0c, on 2026-11-16. OrgChart 195/195. `tkOrgChart`
  printed the header, the machines line and the seats with `·`, in a console whose default code page is already 65001,
  so a garbling default was not tried. `-AsJson` parsed, the first seat `staffed`; a broken `reportsTo` exited 2 with
  the sentence and its `Hint:`. The verb needed `Import-Module` by path, as every module verb does with its flag off in
  the committed config.
- [ ] **The requirements-floors warning on Windows, under both hosts (Refs #526).** With the agent's requirements
  installed for the Python `tkTest` uses (`python`, `py -3`, or `.venv-toolkit\Scripts\python.exe`), run `tkEnv` in
  `powershell` (5.1) and in `pwsh`: you should see `[ok]  Python packages    at or above the floors in
  agent/requirements*.txt (<that python>)`. Then copy `agent/requirements.txt` to a scratch folder, raise one floor
  past what is installed (`anthropic>=99.0.0`), and run `python Scripts/requirements_floors.py <the copy>` with the
  same interpreter: one line, `anthropic <installed> is below >=99.0.0 in requirements.txt`, then `Fix: ...`, exit 0.
  `tkTest -Half agent` with every package at its floor prints no `Warning:` line. The macOS host proved the check, the
  Env line and the runner's warning with a stubbed `python`; the `.cmd` stub's route to the check and a real
  Windows interpreter (the `py -3` prefix, the `Scripts\python.exe` venv) are this row's. The Windows CI job runs
  `Tests/test_requirements_floors.py` under a Windows interpreter (Refs #891), which runs the check as a child of
  that interpreter; the `tkEnv` line in both hosts and the `py -3` and venv routes are still walked here.
- [ ] **Fixture mode serves a copy, and `-Stop` removes it, on Windows (Refs #539).** On the Windows PC, in
  `powershell` (5.1) and again in `pwsh`, with a `config.local.json` whose `activeSpace` is not `test`: run
  `tkWeb -Dev -Fixture -NoBrowser`. The start line names a copy under `%TEMP%`, `p20-fixture-hub-<32 hex>`, and
  `.web.fixture` at the repository root holds that path. Open the settings drawer: the Space rows are `test`'s. Change
  a Space setting and save, then `git status`: clean, and the copy's `hub.json` carries the change. `tkWeb -Stop`:
  `Fixture hub copy removed (<path>)`, the folder and `.web.fixture` are gone, and no `Could not remove` line -- the
  removal waits for the stopped agent's handles. The macOS host proved the copy, the record, the removal and the
  `Config` read with the agent stubbed; a Windows temp path, a real agent holding the folder, and 5.1 are this row's.
- [ ] **A hub file is opened from its folder's listing, on Windows (Refs #593).** On the Windows PC, with the hub on
  one drive, `communication` and `growth` on and the agent up: request a 1:1 session, a growth item and a card's review
  comments by a name that is not in the folder but holds a colon in second position --
  `curl -s http://127.0.0.1:<agentPort>/api/manager/D:2026-01-08.md`, `.../api/growth/D:goal-2026-x.prompt.md` and
  `.../api/pr-comments/D:62-x.prompt.md` -- and see a 404 naming the file each time. A `PUT` of the first, with
  `{"since": "x"}`, is a 404 too and changes no file. The same three opened from the web UI by their listed names
  still read, and a session still saves. `python -m pytest Tests/test_file_in_folder.py Tests/test_manager.py
  Tests/test_growth.py Tests/test_pr_comments.py` passes, its link rows run or skipped by name. The macOS host proved
  the rule and the routes; a Windows path is this row's. The Windows CI job runs those four files (Refs #891), so
  the pytest half is proved on each run of it that covers the agent's half; the `curl` requests to a live agent and the web UI reads are still
  walked here.
- [x] **Staff writes the same `org.json` under Windows PowerShell 5.1 as under 7 (Refs #603).** On the Windows PC, in
  `powershell` (5.1), run `tkTestToolkit -OrgChart`: green, its serializer rows among the passes and the schema half a
  named `SKIP` (5.1 has no `Test-Json`). Then, in a Space answered `agents` with `features.solitaireAgile` on and
  `PROMPTS_ROOT` at a scratch hub with no `org.json`: `tkStaff -Preset M -Owner Zoë` prints `Saved 'branch-office'`
  and `it is the only org, so it is the one in use.`; copy the file aside, delete it, and run the same command in
  `pwsh`: the two files are byte for byte the same (`fc /b`), no BOM, LF, two spaces a level, `Zoë` as itself and never
  `\u00eb`. `tkStaff -Preset S` then says `as a draft; 'branch-office' stays active.`, and `tkOrgChart` still prints the
  Branch Office. The macOS host proved the verb, the serializer and the bytes under 7; 5.1's `ConvertFrom-Json` and
  its number and array shapes are this row's.
  Proved by CI rather than by hand: Verify run 47962227317, on a tree identical to main at dcbc47d8, where both
  Windows jobs ran these cases (the OrgChart suite's serializer goldens -- `the serializer: ...`, a non-ASCII name as
  itself and a parsed file's numbers and arrays among them -- run in its own host, so on 5.1 in the `ps51` job, and
  it types `Staff -Preset` through `Invoke-P20TestHost`: UTF-8 with no BOM, LF, `as a draft; ... stays active.`).
  A fix whose Windows proof is a suite both Windows jobs run needs no row here; the row stays as the record.
- [x] **Staff -Seat writes the same bytes under Windows PowerShell 5.1 (Refs #603).** On the Windows PC, in
  `powershell` (5.1), with the same scratch hub after the row above:
  `tkStaff -Seat owner.owner -Person Zoë` prints `owner.owner: Owner · You -> Owner · Zoë` (or the name the row above
  left), and `tkStaff -Seat vp-engineering.vp-engineering -Session desk-one` prints its one change line; copy the
  file aside, put the earlier copy back, run the same two commands in `pwsh`, and compare: byte for byte the same
  (`fc /b`), no BOM, LF, `Zoë` as itself. Then `-IfMatch` with a stale hash: `tkStaff -Seat pm.pm -Model opus -IfMatch`
  followed by 64 zeros exits 2 with `org.json changed since you read it; reload and try again.` and writes nothing.
  The bridge's half is the next row.
  Proved by CI rather than by hand: Verify run 47962227317, on a tree identical to main at dcbc47d8, where both
  Windows jobs ran these cases (the OrgChart suite types `Staff -Seat` with `-Person`, `-Session` and a stale
  `-IfMatch` through `Invoke-P20TestHost`, so in 5.1 in the `ps51` job, over the same serializer goldens). A fix
  whose Windows proof is a suite both Windows jobs run needs no row here; the row stays as the record.
- [ ] **A dash-led name binds through the bridge on Windows PowerShell 5.1 (Refs #603).** The bridge on 5.1 -- a
  machine with no `pwsh`, or with the agent started under `powershell.exe` -- from the Org
  tab, Change on the owner's seat, name `-WhatIf`, Save: the plate reads `-WhatIf` and `org.json`'s owner `person` is
  `"-WhatIf"` (the page sends `-Person:-WhatIf`, the joined form, which 7 binds as the value and `Tests/test_bridge.py`
  proves there; 5.1's `-File` argument binding is this row's). Then an empty argument through 5.1's `-File`, the way
  the dialog clears a field: on a seat with a session and a team lead's seat with a Space, open Change, empty the
  Session name and set the Space to None, Save: `org.json`'s seat has no `session` key and the lead's no `space` (the
  page sends `-Session` and an empty argument, `-Space` and an empty argument; if 5.1 drops the empty argument the
  verb answers `Missing an argument` instead, and that is this row failing). The same with `-Person:–WhatIf`, an en
  dash. The macOS host proved the verb, the conflict, the empty argument and both argument forms under 7.
- [x] **Staff -Seat -Vacate and the short address write the same bytes under Windows PowerShell 5.1 (Refs #617).**
  On the Windows PC, in `powershell` (5.1), with the same scratch hub after the rows above: `tkStaff -Seat
  vp-engineering -Vacate` prints `vp-engineering.vp-engineering: ... -> VP of engineering · vacant` (the whole
  address, though the short one was typed), and the seat in `org.json` has lost `model` and `session` and kept every
  other key; run it again and it says `nothing changed, so nothing was written.`. Copy the file aside, put the earlier
  copy back, run the same command in `pwsh`, and compare: byte for byte the same (`fc /b`), no BOM, LF. Then
  `tkOrgChart` ends with an empty line and `staffed: <n> of <seats>`, one fewer staffed than before. Then
  `tkStaff -Seat:–WhatIf -Model opus` (an en dash) exits 2 with `is not a seat of the tree` and writes nothing.
  The macOS host proved the verb, the bytes and every refusal under 7.
  Proved by CI rather than by hand: Verify run 47962227317, on a tree identical to main at dcbc47d8, where both
  Windows jobs ran these cases (the OrgChart suite types `-Vacate`, its second run writing nothing, and `-Seat:`
  with U+2013 among the dash-led addresses through `Invoke-P20TestHost`, so in 5.1 in the `ps51` job, over the same
  serializer goldens). A fix whose Windows proof is a suite both Windows jobs run needs no row here; the row stays as
  the record.
- [ ] **The File line copies a Windows path on the four pages that gained one (Refs #529).** On the Windows PC, with
  the agent and the web UI up on a hub that has a design note, a GitHub Space whose checkout is on that machine, and a
  card with a review round: open a Studio design note, a document in the Docs tab, a design document in the Design
  tab and a pull request's review round. On each, the header's badges line carries `Copy the file path`; hovering it or
  focusing it shows the file's full path with its drive letter and backslashes, and clicking it puts exactly that
  text on the clipboard (paste it into a terminal and `Test-Path` answers `True`). On a Space with no checkout on
  that machine the Docs tab shows `Copy the file link` with the document's address instead. The macOS host proved
  the four routes, the containment checks and the control under POSIX paths.
- [ ] **The hub's folders are read in place on Windows (every hub route reads a file the same way).** On the Windows PC,
  with the agent up on a scratch hub: make the hub's `design` folder a junction to a folder outside the hub that holds
  one note (`mklink /J`), and open the Design tab: the note is not listed, and asking for it by name answers 404, the
  same answer as a name that does not exist. Do the same with a Space's `current` folder -- the board's cards and a card
  page, a pull request's review comments, and the cards a design names -- and with its `backlog`, `archive` (the
  engagement cards' counts) and `agentic` folders (the how-we-work note on the Prompts card); with the hub's `reviews`,
  `resume`, `reminders`, `agentic` (your prompts, and the org chart's position prompts in `agentic/org`) and, where
  those modules are on, `growth`, `manager` and `reference`. A junction is a folder link, so `org.json` and
  `stress-log.json` at the hub's root are checked with `mklink` (a file link, which needs Developer Mode or an elevated
  prompt) or not at all. Then point each junction at a folder inside the hub: its files are listed and open. Then
  start the agent with `promptsRoot` naming a junction to the hub: everything lists and opens as before. The macOS host
  proved the rule and every route with symbolic links.

- [ ] **The terminal's link rule on Windows PowerShell 5.1, with a junction.** On the Windows PC, in
  `powershell.exe` (5.1), `tkTestToolkit -HubLinks` passes, or skips each symbolic-link case by name where the
  account cannot make one. Then in a scratch hub, make a Space's `current` folder a junction to a folder outside the
  hub (`mklink /J`) with a card in it: `tkStatus` lists no card and prints `<path> is a link that leads out of the
  hub; not followed.`, the board shows none, and `tkArchive <id>` and `tkMove <id> -To InProgress` name the same link
  and exit 2. Point the junction at a folder inside the hub: `tkStatus` lists its cards, as the board does. Make the
  Space's `archive` a junction out of the hub: `tkArchive <id>` exits 2 naming it and the card stays in `current`.
  With `mklink` (Developer Mode or an elevated prompt), an `org.json` at the hub root linked to a file outside the
  hub: `tkOrgChart` exits 2 naming it, as the Org page shows no chart. Closes
  [#640](https://github.com/johnfrog76/toolkit/issues/640); the macOS host proved the rule and the verbs with symbolic
  links on PowerShell 7.

- [ ] **A refused Azure DevOps sign-in, on Windows PowerShell 5.1 and against a real organization.** On the Windows PC,
  in `powershell.exe` (5.1), `tkTestToolkit -PRComments -Environment` passes, the sign-in rows run there. Then, signed
  in to `az` with an identity a real Azure DevOps organization refuses (a personal Microsoft account the
  organization's directory does not know, or `spaces.<slug>.tenant` set to a directory the account is not in), in
  `powershell.exe`: `tkGetPRComments <pr>` exits 2 with `Error: Azure DevOps refused the sign-in
  (<code>) for ...` and a hint naming `az login`, the tenant, `az devops login` and "Signing in with a personal
  Microsoft account" -- never `out of 0 total`; and `tkEnv`'s `ADO Add-on` row reads `refused the sign-in (<org>,
  <code>) -- ...`, not `unreachable`. The same in `pwsh` is a Mac row below. Refs
  [#743](https://github.com/johnfrog76/toolkit/issues/743); the macOS host proved the rule over stubbed responses in
  both hosts' error shapes, on PowerShell 7. The last of #743's rows to be walked closes it.

- [x] **A design file the terminal cannot read, on Windows.** On the Windows PC, in `powershell.exe` (5.1) and then in
  `pwsh` (7), `tkTestToolkit -Design` passes with the unreadable-file cases RUN, not skipped: the suite holds the
  file open with `FileShare.None`, which is how Windows refuses a read. You should see, among its PASS lines, `and no
  path in the reason`, `StampDesign names the file in one line and finishes`, `MoveDesign aimed at the file refuses
  with the reason`, `StampDesign leaves alone the spec whose note could not be read, and says so` and `MoveDesign
  refuses a spec whose note may be the unreadable one`, and no `SKIP  the unreadable-file cases` line. The verbs'
  output names the file with the operating system's own words and no `C:\` path in them (`The process cannot access
  the file because it is being used by another process`). Closes
  [#676](https://github.com/johnfrog76/toolkit/issues/676); the macOS host proved it with the read permission removed.
  Proved by CI rather than by hand: Verify run 46765062317 on the merged head, where both Windows jobs ran these
  cases (each named PASS line once, no `SKIP  the unreadable-file cases`). A fix whose Windows proof is a suite
  both Windows jobs run needs no row here; the row stays as the record.

- [ ] **A focused tile's ring with the Environment checks open, on Windows.** On the Windows PC, with classic scroll bars
  (Settings, Accessibility, Visual effects, "Always show scrollbars" on) and `tkWeb -Dev` up, open System. Tab to
  the Environment panel's summary tile and press Enter to open the checks; focus stays on the tile. You should see
  the focus ring whole on all four sides, in a light and a dark theme, and no horizontal scroll bar on the panel's
  body while the tile keeps focus. Closes [#762](https://github.com/johnfrog76/toolkit/issues/762); the macOS host
  proved it in Chromium, where scroll bars overlay.

- [ ] **A mistyped number states one refusal under Windows PowerShell 5.1.** From the package root in Windows
  PowerShell 5.1 (`powershell -NoProfile`), with `$env:PSModulePath` set inside that shell to the package root and
  the manifest imported by path, run `tkTestToolkit -ExitCodes` and `tkTestToolkit -Portability`. You should see
  both finish with every case passed. The new `Test-ExitCodes` rows run in each shell the suite finds, so you should
  see every one of them twice, named `[pwsh]` and `[powershell]`, the second run being PowerShell 5.1 itself: each
  `'abc'` and past-the-range row of "A mistyped number states one refusal and exits 2", the `' 5 '`, `0x10`, `+5`, `3.5` and `-5` rows reaching the script as the value a typed
  parameter gave, and Clause 26's rows. By hand, `tkLog -Days abc` prints exactly `Error: 'abc' is not a number of
  days.` and the `Hint:` under it, with no "Cannot process argument transformation" line, and `$LASTEXITCODE` is `2`.
  Closes [#1208](https://github.com/johnfrog76/toolkit/issues/1208); the macOS host proved it on PowerShell 7.

- [ ] **`Config -Set` survives a target held open on Windows.** On Windows PowerShell 5.1 and again on PowerShell 7,
  run `tkTestToolkit -Config`: the rows "a target held open with FileShare.Read for the whole run" (exit 2 with the
  sentence) and "held ... for about 250 ms by another process" (the write lands) pass, with no SKIP line for them. By
  hand, with a full path, because .NET resolves a relative one against the process directory:
  `$f = Join-Path (Split-Path (Get-Module utilities).Path) config.local.json; $h = [IO.File]::Open($f,'Open','Read','Read')`,
  then `tkConfig -Set isDemoDismissed=true`: after about a second it exits 2 saying
  `Could not write <path> (...); the file is as it was.`, the file unchanged and no `*.p20tmp` beside it. Run
  `$h.Dispose()` and the same command lands. The brief hold, about 250 ms, is covered by the suite's row above: nobody can act inside it by hand. In the Windows browser smoke, the step that turns a feature on through `PUT /api/config`
  passes on repeated runs. One path cannot be forced by a test and is checked by reading the code: when
  `[IO.File]::Replace` fails part way (Windows error 1176) the target can be gone with the new bytes left in the temp
  file, and `Write-ConfigJson`, only if the temp file holds exactly the bytes it meant to write, then calls only the two-argument `[IO.File]::Move(temp, target)`, after checking the target
  is absent. It never calls the three-argument overload, which does not exist on Windows PowerShell 5.1. Closes
  [#666](https://github.com/johnfrog76/toolkit/issues/666).
- **Staff replaces `org.json` as the configuration writer does** (Windows PowerShell 5.1 and 7). Run
  `tkTestToolkit -OrgChart`: the row "org.json held open for the whole run: Staff exits 2" (the typed verb refuses with the sentence)
  and the row "a file held for about 250 ms by another process: the replacement waits and the write lands" (the shared
  replace step called in process with known waits of 100, 100 and 400 ms, so it proves the retry and not a typed `Staff`
  run) pass, with no SKIP line for them. By hand, with a full path:
  `$h = [IO.File]::Open("<hub>\org.json",'Open','Read','Read')`, then `tkStaff -Preset S -Tree probe`: after about a second
  it exits 2 saying `Could not write <path> (...); the file is as it was.` with the operating system's reason (not
  `Exception calling "Move"`), `org.json` unchanged and no `*.p20tmp` beside it. Run `$h.Dispose()` and the same command lands.
  Closes [#1217](https://github.com/johnfrog76/toolkit/issues/1217).

#### Walked on a Mac: the real-service rows

These rows need a real service -- a pull request, an organization, a session, a model or Docker -- and no Windows
console, so a macOS walk confirms them. Each was a Windows row, or the real half of one; its suite half is ticked
above on CI, or still open above where only Windows can prove it.

- [ ] **The Docker image behind the agent's request gate.** Docker Desktop running, `tkWeb` with the agent up. Open
  `http://localhost:5174` and walk Home, the Board and a card: pages load, and creating a card from the web UI
  works, which proves a write passes through nginx. Open `http://127.0.0.1:5174` and do the same. `curl -si -H "Host:
  example.test" http://localhost:5174/` should drop the connection, and `curl -sI http://localhost:5174/` should show
  `Content-Security-Policy` and `X-Frame-Options: DENY`, and `curl -sI http://localhost:5174/lounge/temple.html` should show
  `X-Frame-Options: SAMEORIGIN`. In the Lounge, open the Skins dialog and see every thumbnail drawn, and wear a skin and see it
  drawn behind the app. The browser console shows no policy violation.
- [ ] **GetPRComments reads a real GitHub pull request.** In a GitHub Space whose card in `current/` carries the
  `PR URL:` of a real pull request with at least one inline review comment, one reply to it and one conversation
  comment, run `tkGetPRComments <n>` from the Toolkit's own folder, then again. You should see the inline thread with
  its file and line and the reply as its follow-up, the conversation comment as its own block, any review with
  text as `Status: review, ...`, exit 0 -- and the second run adding nothing and rewriting nothing. Then
  `tkTestToolkit -PRComments`: green. Added with GetPRComments on GitHub (the read side).
- [ ] **ReplyPR and AddPRReview write to a real GitHub pull request.** On a throwaway pull request in a GitHub Space
  whose card names it, with one inline review comment and one conversation comment, run
  `tkReplyPR <n> <inline id> -Reply 'Fixed in "abc" & done.' -Status fixed`,
  then `-Status active` on the same thread, then `tkReplyPR <n> <conversation id> -Reply 'Thanks.'`, then
  `tkReplyPR <n> <inline id> -Reply x -Status wontFix`. You should see the reply in the thread with its
  quotes and ampersand intact and the thread resolved, then reopened; the conversation answer as a new
  comment linking to the one it answers; the `wontFix` run refused with exit 2 and nothing new on the pull
  request. Then, with `ANTHROPIC_API_KEY` set and no checkout of that repository, `tkAddPRReview <n>`: one
  review on the pull request, its findings inline where they fall on the diff, and `tkGetPRComments <n>`
  bringing them into the card as `PR Assistant (AI Code Review)`. Added with ReplyPR and AddPRReview on GitHub
  (the write side).
- [ ] **The joined standup in a real GitHub Space.** With `features.solitaireAgile` on in a GitHub Space answered
  `agents` whose hub folder holds a card of its own in `current/`, `tkStandup`: that card under the Space's tile, and
  a card marked `tkBillable <id> -No` gone from it. Closes Feature V2C7 (the standup reads both records).
- [ ] **What moved, in a real GitHub Space.** In a GitHub Space answered `agents` with a card in `current/` that has
  commit bullets, `tkStandup`: its line reads `(<n> commits)` or `(started, ...)`, and `tkStandup -Brief` opens on
  `Since <day>: ...`. Closes Feature RC6D (the standup says what moved).
- [ ] **The cold-agent walk: the hand-off block starts the work without a question.** With
  `features.solitaireAgile` on in a GitHub Space answered `agents`, run `tkStartWork <id>` for a real card in
  `current/`, and once for an open issue no card carries; paste each output, whole, into a fresh editor chat
  with no other briefing. You should see the agent start the work -- read the card, take its branch, begin the
  change -- without asking which prompt to follow or what the context is. Then `tkStartWork <id> | pbcopy`
  copies exactly the block (nothing before the `# Start work:` line, nothing after the prompt); on the Team Agile
  page, a list row's **Start work** shows the same block and **Copy** copies it. Walked on macOS against two Feature
  cards in the Toolkit Space: the block assembled whole (section one the `agents` sentence, the card with its footer,
  the `build` prompt, which starts the work and hands over to `pr-ship` when the code is ready) and read as
  self-sufficient; one thing to watch on the second walk -- the card's path is relative to the hub, so an agent
  that has to write into the card finds the hub through `tkEnv`. Closes Feature J2GV (AR-1, the hand-off block).
- [ ] **StartWork -Launch starts the model the size names, and the session's first message is the block.** With a
  real `claude`: `tkStartWork <id> -Launch -WhatIf` for a card sized `sonnet` says
  `model sonnet` and prints `claude --print --model sonnet --output-format stream-json --verbose < "...block.log"`;
  route the card to `opus` (`tkRoute <id> -Assign opus`) and it says `model opus`; `tkRoute <id> -Assign fable` and
  `-Launch` refuses, naming the owner's own seat. Then launch the `sonnet` card for real and open the log once
  the session has written: its `system`/`init` event names a Sonnet model, and the first user message in the
  stream is the hand-off block `tkStartWork <id>` prints, whole (compare it with `tkStartWork <id>`'s own output:
  the `.block.log` is removed once the session has it). If `stream-json` does not echo the prompt, record what the
  log does open with and file it. Closes Feature MA6P (StartWork -Launch).
- [ ] **A review is put away from the Reviews card.** With `features.growth` on and a hub whose `storeSync` is
  `git`, generate a review from the Reviews card (+), run `tkPublishWorkReview -NoPush`, and on its row choose
  **Archive**: the row leaves the list, the filter's **Archived** option shows it, and in the hub
  `reviews/archive/<slug-set>/<year>/<start>_<end>/review.md` ends with `**Closed:** <today>` in the file's own line
  ending, and `git log -1 --name-status` is `review: archive <slug-set>/<start>_<end>` with only that review's
  paths. Then **Delete** it from the Archived filter: the confirm names the range and the Space, Submit
  removes the folder, and the next commit is `review: delete archive/<slug-set>/<start>_<end>`. Refs #148.
- [ ] **Land reads a real merge.** In a scratch GitHub Space whose repository you own,
  on a card whose pull request is still open, run `tkLand <id>`: you should see
  `Error: Pull request #<n> (<owner>/<repo>) is open, not merged. Nothing was written.` with
  `$LASTEXITCODE` 2 -- never the generic `Error: exit code` block -- and the card unchanged. Merge it (squash), then
  `tkLand <id> -WhatIf`: three `[WhatIf]` lines
  naming the bullet with the real merge commit's first seven characters and the merge's local day, the
  close and its comment, and the archive. Then `tkLand <id>`: the card is in `archive/` with
  `- <hash> #<n> squash-merged to main <date>` under `Commits:` in its own line endings, and the issue on
  GitHub is closed as completed with one comment, `Landed in <hash> -- pull request <n>, squash-merged to
  main <date>.`, its link to the pull request working. Run `tkLand <id>` once more: every step reads
  `Skipped`, it ends `Nothing changed.`, the issue has still one comment, and `archive/` has no `-r1`. On the
  board, every Code Review card offers **Land** in its menu; on one whose pull request is still open, Land's
  confirm shows the "is open, not merged" sentence and the card stays. On an Azure DevOps board, a completed pull
  request lands the same way through `az repos pr show`, the work item Closed with the comment. Refs the pull
  request that adds `Land`.
- [ ] **Burn -Log reads a real Claude Code folder.** On a machine that has used Claude Code today, with
  `PROMPTS_ROOT` pointed at a scratch copy of a hub, run `tkBurn -Log`: you should see
  `[+] Wrote the Claude Code usage for <today> on <machine>`, the path under the hub's `usage/`, and one line
  per model with a cost marked `derived`, exit 0 -- never the generic `Error: exit code` block. Open the file: UTF-8
  with no BOM, LF, no `/Users/` and not your user name anywhere but the `machine` line. Run it again:
  `[+] Replaced`, still one file. Read-only: list `~/.claude/projects` with each file's last write time before and
  after the two runs, from a terminal with no Claude Code session open: the two lists are the same. Refs the pull
  request that adds `Burn`.
- [ ] **NewPR and GetPRComments keep a card's non-ASCII text on a real pull request (review finding G2 f3).** On a
  GitHub Space with a scratch repository, a card whose title and Described Changes hold `café — naïve`: `tkNewPR`,
  then `tkGetPRComments`. The pull request's title and body show the words as typed, and the card's text is unchanged
  apart from the `PR URL:` line and the comments section: `git diff` on the hub shows no other line. The `ps51` job
  runs the reader on 5.1; this is the real pull request.
- [ ] **A work item keeps its accents in a real organization (review finding G1 f15).** On an Azure DevOps Space
  with a scratch project: `tkNewItem -Title "Café — naïve ✓" -Type Task`. The work item's title in the browser reads
  exactly as typed, with no `?` and no `Ã`. The CloseWorkItem suite reads the bytes a request sends off a loopback
  listener under 5.1; this is the organisation reading them.
- [ ] **A pull request, a comment and a reply keep their accents in a real organization (review finding G2 f5).**
  On the same Space, on a card whose title and Described Changes hold `café — naïve`: `tkNewPR`, then
  `tkReplyPR <pr> <thread> -Reply "Fixed — merci" -Status fixed`, then `tkCloseItem <id> -Comment "Livré — ✓"`. The
  pull request's title and description, the reply and the work item comment read as typed. And with
  `ANTHROPIC_API_KEY` set, `tkAddPRReview <pr> -DryRun` on a branch whose diff holds `é` gets the model's answer,
  not a 400.
- [ ] **The sign-in strip against a real signed-out `az` (Refs #542).** On a machine with the Azure CLI installed and
  signed out (`az logout`), on an Azure DevOps Space that is `active`: start the agent and the web UI (`tkWeb -Dev`).
  Every page shows the strip "Sign in to Azure DevOps" in the neutral style (no red, no yellow), with
  `az login --allow-no-subscriptions`, **Copy** (paste it somewhere: that exact text) and **Check again**.
  `curl -s http://127.0.0.1:<agentPort>/api/env` carries `azSignIn` with `needed: true`, `installed: true`,
  `signedIn: false`. Sign in in a terminal with that command, then press **Check again**: the strip goes at once,
  without a reload. `tkSetup` and `tkEnv` say the same command. Then switch to a `local` Space and to a GitHub
  Space: no strip. The macOS host proved the agent's rule, the render and the hints with `az` stubbed; a real `az`
  and its sign-in state are this row's.
- [ ] **A refused Azure DevOps sign-in against a real organization, in PowerShell 7.** Signed in to `az` with an
  identity a real Azure DevOps organization refuses (a personal Microsoft account the organization's directory does
  not know, or `spaces.<slug>.tenant` set to a directory the account is not in), in `pwsh`: `tkGetPRComments <pr>`
  exits 2 with `Error: Azure DevOps refused the sign-in (<code>) for ...` and a hint naming `az login`, the tenant,
  `az devops login` and "Signing in with a personal Microsoft account" -- never `out of 0 total`; and `tkEnv`'s
  `ADO Add-on` row reads `refused the sign-in (<org>, <code>) -- ...`, not `unreachable`. Refs
  [#743](https://github.com/johnfrog76/toolkit/issues/743); the 5.1 half is the open Windows row above.
- [ ] **A hub under a folder with a non-ASCII name is found from a real profile (review finding G3 f1).** On an
  account or under a folder named with an accent (any folder with `é` in it), `tkConfig -Set promptsRoot=<that
  folder>`, then `tkInstallAutoload` and a new terminal: `tkStatus` lists the hub's cards, with no `Hub not found`
  at import, and `tkEnv` names the same path. The NewPrompt suite proves it on a scratch package; this is the real
  profile and autoload.
- [ ] **A lone Build Service comment on a real thread is not triaged (review finding G2 f19).** On an Azure DevOps
  Space, `tkGetPRComments` on a pull request with a thread that holds one Build Service comment on a file: that
  thread is not among the actionable ones the command counts. The PRComments suite runs the filter on 5.1 and 7;
  this is a real thread.
- [ ] **Route -Assign takes a size on a real issue (review finding G4 f4).** On a connected GitHub Space with worker
  labels: `tkRoute <card> -Assign <size>` with `-WhatIf` off on a test issue. The size label is set, and the hint
  never says `is neither me nor a size`. The Triage suite runs the same against a stub on 5.1 and 7; this is a real
  issue.
- [ ] **Fetch PR comments on a Space whose first project is boards-only, against a real organization.** On an Azure
  DevOps Space whose first project in `hub.json` says `hasRepo: false`, with `tkWeb -Dev` up and a pull request of yours
  open in a later project: click "Fetch PR comments" on its My Pull Requests row. The card the pull request links to
  gets its threads under `## PR Review Comments`, and the PR Comments panel shows them. Post a screenshot of the filled
  panel on the issue. Then `tkGetPRComments -BranchName <its branch>` in a terminal finds it, and its output never
  names the boards-only project. Closes [#742](https://github.com/johnfrog76/toolkit/issues/742); the macOS host proved
  the rule with the REST call stubbed and the web's argv in its unit tests, on PowerShell 7.

- [ ] **A reminder's due is written with its offset, and read back on the reader's clock, on Windows PowerShell 5.1.**
  In `powershell.exe` with `features.organize` on and a scratch hub (`PROMPTS_ROOT` pointing at it),
  `tkNewReminder -Title "Offset check" -Due 2026-12-24T09:00` then `tkReminders`. The card's `**Due:**` line reads
  `2026-12-24T09:00:00` followed by this machine's offset for that date (`-08:00` on US Pacific, `-05:00` on US
  Eastern, `+00:00` on UTC; Windows has no TZ variable, so read it against Settings), never `Z`, and `tkReminders`
  prints `2026-12-24 09:00` for it, not the stored text. Then edit the file by hand to
  `**Due:** 2026-12-24T09:00:00-8:00` (a malformed offset): `tkReminders` still lists it at `2026-12-24 09:00`. Then
  `tkReminders <id> -Snooze tomorrow`: the line is 09:00 tomorrow with tomorrow's offset. `tkTestToolkit -Reminders`
  passes whole, including its "offset" and "write offset" rows (a zone built from fixed rules, no IANA name). Closes
  #374; the macOS host proved the rule on PowerShell 7 with the zone pinned through `TZ`.
- [ ] **Needs you knows your vote when your sign-in name is not the reviewer's unique name.** On Azure DevOps Services,
  and on Azure DevOps Server where one is available, run `az devops invoke --area Location --resource ConnectionData
  --api-version 5.0-preview --org <org url> --query authenticatedUser.id -o tsv`: it prints one GUID, the signed-in
  user's identity id. Then, where a pull request lists you as a reviewer under a different unique name than your
  configured `email` (an alias; on Server, `DOMAIN\user`), open My Pull Requests on **Needs you** and see it listed.
  Vote on it, press Refresh: it leaves Needs you and sits under Reviewer, and `GET /api/prs` carries your vote in
  `my_vote`, not null. Where the command is refused (a Server that has no such version, a token without the scope),
  the day's log carries one `WARN` line from `agent/prs`, "`az devops invoke` connection data failed for the organization: ...;
  matching reviewers by unique name", once for the session and not on every page, and the pull request is matched by
  unique name as before, with no error. Closes #820.

## Recording a run

Date it, name the machine, and note anything that needed a workaround. A gate passed on a
different machine six weeks ago is not evidence about this one.

## Gate 12b -- The Docker production path

The production path: the built web UI served by nginx in a container, in front of an agent on the
host. It is a numbered gate rather than a conditional line because what a reader trusts should have
been observed by somebody, and it is the transcript Gate 12's Docker row compares against.

```bash
cd web && npm run build                 # dist/client is the real output path
# agent up on 4100 on the host
cd web && docker compose up -d --build
curl -s -o /dev/null -w '%{http_code}\n' http://localhost:5174/          # 200, the built index.html
curl -s -o /dev/null -w '%{http_code}\n' http://localhost:5174/system    # 200 -- the SPA, not an nginx 404
curl -s -o /dev/null -w '%{http_code}\n' http://localhost:5174/lounge    # 200 -- a route that is also a folder: the SPA, no redirect
curl -s -o /dev/null -w '%{http_code}\n' http://localhost:5174/lounge/   # 200 -- the SPA too: try_files tests a folder only for a name ending in /
curl -s -o /dev/null -w '%{http_code}\n' http://localhost:5174/lounge/temple.html  # 200 -- the skin itself
diff <(curl -s localhost:5174/api/env) <(curl -s localhost:4100/api/env)  # same payload
docker compose ps                                                        # healthy within ~10s
```

- [ ] The image builds and the container serves the hashed asset the build emitted
- [ ] A deep link returns the app, not a 404 -- `try_files ... /index.html` works -- and so does `/lounge`, a route
      that is also a folder: no redirect to the container's own port 5173, no 403
- [ ] `/api/env` through the container equals `/api/env` straight to 4100 --
      `host.docker.internal:host-gateway` reaches an agent on the host
- [ ] **The rebuild claim, demonstrated not inferred.** Change a source file, reload: nothing.
      `docker compose up -d --build`, reload: the change
- [ ] `docker compose ps` reads **healthy**. The health check asks for `127.0.0.1`, not
      `localhost`: this image resolves `localhost` to `::1` as well, and `nginx.conf` binds IPv4
      only. `unhealthy` here means something other than that
- [ ] Separately, the agent's own static path: `npm run build`, restart the agent (the directory is
      checked at import), load `/` on 4100. `/api/env` and `/api/status` still answer JSON, so the
      `/{path:path}` fallback does not shadow a registered route. An **unmatched** `/api/` path
      (`curl -i localhost:4100/api/nope`) is a JSON 404 naming the path, not the SPA with 200
- [ ] A non-default `web.agentPort` reaches the container: `tkWeb` exports it as `P20_AGENT_PORT`,
      the image's entrypoint writes it into `nginx.conf.template`, and `/api/env` answers through
      `localhost:5174`

---

| Gate | Machine | Date | Result |
| --- | --- | --- | --- |
| | | | |
