<#
.SYNOPSIS
    Tests for Sync-Prompts.ps1 — where the storeSync switch comes from, and that
    auto-commit-before-sync runs through the real pre-commit hook (no
    --no-verify), so a guard failure must abort sync with the working tree left
    unchanged rather than silently committing anyway.
.DESCRIPTION
    Two halves, and only the second one depends on the package shipping hooks.

    REMOTE — a bare repo, a clone that is the hub, and a second clone standing
    in for the other machine. The hub's own hub.json declares
    "storeSync": "git" and NO config.local.json names it, so what is proved is
    the resolution as well as the behaviour: Sync commits, rebases in the other
    machine's commit and pushes its own. A second run with a config.local.json
    that says "none" proves the machine still has the last word. A third pair of
    clones archives a card on one machine and creates one from the same
    template on the other, and Sync through the verb must rebase without a
    conflict and leave each card in its folder (the pull turns folder-rename
    detection off). A fourth pair does the same while this machine also edits
    the card being archived, and the edit must follow the card into archive/
    (file-rename detection stays on). These run everywhere; they need git and a child pwsh, not
    hooks.

    HOOKS — an isolated temp git repo with core.hooksPath pointed at a copy of
    the repo's tracked hooks/ folder, $global:P20Config stubbed at it, and
    Sync-Prompts.ps1 run in-process. Covered: the normal auto-commit path; both
    guard-failure paths (missing .gitignore, over the staged-file limit); and
    that a guard-failure abort restores the index, re-staging work staged before
    sync ran (modifications and deletions) without re-staging the files that
    tripped the guard. This package ships no hooks/, so these SKIP here — and a
    skip is not a pass.

    Run:  pwsh -File Tests/Test-Sync.ps1
    Or:   tkTestToolkit -Sync
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Get-TestHost.ps1')

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
# Package root is the parent of Tests/, from this file's own location:
# works wherever the package sits and needs no repo around it.
$pkgRoot  = Split-Path $scriptDir -Parent

$syncScript = Join-Path $pkgRoot 'Scripts/Sync-Prompts.ps1'
if (-not (Test-Path $syncScript)) {
    Write-Error "Sync-Prompts.ps1 not found at $syncScript"
    return
}

# The hook half only. This package does not ship tracked git hooks --
# ConfigureGit is not part of its command surface -- so hook interaction is
# untestable here, and its absence is a skip rather than a failure: a suite that
# cries wolf on a correctly-configured package is one people stop running.
#
# It is a skip of THOSE CASES, not of the file: the remote half below needs no
# hooks, and skipping it with them left the suite reporting 0/0 and proving
# nothing about the verb at all.
$realHooksDir   = Join-Path $pkgRoot 'hooks'
$script:hasHooks = Test-Path (Join-Path $realHooksDir 'pre-commit')

# ── Test harness ──────────────────────────────────────────────────────────────

$script:passed = 0
$script:failed = 0
$script:errors = @()

# Byte-level writes for a card or session the verb under test reads or has just
# written. A host cmdlet (Set-Content / Add-Content -Encoding UTF8) opens the file
# with its own encoding detection and, on Windows PowerShell 5.1, throws "Stream was
# not readable" when something still holds it; the tool itself writes cards as
# BOM-less UTF-8 (AGENTS.md, "One byte contract for a card").
function Write-FixtureText {
    param([string]$Path, [string]$Text)
    [System.IO.File]::WriteAllText($Path, $Text + [Environment]::NewLine, (New-Object System.Text.UTF8Encoding $false))
}
function Add-FixtureText {
    param([string]$Path, [string]$Text)
    [System.IO.File]::AppendAllText($Path, $Text, (New-Object System.Text.UTF8Encoding $false))
}

function Assert-True {
    param([string]$TestName, [bool]$Condition)
    if ($Condition) {
        $script:passed++
        Write-Host "  PASS  $TestName" -ForegroundColor Green
    }
    else {
        $script:failed++
        $msg = "  FAIL  $TestName"
        $script:errors += $msg
        Write-Host $msg -ForegroundColor Red
    }
}

function Assert-Contains {
    param([string]$TestName, [string]$Haystack, [string]$Needle)
    if ($Haystack -like "*$Needle*") {
        $script:passed++
        Write-Host "  PASS  $TestName" -ForegroundColor Green
    }
    else {
        $script:failed++
        $msg = "  FAIL  $TestName — '$Needle' not found in output"
        $script:errors += $msg
        Write-Host $msg -ForegroundColor Red
    }
}

function Assert-Equal {
    param([string]$TestName, $Expected, $Actual)
    if ($Expected -eq $Actual) {
        $script:passed++
        Write-Host "  PASS  $TestName" -ForegroundColor Green
    }
    else {
        $script:failed++
        $msg = "  FAIL  $TestName — expected [$Expected] got [$Actual]"
        $script:errors += $msg
        Write-Host $msg -ForegroundColor Red
    }
}

# ── Sandbox setup ─────────────────────────────────────────────────────────────
#
# A sandbox is a temp dir wired as a real git repo, with core.hooksPath
# pointed at a copy of the real hooks/ folder so pre-commit genuinely runs —
# not a fake/stubbed hook. current/ exists so Get-PromptFolders resolves
# (Sync-Prompts.ps1 recreates it post-pull if git dropped it).
# No remote is configured; these tests stop before the pull/push step by
# construction (a guard failure returns early; a clean commit with no remote
# fails the pull with a controlled, asserted error rather than hanging).

function New-SyncSandbox {
    param([switch]$SkipGitignore)

    $base = Join-Path ([System.IO.Path]::GetTempPath()) ("test-sync-" + [System.Guid]::NewGuid().Guid.Substring(0, 8))
    New-Item -ItemType Directory -Path $base -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $base 'current') -Force | Out-Null

    $sandboxHooks = Join-Path $base 'hooks'
    New-Item -ItemType Directory -Path $sandboxHooks -Force | Out-Null
    Copy-Item -Path (Join-Path $realHooksDir 'pre-commit') -Destination $sandboxHooks -Force

    Push-Location $base
    try {
        $null = Invoke-P20TestGit init --quiet
        $null = Invoke-P20TestGit checkout -B main --quiet
        $null = Invoke-P20TestGit config user.email 'test@example.com'
        $null = Invoke-P20TestGit config user.name 'Sync Test'
        $null = Invoke-P20TestGit config commit.gpgsign false
        $null = Invoke-P20TestGit config core.hooksPath 'hooks'

        # The baseline commit always includes .gitignore, so it lands even in
        # the -SkipGitignore case -- otherwise the hook blocks the sandbox's own
        # setup commit and the test runs against a repo with zero commits, where
        # "no commit was created" passes trivially and proves nothing. Instead we
        # build a real repo first, then remove .gitignore below, which is the
        # scenario being modelled: an established repo whose .gitignore goes
        # missing.
        #
        # Scoped like the real repo's .gitignore (toolkit/*.log) -- a bare
        # "*.log" would also exclude the sandbox's own usage.log fixture,
        # which these tests stage deliberately.
        Set-Content -Path (Join-Path $base '.gitignore') -Value "toolkit/*.log`n" -Encoding UTF8
        Set-Content -Path (Join-Path $base '.gitkeep') -Value '' -Encoding UTF8
        $null = Invoke-P20TestGit add -A
        $null = Invoke-P20TestGit commit -m 'init' --quiet

        if ($SkipGitignore) {
            # Committed above, now deleted and the deletion committed with
            # --no-verify (the documented bypass) so the repo has real history
            # and a genuinely absent .gitignore before the test begins.
            Remove-Item -Path (Join-Path $base '.gitignore') -Force
            $null = Invoke-P20TestGit add -A
            $null = Invoke-P20TestGit commit -m 'remove gitignore' --quiet --no-verify
        }
    }
    finally {
        Pop-Location
    }

    $global:P20Config = @{ PromptsRoot = $base }
    return $base
}

function Remove-SyncSandbox {
    param([string]$Path)
    if ($Path -and (Test-Path $Path)) {
        Remove-Item -Path $Path -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Get-CommitSubjects {
    param([string]$Sandbox)
    Push-Location $Sandbox
    try {
        return @(git log --format='%s')
    }
    finally { Pop-Location }
}

function Get-SandboxStatus {
    param([string]$Sandbox)
    Push-Location $Sandbox
    try {
        return ((Invoke-P20TestGit status --porcelain).Lines | Out-String)
    }
    finally { Pop-Location }
}

function Get-StagedPaths {
    param([string]$Sandbox)
    Push-Location $Sandbox
    try {
        return @((Invoke-P20TestGit diff --cached --name-only).Out)
    }
    finally { Pop-Location }
}

function Invoke-Sync {
    # Runs the script and captures all streams as a single string.
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'Sandbox', Justification = 'The callers name the sandbox for the reader; Sync-Prompts finds it through $global:P20Config.PromptsRoot, which New-SyncSandbox sets.')]
    param([string]$Sandbox)
    $prevErr = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $global:LASTEXITCODE = 0
    try {
        $out = & $syncScript *>&1 | Out-String
        $script:syncExit = $LASTEXITCODE
    }
    finally {
        $ErrorActionPreference = $prevErr
    }
    return $out
}

Write-Host ""
Write-Host "═══════════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host "  Sync Script Tests (storeSync resolution, hook interaction)" -ForegroundColor Cyan
Write-Host "═══════════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host ""

