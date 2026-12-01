# Testing

How the product is tested: the four runners, what each suite guards, where the counts a full run prints
are kept and who writes them, and why a claim about this checkout needs a shell with exactly one toolkit
in it. Read it before running the suites on a new machine, after changing anything, or when a run's
count disagrees with [the counts](TEST-COUNTS.md). [`VERIFY.md`](../VERIFY.md) is the manual runbook for what no suite can assert.

**One line runs the three halves:**

```powershell
tkTest                   # the agent, the CLI, the web UI -- one summary, one verdict
tkTest -Half agent       # one half: cli, agent or web
tkTest -Fast             # the CLI runner's -Fast; the agent and the web run in full
tkTest -Isolated         # macOS: a home, caches and test history of its own, so two can run at once
```

`tkTest` runs `pytest` (through the Python that has it, below), the CLI runner and `npm test`, in that order, each in its own child with the environment its runner
sets for itself ("The runners own their environment", below; `npm test` sets none, so its child alone gets
the webhooks removed and the run marker set). Then one summary -- per half the passed, failed and skipped
counts and its time -- and one verdict. A half that cannot run is **skipped with its reason** (no Python,
no `pytest` or `httpx`, no `pwsh`, no `npm`, no `web/node_modules`) and the verdict names it **SKIPPED**,
not passed. Exit 0 when every half that ran passed; exit 2, after the summary and one `Error:` line, when
a half failed or none ran. Each half is read from the line it prints last -- pytest's closing line, jest's
`Tests:` and `Test Suites:`, the CLI runner's `Total:` -- not from the runners' internals.

**Which Python runs pytest.** The first of these that imports both `pytest` and `httpx`: a `.venv` in the
package, then `~/.venv-toolkit` (create it with `python3 -m venv ~/.venv-toolkit` and install
`agent/requirements-dev.txt` into it, for a machine whose system Python should stay clean), then the
PATH's Python, which `Scripts/Resolve-Python.ps1` chooses (so never the Store's `python3` stub). The
half's line in the summary ends `[via ~/.venv-toolkit/bin/python]` or `[via python3 (PATH)]`, so a
count always says which interpreter produced it. With none that has both, the half is skipped with
the reason, and the counts block's `pytest:` line says `NOT AVAILABLE`, which the counts writer
refuses like any line that is not a count ("The counts", below).

**What a local run proves about dependency versions.** Only what is installed. CI installs
`agent/requirements-dev.txt` fresh on every run, so it always tests at or above the floors; a machine
that set its Python environment up once does not, and falls below them as the floors move on `main`.
So before the agent's tests run, the same interpreter runs `Scripts/requirements_floors.py`, which reads
the two requirements files -- there is no second list -- and compares each package with what that
interpreter has installed: a floor (`>=`) not met, the one exact pin (`==`) not matched, or a package
not installed. With everything at or above its floor the run prints nothing new. Otherwise the summary
carries a warning before the verdict, one line per package and the line that fixes it:

```text
  Warning: the agent's Python packages are not what agent/requirements*.txt state, so this run did not test the versions main supports:
    anthropic 1.15.0 is below >=2.7.0 in agent/requirements.txt
  Fix: ~/.venv-toolkit/bin/python -m pip install -r agent/requirements-dev.txt
```

It is a warning, never the verdict: the tests decide the exit code, and a machine with no network
can still test. The check makes no network call and installs nothing. `tkEnv`'s `Python packages`
line is the same check for the same interpreter, so it can be read without a run, and
`python Scripts/requirements_floors.py` is the same check by hand. It reads a requirement line and
orders two versions through `Scripts/requirement_rules.py`, the module the notices check
(`Scripts/third_party_notices.py`) reads them through too, so the two cannot disagree about whether a
package is below its floor.

It also prints **expected vs actual** per half, the expected side read from [`docs/TEST-COUNTS.md`](TEST-COUNTS.md)
(its CLI total, its `pytest:` line and its `web:` line). That is information, never the verdict: the page
is written at a release, from a full run on the host that made it, so `main` since then, a branch, a partial
run or Windows reads differently on purpose, and a difference is one `Note:` line.