if (-not $script:hasHooks) {
    Write-Host "  SKIP  hook-interaction tests -- no hooks/pre-commit in this package" -ForegroundColor Yellow
    Write-Host ""
}
else {

# ── Test 1: Clean dirty tree commits normally, hook passes ───────────────────

Write-Host "── Normal dirty tree — hook passes, commit succeeds ───" -ForegroundColor Cyan

$sandbox = New-SyncSandbox
try {
    Set-Content -Path (Join-Path $sandbox 'usage.log') -Value 'noop' -Encoding UTF8
    # No .gitignore match needed — usage.log is small and .gitignore is present.
    $beforeCommits = (Get-CommitSubjects $sandbox).Count

    $output = Invoke-Sync $sandbox
    $afterCommits = Get-CommitSubjects $sandbox

    Assert-Equal "One auto-commit created" 1 ($afterCommits.Count - $beforeCommits)
    Assert-Contains "Commit subject is auto-commit before sync" $afterCommits[0] 'auto-commit before sync'
    Assert-Contains "Output confirms commit before pull" $output 'Committed pending changes before pull'
}
finally { Remove-SyncSandbox $sandbox }

Write-Host ""

# ── Test 2: Missing .gitignore blocks auto-commit, tree left dirty ───────────

Write-Host "── Missing .gitignore — hook blocks, sync aborts clean ─" -ForegroundColor Cyan

$sandbox = New-SyncSandbox -SkipGitignore
try {
    Set-Content -Path (Join-Path $sandbox 'usage.log') -Value 'noop' -Encoding UTF8
    $beforeCommits = (Get-CommitSubjects $sandbox).Count

    $output = Invoke-Sync $sandbox
    $afterCommits = (Get-CommitSubjects $sandbox).Count
    $status = Get-SandboxStatus $sandbox

    Assert-True "Sandbox has real history to abort against" ($beforeCommits -gt 0)
    Assert-Equal "No commit created" 0 ($afterCommits - $beforeCommits)
    Assert-Contains "Output says nothing was synced, as a stated refusal" $output 'nothing was synced'
    Assert-Equal "and exits 2, not 0 (a blocked commit is not a sync)" 2 $script:syncExit
    Assert-Contains "Hook error surfaces in output" $output '.gitignore is missing'
    Assert-True "usage.log left dirty (unstaged), not committed" ($status -like '*usage.log*')
}
finally { Remove-SyncSandbox $sandbox }

Write-Host ""

# ── Test 3: Oversized dirty tree blocks auto-commit, working tree untouched ──

Write-Host "── Over guard limit — hook blocks, working tree intact ─" -ForegroundColor Cyan

$sandbox = New-SyncSandbox
try {
    $bulkDir = Join-Path $sandbox 'bulk'
    New-Item -ItemType Directory -Path $bulkDir -Force | Out-Null
    # 3001 files trips the hook's 3000-file guard without the multi-minute
    # per-file overhead seen creating ~3000 files on this filesystem — the
    # hook's own logic (git diff --cached --name-only | wc -l) is exercised
    # for real; only the fixture generation is kept cheap.
    1..3001 | ForEach-Object {
        [System.IO.File]::WriteAllText((Join-Path $bulkDir "f$_.txt"), '')
    }
    $beforeCommits = (Get-CommitSubjects $sandbox).Count

    $output = Invoke-Sync $sandbox
    $afterCommits = (Get-CommitSubjects $sandbox).Count
    $status = Get-SandboxStatus $sandbox

    Assert-Equal "No commit created" 0 ($afterCommits - $beforeCommits)
    Assert-Contains "Output says nothing was synced, as a stated refusal" $output 'nothing was synced'
    Assert-Equal "and exits 2, not 0 (a blocked commit is not a sync)" 2 $script:syncExit
    Assert-Contains "Hook error names the guard limit" $output 'guard limit'
    Assert-True "bulk/ files left dirty, not committed" ($status -like '*bulk*')
}
finally { Remove-SyncSandbox $sandbox }

Write-Host ""

# ── Test 4: Guard failure preserves work staged before sync ──────────────────
#
# The recovery path does `git add -A` then, on hook failure, `git reset` --
# which unstages everything, including whatever the user had staged deliberately
# before running Sync. It must restore that exact staging, and nothing more:
# the whole point of the abort is to leave the repo as it was found.

Write-Host "── Pre-staged work survives a guard-failure abort ─────" -ForegroundColor Cyan

$sandbox = New-SyncSandbox
try {
    # A modification and a deletion, both staged on purpose before sync runs.
    Set-Content -Path (Join-Path $sandbox 'staged.txt') -Value 'v1' -Encoding UTF8
    Set-Content -Path (Join-Path $sandbox 'doomed.txt') -Value 'bye' -Encoding UTF8
    Push-Location $sandbox
    try {
        $null = Invoke-P20TestGit add -A
        $null = Invoke-P20TestGit commit -m 'add fixtures' --quiet
        Set-Content -Path (Join-Path $sandbox 'staged.txt') -Value 'v2' -Encoding UTF8
        $null = Invoke-P20TestGit add staged.txt
        $null = Invoke-P20TestGit rm --quiet doomed.txt
    }
    finally { Pop-Location }

    $stagedBefore = Get-StagedPaths $sandbox

    # Trip the guard so the recovery path runs, with an unstaged file alongside
    # so the dirty check fires on more than the pre-staged set.
    $bulkDir = Join-Path $sandbox 'bulk'
    New-Item -ItemType Directory -Path $bulkDir -Force | Out-Null
    1..3001 | ForEach-Object {
        [System.IO.File]::WriteAllText((Join-Path $bulkDir "f$_.txt"), '')
    }

    $beforeCommits = (Get-CommitSubjects $sandbox).Count
    $output = Invoke-Sync $sandbox
    $afterCommits = (Get-CommitSubjects $sandbox).Count
    $stagedAfter = Get-StagedPaths $sandbox

    Assert-True "Fixture staging captured before sync" ($stagedBefore.Count -eq 2)
    Assert-Equal "No commit created" 0 ($afterCommits - $beforeCommits)
    Assert-Equal "Same number of files staged after abort" $stagedBefore.Count $stagedAfter.Count
    Assert-True "Staged modification restored" ($stagedAfter -contains 'staged.txt')
    Assert-True "Staged deletion restored" ($stagedAfter -contains 'doomed.txt')
    Assert-True "Runaway bulk/ files NOT left staged" (-not ($stagedAfter -like 'bulk/*'))
    Assert-Contains "Output reports the restore" $output 'previously staged file'
}
finally { Remove-SyncSandbox $sandbox }

Write-Host ""

}  # end of the hook-dependent half

# ── Test 5: The hub declares storeSync, and Sync pulls and pushes ────────────
#
# The only case here that runs the real module rather than a stubbed
# $global:P20Config, because the thing under test is where the switch comes
# from: hub.json says "git", no config.local.json says anything, and Sync has
# to agree. A bare repo plus two clones makes the pull and the push observable
# rather than inferred -- the other clone stands in for the other machine.

Write-Host "── The hub declares storeSync — real remote ───────────" -ForegroundColor Cyan

function New-RemoteSandbox {
    <# base/remote.git (bare), base/hub (the store), base/other (the other
       machine), base/pkg (enough of the package to import). #>
    param([string]$HubJson)

    $base = Join-Path ([System.IO.Path]::GetTempPath()) ("test-sync-remote-" + [System.Guid]::NewGuid().Guid.Substring(0, 8))
    New-Item -ItemType Directory -Path $base -Force | Out-Null
    $remote = Join-Path $base 'remote.git'
    $hub    = Join-Path $base 'hub'
    $other  = Join-Path $base 'other'
    $pkg    = Join-Path $base 'pkg'

    $null = Invoke-P20TestGit init --bare --quiet --initial-branch=main $remote
    # Cloning an empty bare repository prints 'You appear to have cloned an empty
    # repository' on stderr, which 5.1 turns into a terminating error under Stop;
    # --quiet does not silence it. Invoke-P20TestGit reads it as text.
    $null = Invoke-P20TestGit clone --quiet $remote $hub
    Set-RepoIdentity $hub

    # The hub's own declaration, and the card folders the active Space reads.
    Set-Content -Path (Join-Path $hub 'hub.json') -Value $HubJson -Encoding UTF8
    Set-Content -Path (Join-Path $hub '.gitignore') -Value "*.tmp`n" -Encoding UTF8
    New-Item -ItemType Directory -Path (Join-Path $hub 'test/current') -Force | Out-Null
    Set-Content -Path (Join-Path $hub 'test/current/.gitkeep') -Value '' -Encoding UTF8
    Push-Location $hub
    try {
        $null = Invoke-P20TestGit checkout -B main --quiet
        $null = Invoke-P20TestGit add -A
        $null = Invoke-P20TestGit commit -m 'hub' --quiet
        $null = Invoke-P20TestGit push --quiet --set-upstream origin main
    }
    finally { Pop-Location }

    $null = Invoke-P20TestGit clone --quiet $remote $other
    Set-RepoIdentity $other

    # Enough of the package to import: the module, its Scripts/ and the shipped
    # config. config.local.json is written per case by Invoke-SyncInModule.
    New-Item -ItemType Directory -Path $pkg -Force | Out-Null
    Copy-Item (Join-Path $pkgRoot 'utilities.psm1')      (Join-Path $pkg 'utilities.psm1')
    Copy-Item (Join-Path $pkgRoot 'Scripts')             (Join-Path $pkg 'Scripts') -Recurse
    Copy-Item (Join-Path $pkgRoot 'config.default.json') (Join-Path $pkg 'config.default.json')
    # consts.json travels with the module: utilities.psm1 dot-sources Scripts/Get-Consts.ps1
    # at import and the contract file has no default, so a package without it is not a package.
    Copy-Item (Join-Path $pkgRoot 'consts.json') (Join-Path $pkg 'consts.json')

    return @{ Base = $base; Remote = $remote; Hub = $hub; Other = $other; Pkg = $pkg }
}

function Set-RepoIdentity {
    param([string]$Repo)
    Push-Location $Repo
    try {
        $null = Invoke-P20TestGit config user.email 'test@example.com'
        $null = Invoke-P20TestGit config user.name 'Sync Test'
        $null = Invoke-P20TestGit config commit.gpgsign false
        $null = Invoke-P20TestGit config core.autocrlf false
    }
    finally { Pop-Location }
}

function Invoke-SyncInModule {
    <# Import the sandboxed module in a fresh child pwsh -- so StoreSync is
       resolved for real, from config + hub.json + whatever local config this
       case writes -- and run Sync-Prompts.ps1 against it. #>
    param($Sandbox, [string]$LocalJson, [string]$CallerPreference = 'SilentlyContinue')

    # The previous case's child pwsh, or a scanner reading what it just wrote, can still
    # hold the file for a moment; retry the write rather than ending the run on it.
    $localPath = Join-Path $Sandbox.Pkg 'config.local.json'
    for ($attempt = 1; $attempt -le 20; $attempt++) {
        try { Set-Content -Path $localPath -Value $LocalJson -Encoding UTF8; break }
        catch {
            if ($attempt -eq 20) { throw }
            Start-Sleep -Milliseconds 250
        }
    }
    $modulePath = Join-Path $Sandbox.Pkg 'utilities.psm1'
    $syncPath   = Join-Path $Sandbox.Pkg 'Scripts/Sync-Prompts.ps1'
    $command = @"
`$ErrorActionPreference = 'SilentlyContinue'
Remove-Item Env:PROMPTS_ROOT -ErrorAction SilentlyContinue
Import-Module '$modulePath' -Force -DisableNameChecking *>`$null
Write-Host "RESOLVED-STORESYNC=`$(`$global:P20Config.StoreSync)"
`$ErrorActionPreference = '$CallerPreference'
& '$syncPath' *>&1 | ForEach-Object { Write-Host `$_ }
"@
    return (pwsh -NoProfile -Command $command 2>&1 | Out-String)
}

function Invoke-SyncWrapperInModule {
    <# Same shape as Invoke-SyncInModule, but through the VERB
       (Sync-P20Prompts), not the raw script -- so a failed pull or push is
       read by Invoke-ToolkitScript, the one place the double-block bug (KVK7)
       could reappear: a script that exits non-zero without having called
       Write-CliError gets the wrapper's own generic "Error: exit code <n>"
       block printed on top of whatever the script already said. Also prints
       the process's own exit code, which the raw-script helper above has no
       reason to read. #>
    param($Sandbox, [string]$LocalJson)

    $localPath = Join-Path $Sandbox.Pkg 'config.local.json'
    for ($attempt = 1; $attempt -le 20; $attempt++) {
        try { Set-Content -Path $localPath -Value $LocalJson -Encoding UTF8; break }
        catch {
            if ($attempt -eq 20) { throw }
            Start-Sleep -Milliseconds 250
        }
    }
    $modulePath = Join-Path $Sandbox.Pkg 'utilities.psm1'
    $command = @"
`$ErrorActionPreference = 'SilentlyContinue'
Remove-Item Env:PROMPTS_ROOT -ErrorAction SilentlyContinue
Import-Module '$modulePath' -Force -DisableNameChecking *>`$null
Sync-P20Prompts *>&1 | ForEach-Object { Write-Host `$_ }
Write-Host "SYNC-EXITCODE=`$LASTEXITCODE"
"@
    return (pwsh -NoProfile -Command $command 2>&1 | Out-String)
}

function Convert-ToBase64Test { param([byte[]]$Bytes) return [System.Convert]::ToBase64String($Bytes) }

function Get-RemoteSubjects {
    param([string]$Remote)
    Push-Location $Remote
    try { return @((Invoke-P20TestGit log main --format='%s').Out) }
    finally { Pop-Location }
}

# The manifest is written in the OLD spelling on purpose: Sync migrates it to
# `spaces` once (stage 2) and commits, and what it declared must survive.
$hubJson = '{ "hub": 1, "storeSync": "git", "orgs": [ { "slug": "test", "name": "Test", "status": "local", "promptsFolder": "test" } ] }'
$rs = New-RemoteSandbox -HubJson $hubJson
try {
    # The other machine pushes something.
    Set-Content -Path (Join-Path $rs.Other 'from-the-other-machine.md') -Value 'hello' -Encoding UTF8
    Push-Location $rs.Other
    try {
        $null = Invoke-P20TestGit add -A
        $null = Invoke-P20TestGit commit -m 'card written on the other machine' --quiet
        $null = Invoke-P20TestGit push --quiet
    }
    finally { Pop-Location }

    # This machine has an uncommitted card of its own.
    Write-FixtureText (Join-Path $rs.Hub 'test/current/local-card.md') '# local'

    $output = Invoke-SyncInModule -Sandbox $rs -LocalJson "{ `"promptsRoot`": `"$($rs.Hub -replace '\\', '/')`" }"

    Assert-Contains "storeSync resolves to git from hub.json alone" $output 'RESOLVED-STORESYNC=git'
    Assert-Contains "Sync runs rather than refusing" $output 'Syncing prompts repo'
    Assert-Contains "and says it finished" $output 'Sync complete'
    Assert-True "the other machine's commit was pulled in" (Test-Path (Join-Path $rs.Hub 'from-the-other-machine.md'))
    $remoteSubjects = Get-RemoteSubjects $rs.Remote
    Assert-True "this machine's auto-commit reached the remote" (@($remoteSubjects | Where-Object { $_ -like '*auto-commit before sync*' }).Count -eq 1)
    Assert-True "and it carried the card with it" (((Invoke-P20TestGit -C $rs.Remote show 'main:test/current/local-card.md').Out) -join '' -like '*# local*')

    $manifestAfter = Get-Content (Join-Path $rs.Hub 'hub.json') -Raw | ConvertFrom-Json
    Assert-True "hub.json now says spaces" ($null -ne $manifestAfter.PSObject.Properties['spaces'])
    Assert-True "and no longer orgs" ($null -eq $manifestAfter.PSObject.Properties['orgs'])
    Assert-Equal "with the Space it declared intact" 'test' (@($manifestAfter.spaces)[0].slug)
    Assert-Equal "and the hub's storeSync intact" 'git' $manifestAfter.storeSync
    Assert-True "the new spelling reached the remote as its own commit" (@($remoteSubjects | Where-Object { $_ -like '*hub.json says spaces*' }).Count -eq 1)
    Assert-Contains "and Sync said so" $output 'hub.json now says spaces'

    # A caller holding 'Stop', a hub with nothing to commit: the status read is a
    # native call and must not throw before Sync can report. (On 5.1 this is the
    # throw; pwsh 7 reads it as text, so the 5.1 run in CI is what proves it.)
    $output = Invoke-SyncInModule -Sandbox $rs -LocalJson "{ `"promptsRoot`": `"$($rs.Hub -replace '\\', '/')`" }" -CallerPreference 'Stop'

    Assert-Contains "a Stop caller with a clean hub still syncs to the end" $output 'Sync complete'
    Assert-True "and nothing was committed, because there was nothing to commit" ($output -notmatch 'Committed pending changes')
    Assert-True "and no error escaped the status read" ($output -notmatch 'NativeCommandError|Error:|Exception')

    # Same hub, same declaration -- and a machine that must never push says so.
    $output = Invoke-SyncInModule -Sandbox $rs -LocalJson "{ `"promptsRoot`": `"$($rs.Hub -replace '\\', '/')`", `"storeSync`": `"none`" }"

    Assert-Contains "a local override beats the hub" $output 'RESOLVED-STORESYNC=none'
    Assert-Contains "and Sync refuses" $output 'Nothing to sync'
    Assert-Contains "naming the hub's hub.json as where the switch lives" $output "hub's hub.json"
    Assert-Contains "and config.local.json as the per-machine override" $output 'config.local.json'
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-SyncSandbox $rs.Base }

Write-Host ""

# ── Test 6: A failed pull states the refusal once (KVK7) ─────────────────────
#
# Through the WRAPPER (Sync-P20Prompts), not the raw script -- Test 5 above
# never exercises Invoke-ToolkitScript, so it could not have caught this. The
# old code left `git pull --rebase`'s failing exit code (128) as the script's
# own exit code with no Write-CliError call, so the guard read it as "a
# failure that said nothing" and printed its own generic "Error: exit code
# 128" block on top of Sync's Write-Warning -- two messages where AGENTS.md's
# refusal contract wants one. The fix calls Write-CliError and exits 2, so the
# guard logs the stated reason and prints nothing more.

Write-Host "── A failed pull states the refusal once ──────────────" -ForegroundColor Cyan

$hubJson6 = '{ "hub": 1, "storeSync": "git", "spaces": [ { "slug": "test", "name": "Test", "status": "local", "promptsFolder": "test" } ] }'
$rs6 = New-RemoteSandbox -HubJson $hubJson6
try {
    # Point origin at a path that is not a git repository at all, so
    # `git pull --rebase` fails fast (fatal, exit 128) with no network and no
    # race to arrange -- the repro's own wording: "whose remote cannot be
    # reached".
    Push-Location $rs6.Hub
    try { $null = Invoke-P20TestGit remote set-url origin (Join-Path $rs6.Base 'does-not-exist.git') }
    finally { Pop-Location }

    $output = Invoke-SyncWrapperInModule -Sandbox $rs6 -LocalJson "{ `"promptsRoot`": `"$($rs6.Hub -replace '\\', '/')`" }"

    Assert-Contains "Sync names the failed pull" $output "git pull --rebase failed in"
    Assert-Contains "and says nothing was synced" $output 'nothing was synced'
    Assert-Contains "and hints at the next step" $output 'Check the remote'
    Assert-True "and does not say it aborted a rebase it never started" ($output -notmatch 'rebase was aborted')
    Assert-Contains "exits 2, the stated-refusal code" $output 'SYNC-EXITCODE=2'
    Assert-True "exactly one Error: block" (@([regex]::Matches($output, 'Error:')).Count -eq 1)
    Assert-True "no generic exit-code block on top" ($output -notmatch 'Error: exit code \d+')
    Assert-True "and no Log -Errors hint from the generic block" ($output -notmatch 'Log -Errors')
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-SyncSandbox $rs6.Base }