`test-summary.<machine>.json` covers the three halves: every suite entry carries a `half` (`cli`,
`agent`, `web` -- consts.json `tests.halves`; an entry with none is the CLI's), the agent and the web
UI are one entry each (`pytest`, `jest`), and a `halves` block holds one record per half, a skip with its
reason. The CLI runner writes its own entries the way it always has; a half `tkTest` did not run keeps
what it had. The System page's Health card draws the machine's halves from it, and `tkSetup` prints one
line of it. `tkTestToolkit -TestAll` (the halves stubbed), `Tests/test_test_summary.py` and
`web/src/modules/ado/testHalves.test.ts` hold it. Each half's record, and the file itself, also says where the
run came from: `checkout` is `main` for a repository's own working tree or the folder name of a git worktree
(empty outside git), and `commit` is HEAD's short hash. The file is the machine's, not the checkout's:
[Where the record lives](#where-the-record-lives).

A suite that exits 0 and prints no tests (`Results: 0/0 passed`) ends **WARN**: neither a pass nor a
failure, and it does not fail the run. It is recorded under its own word -- `warn` in the
`result` column of `test-results.<machine>.log` and in the suite's entry in the summary file -- so the one
suite that ran nothing is not the one the record leaves out. It counts as neither passed nor
failed in the CLI half's record, which says how many warned in `skipped`; the Health card shows it as a
skip, and the streak does not break on it. `Write-P20TestResult` takes `pass`, `fail` or `warn` and
refuses any other word; `tkTestToolkit -TestAll` holds the writer.

A suite whose file is not found (it is in the registry, and not on disk) is a failed suite, and the record
says so: a `fail` line in the log, `0` of `1`, with `file not found: <file>` as its detail, a `fail` entry
in the summary, one failed in the CLI half, and a non-zero exit from the runner. It has no word of its own --
a reader that knows `fail` already breaks the streak and fails the run, which is what a missing suite should do.

**Four runners**, one per half plus one that drives a browser over both -- the one-half form, for when you
want one. What a green full run counted, as of the last release, is [`docs/TEST-COUNTS.md`](TEST-COUNTS.md);
no other page states it ("The counts", below).

```powershell
tkTestToolkit            # every suite in the registry, in the runner's order
tkTestToolkit -List      # enumerate suites without running any
tkTestToolkit -Autoload  # run one suite; any suite name from -List works this way
tkTestToolkit -GitRoot   # a folder inside someone else's repository is not a checkout of its own
```

`tkTestToolkit` runs the suites in the host it is typed in: PowerShell 7 from `pwsh`, Windows PowerShell 5.1
from `powershell`. `tkTest` starts the CLI runner in `pwsh` on every host ("In CI", below), so typed in 5.1 it
still proves PowerShell 7 ([#436](https://github.com/johnfrog76/toolkit/issues/436)).

```bash
python3 -m pip install -r agent/requirements-dev.txt   # once -- runtime deps plus pytest, httpx and ruff
python3 -m pytest Tests/     # the agent
cd web && npm ci             # once
cd web && npx playwright install chromium   # once -- for `npm run smoke` only
cd web && npm test           # 5 build-contract checks, then the jest suites -- the shell
cd web && npm run smoke              # 28 checks, flags off -- the browser; needs two servers up
cd web && npm run smoke -- --modules=on  # 32 checks, both module flags on
cd web && npm run smoke -- --studio      # the Studio's contract -- starts and stops its own servers
cd web && npm run smoke -- --matrix      # each module flag alone, the flip, fresh and hostile storage -- its own servers too
cd web && npm run smoke -- --a11y        # axe on every page, flags off and on, light and dark -- its own servers; fails on any serious or critical finding
cd web && npm run smoke -- --first-run   # the first tutorial card dragged from Backlog to To do on a copy of samples/hub -- its own servers
cd web && npm run smoke -- --org         # the Org tab staffs a seat, saves Small as a draft, then makes it active, on a copy of samples/hub -- its own servers
```

**The CLI total is per platform.** The figure in [`docs/TEST-COUNTS.md`](TEST-COUNTS.md) is the one from the host that ran the release's full run. Windows runs a few assertions
fewer on the same commit, every suite green on both (a Windows run, at `0381f12`, read 4372 against
4383 on the other host); a run on the other host shows which suites differ, and the per-suite table to compare
it with is a comment on the issue that made the CLI total per platform. A `config.local.json` moves the figure too -- "One more on a machine that
has a `config.local.json`", below.

**How long a web test waits.** A web test that waits for something to appear (Testing Library's `findBy*` and
`waitFor`) waits up to 5 seconds, set once for the whole suite in `web/tests/jest.afterEnv.cjs`, not the library's
default of 1 second. A full run puts a jest worker on every core, and on a managed machine whose antivirus scans
every file it reads, the suite runs slower, slow enough that a dialog can take longer than a second to draw. A
wait that succeeds returns at once, so a passing run takes no longer. A whole test may take 20 seconds (`testTimeout`
in `web/jest.config.mjs`), well above the wait, so a slow wait fails with Testing Library's own message, naming
the element it was waiting for, rather than with Jest's timeout, which names nothing. That is one number for
every test; no test sets a timeout of its own.

**jsdom answers Fluent's focus layer as a browser would.** jsdom lays nothing out: every element's
`offsetParent` is null and `<body>` measures 0 by 0. Tabster, the focus layer under Fluent's dialogs and menus,
reads those two facts to decide what can take focus, so under jsdom it found nothing focusable. A dialog that
opened focused its own surface instead of its first control, never became the active modal, and the pass that
hides everything outside the active modal, 250 ms after the last one closed, marked the open dialog
`aria-hidden` for good. A second dialog opened soon after a first then failed a by-role wait with
`Unable to find role="textbox"`. `web/tests/jest.layout.cjs` gives an element an `offsetParent` unless it or an
ancestor is `display: none`, it is `position: fixed`, or it is not in the document, and gives `<body>` a size.
Nothing else about layout is faked. `RemindersCard.test.tsx`, "keeps the Edit dialog reachable when it opens
just after New Reminder closes", fails without it.

**A web run that leaks fails.** When a test leaves a timer or a handle open, Jest force-exits the
worker after the run and prints "A worker process has failed to exit gracefully and has been force
exited". Every test can pass and the run still leaked, so `tkTest` and CI both read that sentence as
a failure of the web half. The rule is `Get-P20HalfVerdict` in `Scripts/TestAll-Rules.ps1`, so the
two readers cannot disagree. The failure names the next step: `npx jest --runInBand --detectOpenHandles`
in `web/`, which names the suite and the handle.

A worker can also miss Jest's 500 ms with nothing open. One that has run many suites carries a large heap,
and on a busy machine its exit can stall past the deadline. Under four full runs at once, a worker
holding only its pipes, with heaps of 600 to 900 MB, was force-exited every time. So `web/jest.config.mjs` sets
`workerIdleMemoryLimit` to 512 MB: a worker past that between suites is replaced by a fresh one,
and every worker exits in milliseconds. That makes an unloaded run about two seconds slower and a loaded one
several times faster. The deadline stays at Jest's default, so a timer or a handle a test really leaves open
still fails the run. `workerGracefulExitTimeout` is not raised for the same reason: a longer wait would also
let through a test that holds a timer for a second or two.

**The counts.** A pull request never states a test count. The figures a full run prints -- the CLI per
suite and in total, the `pytest` totals and the `npm test` totals -- live on one page,
[`docs/TEST-COUNTS.md`](TEST-COUNTS.md), which names the version it is as of, and every other document links
to it. The counts used to be typed into this page, `AGENTS.md` and `VERIFY.md`, and every pull request that
added a test rewrote them, so any two such pull requests conflicted on the same lines and the second owed a
fresh full run. Now only a release writes the page: between releases `main` moves on and the page stays where
the last release left it, and `tkTest`'s expected-vs-actual lines read it as information.

**Who writes it, and when.** The release pull request, beside `Scripts/Fold-Changelog.ps1`
([AGENTS.md](../AGENTS.md), "A release is a tag on main"). The order matters, because two of the steps hold
each other: once the version is set, DocCounts fails until the page names it, and the writer refuses a run in
which any suite failed -- so a run on the bumped tree can never supply the page. A release therefore runs
`tkTest` twice, every half and no `-Fast`:

1. **The counts run**, on `main` at the commit the release is cut from, before anything is folded or the
   version set, with its output saved.
2. Fold the changelog and set the version, then hand that run's output to the writer, run in the release's
   tree so the page names the new version:

   ```powershell
   tkTest *>&1 | Tee-Object -FilePath run.log          # step 1, on main
   pwsh -NoProfile -File Scripts/Write-TestCounts.ps1 -Path run.log -WhatIf   # the page it would write
   pwsh -NoProfile -File Scripts/Write-TestCounts.ps1 -Path run.log
   ```

3. **The proof run**, on the finished head: every half green, DocCounts and Consts at the new version, and
   the expected-vs-actual lines reading no difference from the page just written.

`tkTest` ends with the block the writer reads, under the heading `Counts for docs/TEST-COUNTS.md, from this
run:` -- four lines, the CLI's per-suite line and its `N suites, M assertions` total, then `pytest: ...` and
`web: ...`. The writer takes a file holding the block or the whole transcript (`-Path -` reads standard input,
and lines can be piped in), reads the four lines after the last heading, drops a `pytest:` line's
`(via <python>)` (whatever parentheses the interpreter's name holds, as in `(via python3 (PATH))`), and checks everything before it writes: four lines in their shapes, a total that is the sum
of its suites, the suites exactly the registry's in the runner's order (so a block from another tree is
refused), and the version `consts.json`'s. A half that was skipped or failed prints a sentence in its line's
place (`pytest: NOT AVAILABLE -- ...`, `web: not run -- ...`), never a number, so its block is refused too.
`tkTestToolkit` alone prints only the CLI's two lines (under `CLI counts for docs/TEST-COUNTS.md, from this
run:`, which `tkTest` reads them by) and says in the other two lines' place that it did not run them; `-Fast`,
`-Slow`, `-Failed` or a named suite prints none, and a full run with a suite that did not pass names it and
prints none. A refusal names every reason, writes nothing and exits 2. The page is written UTF-8 with no BOM,
LF, in words the writer owns (`Format-P20TestCountsFile` in `Scripts/TestAll-Rules.ps1`); run again on the same
block, it writes nothing.

**What holds it.** `tkTestToolkit -DocCounts` fails, naming the file and the line, when a document it reads --
the root's, `docs/`'s, `web/`'s, `agent/`'s and `agentic/`'s Markdown -- types a count line anywhere but
`docs/TEST-COUNTS.md`, in prose, a table or a code fence: a run of five or more `Name N` pairs,
`N suites, M assertions`, a pytest total, or `N suites, N tests` (the shapes are `Get-P20CountLinePatterns` in
`Scripts/TestAll-Rules.ps1`, the one place they live). A document that needs the shape writes it with letters,
as this sentence does, or links the page. It holds the page to the writer's text for its own block, the block
to a full run's shape, and the version it names to `consts.json`'s, so a release that sets the version without
running the writer fails. It does not compare the page with a run or with the registry: that lag is the design.
It also runs the writer on a scratch copy -- a block round-trips, each malformed shape is refused with exit 2
and its reason, `-WhatIf` writes nothing. And CI refuses a pull request that changes the page without changing
`consts.json`'s version ("In CI", below).

**What else `-DocCounts` holds.** No single suite's row below carries a count of its own; `VERIFY.md`'s coverage table has a row for every verb in `config.default.json` and the modules' data files, and the verb counts its opening sentence states (always-on, module, total) are those same counts. It also holds the agent row below to the tree: its "in N files" is the number of `Tests/test_*.py` files, and each plain `(N)` after a file's name is that file's `def test_` count (an entry written another way, or with no count, is not checked). The same rule reads the standalone rows: a `pytest Tests/test_x.py` row whose second cell is `N` or `N (+ subtests)` is held to that file's `def test_` count, one counting rule for both places, and a mismatch fails naming the file, the number the page states and the number the file has; a cell of `--` or `in the pytest row` states no count and is not read, and a file a row names that is not in `Tests/` fails. The web row and the jest rows state no per-file count: there is no static count of a jest file's tests short of running jest, and the counts page's `web:` line holds the total. `Tests/fixtures/doc-counts/` has a fixture per pytest-count shape.

**The runners own their environment.** Every runner -- `Tests/Test-Toolkit.ps1`,
`Tests/conftest.py` -- removes every `TEAMS_WEBHOOK_*` variable for its own process tree by pattern and
puts it back afterwards, does the same for the two per-shell overrides, `P20_ACTIVE_SPACE` and `PROMPTS_ROOT` (`consts.json` `env.activeSpace` and `env.promptsRoot`) -- they beat the config files, so a shell that holds them would point every suite that copies `samples/hub` at a Space or folder that hub does not have (`Tests/Test-Toolkit.ps1` and `tkTest` through `Scripts/Hide-RunOverrides.ps1`, `Tests/conftest.py` itself; the browser smoke pins both for every server it starts); a suite that means to test an override sets it itself; `P20_STANDUP_AS_OF` (`env.standupAsOf`), the instant `Standup` reads the clock as while the run marker is set, is removed and put back with them, so a shell that holds it cannot pin a suite -- points `P20_USAGE_LOG_DIR` at a scratch folder so the run never writes into
your real usage log, points `P20_AGENT_CACHE_DIR` (`consts.json` `env.agentCacheDir`) at another so it never
fills the agent's real cache (`conftest.py` gives every test a fresh one, because a fixture's blob sha is
whatever the test says it is), points `P20_TEST_HISTORY_DIR` (`consts.json` `env.testHistoryDir`) at a third for
its children so no suite's scratch run writes the machine's test record ([Where the record lives](#where-the-record-lives)), and sets the run marker (`consts.json` `env.testRunMarker`, `P20_TEST_RUN`) that the
engine's one POST and `SendTeams` refuse on while it is set. `Tests/Test-Toolkit.ps1` also removes `TOOLKIT_QUIET_STARTUP` for the run (and `Test` removes it around the CLI half): the web UI's Test Health card runs `Test` through the bridge, which marks its child non-interactive with that variable, and every suite's shell would inherit it, where a stated refusal throws instead of exiting 2. Nothing to unset by hand, and a send from
another shell still works while a suite runs: the marker is an environment variable and lives only
in the runner's children. `Tests/test_runner_environment.py` and `tkTestToolkit -SendTeams` prove it; `Tests/test_run_overrides.py` and `tkTestToolkit -TestAll` prove the overrides the same way, each starting a run from a shell that holds both and asserting the suite saw neither and the shell has them back after.
`Tests/Test-Menu.ps1` does not lean on that: its scoring section points `P20_USAGE_LOG_DIR` at a scratch folder of its own and seeds the log it asserts against, so the "Most used" cases give the same answer run directly (`pwsh -NoProfile -File Tests/Test-Menu.ps1`) as through the runner, whatever this machine has typed.
**And the module does not undo it**: importing `utilities.psm1` reads the package's `.env`
into the process -- except while the run marker is set, because on a machine whose `.env` holds
webhooks that import put them straight back into every suite.

**The agent's tests never call a real `az` or `gh`.** A machine that is signed in to either must not
answer differently from one that is not, so `Tests/conftest.py` keeps both out of reach for the whole
run (`Tests/_tracker_cli.py`): a stand-in for each goes first on the `PATH`, where a child PowerShell
a test starts would find it, and a call from the test's own process is refused before anything starts,
reading as a tool that is not installed. A call a test did not ask for fails that test, and the message
names the command. A test asks by standing in for the tool -- it patches `subprocess.run`, puts its own
`gh` ahead on the `PATH`, or defines one in the child shell -- or, when the code under test asks in
passing and "not there" is the answer the test needs, with `@unreachable("az", "gh")` from the same
file. The tier probe's and the identity's kept answers are forgotten before every test, so which test
meets a call does not depend on the order they run in. `Tests/test_tracker_cli_guard.py` proves it with
a child pytest, and the Windows job runs that file too. This is the agent's rule only: `Tests/Test-Toolkit.ps1` has no such guard, and each CLI
suite stubs the tools it drives.

**On Windows** the Python is `python` (or `py -3`) rather than `python3`, and one more kind of skip
applies: `Tests/test_billing_script.py` runs `agent/ado/Get-WeeklyBilling.ps1` under **`pwsh`** and
skips as a whole when only Windows PowerShell 5.1 is on the PATH (`HAVE_PWSH`); the CLI suites that type
a verb in a fresh shell (`-Archive`, `-Setup`, `-Move`, `-Billable`, `-Start`) spawn `pwsh` too. A Windows machine with
PowerShell 7 installed runs everything; one without it reads short, and the summary line names the skips.

**Run as a file under Windows PowerShell 5.1** (`powershell -NoProfile -File Tests/Test-X.ps1`), with the same
result as under PowerShell 7: `Test-Design`, `Test-Rituals` and `Test-Connect`, and also `Test-ExitCodes`,
`Test-SendTeams`, `Test-Menu`, `Test-NewPrompt`, `Test-Web`, `Test-Cover`, `Test-Archive`, `Test-ThreadHash`, `Test-GenerateReview` and `Test-Agent`. `Test-ExitCodes`, `Test-SendTeams`, `Test-Menu` and `Test-NewPrompt` ran their cases in a child `pwsh` under
`$ErrorActionPreference = 'Stop'`, and 5.1 turns a native command's stderr line into a terminating error record
under `Stop`, so each now runs the child in a function-local `'Continue'` and reads its output as text; the
`-Command` text of `Test-SendTeams` travels as `-EncodedCommand` because 5.1 does not escape a double quote
inside a native argument. `Test-Web` does the same for its sandbox child and its wrapper probe, and
retries the write over a file it has just copied or a child has just read, which a scanner can hold for a moment under 5.1.
`Test-Cover`, `Test-Archive`, `Test-ThreadHash`, `Test-GenerateReview` and `Test-Sync` commit into a scratch git repository, and with `core.autocrlf` true git writes
`LF will be replaced by CRLF` to stderr on `git add`, which 5.1 under `Stop` turns into a terminating error; each
scratch repository is now created with `core.autocrlf false` in its own config, so the warning never fires.
`Test-GenerateReview` stopped under 5.1 on a different line, `fatal: not a git repository`, and that one was the script's own: `Scripts/Generate-Review.ps1` ran `git log` with `2>&1` in its caller's error preference, so a hub that is not a repository threw on 5.1 whenever the caller's preference was `Stop`. It now reads git through `Invoke-P20TrackerRead`. `Test-Sync` also clones an EMPTY bare repository for its hub, and git writes `You appear to have cloned an empty repository` to stderr, which `--quiet` does not silence; that one call runs under a function-local `Continue` and the output is read as text. The defect was the suite's: `Sync` itself never clones.
`Test-Agent`'s two pipe cases failed under 5.1 because the script was wrong, not the suite: a launcher run by
5.1 handed the child a second, inheritable copy of its own stdout that the .NET Framework keeps, so the reader never saw
EOF. `Scripts/Start-Detached.ps1` now keeps every pipe but stdin from crossing, and the cases are unchanged.

**`Test-Start` runs the same way, and its count is the same every run**. Its cases sit in one `try`, and under 5.1
the scratch package's `config.local.json` can still be held by the previous `Start`'s shell for a moment; the write that
followed used to throw, end the `try`, and drop the last cases with nothing said. The write now retries and asserts that
it landed, and a `catch` turns any other terminating error into a FAIL line, so a case cannot vanish silently.

**`Test-Config` runs the same way too, and its count is the same every run**. Its scratch packages are copied and
written to between child shells, and under 5.1 a freshly copied or just-written file (`config.default.json`,
`config.local.json`) can still be held by a scanner or a winding-down child: the next read, write or copy threw
(`being used by another process`, `Stream was not readable`) and the suite's top-level catch turned it into a FAIL. Every read, write and
copy of a scratch file now goes through one helper, `Invoke-LockRetry` (20 tries, half a second apart), which asserts: a file
held for ten seconds is a named FAIL, one held for a moment is waited for.

**A suite ends with a catch**. A CLI suite that wraps its cases in a top-level `try` -- one around all of
them, or one per group around its own scratch folder -- ends that `try` with
`catch { Assert-True 'the cases ran to the end without a terminating error' $false $_.Exception.Message }`
before its `finally`, written with the file's own helper (where `Assert-True` takes two parameters, the message
goes into the name). Without it, a terminating error -- a locked file, a helper's throw, a native command's stderr
under 5.1 and `Stop` -- ends the `try`, every case below it never runs, and where the summary prints in the
`finally` it prints a smaller `N/N` in green: a count that is short and says nothing, which is "a skip is not a
pass" failing one level down. With it, the early end is a FAIL line naming the error, and the count moves only
when it fires. A suite whose cases sit at script scope needs none: a terminating error there ends the script
before `Results:` prints, which is visible. The same goes for every `Assert-*` a suite calls: one the file never
defines prints `CommandNotFound` and is never counted. `Test-Portability`'s Clauses 11 and 12 refuse both shapes.

**A suite ends with its own verdict.** A suite that spawns a child `pwsh` and ends without an `exit` hands its
caller the child's code, so a passing run can report 1. Every suite's last statement is
`if ($script:failed -gt 0) { exit 1 }` followed by `exit 0`; an `exit <verdict>` that carries the suite's own
count is also accepted. `Test-Portability`'s Clause 17 reads every `Tests/Test-*.ps1` (the runner aside) and fails
naming each file that does not.

**The fixtures are LF on every host.** `Tests/fixtures/**` is pinned `eol=lf` in `.gitattributes`: the
golden texts and `previous-round.md` are compared byte for byte by all three runners, and a Windows checkout
under `core.autocrlf=true` would otherwise have them CRLF on disk and turn every such comparison red. A
checkout that predates the pin keeps its CRLF copies until `Tests/fixtures` is deleted and checked out again.
A test that reads a SCRIPT's source normalises it to LF on read (`Test-PRComments.ps1`); scripts are not pinned.

**Three cases run on Windows only**, and are the three skips a run on another operating system shows: a hub reached through
its 8.3 short name (`C:\Users\RUNNER~1\...`, what `%TEMP%` and `tempfile` hand out for a user name
that does not fit 8.3) for `NewSpace`, `StampDesign` and Billing. Every other case takes its
scratch tree in its LONG form through `Tests/_shortpath.py`, so the short form is tested on purpose,
once per verb, and not by accident everywhere.

**A suite that does not report has failed**. The runner reads each child's `Results: n/m passed`
through `Get-P20SuiteVerdict` (`Tests/Get-ToolkitSuiteRegistry.ps1`): no Results line -- the suite threw
before it got there -- is ONE failure, named under the summary box as `no Results line -- the suite
threw?`, and the Total goes red; a non-zero exit is at least one failure even after an `n/n` line; a
stated skip prints `Results: 0/0 passed` and exits 0, and reads as a warning.

**Running less.** `tkTestToolkit -Fast` runs a hand-picked set of quick suites (Consts, Compat, Menu,
Environment, PRComments, PullRequest, CloseWorkItem, PromptStatus, HubJson, Portability, Review,
BackfillStamps, Changelog, Sync, DocCounts) -- a few minutes, the set to run after a pull; some of them still start a host process for a case or two, but none starts one per case. `-Slow` is the rest, one host
process per case, which is where the time goes on Windows; `-Failed` reruns whatever failed in the last
run on this machine, from any checkout, read from `test-summary.<machine>.json` ([Where the record lives](#where-the-record-lives)), which also carries each suite's seconds.
The runner prints each suite's time as it finishes. On Windows, real-time scanning of `%TEMP%` and
the package folder is a large part of the cost of the slow set; excluding them is your call to make
knowingly.

| Runner | What it guards |
| --- | --- |
| `tkTestToolkit` | The CLI: every suite in the registry, in the runner's order. A suite's count is the first line of [`docs/TEST-COUNTS.md`](TEST-COUNTS.md), as of the last release, and a full run prints it for the release's writer ("The counts", above). What each suite guards is `tkTestToolkit -List`, and the module suites' rows below |
| `tkTestToolkit -Reminders` | The Organize add-on (its count is in the row above): the bucket and snooze rules over `Tests/fixtures/reminders/buckets.json` (shared with `Tests/test_reminders.py`), what `-Due` accepts, off means no verb, both verbs typed in a fresh shell -- create, snooze, edit (each switch its own line, the same values writing nothing), archive -- fifteen stated refusals with a refused edit writing nothing, and the bytes |
| `python3 -m pytest Tests/` | The agent (the last release's total is in [`docs/TEST-COUNTS.md`](TEST-COUNTS.md); on Windows `python` or `py -3`), in 85 files: `test_hub_links.py` (3) -- the one rule for a link in the hub over the shared table `Tests/fixtures/hub-links/table.json` through `is_hub_file` and `hub_files`, and the board and the Org route's reader for a Space's `current/` and an `org.json` linked in and out of the hub, the CLI's `-HubLinks` asserting the same rows; `test_signin.py` -- the Azure DevOps sign-in strip's state over a table, one row per Space and `az` state: `/env`'s `azSignIn` is `needed` on an active Azure DevOps Space with `az` installed and signed out and nowhere else, `az` asked only there and never to sign in, its answer held for the TTL and a refresh asking again; `test_requirements_floors.py` (5) -- the installed packages against the requirements files' floors, over a table: below a floor, at it, above it, an exact pin that differs either way, a package not installed, extras, a trailing comment, a marker, a name in another case or separator, an unreadable version, a pre-release, and the files read with their include once; stdlib only, so it never skips; `test_requirement_rules.py` (8) -- `Scripts/requirement_rules.py`, the one reading of a requirement line, a package name and a version that the floors check and the notices check share, over the shared table `Tests/fixtures/requirements/table.json`: each line's name, extras, specifiers and marker (bare and in parentheses, a comment, a direct reference, and the lines that name nothing), each name's PEP 503 form, versions in PEP 440 order, the spellings that read as one version, the text that is none, and both scripts reading through the module rather than a copy; stdlib only, so it never skips; `test_tracker_cli_guard.py` -- no test reaches a real `az` or `gh`: a child pytest over `Tests/fixtures/tracker-cli/guard_cases.py`, where a call nobody stood in for fails its test with the command in the message, from the test's own process and from a child that finds the tool on the `PATH` (through the shell, and a child PowerShell), a mark for one tool not covering the other, and a marked call and a stubbed one passing; `test_usage_burn.py` (16) -- `GET /api/usage/burn` and `/env`'s `claudeUsage`: the gate over the shared table `Tests/fixtures/usage/projects-root.json` that `tkTestToolkit -Burn` reads too, 404 with no verb run where it is false, the one reader -- `Burn -AsJson` through the bridge's runner -- and its hour on the disk, never past the answer's own `nextBoundaryAt`, a changed hub or config a miss, the burndown served as the verb answered it, a new typed reading a miss and never past the burndown's `renewsAt`, `?refresh=1` past it and a failed read not kept; `test_run_overrides.py` -- a shell's `P20_ACTIVE_SPACE` and `PROMPTS_ROOT` do not reach a test, proved by a child pytest started with both set; `test_first_run.py` (3) -- the first run's board as `GET /api/status` and `/api/env` serve it from an untouched copy of `samples/hub` with the shipped config: the first tutorial card Backlog, the other four Active, no other card Active so the lane can empty, and Demo's Active called To do while Backlog keeps its name; `test_visibility.py` (18) -- a Space's repository visibility: gh's word as the contract's, a Space of several repositories, the route per Space with `gh` stubbed (public, private, unknown when unanswered, not asked below Tier 1 or on ADO or with no tracker, an undeclared slug 404, read once per repository and an unanswered read asked again, and `?refresh=1` asking again past the cache for that Space's repositories only and past the tier probe, and asking nothing where there is no visibility); `test_new_space.py` (35) -- `NewSpace` typed in a fresh pwsh against a scratch package and hub with `gh` a stand-in or off the PATH (each form, each refusal writing nothing, adoption, `-WhatIf`, `-Discover`, `-Discover -Owner` with the owners, an organisation's and the shared-with-you lists, read-only marked, no `&` in a `gh` argument and an unseen owner refused, the proposals over `Tests/fixtures/spaces/proposals.json`, and -- on Windows only, skipped elsewhere by name -- a hub reached through its 8.3 short name), and `GET /api/spaces/candidates` with the bridge stubbed, the verb's own answer included, and absent; `test_surfaces.py` (4) -- see its row below; `test_ledger.py` (47) -- the Studio's Spaces card's one read of every GitHub Space, see its row below; `test_design.py` (46) -- the Design tab through a stubbed `gh` that answers the GraphQL shape and blob queries and the contents call: the listing (design/ before spec/, title, frontmatter description, the `> GitHub:` thread, a missing folder as an empty list, the structure flags, gh not answering as a reason), how often gh is asked (a cold listing one call with the query in a file, a warm one the shape alone, one changed note one more ask, new texts a hundred to an ask, the same count for 3, 60 and 190 notes, an unchanged sha never fetched again by a new process, a blob with no inline text read by the contents call alone), the detail served from the disk while the listing is fresh and a changed note opening with its new text, the cache folder per platform and its override, the front-matter parser, and the title rule and the state rule over their shared tables, the grouping by id in road order (a conflict shown as none, an id outside the contract's shape read as none, a note archived before its spec still a Spec), the search inside the designs, and the routes (the gate -- GitHub and Tier 1 only, an owner-grained address a 400 -- a bad path never reaching gh, an archived document by its path, and the cards that name a design); `test_reference.py` (19) -- the Organize add-on's `GET /api/reference`: each document's header and each search over the shared table `Tests/fixtures/reference/table.json` (the CLI's `Reference` verb asserts it too when it lands), the excerpt as plain words, a document returned whole with its path, a name that is a path or not markdown a 404, a missing or empty folder answering empty, and off being 404; `test_file_in_folder.py` -- the one way a route opens a hub file by a requested name, `file_in_folder` in `agent/core/config.py`, over a table: the names it finds, and every shape it must not (a climb, a separator of either kind, an absolute path, a colon in the name, a leading tilde, an empty name, a NUL, a very long name, a directory's name, other letter case), a link found only when the caller names a root and it ends at a regular file inside it (not one that leaves the root, a broken one or one to a directory), a file in a folder linked out of the root not found, and one in a folder linked inside it, or under a root reached through a link, found, and a folder that is missing or not a folder having no files, and `hub_files`' pattern matching a name as each platform's `Path.glob` does (exact on macOS and Linux, letter case ignored on Windows, stated through each platform's `normcase` on any host, and checked against this host's `glob` and `rglob`); the routes' own suites assert the same shapes through the app, and that each list offers exactly the links its open accepts; `test_readme_routes.py` (2) -- `agent/README.md`'s route tables and the app's own route list name the same routes, a missing row and a row for a route that is gone each failing by name; `test_repo_read.py` (10) -- the shared folder reader's own options: the query for `depth` (depth 1 is the query it always was, deeper nests `entries`, a blob's text asked for only when told to), a nested answer as paths in one call, a depth per folder and the repository root, an absent folder, the issues switch riding the same call, nested texts parsed from the one call, `parse=None` asking for no text and writing nothing to the disk cache, no `&` and the query in a file; `test_cache_prune.py` (18) -- the agent's disk cache is capped by one rule: records past 3000 or unseen for 30 days pruned on write, oldest-unseen first, over the rows file's `seen` stamps and the dress folder's modification times (a touched file survives, a write in flight is not a record), the opened bodies the same way, a hit rewriting the file only once its stamp is a day old, and a prune that errors leaving the cache as it was; `test_docs.py` -- the Docs tab's three routes through a stubbed `gh` (the listing one GraphQL call that nests, the document and image reads the contents route): the path rule over the shared table `Tests/fixtures/docs/paths.json` that `docRooms.test.ts` reads too (README.md or `.md` under `docs/`, never a `..`), the gate (an ADO Space, no tracker and Tier 2 answer `supported: false` and ask `gh` nothing), the README and the `docs/` tree sorted by path in one gh call however it nests (flat, 16 folders and four levels all the same, a fifth level not listed), the same rows as the contents walk made, nothing but the one shape call asked again after the in-memory cache is cleared, the cache, a refused path never reaching gh, and an image decoded to its bytes with its content type -- under `docs/` or anywhere else in the repository, never through a `..` -- one past the 1 MB the contents route inlines read from its blob by sha, a 413 past the 10 MB ceiling with no blob asked, the repository's `issues` address (empty with issues turned off, asked again when gh did not answer, read from the one repository record the visibility cache holds -- a cold document read with the record warm, from the ledger or the listing, makes no `repos/<repo>` call, and with it cold asks once and holds it for the visibility read too), a document the Space's ready checkout holds answering with its absolute path (`file_path`, the text still the tracker's) and none without a checkout, from another repository's clone, for a file the clone lacks or through a link out of it, and no `&` in any `gh` argument; `test_backlog_github.py` (12) -- the GitHub Issues list and report through a stubbed `gh`, including the Issues tab's state axis (`?state=open\|closed\|all`, anything else read as open), closed rows sorting after open ones, and the worker read from a label's `Routed to` description; `test_milestones.py` (10) -- the Milestones card's read through a stubbed `gh api .../milestones?state=all`: the reached rule as a table (0 of 0, 0 of n, n of n open, n of n closed, mixed), the fields, gh not answering as a reason, and the gate (GitHub and Tier 1 only, gh never asked elsewhere); `test_switch_space.py` (2) -- `POST /api/switch-mode` walked a → b → a: `/env` says the new Space at once, an unknown slug is refused and writes nothing, and `config.local.json` comes out saying `activeSpace` alone, the old `activeOrg` dropped; `test_clock.py` (6) -- a day from git is the reader's LOCAL day: one instant read on seven clocks from the shared table `Tests/fixtures/clock/local-days.json` that `Test-BackfillStamps.ps1` reads too, and no agent code asks git for a zoned date; `test_growth_status.py` (3 tables, 20 cases) -- what a growth file says about itself is what the page says: both generations of the Outcome heading, Delivered yes / no / absent, and every status word; `test_env_org_state.py` (11) -- the Environment card's ADO row tells "never asked" from "tried and failed", so an archived or a local org cannot fail it; `test_offered_orgs.py` (5) -- which orgs a person is offered to pick from once the Example org is dismissed, over the ONE table `Tests/Test-Config.ps1` reads too; `test_ado_enabled.py` (6) -- whether Azure DevOps is part of what is shown, over the ONE table `Tests/Test-Setup.ps1` reads too (status, tracker and flag: a connected GitHub Space is off), and what `/env` serves for it; `test_parsers.py` (62, including `milestone_order` -- a release's order over `Tests/fixtures/parsers/milestone-order.json`, which `tkTestToolkit -Plan` asserts too -- `assigned` -- a card's **Assigned:** line over `Tests/fixtures/parsers/assigned-lines.json` -- `agent` -- a card's **Agent:** line over `Tests/fixtures/parsers/agent-lines.json`, and its id in the model map over `Tests/fixtures/parsers/models.json`, a missing or broken map read as empty, and a worker size's current id over the same file's `sizes` -- `resolve_card_agent` -- who worked a card, by its Agent line, an older card's Assigned worker, its commits' Co-Authored-By trailers or none, and by the label under an order that names it, with the trailer names, the model a trailer names and git's batch of messages, over `Tests/fixtures/parsers/agent-source.json`, which `tkTestToolkit -Triage` asserts too -- `from_record` -- a card's **From:** line over `Tests/fixtures/parsers/from-lines.json` -- the folder states (`backlog/`, `archive/`) read FIRST over `Tests/fixtures/parsers/states.json` -- and `commits` -- git's bullets counted, never a `**Started:**` line -- with the two person-written tokens' fixtures asserted from the CLI suite too, with the card-id table `card-ids.json` that `Test-Archive.ps1` reads too) over the shared fixtures in `Tests/fixtures/parsers/`; `test_backlog.py` (10) -- the Backlog's rows: `backlog_rows` over the shared table `Tests/fixtures/parsers/backlog-order.json` that `tkTestToolkit -Backlog` reads too, every case and a case for every rule, and `GET /api/backlog` over a scratch Space (the table's rows from disk, a Space with no tracker, the filters as query arguments, an Azure DevOps Space a 404 naming `MyWork`, a named Space read from its own folder and its own tracker, an undeclared one a 404 naming it, no folders no rows, and nothing written); `test_billing_script.py` (33) -- including a planned card in `backlog/` never billed -- `agent/ado/Get-WeeklyBilling.ps1` run for real, under pwsh: against a scratch git hub it bills the folder the caller names and refuses without one (a dot, a folder two levels down, a subfolder of a repository, a short Windows path), reads the review day from git or from a person's `**Review:**` line, treats a mechanical commit as no work, bills a commit rebased past the week on its own day and not one authored after it, says "no activity" as JSON rather than prose, and refuses a day that is not `yyyy-MM-dd` and a window that ends before it starts, while one day is a window; and on a hub with no git at all Daily is built from the cards' own dates -- `**Billable:** no` takes a card off and is counted, a file that is not a card is never billed, a card with no date is counted and not guessed, a hub-wide folder move bills nobody on a day they were not open; `test_card_model.py` (30) -- including `billable`, `assigned`, `agent`, `commits` and `tracker`, a card in `backlog/` served as Backlog and listed after the cards in play (each card names its own tracker from its own link), `/env`'s `deckArchived` (the decks this machine has put away, a list of ids, each once, anything else none), `/env`'s `firstRunWelcome`, true unless the card says otherwise, that a week which could not be built says so in `error` while an empty week does not, that `GET /billing?week=last` asked twice around a change gives two answers, because a week is not cached in memory, and that a `since`/`until` window reaches the script as `-Since`/`-Until` while half a window or a value that is not a day is refused in the script's words with no PowerShell started; the Card model end to end through `GET /api/status`: id from the filename, type from the heading against the CONFIGURED types including one added in `config.local.json`, and a card with no work item deriving its state like any other; `test_status.py` (8) -- `GET /api/status`'s reads: a card's `modified` day over the shared table `Tests/fixtures/status-modified/history.json` that `Test-Status.ps1` reads too (a renamed card, a card moved from `backlog/`, one changed since its last commit, one never committed, a name outside ASCII, a hub that is not a repository), ONE git call for every card in `current/` and `backlog/` (forty cards, one call), the shared reader `core/git_history.py`'s keys and its answer outside a clone, and the card page's design listings read once per request and not at all for a line with no id; `test_tier_parity.py` (2), which runs `Scripts/Resolve-TierDecision.ps1` and `agent/core/tier.py` against the spec formula over every input combination; `test_config.py` (32) -- the hub comes from config, not from layout, the Python merge behaves as `Merge-SpacePatch` does, and a local `orgs` written as an array warns instead of being ignored; `test_bridge.py` (48) -- the allowlist is the live command table, a name outside it is refused, a parameter with spaces is not, `Env` is run for real so a broken PowerShell half cannot pass, `StartWork` is run for real (in the table with Team Agile on and rejected off, the `Tests/fixtures/start-work/` block byte for byte, a refusal's sentence), `Staff` is run for real (rejected off, `-WhatIf` writing nothing, `-Preset S` writing `org.json`, a refusal's sentence, `-Seat -Vacate` taking the model and the session and nothing else, and a seat address that starts with any dash the binder reads refused and writing nothing), and `NewPR -WhatIf` is run for real from a Toolkit checkout on a branch of its own, to prove it reads the card and never that checkout -- and, on a GitHub board with `wsRoot` set, that it works from the card's own clone at `<wsRoot>/<repo>`, taking the clone's branch when the card names none; `test_bridge_refusals.py` (11) -- a verb that refuses is `status: error` with its stated sentence, never `success`, run end to end for the same reason; `test_features.py` (7), which pins the flag-scope rule; `test_health.py` (2) -- `/health` names the checkout the agent runs from (`package_root`), which is how `tkAgent -Stop` and `-Reuse` tell their own agent from another package's; `test_model.py` (11) -- the provider profile: `ai.model` from config with the shipped default and the literal agreeing, a missing key or a missing SDK as a stated reason before any network call, the one SDK call carrying the model, the system prompt and the effort, the same call run through the real installed SDK against a canned HTTP transport (skipped, with its reason, where the SDK is absent), and no route module owning a transport of its own; `test_env_probe.py` (10) -- `/env` neither holds the event loop nor re-probes `az` on every call, and its `startWorkLaunch` follows `claude` on the PATH; `test_hub_sync.py` (15) -- a git hub's distance from its remote (a hub whose path holds a space and ends in a separator reads too): under `storeSync: none` nothing runs and `/env`'s `hubSync` says `off`; under `git`, `ahead` rides on `/env`, which never fetches and holds the local read for the TTL; `behind` and `checkedAt` are null until `POST /api/hub-sync/check` fetches, a second check inside the TTL does not fetch and `?refresh=1` does, a failed fetch keeps the last count and its time beside `checkFailed`, and the bridge forgets the ahead count after a verb; then `Scripts/Get-HubSyncState.ps1` run for real against a scratch remote -- ahead with no fetch, behind after one, an unreachable remote as a fetch error with ahead still read, a folder below the root refused in the CLI's words; `test_tier_probe_merge.py` (15) -- the tier probe is keyed by the GitHub owner (an Azure DevOps address by its URL), concurrent misses share one probe (ten Spaces under one owner, one probe; two owners, two), a probe that raised reaches everyone who shared it and is not cached, and the TTL and `probe_cache_clear()` still forget; `test_log_override.py` (5) -- a test run writes to a scratch log, not to the engineer's; `test_hub_json.py` (55) -- the hub declares its own orgs, its folder names and its `storeSync`, in the order the CLI resolves them and with the same warnings, plus the cross-loader parity case over `Tests/fixtures/hub-parity`, and a renamed shipped Space's old slug over the table `Tests/fixtures/space-renamed/table.json` that `Test-HubJson.ps1` reads too; `test_consts.py` (26) -- `consts.json` parses, every key resolves to the value all three halves agreed, and no runtime Python retypes one; the Docker image's nginx template states the agent's headers, and sends a route that is also a folder (`/lounge`) to the app, with no redirect; `test_identity.py` (23) -- who "me" is, resolved the way the CLI resolves it, with `az` stubbed throughout; `test_config_routes.py` (21) -- the three config routes build the argv the bridge's contract needs, answer refusals as typed bodies, clear the two TTL caches only on a successful write, and are checked against the real verb in a scratch package; `test_space_checkout.py` (13) -- a Space's checkout: the path and origin rules over the shared table `Tests/fixtures/space-checkout/table.json` (an absolute-path row carries `os`, `posix` or `windows`, and this file and `tkTestToolkit -Design` each run the rows for the platform they are on plus every row with none, so the file passes under Python on Windows), a trailing separator taken off and a root keeping its own, the configured path's reasons (unset, relative, missing, not a repository, another repository, an origin off GitHub), `load_config` carrying it from `config.local.json` alone, and `GET /api/design` carrying it fresh on every request; and the four the modules brought, below |
| `cd web && npm test` | The shell -- preceded by `tests/viteconfig.mjs`, checks on what `vite.config.ts` asks for (a build declares no `/api` proxy and so never resolves `web.agentPort`; serving resolves one and prefers `P20_AGENT_PORT`; the dev port stays the literal `Start-Web.ps1` and `Show-ConfigHelp.ps1` find by regex). It is not a jest suite because it is not about the bundle: it loads the config the way Vite does, for both commands, and it exists because resolving the port unconditionally stopped the production image building at all. Then the jest suites (their count is in the command block above) -- among them the deck engine's own, carried with it (`DeckPlayer`, `PresenterNotes`, `useVoiceControls`, `voiceCoverage`), and `DeckPlayer.audiobook.test.tsx`, this repo's own: an `audiobook` deck opens in Suitcase at desktop width with prev and next beside the transport, the browser's voice reads a slide with no clip (or the slide lives its read time silently with no speech API), pause holds it, and a deck without the hint keeps the desktop rule and never reaches `speechSynthesis`: `NewSpaceDialog.test.tsx` the Spaces card's + and its dialog -- the picker with Public/Private, an Archived chip sorted last and the Spaces disabled, the Owner selector, a Read-only chip and the **Add owner/name** row, search, the proposal shown and editable, the typed `owner/name` when `gh` or the agent cannot list, own cards, a refusal in the verb's words, success adding the row without a reload; `newSpace.test.ts` the dialog's mirror of the verb's proposals over the same shared table; `SpaceLifecycleDialog.test.tsx` a Space's Retire and Remove from its row -- the house confirm showing the verb's `-WhatIf` before Submit can be pressed, a Remove run with `-Force` and a Retire with the slug alone, a refused preview keeping Submit shut while Cancel works, a refused run kept in the dialog; the row menu's two entries are in `FoyerCard.test.tsx` and their rule (`spaceLifecycleActions`) a table in `foyer.test.ts` and `scenarios.test.tsx`; `prefetchModules.test.tsx`, `settingsStore.test.tsx` and `SettingsDrawer.arrive.test.tsx` the settings drawer's first opening -- a module's prefetch started once after `/env` and never for a module that is off, the settings list and schema kept for the session, a second opening drawn from the store with no loading state while the refresh is in flight, a save still refreshing the list, and a linked row focused when its list arrives long after the drawer opens; `registry.test.tsx` is the registry contract, including settings sections, named slots, chromeless paths, which switched-off module owns a path, and the avatar menu's destinations; `AvatarMenu.test.tsx` the avatar menu's Space entry -- today's submenu at `SPACE_QUICK_MENU_THRESHOLD`, past it the quick menu: the box focused, the active Space first and checked, typing narrows by name or slug and Enter switches through the same call, the arrows, View all only when the short list leaves some out, the empty-result sentence, Escape back to the Space entry; `changelogParse.test.ts`, `releaseNotes.test.ts` and `WhatsNew.test.tsx` what's new -- the parser (released sections newest first, `[Unreleased]` left out, entries with their continuation lines, CRLF), which sections open on their own by the running version and the browser's mark (none, skipped versions newest first, a downgrade, an unreleased build) and the mark held in memory when storage throws, the dialog opening once per version and not on the second load, the account menu's item present with every module off and reopening it, and the dialog drawn from the REAL `CHANGELOG.md` section for `consts.json`'s version, headings and entries as written (`tests/changelog.jest.cjs` is the `@changelog` alias under jest); `themeList.test.ts` the named themes -- both kinds in both modes, a flat theme opaque all the way down, white on every primary button at AA, a brand tint badge's text on its background at AA, the legacy `dark`/`light` values, the WHOLE accent following the theme, every named theme's record and Fluent theme equal to `shell/fixtures/themes-93d9d88.json` (the themes as 1.4.0 drew them, each with its own accent), and neither theme file reading the product's accent; `accent.test.ts` the product's accent -- one key at the ramp's 80 and sixteen steps generated from it, dark to light, near the values asked for; the landing page's accent properties and the wordmark's default blob read from the ramp; every landing accent property following the key (built from a cyan ramp, each is that ramp's step and none is rose); no app theme wearing a step of it; the light face the deepest step the ink reads on at AA; the landing's call to action's text chosen by number and held at AA; and no accent hex typed anywhere in `src/` but `shared/accent.ts`; `configLabels.test.ts` the settings drawer's words -- the two first-run switches named for hiding, the banner's drawn inverted -- -- a named key, an org's field whatever the org is called, a key the drawer asks reading as its question with the Space's name filled, and the fallback that keeps an unnamed key usable; `prepareMarkdown.test.ts` what a card's text needs before it is rendered -- comments, front matter and field lines, with fences and wrapped prose left alone, plus the contents list's headings -- h2 and h3 with a level, an orphan h3 at the top, repeated words given distinct ids, the section a part belongs to -- and the doubled-title rule; `consts.test.ts` the contract file -- it parses, this half reads it, `toRegExp` turns a portable pattern into a JS one, and no `.ts`/`.tsx` under `src/` retypes a guarded literal; `envBadge.test.ts` the Environment card's headline -- Archive and Local are not warnings (Local is green), only an active org that tried and failed is, and it says Offline; `EnvCard.recipients.test.tsx` the card's Teams recipients -- Every Space or This Space with the variable's state, and under `features.communication` off no row and no fetch of the rows' chunk even when the block is sent; `hubSync.test.ts`, `HubSyncRow.test.tsx` and `HubSyncLine.test.tsx` the hub's sync state -- every state the agent's `hubSync` can be in as words, one row each, `behind` never without its time and "in step" never before a fetch; the Environment card's Store sync row fetching once when the page opens, Sync the hub running the `Sync` verb and showing its answer verbatim then checking past the cache, and under `none` what carries the folder with no button and no numbers; the foot line absent under `none` and in step, linking to the System page, never asking for a fetch, and drawn by each of the four cards that write into the hub; `legalMoves.test.ts` a person may move a card to every lane ahead of it and none behind, and each lane says who puts a card there; `cardActions.test.ts` the one action model the list and the board both render, as a TABLE -- an ADO card and a card with no work item at Active / In Progress / Code Review / Done, each with Azure DevOps on and off, one row each asserting every action present, which are disabled and why: Open in ADO and Create PR ABSENT on a card with no work item or with ADO off, Create PR DISABLED with no commit recorded (naming `{prefix}ThreadHash`) or with a PR already open; `laneNames.test.ts` the org's own words for its lanes, keyed by the contract's; `promptFilters.test.ts` the predicates the list and the board share -- text as an exact id, a substring or the words in any order, type with an Untyped bucket inside All, the type row counted from the cards -- including the unlinked cards a repo filter hides; `logChart.test.ts` the Log card's chart days oldest-left whatever order the agent serves them, and a badge that says `latest 500` only when the answer was cut at the cap; `billingNote.test.ts` and `useBillableToggle.test.ts` -- what Daily Activity says it was built from and left off, and the words of the billable toggle; `cliBridge.test.ts` the CLI parameter contract, `Billable`'s argv included and `Route`'s (the number positional, one switch per answer, a milestone title one element) (a filename, and `-No` or nothing -- there is no `-Yes`), `MeetingAgenda`'s (`-Date`, `-Type` only for a series that is not the 1:1, one switch), including the config card's payload builder; `usePagination` and `usePersistedState` the two shared hooks; `filtersSlice.test.tsx` a Space switch opens with the drawer clear -- the six values back at their defaults on a successful `switchMode`, an unrelated or rejected action leaving them, and the Docs and Design filters cleared while the Spaces card's stays (`clearPersisted`); `dates.test.ts` the one clock -- every day helper pinned at 23:30 Pacific, where the UTC date is already tomorrow, `timeAgo`'s words, and a walk of `src/` that fails if any file slices or splits a `toISOString()` down to a day; `thinScrollbar.test.ts` the one themed scrollbar -- the webkit bar and the standard pair from the same token, and no other file under `src/` styling a scrollbar; `StatTile.test.tsx` and `IssueReportCard.test.tsx` the one way a card counts -- the number beside its caption in the boxed tile, a colour only when the card passes one, a Tooltip able to wrap it, and the Issue Report's three counts in it; `ConfirmDialog.test.tsx`, `CardActions.test.tsx` and `RetireGoal.test.tsx` the one grammar for dialogs and row actions -- the house confirm, busy and a refusal in place, a lone secondary action in the menu with the external link last, and Retire asking through it; `DesignList.test.tsx` the Design tab's list and reading room -- and, since L2b, search inside on the button with its hits, reasons and note, and the Archived group's outcome chips -- one list grouped by state in road order with Complete and Archived collapsed to a count (design lifecycle L2), a row the design with its state, id and thread, the not-shown line and the empty state that teaches, the thread after the document in one viewer and only from the Space's own repo (Studio S2), an archived document by its path; `DocsLanding.test.tsx` the Docs tab landing on the README with the `docs/` tree folded beside it, Open on GitHub last, and one document's room handed its repo path and the anchor its address carried; `docLinks.test.ts` and `DocLink.test.tsx` the three link kinds -- a room (anchor kept), an anchor that scrolls, out in a new tab with the hover sentence for a repo file the room does not read -- and the image rule; `docRooms.test.ts` the docs path rule over the shared table the agent reads too, one resolver for both rooms, every repo image through the agent and an issue of the repository opening its room; `markdownPlugins.test.tsx` also holds a `#N` mention to a link in prose and to text in code, in a link and with no issues known; `MyWork.test.tsx`'s chip groups the Issues tab's three axes -- state and assignee asked of the agent, worked by over the list, each remembered per browser, closed rows wearing their state; `ActionDialog.titles.test.tsx` and the Backlog rows of `MyWork.test.tsx` the string pass -- each dialog door's title and each Backlog state naming its tracker and its thing, with no ADO word on gh soil; `deckList.test.ts`, `DeckPage.test.tsx` and `DeckPickerCard.archive.test.tsx` a deck's page and the Decks card -- the list with decks archived on this machine as a table, the Config edit Archive and Unarchive send, each deck file named for its id, the page's facts read from the deck file, Play to the player, a row's click to the page and its menu with no link out; `homeBanner.test.tsx` the first-run banner is in Home's slot only while `/env` says `firstRunWelcome` -- never before `/env` answers; `refinedFaces.test.tsx` the refined cast the landing page and the org chart share -- the landing page's three portraits rendering exactly the markup they had before the faces were shared, and every face drawn, and drawn differently; `landing.test.tsx` the landing page's words are the README's -- the logo, the tagline, the sentence, the three ways, the five quick-start lines, the footer's documents as files that exist and the notices' narration sentence, each found as written, a README missing a piece refused by name, and the page drawing exactly those with band 3 absent while it is held; and the modules' own, below |
| `cd web && npm run smoke` | The two halves together, in a real browser. **Two modes**: 28 checks with every flag off (the default) and 32 with `--modules=on` (the three Home-tab checks and the board's lane check run in both) -- see below. CI runs neither of these two, only `--studio`, `--matrix` and `--a11y`: see "Which smoke modes CI runs", below. And a third that brings its own servers, **`--studio`** (`npm run smoke:studio`): a leftover `features.studio: false` leaves the Studio tab and its Spaces card in place; a module flag set true then false through `PUT /api/config` under the running agent shows its nav entry on a reload and drops it on the next; and the Spaces card on `Tests/fixtures/hub-spaces` -- each tag's count and the chip's total, each filter's rows, the tags and the header holding their boxes as the filter changes, the choice kept after a reload, a fresh browser context opening on All. And a fourth on the same footing, **`--matrix`** (`npm run smoke:matrix`, Chromium only): one pass per module flag -- growth, communication, organize, deck, lounge, solitaireAgile -- each alone on, asserting its nav entry (the row of `docs/SCENARIOS.md`'s "The nav, by module"), its page with the fixture hub's data, its data and source requested, and every other module's nav entry, data and source absent; the board's lanes by tracker, around those passes -- four with the fixture's planned card in Active while the Space has an Azure DevOps address, five with it in Backlog once the Space has a GitHub one; the flip again, on the Lounge; and each persisted choice -- the Spaces filter, the Reminders filter, the theme, the Lounge's tic-tac-toe, the standup player's mute -- in a new context (its default, then a choice kept across a reload) and in one whose `localStorage` and `sessionStorage` throw (drawn, no page error, still answering a choice). And a fifth, **`--a11y`** (`npm run smoke:a11y`): axe on every page the registry mounts, flags off and on, in `seaglass` and `aurora`, the findings listed by impact -- a gate that fails on any serious or critical one, see below. And a sixth that needs no servers at all, **`smoke:landing`** (`npm run smoke:landing`): it builds the landing page, serves it locally and follows every link (a same-origin one must answer 200; the repository link and each file link into it are held against the tree rather than the network), then checks the banner at 390 px (no horizontal scroll, the words stack, the figures drop below) and at 1280x640 (the first screen holds the whole banner). And a seventh, **`--first-run`** (`npm run smoke:first-run`): on a copy of `samples/hub`, Demo's board with the first tutorial card alone in Backlog and four in To do, the card dragged to To do and the moved file read back from `demo/current/` |

**The subtest count needs a recent pytest.** `N subtests passed` is printed by pytest 8.4+ and 9.x,
which report `unittest` subtests natively; an older pytest runs the same assertions and prints only
`N passed`, with no mention of them. Both are the same run. If the second line is missing, check
`pytest --version` rather than looking for a plugin -- nothing in `agent/requirements-dev.txt`
supplies it.

**A missing Python dependency skips one file, not the run.** `pytest` imports every test module
during collection, so a module-level `sys.exit()` or an unguarded `ImportError` ends the whole
session with **zero tests** rather than skipping the one file that could not import. The files
that reach `fastapi.testclient` therefore route their imports through `Tests/_skipguard.py`, which
raises a real module-level skip under pytest and keeps the `python3 Tests/test_x.py` direct-run path
printing `SKIP:` and exiting 0. Without `httpx` installed those files skip and the rest still runs;
with it, the full run. **That is an acceptable run,
not a broken one**: a machine that only wants the CLI does not need the Python test dependencies,
and the skips are named in the summary so nobody mistakes the short run for the full one. `tkTestToolkit -Agent` asserts the shape statically, so it holds on a machine
with no Python at all.

## Where the record lives

`test-summary.<machine>.json` and `test-results.<machine>.log` are kept in **one folder per machine**, outside
every checkout, so a run made in any git worktree reaches the Health card whichever checkout the agent runs
from:

| Platform | Folder |
| --- | --- |
| macOS | `~/Library/Application Support/ToolKit/TestHistory` |
| Windows | `%LOCALAPPDATA%\ToolKit\TestHistory` |
| elsewhere | `$XDG_STATE_HOME/toolkit/test-history`, else `~/.local/state/toolkit/test-history` |

`P20_TEST_HISTORY_DIR` (`consts.json` `env.testHistoryDir`) moves it. While the run marker is set and that
variable is not, there is **no folder at all**: nothing is written and nothing is read. Each runner resolves the
real folder before it sets the marker, writes its own records there by name, and points its children at a
scratch folder, so a suite that starts a runner in a scratch package never writes this machine's record. The
pieces are in `consts.json` `tests`, and `Scripts/Get-TestHistoryDir.ps1` and `agent/core/log.py` are held to
one table, `Tests/fixtures/test-history/paths.json`, from `tkTestToolkit -TestAll` and
`Tests/test_test_summary.py`.

Before this folder, each checkout kept the two files at its own root. A reader or writer that finds no file for
its machine in the folder **copies the one its own checkout kept, once** (each file on its own), so the first
read after upgrading is the last record, not "not run"; the old file is left where it is and is not read again.
It is copied, not merged: of a main checkout and its worktrees, whichever reads first brings its record, and later
runs write over it. Another machine's `test-summary.<machine>.json` still shows on the card the way it always
has: copy it into this folder beside yours. Nothing syncs it.

## Two runs at once: -Isolated

Two full `tkTest` runs started at the same moment on one Mac can crash each other: PowerShell children die
at startup with `The given assembly name was invalid`, the name cut short. Both runs read and write the same
startup caches under the home folder (`~/.cache/powershell`) and the same test-history file. A plain `tkTest`
is still one at a time per machine. **`tkTest -Isolated`** runs the same halves, prints the same summary,
expected-vs-actual lines and counts block, and gives the run state of its own:

```powershell
tkTest -Isolated         # a folder of its own, removed after the summary
tkTest -Isolated -Keep   # the folder is left in place, and its path printed
```

The run's folder is `/tmp/p20-isolated-<process id>-<random>`, made fresh and readable by you alone; the
process id and the random part keep two runs started in the same second apart. The verb starts the usual run
(itself, without the switch) in a child whose environment points into that folder; the shell you typed it in
keeps its own environment:

| Folder | Variables | What lands there |
| --- | --- | --- |
| `home/` | `HOME` | everything a tool keeps under the home folder: PowerShell's user module folder, npm's cache and logs, .NET's per-user files |
| `tmp/` | `TMPDIR`, `TMP`, `TEMP` | temp files, jest's cache, and .NET's diagnostics socket for every process |
| `cache/` | `XDG_CACHE_HOME` | PowerShell's startup caches (`StartupProfileData-NonInteractive`, `ModuleAnalysisCache-*`) |
| `data/`, `config/` | `XDG_DATA_HOME`, `XDG_CONFIG_HOME` | set so nothing reaches the real ones |
| `history/` | `P20_TEST_HISTORY_DIR` | the run's own `test-summary.<machine>.json` and `test-results.<machine>.log` -- never the machine's ([Where the record lives](#where-the-record-lives)) |

It sits in `/tmp` rather than the per-user temp folder because a socket path on macOS holds at most 104 bytes:
the per-user temp folder plus a run folder is long enough to cut .NET's socket names short, and two processes
would then aim at one socket.

**What the run carries from your real home**, so that its counts are a plain run's: the test venv
(`~/.venv-toolkit`, linked, so the agent half picks the same Python and its line still ends
`[via ~/.venv-toolkit/bin/python]`), and git's global settings (`~/.gitconfig`, and `config`, `ignore` and
`attributes` under `~/.config/git`), copied, so a suite that builds a fixture repository reads what it reads
in a plain run. Nothing else: `gh`'s and `az`'s sign-ins stay where they are, because no suite may reach a real
tracker. An isolated run's counts are a plain run's on the same commit; a difference is a bug.

**Ports: none to move.** No half binds a fixed port -- the suites that serve HTTP ask the system for a free one --
so two runs cannot collide on one. The browser smoke, which does use the dev server's port, is not part of `tkTest`.

Without `-Keep` the folder is removed after the summary, whatever the verdict, and a link inside it is unlinked,
never followed. With `-Keep` it stays, so a failure can be read afterwards: the run's history is in its
`history/` folder. Remove it yourself when you are done. A kept folder holds a `.p20-kept` marker file, which is
how a later run knows to leave it.

**A run that is stopped.** Ctrl+C reaches the same `finally` that ends a normal run, so a stopped run removes its
folder too (after the child has exited). A run that is killed outright runs no `finally`, and its folder stays.
Every `-Isolated` run therefore starts by sweeping `/tmp` for those, and says `Removed <folder>, left by an earlier
isolated run that was stopped.` for each one it removes. The sweep takes a folder only when all of this holds:

- its name is a run folder's (`p20-isolated-<process id>-<random>`) and it is a real folder, never a link; nothing
  else in `/tmp` is read or touched;
- it was last written more than a day ago;
- it holds no `.p20-kept` marker, so a folder `-Keep` left is never swept, however old;
- the process id in its name is not alive, so a run that is still going is never removed. An id the system has
  reused keeps a dead run's folder until that process ends, which errs on the side of leaving it.

A folder kept by an earlier version has no marker; touch `.p20-kept` inside it to keep it.

The age, the marker's name and the line are in `Get-P20IsolatedRunPrefix` (`Scripts/TestAll-Isolated.ps1`). It also
holds the sweep's folder, `/tmp` unless `P20_ISOLATED_SWEEP_BASE` names another: the suite's own seam, so a stubbed run
never sweeps the real `/tmp`.

**A known limit: the shell you type it in.** Only the child is isolated. The PowerShell that runs
`tkTest -Isolated` itself started before the switch was read, so it read the real home's startup caches, and it
writes them again when it exits. Pairs of isolated runs started in the same second have passed with this
in place, so it is left as it is; if two runs ever do crash at the launcher's own start, start them a moment apart.

**macOS only, in this version.** On Linux and Windows `-Isolated` refuses and says so (exit 2), and so does
`-Keep` without `-Isolated` everywhere. There, run one `tkTest` at a time. `tkTestToolkit -TestAll` holds the
plan (what each variable is set to, what is carried, the socket-path budget), the two refusals on every host,
the sweep of stale folders (in a scratch base: stale, fresh, kept, live and unrelated folders), and on macOS a stubbed isolated run end to end.

## In CI

Four workflows. `release.yml` runs on a tag push alone: it reads the tag's section out of
`CHANGELOG.md` and publishes the GitHub Release with it, refusing a tag with no section or one cut while `changelog.d/` still holds an unfolded entry, with the
default token and the one permission a release needs. `pages.yml` deploys the landing page.
`codeql.yml` runs CodeQL's default queries over the web (JavaScript and TypeScript) and the agent (Python) on every push to `main`, on every pull request and weekly, with `contents: read` and `security-events: write`; PowerShell is not a CodeQL language, and the CLI half's scanner is the PSScriptAnalyzer lint that `docs/CONTRIBUTING.md` ("Lint") names.
`.github/workflows/verify.yml` runs the Ubuntu jobs and two Windows ones, and they run on different triggers. **The Ubuntu jobs** -- `changes`, `cli`, `agent`, `web`, `contract` and `verify` -- run on every pull request, on every push to `main` and from the Actions tab's button, and the one named **Verify** sums them up: it is the check that says whether a pull request's run passed. **The Windows jobs**, `windows` and `ps51`, are slower and run on a schedule (once each weekday evening, against `main`), from the same button, and on a pull request that carries the `ci` label, for a change heavy on PowerShell that wants the proof before it merges -- `ps51` on such a pull request only when the filter below puts the CLI half in scope. The label works on an open pull request: adding it starts a run on the head as it stands, with both Windows jobs in it, and no push is needed. The cost is that any label added to a pull request starts a run, which takes the place of one still in progress; it is the whole workflow on the same head, so nothing is lost but time. The run it replaced is cancelled, and that run's **Verify** reports a failure on the head; the failed check stays the visible one until the new run's **Verify** finishes, which on a labelled pull request is after `ps51`, and the passing one then takes its place. A red **Verify** straight after a label is that, not a failure of the change. The button still runs Windows on any branch (`gh workflow run verify.yml --ref <branch>`). An ordinary pull request and a push to `main` run neither. The `windows` job waits on no other job, so the filter never skips it, and **Verify** does not wait for it. The `ps51` job needs the filter, which does not run on the schedule, so it asks only that the run was not cancelled: a scheduled run starts it whatever the filter did. **Verify** waits for `ps51` and reads it as needed on exactly the runs its own `if` starts it on (the same expression, `WANT_PS51`), so the button and a `ci`-labelled pull request that reaches the CLI hold the check to it, and any other run reads it as not needed. A scheduled failure is not re-run, and the workflow files nothing (its token has no `issues: write`): GitHub's notification reports it, a person files the issue with the run's URL, and the next morning's first merge carries the fix.

**A cancelled run's log names the suite that stalled.** The CLI runner prints `<Suite> -- started <HH:mm:ss>` before it starts each suite and `<Suite> finished in <n>s` after it, each indented two spaces, so when a job is cancelled at its timeout the last `started` line with no `finished` line under it is the suite that did not return. The output of the suite itself is still printed whole when it ends.

**On `ubuntu-latest`, the three halves, side by side.** Each half is a job of its own with only the installs it needs, so a full run takes about as long as the slowest half, and a change runs only the halves it can reach:

| Job | Installs | Runs | Read from |
| --- | --- | --- | --- |
| `changes` | the checkout, with the whole history | `git diff --name-only --no-renames <base>...HEAD` against the pull request's base and `consts.json` as it stood there, then `Scripts/Get-CiScope.ps1` over the list, which sets `cli`, `agent`, `web` and `contract`; on a pull request, a second step, `Scripts/Test-TestCountsChange.ps1`: the counts file changes only with the version (below) | the outputs it sets, and the second step's exit code |
| `cli` | the runner's own `pwsh` | `tkTest -Half cli`, in a shell with exactly one toolkit in it ("One toolkit per shell", below) | the CLI runner's `Total:` line |
| `agent` | Python 3.12 with pip's cache, `python -m pip install -r agent/requirements-dev.txt` | `python -m pytest Tests/`; the Python lint (the agent and `Tests/`), `ruff check` and `ruff format --check` from the root with `ruff.toml`; `pip-audit` over `agent/requirements-dev.txt` in a throwaway environment | pytest's closing line; each lint's and the audit's exit code |
| `web` | Node from `.nvmrc` with npm's cache, `npm ci` in `web/`; Playwright's chromium with its system libraries (`npx playwright install --with-deps chromium`); Python 3.12 with `python -m pip install -r agent/requirements.txt`, because the Studio smoke starts its own agent | `npm test` in `web/`; the web lint, `npm run lint` (eslint, then `prettier --check`, over `web/src`); the documentation, `npm run lint:md` (markdownlint-cli2 over the root `README.md` and the other root documents, `docs/`, the `design/` and `spec/` READMEs, `changelog.d/` (every waiting entry and its README), `web/README.md` and `agent/README.md`, with `.markdownlint-cli2.jsonc`); `npm audit --omit=dev --audit-level=high`; the Studio's browser smoke, `npm run smoke:studio` in `web/`, on servers it starts and stops itself | jest's `Tests:` line; each lint's and the audit's exit code; the smoke's closing `smoke:` line |
| `contract` | the checkout; Python and the agent's requirements when the `agent` job did not run; Node and `npm ci` in `web/` when the `web` job did not run | on a pull request that leaves a half out: the contract set for each half whose job did not run (below) | the CLI runner's `Total:` line, pytest's closing line, the lint's exit code |
| `windows` | on `windows-latest`: the checkout, `npm ci`, Playwright's chromium and the agent's requirements | The browser smoke and the CLI in PowerShell 7 on Windows: on the schedule, the button and a pull request labelled `ci` (below) | the smoke's closing line and the CLI runner's `Total:` line |
| `ps51` | on `windows-latest`: the checkout, `npm ci` and the agent's requirements | Every CLI suite in Windows PowerShell 5.1: on the schedule, the button, and a pull request labelled `ci` that reaches the CLI (below) | the CLI runner's `Total:` line |
| `verify` | nothing | the one check that sums the run up: it needs every job above and `ps51` (below), runs whatever they did, and fails unless the filter answered and every job it said the change needs passed | each job's result |

The audits (`docs/CONTRIBUTING.md`, "Dependencies and the audit") fail a run the day an advisory at high or above in what ships, or any known vulnerability in the agent's requirements, is published, before Dependabot's weekly pull request. The workflow uses no action beyond `actions/checkout`, `actions/setup-node` and `actions/setup-python`: the filter is a `git diff` and a script in this tree.

**Which paths run which job.** A push to `main` and the button run all three halves. A pull request runs the job for every half a changed file can reach, the union over its files (`Get-P20CiScope` in `Scripts/TestAll-Rules.ps1`):

| A changed path | Runs |
| --- | --- |
| anything under `web/`, `web/README.md` included | `web`, and `contract` for the other two |
| `changelog.d/` and `CHANGELOG.md` | no half: `contract` alone |
| `docs/modules/*.md` (the module documents and their map, not a folder below them), `docs/SCENARIOS.md` and `docs/KNOWN-GAPS.md` | no half: `contract` alone |
| `consts.json`, `config.default.json`, `agent/` (its README included), `Scripts/`, `Prompt20Toolkit/`, `Config/`, `Tests/`, `.github/`, `samples/hub/`, `agentic/`, `templates/`, every other document under `docs/` (`docs/CLI.md`, `docs/CONFIGURATION.md`, `docs/TESTING.md`'s prose, `docs/ARCHITECTURE.md`, `docs/hub/` and the rest), and every other root document (`README.md`, `AGENTS.md`, `VERIFY.md`, any other root `*.md`) | all three |
| any path not named above | all three: a path the rule does not know runs more, never less |

**The counts file changes only with the version.** [`docs/TEST-COUNTS.md`](TEST-COUNTS.md) is written in a release pull request, which sets `consts.json`'s `version` beside it ("The counts", above). So the `changes` job refuses a pull request that touches the page -- edits or deletes it -- and leaves the version as the base had it, unless the base has no page and the pull request introduces it: `Scripts/Test-TestCountsChange.ps1` reads the changed list, both versions and whether the page existed at the base (`git cat-file -e`), and `Get-P20TestCountsChangeFindings` in `Scripts/TestAll-Rules.ps1` is the rule. The step fails naming the release step, the `changes` job fails with it, and so does `Verify`. Nothing else about a document's lines decides a job: `docs/TESTING.md`, `AGENTS.md` and `VERIFY.md` are shared like the rest of their class, and no pull request has a count to paste into them.

**A document reaches the contract job alone when no full suite asserts its text beyond what that job runs.** So a web change that carries its module document, its scenario-grid row, its known-gaps row and its `changelog.d/` entry runs `web` and `contract`, not all three. Every suite that reads those paths is in the contract set or the markdown lint: Menu's documentation parity (`docs/modules/README.md`, `docs/KNOWN-GAPS.md`) and its Python-spelling check (every document under `docs/`), DocCounts' gap links (every root and `docs/` document, `docs/KNOWN-GAPS.md` above all), Portability's link and sweep clauses (the same documents, and Clause 22's sentence in `docs/KNOWN-GAPS.md`), Changelog's check of every committed fragment, and `npm run lint:md`. No pytest file reads them (the mentions are comments, or `test_docs.py`'s in-memory repository), and no jest suite reads their text: `scenarios.test.tsx` cites `docs/SCENARIOS.md` without opening it, and `landing.test.tsx` only asks that `docs/modules/README.md` and `docs/KNOWN-GAPS.md` exist, which Portability's link clause asks too. A document a full suite does assert keeps reaching all three: `docs/CLI.md`'s command rows (Menu), `docs/CONFIGURATION.md` (Portability, and the config keys), `docs/TESTING.md` (DocCounts and TestAll), `docs/hub/growth.md` (`test_growth.py`), the root README's size and links. Before a path joins the narrowed set, list every suite in the three halves that reads it, globs included, and confirm each is in the contract set or in a half the path still reaches.

A pull request that lists no file runs everything, and a moved file counts at both ends. `Tests/fixtures/ci-scope/table.json` is the rule as a table, one row per path class, unknown paths and mixes included.

**The contract set.** A change that leaves a half out can still break a suite in that half, because suites in the other halves read `web/` directly. So the `contract` job runs, for each half whose job did not run:

| Half not run | The contract set |
| --- | --- |
| the CLI | `Tests/Test-Toolkit.ps1 -Consts -Portability -Menu -DocCounts -Changelog`, with `PSModulePath` set inside `pwsh`: the constants, Portability's sweeps over `web/src`, `web/tests` and the documents, Menu's documentation parity (which reads `web/README.md`, `agent/README.md` and every document under `docs/`), the counts and the gap links, and the shape of every `changelog.d/` fragment |
| the agent | `python -m pytest Tests/test_consts.py Tests/test_pr_comments.py Tests/test_third_party_notices.py`: the constants, the agreed string in `web/src/modules/ado/PRCommentsDetail.tsx`, and a notice for every artwork file under `web/public` |
| the web UI | `npm ci` and `npm run lint:md` in `web/`: the documentation lint, the `web` job's own step, so a document that reaches no half is still linted, a `changelog.d/` entry included |

The web side of the contracts, `src/shell/consts.test.ts` and `src/shell/scenarios.test.tsx`, runs in the `web` job's `npm test`. `-DocCounts` reads only the documents and the counts page, so it holds them without a run of its own.

**On `windows-latest`, what only Windows proves** (on the schedule, the button or the `ci` label, above), in two jobs that run side by side, each with a timeout.

**The browser smoke and the CLI in PowerShell 7 on Windows** (`windows`): the same checkout and `npm ci`,
`npx playwright install chromium`, and Python 3.12 with `python -m pip install -r agent/requirements.txt` (the
smoke starts its own agent; pytest is installed later, by the one step that runs a file under it). Then these steps, in sequence:

| Step | Runs | Read from |
| --- | --- | --- |
| The agent's child reads, on Windows | `python Tests/test_child_windows.py`, plain unittest: what the agent's `run_read` hands a real Windows console and `cmd.exe` | the unittest summary and its exit code |
| The agent's tests reach no real az or gh, on Windows | `python -m pip install -r agent/requirements-dev.txt`, then `python -m pytest Tests/test_tracker_cli_guard.py`: the guard where its stand-ins are `.cmd` files beside a real `gh.exe` -- a call from the test's own process refused, and one from a child through `cmd.exe` or PowerShell answered by the stand-in | pytest's closing line |
| The smoke, matrix | `npm run smoke:matrix` in `web/` (`--matrix`): each module flag alone, the board's lanes on an Azure DevOps Space and on a GitHub one, the flip with no restart, fresh and storage-refusing browser contexts | the closing `smoke:` line |
| The smoke, a11y | `npm run smoke:a11y` in `web/` (`--a11y`): axe on every page the registry mounts, modules off and on, in two themes | the closing `smoke: a11y --` line |
| Move `web/node_modules` out of the package | `web/node_modules` moved to the runner's temporary folder, so the CLI half runs with none under the package, as the Ubuntu `cli` job does (below, "How long the Windows jobs take") | -- |
| The CLI in PowerShell 7 on Windows | `tkTest -Half cli` typed in `powershell.exe -NoProfile`, `PSModulePath` set to the package inside that shell, the one manifest imported by path; `tkTest` starts the runner in `pwsh` | the CLI runner's `Total:` line |

**Every CLI suite in Windows PowerShell 5.1** (`ps51`): the same checkout, `npm ci` and Python install, then the
versions and the ANSI code page 5.1 reads a script without a BOM in, then two steps:

| Step | Runs | Read from |
| --- | --- | --- |
| Move `web/node_modules` out of the package | as in the first job | -- |
| The CLI in Windows PowerShell 5.1 | `Tests/Test-Toolkit.ps1` with no suite switch, so every suite in the registry (`Tests/Get-ToolkitSuiteRegistry.ps1`, the same list `tkTestToolkit` runs), started by `powershell.exe -NoProfile` with `PSModulePath` set inside that shell, so the runner and every suite run in Windows PowerShell 5.1 | the CLI runner's `Total:` line |

**How long the Windows jobs take.** Both jobs have a limit of 150 minutes. Before `web/node_modules` was moved out
of the package for the CLI half, a normal run of the first job took between 85 and 120 minutes: the two smokes
about a quarter of an hour, and the CLI half's suites between 70 and 100 minutes, against 30 to 50 on Ubuntu. The
`ps51` job took between 70 and 120 minutes. The same commit can land at either end of those ranges: a slow
runner makes every suite slower by about the same factor, so compare one suite's share of the half, not its
minutes, across runs. The suites that took longest were `Config` (10 to 14 minutes), then `OrgChart`,
`ExitCodes`, `Portability` and `NewPrompt` (5 to 7 each), then `Plan`, `ModuleCommands` and `TestAll`.

When the half grows, look first at what a child shell costs, not at how many cases there are:

- **A command lookup that misses walks the package.** A child shell sets `PSModulePath` to the package root
  ("One toolkit per shell", below), and when PowerShell looks for a command it does not find, it searches every
  folder under each module path for a module that might export it, `web/node_modules` included. The module's
  own import misses about a dozen times, as each script it dot-sources asks whether a helper is defined yet, so
  with `node_modules` under the package an import took about eight times as long, and a suite that starts its
  children with `PSModulePath` set to the package paid that on every child: `Config` ran three times as fast
  on a Mac with it moved out, on the same children. That is why both jobs move it out before the CLI step, and why a
  new step that installs anything under the package belongs after the CLI step or outside the package. The
  Ubuntu `cli` job installs nothing under it. A suite that builds a scratch package and points `PSModulePath`
  there, as `OrgChart` does, pays no such walk.
- **Children per case.** A suite's own log line, `<Suite> finished in <n>s`, divided by the children it starts
  gives the cost of one; a suite that starts a child for a case that only reads a file or calls a function can
  run that case in its own process instead. `OrgChart` starts a child, and imports the module, for nearly every
  case, which is why it grew with each verb the org work added.
- **A walk of the package in the suite itself.** `Get-ChildItem $pkgRoot -Recurse` filtered afterwards still
  reads every file under `web/node_modules` when it is there.

The per-suite times are in each run's log for the CLI step, one `finished in` line per suite.

**Which smoke modes CI runs.** Three of them, in two places:

| Mode | In CI |
| --- | --- |
| `--matrix` (`npm run smoke:matrix`) | yes, in the `windows` job |
| `--a11y` (`npm run smoke:a11y`) | yes, in the `windows` job |
| `--studio` (`npm run smoke:studio`) | yes, in the `web` job on Ubuntu, so it runs for every change that reaches the web half, a web-only change included, which the `windows` job skips |
| the default and `--modules=on`, with or without `--viewport` | no: they drive servers someone started |
| `--first-run`, `--org`, `smoke:landing` | no |

A check that only a mode outside CI makes can stop holding with every job green, so one that matters is
shared with a mode CI runs. The board's lane check is the example: `boardLanesCheck` in
`web/tests/smokeStack.mjs` is called by the default and `--modules=on` modes and by `--matrix`.

Both smoke modes start and stop their own agent and Vite on a scratch copy of the package (`web/tests/smokeStack.mjs`),
on free ports, so neither job brings up a long-lived server. In the first job, the import and the verb are 5.1's;
`tkTest` then starts the runner in `pwsh`, as it does on every host, so the suites there run under PowerShell 7 on
Windows: Windows paths, consoles and processes. `tkTestToolkit` is the other way round: it starts the runner in
the host it is typed in, so typed in `powershell` (5.1) it runs the runner and every suite in 5.1, which is the
second job's shape, and typed in `pwsh` it runs them in PowerShell 7. The runner starts each suite in the host it is running in, and a
suite that starts its children through `Invoke-P20TestHost` starts the verbs it types the same way
(`Tests/Get-TestHost.ps1`, a `-Command` child as `-EncodedCommand`), so the second job, the runner started by
`powershell.exe`, runs every suite's own code on 5.1, and those suites' verbs too, rather than on PowerShell 7 --
which reads a UTF-8 file with no BOM correctly whatever the code asked for. A suite that still starts a child in
`pwsh` by name (below) does so there too. `Test-CloseWorkItem` starts a child in `powershell.exe` as well as
`pwsh` wherever both exist, which sends the Azure DevOps headers and a body to a listener on `127.0.0.1` and reads
the bytes and the content type that arrive. Nothing beyond the machine is contacted. `PSModulePath` is set inside
the 5.1 shell because a `powershell.exe` started from `pwsh` can inherit PowerShell 7's module folders, and 5.1
then loads PowerShell 7's copies of a module. The two jobs' times are on the run.

**18 of 54 CLI suites start every child in the host they run in.** Those suites start their children through
`Invoke-P20TestHost` (`Tests/Get-TestHost.ps1`), so under Windows PowerShell 5.1 the verbs they type run on 5.1
too. The rest still type `& pwsh`, so under 5.1 their own code runs there but their verbs run on PowerShell 7,
and a child's first stderr line can stop the suite under `Stop`. Clause 22 of `Tests/Test-Portability.ps1`
lists them, the list only shrinks, and the count above is held to it. The move goes in batches (#271). The same
clause holds the `tkTestToolkit` wrapper to the rule: it names no host for the runner and asks `Get-P20TestHost`
which one it is in, and typed with a decoy `pwsh` first on the `PATH` it still reaches the real runner (#435).

**Every suite calls git through `Invoke-P20TestGit`** (`Tests/Get-TestHost.ps1`). A suite builds its fixture
repositories with git, and on Windows git warns on stderr about line endings; under Windows PowerShell 5.1 a raw
`git ... 2>&1` with `Stop` in force throws on that warning, and the suite stops part-way. The helper runs git with
`Continue` for the one call and returns what it said as text. Clause 23 of `Tests/Test-Portability.ps1` reads every
PowerShell file under `Tests/`, the runner included, and fails on a raw git call with its stderr redirected, with or
without the call operator. Its allow-list is empty.

**Each argument reaches git as one value, and five bare shapes are quoted.** The helper has no `param` block, so
PowerShell reads its arguments as a function's before it runs: the first bare `--` ends the parameters and is
dropped, `-c:x` arrives as `-c:` and `x`, `-a.b` as `-a` and `.b`, a comma makes two arguments, and `stash@{0}`
arrives as `stash@` and `0`. Written in quotes, each arrives as written: `Invoke-P20TestGit -C $repo checkout -q '--'
$path`. Clause 23 reads every call of the helper under `Tests/` as syntax and fails on one of these written bare,
naming the line. It also holds a table of what git is handed, one row per shape, read back with `git rev-parse
--sq-quote`. Windows PowerShell 5.1 joins a native command's arguments into one line itself, which loses an empty
argument and a double quote, so the helper escapes for that host; the table runs as the host passes arguments, and on
PowerShell 7.3 and later a second time with `$PSNativeCommandArgumentPassing = 'Legacy'`, which is 5.1's rule.

**The escaping is the shipped rule, and the table holds the shipped reader to it too.** The helper defines none of
its own: it calls `ConvertTo-P20NativeArgument` behind `Test-P20LegacyNativeArguments`
(`Scripts/ConvertTo-NativeArgument.ps1`), and so does `Invoke-P20TrackerRead`, the one way a script calls `gh`, `az`
or `git`. Clause 23 runs every row of the table a second time through `Invoke-P20TrackerRead`, in both passings, and
one row is the shape a Space's checkout path takes on Windows, `-C 'C:\My Repos\product\'` with the arguments after
it. Under 5.1 the host wraps that value in quotes without doubling its last backslash, so git read the closing quote
into the path. A second table states the rule itself, one row per value, for the Desktop edition and for PowerShell
7: only 5.1 doubles the backslashes at the end of a value it will wrap, and that half is read on every host. The
clause also fails if the rule is defined in a second file, if either caller stops calling it, or if the reader
converts an argument before the `.cmd` rule has read it as written. `tkTestToolkit -Design` then asks
`Test-P20CheckoutCandidate` for a real clone in a folder with a space, with the platform's separator at the end of
the path -- on the `ps51` job, a trailing backslash -- and `Tests/test_hub_sync.py` runs `Get-HubSyncState.ps1` on a
hub written the same way. The trim of a trailing separator is held by the `trailing` rows of
`Tests/fixtures/space-checkout/table.json`, from both suites.

Each step tees its runner's output to a transcript and hands it, with the runner's exit code, to
`Scripts/Test-CiHalf.ps1`. That reads the half with the parser and the verdict `tkTest` uses
(`Get-P20CiHalfVerdict` in `Scripts/TestAll-Rules.ps1`) and one rule tighter, because a check nobody
watches cannot notice a short run: **no summary line, a failure, a non-zero exit, a web run in which Jest force-exited a worker, or nothing passed**
(`Total: 0/0`, `no tests ran`, every test skipped) **fails the step**, whatever the exit code said. A test or a
CLI suite that skips itself (`Results: 0/0 passed`) is counted and shown as a warning on the run, not
failed -- the runners' own rule, above. The smoke is read the same way, with `-Half smoke`: a check mode counts
its `PASS` and `FAIL` lines, the a11y mode counts the pages it audited and fails on a serious or critical finding,
and a run that never launched a browser has no closing line and fails. Each verdict is also a line in the run's summary.
`tkTestToolkit -TestAll` holds the rule with one row per shape, runs the gate as the workflow calls it,
and fails if the workflow stops reading any half or either smoke mode through it, if a half leaves its own job
or picks up another half's install, if a lint or an audit leaves its half's job, if the filter stops being one
step over the base or a job stops waiting on it, if the contract set or the `Verify` check changes shape, if an
action past the three named arrives, if the first Windows job stops
importing under 5.1 or its CLI step stops saying it runs the suites in PowerShell 7, if the `ps51` job stops running the runner in 5.1 with no suite switch or stops printing its code page, if a step runs a hand-picked list of suites, if either Windows job stops running on the schedule, the button and the `ci` label (or starts running on a push to `main`), if `ps51` stops asking for the CLI scope on a pull request or `Verify` stops reading it as needed by that same expression -- evaluated over one row per case, a `ci`-labelled web-only pull request that starts no `ps51` among them -- or if a job loses its timeout.
It also runs the path rule over its table, `Get-CiScope.ps1` as the `changes` job calls it, and the counts
file's rule both ways: the page changed with the version passes, the page changed alone fails, and
`Test-TestCountsChange.ps1`, run as the `changes` job runs it, exits 2 naming the release step.

The steps of each job run whatever the one before them did, so one red step cannot hide the others' answers;
a step whose install failed does not run. The agent and the web UI run their runners directly rather than
through `tkTest`: a CLI that does not import on a host cannot take their results with
it. pytest sets its own environment (`Tests/conftest.py`); `npm test` sets none, and the job holds no
`TEAMS_WEBHOOK_*` for it to strip.

**No secret.** Each job asks for `contents: read` and uses the default `GITHUB_TOKEN`; there is no webhook,
no model key, no `gh` sign-in and no `az` login. A suite that needs one of them to be green is a defect of
the suite, filed as its own issue, not worked around in the workflow. A newer push to the same pull request
cancels the run in progress; a push to `main` and a scheduled run never cancel one, and a scheduled run has a
concurrency group of its own so a push cannot take its place in the queue.

**What the README badge reports, and why `main`'s runs are never cancelled.** The `verify` badge is drawn from
`badge.svg?branch=main&event=push`, so it shows the latest finished run of a push to `main` and nothing else: not a
pull request, not the schedule, not the button. A concurrency group holds one running run and one pending run, and a
newer pending run replaces the older one, so under one group per branch three merges close together would leave the
middle run cancelled, with no jobs and no result, and the badge would read failing while every commit passed. A push
to `main` therefore has the group of its own commit (`github.sha`): no run on `main` queues behind another or takes its
place, and each merge gets a finished result. A pull request keeps one group per pull request and still cancels its
run in progress, since only its newest head matters, and a scheduled run keeps its own group.

**The landing page's deploy.** `.github/workflows/pages.yml` is a second workflow, run on every push to
`main` and from the Actions tab's button. One job builds the page (`npm ci`, then `npm run build:landing` in `web/`)
with `contents: read`, and uploads `web/dist/landing`; a second deploys it with the GitHub Pages action,
holding `pages: write` and `id-token: write` and nothing else. It runs no suite: the page's words are held
by `src/landing/landing.test.tsx` in `npm test`, which `verify.yml` already runs. `tkTestToolkit -TestAll`
fails if `pages.yml` gains a trigger, a secret, a permission past those three, or an action not pinned to a
major version.

**What CI does not prove, and stays a walk:** the
5.1 rows of [`VERIFY.md`](../VERIFY.md), Gate 12; the smoke's default, `--modules=on` and `--viewport`
modes, which run against servers someone started (Gate 8 and 9b), and its `--first-run` mode; its `--studio` mode on Windows; the agent's and the web UI's suites on Windows;
a live tracker (Gates 6 and 8c). Nor does it compare counts with a run: [`docs/TEST-COUNTS.md`](TEST-COUNTS.md) holds those
of the host that ran the last release's full run, and a Linux or Windows run reads differently on purpose.

Known gap: [Most CLI suites run their verbs on PowerShell 7 under 5.1](KNOWN-GAPS.md#most-cli-suites-run-their-verbs-on-powershell-7-under-51).

## The scenario grid

What each configuration shows -- Space status, tier, tracker, every module on or off -- is written
as one grid in [`docs/SCENARIOS.md`](SCENARIOS.md), and its executable form is
`web/src/shell/scenarios.test.tsx`: the real module registry, one row per configuration, and for
each what you see. A cell and its row change in the same commit.

## The module suites

What each opt-in module's suites guard, across the three runners, and the newer core verbs' CLI
suites beside them. A CLI suite's count lives in one place, [`docs/TEST-COUNTS.md`](TEST-COUNTS.md), which the `tkTestToolkit` row above points at; the
pytest rows carry the count of the file they name, and a jest row names its file and states none. Organize's CLI suite is
`tkTestToolkit -Reminders`, also above; Team Agile's are `tkTestToolkit -Rituals`, `tkTestToolkit -Triage`, `tkTestToolkit -StartWork` and `tkTestToolkit -OrgChart`, below.

| Suite | Count | Guards |
| --- | --- | --- |
| `tkTestToolkit -ModuleCommands` | in the `tkTestToolkit` row | D-CM end to end: off means absent, the prefix is data, help comes from the module's own file, a colliding name refuses the module whole, a malformed or `[ordered]` data file is skipped **by path**, `Order` decides registration order, a data file cannot run code, and a module enabled only in `config.local.json` stays out of the autoload manifest |
| `tkTestToolkit -TestAll` | in the `tkTestToolkit` row | `tkTest` with all three halves STUBBED -- it never runs a real suite, which would recurse: a scratch package with a fake CLI runner and a `docs/TEST-COUNTS.md` of known counts, a fake `python` and `npm` on a scratch PATH. The pytest, jest and CLI-runner parsers, the expected counts read from the REAL `docs/TEST-COUNTS.md` (so a page that moves those lines fails here), the summary merge, the order, `-Half`, `-Fast` reaching the runner, every stated skip (no Python, no `httpx`, no `npm`, no `node_modules`, and no `pwsh` with Windows PowerShell as the host), exit 0 and 2, the `npm test` child with no webhook and the run marker set, and the CLI entries left exactly as the runner wrote them; and the two workflows' switches -- `verify.yml`'s and `pages.yml`'s; and `verify.yml`'s path rule over `Tests/fixtures/ci-scope/table.json`, its contract job and its `Verify` check, and the counts file's rule, `Test-TestCountsChange.ps1` included ("In CI") |
| `tkTestToolkit -Changelog` | in the `tkTestToolkit` row | `Scripts/Fold-Changelog.ps1`, the release step that folds `changelog.d/` into `CHANGELOG.md`'s `## [Unreleased]` (AGENTS.md, "A release is a tag on main"), over scratch copies of `Tests/fixtures/changelog/`, never the package's own changelog: one fragment of each kind folded under its heading in Keep a Changelog order, a missing heading added in its place and the entries written by hand kept first, compared byte for byte with `expected.md` (and `expected-empty.md` for the empty section a release leaves); UTF-8 with no BOM and LF from a CRLF, BOM input; the folded files deleted and `README.md` never an entry; an empty folder, no folder and a second fold writing nothing; an unknown kind, a name that is not `<id>.<kind>.md`, an empty file, a heading, a first line that is not an entry and a blank line inside each refusing the whole fold, exit 2 naming the file, nothing written or deleted, the same exit from a child `pwsh`; `-WhatIf` and `-Check` writing nothing; `release.yml`'s own awk reader, lifted out of the workflow, finding the folded section after the release rename, and its unfolded-entry guard run in a scratch folder (each skipped by name with no `awk` or `bash`); and `-Check` over the committed tree, so a misnamed fragment fails its own pull request |
| `tkTestToolkit -Review` | in the `tkTestToolkit` row | `Generate-Review.ps1` against a throwaway git hub: the bare-date regression (`git log --after=2026-05-11` means "after that date at the current wall-clock time", so the same scan returned different files morning and evening -- the script pins `T00:00:00`/`T23:59:59` and this asserts it still does), what the scan includes and excludes, the scaffold's sections, multi-org slug sets, and the publish preview |
| `tkTestToolkit -WorkReview` | in the `tkTestToolkit` row | `WorkReview`, typed in a fresh shell against a scratch package and a scratch git hub with `storeSync: git`: off means no verb and nothing for the bridge; `-Help` names both moves; `-WhatIf` on either names the folder and writes and commits nothing; `-Archive` moves the folder under `reviews/archive/`, stamps `**Closed:**` into `review.md` (LF, no BOM, frontmatter kept, once) with `summary.md` moved untouched, and commits only that review's paths while a person's other staged file stays staged; `-Delete` (the slug-set read as a set) removes the folder and commits the removal, an archived one by `archive/<slug-set>/<range>`, a never-committed one with nothing to commit; and seven refusals, each exit 2 in one block, writing nothing |
| `tkTestToolkit -SendTeams` | in the `tkTestToolkit` row | Gate 2 **reported rather than raised**, the `TEAMS_WEBHOOK_<KEY>` fallback, the catch-all variable, and the wrapper. Every case runs in a sandbox with its own config and an agent port nothing listens on |
| `tkTestToolkit -NewMeeting` | in the `tkTestToolkit` row | The eight headings by name, the prior session found across folders and out of order, an existing session reported rather than overwritten -- with its hand-written content asserted still there -- and a date already closed into `archive/` **refused**, with nothing scaffolded beside the record |
| `tkTestToolkit -EditItem` | in the `tkTestToolkit` row | The pin, typed in a fresh shell against a scratch package and hub with `gh` and `az` stubbed as functions that write down every call and change nothing: `-Pin` and `-Unpin` call `gh issue pin` / `gh issue unpin` with the Space's repo and no `gh issue edit`, a pin beside an edit runs both, `-WhatIf` prints the transition and calls neither, GitHub refusing a fourth pin is said as "GitHub pins three issues per repository; unpin one first" (exit 2, said once), `-Pin -Unpin` is refused, and on an Azure DevOps Space both switches are a stated refusal before `az` is asked anything. And `NewItem -FromCard`, typed the same way: one `gh issue create` on the Space's repo titled by the card's name, its body the card's Summary (template comments dropped) ending `Toolkit card: <id>`, a Bug card labelled `bug`, the URL written into the card's `**ADO Link:**` line with every other byte of a CRLF card unchanged and no BOM; `-WhatIf` and `-ReadOnly` print the whole issue and create and write nothing; a card already linked, an id that is not a card, `-Title` beside it, an Azure DevOps Space and a Space with no tracker each exit 2 in one sentence with no issue asked for. And `NewItem -Parent` on a GitHub Space: the parent read first (`gh issue view <n> --json number,title,url`), then one `gh issue create`, then the new issue's id (`gh api repos/<repo>/issues/<new>`) and the sub-issue call `gh api --method POST repos/<repo>/issues/<n>/sub_issues -F sub_issue_id=<id>`, after the create and with no `&` in any argument, the parent's body untouched; where GitHub refuses the route, the parent's body read and written back with `- [ ] #<new>` appended, and the output naming the refusal; `-WhatIf` reads the parent, prints both calls and makes neither write; a parent that does not exist exits 2 with nothing created; `-Priority` still refused by name |
| `tkTestToolkit -Land` | in the `tkTestToolkit` row | `Land`, typed in a fresh shell against a scratch package and hub with `gh`, `az` and `Invoke-RestMethod` stubbed as functions that write down every call and keep the tracker's state in files, so an issue one run closes reads closed to the next. A merged GitHub pull request (`gh pr view <n> --repo <owner/repo> --json state,mergeCommit,mergedAt,baseRefName`, no `&` in any argument): one `- c84c6e3 #175 squash-merged to main 2026-10-30` bullet under `Commits:` after the branch's own commit, the issue closed once through `CloseItem`'s `gh issue close` with a comment naming the commit and the pull request and ending with `-Comment`, the card in `archive/` under its own name with its `**Closed:**` stamp, a CRLF card still CRLF and no BOM, the merged check before the close and the three steps in order. A re-run: the card found in `archive/` and not written, no `-r1`, no close and no second comment, every step `Skipped` and `Nothing changed.` `46` is not `Task146`. Open and closed-unmerged each exit 2 naming the state, said once, the card unchanged and no issue touched; a card with no `PR URL:` and no `-Pr` exit 2 naming `-Pr`. `-WhatIf` prints the bullet, the close with its comment and the archive and writes and closes nothing. A `-Title` card with `-Pr` skips the issue step and says so; a card archived by hand is landed where it is, its issue closed, no round; a Space with no tracker reads the pull request from the card's own URL and skips the issue. Azure DevOps: `az repos pr show --id <n> --org <org>`, the work item closed through `CloseItem`'s PATCH with a comment naming the commit, the bullet recorded and the card archived; a re-run with no PATCH and no comment; an abandoned pull request exit 2 with nothing written |
| `tkTestToolkit -Burn` | in the `tkTestToolkit` row | `Burn`, `Burn -Reading` and `Burn -Log`, typed in a fresh shell against a scratch package and a scratch copy of `samples/hub`, with `CLAUDE_CONFIG_DIR` pointing the reader at scratch projects folders built from `Tests/fixtures/usage/` -- every line's time built from the logged day's LOCAL midnight when the suite runs, so it reads the same in any timezone. Registration (the command table, `-Help`, the manifest, the **Claude Code usage** inventory row `not configured` and `on`, and the row over the shared table `projects-root.json` that `Tests/test_usage_burn.py` holds the agent's `claudeUsage` to); `-Date` without `-Log`, `-Log -AsJson`, a `-Date` that is not a day and a day not yet come refused exit 2 with nothing written; the current burn's windows and week boundary over `week.json` -- under Friday 05:00 (the default), Monday 09:00 and Sunday 00:00: the values `burn.weekStarts` takes and refuses, a record dated the week's first day the week before's, this machine's lines split at the week's start and its own record never read -- and `Burn` and `Burn -AsJson` typed at a fixed `-At` over a session line and another machine's records, `-At`'s refusals, `burn.weekStarts` set through `Config` (a bad value refused) and read by `Burn`, and one `Burn` cannot read refused naming the key; the weekly burndown's rule over the table `burndown.json` (read by this suite alone) -- no reading, one bucket, behind, ahead, on pace, the half-up rounding, the latest reading winning across machines, stale, the renewal's exact moment, a reading before the reset and one after now -- `burn.cacheHours`' range and what `-Reading` accepts, then `Burn -Reading` typed: the week's record started and appended (UTF-8, no BOM, LF), another machine's readings merged and last week's not counted, its refusals writing nothing, `Burn` and `-AsJson` carrying the burndown, a new week empty, and `burn.cacheHours` set through `Config` (0 refused) and read by `Burn`; no projects folder writing nothing and saying so, exit 0; the table over `cases.json` -- an empty day, two models, a session across midnight, one response's lines counted once with their largest numbers, a subagent's transcript to its parent, an unpriced model, a dated snapshot, a malformed line, no cache breakdown, a file untouched since before the day, the project names; `day.json` writing `record.json` byte for byte (UTF-8, no BOM, LF); a second run replacing it with the same bytes, one file; no record carrying a path, the home folder or a user name; every file under the projects folders keeping its bytes and last write time. [`docs/hub/usage.md`](hub/usage.md) |
| `tkTestToolkit -PublishPR` | in the `tkTestToolkit` row | `PublishPR`, typed in a fresh shell against a scratch package and hub with `az`, `gh` and `Invoke-RestMethod` stubbed as functions that write down every call and change nothing: `-WhatIf` prints the exact `PATCH` and its body, asks `az` for no token, makes no REST call and leaves the card's bytes alone; the success path is one token for the Azure DevOps resource, one GET, one `PATCH` with `{"isDraft":false}` at the address the card's `PR URL:` line names, and one `PR published: <url>` line directly under it in the card's own line endings (a CRLF card stays CRLF) with no BOM; run again, the card is not written twice. A pull request already ready, a card with no `PR URL:` line, an id that is not a card and a GitHub pull request (the hint is `gh pr ready <url>`) each exit 2 in one block with nothing sent and nothing written |
| `tkTestToolkit -Connect` | in the `tkTestToolkit` row | The connect wizard's verb, typed in a fresh shell against a scratch package and hub (W2, D-W12 to D-W17): the report with no step, the address written through `Config` and implying active, the grain said per tracker, `-Projects` on Azure DevOps and refused on GitHub, `-Repo` on GitHub and refused on Azure DevOps, `-Sprint`, discovery refused without an address or a sign-in (the CLIs are stubbed, so the step is SAID and never run), `-WhatIf` writes nothing, and the Example graduating into your own Space with its folder moved and made active |
| `tkTestToolkit -MeetingAgenda` | in the `tkTestToolkit` row | The stage lifecycle, read back out of the **file** rather than out of the command's output, and `-Close` end to end: the move, the `**Closed:**` stamp, `archive/` created when it is absent, a second run that reports rather than errors, and `-DryRun` writing nothing -- plus the **duplicate** case, where a session sits in `current/` and a closed one in `archive/` for the same date and `-Close` refuses rather than reporting success. Plus two absence tests: the help names none of the three retired hub prompts, and the retro still does not suggest the org-scoped `Archive` verb -- it names `-Close` |
| `tkTestToolkit -Plan` | in the `tkTestToolkit` row | `Plan`, typed in a fresh shell over a scratch hub: `-Milestone` writes `**Milestone:**` and `-Sprint` writes `**Sprint:**`, each its own line, whole, a card holding both and each write leaving the other reading as it was; an OLD card (one `**Sprint:**` line naming its release, no `**Milestone:**` line) keeping that release through `-Sprint` and `-Remove -Only Sprint`, and reading as a sprint only after `-Remove -Only Milestone`; `-Remove` deleting both lines as it always deleted the one; a repeat writing nothing; every refusal exit 2 and the card untouched; a backlog card planned where it sits, an archived card not found. A release's order ([releases](hub/milestones.md)): the one reader `Get-P20MilestoneOrder` and the slug over the shared table `Tests/fixtures/parsers/milestone-order.json` (asserted from `Tests/test_parsers.py` too) -- ranked, unranked by created, a stale id, a card moved to another release, no file, an empty file, free text outside `## Order`, CRLF, an id listed twice, a title matched exactly; and, typed as a verb, the one writer: `-Milestone` creating `milestones/<slug>.md` (UTF-8, no BOM, LF) and appending, a repeat adding nothing, a move between releases moving the line between the two files, `-Rank top`, `up`, `down` and `<n>` moving one line and touching no card, a position counted among the ranked cards past a stale line, the bottom clamped and nothing written, free text and the stale line kept, a CRLF file staying CRLF, `-Remove` and `-Remove -Only Milestone` taking the id out, and the refusals (a title with no letter or digit, and one whose slug names another release's file, each leaving the card and the order as they were; no release, naming `Plan <id> -Milestone`; a bad place; `-Rank` with `-Remove`; an Azure DevOps Space, naming `MyWork`, where no order file is written). The card readers' table is `Tests/fixtures/parsers/card-milestone.json` -- the release, whether it is an issue's GitHub milestone, the sprint, the tags -- asserted from `-Rituals` and `Tests/test_parsers.py` |
| `tkTestToolkit -Tag` | in the `tkTestToolkit` row | `Tag`, typed in a fresh shell over a scratch hub: tags added in place after the ones already there, joined by a comma, one already there in any case not added twice, several arguments or one with commas; `-Remove` in any case, the last one off leaving `Tags: (None)`, byte for byte the card it was born as; a call that changes nothing writes nothing and says so; a card with no line getting one under `Priority:`, else under `## Work Item Info`, a CRLF card staying CRLF; a backlog card tagged where it sits, an archived card not found; every refusal exit 2 |
| `tkTestToolkit -Backlog` | in the `tkTestToolkit` row | The Backlog ([releases](hub/milestones.md#the-backlog-the-order-as-a-table)): the one reader `Get-P20BacklogRows` over the shared table `Tests/fixtures/parsers/backlog-order.json` (asserted from `Tests/test_backlog.py` too) -- releases with an order file first by its `**Created:**`, a tie by title, a file with none after the dated ones, then the rest by title; a file at another name or naming another title is no file; inside a release its order, a stale id and a card moved away skipped; the cards with no release last, oldest first, ties by id; rank as `Plan -Rank` counts it, a release's cards in play rows in their place marked in play, one the order does not list unranked, and a release with only cards in play no group; age (0 for a future day, none for an impossible one); type and title from the heading, an emoji dropped, an old card's Sprint line its release; every filter and their AND; CRLF -- and a case for every rule. Then `Backlog`, typed in a fresh shell over a scratch hub: an empty `backlog/` said in words, the order on disk with the card in play in its place and the ranks 1, 2, 3, the waiting and in-play counts said apart, the column headed `Release`, the rank after `Plan -Rank top`, `-Milestone`, `-Tag` and `-Type` ignoring case, a filter matching nothing said in words, a non-ASCII title read as UTF-8, `-Help`, nothing written; and on an Azure DevOps Space a refusal, exit 2, naming `MyWork`, said once |
| `tkTestToolkit -Cover` | in the `tkTestToolkit` row | A card's pictures: `Resolve-P20CardImage` over the shared table `Tests/fixtures/parsers/covers.json` (a normal cover, a missing file, two climbs out of `assets/`, a CRLF card, no line, an archived card, a non-image, the wrong depth); the card key; and `Cover` typed in a fresh shell -- the copy into `assets/<card key>/` and one line above Created, every refusal (no card, not a file, a type, 6 MB naming the limit) exit 2 writing nothing, `-WhatIf`, re-attaching replacing only the card's own picture, `-Remove`, a second round taking `cover-r2` while the archived round keeps its own, a hand-put mock never touched, `NewPrompt -Cover` / `-Before` (and a refused picture writing no card), and `storeSync: git` making the picture and the card one commit |
| `pytest Tests/test_assets.py` | 20 (+ subtests) | The agent's side of the same table (`card_image`), the model's `cover` / `before` as URLs of `GET /api/assets/...` on the list and the detail route, the route's content type, images only, 404 for a missing picture or an unknown Space, no spelling of `..` getting out, nothing written, and no flag |
| `pytest Tests/test_third_party_notices.py` | in the pytest row | `THIRD-PARTY-NOTICES.md` is true to the repository: the web dependency list regenerated from `web/package-lock.json` and compared, every `agent/requirements.txt` name listed in the agent section at or above its floor (a table of requirement lines -- below the floor, at it, above it, missing, with extras), the generator's walk over a made-up set of installed packages, and every tracked font, picture, sound and `web/public/` file covered by a row under "Fonts, artwork and audio" (and every row covering something), each failure mode proved on a made-up tree; stdlib only, so it never skips. `python Scripts/third_party_notices.py --check` is the same check by hand |
| `npm test -- ReviewArchive.rows` | -- | A review's row (growth): Archive and Delete in the vocabulary's words; the Spaces as named chips and no raw `orgs:` line; Archive running `WorkReview <review> -Archive` at once and a refusal shown on the panel, over the list; Delete behind the house confirm naming the range and the Spaces, Cancel running nothing, Submit running `-Delete`; a legacy review with no menu; the default list never asking for archived reviews, and the Archived chip reading them with Delete but no Archive |
| `npm test -- ImageDropZone` | -- | The one picture in (C2): the rules (a type the verb takes under the limit is no problem; the rest say the verb's sentence; the one image among what was dropped or pasted; a pasted snap named from its type), and the zone -- a visible, named group with the three ways in, its Choose a file button the one interactive element in it (a button inside a button was axe's nested-interactive), the file picker's accept list, a drop and a paste handing over the image, a refusal in the verb's words with nothing handed over, holding a file by name in the same box with Remove giving it back, disabled taking nothing |
| `npm test -- AttachCover` | -- | The card page's attach: the zone in the cover's box uploading first then running `Cover <file> <path>` and saying the verb's line; a before with `-Before` and Cancel when asked from the header; the upload's refusal said in the route's words with Cover never run; the verb's refusal in its words; no actions for a card without a cover; Replace cover, Add before and Remove cover for one with; Remove asking first then `Cover <file> -Remove` |
| `npm test -- ActionDialog.parent` | -- | The new-item door names a parent: on a GitHub Space a **Parent issue** field, filled from Split's `initialParent`; the create sends it as `parent` (so `-Parent <n>`), the verb's `Linked: ... sub-issue` line is shown as it said it, and the parent stays for the next piece while the title clears; on Azure DevOps the field keeps the name **Parent ID** |
| `npm test -- ActionDialog.picture` | -- | The + dialog's picture: a visible zone on the New ToolKit Card door; without a picture no `-Cover`; with one the upload first, then `NewPrompt ... -Cover <path>`; marked as what is wrong, `-Before`; the upload's refusal said and no card made. `cliBridge.test.ts` holds `buildCoverParams` and the new-card builder's `-Cover` / `-Before` |
| `npm test -- CardCover` | -- | The board's face draws the cover as its top and a card with none starts with its title row (no gap), no `<img>` inside a draggable face, the list thumbnail is nothing without a cover, and the card page's cover, Before and After, and "The image is missing" |
| `pytest Tests/test_growth.py` | 39 (+ subtests) | The growth routes against the fixture hub and the 404 gate; a growth item has one writer, `NewGrowth`, which the browser runs through the bridge, so there is no second writer to compare. And the heading reader: an empty provider is `None` rather than the writer's `---`, and a file made by hand from `templates/Training.template.md` reads the template's `<!-- -->` hints as nothing, so it lists like a generated one |
| `pytest Tests/test_reviews_multi_org.py` | 29 | A review folder's membership is split-on-`+` **set** membership, not a substring search. A substring implementation passes every happy-path example and quietly puts one engagement's review in another's list |
| `pytest Tests/test_manager.py` | 57 | The 1:1 routes against a copy of the fixture hub -- list, read, create (the real `NewMeeting` through the bridge, so the file is the template's byte for byte; the test owns its environment: the child `pwsh` reads this checkout's config, which a clean export or worktree has no `config.local.json` in, so the setup gives it `features.communication` through `P20_FEATURES`, the per-process stand-in both halves read, and the series case asserts the create answered 200 before it saves -- and skips, naming why, where no PowerShell is present), save -- plus all three gates (a bad date, a session in `current/`, and one already closed into `archive/`), and that a save never deletes an agenda, never moves the stage and never loses a `Sent` line |
| `pytest Tests/test_comms_format.py` | 26 | The engine, carried with **every assertion unchanged**: tone formatting, the Adaptive Card envelope, recipient resolution, the master switch, validation, dry run and fail-soft failure. This file is the evidence the engine did not change behaviour while it moved packages. Added beside them: a `chat` recipient resolves and dry-runs like a channel, and an unknown type is still refused |
| `npm test -- settingsWorkflows` | -- | Settings by workflow: the one list's shape and rules; every module the registry declares has a question and no entry names a module the web does not know; an entry's state from its surfaces' (`on` if any, `not configured` if all, else `off`); the anchor with the active Space filled in; tips only from `not configured` and only entries that carry one (D-W3) |
| `npm test -- PRCommentsDetail.reply` | -- | The page's h1 is the card's title; the reply box: an open thread with no reply gets it and a triaged one keeps Resolve; Suggest a reply fills the draft from the model's answer and maps the recommendation to ReplyPR's status; Post reply runs `ReplyPR` through the bridge with the draft and the status and re-reads the card; the agent's 412 is shown as its own sentence; with no key the button is absent and the box names the variable |
| `npm test -- kinds` | -- | The panel kinds: `panelStructure.test.ts` reads every source file and refuses Fluent `Card` outside `PanelFrame`, `PanelFrame` in a feature module, the pager outside `ListPanel`, and a height, a page size, a tooltip, a link, a subhead, an item or a body of its own in a file that fills a kind, with the panels not yet moved on named lists held exact; `ListPanel.test.tsx` holds the page-size table, the pager, the page's reset and clamp, the slots, and the slots a panel cannot fill as compile errors. `CardItem.test.tsx`, beside them in `src/shell/`, holds the one item shape. Each moved panel's own test calls `expectListPanelShape` on what it draws (`web/README.md`, "Panels and card items") |
| `npm test -- pageRows` | -- | A page's rows of panels (`pageRows.test.tsx`, with `expectPageRowsShape`): the page is a column of `[data-panel-row]` rows and holds nothing else; every panel is directly inside exactly one row; a row holds at most two; `PageGrid` pairs in order, drops a card the page left out and lays a list or a fragment flat; `full` is one panel to a row; `PanelRow` is a row the page groups itself; the page's and a row's gap are Fluent spacing tokens that are multiples of 4 px; no page, row, panel, list or item has a margin. Drawn for the Studio page, the System page's grid with its pager, and the Growth page with its slot |
| `npm test -- ConnectPage` | -- | The wizard page: a Space with no address is a whole shape and steps 2-3 wait; Save address is the verb's step; an Azure DevOps Space says it is an organisation, names `az login` and never runs it; a GitHub Space is one repo with no sprint step; the sprint switch is the last step; the Example offers to become yours (D-W15) |
| `npm test -- HowDoI` | -- | The drawer's "How do I…" section: every question with the CLI's state word; Change opens the drawer at `spaces.<active>.org`; a sentence and a keyless journey have no door; folded on arrival at an anchor and unfolded by a click (D-W11) |
| `npm test -- useFacePref` | -- | The Face store where browser storage throws: `localStorage.getItem` made to throw before the module loads, the hook answering the default face and `ToolKitLogo` rendering; `setItem` throwing, a chosen face holding for the session with nothing stored |
| `npm test -- useCurrentTheme` | -- | A theme choice where browser storage is refused: every storage call throwing, a choice reading back for the session; a fresh load (a reload) giving the default; storage that keeps, a fresh load giving the choice |
| `npm test -- TestHealth.badge` | -- | The Test Health panel's Space: rendered from a `/api/test-history` answer carrying `active_space` and the three-half `halves` block, the last-run tag names the Space |
| `npm test -- systemPanels` | -- | The System page's panels, read from `systemCards`: each that draws a list is a `ListPanel` (Test Health and the Log), and a panel that is not one and draws rows is named with its reason (Environment, Modules, Burn) |
| `npm test -- modulePanels` | -- | Every module's panels and pages, read for their kind: a file under `web/src/modules/` that draws a panel or a page and maps entries to elements is a `ListPanel`, unless it is named with its reason on one of three lists held exact (fixed status, stat or chart rows; a page, a form or a scene; a list of records not yet moved). The twelve list panels are named; a named file that becomes a `ListPanel` or stops drawing rows fails; the reader is tried on three shapes It cannot see a list split across files (the frame in one, the `.map()` in the other), so each such file is named on a fourth list, `ROWS_THROUGH_CHILDREN` (the Design tab's list and the Standup's agenda lanes), held exact. |
| `npm test -- TestHealth.chips` | -- | The Test Health card's verdicts: a chip per run and half with its percentage (`Passed 100%`), a failure as its count in the failure colour (`Web UI · 2 failures`) and the streak at 0, the last run as a tag with the foot left to the pager, a failing suite first, and the badge as each row's first element |
| `npm test -- StatChip` | -- | The shared verdict chip: its pass and failure text, the failure colour, and its visible text as its name |
| `npm test -- TestHealth.digits` | -- | The Test Health card with five-digit totals: the suite rows read grouped by the reader's locale (`12,661/12,661`; under 1,000 unchanged); the y-axis is given its ticks (`0` to `14,000` in steps of `3,500`), each drawn grouped, and is as wide as `countAxisWidth` says its widest label needs, wider than the 30px that cut `14000` to `4000` |
| `npm test -- formatCount` | -- | `shared/formatCount.ts`, the one way a card writes a count: exact and grouped by locale (`12661` reads `12,661` in en-US and `12.661` in de-DE, a total under 1,000 unchanged, one failure in `12,660/12,661` still visible); a count axis's round ticks from 0 that hold the max; and an axis width that grows with its widest label |
| `pytest Tests/test_studio.py` | 67 (+ subtests) | The Studio (S2b): the `space` argument on `/issue-report`, `/deploys`, `/issue/{n}` and `/status` (another Space's cards from its own folder, no tracker asked) (the named Space's repos and tier; an ADO Space unsupported with `gh` never asked; an undeclared slug 404; no argument the active Space's as before); `/env`'s per-Space `tracker` and lane names; the seed drawer's two routes over a scratch fixture hub (every field, non-notes skipped, no folder empty with `exists: false`, the name rule, the folder renamed through `hub.json`, a note's absolute path in the hub (`file_path`), and a note that links out of it neither listed nor served; a note holding one byte that is not UTF-8 listed and read with U+FFFD, and one whose read permission is removed skipped by the list and the search, named in `skipped` with its reason, its own page a 200 with that reason, and no route under `/api/studio/design` answering 500 for either -- the permission cases skipped by name where removing the bit does not stop the read, as root or on Windows; the thread-Space rule, a leftover `features.studio` true or false changing nothing -- the Studio is core); and, where `pwsh` is on the machine, **`NewDesign` and Promote typed as verbs** in a fresh shell -- both Studio verbs resolving, in `Menu -All`, `-Help` and the bridge whatever a leftover flag says, the autoload manifest naming them, `Config -Set features.studio=` refused with exit 2 and nothing written; the file from the template with its bytes, its lead section `## What is it` the first heading after the title and holding the description in full (the template's words with no description), and an `id:` of the contract's shape (`design.idRegex`) that the agent's reader still parses past, never overwriting, `-Space`, the stated refusals; `NewItem -FromDesign` with `gh` stubbed: the issue from the note labelled `design`, the thread line written back in the note's own endings, and under the lead section's paragraph in a note that opens with one, `-ReadOnly`, six refusals |
| `pytest Tests/test_hub_routes_agree.py` | 11 (+ subtests) | Every hub route reads a file the same way, one table run against every route that reads a hub file, through one adapter each: the design notes, review comments, the cards (`/status`, its detail, `/backlog`, the cards a design names, the reminders' card index), growth, 1:1 sessions, reference documents, reviews, reminders, the resume, the engagement cards' count, the hub's prompts and how-we-work note, and -- through the function each calls, behind gates a scratch hub cannot open -- the standup's cards, the org chart, the stress log and history and a position's prompt. A file inside the hub is listed and served with its path; a link to a file inside the hub, and a folder linked to a folder inside the hub, are listed and served (except below the reviews' own folder, whose walk never enters a folder that is a link, as `Path.rglob` did not -- so a review's Space and whether it is archived are read from where it is, never from a link's name); a hub reached through a link is served; a link that leads out of the hub -- to a file, as the served folder, or as the folder above it -- is not listed and answers the route's own answer for a file that is not there, with neither the file's text nor its path in any answer; a name with `..`, or an absolute name, is refused before the served folder or the named file is read or stat'ed. And the one route that writes a hub file by a requested name, `PUT /api/manager/{file}`, refuses a link out of the hub -- to the file or its folder -- with the same 404 and writes nothing. The link rows skip, by name, on a host that cannot make a link |
| `pytest Tests/test_hub_reads_guard.py` | 3 | The guard that keeps every hub route reading a file the same way: an AST walk of every module under `agent/` fails, naming the file and line and what to call instead, on a folder listed directly (`.iterdir()`, `.glob()`, `.rglob()`, `.walk()`, `os.scandir`, `os.listdir`, `os.walk`) or a file read from a path the function built (`.read_text()`, `.read_bytes()`, `.open()`, `open()`, `FileResponse()`) rather than taken from `hub_files` or `file_in_folder`, a parameter, or a module constant; a path must be a helper's own answer, never one built from it, and a constant is a name in capitals bound at module level; lambdas, nested functions and module-level code are walked and `os.open` is a read; a short allow-list, each entry with the reason its folder is not the hub's, every entry naming a function that exists; and a scratch module showing each shape it refuses and allows. It is a net, not a proof, and its docstring says what it cannot see |
| `pytest Tests/test_hub_links.py` | 3 (+ subtests) | A link in the hub, the agent's side of one table (`Tests/fixtures/hub-links/table.json`, which `tkTestToolkit -HubLinks` asserts through `Scripts/Resolve-HubLink.ps1`): a file row through `is_hub_file`, a folder row through `hub_files`, a write row through what the agent would take (`is_hub_file` for an entry that is there, a real folder inside the hub for a new file), a link naming the hub in another letter case not followed in either half today (asked only where the disk ignores case) -- links relative and absolute, chains in, out and out-and-back, a broken link, a link to a folder or to the hub root asked as a file, a folder linked in and out, the folder above one linked out, the hub reached through a link, `org.json` linked in and out; then the board (`/api/status`) for a Space's `current/` linked in and out of the hub, and the Org route's reader (`find_org_chart`) for a linked `org.json`. Each link row skips by name where the host cannot make one |
| `tkTestToolkit -HubLinks` | in the `tkTestToolkit` row | The terminal's side of the same table, through `Get-P20HubLinkState`, `Get-P20HubFiles` and, for a write row, `Write-CardText` itself: a write that would land out of the hub -- through a link to a file, a folder linked out, or a broken link whose target would be created -- is refused naming the link, and nothing out of the hub is created or changed. Links are made in the order their targets exist and a broken link to a target removed after, so Windows PowerShell 5.1 makes them too; the letter-case row is asked only where the disk ignores case. Then `Status`, `OrgChart`, `Archive` and `Move` typed in a fresh shell over a scratch copy of the package and of `samples/hub`: `Status` lists the cards the board serves for `current/` linked in and out of the hub and names the link out, `OrgChart` finds the chart the Org route finds and refuses an `org.json` linked out with exit 2 naming it, `Archive` refuses an `archive/` linked out with exit 2 and moves nothing, and `Archive` and `Move` find no card through a `current/` linked out and name it. Each link case skips by name where the host cannot make one |
| `pytest Tests/test_ledger.py` | 47 (+ subtests) | The Studio's Spaces card's one read, `GET /api/studio/ledger`, with `gh` stubbed: one GraphQL call whatever the number of Spaces and one more per twenty repositories, no tier probe when it answers; a second read inside the 600 s TTL and an agent restart make no `gh` call, Refresh, an expired entry and a changed address do; a read that did not answer is not kept; the design counts from the live `design/` and `spec/` in the same call, equal to the Design tab's grouping, `null` with no `design/`; the report equal to `_github_issue_report`'s over one backlog; `/issue-report` served from the ledger entry -- no `gh` call warm, one read of that Space cold, `?refresh=1` past it, a bridge `CloseItem` dropping the active Space's entry; visibility seeding `/visibility`'s cache as one record per repository -- visibility, `has_issues`, `url` -- again from disk after a restart, and the REST read filling the same record; no argv a shell would split |
| `pytest Tests/test_stamp_design.py` | 9 | `StampDesign` (design lifecycle L1) typed as a verb in a fresh shell, in a scratch repository and hub, where `pwsh` is on the machine: the bridge can call it (a core verb); `-WhatIf` names every file and writes none (bytes and mtimes); an id first in an existing block, a block made where there is none, a spec sharing its note's id by stem, archives walked, `README.md` skipped, a present id byte-identical, CRLF kept, a second run writing nothing, a disagreeing pair left alone, the refusals exit 2, and `-Hub` stamping the hub root and a declared Space's folders and nothing else; on Windows only, a hub reached through its 8.3 short name is named and stamped in its long form |
| `tkTestToolkit -Design` | in the `tkTestToolkit` row | The design lifecycle's reader (L2), this half: the state rule `Resolve-P20DesignState` over the ONE table `Tests/fixtures/design/states.json` (shared with `Tests/test_design.py`) -- state, outcome, mismatch and Closed, row for row; the title rule `Get-P20DesignTitle` over the ONE table `Tests/fixtures/design/titles.json` (shared with `Tests/test_design.py`) -- a leading `#`, the line under `## Title`, a `#` deep in the body passed over, the file name, CRLF and a spec; the tree reader `Read-P20DesignTree` over a scratch tree (the four folders, grouping by id, a file with no id counted and not shown, two notes with one id a conflict, `README.md` skipped, a CRLF file read the same, the row's title, description, thread and Docs line, road order, the structure flags); and the `Design lifecycle` row of `Get-P20OptionalSurfaces` -- `not configured` outside a repository, without `design/`, or with nothing but a README in it, `on` with every file stamped, `off` with the count, its question and its config line. And the line a card names its design with: `Get-P20CardDesign` over the ONE table `Tests/fixtures/parsers/design-lines.json` (shared with `Tests/test_parsers.py`) -- a Design line, a repo URL, CRLF, the corpus's hand-written Spec lines read as written, Design over Spec, an uppercase id kept as words, an empty line naming nothing; `New-P20DesignLine` and the reader agreeing; both templates opening with the lead section `## What is it`, filled from a description, left as written with none, and a Docs line placed under its paragraph; and `Select-P20Design`, the one name rule `MoveDesign` and `NewPrompt -Design` ask. Runs as a file under Windows PowerShell 5.1 too |
| `tkTestToolkit -Config` | in the `tkTestToolkit` row | `Config` (`Scripts/Set-ToolkitConfig.ps1`) in a scratch package, every case run as a child `pwsh` so the exit code is the refusal contract: the schema, `-Set` and `-Unset`, the three files a key may land in, every refusal and its sentence (`-Unset` of a team-owned key or shipped Space leaves all three files byte-identical; a Space's `features.teamSize` taking 3, 6 or 9 and refusing any other number by name), the JSON form the bridge carries (`-Set '{...}'`, `-Unset '[...]'`), and an open shell following what moved after it loaded -- `activeSpace` written from another shell, a module flag flipped there, and `PROMPTS_ROOT` or `P20_ACTIVE_SPACE` exported into the shell itself: the next verb re-reads, `Env` names one hub, and the card lands where the environment says. Runs as a file under Windows PowerShell 5.1 too: the runner hands the child its arguments as one `-EncodedCommand`, because a 5.1 host strips the `"` out of a native argument and pwsh 7.3+ does not |
| `pytest Tests/test_design.py` | 46 | The agent's side: the same state table through `design_state`; `GET /api/design` reading the four folders in order in one GraphQL call, the listing cached and its parsed rows on disk by blob sha (the call count constant in the number of notes, a restart refetching nothing unchanged, the null-text fallback, no `&` in argv), the detail served from the disk while the listing is fresh, `structure`, a README skipped, the grouped shape (every field of a row, a conflict shown as none, an id outside the contract's shape read as none, a note archived before its spec still a Spec with its sentence); an archived document by its path with `kind`, `archived`, `closed` and `outcome`; the gate; a bad path never reaching `gh`; and, where the Space's checkout is ready (`TheCheckoutSource`), the three routes reading the clone's working tree with no `gh` call -- the note naming the clone and its branch, a staged move on the next read, a design only the clone's branch carries found by search inside, the moved path opened and the old one 404, a link out of the clone refused -- and GitHub's read and notes again for a clone of another repository or none |
| `pytest Tests/test_move_design.py` | 38 | `MoveDesign` (design lifecycle L3) typed as a verb in a fresh shell, in a scratch repository with an origin remote and a scratch hub under `storeSync: git`, where `pwsh` is on the machine: the bridge can call it; `-WhatIf` names the git root and writes nothing; `-To Spec` scaffolds from the template (id, description, thread; LF, no BOM), the lead section `## What is it` first after the title with the note's description, or the template's words when it has none, before the thread and version lines and `## 1. Problem`, and writes the journey above `**Created:**`, staged with no commit; a CRLF note kept; `-To Archive` shipped and dropped with the reason required and written, the stamps and the journey above them; `-To Complete` archiving both with `> Docs:` under the spec's title, a spec alone completing; the Docs line under a `## Title` title and as the body's first line with no title, the frontmatter and the id kept, a CRLF spec kept CRLF, and the placement rule's table row by row, a lead section opening the body putting the line under its first paragraph; the lead section's fill (`Set-P20DesignLeadText`) over its own table; every refusal exit 2 with one `Error:` and nothing written; naming by id prefix, file or stem, the ambiguous, the unknown and the unstamped refused; `-Hub` committing once, `-Hub -Space` on a Space's own folder, an undeclared Space refused; `-Space` without `-Hub` moving in the Space's own repository -- staged in the clone `spaceCheckouts.<slug>.path` names, standing anywhere, with the root and the Space on the first line, the suggested commit printed and no commit made, every road taken, the setting winning over a second clone you stand in, a checkout of another repository passed over and said, and no checkout here refused naming the setting; `-Hub -Space -To Complete` looking for `-Doc` in the Space's own repository, not the hub -- found in the clone you stand in, in one a nav shortcut points at, in the configured checkout and in one at `<wsRoot>/<repo>`, refused naming the repository and its checkout when missing there (a document only the hub has included), taken as written with a `Note:` when no clone of it is on the machine -- while in a repository and `-Hub` alone `-Doc` stays that tree's; outside a repository refused |
| `npm test -- DesignList` | -- | The Design tab's list and reading room (the jest row above names it); `DesignsCard.test.tsx`'s groups and `docFilters.test.tsx`'s kind-and-text rule are the hub drawer's and the drawer's side of the same contract |
| `tkTestToolkit -Rituals` | in the `tkTestToolkit` row | Team Agile's standup: every case of `Tests/fixtures/rituals/standup.json` (shared with `Tests/test_rituals.py`) -- the window's start, the day of the year, the chair's lines, the queue, each worker's slots by number, `empty` and the two made-up items (`status`, and `excuse` its first) -- and the text against the golden `standup-<name>.txt` byte for byte, again after a JSON round trip, and the chair's reading against `standup-<name>.brief.txt` for every case; `Standup -Brief` typed prints that reading alone and `-AsJson` carries it; every case of `standup-cards.json`, the cards alone -- the one worker's slots and the walk queue by card id, the `sources` and `titles` tables, the goldens `standup-cards-<name>.txt`, a not-billable card nowhere -- and `Get-P20StandupCards` over real folders (a card that says `**Billable:** no` reading billable false); every case of `standup-joined.json` (shared with `Tests/test_rituals.py`), the two sources joined on the id -- each shape's walk and every worker's slots by ref, the `Check` lines and the links, the detail, work and brief goldens of the together case and of a card in progress whose open issue has no worker label (`Tests/regenerate_joined_goldens.py` writes them, and `standup.json`'s and `standup-cards.json`'s) byte for byte and after a JSON round trip, no card in play reading as the issues alone, the tracker down, rounds of one id, and what moved -- each item's motion and commits, the counts per worker and in total, the `counts`, `window-three-days` and `commits-window` goldens; the dates read -- `standup-dates.json` (shared with `Tests/test_rituals.py`): the GraphQL query line for line, the same query with the trailer aliases after the others (and unchanged with none), and each answer parsed into its commit dates, issue starts and trailer messages (an unknown hash skipped, a trailer hash dating a commit with no date yet); the trailer asks -- the placed cards with no Agent line, never one whose line answers, never the whole archive, none for an issue alone; and the joined cases that carry them (commits outside the window dropped, undated ones said, an issue alone started by its timeline, none read keeping every bullet); `Standup -Since` typed, widening yesterday, and its refusals; the model object -- `standup-sessions.json`'s `lookup` rows (shared with `Tests/test_rituals.py`): `Get-P20ModelObject` for a known id and a retired one the map keeps, each named and grouped by the shipped map's own row, unknown ids (one holding a family word, one in other letter case) read as written with no family, a session id kept or null, and `<synthetic>` (`consts.json` `models.notModels`), an empty and a missing id answering no object; the team size -- `standup-team.json` (shared with `Tests/test_rituals.py`): every `sizes` row (a stored `teamSize` read as the room, unset and anything not 3, 6 or 9 reading 9), every `seats` row (labels only: who sits, the ones with work first), every `room` row (the size is the team: who sits, the engineer first; the window each speaker sits in; the invented cast members that fill the seats left; the desks past the size -- the three walk rows among them, and a family with no kept window), and twenty cases end to end -- `team.size`, every worker of the record kept with its `present` and its `plate`, and for the ten of where the room's members come from what the one reader says of each card and each member's window, the round the seated in seat order then the invented, and the detail, work and brief goldens `standup-team-<case>*.txt` byte for byte and after a JSON round trip -- the room's rules over every `room` row and every case, one helper each, asserted the same from `Tests/test_rituals.py` (`TheRoomsRules`): the size seen is the size picked (the round and the chair are the size), everyone speaks (every member of the round has one turn in the rendered work grain, in order, and an idle member's is a made-up pair), the empty desks are only the windows past the size (9 minus the size), and the engineer sits first, never invented, under the Space's name; a day with no work at all a case at every size (`idle-room`, `idle-room-3`, `idle-room-6`), the chair still speaking last -- a full idle room never repeating a made-up line on any day of a year, and typed, `teamSize` 3 in the hub keeping every worker and speaking two, the engineer first; no `fakeWork` line in any case (D-SA5); no `nothing` or `nothingToday` line holding a word of `standup-nothing-banned.json` (#451, the same list both suites read), each family more than one line with none twice, no sentence in both, and their lengths sharing no factor; off is no verb, no function, no bridge entry and no `Menu -All` line; and `Standup` typed in a fresh shell with only this package's manifest and `gh` stubbed as a function answering the friday case, at ONE instant (the suite reads the clock once and hands it to every child as `P20_STANDUP_AS_OF` (`consts.json` `env.standupAsOf`), which `Standup` reads only while the run marker is set, so no check compares two readings of now and a run across midnight is the same run; a child pinned a second before midnight prints that day's title, and one without the marker does not read the pin) -- the text the rule renders for that instant, `-Json` round-tripping to the same text, `gh` failing and an Azure DevOps Space each a `Tracker` line with exit 0 (ADO's the contract's `adoTracker`; why the tracker was not read is `tracker-reasons.json`, shared with `Tests/test_rituals.py`: every tracker key of `rituals.text` with a row, each row's line from its key, `Invoke-P20RitualGh` over a stubbed `gh` for every `gh` row, and `Get-P20TrackerRepoReason` for no repository and several), a local Space filling from its scratch cards line for line, the GitHub Space joining its scratch cards to the stubbed issues line for line (a card of its own on the Space's tile, its commit authored before the window dropped by the stubbed dates read, a `Check` line for a card whose issue is closed, a not-billable card nowhere), an undeclared `-Space` a stated refusal, and the hub untouched; and `Standup -Walk` over a scratch `VERIFY.md` -- fixture issue 104's Gate 12 row verbatim and wrapped under its line, fixture issue 105's `no VERIFY row` line (a longer number is not its row), `-AsJson` carrying `walk[]` and nothing else, the empty list, `gh` down, `-Walk -Remind` a stated refusal, and the walk leaving before the attend block; and the work grain: every case and small table of `standup-work.json` (shared with `Tests/test_rituals.py`, which asserts the same rows from the agent) -- each group of the queue and of every worker's slots by name, `by`, count, refs and phrase, the `heads`, `keys`, `types` and `counts` tables, the goldens `standup-work-<case>.txt` byte for byte and after a JSON round trip -- and the prose: every `sentences` row, every `folds` row (today's also-ons as one sentence, named up to four and counted past it) and every case of `standup-prose.json` (shared with `Tests/test_rituals.py`) -- the queue's sentences, each worker's turn in order (`turnOpen`, its sentences, `turnClose`), the chair's own turn last, in its own voice (its `chairYesterday` and `chairToday` rows, `chair.walked`, never a queue sentence again and never "you"), every member with something to say saying a yesterday and a today (its `unsaid` rows: a slot's fixed line, or the open items begun or committed in the window; its `itemWorked` rows: that fact), and only an idle worker's two made-up items in the same frame, the goldens `standup-prose-<case>.txt` byte for byte and after a JSON round trip -- and the dress guard: every row of `standup-dress.json` (shared with `Tests/test_rituals.py`) -- a model's sentence and its group's facts in, kept or the first of `rituals.dressGuards` it fails out (a fact added, dropped or changed, a kind miscounted, a name invented, and a worker whose name holds a number -- a row's own `worker` replaces its group's, so `Opus 5.5` may be said and `Opus 5.6` may not), every group's prose sentence passing its own guard, every guard with a row, and a reply naming issue 999 keeping the prose for that group -- and `Standup -Grain work\|detail\|brief` typed, with a word that is not a grain and `-Brief -Grain work` each a stated refusal. The friday case's issue 101 title carries an em dash, curly quotes and `Ï` (UTF-8 `C3 8F`, a byte cp1252 cannot map), so both halves -- and Windows PowerShell 5.1 reading the fixture -- carry a non-ASCII title through the golden. The suggestion: `Tests/fixtures/suggestion/table.json` (shared with `Tests/test_rituals.py`) -- every nearest-milestone row, every rule row (the candidates in order, the pick, its shape, sentence and command, each excluded ref with the first exclusion it met), every switch row, and three chair's readings end to end against `suggestion-<case>.brief.txt` byte for byte; `Tests/fixtures/parsers/card-milestone.json`; and typed, `Standup -AsJson` carrying the suggestion and none with `spaces.<slug>.features.suggestions=false` in the hub |
| `tkTestToolkit -StandupRemind` | in the `tkTestToolkit` row | Team Agile's reminder: the cadence table `Tests/fixtures/rituals/remind.json` (next due, Friday -> Monday, the ref's spelling), `-Remind` writing one Organize reminder and a second rewriting it, attending archiving today's and writing the next, once a day, Organize off refusing with the key named, the switch in three places |
| `pytest Tests/test_studio_prompts.py` | -- | The Studio's Prompts card: `GET /api/studio/prompts` lists every core prompt in `agentic/` with `agentic/prompts.json`'s marks, the org's roles in `agentic/org/` among them (listed only where Team Agile is on, each absent and a 404 where it is off; the intern at `agentic/org/intern.prompt.md`, read by its name) (ways of working, sender, module, what it drives), the two the tools send not by hand, each row's whole file and its description; an add-on's prompts absent while it is off and listed when on, its read a 404 naming it; a name outside the folder a 404; the hub's `agentic/` listed as yours for every way of working, its `agentic/org/` too and winning over the folder above it, an extension folder's copy under a shipped name `overrides` and wins over the hub's; last changed from git in a scratch clone, linked to the file's history only for a GitHub origin; every shipped row's title and purpose line read from its header. `Tests/test_agentic_index.py` holds the index to the folder and to the How do you want to work? answers in `Config/settings-workflows.json`, every prompt to the one header shape (frontmatter with `description`, `argument-hint` and `agent`, one `#` title), every role in `agentic/org/` to its lead (a `# <Role> role` title, then `## The job` as its first section, not empty; the builder's its loop in seven numbered steps), and no prompt to a known-gap note or an issue number |
| `python3 -m pytest Tests/test_standup_remind.py` | -- | the same cadence table from the agent's side; `POST /api/ritual/standup/attend` through a stubbed bridge; `GET /api/ritual/standup/remind`; 404 off; Organize off answers `action: off` |
| `tkTestToolkit -Triage` | in the `tkTestToolkit` row | Team Agile's triage: every case of `Tests/fixtures/rituals/triage.json` (shared with `Tests/test_triage.py`) -- the groups in order (no milestone first, then most open, a tie by title), each group's counts, context line and numbers, each issue's worker, size, who, severity and deep-water mark, the sizes -- and the text against the golden `triage-<name>.txt` byte for byte, again after a JSON round trip; the who rule, and a card's `**Assigned:**` line over `Tests/fixtures/parsers/assigned-lines.json`, its `**Agent:**` line over `agent-lines.json` and the model map's lookup over `models.json` (all three shared with `Tests/test_parsers.py`); who worked a card -- `Resolve-P20CardAgent` and its pieces (`Get-P20CommitCoAuthors`, `Get-P20ModelByCoAuthor`, `ConvertFrom-P20GitMessages`, and `Get-P20ModelMap` reading a missing or broken map as empty) over `Tests/fixtures/parsers/agent-source.json` (shared with `Tests/test_parsers.py`), rows run under both orders of the sources; off is no `Triage`, no `Route`, no `-Assign` and no bridge entry; `Triage` typed in a fresh shell with `gh` stubbed (the mixed golden, `-AsJson`, an Azure DevOps Space's `Tracker` line with exit 0, an undeclared `-Space` refused); and `Route` typed with `gh` stubbed as a function that writes down every call -- the exact `gh issue edit` argv for `-Size`, `-Milestone`, `-Severity` and `-DeepWater`, alone and all four in order, `-WhatIf` writing nothing, the two moves printed, and nine refusals plus a failing write each exit 2 with one `Error:` block and no write; `-Assign me` the one `--add-assignee @me` write (printed, not made, under `-WhatIf`), `-Assign <size>` the `-Size` write byte for byte, and five `-Assign` refusals (an Azure DevOps Space among them); `-Assign` on a card -- one `**Assigned:**` line above `**Created:**`, LF and CRLF kept, an unchanged card not written, the sizes from the repo's labels, a local Space's card taking `-Assign me` -- and five card refusals, a size with no connected repository to read labels from among them |
| `tkTestToolkit -HowWeWork` | in the `tkTestToolkit` row | The Studio's `HowWeWork`, typed in a fresh shell over a scratch copy of `samples/hub` (never the samples in place): in the command table the bridge reads, `-Help` from config, the autoload manifest; the template `agentic/how-we-work.template.md` naming no model, machine or plan (whole words, case ignored), with its two slots and its five sections; a GitHub Space nobody answered, a Space with no tracker, an Azure DevOps Space and a GitHub Space answered `alone` each said, exit 0, the hub untouched; `-WhatIf` on a Space answered `agents` printing the path and the text and writing nothing; the write once into `github-demo/agentic/how-we-work.md` -- UTF-8 with no BOM, LF, the Space's name and tracker filled, no slot left, no model, machine or plan named, the `AGENTS.md` line printed; the second run (and `-WhatIf`, and a non-interactive caller) refused exit 2 with one `Error:` naming the path, a person's edit kept byte for byte; `StartWork 6` quoting the note under `## How we work in GitHub demo (github-demo/agentic/how-we-work.md)`; no slug and an unknown slug refused with nothing written. Its agent and web halves: `Tests/test_bridge.py` (the table carries it), `Tests/test_studio_prompts.py` (`TheSpacesHowWeWorkNote`) and `PromptsCard.test.tsx` (the Space's how-we-work note) |
| `tkTestToolkit -StartWork` | in the `tkTestToolkit` row | Team Agile's hand-off block, typed in a fresh shell over a scratch hub built from `Tests/fixtures/start-work/` (shared with `Tests/test_bridge.py`, which runs it through `POST /api/cmd/StartWork`, and `StartWorkBox.test.tsx`): off is no `StartWork` and no bridge entry; the card's block is `expected-card.md` byte for byte -- and the same for the card in CRLF, the id in lower case and the full filename; `39` never assembles `Task139`; a `how-we-work.md` switches section one's heading to its path -- `agentic/how-we-work.md`, which `HowWeWork` writes, over one at the Space's folder root, which is still read alone; an issue no card carries is `expected-issue.md` with one `gh issue view` (stubbed); `-Prompt`; a partial name named in a terminal and refused for a non-interactive caller; and twelve refusals each exit 2 with one `Error:` block and the hub untouched. `-Launch`, from scratch git clones with a stub `claude` first on the PATH: `-WhatIf`'s commands, the model from every place a size is read, every launch refusal (`fable` on a card and on an issue, and no size, among them) leaving no worktree and no log, the block and both logs in the clone's git folder (a linked worktree's own, through `git rev-parse --git-path`) and never in `git status`, the block removed once the session has it and after a launch that failed, `StartWork` alone writing nothing, and -- off Windows -- the launch through a pipe, back while the stub session lives on, its log opening on the block |
| `tkTestToolkit -OrgChart` | in the `tkTestToolkit` row | Team Agile's org chart (`docs/hub/org.md`): the reader over `Tests/fixtures/org/table.json` and each tree's state (active, draft, inactive) over `Tests/fixtures/org/state.json` -- a case per row, shared with the agent's reader, whose responses are `Tests/fixtures/org/charts/` and whose lines are `Tests/fixtures/org/text/`: a tree shaped like ours (the owner as a person, two VPs, a PM, one lead position with three seats on three Spaces and one of them vacant, a builder pool), `activeTree` choosing between two trees and `-Tree` asking for the other, one tree with no `activeTree`, an unknown key said and an underscore note not, a renamed agentic folder, the same position id in two trees allowed, the whole shape (a title, a preset, a size, the descriptions and a room; `recommend`; a seat's `roleTitle`, session and merge), a title over an older name and a name alone, a tree with none, one, two and three seats that merge (the tree's `merging` and `mergingWarning`, and the text's closing `Warning:` line), the retired `machines`, `machine` and `active` read without a warning and never served, the new keys matched exactly, each new field read by its type, and each way the file is wrong with its `kind` and its sentence -- unreadable, no trees (three shapes), an entry with no id (tree, position, seat), no or unknown `activeTree`, a repeated id (tree, position, seat), a `reportsTo` naming nothing, a loop (with a tail, of one, with no root), no root, several roots, a `prompt` found in each of the three folders a role is looked up in (the hub's `agentic/org/`, the hub's `agentic/`, the toolkit's `agentic/org/`, each case against a scratch package) and the hub's role winning over a shipped one, a shipped name outside the roles folder refused, a `prompt` that is missing, a path or a folder, a broken second tree, an unknown `-Tree`; `OrgChart` typed in a fresh shell over a scratch copy of `samples/hub`: off is no verb and no bridge entry, `-Help`, the autoload manifest not naming it, the text and `-AsJson` against the table (and `-Tree`), the whole shape's header, `roleTitle`, session and merge, the unknown-key warnings with exit 0, and every refusal -- no file, a loop, several roots, a repeated seat, an unknown `activeTree`, a missing prompt, an unknown `-Tree`, and no hub configured -- exit 2 with the sentence once and the hub untouched; the Org chart inventory row (off where Team Agile is off, `not configured` with no file, `on` with the tree's name and seats, `off` with the sentence when the file is invalid); and `samples/hub/org.json` valid, each of its offices (two VPs, a butler, a PM, a team lead, an intern) naming the role the toolkit ships with no copy in the sample, only the owner and the builder pool naming none, and the row over it `on` with eight seats; the schema, `Config/org.schema.json`, with `Test-Json -Schema` -- the sample hub's file and each preset as a tree valid, what it refuses, what it lets through -- a named skip on Windows PowerShell 5.1, which has no `Test-Json`; and `Staff`, the one writer, typed in a fresh shell over the scratch hub: off is no verb and no bridge entry, the serializer over a table (one text on 5.1 and 7, non-ASCII as itself, a timestamp note kept as text), `-WhatIf` writing nothing, the file created (no BOM, LF, two-space JSON, no `activeTree` for the only tree) with the defaults resolved through `Config/models.json`'s `current`, a second tree saved as a draft with `activeTree` naming the first, hand-made keys and a note kept and a CRLF file kept CRLF, an existing id and a fourth tree refused, `-VpEngineering` and `-VpProduct` by id and by family, `-Activate` (and again, and with `-WhatIf`), every refusal exit 2 writing nothing, an invalid file refused untouched, the L preset's intern, butler and vacant seats, `-Activate` on the one tree of a file with no `activeTree` writing nothing, a `-Tree` that is not a plain word refused, a VP model given where the map has no default for it, a write into a folder nobody may write to leaving the old file intact and no temp beside it (a named skip on Windows), `-Activate` with no `org.json` refused, and the package's sample hub and presets the same bytes after every case; and `Staff` stamping `activatedAt` -- a new file's first tree, `-Activate`'s tree, and an older tree in use beside a new one -- with `OrgChart` listing the trees' states; the text's closing count, `staffed: <n> of <seats>`, over a row per shape (an office's seats, a person's seat, a pool counting none, a seat with a session alone vacant, a tree of pools); the seat address over a row per way it reads (`<position>.<seat>`, a position's id alone for its one seat, an office of two refused naming its seats, a pool, an id holding a dot, a two-part address winning over a dotted position's short form, an id that starts with a dash); and `Staff -Seat -Vacate` typed -- the model and session gone and every other key kept byte for byte in the writer's layout, a person keeping the seat staffed, an already empty seat writing nothing, `-WhatIf`, `-IfMatch` stale and fresh, the short address, the owner's seat and every contradiction refused, and an address that starts with any dash the binder reads refused as no seat, never read as a switch; `-Vacate:$false` read as not given; one seat merges -- two merging seats warned in the text and in `-AsJson`, `-Merges -WhatIf` naming the seat gaining the merge and the seats losing it and writing nothing, two brought to one and none brought to one by `-Merges` alone (the flag moved, the line naming where from), `-Merges:$false` taking it off with the warning on the line after the change line (and under `-WhatIf`), the warning word for word the one `OrgChart` prints, any write leaving none warning too, the cover given back the same way, a move on one tree leaving another tree's merging seat as it was, `-Activate` of a tree with no merging seat (and its `-WhatIf`) printing the warning after the change line, and `-Merges:$false` refused without `-Seat` and on the owner's seat; and the change line for dotted ids, `<position>.<seat>` where neither holds a dot and each id quoted where one does |
| `pytest Tests/test_child_reads.py` | -- | How the agent reads a `gh`, `az` or `git` child: `core/child.py` `run_read` asks for UTF-8 with replacement, keeps the Windows shell rule, and raises on a reader that died rather than reading empty; each of `_gh_issues`, `_gh_labels`, `_gh_json`, `design._gh` and `_az_json` under a stand-in for a cp1252 console keeps a title whole and states a dead reader as its reason; no other `text=True` call in `agent/` lacks an `encoding`. `Tests/test_rituals.py` carries the route's half: the friday case read through the same stand-in is the golden byte for byte, a dead reader is `tracker.ok` false with the sentence, and a reader that raises is `The tracker read failed: ...` |
| `pytest Tests/test_ritual_milestones.py` | 18 (+ subtests) | `GET /api/ritual/milestones` over `Tests/fixtures/rituals/milestones.json`: gh's rows in and the route's out, `reached` by shape (an empty milestone never), the `gh` argv as fields, one read a minute, the tracker reasons, an unknown Space 404, and 404 off |
| `pytest Tests/test_org.py` | 84 (+ subtests) | `GET /api/ritual/org` and the agent's org reader over `Tests/fixtures/org/table.json`, `Tests/fixtures/org/state.json` (each tree's state: active, draft, inactive) and `Tests/fixtures/org/portraits.json` (a seat's portrait: every id, a row per seat kind against `consts.json` `org.portraitSeats`, and the executives' unique portraits against `org.executivePortraits`) (the table `tkTestToolkit -OrgChart` asserts for the CLI): each case's chart and each failure's `kind` and sentence, by the reader and through the route with its status; the route's `trees`, every tree of the file in its order with exactly one in use, whichever tree is asked for; the prompt title and reading-room ref from the Studio's record, and which copy the lookup chose (`expect.promptRefs`: `yours/<name>` for the hub's, `<name>` for the toolkit's); the sample hub's tree, each office's role found in the toolkit's `agentic/org/` with its title and ref; `tree=`; the gate (off is 404, the file never read); nothing written to the hub; and the presets (`GET /api/ritual/org/presets`): the three in `samples/org-presets/`, S, M and L, each a tree that passes every check and names only shipped roles, each team one lead seat with its own builder pool (one in M, two in L), every lead and the PM under the VP of engineering, a field the reader does not know read fine, a file that is no preset left out, the route needing no `org.json` and gated alike; each seat's `modelName` (the model map's name by id and by family, else as written; `expect.modelNames`); and the schema, `Config/org.schema.json`, with `jsonschema` (a dev-only dependency): the sample hub's file and each preset valid, what it refuses and what it lets through, a named skip without the package |
| `pytest Tests/test_triage.py` | 21 (+ subtests) | `GET /api/ritual/triage` over the same table: the groups, each issue's fields (`who` among them), the sizes and the golden text for every case, the who rule, and the goldens the regeneration script's (`Tests/regenerate_joined_goldens.py`); the route answering `mixed` byte for byte with the gh calls it made (labels, then `--state open` with `milestone` and `assignees`, then `gh api user`), and a viewer `gh` cannot name reading `@<login>`; the field names; no `space` is the active one; an Azure DevOps Space and a tier below 1 a `Tracker` line with `gh` never asked; `gh` timing out the no-tracker golden; an undeclared Space 404; off 404, not 403; nothing written to the hub |
| `npm test -- studio` | -- | The Studio's web half: `foyer.test.ts` (the Spaces filter's bucket rule as a table, and the row's words as tables -- every Space a row, the GitHub half, the cards half, what connecting would show -- and the spec's example line), `FoyerCard.test.tsx` (a row for every Space, the tracker read only for GitHub rows, another Space's cards counted by its slug under its own lane names and an archived one not asked, a cold first run's three demo Spaces with nothing reading as an error, Connect, a row is the switch; the Spaces filter -- All first, the filtered count, honest, the empty sentence, remembered per browser; the load, Refresh and pager -- one loading state then the whole list, no placeholder line, Refresh before the chip re-reading every row, five a page with the filter first, an unconnected GitHub Space not asked its visibility), `DesignsCard.test.tsx` (the drawer, a hub with no `design/` folder, New Design Note through the bridge, the reading room as a document with its thread, Promote's rules and its bridge call), `registry.studio.test.tsx` (core: no flag, mounted whatever `/env` says; the Prompts reading room's route), `PromptsCard.test.tsx` (the Space's way of working read from `/env`'s `howIWork`, the set and the line that counts the others, the two groups and their marks, Copy prompt copying the whole file, the reading room by its ref and a 404 in the agent's words) |
| `npm test -- solitaireAgile` | -- | Team Agile's web half (M0, V1's played view, the reminder's settings row, triage, the Releases tab and its award dialog -- `MilestonesPage.test.tsx` over `Tests/fixtures/rituals/milestones.json`: the rows and bars, the award once per Space and milestone inside its dialog, an empty milestone never awarded, the trophy, and the confetti's one mount, one hook and one caller --, the work grain, the issue popover, the stage bubbles, its prose, and the hand-off's copy box): `StandupPage.test.tsx` -- the response built from the shared fixture (`Tests/fixtures/rituals/standup.json`) and the golden read from disk; the grain's three tabs (Detail by default, Work showing `standup-prose-friday.txt` verbatim and copying it, Brief once, remembered per browser, a stored word that is not a grain read as Detail); `stage/standupDeck.test.tsx` -- the deck built from `friday` (chair lines and the idle worker's `nothing` and `nothingToday` items picked from the vocabulary by the fixture's indices): the room (nine windows, the present dealt by position, an empty desk with its own mug in the rest), the round in order with stable ids -- the board, the open, a call and a turn for Fable, Opus and Sonnet, the chair's status, the close -- the plates (`DEV-HERO (fable)`, `CHAIR · PM`, `EMPTY DESK`, no role word), one Say line per slot, Sonnet keeping its face and saying its pair, nine windows and the register on every slide, every face there named and every desk the ghost, reduced motion in the keyframes, and the bubbles: the speaking tile alone has a speech surface carrying its slot lines, the thought surface opens on a click of its real button with each slot's items, Escape and the deck advancing close it, an idle member and an empty desk offer none, the thought's button and placement as they were, the bubble placed by its own rule clear of every face, plate and button (`stage/geometry.test.ts`, a table over the nine windows), the called member in colour, unframed and marked, the copy panel the speaker's character, a call and a turn heard without a title, the cloud floats under the stage's reduced-motion rule, and the voice's text is unchanged; `stage/standupDeck.test.tsx` also plays at the work grain as prose over `standup-prose.json`'s `friday` -- one Say line a sentence, the queue's, Opus's and Fable's turns as the agent wrote them, a slot's fixed line for an empty slot beside a filled one, an idle worker speaking its two made-up items in the turn's frame (and its pair, never async, from an agent whose prose has no turn), the chair's own status last, an empty queue the contract's sentence; no silent face over the owner's demo room, a Space with no worker labels, `standup-team.json`'s absent case and ten labels; and dressed, from `standup-dress.json`'s reply -- a worker in `spoken` speaking and showing its spoken sentences, `spoken: null` and a worker not in it the prose, the board, the calls, the chair's status and an idle member never dressed; the page shows `friday`'s text byte for byte (line one the header, the rest the monospace body) with fixture issue 104 linked to its url on both its lines, `no-tracker`'s with no links, an error rather than an empty standup when the agent is away, Play opening the played route and **Team size** beside it opening the drawer at the team-size entry's anchor; and the issue popover (nine cases, `IssuePopover.tsx`): the number's text and the page's `textContent` unchanged, a click opening the surface without following the href, hover opening it, the title, the worker chip (the stage's deal, `PERSONA (label)`, none for a worker out today), severity and milestone from the one triage read (and neither when the read lacks the number or is absent), state from the row's slot (yesterday Closed; today, blockers and the queue Open), Open on GitHub the last and only external link, Escape closing, and a card's surface with its path and no link; `api.solitaireAgile.test.ts` -- the query is `rituals.route` under the slice's base, with `?space=<slug>`; `registry.solitaireAgile.test.tsx` -- off is no route and no nav entry, on is the tab and the played route (chromeless only while on), and the nav reads Studio, Team Agile, Lounge; `stage/standupDeck.test.tsx` also plays `no-tracker` -- queue, chair, chair, queue with the tracker's seat lit -- and deals workers onto seats; `stage/seats.test.ts` is the stage as the third reader of `Tests/fixtures/rituals/standup-team.json` -- the room read from `consts.json` `rituals.room`, every `room` row's speakers in the windows the row names with its desks left, every case's round in turn order with an invented cast member in its own window, each member in the window the case names wearing the plate the response gives (`GROK` for a family that keeps none) --, and `stage/standupDeck.test.tsx` plays the walk at sizes 3, 6 and 9 and the idle room from their work goldens: every face speaking, the engineer first in the engineer's window, the desks the windows past the size and none at nine; `stage/StandupPlay.test.tsx` -- the resolver's loading, error and played states; `TriagePage.test.tsx` -- the read built from `Tests/fixtures/rituals/triage.json`: the queue in the read's order (no milestone first), the context line, who has it (`me`, `@<login>`, the worker, `nobody`, and an older read's fallback), Next skipping, the exact `Route` argv for a severity, an OPEN milestone, **me** (`-Assign me`, pressed when the issue is yours), a size and deep water's Assign Fable, Split live and opening the new-issue dialog with the issue as its parent (no dialog mounted before), a refusal shown in the verb's words, past the last issue, nothing open, no tracker, the agent away; `RitualPage.test.tsx` -- the Standup \| Triage \| Releases \| Org strip, each tab an address, Org's page a chunk fetched when opened; `OrgPage.test.tsx` and `orgChart.test.ts` -- the Org tab over the shared table's charts (`Tests/fixtures/org/charts/`): an office a position on its level's row, the lead's three seats a row of cards with the vacant one's empty desk (in the door's opening, the level's wall, its mug from the seat's id), the plates of a staffed seat, a vacant seat, the owner (a person) and the pool (its default-model line), an office with a prompt a link into the Studio's reading room and the owner and pool not links, no `org.json` (404) said plainly with the agent's sentence, an invalid file (409) said plainly as well, only the agent away drawn as an error, a tree the file does not have (422 `unknown-tree`) in the page's own sentence and never the agent's, another 422 kind not read as one, the vacant seat's mug the same for the same seat id with every look reachable, the position-to-face map naming only faces the cast has and giving every position of every chart one, the walls by level and the tidy-tree layout; `api.solitaireAgile.test.ts` also holds `rituals.triageRoute` under the base; `StartWorkBox.test.tsx` -- the hand-off block's copy box: one `StartWork` call, `Tests/fixtures/start-work/expected-card.md` shown verbatim with its head as the title, Copy copying exactly the block, a refusal shown as the verb's sentence with no Copy, the agent away said so; and `StandupPage.test.tsx` holds a list row's **Start work** opening it with one call |
| `pytest Tests/test_surfaces.py` | 4 | `GET /api/surfaces` hands the CLI resolver's answer on and caches it, `?refresh=1` reads again, no PowerShell is a stated 503 -- and, with a host present, the real inventory: the hub first, every surface with a question, every entry naming a surface it has |
| `npm test -- lazy` | -- | Off means NO BYTES: `lazy.test.tsx` -- a `lazyPart` draws the house's "Loading..." first and the picked export with its props once the chunk arrives, or nothing at all when told to (the header bell); `lazyModules.test.ts` -- every opt-in module's descriptor (`index.tsx`) is read as source and refused a static import from its own folder that is not `paths`, and must defer at least one part. The smoke's off mode holds the same rule in a browser: no module source is requested |
| `npm test -- registry.growth` | -- | Growth contributes routes and a nav entry only when the flag is true, and no home cards of its own |
| `npm test -- registry.communication` | -- | The same from communication's side: off contributes nothing; on contributes exactly its seven routes |
| `npm test -- stages` | -- | The three stages in one place: the file's word, the badge's label, what comes next, complete only at the last -- and the one switch the session page offers: the stage ahead, `Plan` for a blank stage, nothing for a closed session |
| `npm test -- sendButton` | -- | The send button's three states, including that it is **absent** rather than disabled when the workflow has no send, that a disabled button says the recipient's state before the Retro stage rather than only at it -- `Webhook not set`, or `Sending off on this server` where `/env` says so, with the variable's name only in the info text -- that a send recorded under `## Sent` or an Agenda holding only its placeholder disables it with the reason, and that what goes out is the Agenda and never the self-assessment |

**Every module is mocked in every registry test**, including the ones the test is not about. A
registry test is about the registry's filtering, so the other modules are stand-ins by design -- and a
sibling's real tree left to load pulls in `react-markdown`, which is ESM and which ts-jest cannot take. The one suite that renders the real markdown pipeline,
`web/src/shared/markdownPlugins.test.tsx` (simple HTML, and what the sanitiser refuses), does it
through `transformIgnorePatterns` in `web/jest.config.mjs`, which lists exactly the markdown stack's ESM
packages and React Router 8's (ESM only too, and imported by nearly every page). Two more pieces carry the
router under jsdom: `web/tests/jest.setup.cjs` hands the test window Node's `TextEncoder` and `TextDecoder`,
which the router builds when it loads, and `moduleNameMapper` swaps its one file that reads `import.meta`
for `web/tests/routeModules.jest.cjs`, a stub of a route-module loader this SPA never calls.

**The PowerShell module suites are registered with the runner**, so `tkTestToolkit` runs them
and `tkTestToolkit -List` names them, exactly like a core suite. They also **unset
`TEAMS_WEBHOOK_*` per process**: a machine that has a real webhook in its environment must not be
able to turn a test run into a message someone receives.

**Compat does not scale with what is installed.** The sweep drops any path running through a
vendored or generated folder at **any** depth -- `node_modules`, `dist`, `__pycache__`, a `.venv`,
`.git` -- so `Compat` has one number whether or not `npm ci` has run in `web/`, and a total can be
compared run to run. It grows only when a shipped script joins the sweep. The list lives in `Tests/ScanExclusions.ps1` and `Test-Portability` reads the same one, because the
two suites had the same omission from opposite directions. The rule is judged on each path **relative to the package root**, so where the checkout itself lives (an agent worktree under `.claude/worktrees/`) never changes what is scanned; a case in `Test-Portability` copies a small tree under a `.dot/` folder to hold it.

**A sweep walks with `Get-ScanFile`, not `Get-ChildItem -Include`.** On Windows PowerShell 5.1, `Get-ChildItem -LiteralPath
<folder> -Recurse -Include '*.ps1'` returns every file, not just those that match. `Test-Portability`'s Clauses 19 and 20 then read
Python and JSON as PowerShell, and Clause 20 asked `Get-Command` about every command-shaped word in them. Each name that wasn't a
command searched every folder on `PATH`, and the suite never finished on 5.1. `Get-ScanFile` (`Tests/ScanExclusions.ps1`) walks the
folders itself, skips an excluded folder before entering it, and keeps a file by its extension, the same way on every host. Each
sweep's set is checked to hold only its own kinds of file. Clause 20 keeps each `Get-Command` answer by the exact name, a miss as
well as a hit, so a repeated name is looked up once. Before each clause the suite prints `.. Clause <n>` and the time. Run as a
file, a run that stops shows the last clause it reached; under the runner, those lines arrive with the rest of the suite's output
when it finishes.

**`Test-PS51Compat.ps1` and `Test-Portability.ps1` run as a file under Windows PowerShell 5.1 as well** (`powershell -NoProfile -File Tests/<suite>.ps1`), because they are the suites that prove the 5.1 floor, and a floor proved only by pwsh 7 is not proved. `Test-PS51Compat` reads each script with `-Encoding UTF8`: 5.1 reads a BOM-less UTF-8 file as the ANSI code page, so one multi-byte character turns into a curly quote. `Test-Portability`'s Clause 9 hands its snippets to the child `pwsh` in a file rather than on its command line, because 5.1 drops a bare `"` from a native command's argv and pwsh 7 re-escapes one a caller added. Its Clauses 11 and 12 read every `Tests/Test-*.ps1` (the runner, `Test-Toolkit.ps1`, aside) as an AST: a top-level `try` with no `catch` is a FAIL naming the file and line, and so is a call to an `Assert-*` the file neither defines nor dot-sources or imports by a literal path ("A suite ends with a catch", above). Its Clause 13 reads every shipped source file of the three halves, `Tests/` included and `Tests/fixtures/` not, for the four work-marker words at a word boundary and case-sensitively, and fails with each `file:line`; it holds the sweep at zero and does not hold commented-out code, which no heuristic over a comment line can tell from prose (review does, see [Contributing](CONTRIBUTING.md)). Its Clause 15 reads the CLI's runtime code -- the root module, `Scripts/` and `Config/` -- with the PowerShell tokenizer for a `gh`, `az` or `git` call whose stderr is redirected (`2>`, `*>`) anywhere but `Scripts/Invoke-TrackerRead.ps1`, and fails with each `file:line`: that redirection under `Stop` throws on 5.1 before the exit code is read (AGENTS.md, "Traps worth knowing"). A comment or a plain string that names such a call is not one -- but an expandable string's own `$(...)` is code, not text, so the clause also reads the AST for `SubExpressionAst` nodes and treats a raw call found inside one as a hit even though the surrounding string token would otherwise have skipped it; a token-only check had missed exactly this shape (`"$(git rev-parse HEAD 2>$null)"`) until the clause was taught to look inside. Clause 16 reads every `Scripts/*.ps1` for an inline `function Get-CliPrefix` or `function Write-CliError`: the two standalone fallbacks live once, in `Scripts/Initialize-CliFallbacks.ps1`, which every script dot-sources, and a script that carries its own copy fails by file and line. Clause 19 reads the shipped PowerShell -- the root module, `Scripts/`, `Prompt20Toolkit/`, `Config/` and `agent/` -- as an AST for a `Get-Content` (or `gc`, `cat`, `type`) that names no `-Encoding`, and fails with each `file:line`: 5.1 reads a file with no BOM in the ANSI code page and 7 reads it as UTF-8, and every file the package reads is UTF-8. A card read that is written back goes through `Read-CardText` (`Scripts/Write-CardText.ps1`). Clause 20 reads the same files for a cmdlet that resolves a path -- `Test-Path`, `Get-Content`, `Get-ChildItem`, `Move-Item` and the rest -- handed a computed path as `-Path`, positional or named, and fails with each `file:line`: `-Path` is a wildcard pattern, so a folder named `Work [old]` matched nothing. The binding is PowerShell's own (`StaticParameterBinder`), so an alias and a positional path count; a constant path and a provider path such as `env:` do not. A file that still keeps its own raw-call copy is on Clause 15's allow-list with its reason. Clause 24 reads the root module, `Scripts/` and `Config/*.ps1` for a define-once guard that asks `Get-Command` rather than the function drive, and fails with each `file:line` and name: a miss searches every folder under every `PSModulePath` root ("Why an import-path guard asks the function drive", above). Its allow-list only shrinks.

**One more on a machine that has a `config.local.json`.** The Autoload suite has one assertion that
only exists when a local config does -- that a nav alias declared only there has not leaked into
the committed manifest, which would turn this suite red on every other machine. It is trivially
true on a machine with no personal nav shortcuts, and it is the machine that *has* them where it
earns its place. A tree with no local config therefore reads one fewer than the same tree with one. A
local config that also declares a displayable nav alias adds two more (`Menu`'s alias-coverage
assertions), which is why a machine with personal shortcuts reads higher still.

**Parser parity is by shared fixture, not by one cross-language assertion.** `test_parsers.py`
exercises the Python parsers against `Tests/fixtures/parsers/`; the `PromptStatus` PowerShell suite
runs `Get-PromptFileStatus` against the *same files*. Neither calls the other; the fixtures are
what make a regex drifting on one side fail on that side. A card's `modified` day is held the same way:
`Tests/fixtures/status-modified/history.json` is built into a scratch git hub by `test_status.py` and by
the `PromptStatus` suite, and each asserts every row's day and one git call for the folder. Tier parity is the stronger kind -- one
test, three implementations, and it printed `all 80 combinations agree across PowerShell and
Python` (16 boolean combinations across 5 status values, including the two invalid ones).

**The smoke test needs a browser, two servers and a hub.** `npm ci` installs the Playwright
*library*; the chromium *binary* lives in a machine-level cache
(`~/Library/Caches/ms-playwright`, `%LOCALAPPDATA%\ms-playwright`) and is downloaded by
`npx playwright install chromium`, which nothing in this repo runs -- there is no `postinstall`,
deliberately, because a 130 MB download is a surprise for a reader who only wanted `npm test`. On a
machine that has ever run Playwright for anything the smoke just works. Without it, `npm run smoke`
exits 2 and prints that one command rather than a launch stack trace.

Then start both servers against `Tests/fixtures/hub` -- a deliberately boring two-card store with
no toolkit inside it and no `.git`, one card Active and one Code Review, names and URLs belonging to
nobody -- with **one command per mode**, and run the matching smoke:

```bash
tkWeb -Dev -Fixture                  # then: cd web && npm run smoke
tkWeb -Dev -Fixture -Modules on      # then: cd web && npm run smoke -- --modules=on
tkWeb -Dev                           # afterwards: back on your own hub
```

Both modes check the board's lanes against the Space's tracker, which is `/api/env`'s `tracker`. The
fixture's Space has an Azure DevOps address, so its board draws four lanes with no Backlog lane, and the
fixture's planned card (`test/backlog/Task403-cache-the-thumbnails.prompt.md`) is drawn in Active, the
first one. On a GitHub or local Space the same check expects five lanes, Backlog first, holding that
card. `--matrix` runs it on both.

`-Fixture` restarts this checkout's agent as a **test run** and hands it a **copy** of the fixture hub,
made in the temp folder at the start and removed by `tkWeb -Stop`, so nothing the run saves --
a setting in the drawer, a verb through the bridge -- changes a tracked file; then
the fixture's Space and the flags through its environment -- `PROMPTS_ROOT`, `P20_ACTIVE_SPACE`,
`P20_FEATURES` and the run marker `P20_TEST_RUN`, with every `TEAMS_WEBHOOK_*` removed -- so
`config.local.json` is never written, and there is nothing to back up, swap or forget to restore
([the command reference](CLI.md#the-other-two-halves) has the table). An `unset` in your shell does
not reach the agent, which inherits what the module's `.env` loader puts in its process, so
`-Fixture` is the one way to run the modules-on smoke on a machine whose `.env` holds a webhook.
**The smoke refuses before it starts** if `/api/env` reports any
recipient `configured: true`: one message naming `.env` and `tkWeb -Dev -Fixture`, exit 2, rather
than four failed assertions per viewport on a live send button.

With no `--port`, `smoke` drives the port `tkWeb -Dev`'s Vite actually took -- read from `web.log`
at the repo root, and only while `.web.pid` says a dev server is up -- and falls back to 5174, the
port `npm run dev` asks for. Its first line says which: `smoke: http://localhost:5175 (web.log, from
tkWeb -Dev)`, `(--port)` or `(default)`.

**That default is why an orphaned dev server matters.** If something is already on 5174 when
`npm run dev` starts, Vite silently takes 5175 and the smoke run drives the *other* server -- code
that is no longer the tree, passing or failing for reasons that are not yours. `Web -Status` names
any listener on the dev port that it did not start, and `Web -Stop` ends it if it is a dev server of this checkout --
anything else, including another checkout's dev server, it reports and leaves alone ([the command reference](CLI.md#the-other-two-halves)). After a stop, check
with `lsof -nP -i:5174` (`netstat -ano | findstr :5174` on Windows) and expect nothing, or
a named process that is not yours. The agent half follows the same rule: `Web -Stop`
ends this checkout's agent even when another shell started it, and a `PROMPTS_ROOT` set after the
agent started makes `Web -Dev` restart it rather than reuse it -- so pointing a smoke run at
`Tests/fixtures/hub` is `$env:PROMPTS_ROOT = ...; tkWeb -Dev`, and the agent's reuse line names the
hub it serves. (`-Fixture` sets that variable for you, and restarts the agent whether or not it
matches -- see above.)

**It takes a mode, and both are run.** `--modules=off` is the default: every feature flag false.
Both fixture cards render on `/`; both states render; `/system` shows `EnvCard` with a tier badge;
`/growth` and `/communication` produce no nav entry, no page, **no requested data** and no requested
module source (every page an opt-in module contributes is a lazy chunk, so with the flag off no
file under its folder is fetched); each route is no wider than the window; and no page errors across
the routes. The tier-badge check reads its word list out of `envBadge.ts`'s source text rather than
retyping it -- a plain `node` run cannot `import` a `.ts` module, so it
extracts every `label: "..."` instead, which is why a fourth or fifth word never has to be added
here by hand. Against `Tests/fixtures/hub` the badge is usually **Offline**: the fixture's own Space,
`test` (beside the shipped `azure-demo`), carries a URL nobody owns, so a machine with `az` signed in probes it and fails --
correctly. A fresh machine with no `az` at all reads **Minimal** instead (Tier 3, before the Space is
even asked). Either is a pass; what fails is the word not being in the list at all.

The data and source checks are the ones that matter -- they are what "off means absent" looks like
from outside.

`--modules=on` is the other half, and it expects the agent to have been **started** with
`features.growth` and `features.communication` both true. It says nothing about
`features.organize`, on purpose: every machine the owner runs
this against has all four module flags on, which is exactly what `tkStart` writes, and Meetings
moving off its own nav entry onto the Organize tab when `features.organize` is true is by design
(`communication/index.tsx`'s `hidden`), not a thing this mode configures. So the Meetings check
reads `features.organize` off `/api/env` -- through the dev proxy, the same way the app itself reads
it -- and asserts an `Organize` nav entry (not a `Meetings` one) and the fixture sessions listed on
`/organize` when it is true, or the `Meetings` shape on `/communication` when it is not. Either way
is a pass. The checks: a Growth nav entry and
`/growth` listing the fixture hub's three artifacts by title, `/skills` rendering, a `Meetings` (or
`Organize`) nav entry and the three fixture sessions listed with their stage labels, both modules'
data actually requested, the retro session's send button **present, disabled, and saying why**
(`Sending off on this server` on a server started as a test run, `Webhook not set` on any other), and the page that button is on being **reachable**: an
**Edit or send** in each meeting entry's `...` menu and `Edit / send` on the read view, and the read view's landing on
`/communication/sessions/2026-02-05.md` when pressed, and exactly one of the three entries -- the
complete one -- offering **Archive** in its menu, which is never chosen because it would move a file in the
committed fixture hub. The send button itself is read-only by design:
it is never pressed, because a press posts to a real webhook. The runner deletes both
`TEAMS_WEBHOOK_*` variables from its own environment -- which covers the runner and the browser it
launches, **not the agent**, the process the button's state is read from; `tkWeb -Dev -Fixture` is what
keeps the agent clean, and the refusal above is what catches one that is not. An *enabled* button
there is a reason to stop rather than a pass.

The mode does not configure the agent -- it declares which configuration the run is asserting, so a
mismatch fails loudly. `tkWeb -Dev -Fixture -Modules on` is what configures it.

**`--studio` starts its own servers, because it has to change one**. Its cases are what the
Gate 12 walks of the Studio's core, its card counts and its filter proved by hand: a config line left over from before the Studio
was core, a flag flipped under a running agent, and the Spaces card's boxes holding still. A flip
cannot be made against `tkWeb -Dev -Fixture`: that run carries the flags in `P20_FEATURES`, which
replaces `config.local.json`'s features on every read, so a `Config -Set` would land in the
checkout's own file and change nothing the agent serves. So the mode (`web/tests/smokeStack.mjs`)
copies the package's runtime parts -- the agent, the module, its scripts and config -- into a
scratch folder under the OS temp directory, copies `Tests/fixtures/hub-spaces/config.local.json` (the
dead `"features": { "studio": false }`) in beside them, and starts that copy's agent as a test run
(the run marker, no `TEAMS_WEBHOOK_*`, `PROMPTS_ROOT` at `Tests/fixtures/hub-spaces/hub`, the Space
through `P20_ACTIVE_SPACE`, and no `P20_FEATURES`) with a Vite of this checkout's `web/` proxying to
it. Every change after the start goes through `PUT /api/config`, the settings drawer's road, so the
bridge writes the scratch's `config.local.json` and nothing else; the servers are stopped and the
scratch removed when the run ends. Nothing needs to be running first. `--port=` and `--agent-port=`
choose the ports it takes (a free one each otherwise), `--python=` the interpreter (`python` on
Windows, `python3` elsewhere). Each flag write is a `Config` run through the bridge, so a run takes a
couple of minutes, most of it PowerShell starting. The New Space dialog's case (the fourth the mode was built for) is not
built: it needs a `gh` stand-in.

**`--matrix` is the same footing, wider** (`web/tests/smokeMatrix.mjs`): servers of its own on
`Tests/fixtures/hub`, Space `test`, with no seed. **The flag matrix** sets each module flag alone on
through `PUT /api/config` (the others written `false`) and opens a new browser context per pass, so
the requests it counts are that pass's own; the cases are `docs/SCENARIOS.md`'s "The nav, by module"
rows, named on each check. Team Agile mounts only on a Space answered *With agents*, so its pass
first writes the Space a GitHub address and that answer into the scratch package's local patch, through
the same writer (`answerWithAgents` in `smokeStack.mjs`); the Space stays `local`, so nothing asks the
tracker, and the passes after it run on that Space. **The board, by tracker** rides that change of
address: before the first pass, on the Azure DevOps address the fixture ships, the board must draw four
lanes with the planned card in Active; after the Team Agile pass, on the GitHub one, five lanes with
Backlog first and the card in it. Each asserts `/api/env`'s `tracker` too, so neither can pass on the
other's shape. **The flip** is `flipCase` again, on the Lounge -- a web-only module, so it
proves the browser half reads the flag per request with no agent route involved. **Storage**: with
Organize, the Lounge and Team Agile on, each surface that keeps a choice in the browser -- the Spaces filter
(`studio.spaces.filter`), the Reminders filter (`organize.reminders.bucket`), the theme
(`toolkit-theme`), the Lounge's tic-tac-toe (`toolkit-lounge-tictactoe`), the standup player's mute (`toolkit-narration-muted`) -- runs in a new context
with empty storage (its default, a choice, the choice after a reload) and in one where an init script
makes `localStorage` and `sessionStorage` throw on access, the shape of a browser with site data
blocked: the surface must be drawn with no page error and still answer a choice for the page's life.
The theme's choice in that context is printed as a `NOTE`, not held: `useCurrentTheme` re-reads
storage after a choice, so by its own comment the choice does not take there. Several minutes a run;
the default `npm run smoke` is unchanged.

**`--first-run` walks the first run's first move** (`web/tests/smokeFirstRun.mjs`, `npm run smoke:first-run`), on
servers of its own like `--studio`'s, with one difference: the hub is a COPY of `samples/hub` in the OS temp
folder, made the way `Start` makes it, and the Space is `demo`. The drag writes -- it runs `Move` through the
bridge -- so it cannot run on the committed fixture hub, and the package's own samples are never used in place.
It opens Demo's board and asserts the first tutorial card alone in Backlog and the other four alone in To do,
drags the first card's face onto the To do lane, waits for the file to appear in `demo/current/`, reads it back
(byte for byte the card that was in `demo/backlog/`: a pull is a rename), and asserts the board then draws it in
To do with Backlog empty. Six checks, about a minute; the scratch package and the copied hub are removed when it
ends. `Tests/Test-Start.ps1` walks the other four lessons through the CLI.

**`--org` walks the Org tab's first write** (`web/tests/smokeOrg.mjs`, `npm run smoke:org`), on servers of its own
and a COPY of `samples/hub`, like `--first-run`, with Team Agile turned on and the `demo` Space answered with agents
through `PUT /api/config` into the scratch package. It opens the Org tab on the sample's active org and runs axe
over it (no serious or critical finding, the Fluent focus sentinels left out as `--a11y` leaves them), clicks
**Assign** on the second team lead's vacant seat, runs axe over the seat dialog, saves with a session typed, and
reads `org.json` back: the seat holds the model's id and the session, and its plate offers **Change**. It opens the
owner's **Change**, runs axe over the dialog with its portrait picker, finds the portrait the VP of product reserves offered as taken (`Designer. Taken: VP of product`, aria-disabled, its tooltip shown on hover and when the arrow keys reach it, not chosen), moves the choice with an arrow key within the one
radio group, chooses New hire and saves, and reads `org.json` back -- the owner's seat holds `portrait: new-hire` and its name
as it was -- and the owner's card draws the new hire. Then it picks the
Executive Suite (Small) in View, opens **Use this org** and saves, waits for `org.json` to hold the new tree as a
draft (its `preset` set, `activeTree` unchanged), and asserts the page shows the draft with its line; then it picks
the draft in Active, waits for `activeTree` to name it, and asserts the line is gone. About a minute and a half.

**`--a11y` is the accessibility audit** (`web/tests/smokeA11y.mjs`, `npm run smoke:a11y`), on the
same footing: servers of its own on `Tests/fixtures/hub`, Space `test`. Four passes -- every module flag
off, then every one on (written through `PUT /api/config`; the on passes run with the Space answered
*With agents* the matrix's way, so Team Agile's pages mount), each in the first light theme (`seaglass`,
`FIRST_LIGHT`) and in `aurora`, the theme put in `localStorage` (`toolkit-theme`) by an init script
before the app runs, the way a person who chose it arrives. Each pass opens every page the registry
mounts in that mode -- the core's routes (Home's tabs, the System page, a card, the review, the design
and docs rooms, the Studio) in both, each opt-in module's descriptor routes in the on pass, a route
with a parameter opened on the fixture hub's own file -- and runs axe-core (`@axe-core/playwright`, its
default rule set) on it. One thing is left out of every analysis, `[data-tabster-dummy]`: the
`<i tabindex="0" aria-hidden="true">` focus sentinels Fluent's tabster inserts around its focus roots,
which axe reads as `aria-hidden-focus` on every page and which are Fluent's markup, not ours -- the
exclusion goes if a Fluent version stops inserting them. It prints every finding grouped by impact (critical, serious, moderate, minor):
the page group, the route, the theme and mode, the rule id, the selector of each element named (with
its markup, cut short), and the rule's help URL; then any page that did not draw cleanly as a `NOTE`; then one line,
`smoke: a11y -- <n> critical, <n> serious, <n> moderate, <n> minor over <pages> pages`, a finding being
one rule on one page in one theme and mode. **It is a gate on serious and critical findings**: one of
either, on any page in either theme and either mode, fails the run (exit 1, after the list and a
`FAIL` line); moderate and minor are listed and counted, never failed; and a run that broke exits 1
too. It is not part of the default `npm run smoke` -- about ten minutes a run is too long for that --
so it stays its own script, `npm run smoke:a11y`, run before a change to the web UI is merged. A page
the registry adds is a row in its `PAGES` table.

**It also takes a viewport.** `--viewport=desktop` (1400x900, the default), `--viewport=mobile`
(430x932) or `--viewport=both`, which runs desktop and then mobile and tags every line with which
one it is. Each route visited adds one assertion in whichever viewport is current: the document is
never wider than the window (`scrollWidth <= innerWidth`). That catches a whole class rather than
one card: a fixed-width grid, or a themed background that stops at the content's width, shows on a
phone as a band down the right of every card.

## One toolkit per shell

The `tk*` verbs are global aliases. Two Toolkit checkouts -- or this one and any other toolkit
that publishes the same names -- imported into one session means whichever registered last owns
the name, and a green suite then proves nothing about the tree you are editing. So every run that
has to be about *this* checkout starts a fresh shell, limits `PSModulePath` to the package, and
imports exactly one manifest by path:

```powershell
pwsh -NoProfile -Command "`$env:PSModulePath = (Resolve-Path .); Import-Module ./Prompt20Toolkit/Prompt20Toolkit.psd1 -Force; tkTestToolkit"
```

**`-NoProfile` alone is not isolation.** Module auto-loading reads `$env:PSModulePath`, not the
profile, so a shim installed on the machine ([Quick start](QUICKSTART.md#install)) still answers for a name this checkout
never defined. Nor is setting the variable in the *parent* shell: pwsh prepends the user and
system module paths at startup, so a child inherits them straight back. It has to be set **inside**
the shell that runs the command, before the first command resolves -- which is what the line above
does, and what `Tests/Test-ExitCodes.ps1` does for every child process it spawns; a suite that skips
it can pass by exercising a different product entirely.

Run all four after installing on a new machine, and after changing anything. A green suite is what
makes the install trustworthy for real work.

### Why an import-path guard asks the function drive

A script the module loads often defines a helper only if it is not there yet. On the import path
that check is written `if (-not (Test-Path Function:\Get-P20Consts)) { . ... }`, never
`Get-Command Get-P20Consts -ErrorAction SilentlyContinue`. The two answer the same question for a
function, and they cost different amounts. When `Get-Command` does not find a name among the loaded
commands, PowerShell searches every root on `PSModulePath` for a module that might export it, and
the search walks every folder under each root. The suites set `PSModulePath` to the package root in
every child shell, so each miss walked the whole package, `web/node_modules` included. That was about
140 ms a miss (the table below gives 136 to 144 ms), and an import made a dozen of them. The function
drive searches nothing. `Tests/Test-Autoload.ps1` holds it: the module is imported under a decoy tree
with command discovery traced, and the import must not miss on any name the package defines.

**What it bought, and whether a user's own import gains.** Measured on a Mac, the median of seven
imports, each in a fresh `pwsh`, timing `Import-Module` alone:

| `PSModulePath` | Before | After | One miss |
| --- | --- | --- | --- |
| the package root, as the suites set it, with `web/node_modules` | 1972 ms | 297 ms | 136-144 ms |
| the package root, without `web/node_modules` | 326 ms | 187 ms | 12-14 ms |
| pwsh's default module folders, with the shim installed by `InstallAutoload` | 283 ms | 186 ms | 9 ms |
| the defaults plus the folder the clone sits in | 2044 ms | 185 ms | 159-166 ms |

So yes, a user's own import gains too, by how much depending on the path. A miss walks every folder
under every root on `PSModulePath`, not only the package. On pwsh's defaults those roots hold a
few dozen folders and the shim is one folder, so a miss costs about 9 ms, and the change saves about
a third of the import, roughly 100 ms. A user who put the folder holding the clone on `PSModulePath`
paid the whole walk on every miss, `web/node_modules` and any sibling repository included, and now
does not: about 2 s becomes about 0.2 s. A miss itself costs what it did before. The import just no
longer makes one.

**What else the rule covers, and what it does not yet.** The import path, the paths of `Env`,
`Menu -All` and `Config`, and the bridge's `Get-P20SurfaceInventory` (`GET /api/surfaces`) and config
writes make no command-search miss for a name the package defines. Their define-once guards ask the
function drive. The guards on those paths were the last ones there that missed: `Read-P20DesignTree`,
`Resolve-P20TestPython`, `Test-P20StartWorkLaunch` and `Write-CardText`. Other verbs still have guards
of the old kind, the ones on Clause 24's allow-list below. `Standup`'s guard for `Test-P20StartWorkLaunch`,
for one, misses on every run. They stay until each is moved, and the list only shrinks.

A probe for a native tool is a miss too when the tool is not installed. On those same paths the probes
ask `Find-P20NativeTool` (`Scripts/Invoke-TrackerRead.ps1`): `Get-Environment.ps1`'s `git`,
tracker-tool, `gh` and `az` probes, the inventory's `git` and `claude` probes, and
`Invoke-P20TrackerRead`'s own resolve. Other verbs' probes still ask `Get-Command <tool>`. Some
examples are `Status`'s `az`, `Standup`'s and `Triage`'s `gh`, `Setup`'s and `Test-GitRoot.ps1`'s
`git`, and `Test-TrackerSignIn.ps1`'s. Clause 24 does not read probes, only define-once guards.
`-CommandType Application` does not stop the search on its own. Neither does `-ListImported`,
`$ExecutionContext.InvokeCommand.GetCommand` or a function-local `$PSModuleAutoLoadingPreference`. Each
was measured at about 145 ms a miss with the package root on `PSModulePath`. Only the global autoload
preference stops it. The helper sets it to `None` for its one lookup and puts the caller's value back
exactly, or removes the variable if there was none, which brings a miss to about 13 ms. By default an
alias or a function of the tool's name answers first, as it does for a bare `Get-Command`, because that
is how a suite stands in for `gh` or `az`. `-ApplicationOnly` skips that step for a caller that asks
about the binary on the `PATH` whatever a profile wraps it in. `Test-P20StartWorkLaunch` is one, so a
`claude` alias or function does not hide the `claude` that the agent's `/env` finds.

What it bought, measured on a Mac with the package root on `PSModulePath` and `web/node_modules`
present. Each figure is the median of seven fresh `pwsh` runs, timing `Import-Module` and the verb
together; a bridge call is timed whole, `pwsh` start included:

| Call | Before | After |
| --- | --- | --- |
| `Env` | 2387 ms | 1342 ms |
| `Menu -All` | 2829 ms | 1225 ms |
| the bridge, `Get-P20SurfaceInventory` (`GET /api/surfaces`) | 1530 ms | 674 ms |
| `Status`, `Menu`, the bridge's `Get-P20PromptStatus` | no miss before or after | the same, within noise |

`Test-Portability`'s Clause 24 holds the rule. It reads `Scripts/`, `utilities.psm1` and `Config/*.ps1`
as an AST, looking for an `if` whose condition holds `-not (Get-Command <Name> ...)` and whose body
defines a function or dot-sources a file. Each one fails, named by file and line. A probe that asks
`Find-P20NativeTool` or names `-CommandType Application`, and a probe whose body defines nothing, is not
a guard. `-CommandType Function` still searches, so a guard that names it is one.
The guards that run only when their own verb runs are on an allow-list by file and name. The list only
shrinks: it may not grow past its first size, and an entry whose guard is gone fails as stale. The same
clause runs `Find-P20NativeTool` in a fresh child with the preference unset, at `All` and at
`ModuleQualified`, for a tool that is there and one that is not, and asserts the preference is exactly
as it was. It also checks that StartWork's launch rule still finds a `claude` on the `PATH` when a `claude`
function or alias is defined as well. On Windows it finds a `.cmd` on the `PATH` as an application, the
shape `az` has.