Write-Host ""

# ── Test 7: A failed push states the refusal once (KVK7) ─────────────────────
#
# Same bug, the push side: `git push`'s own exit code, with no Write-CliError
# call, reached the guard as an unstated failure. Needs a remote that accepts
# a fetch (the pull step, with nothing to rebase) but rejects a push, so a
# read-only bare repo stands in for "push failed, pull already went through".
# chmod-based read-only is not reliable on Windows, so this half skips there --
# a skip is not a pass, and Test 6 above already proves the fix on every host.

Write-Host "── A failed push states the refusal once ──────────────" -ForegroundColor Cyan

$onWindowsForSync = ($PSVersionTable.PSEdition -eq 'Desktop') -or $IsWindows
if (-not (Get-Command chmod -ErrorAction SilentlyContinue) -or $onWindowsForSync) {
    Write-Host "  SKIP  failed-push case -- chmod read-only is not reliable on this host" -ForegroundColor Yellow
}
else {
    $hubJson7 = '{ "hub": 1, "storeSync": "git", "spaces": [ { "slug": "test", "name": "Test", "status": "local", "promptsFolder": "test" } ] }'
    $rs7 = New-RemoteSandbox -HubJson $hubJson7
    try {
        # A local change so pull --rebase has nothing to do (already up to
        # date) and the only thing left to fail is the push.
        Write-FixtureText (Join-Path $rs7.Hub 'test/current/local-card.md') '# local'
        Push-Location $rs7.Hub
        try {
            $null = Invoke-P20TestGit add -A
            $null = Invoke-P20TestGit commit -m 'local change before push' --quiet
        }
        finally { Pop-Location }

        & chmod -R a-w $rs7.Remote
        try {
            $output = Invoke-SyncWrapperInModule -Sandbox $rs7 -LocalJson "{ `"promptsRoot`": `"$($rs7.Hub -replace '\\', '/')`" }"
        }
        finally {
            & chmod -R u+w $rs7.Remote
        }

        Assert-Contains "the pull above went through" $output 'Syncing prompts repo'
        Assert-Contains "Sync names the failed push" $output "git push failed in"
        Assert-Contains "and says the pull went through but nothing was pushed" $output 'went through but nothing was pushed'
        Assert-Contains "and hints at checking the remote" $output 'Check the remote and your network'
        Assert-Contains "exits 2, the stated-refusal code" $output 'SYNC-EXITCODE=2'
        Assert-True "exactly one Error: block" (@([regex]::Matches($output, 'Error:')).Count -eq 1)
        Assert-True "no generic exit-code block on top" ($output -notmatch 'Error: exit code \d+')
        Assert-True "and no Log -Errors hint from the generic block" ($output -notmatch 'Log -Errors')
    }
    catch {
        Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
    }
    finally {
        & chmod -R u+w $rs7.Remote 2>$null
        Remove-SyncSandbox $rs7.Base
    }
}

Write-Host ""

# ── Test 8: One machine archives, the other creates, and Sync applies (#200) ─
#
# Two clones of one hub. The other machine archives the hub's only card in
# current/ (a move to archive/, as Archive commits it) and pushes; this machine
# has meanwhile created a new card in current/ from the same template, and runs
# Sync. With git's rename detection on, the rebase reads the move as current/
# being renamed to archive/ and the new card as one that should have followed
# it -- "CONFLICT (file location)" -- and Sync aborts with nothing synced,
# though the two files never touch. Sync's pull turns folder-rename detection
# off, so the rebase applies and both cards are where they belong. Through the verb in
# a fresh shell, so it is Sync as typed that is proved.

Write-Host "── An archive on one machine and a new card on the other ──" -ForegroundColor Cyan

function New-TemplateCard {
    # A card as NewPrompt would scaffold it: the shipped Task template with
    # its id, title and branch filled in.
    param([string]$Id, [string]$Title, [string]$Slug)
    $template = [System.IO.File]::ReadAllText((Join-Path $pkgRoot 'templates/Task.template.md'))
    return $template.Replace('{ID}', $Id).Replace('{Title}', $Title).Replace('{branch-name}', "user/$Id-$Slug").Replace('{cliPrefix}', 'tk')
}

$hubJson8 = '{ "hub": 1, "storeSync": "git", "spaces": [ { "slug": "test", "name": "Test", "status": "local", "promptsFolder": "test" } ] }'
$rs8 = New-RemoteSandbox -HubJson $hubJson8
try {
    $archivedName = 'Task-K7M2-fix-login.md'
    $createdName  = 'Task-P3Q9-add-search.md'

    # The hub as both machines have it: one card in current/, and nothing else
    # there -- the shape in which the move empties the folder.
    Push-Location $rs8.Other
    try {
        Write-FixtureText (Join-Path $rs8.Other "test/current/$archivedName") (New-TemplateCard 'K7M2' 'Fix login' 'fix-login')
        $null = Invoke-P20TestGit rm --quiet 'test/current/.gitkeep'
        $null = Invoke-P20TestGit add -A
        $null = Invoke-P20TestGit commit -m 'card in play' --quiet
        $null = Invoke-P20TestGit push --quiet
    }
    finally { Pop-Location }
    Push-Location $rs8.Hub
    try { $null = Invoke-P20TestGit pull --quiet }
    finally { Pop-Location }

    # The other machine archives it and pushes.
    Push-Location $rs8.Other
    try {
        New-Item -ItemType Directory -Path (Join-Path $rs8.Other 'test/archive') -Force | Out-Null
        $null = Invoke-P20TestGit mv "test/current/$archivedName" "test/archive/$archivedName"
        $null = Invoke-P20TestGit commit -m 'archive the card' --quiet
        $null = Invoke-P20TestGit push --quiet
    }
    finally { Pop-Location }

    # This machine has created a card of its own, from the same template.
    Write-FixtureText (Join-Path $rs8.Hub "test/current/$createdName") (New-TemplateCard 'P3Q9' 'Add search' 'add-search')

    $output = Invoke-SyncWrapperInModule -Sandbox $rs8 -LocalJson "{ `"promptsRoot`": `"$($rs8.Hub -replace '\\', '/')`" }"

    Assert-True "the rebase does not conflict" ($output -notmatch 'CONFLICT')
    Assert-True "and Sync does not abort" ($output -notmatch 'git pull --rebase failed')
    Assert-Contains "Sync says it finished" $output 'Sync complete'
    Assert-Contains "and exits 0" $output 'SYNC-EXITCODE=0'
    Assert-True "the archived card is in archive/ here" (Test-Path (Join-Path $rs8.Hub "test/archive/$archivedName"))
    Assert-True "and no longer in current/" (-not (Test-Path (Join-Path $rs8.Hub "test/current/$archivedName")))
    Assert-True "the new card stays in current/" (Test-Path (Join-Path $rs8.Hub "test/current/$createdName"))
    Assert-True "and was not carried into archive/" (-not (Test-Path (Join-Path $rs8.Hub "test/archive/$createdName")))
    $remoteFiles = @((Invoke-P20TestGit -C $rs8.Remote ls-tree -r --name-only main).Out)
    Assert-True "the remote has the archived card in archive/" ($remoteFiles -contains "test/archive/$archivedName")
    Assert-True "and the new card in current/" ($remoteFiles -contains "test/current/$createdName")
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-SyncSandbox $rs8.Base }

Write-Host ""

# ── Test 9: The same, while this machine edits the card being archived (#200) ─
#
# The daily shape: the other machine archives card X and appends a commit
# bullet to it in archive/, and pushes; this machine has meanwhile edited X in
# current/ AND created Y there, and Sync commits both as one commit. Turning
# off every rename (merge.renames=false) still conflicts here, and would make
# the edit a modify/delete against the archive if it did not. With only
# directory renames off, the rebase follows X's own move: the edit made here
# lands on X in archive/ beside the other machine's bullet, and Y stays in
# current/.

Write-Host "── An archive on one machine, an edit to it and a new card on the other ──" -ForegroundColor Cyan

$rs9 = New-RemoteSandbox -HubJson $hubJson8
try {
    $archivedName = 'Task-K7M2-fix-login.md'
    $createdName  = 'Task-P3Q9-add-search.md'
    $editLine     = 'Diagnosis written on this machine.'
    $bulletLine   = '- 80e2168 thread the fix'

    Push-Location $rs9.Other
    try {
        Write-FixtureText (Join-Path $rs9.Other "test/current/$archivedName") (New-TemplateCard 'K7M2' 'Fix login' 'fix-login')
        $null = Invoke-P20TestGit rm --quiet 'test/current/.gitkeep'
        $null = Invoke-P20TestGit add -A
        $null = Invoke-P20TestGit commit -m 'card in play' --quiet
        $null = Invoke-P20TestGit push --quiet
    }
    finally { Pop-Location }
    Push-Location $rs9.Hub
    try { $null = Invoke-P20TestGit pull --quiet }
    finally { Pop-Location }

    # The other machine archives it, threads a bullet onto it there, and pushes.
    Push-Location $rs9.Other
    try {
        New-Item -ItemType Directory -Path (Join-Path $rs9.Other 'test/archive') -Force | Out-Null
        $null = Invoke-P20TestGit mv "test/current/$archivedName" "test/archive/$archivedName"
        $moved = Join-Path $rs9.Other "test/archive/$archivedName"
        Add-FixtureText $moved "$bulletLine`n"
        $null = Invoke-P20TestGit add -A
        $null = Invoke-P20TestGit commit -m 'archive the card' --quiet
        $null = Invoke-P20TestGit push --quiet
    }
    finally { Pop-Location }

    # This machine edits the card near its top, far from the bullet at the
    # foot, and creates a card of its own.
    $here = Join-Path $rs9.Hub "test/current/$archivedName"
    $text = [System.IO.File]::ReadAllText($here)
    $firstBreak = $text.IndexOf("`n") + 1
    [System.IO.File]::WriteAllText($here, $text.Insert($firstBreak, "`n$editLine`n"), (New-Object System.Text.UTF8Encoding $false))
    Write-FixtureText (Join-Path $rs9.Hub "test/current/$createdName") (New-TemplateCard 'P3Q9' 'Add search' 'add-search')

    $output = Invoke-SyncWrapperInModule -Sandbox $rs9 -LocalJson "{ `"promptsRoot`": `"$($rs9.Hub -replace '\\', '/')`" }"

    Assert-True "the rebase does not conflict" ($output -notmatch 'CONFLICT')
    Assert-True "and Sync does not abort" ($output -notmatch 'git pull --rebase failed')
    Assert-Contains "and exits 0" $output 'SYNC-EXITCODE=0'
    $archivedHere = Join-Path $rs9.Hub "test/archive/$archivedName"
    Assert-True "the archived card is in archive/ here" (Test-Path $archivedHere)
    Assert-True "and no longer in current/" (-not (Test-Path (Join-Path $rs9.Hub "test/current/$archivedName")))
    $archivedText = if (Test-Path $archivedHere) { [System.IO.File]::ReadAllText($archivedHere) } else { '' }
    Assert-True "it carries the edit made on this machine" ($archivedText.Contains($editLine))
    Assert-True "and the bullet the other machine threaded" ($archivedText.Contains($bulletLine))
    Assert-True "the new card stays in current/" (Test-Path (Join-Path $rs9.Hub "test/current/$createdName"))
    Assert-True "and was not carried into archive/" (-not (Test-Path (Join-Path $rs9.Hub "test/archive/$createdName")))
    $remoteFiles = @((Invoke-P20TestGit -C $rs9.Remote ls-tree -r --name-only main).Out)
    Assert-True "the remote has the archived card in archive/" ($remoteFiles -contains "test/archive/$archivedName")
    Assert-True "and the new card in current/" ($remoteFiles -contains "test/current/$createdName")
    $remoteText = ((Invoke-P20TestGit -C $rs9.Remote show "main:test/archive/$archivedName").Out) -join "`n"
    Assert-True "and the remote's archived card carries the edit" ($remoteText.Contains($editLine))
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-SyncSandbox $rs9.Base }

Write-Host ""

# ── Test 10: A hub in the middle of a rebase, a merge or a cherry-pick ──────
#
# Sync stages everything, commits and pushes; in the middle of a conflict that
# would mark the conflict resolved, markers and all, and publish it. So each
# state is a stated refusal before anything is staged. The states are written
# where git keeps them (`rev-parse --git-path`), with a card changed so the old
# code would have committed it.

Write-Host "── A hub mid-rebase, mid-merge or mid-cherry-pick ─────" -ForegroundColor Cyan

foreach ($state in @(
        @{ Path = 'rebase-merge'; Dir = $true; Word = 'a rebase' },
        @{ Path = 'rebase-apply'; Dir = $true; Word = 'a rebase' },
        @{ Path = 'MERGE_HEAD'; Dir = $false; Word = 'a merge' },
        @{ Path = 'CHERRY_PICK_HEAD'; Dir = $false; Word = 'a cherry-pick' })) {
    $hubJson10 = '{ "hub": 1, "storeSync": "git", "spaces": [ { "slug": "test", "name": "Test", "status": "local", "promptsFolder": "test" } ] }'
    $rs10 = New-RemoteSandbox -HubJson $hubJson10
    try {
        $head = "$((Invoke-P20TestGit -C $rs10.Hub rev-parse HEAD).Out)".Trim()
        $at = "$((Invoke-P20TestGit -C $rs10.Hub rev-parse --git-path $state.Path).Out)".Trim()
        if (-not [System.IO.Path]::IsPathRooted($at)) { $at = Join-Path $rs10.Hub $at }
        if ($state.Dir) { New-Item -ItemType Directory -Path $at -Force | Out-Null }
        else { [System.IO.File]::WriteAllText($at, "$head`n") }
        New-Item -ItemType Directory -Path (Join-Path $rs10.Hub 'test/current') -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $rs10.Hub 'test/current/Task9PQR-in-conflict.prompt.md'), "<<<<<<< ours`nmine`n=======`ntheirs`n>>>>>>> theirs`n")

        $output = Invoke-SyncWrapperInModule -Sandbox $rs10 -LocalJson "{ `"promptsRoot`": `"$($rs10.Hub -replace '\\', '/')`" }"
        Assert-Contains "$($state.Path): Sync refuses, naming the state" $output "in the middle of $($state.Word), so nothing was synced"
        Assert-Contains "$($state.Path): exits 2" $output 'SYNC-EXITCODE=2'
        Assert-Equal "$($state.Path): no commit was made" $head "$((Invoke-P20TestGit -C $rs10.Hub rev-parse HEAD).Out)".Trim()
        Assert-Equal "$($state.Path): nothing was staged" 0 @((Invoke-P20TestGit -C $rs10.Hub diff --cached --name-only).Out).Count
        Assert-True "$($state.Path): the state is left as it was" (Test-Path -LiteralPath $at)
    }
    catch {
        Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
    }
    finally { Remove-SyncSandbox $rs10.Base }
}

# A refused `git commit` (here a hub's own pre-commit hook, which needs nothing
# from this package) is said as one, the hub left as it was.
$hubJson12 = '{ "hub": 1, "storeSync": "git", "spaces": [ { "slug": "test", "name": "Test", "status": "local", "promptsFolder": "test" } ] }'
$rs12 = New-RemoteSandbox -HubJson $hubJson12
try {
    $hooks12 = Join-Path $rs12.Base 'refusing-hooks'
    New-Item -ItemType Directory -Path $hooks12 -Force | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $hooks12 'pre-commit'), "#!/bin/sh`necho 'a check refused this commit' >&2`nexit 1`n")
    if (-not ($IsWindows -or $PSVersionTable.PSEdition -eq 'Desktop')) { & chmod +x (Join-Path $hooks12 'pre-commit') }
    $null = Invoke-P20TestGit -C $rs12.Hub config core.hooksPath ($hooks12 -replace '\\', '/')
    $head12 = "$((Invoke-P20TestGit -C $rs12.Hub rev-parse HEAD).Out)".Trim()
    New-Item -ItemType Directory -Path (Join-Path $rs12.Hub 'test/current') -Force | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $rs12.Hub 'test/current/Task3RTV-a-change.prompt.md'), "# Task 3RTV: A change`n")
    $output = Invoke-SyncWrapperInModule -Sandbox $rs12 -LocalJson "{ `"promptsRoot`": `"$($rs12.Hub -replace '\\', '/')`" }"
    Assert-Contains "a refused git commit is a stated refusal, with git's own line" $output "git commit failed, so nothing was synced: a check refused this commit"
    Assert-Contains "and exits 2, not 0" $output 'SYNC-EXITCODE=2'
    Assert-True "exactly one Error: block" (@([regex]::Matches($output, 'Error:')).Count -eq 1)
    Assert-Equal "no commit was made" $head12 "$((Invoke-P20TestGit -C $rs12.Hub rev-parse HEAD).Out)".Trim()
    Assert-Equal "and the change is left unstaged" 0 @((Invoke-P20TestGit -C $rs12.Hub diff --cached --name-only).Out).Count
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-SyncSandbox $rs12.Base }

# A failed `git add` (a lock git cannot take) is said as one, not read as synced.
$hubJson11 = '{ "hub": 1, "storeSync": "git", "spaces": [ { "slug": "test", "name": "Test", "status": "local", "promptsFolder": "test" } ] }'
$rs11 = New-RemoteSandbox -HubJson $hubJson11
try {
    $lock = "$((Invoke-P20TestGit -C $rs11.Hub rev-parse --git-path index.lock).Out)".Trim()
    if (-not [System.IO.Path]::IsPathRooted($lock)) { $lock = Join-Path $rs11.Hub $lock }
    New-Item -ItemType Directory -Path (Join-Path $rs11.Hub 'test/current') -Force | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $rs11.Hub 'test/current/Task7WXY-a-change.prompt.md'), "# Task 7WXY: A change`n")
    [System.IO.File]::WriteAllText($lock, '')
    $output = Invoke-SyncWrapperInModule -Sandbox $rs11 -LocalJson "{ `"promptsRoot`": `"$($rs11.Hub -replace '\\', '/')`" }"
    Assert-Contains "a failed git add is a stated refusal" $output 'git add failed, so nothing was synced'
    Assert-True "and names no hook, because git named none" ($output -notmatch '(?i)a hook refused')
    Assert-Contains "and exits 2" $output 'SYNC-EXITCODE=2'
    Assert-True "exactly one Error: block" (@([regex]::Matches($output, 'Error:')).Count -eq 1)
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally {
    if ($lock -and (Test-Path -LiteralPath $lock)) { Remove-Item -LiteralPath $lock -Force -ErrorAction SilentlyContinue }
    Remove-SyncSandbox $rs11.Base
}

# A writer killed between its write and its rename leaves a temp file beside its
# target. Sync commits the real change and leaves the temps out of the commit.
Write-Host "── A leftover writer temp file is not committed ───────" -ForegroundColor Cyan
$hubJson13 = '{ "hub": 1, "storeSync": "git", "spaces": [ { "slug": "test", "name": "Test", "status": "local", "promptsFolder": "test" } ] }'
$rs13 = New-RemoteSandbox -HubJson $hubJson13
try {
    $tempTop = Join-Path $rs13.Hub 'hub.json.1234.abcd.p20tmp'
    $tempNested = Join-Path $rs13.Hub 'test/x.p20tmp'
    $normal = Join-Path $rs13.Hub 'test/notes-p20tmp-draft.md'
    [System.IO.File]::WriteAllText($tempTop, "{}`n")
    [System.IO.File]::WriteAllText($tempNested, "x`n")
    [System.IO.File]::WriteAllText($normal, "kept`n")
    [System.IO.File]::WriteAllText((Join-Path $rs13.Hub 'test/current/Task4TMP-a-change.prompt.md'), "# Task 4TMP: A change`n")
    $output = Invoke-SyncWrapperInModule -Sandbox $rs13 -LocalJson "{ `"promptsRoot`": `"$($rs13.Hub -replace '\\', '/')`" }"
    Assert-Contains "Sync exits 0" $output 'SYNC-EXITCODE=0'
    $tracked13 = @((Invoke-P20TestGit -C $rs13.Hub ls-files).Out)
    $inCommit13 = @((Invoke-P20TestGit -C $rs13.Hub show --name-only --format= HEAD).Out)
    Assert-True "the change was committed" (@($tracked13 | Where-Object { $_ -like '*Task4TMP-a-change*' }).Count -eq 1)
    Assert-True "a file whose name only contains p20tmp is committed" (@($tracked13 | Where-Object { $_ -eq 'test/notes-p20tmp-draft.md' }).Count -eq 1)
    Assert-True "no temp file is tracked" (@($tracked13 | Where-Object { $_ -like '*.p20tmp' }).Count -eq 0)
    Assert-True "no temp file is in the commit" (@($inCommit13 | Where-Object { $_ -like '*.p20tmp' }).Count -eq 0)
    Assert-Equal "nothing is left staged" 0 @((Invoke-P20TestGit -C $rs13.Hub diff --cached --name-only).Out).Count
    Assert-True "the top-level temp is still on disk" (Test-Path -LiteralPath $tempTop)
    Assert-True "the nested temp is still on disk" (Test-Path -LiteralPath $tempNested)

    # Only temp files in the tree: nothing to commit, and not a failure.
    $head13 = "$((Invoke-P20TestGit -C $rs13.Hub rev-parse HEAD).Out)".Trim()
    $output = Invoke-SyncWrapperInModule -Sandbox $rs13 -LocalJson "{ `"promptsRoot`": `"$($rs13.Hub -replace '\\', '/')`" }"
    Assert-Contains "a hub with only temp files left syncs, exit 0" $output 'SYNC-EXITCODE=0'
    Assert-Equal "and makes no commit" $head13 "$((Invoke-P20TestGit -C $rs13.Hub rev-parse HEAD).Out)".Trim()
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-SyncSandbox $rs13.Base }

# A temp file git already TRACKS behaves like any tracked file: a deletion or an
# edit is committed, so the pull is never left facing unstaged changes.
foreach ($mode in @('deleted', 'modified')) {
    $rs14 = New-RemoteSandbox -HubJson $hubJson13
    try {
        $trackedTemp = Join-Path $rs14.Hub 'org.json.p20tmp'
        [System.IO.File]::WriteAllText($trackedTemp, "{}`n")
        $null = Invoke-P20TestGit -C $rs14.Hub add 'org.json.p20tmp'
        $null = Invoke-P20TestGit -C $rs14.Hub commit -m 'an old sync committed a temp' --quiet
        $null = Invoke-P20TestGit -C $rs14.Hub push --quiet
        if ($mode -eq 'deleted') { Remove-Item -LiteralPath $trackedTemp -Force }
        else { [System.IO.File]::WriteAllText($trackedTemp, "{ `"changed`": 1 }`n") }
        $output = Invoke-SyncWrapperInModule -Sandbox $rs14 -LocalJson "{ `"promptsRoot`": `"$($rs14.Hub -replace '\\', '/')`" }"
        Assert-Contains "tracked temp $mode`: Sync exits 0" $output 'SYNC-EXITCODE=0'
        Assert-True "tracked temp $mode`: the change was committed" (@((Invoke-P20TestGit -C $rs14.Hub show --name-only --format= HEAD).Out | Where-Object { $_ -eq 'org.json.p20tmp' }).Count -eq 1)
        Assert-Equal "tracked temp $mode`: the tree is clean" 0 @((Invoke-P20TestGit -C $rs14.Hub status --porcelain).Out).Count
    }
    catch {
        Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
    }
    finally { Remove-SyncSandbox $rs14.Base }
}

# The package-links refresh commits through the same staging: a card whose
# template link is stale is rewritten and that rewrite is committed.
$rs15 = New-RemoteSandbox -HubJson $hubJson13
try {
    Copy-Item (Join-Path $pkgRoot 'templates') (Join-Path $rs15.Pkg 'templates') -Recurse
    $cardPath = Join-Path $rs15.Hub 'test/current/Task-K7M2-fix-login.prompt.md'
    $stale = (New-TemplateCard 'K7M2' 'Fix login' 'fix-login') -replace '(?m)^> Template:.*$', '> Template: [Task.template.md](../../../nowhere/templates/Task.template.md)'
    if ($stale -notmatch '> Template: \[Task') { $stale = "> Template: [Task.template.md](../../../nowhere/templates/Task.template.md)`n" + $stale }
    Write-FixtureText $cardPath $stale
    $null = Invoke-P20TestGit -C $rs15.Hub add 'test/current/Task-K7M2-fix-login.prompt.md'
    $null = Invoke-P20TestGit -C $rs15.Hub commit -m 'card with a stale link' --quiet
    $null = Invoke-P20TestGit -C $rs15.Hub push --quiet
    $output = Invoke-SyncWrapperInModule -Sandbox $rs15 -LocalJson "{ `"promptsRoot`": `"$($rs15.Hub -replace '\\', '/')`" }"
    Assert-Contains "relink: Sync exits 0" $output 'SYNC-EXITCODE=0'
    Assert-Contains "relink: Sync says it refreshed the card" $output 'Refreshed package links in 1 card'
    $subjects15 = @((Invoke-P20TestGit -C $rs15.Hub log --format=%s).Out)
    Assert-True "relink: the refreshed links were committed" (@($subjects15 | Where-Object { $_ -like 'sync: refresh package links*' }).Count -eq 1)
    Assert-Equal "relink: the tree is clean" 0 @((Invoke-P20TestGit -C $rs15.Hub status --porcelain).Out).Count
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-SyncSandbox $rs15.Base }

Write-Host ""

# ── Test 16: a settings file Sync cannot update does not stop it (#1226) ────
#
# hub.json is spelled `orgs`, so Sync rewrites it after the pull -- and the writer
# can refuse (Windows: another program holds the file; here: made immutable, or held
# open on Windows). The pull is done, so Sync carries on: the card link repair, the
# push; then it says which file was not updated, last, and exits 2. A later Sync with
# the file writable updates it and exits 0.

Write-Host "── A settings file Sync cannot update (#1226) ─────────" -ForegroundColor Cyan

$onWin16 = ($PSVersionTable.PSEdition -eq 'Desktop') -or $IsWindows
$hold16 = $null
$release16 = $null
if ($onWin16) {
    $hold16 = { param($f) $script:stream16 = [System.IO.File]::Open($f, 'Open', 'Read', 'Read') }
    $release16 = { param($f) if ($script:stream16) { $script:stream16.Dispose(); $script:stream16 = $null } }
}
elseif (Get-Command chflags -ErrorAction SilentlyContinue) {
    $hold16 = { param($f) & chflags uchg $f }
    $release16 = { param($f) & chflags nouchg $f }
}
if (-not $hold16) {
    Write-Host '  SKIP  a settings file Sync cannot update -- needs chflags (macOS, BSD) or a Windows open handle' -ForegroundColor DarkYellow
}
else {
    $hubJson16 = '{ "hub": 1, "storeSync": "git", "orgs": [ { "slug": "test", "name": "Test", "status": "local", "promptsFolder": "test" } ] }'
    $rs16 = New-RemoteSandbox -HubJson $hubJson16
    $manifest16 = Join-Path $rs16.Hub 'hub.json'
    try {
        Copy-Item (Join-Path $pkgRoot 'templates') (Join-Path $rs16.Pkg 'templates') -Recurse
        $card16 = Join-Path $rs16.Hub 'test/current/Task-K7M2-fix-login.prompt.md'
        $stale16 = (New-TemplateCard 'K7M2' 'Fix login' 'fix-login') -replace '(?m)^> Template:.*$', '> Template: [Task.template.md](../../../nowhere/templates/Task.template.md)'
        if ($stale16 -notmatch '> Template: \[Task') { $stale16 = "> Template: [Task.template.md](../../../nowhere/templates/Task.template.md)`n" + $stale16 }
        Write-FixtureText $card16 $stale16
        $null = Invoke-P20TestGit -C $rs16.Hub add 'test/current/Task-K7M2-fix-login.prompt.md'
        $null = Invoke-P20TestGit -C $rs16.Hub commit -m 'card with a stale link' --quiet
        $before16 = [System.IO.File]::ReadAllBytes($manifest16)
        $local16 = "{ `"promptsRoot`": `"$($rs16.Hub -replace '\\', '/')`" }"
        & $hold16 $manifest16
        try { $output16 = Invoke-SyncWrapperInModule -Sandbox $rs16 -LocalJson $local16 }
        finally { & $release16 $manifest16 }

        Write-Host "  --- refusal output ---" -ForegroundColor DarkGray
        Write-Host ($output16.TrimEnd())
        Write-Host "  ----------------------" -ForegroundColor DarkGray
        $remote16 = Get-RemoteSubjects $rs16.Remote
        Assert-True "refused: the push happened (the remote has the commit)" (@($remote16 | Where-Object { $_ -like '*card with a stale link*' }).Count -eq 1)
        Assert-True "refused: the link repair still ran and was pushed" (@($remote16 | Where-Object { $_ -like 'sync: refresh package links*' }).Count -eq 1)
        Assert-Contains "refused: exit 2" $output16 'SYNC-EXITCODE=2'
        Assert-Contains "refused: the Error says the hub is synced and names the file" $output16 "Error: The hub is synced, but $manifest16 was not updated; the next Sync tries again. Could not write $manifest16 ("
        Assert-Contains "refused: and that the file is as it was" $output16 '); the file is as it was.'
        Assert-Contains "refused: the Hint is the writer's" $output16 'Hint:  Close the program that has it open, or check that its folder can be written, then run the same command again.'
        Assert-True "refused: the Error comes after the push line" ($output16.IndexOf('main -> main') -ge 0 -and $output16.IndexOf('main -> main') -lt $output16.IndexOf('Error:'))
        Assert-True "refused: one Error line" ([regex]::Matches($output16, '(?m)^Error:').Count -eq 1)
        Assert-True "refused: no Sync complete after it" ($output16 -notmatch 'Sync complete')
        Assert-True "refused: hub.json is byte-identical" ((Convert-ToBase64Test $before16) -eq (Convert-ToBase64Test ([System.IO.File]::ReadAllBytes($manifest16))))
        Assert-True "refused: no temp file left beside it" (@(Get-ChildItem -LiteralPath $rs16.Hub -Filter '*.p20tmp' -Force).Count -eq 0)
        $remoteManifest16 = ((Invoke-P20TestGit -C $rs16.Remote show 'main:hub.json').Out) -join ''
        Assert-True "refused: the hub.json that was pushed is as it was (still orgs, whole)" ($remoteManifest16 -match '"orgs"' -and ($remoteManifest16 | ConvertFrom-Json).storeSync -eq 'git')
        Assert-Contains "refused: the card's links were refreshed" $output16 'Refreshed package links in 1 card'

        # Next Sync, the file writable again.
        $output16b = Invoke-SyncWrapperInModule -Sandbox $rs16 -LocalJson $local16
        Assert-Contains "next Sync: exit 0" $output16b 'SYNC-EXITCODE=0'
        Assert-Contains "next Sync: says it finished" $output16b 'Sync complete'
        $after16 = Get-Content -LiteralPath $manifest16 -Raw | ConvertFrom-Json
        Assert-True "next Sync: hub.json now says spaces" ($null -ne $after16.PSObject.Properties['spaces'] -and $null -eq $after16.PSObject.Properties['orgs'])
        Assert-True "next Sync: and it was pushed" (@(Get-RemoteSubjects $rs16.Remote | Where-Object { $_ -like '*hub.json says spaces*' }).Count -eq 1)
    }
    catch {
        Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
    }
    finally {
        & $release16 $manifest16
        Remove-SyncSandbox $rs16.Base
    }
}

Write-Host ""

# ── Test 17: only the writer's refusal is collected (#1226) ────────────────
#
# The sandbox package is a copy, so a case patches ITS Scripts to inject a failure.
# (a) A failure that is not the writer's -- the spelling conversion throws -- is not
# swallowed: Sync stops at the generic failure and never says "The hub is synced".
# (b) The writer's "still no file" refusal (the target gone): Sync must not stage and
# push the deletion, and says the writer's sentence.

Write-Host "── Only the writer's refusal is collected (#1226) ─────" -ForegroundColor Cyan

$hubJson17 = '{ "hub": 1, "storeSync": "git", "orgs": [ { "slug": "test", "name": "Test", "status": "local", "promptsFolder": "test" } ] }'
$rs17 = New-RemoteSandbox -HubJson $hubJson17
try {
    $local17 = "{ `"promptsRoot`": `"$($rs17.Hub -replace '\\', '/')`" }"
    $resolve17 = Join-Path $rs17.Pkg 'Scripts/Resolve-HubConfig.ps1'
    $orig17 = [System.IO.File]::ReadAllText($resolve17)
    $patched17 = $orig17.Replace('    $spelled = ConvertTo-P20SpaceSpelling $data', "    `$spelled = ConvertTo-P20SpaceSpelling `$data`n    throw 'injected non-writer failure'")
    Assert-True "the injection point exists in the copied script" ($patched17 -ne $orig17)
    [System.IO.File]::WriteAllText($resolve17, $patched17)
    $output17 = Invoke-SyncWrapperInModule -Sandbox $rs17 -LocalJson $local17
    Assert-True "non-writer failure: no 'The hub is synced' line" ($output17 -notmatch 'The hub is synced')
    Assert-Contains "non-writer failure: it still fails, with its own words" $output17 'injected non-writer failure'
    Assert-True "non-writer failure: not exit 0" ($output17 -notmatch 'SYNC-EXITCODE=0')
    Assert-True "non-writer failure: no Sync complete" ($output17 -notmatch 'Sync complete')
    [System.IO.File]::WriteAllText($resolve17, $orig17)

    $write17 = Join-Path $rs17.Pkg 'Scripts/Write-ConfigJson.ps1'
    $origW17 = [System.IO.File]::ReadAllText($write17)
    $patchedW17 = $origW17.Replace('    $text = (ConvertTo-P20ConfigJson $Value) + "`n"', "    Remove-Item -LiteralPath `$Path -Force`n    throw (Get-P20WriteFailureSentence -Path `$Path -Reason 'injected' -Existed `$false)`n    `$text = (ConvertTo-P20ConfigJson `$Value) + `"``n`"")
    Assert-True "the writer's injection point exists in the copied script" ($patchedW17 -ne $origW17)
    [System.IO.File]::WriteAllText($write17, $patchedW17)
    $before17 = @((Get-RemoteSubjects $rs17.Remote)).Count
    $output17b = Invoke-SyncWrapperInModule -Sandbox $rs17 -LocalJson $local17
    Write-Host "  --- gone-file output ---" -ForegroundColor DarkGray
    Write-Host ($output17b.TrimEnd())
    Write-Host "  ------------------------" -ForegroundColor DarkGray
    Assert-Contains "file gone: exit 2" $output17b 'SYNC-EXITCODE=2'
    Assert-Contains "file gone: the writer's sentence" $output17b 'there is still no file.'
    Assert-True "file gone: nothing was pushed" (@((Get-RemoteSubjects $rs17.Remote)).Count -eq $before17)
    Assert-True "file gone: no push line" ($output17b -notmatch 'main -> main')
    Assert-Contains "file gone: the words" $output17b 'Sync stopped before committing or pushing, so your other machines still have hub.json.'
    Assert-Contains "file gone: the hint" $output17b 'Hint:  Run git checkout -- hub.json in the hub, then run Sync again.'
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-SyncSandbox $rs17.Base }

Write-Host ""

# ── Test 18: Under a test run, Sync will not act on the package's own checkout ─
#
# The runner hands every suite a scratch hub, and this is the net under it: with
# the run marker set, a hub inside a Toolkit checkout (a git root with the module
# manifest), the running package's own git root, or a folder with no work tree
# (a .git folder) is refused before any git command, so a stray suite cannot
# commit a developer's pending work and push it. A scratch hub, and a hub that
# merely contains a checkout as a subfolder, still sync; without the marker the
# guard does not fire. The "package" is a scratch repository that
# holds its own copy of Scripts/, so the checkout under test is never touched.

Write-Host "── The test-run guard: the package's own checkout ─────" -ForegroundColor Cyan

function Invoke-SyncRawChild {
    <# Run a Sync-Prompts.ps1 in a fresh child pwsh with $global:P20Config
       pointed at a hub, the run marker set or not, and report the exit code. #>
    param([string]$ScriptPath, [string]$Hub, [bool]$Marker)
    $markerName = (Get-Content -LiteralPath (Join-Path $pkgRoot 'consts.json') -Raw -Encoding UTF8 | ConvertFrom-Json).env.testRunMarker
    $setMarker = if ($Marker) { "`$env:$markerName = '1'" } else { "Remove-Item Env:$markerName -ErrorAction SilentlyContinue" }
    $command = @"
`$ErrorActionPreference = 'Continue'
Remove-Item Env:PROMPTS_ROOT -ErrorAction SilentlyContinue
$setMarker
`$global:P20Config = @{ PromptsRoot = '$($Hub -replace "'", "''")'; StoreSync = 'git' }
& '$($ScriptPath -replace "'", "''")' *>&1 | ForEach-Object { Write-Host `$_ }
Write-Host "SYNC-EXITCODE=`$LASTEXITCODE"
"@
    return (Invoke-P20TestHost -Command $command | Out-String)
}

$base16 = Join-Path ([System.IO.Path]::GetTempPath()) ("test-sync-guard-" + [System.Guid]::NewGuid().Guid.Substring(0, 8))
try {
    # The scratch "package": a git repo holding its own Scripts/ and consts.json.
    $pkg16 = Join-Path $base16 'pkg'
    New-Item -ItemType Directory -Path $pkg16 -Force | Out-Null
    Copy-Item (Join-Path $pkgRoot 'Scripts') (Join-Path $pkg16 'Scripts') -Recurse
    Copy-Item (Join-Path $pkgRoot 'consts.json') (Join-Path $pkg16 'consts.json')
    $null = Invoke-P20TestGit -C $pkg16 init --quiet
    $null = Invoke-P20TestGit -C $pkg16 checkout -B main --quiet
    Set-RepoIdentity $pkg16
    $null = Invoke-P20TestGit -C $pkg16 add -A
    $null = Invoke-P20TestGit -C $pkg16 commit -m 'package' --quiet
    $head16 = "$((Invoke-P20TestGit -C $pkg16 rev-parse HEAD).Out)".Trim()
    [System.IO.File]::WriteAllText((Join-Path $pkg16 'pending.txt'), "pending work`n")
    $scriptIn16 = Join-Path $pkg16 'Scripts/Sync-Prompts.ps1'

    $output = Invoke-SyncRawChild -ScriptPath $scriptIn16 -Hub $pkg16 -Marker $true
    Assert-Contains "marker set, hub is the package root: Sync refuses, naming the folder" $output "Sync will not run on the Toolkit's own checkout during a test run"
    Assert-Contains "and says what to do" $output 'Set PROMPTS_ROOT to a scratch hub before importing the module.'
    Assert-Contains "and exits 2" $output 'SYNC-EXITCODE=2'
    Assert-True "and the error is said exactly once" (@([regex]::Matches($output, 'Error:')).Count -eq 1)
    Assert-Equal "nothing was committed" $head16 "$((Invoke-P20TestGit -C $pkg16 rev-parse HEAD).Out)".Trim()
    Assert-True "and the pending work is still pending, unstaged" (@((Invoke-P20TestGit -C $pkg16 status --porcelain).Out) -contains '?? pending.txt')

    # Without the marker the guard is not in play: Sync goes on to commit.
    $output = Invoke-SyncRawChild -ScriptPath $scriptIn16 -Hub $pkg16 -Marker $false
    Assert-True "no marker: the guard does not fire" ($output -notmatch "own checkout during a test run")
    Assert-True "no marker: Sync commits as it always did" (@((Invoke-P20TestGit -C $pkg16 log --format=%s).Out) -contains 'auto-commit before sync')

    # The incident's shape: a scratch package copy that is NOT a git repository, and a hub
    # that is a fake checkout (a repository holding the module manifest), for the
    # root and for a subfolder of it. Both refuse, and nothing is committed.
    $pkgCopy16 = Join-Path $base16 'pkgcopy'
    New-Item -ItemType Directory -Path $pkgCopy16 -Force | Out-Null
    Copy-Item (Join-Path $pkgRoot 'Scripts') (Join-Path $pkgCopy16 'Scripts') -Recurse
    Copy-Item (Join-Path $pkgRoot 'consts.json') (Join-Path $pkgCopy16 'consts.json')
    $fake16 = Join-Path $base16 'fakecheckout'
    New-Item -ItemType Directory -Path (Join-Path $fake16 'Prompt20Toolkit') -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $fake16 'sub/hub') -Force | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $fake16 'Prompt20Toolkit/Prompt20Toolkit.psd1'), "@{}`n")
    [System.IO.File]::WriteAllText((Join-Path $fake16 'sub/hub/keep.txt'), "x`n")
    $null = Invoke-P20TestGit -C $fake16 init --quiet
    $null = Invoke-P20TestGit -C $fake16 checkout -B main --quiet
    Set-RepoIdentity $fake16
    $null = Invoke-P20TestGit -C $fake16 add -A
    $null = Invoke-P20TestGit -C $fake16 commit -m 'checkout' --quiet
    $fakeHead16 = "$((Invoke-P20TestGit -C $fake16 rev-parse HEAD).Out)".Trim()
    [System.IO.File]::WriteAllText((Join-Path $fake16 'pending.txt'), "pending work`n")
    foreach ($case in @(@{ Name = 'a fake checkout'; Hub = $fake16 }, @{ Name = 'a subfolder of a fake checkout'; Hub = (Join-Path $fake16 'sub/hub') })) {
        $output = Invoke-SyncRawChild -ScriptPath (Join-Path $pkgCopy16 'Scripts/Sync-Prompts.ps1') -Hub $case.Hub -Marker $true
        Assert-Contains "scratch package copy, hub is $($case.Name): Sync refuses" $output "Sync will not run on the Toolkit's own checkout during a test run"
        Assert-Contains "$($case.Name): exits 2" $output 'SYNC-EXITCODE=2'
        Assert-True "$($case.Name): the error is said exactly once" (@([regex]::Matches($output, 'Error:')).Count -eq 1)
        Assert-Equal "$($case.Name): nothing was committed" $fakeHead16 "$((Invoke-P20TestGit -C $fake16 rev-parse HEAD).Out)".Trim()
        Assert-True "$($case.Name): the pending file is still uncommitted" (@((Invoke-P20TestGit -C $fake16 status --porcelain).Out) -contains '?? pending.txt')
    }

    # A hub that is the .git folder of a fake checkout: git has no work tree
    # there, so the answer is empty and the hub is refused, nothing written.
    $gitHub16 = Join-Path $fake16 '.git'
    $output = Invoke-SyncRawChild -ScriptPath (Join-Path $pkgCopy16 'Scripts/Sync-Prompts.ps1') -Hub $gitHub16 -Marker $true
    Assert-Contains "a hub that is a checkout's .git folder: Sync refuses" $output "Sync will not run on the Toolkit's own checkout during a test run"
    Assert-Contains "and exits 2" $output 'SYNC-EXITCODE=2'
    Assert-Equal "and nothing was committed" $fakeHead16 "$((Invoke-P20TestGit -C $fake16 rev-parse HEAD).Out)".Trim()

    # A hub that CONTAINS a checkout as a plain subfolder is not a checkout: its git
    # root is the hub, which has no manifest at its root, so it still syncs.
    $outer16 = Join-Path $base16 'outerhub'
    New-Item -ItemType Directory -Path (Join-Path $outer16 'toolkit/Prompt20Toolkit') -Force | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $outer16 'toolkit/Prompt20Toolkit/Prompt20Toolkit.psd1'), "@{}`n")
    $null = Invoke-P20TestGit -C $outer16 init --quiet
    $null = Invoke-P20TestGit -C $outer16 checkout -B main --quiet
    Set-RepoIdentity $outer16
    $null = Invoke-P20TestGit -C $outer16 add -A
    $null = Invoke-P20TestGit -C $outer16 commit -m 'hub' --quiet
    [System.IO.File]::WriteAllText((Join-Path $outer16 'note.txt'), "a note`n")
    $output = Invoke-SyncRawChild -ScriptPath (Join-Path $pkgCopy16 'Scripts/Sync-Prompts.ps1') -Hub $outer16 -Marker $true
    Assert-True "marker set, a hub containing a checkout as a subfolder: the guard does not fire" ($output -notmatch "own checkout during a test run")
    Assert-True "and Sync commits that hub's pending work" (@((Invoke-P20TestGit -C $outer16 log --format=%s).Out) -contains 'auto-commit before sync')

    # A scratch hub that is a repository of its own still syncs under the marker.
    $hub16 = Join-Path $base16 'hub'
    New-Item -ItemType Directory -Path (Join-Path $hub16 'current') -Force | Out-Null
    $null = Invoke-P20TestGit -C $hub16 init --quiet
    $null = Invoke-P20TestGit -C $hub16 checkout -B main --quiet
    Set-RepoIdentity $hub16
    [System.IO.File]::WriteAllText((Join-Path $hub16 'current/.gitkeep'), '')
    $null = Invoke-P20TestGit -C $hub16 add -A
    $null = Invoke-P20TestGit -C $hub16 commit -m 'hub' --quiet
    [System.IO.File]::WriteAllText((Join-Path $hub16 'note.txt'), "a note`n")
    $output = Invoke-SyncRawChild -ScriptPath $scriptIn16 -Hub $hub16 -Marker $true
    Assert-True "marker set, scratch hub: the guard does not fire" ($output -notmatch "own checkout during a test run")
    Assert-True "and Sync commits the scratch hub's pending work" (@((Invoke-P20TestGit -C $hub16 log --format=%s).Out) -contains 'auto-commit before sync')
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-SyncSandbox $base16 }

Write-Host ""

# ── Summary ──────────────────────────────────────────────────────────────────

Write-Host "═══════════════════════════════════════════════════════" -ForegroundColor Cyan
$total = $script:passed + $script:failed
Write-Host "  Results: $($script:passed)/$total passed" -ForegroundColor $(if ($script:failed -eq 0) { 'Green' } else { 'Red' })
if ($script:errors.Count -gt 0) {
    Write-Host ""
    Write-Host "  Failures:" -ForegroundColor Red
    foreach ($e in $script:errors) { Write-Host $e -ForegroundColor Red }
}
Write-Host "═══════════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host ""

if ($script:failed -gt 0) { exit 1 }
exit 0
