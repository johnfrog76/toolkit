<#
.SYNOPSIS
    Tests for Move-PromptToArchive.ps1 — round-history logic, partial matching,
    help output, and ambiguous-match handling.
.DESCRIPTION
    Each test creates an isolated temp directory containing current/ and
    archive/ subfolders plus a fresh git repo, stubs $global:P20Config
    and Get-PromptFolders to point at it, and exercises the script end-to-end.

    Run:  pwsh -File toolkit/Tests/Test-Archive.ps1
    Or:   {cliPrefix}TestToolkit -Archive
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Get-TestHost.ps1')

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
# Package root is the parent of Tests/, from this file's own location:
# works wherever the package sits and needs no repo around it.
$pkgRoot  = Split-Path $scriptDir -Parent

$archiveScript = Join-Path $pkgRoot 'Scripts/Move-PromptToArchive.ps1'
if (-not (Test-Path $archiveScript)) {
    Write-Error "Move-PromptToArchive.ps1 not found at $archiveScript"
    return
}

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
    # Literal, not -like: a needle with [ ] in it is a wildcard class to -like,
    # so '[=] Already archived' could never match itself.
    if ($Haystack.Contains($Needle)) {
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
# A sandbox is a temp dir with current/ and archive/ subdirs and a fresh
# git repo. $global:P20Config and Get-PromptFolders are stubbed to
# point at it, mirroring how utilities.psm1 wires real runs.

function New-ArchiveSandbox {
    $base = Join-Path ([System.IO.Path]::GetTempPath()) ("test-archive-" + [System.Guid]::NewGuid().Guid.Substring(0, 8))
    New-Item -ItemType Directory -Path $base -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $base 'current') -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $base 'archive') -Force | Out-Null

    Push-Location $base
    try {
        $null = Invoke-P20TestGit init --quiet
        $null = Invoke-P20TestGit checkout -B main --quiet
        $null = Invoke-P20TestGit config user.email 'test@example.com'
        $null = Invoke-P20TestGit config user.name 'Archive Test'
        $null = Invoke-P20TestGit config commit.gpgsign false
        $null = Invoke-P20TestGit config core.autocrlf false
        Set-Content -Path (Join-Path $base '.gitkeep') -Value '' -Encoding UTF8
        $null = Invoke-P20TestGit add .gitkeep
        $null = Invoke-P20TestGit commit -m 'init' --quiet
    }
    finally {
        Pop-Location
    }

    $global:P20Config = @{ PromptsRoot = $base; StoreSync = 'git' }
    return $base
}

function Remove-ArchiveSandbox {
    param([string]$Path)
    if ($Path -and (Test-Path $Path)) {
        Remove-Item -Path $Path -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Add-CurrentFile {
    param([string]$Sandbox, [string]$Name, [string]$Content = '')
    $path = Join-Path (Join-Path $Sandbox 'current') $Name
    if (-not $Content) { $Content = "# $Name`n" }
    Write-FixtureText $path $Content
}

function Add-ArchiveFile {
    param([string]$Sandbox, [string]$Name, [string]$Content = '')
    $path = Join-Path (Join-Path $Sandbox 'archive') $Name
    if (-not $Content) { $Content = "# $Name`n" }
    Write-FixtureText $path $Content
}

function Save-SandboxState {
    param([string]$Sandbox, [string]$Message = 'seed')
    Push-Location $Sandbox
    try {
        $null = Invoke-P20TestGit add .
        $null = Invoke-P20TestGit commit -m $Message --quiet
    }
    finally { Pop-Location }
}

function Get-CommitSubjects {
    param([string]$Sandbox)
    Push-Location $Sandbox
    try {
        return @(git log --format='%s')
    }
    finally { Pop-Location }
}

# Out-String lays text out at the host's width unless told otherwise, and a
# refusal sentence longer than that can come back split across lines, so a
# phrase the assertions look for is no longer one substring. Wide enough for
# any line the script prints.
$captureWidth = 4096

function Invoke-Archive {
    # Runs the script and captures all streams as a single string.
    # Returns the captured output; callers inspect it for warnings/errors.
    # The exit code the script left behind is parked in $script:LastArchiveExit,
    # because "did it refuse?" is now a question about the code as well as the
    # text -- see the refusal contract in AGENTS.md.
    param([hashtable]$BoundArgs)
    $prevErr = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $global:LASTEXITCODE = 0
        $out = & $archiveScript @BoundArgs *>&1 | Out-String -Width $captureWidth
        $script:LastArchiveExit = $LASTEXITCODE
    }
    finally {
        $ErrorActionPreference = $prevErr
    }
    return $out
}

function Invoke-ArchiveCapture {
    # Like Invoke-Archive, but keeps the stream OBJECTS so a caller can tell an
    # ErrorRecord from an ordinary line. Needed for the first-archive case: the
    # command used to write a red Get-ChildItem error and then succeed, which
    # every string-matching assertion in this file passed straight over.
    param([hashtable]$BoundArgs)
    $prevErr = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $records = @(& $archiveScript @BoundArgs *>&1)
    }
    finally {
        $ErrorActionPreference = $prevErr
    }
    return [pscustomobject]@{
        Text   = ($records | Out-String -Width $captureWidth)
        Errors = @($records | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })
    }
}

# Stub Get-PromptFolders to read from the current $global:P20Config.
# Mirrors utilities.psm1 behavior when PromptsFolder is unset.
function global:Get-PromptFolders {
    $root = $global:P20Config.PromptsRoot
    @{
        Current = Join-Path $root 'current'
        Archive = Join-Path $root 'archive'
    }
}

Write-Host ""
Write-Host "═══════════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host "  Archive Script Tests" -ForegroundColor Cyan
Write-Host "═══════════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host ""

# ── Test 1: -Help output ─────────────────────────────────────────────────────

Write-Host "── -Help output ───────────────────────────────────────" -ForegroundColor Cyan

$sandbox = New-ArchiveSandbox
try {
    $output = Invoke-Archive @{ Help = $true }
    Assert-Contains "-Help mentions ROUND HISTORY" $output 'ROUND HISTORY'
    Assert-Contains "-Help mentions -rN" $output '-rN'
    Assert-Contains "-Help mentions -WhatIf" $output '-WhatIf'
    Assert-Contains "-Help mentions USAGE" $output 'USAGE'
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-ArchiveSandbox $sandbox }

Write-Host ""

# ── Test 2: First archive — plain move, no suffix ────────────────────────────

Write-Host "── First archive (no round suffix) ────────────────────" -ForegroundColor Cyan

$sandbox = New-ArchiveSandbox
try {
    Add-CurrentFile $sandbox 'US-100-feature.prompt.md'
    Save-SandboxState $sandbox

    $beforeCommits = (Get-CommitSubjects $sandbox).Count
    $null = Invoke-Archive @{ File = 'US-100-feature.prompt.md' }
    $afterCommits = Get-CommitSubjects $sandbox

    Assert-True "Source file removed from current/" (-not (Test-Path (Join-Path $sandbox 'current/US-100-feature.prompt.md')))
    Assert-True "Destination file in archive/ with original name" (Test-Path (Join-Path $sandbox 'archive/US-100-feature.prompt.md'))
    Assert-True "Archived file has no -rN suffix" (-not (Test-Path (Join-Path $sandbox 'archive/US-100-feature-r1.prompt.md')))
    Assert-Equal "One new commit created" 1 ($afterCommits.Count - $beforeCommits)
    Assert-Contains "Commit subject mentions archive move" $afterCommits[0] 'archive: move'
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-ArchiveSandbox $sandbox }

Write-Host ""

# ── Test 3: Second archive — rename prior to -r1, archive incoming as -r2 ────

Write-Host "── Second archive (round history kicks in) ────────────" -ForegroundColor Cyan

$sandbox = New-ArchiveSandbox
try {
    Add-ArchiveFile $sandbox 'US-200-feature.prompt.md' '# first round'
    Add-CurrentFile $sandbox 'US-200-feature.prompt.md' '# second round'
    Save-SandboxState $sandbox

    $beforeCommits = (Get-CommitSubjects $sandbox).Count
    $null = Invoke-Archive @{ File = 'US-200-feature.prompt.md' }
    $afterSubjects = Get-CommitSubjects $sandbox

    Assert-True "Prior archive renamed to -r1" (Test-Path (Join-Path $sandbox 'archive/US-200-feature-r1.prompt.md'))
    Assert-True "Incoming archived as -r2" (Test-Path (Join-Path $sandbox 'archive/US-200-feature-r2.prompt.md'))
    Assert-True "Original plain archive no longer present" (-not (Test-Path (Join-Path $sandbox 'archive/US-200-feature.prompt.md')))
    Assert-True "Source removed from current/" (-not (Test-Path (Join-Path $sandbox 'current/US-200-feature.prompt.md')))
    Assert-Equal "Two new commits created (rename + move)" 2 ($afterSubjects.Count - $beforeCommits)
    Assert-Contains "Rename commit subject mentions round history" ($afterSubjects -join "`n") 'round history'

    # Verify content was preserved across the rename
    $r1Content = Get-Content (Join-Path $sandbox 'archive/US-200-feature-r1.prompt.md') -Raw
    $r2Content = Get-Content (Join-Path $sandbox 'archive/US-200-feature-r2.prompt.md') -Raw
    Assert-Contains "r1 retains original first-round content" $r1Content 'first round'
    Assert-Contains "r2 contains the incoming second-round content" $r2Content 'second round'
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-ArchiveSandbox $sandbox }

Write-Host ""

# ── Test 4: Third archive — highest existing round detected, next is -r3 ─────

Write-Host "── Third archive (next round = -r3) ───────────────────" -ForegroundColor Cyan

$sandbox = New-ArchiveSandbox
try {
    Add-ArchiveFile $sandbox 'US-300-feature-r1.prompt.md'
    Add-ArchiveFile $sandbox 'US-300-feature-r2.prompt.md'
    Add-CurrentFile $sandbox 'US-300-feature.prompt.md' '# round three'
    Save-SandboxState $sandbox

    $null = Invoke-Archive @{ File = 'US-300-feature.prompt.md' }

    Assert-True "Existing -r1 preserved" (Test-Path (Join-Path $sandbox 'archive/US-300-feature-r1.prompt.md'))
    Assert-True "Existing -r2 preserved" (Test-Path (Join-Path $sandbox 'archive/US-300-feature-r2.prompt.md'))
    Assert-True "Incoming archived as -r3" (Test-Path (Join-Path $sandbox 'archive/US-300-feature-r3.prompt.md'))
    Assert-True "No plain (no-suffix) archive created" (-not (Test-Path (Join-Path $sandbox 'archive/US-300-feature.prompt.md')))
    Assert-True "Source removed from current/" (-not (Test-Path (Join-Path $sandbox 'current/US-300-feature.prompt.md')))
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-ArchiveSandbox $sandbox }

Write-Host ""

# ── Test 4b: A reopened card whose title changed is still the same card ─────
# Rounds follow the card ID, not the file name: the earlier round keeps its own
# slug as -r1, the new one is -r2 under its slug.
#

Write-Host "── A changed title is still the same card (rounds by id) ─" -ForegroundColor Cyan

$sandbox = New-ArchiveSandbox
try {
    Add-ArchiveFile $sandbox 'Task400-the-old-title.prompt.md' '# first round'
    Add-CurrentFile $sandbox 'Task400-a-better-title.prompt.md' '# second round'
    Add-ArchiveFile $sandbox '4001-not-this-card.prompt.md' '# a different card'
    Save-SandboxState $sandbox

    $null = Invoke-Archive @{ File = 'Task400-a-better-title.prompt.md' }

    Assert-True "The earlier round keeps its own title, as -r1" (Test-Path (Join-Path $sandbox 'archive/Task400-the-old-title-r1.prompt.md'))
    Assert-True "The new round is -r2 under its own title" (Test-Path (Join-Path $sandbox 'archive/Task400-a-better-title-r2.prompt.md'))
    Assert-True "No plain archive of the new title" (-not (Test-Path (Join-Path $sandbox 'archive/Task400-a-better-title.prompt.md')))
    Assert-True "A different card with a longer id is untouched (an id is not a substring)" (Test-Path (Join-Path $sandbox 'archive/4001-not-this-card.prompt.md'))
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-ArchiveSandbox $sandbox }

Write-Host ""

# ── Test 5: Partial match resolves uniquely ──────────────────────────────────

Write-Host "── Partial match resolution ───────────────────────────" -ForegroundColor Cyan

$sandbox = New-ArchiveSandbox
try {
    Add-CurrentFile $sandbox 'US-316615-plg-end-to-end.prompt.md'
    Add-CurrentFile $sandbox 'US-999999-unrelated.prompt.md'
    Save-SandboxState $sandbox

    $null = Invoke-Archive @{ File = '316615' }

    Assert-True "Matched file moved to archive/" (Test-Path (Join-Path $sandbox 'archive/US-316615-plg-end-to-end.prompt.md'))
    Assert-True "Matched file removed from current/" (-not (Test-Path (Join-Path $sandbox 'current/US-316615-plg-end-to-end.prompt.md')))
    Assert-True "Unrelated file left in current/" (Test-Path (Join-Path $sandbox 'current/US-999999-unrelated.prompt.md'))
    Assert-True "Unrelated file NOT moved to archive/" (-not (Test-Path (Join-Path $sandbox 'archive/US-999999-unrelated.prompt.md')))
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-ArchiveSandbox $sandbox }

Write-Host ""

# ── Test 6: Multiple matches — warn and abort ────────────────────────────────

Write-Host "── Ambiguous partial match (warn + abort) ─────────────" -ForegroundColor Cyan

$sandbox = New-ArchiveSandbox
try {
    Add-CurrentFile $sandbox 'US-500000-alpha.prompt.md'
    Add-CurrentFile $sandbox 'US-500000-beta.prompt.md'
    Save-SandboxState $sandbox

    $beforeCommits = (Get-CommitSubjects $sandbox).Count
    $output = Invoke-Archive @{ File = '500000' }
    $afterCommits = (Get-CommitSubjects $sandbox).Count

    Assert-Contains "Output names both candidates" $output 'US-500000-alpha.prompt.md'
    Assert-Contains "Output says how many matched" $output "matches 2 files in current/"
    Assert-Contains "Output hints at -List" $output '-List'
    Assert-True "Alpha file still in current/" (Test-Path (Join-Path $sandbox 'current/US-500000-alpha.prompt.md'))
    Assert-True "Beta file still in current/" (Test-Path (Join-Path $sandbox 'current/US-500000-beta.prompt.md'))
    Assert-True "Nothing moved to archive/" ((Get-ChildItem (Join-Path $sandbox 'archive') -File).Count -eq 0)
    Assert-Equal "No new commits created" 0 ($afterCommits - $beforeCommits)
    # A write that did not happen must not read as one: the bridge types the
    # reply off this exit code.
    Assert-Equal "Several matches exits 2 (a stated refusal)" 2 $script:LastArchiveExit
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-ArchiveSandbox $sandbox }

Write-Host ""

# -- No match at all -----------------------------------------------------------
# This used to print a raw `Write-Error:` record -- no hint, no exit code -- and
# then exit 0, so POST /api/cmd/Archive reported success for a card that was
# never moved and usage.<MACHINE>.log recorded `Archive ok`.

Write-Host "-- No matching card (stated refusal) ------------------" -ForegroundColor Cyan

$sandbox = New-ArchiveSandbox
try {
    Add-CurrentFile $sandbox 'US-600-present.prompt.md'
    Save-SandboxState $sandbox

    $beforeCommits = (Get-CommitSubjects $sandbox).Count
    $output = Invoke-Archive @{ File = 'does-not-exist-card' }
    $afterCommits = (Get-CommitSubjects $sandbox).Count

    Assert-Contains "No match states the reason" $output "No file matching 'does-not-exist-card' found in current/ or backlog/."
    Assert-Contains "No match gives a hint" $output '-List'
    Assert-True "No match writes no raw error record" ($output -notmatch 'Write-Error')
    Assert-Equal "No match exits 2 (a stated refusal)" 2 $script:LastArchiveExit
    Assert-True "The card that IS there was not touched" (Test-Path (Join-Path $sandbox 'current/US-600-present.prompt.md'))
    Assert-True "Nothing moved to archive/" ((Get-ChildItem (Join-Path $sandbox 'archive') -File).Count -eq 0)
    Assert-Equal "No new commits created" 0 ($afterCommits - $beforeCommits)
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-ArchiveSandbox $sandbox }

Write-Host ""

# -- An ID is an ID, not a substring -------------------------------------------
# `Archive 39` used to fall through to `*39*` over current/, match exactly one
# card -- Task139 -- and move AND COMMIT it with no prompt. The only sign was a
# "Moved:" line naming a card nobody typed.
#An all-digit argument is
# now read with the shared card-name rule: the card whose id IS that number.

Write-Host "-- An all-digit argument is an ID --------------------" -ForegroundColor Cyan

$sandbox = New-ArchiveSandbox
try {
    Add-CurrentFile $sandbox 'Task139-extract-scoring-rules.prompt.md'
    Add-CurrentFile $sandbox 'US-142-story.prompt.md'
    Add-CurrentFile $sandbox '114-bug.prompt.md'
    Save-SandboxState $sandbox

    $beforeCommits = (Get-CommitSubjects $sandbox).Count
    $output = Invoke-Archive @{ File = '39' }
    $afterCommits = (Get-CommitSubjects $sandbox).Count

    Assert-Contains "'39' states that no card carries that id" $output "No card with id '39' in current/ or backlog/."
    Assert-Contains "'39' says an all-digit argument is an ID" $output 'not a partial name'
    Assert-Equal "'39' exits 2 (a stated refusal)" 2 $script:LastArchiveExit
    Assert-True "'39' leaves Task139 in current/" (Test-Path (Join-Path $sandbox 'current/Task139-extract-scoring-rules.prompt.md'))
    Assert-True "'39' moves nothing to archive/" ((Get-ChildItem (Join-Path $sandbox 'archive') -File).Count -eq 0)
    Assert-Equal "'39' creates no commit" 0 ($afterCommits - $beforeCommits)

    # The id it really is still archives, prefix and all.
    $null = Invoke-Archive @{ File = '139' }
    Assert-True "'139' archives Task139" (Test-Path (Join-Path $sandbox 'archive/Task139-extract-scoring-rules.prompt.md'))
    Assert-True "'139' removes it from current/" (-not (Test-Path (Join-Path $sandbox 'current/Task139-extract-scoring-rules.prompt.md')))

    # A type prefix in front of the id is part of the rule, not an obstacle.
    $null = Invoke-Archive @{ File = '142' }
    Assert-True "'142' archives US-142" (Test-Path (Join-Path $sandbox 'archive/US-142-story.prompt.md'))

    # A bare id with no prefix is the Bug shape and matches itself.
    $null = Invoke-Archive @{ File = '114' }
    Assert-True "'114' archives the bare-id card" (Test-Path (Join-Path $sandbox 'archive/114-bug.prompt.md'))
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-ArchiveSandbox $sandbox }

# -- An id need not be a number ----------------------------------------------------
# A card with no work item carries a four-character id (docs/hub/cards.md, "The
# filename"). The rule that decides "is this argument an id?" used to be '^\d+$', so
# `Archive k7m2` would have fallen to partial-name matching -- the fallback the
# section above exists to keep ids away from.

Write-Host "-- A lettered id is an ID too ------------------------" -ForegroundColor Cyan

$sandbox = New-ArchiveSandbox
try {
    Add-CurrentFile $sandbox 'TaskK7M2-wallet-ticket.prompt.md'
    Add-CurrentFile $sandbox 'Q4TN-qr-code-bug.prompt.md'
    Add-CurrentFile $sandbox 'Task150-mentions-K7M2-in-its-name.prompt.md'
    Save-SandboxState $sandbox

    # Typed the way a person types it: lowercase.
    $null = Invoke-Archive @{ File = 'k7m2' }
    Assert-True "'k7m2' archives TaskK7M2, prefix and all" (Test-Path (Join-Path $sandbox 'archive/TaskK7M2-wallet-ticket.prompt.md'))
    Assert-True "'k7m2' does NOT touch a card that only mentions K7M2 in its name" (Test-Path (Join-Path $sandbox 'current/Task150-mentions-K7M2-in-its-name.prompt.md'))

    $null = Invoke-Archive @{ File = 'Q4TN' }
    Assert-True "'Q4TN' archives the bare-id card" (Test-Path (Join-Path $sandbox 'archive/Q4TN-qr-code-bug.prompt.md'))

    # An id nobody has is a refusal -- never a guess by partial name.
    $output = Invoke-Archive @{ File = 'M2T7' }
    Assert-Contains "'M2T7' states that no card carries that id" $output "No card with id 'M2T7' in current/ or backlog/."
    Assert-Equal "'M2T7' exits 2 (a stated refusal)" 2 $script:LastArchiveExit
    Assert-True "'M2T7' leaves everything where it was" (Test-Path (Join-Path $sandbox 'current/Task150-mentions-K7M2-in-its-name.prompt.md'))
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-ArchiveSandbox $sandbox }

# -- Through the VERB, not the script -------------------------------------------
# Everything above runs Move-PromptToArchive.ps1 directly, with a stubbed
# Get-PromptFolders. That is how this was missed for three days: run as a verb,
# Archive asked the MODULE's Get-PromptFolders, which read the folder names
# through a `$script:` name that is $null from a launched script -- so it looked
# in `<hub>/<org>/` and saw no cards at all, while Status listed them.
#This section imports the
# real module in a fresh shell and types the verbs the way a person does.

Write-Host "-- Archive, typed as a verb, finds the card -----------" -ForegroundColor Cyan

$verbBase = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-archive-verb-" + [System.Guid]::NewGuid().Guid.Substring(0, 8))
$verbHub = Join-Path $verbBase 'hub'
$verbLog = Join-Path $verbBase 'log'
New-Item -ItemType Directory -Path $verbHub, $verbLog -Force | Out-Null
try {
    $verbPrefix = (Get-Content (Join-Path $pkgRoot 'config.default.json') -Raw | ConvertFrom-Json).commandPrefix
    $verbScript = "`$env:PSModulePath = '$pkgRoot'; `$env:PROMPTS_ROOT = '$verbHub'; `$env:P20_USAGE_LOG_DIR = '$verbLog'; " +
        "Import-Module '$pkgRoot/Prompt20Toolkit/Prompt20Toolkit.psd1' -Force 3>`$null 6>`$null; " +
        "${verbPrefix}NewPrompt -Title 'Made to be archived' -Type Task -Id K7M2 -Now | Out-Null; " +
        "'LIST-BEGIN'; ${verbPrefix}Archive -List; 'LIST-END'; " +
        "${verbPrefix}Archive k7m2; 'ARCHIVE-EXIT=' + `$LASTEXITCODE; " +
        "${verbPrefix}Archive k7m2; 'AGAIN-EXIT=' + `$LASTEXITCODE; " +
        "${verbPrefix}Archive 9223372036854775808; 'RANGE-EXIT=' + `$LASTEXITCODE"
    $verbOut = (& pwsh -NoProfile -NonInteractive -Command $verbScript 2>&1 | ForEach-Object { "$_" }) -join "`n"
    $listed = [regex]::Match($verbOut, '(?s)LIST-BEGIN(.*)LIST-END').Groups[1].Value
    Assert-True "'Archive -List' as a verb lists the card Status would" ($listed -match 'TaskK7M2-made-to-be-archived\.prompt\.md') $listed
    Assert-True "'Archive -List' does not claim current/ is empty" ($listed -notmatch 'No files in current') $listed
    Assert-True "'Archive k7m2' as a verb exits 0" ($verbOut -match 'ARCHIVE-EXIT=0') $verbOut
    $archived = @(Get-ChildItem $verbHub -Recurse -Filter 'TaskK7M2-made-to-be-archived.prompt.md' | Where-Object { $_.DirectoryName -match '[\\/]archive$' })
    Assert-Equal 'and the card is in archive/' 1 $archived.Count
    $stillCurrent = @(Get-ChildItem $verbHub -Recurse -Filter 'TaskK7M2-*.prompt.md' | Where-Object { $_.DirectoryName -match '[\\/]current$' })
    Assert-Equal 'and no longer in current/' 0 $stillCurrent.Count
    # Twice is fine: the second says where the card already is, and succeeds.
    Assert-True "'Archive k7m2' a second time exits 0" ($verbOut -match 'AGAIN-EXIT=0') $verbOut
    Assert-True "and says the card is already archived, naming where" ($verbOut -match '\[=\] Already archived: .*archive/TaskK7M2-made-to-be-archived\.prompt\.md') $verbOut
    Assert-True "and states no refusal" (($verbOut -split 'AGAIN-EXIT')[0] -notmatch '(?m)^Error: ') $verbOut
    # An id past the 64-bit range is an id no card carries: the stated refusal, not a cast error.
    Assert-True "'Archive 9223372036854775808' as a verb exits 2" ($verbOut -match 'RANGE-EXIT=2') $verbOut
    Assert-True "and states that no card carries that id" ($verbOut -match "No card with id '9223372036854775808'") $verbOut
    Assert-True "and is no conversion error" ($verbOut -notmatch 'Cannot convert') $verbOut
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-Item $verbBase -Recurse -Force -ErrorAction SilentlyContinue }

# -- Already archived is done, not an error -------------------------------------
# Archive touches no tracker, so archiving a card that has already moved changes
# nothing anywhere -- and the board's drop onto Done from a stale view should
# report success.
# An id or an exact filename counts. A partial name never does, and a card in
# neither folder is still a refusal.

Write-Host "-- Already archived is success ------------------------" -ForegroundColor Cyan

$sandbox = New-ArchiveSandbox
try {
    Add-ArchiveFile $sandbox 'US-119-import-flow.prompt.md'
    Add-ArchiveFile $sandbox 'Task140-rounds-r1.prompt.md'
    Add-ArchiveFile $sandbox 'Task140-rounds-r2.prompt.md'
    Add-CurrentFile $sandbox 'Task141-still-here.prompt.md'
    Save-SandboxState $sandbox
    $beforeCommits = (Get-CommitSubjects $sandbox).Count

    $output = Invoke-Archive @{ File = '119' }
    Assert-Equal "an archived id exits 0" 0 $script:LastArchiveExit
    Assert-Contains "and names where it is" $output '[=] Already archived: archive/US-119-import-flow.prompt.md'
    Assert-True "and states no refusal" ($output -notmatch '(?m)^Error: ')

    $output = Invoke-Archive @{ File = 'US-119-import-flow.prompt.md' }
    Assert-Equal "an archived exact filename exits 0" 0 $script:LastArchiveExit

    $output = Invoke-Archive @{ File = '140' }
    Assert-Equal "an id archived in rounds exits 0" 0 $script:LastArchiveExit
    Assert-True "and names every round" ($output -match 'Task140-rounds-r1' -and $output -match 'Task140-rounds-r2') $output

    $output = Invoke-Archive @{ File = 'import-flow' }
    Assert-Equal "a PARTIAL name of an archived card is still a refusal" 2 $script:LastArchiveExit

    $output = Invoke-Archive @{ File = '404' }
    Assert-Equal "an id in neither folder is still a refusal" 2 $script:LastArchiveExit
    Assert-Contains "with the same sentence" $output "No card with id '404' in current/ or backlog/."

    Assert-Equal "none of it created a commit" 0 ((Get-CommitSubjects $sandbox).Count - $beforeCommits)
    Assert-True "and the card in current/ was not touched" (Test-Path (Join-Path $sandbox 'current/Task141-still-here.prompt.md'))
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-ArchiveSandbox $sandbox }

# -- One table, two readers --------------------------------------------------------
# Tests/fixtures/parsers/card-ids.json is read here AND by Tests/test_parsers.py.
# If PowerShell and Python ever disagree about a row, one of them is wrong.

Write-Host "-- The id rule agrees with the shared table -----------" -ForegroundColor Cyan

. (Join-Path (Join-Path $pkgRoot 'Scripts') 'Resolve-CardName.ps1')
$idTable = Get-Content (Join-Path $PSScriptRoot 'fixtures/parsers/card-ids.json') -Raw | ConvertFrom-Json
$tableTypes = @{}
foreach ($prefix in $idTable.prefixes) { $tableTypes["type$prefix"] = @{ FilePrefix = [string]$prefix } }
$tablePattern = Get-P20CardIdPattern -WorkItemTypes $tableTypes
foreach ($row in $idTable.names) {
    $got = Get-P20CardId -Name ([string]$row[0]) -Pattern $tablePattern
    $want = $row[1]
    $shown = if ($null -eq $want) { '(no id)' } else { [string]$want }
    Assert-True "'$($row[0])' -> $shown" (($null -eq $want -and $null -eq $got) -or ($null -ne $want -and [string]$got -ceq [string]$want)) "got [$got]"
}
foreach ($row in $idTable.arguments) {
    Assert-Equal "the argument '$($row[0])' is $(if ($row[1]) { 'an id' } else { 'a name' })" ([bool]$row[1]) (Test-P20IsCardId ([string]$row[0]))
}
# Which files are cards: Tests/fixtures/parsers/card-files.json, read by Tests/test_parsers.py too.
$fileTable = Get-Content (Join-Path $PSScriptRoot 'fixtures/parsers/card-files.json') -Raw | ConvertFrom-Json
$fileTypes = @{}
foreach ($prefix in $fileTable.prefixes) { $fileTypes["type$prefix"] = @{ FilePrefix = [string]$prefix } }
$filePattern = Get-P20CardIdPattern -WorkItemTypes $fileTypes
foreach ($row in $fileTable.rows) {
    $got = Test-P20CardFileName -Name ([string]$row[0]) -Pattern $filePattern
    Assert-True "card file: '$($row[0])' is $(if ($row[1]) { '' } else { 'not ' })one" ($got -eq [bool]$row[1])
}
Assert-True 'Get-P20CardId returns a string, not a number' ((Get-P20CardId -Name '141-x.prompt.md' -Pattern $tablePattern) -is [string])

Write-Host ""

# -- A card's path is that card; the path reading loosens nothing -------------------
# Resolve-P20CardArgument -AllowPath: an argument that is not an id, carries a
# separator, names an existing file, and sits in a folder of a KIND the verb asked
# for, is that file -- in whichever Space the path names. Every other argument is
# read exactly as before: these rows pin both halves of that sentence.

Write-Host "-- A card's path is that card, and nothing looser ----" -ForegroundColor Cyan

$pathBase = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-cardpath-" + [System.Guid]::NewGuid().Guid.Substring(0, 8))
$strayBase = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-stray-" + [System.Guid]::NewGuid().Guid.Substring(0, 8))
try {
    foreach ($d in @('alpha/current', 'alpha/backlog', 'alpha/archive', 'beta/current', 'beta/archive', 'beta/notes')) {
        New-Item -ItemType Directory -Path (Join-Path $pathBase $d) -Force | Out-Null
    }
    $alphaCurrent = Join-Path $pathBase 'alpha/current'
    $alphaBacklog = Join-Path $pathBase 'alpha/backlog'
    $alphaArchive = Join-Path $pathBase 'alpha/archive'
    Write-FixtureText (Join-Path $alphaCurrent 'Task139-alpha-card.prompt.md') '# alpha'
    $betaCard = Join-Path $pathBase 'beta/current/TaskK7M2-beta-card.prompt.md'
    $betaArchived = Join-Path $pathBase 'beta/archive/TaskW3X7-old-card.prompt.md'
    $betaNote = Join-Path $pathBase 'beta/notes/TaskQ4R9-a-note.prompt.md'
    foreach ($f in @($betaCard, $betaArchived, $betaNote)) { Write-FixtureText $f '# beta' }
    $types = @{ Task = @{ FilePrefix = 'Task' } }
    $inPlay = @($alphaCurrent, $alphaBacklog)

    $r = Resolve-P20CardArgument -Argument $betaCard -Folder $inPlay -WorkItemTypes $types -AllowPath -PromptsRoot $pathBase
    Assert-True "a full path into another Space's current/ is that card, exactly" (@($r.Match).Count -eq 1 -and @($r.Match)[0].FullName -eq (Get-Item -LiteralPath $betaCard).FullName -and $r.IsPath -and -not $r.Fuzzy -and -not $r.IsId) "matched [$(@($r.Match).FullName -join ', ')]"
    $r = Resolve-P20CardArgument -Argument $betaCard -Folder $inPlay -WorkItemTypes $types
    Assert-True 'without -AllowPath the same path matches nothing: a caller opts in' (@($r.Match).Count -eq 0 -and -not $r.IsPath)
    $r = Resolve-P20CardArgument -Argument $betaArchived -Folder $inPlay -WorkItemTypes $types -AllowPath -PromptsRoot $pathBase
    Assert-True 'a path into archive/ is not a card for a verb that asked for current/ and backlog/' (@($r.Match).Count -eq 0 -and -not $r.Fuzzy)
    $r = Resolve-P20CardArgument -Argument $betaArchived -Folder $alphaArchive -WorkItemTypes $types -AllowPath -PromptsRoot $pathBase
    Assert-True 'and is one for a verb that asked for archive/ -- the folder KIND counts, not the Space' (@($r.Match).Count -eq 1 -and $r.IsPath)
    $r = Resolve-P20CardArgument -Argument $betaNote -Folder $inPlay -WorkItemTypes $types -AllowPath -PromptsRoot $pathBase
    Assert-True 'a path to a file in no card folder matches nothing' (@($r.Match).Count -eq 0 -and -not $r.Fuzzy)
    $r = Resolve-P20CardArgument -Argument (Join-Path $pathBase 'beta/current/TaskK7M2') -Folder $inPlay -WorkItemTypes $types -AllowPath -PromptsRoot $pathBase
    Assert-True 'a path that names no file is not a partial name: nothing, not fuzzy' (@($r.Match).Count -eq 0 -and -not $r.Fuzzy -and -not $r.IsPath)

    # The rows that must NOT move: an id is an id, a name is a name.
    $r = Resolve-P20CardArgument -Argument '39' -Folder $inPlay -WorkItemTypes $types -AllowPath -PromptsRoot $pathBase
    Assert-True "'39' with -AllowPath is still an id, and Task139 is still not it" ($r.IsId -and @($r.Match).Count -eq 0 -and -not $r.IsPath)
    $r = Resolve-P20CardArgument -Argument '139' -Folder $inPlay -WorkItemTypes $types -AllowPath -PromptsRoot $pathBase
    Assert-True "'139' with -AllowPath matches Task139 as an id, exactly as before" ($r.IsId -and @($r.Match).Count -eq 1 -and -not $r.Fuzzy)
    $r = Resolve-P20CardArgument -Argument 'alpha-card' -Folder $inPlay -WorkItemTypes $types -AllowPath -PromptsRoot $pathBase
    Assert-True 'a partial name with -AllowPath is still a partial name: one match, Fuzzy' (@($r.Match).Count -eq 1 -and $r.Fuzzy -and -not $r.IsPath)
    Push-Location (Join-Path $pathBase 'beta/current')
    try {
        $r = Resolve-P20CardArgument -Argument 'TaskK7M2-beta-card.prompt.md' -Folder $inPlay -WorkItemTypes $types -AllowPath -PromptsRoot $pathBase
        Assert-True 'a bare filename is a name, never a path -- even standing beside that file' (@($r.Match).Count -eq 0 -and -not $r.IsPath)
    }
    finally { Pop-Location }
    Push-Location $pathBase
    try {
        $r = Resolve-P20CardArgument -Argument 'beta/current/TaskK7M2-beta-card.prompt.md' -Folder $inPlay -WorkItemTypes $types -AllowPath -PromptsRoot $pathBase
        Assert-True 'a relative path is read against the current location' (@($r.Match).Count -eq 1 -and $r.IsPath)
    }
    finally { Pop-Location }

    # The leaf name is not the hub. A current/ or backlog/ OUTSIDE the hub -- an
    # unrelated folder, or a sibling whose name merely starts with the hub's --
    # matches nothing, or Archive would stage a file the tool does not own.
    $strayCard = Join-Path $strayBase 'current/TaskZ9Y8-stray.prompt.md'
    $strayPlanned = Join-Path $strayBase 'backlog/TaskZ9Y8-stray.prompt.md'
    $siblingCard = Join-Path ($pathBase + '-other') 'current/TaskZ9Y8-sibling.prompt.md'
    foreach ($f in @($strayCard, $strayPlanned, $siblingCard)) {
        New-Item -ItemType Directory -Path (Split-Path $f -Parent) -Force | Out-Null
        Write-FixtureText $f '# stray'
    }
    $r = Resolve-P20CardArgument -Argument $strayCard -Folder $inPlay -WorkItemTypes $types -AllowPath -PromptsRoot $pathBase
    Assert-True 'a path into a current/ outside the hub matches nothing: the leaf name is not the hub' (@($r.Match).Count -eq 0 -and -not $r.IsPath -and -not $r.Fuzzy) "matched [$(@($r.Match).FullName -join ', ')]"
    $r = Resolve-P20CardArgument -Argument $strayPlanned -Folder $inPlay -WorkItemTypes $types -AllowPath -PromptsRoot $pathBase
    Assert-True 'nor a backlog/ outside the hub' (@($r.Match).Count -eq 0 -and -not $r.IsPath)
    $r = Resolve-P20CardArgument -Argument $siblingCard -Folder $inPlay -WorkItemTypes $types -AllowPath -PromptsRoot $pathBase
    Assert-True "nor a sibling folder whose name starts with the hub's (<hub>-other/current/): whole segments, not a prefix" (@($r.Match).Count -eq 0 -and -not $r.IsPath) "matched [$(@($r.Match).FullName -join ', ')]"
    $r = Resolve-P20CardArgument -Argument $betaCard -Folder $inPlay -WorkItemTypes $types -AllowPath -PromptsRoot ''
    Assert-True 'with no hub to measure against, a path matches nothing' (@($r.Match).Count -eq 0 -and -not $r.IsPath)
    Assert-True 'Test-P20PathInside: the root itself is not inside it' (-not (Test-P20PathInside -Path $pathBase -Root $pathBase))
    Assert-True 'Test-P20PathInside: a .. that steps out is outside' (-not (Test-P20PathInside -Path (Join-Path $pathBase '../outside.md') -Root $pathBase))
}
catch {
    Assert-True "the path rows ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally {
    Remove-Item $pathBase -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item ($pathBase + '-other') -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item $strayBase -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host ""

# -- The `> Previous round:` token: one fixture, two readers -------------------------
# Tests/fixtures/parsers/previous-round.md is read here AND by Tests/test_parsers.py
# (previous_round). The line is written by NewPrompt, re-aimed by Archive's link
# refresh, and read by the agent.

Write-Host "-- The previous-round line agrees with the shared fixture" -ForegroundColor Cyan

. (Join-Path (Join-Path $pkgRoot 'Scripts') 'Repair-CardLinks.ps1')
$prevFixture = Get-Content (Join-Path $PSScriptRoot 'fixtures/parsers/previous-round.md') -Raw
Assert-Equal 'the fixture names its previous round' '../archive/59-redirect-uri-mismatch-on-localhost-with-trailing-slash-r2.prompt.md' (Get-P20PreviousRoundPath $prevFixture)
Assert-Equal 'the same with CRLF line endings' '../archive/59-redirect-uri-mismatch-on-localhost-with-trailing-slash-r2.prompt.md' (Get-P20PreviousRoundPath ($prevFixture -replace "`n", "`r`n"))
Assert-True 'a card with no such line has none' ($null -eq (Get-P20PreviousRoundPath (Get-Content (Join-Path $PSScriptRoot 'fixtures/parsers/active.md') -Raw)))

# Archive renames a plain earlier round to -r1 when the next one lands, so the name
# the line carries can go stale; the link refresh re-aims it at the latest round.
$sandbox = New-ArchiveSandbox
try {
    $arch = Join-Path $sandbox 'archive'
    $cur = Join-Path $sandbox 'current'
    foreach ($d in @($arch, $cur)) { if (-not (Test-Path $d)) { New-Item -ItemType Directory -Path $d | Out-Null } }
    Write-FixtureText (Join-Path $arch 'Task77-widget-r1.prompt.md') '# one'
    Write-FixtureText (Join-Path $arch 'Task77-widget-r2.prompt.md') '# two'
    $cardPath = Join-Path $cur 'Task77-widget.prompt.md'
    [System.IO.File]::WriteAllText($cardPath, "# Task 77: widget`n`n> Previous round: ../archive/Task77-widget.prompt.md`n`n## Branch`nx`n")
    $changed = Repair-P20CardLinks -Path $cardPath
    Assert-True 'a stale previous-round line is rewritten' $changed
    Assert-Equal 'and re-aimed at the latest earlier round' '../archive/Task77-widget-r2.prompt.md' (Get-P20PreviousRoundPath (Get-Content $cardPath -Raw))
    Assert-True 'and a second pass writes nothing' (-not (Repair-P20CardLinks -Path $cardPath))
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-ArchiveSandbox $sandbox }

Write-Host ""

# -- A bare call refuses -------------------------------------------------------
# It used to Write-Warning and return, leaving $LASTEXITCODE untouched -- which
# through the bridge reads exactly like an archive that worked.

Write-Host "-- A bare call refuses -------------------------------" -ForegroundColor Cyan

$sandbox = New-ArchiveSandbox
try {
    Add-CurrentFile $sandbox 'US-610-present.prompt.md'
    Save-SandboxState $sandbox

    $output = Invoke-Archive @{}

    Assert-Contains "A bare call states the reason" $output 'no card given.'
    Assert-Contains "A bare call hints at -List" $output '-List'
    Assert-Equal "A bare call exits 2 (a stated refusal)" 2 $script:LastArchiveExit
    Assert-True "A bare call moves nothing" ((Get-ChildItem (Join-Path $sandbox 'archive') -File).Count -eq 0)
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-ArchiveSandbox $sandbox }

Write-Host ""

# -- A partial name names its target before it moves ---------------------------
# The convenience survives for NON-digit arguments, but it stops being silent:
# the "Moved:" line is no longer the first time the user learns which card this
# was. Through the bridge there is nobody to read that line, so an inexact match
# refuses instead -- TOOLKIT_QUIET_STARTUP is how a non-interactive caller says
# so (AGENTS.md, "The refusal contract").

Write-Host "-- A partial name names its target -------------------" -ForegroundColor Cyan

$sandbox = New-ArchiveSandbox
try {
    Add-CurrentFile $sandbox 'US-700-widget-sprocket.prompt.md'
    Save-SandboxState $sandbox

    $output = Invoke-Archive @{ File = 'widget' }

    Assert-Contains "The partial match names the card it chose" $output "Matched 'widget' -> US-700-widget-sprocket.prompt.md"
    Assert-True "The named card is the one that moved" (Test-Path (Join-Path $sandbox 'archive/US-700-widget-sprocket.prompt.md'))
    Assert-Equal "A named partial match still exits 0" 0 $script:LastArchiveExit
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-ArchiveSandbox $sandbox }

$sandbox = New-ArchiveSandbox
try {
    Add-CurrentFile $sandbox 'US-701-widget-sprocket.prompt.md'
    Save-SandboxState $sandbox

    $prevQuiet = $env:TOOLKIT_QUIET_STARTUP
    $env:TOOLKIT_QUIET_STARTUP = '1'
    try {
        $output = Invoke-Archive @{ File = 'widget' }
        Assert-Contains "A non-interactive caller is told the match was partial" $output 'only by partial name'
        Assert-Equal "A non-interactive partial match exits 2" 2 $script:LastArchiveExit
        Assert-True "and moves nothing" ((Get-ChildItem (Join-Path $sandbox 'archive') -File).Count -eq 0)

        # The exact filename is not a guess, so it still goes through.
        $null = Invoke-Archive @{ File = 'US-701-widget-sprocket.prompt.md' }
        Assert-True "An exact filename still archives for a non-interactive caller" (Test-Path (Join-Path $sandbox 'archive/US-701-widget-sprocket.prompt.md'))
    }
    finally {
        if ($null -eq $prevQuiet) { Remove-Item Env:\TOOLKIT_QUIET_STARTUP -ErrorAction SilentlyContinue }
        else { $env:TOOLKIT_QUIET_STARTUP = $prevQuiet }
    }
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-ArchiveSandbox $sandbox }

Write-Host ""

# -- A hub that is not there ---------------------------------------------------
# On Windows: promptsRoot on an unmapped drive. It used to be a raw
# `Write-Error:` record and exit 0, so a card the tool could not even look for
# read as archived. A
# missing drive is not reproducible on macOS; a path under a folder that does
# not exist reaches the identical guard.

Write-Host "-- A hub that is not there ---------------------------" -ForegroundColor Cyan

$sandbox = New-ArchiveSandbox
try {
    $realRoot = $global:P20Config.PromptsRoot
    $global:P20Config = @{ PromptsRoot = (Join-Path $realRoot 'no-such-folder/hub'); StoreSync = 'none' }
    $output = Invoke-Archive @{ File = 'anything' }
    Assert-Contains "a missing hub is stated in words" $output 'Hub not found'
    Assert-Contains "and names where the path came from" $output 'config.local.json'
    Assert-True "and writes no raw error record" ($output -notmatch 'Write-Error') $output
    Assert-True "and no Join-Path stack trace" ($output -notmatch 'Cannot find drive|Cannot bind argument') $output
    Assert-Equal "and exits 2 rather than reporting success" 2 $script:LastArchiveExit
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-ArchiveSandbox $sandbox }

Write-Host ""

# A successful archive is still exit 0 -- the contract has two halves and this
# is the one a regression would quietly break.
$sandbox = New-ArchiveSandbox
try {
    Add-CurrentFile $sandbox 'US-601-happy.prompt.md'
    Save-SandboxState $sandbox
    $null = Invoke-Archive @{ File = 'US-601-happy.prompt.md' }
    Assert-Equal "A successful archive exits 0" 0 $script:LastArchiveExit
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-ArchiveSandbox $sandbox }

Write-Host ""

# -- Closed-date stamp --------------------------------------------------------

Write-Host "-- Closed date stamp ---------------------------------" -ForegroundColor Cyan

$today = Get-Date -Format 'yyyy-MM-dd'

# Stamped on a normal archive.
$sandbox = New-ArchiveSandbox
try {
    Add-CurrentFile $sandbox 'US-900-dates.prompt.md' "# US-900`n`n**ADO Link:** http://x/900`n**Created:** 2026-01-02`n"
    Save-SandboxState $sandbox
    $null = Invoke-Archive @{ File = 'US-900-dates.prompt.md' }

    $archived = Get-Content (Join-Path $sandbox 'archive/US-900-dates.prompt.md') -Raw
    Assert-True "Closed date stamped on archive" ($archived -match '(?m)^\*\*Closed:\*\* \d{4}-\d{2}-\d{2}')
    Assert-Contains "Closed date is today" $archived "**Closed:** $today"
    Assert-Contains "Created date preserved" $archived '**Created:** 2026-01-02'
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-ArchiveSandbox $sandbox }

# A file that already carries a Closed date keeps its ORIGINAL one. Re-archiving
# must not rewrite when the work actually finished -- that is the whole value of
# the stamp for reporting.
$sandbox = New-ArchiveSandbox
try {
    Add-CurrentFile $sandbox 'US-901-dates.prompt.md' "# US-901`n`n**Created:** 2026-01-02`n**Closed:** 2020-05-05`n"
    Save-SandboxState $sandbox
    $null = Invoke-Archive @{ File = 'US-901-dates.prompt.md' }

    $archived = Get-Content (Join-Path $sandbox 'archive/US-901-dates.prompt.md') -Raw
    Assert-Contains "Existing closed date is not rewritten" $archived '**Closed:** 2020-05-05'
    $count = ([regex]::Matches($archived, '(?m)^\*\*Closed:\*\*')).Count
    Assert-Equal "Exactly one closed-date line" 1 $count
    Assert-True "Today's date not added" ($archived -notmatch [regex]::Escape("**Closed:** $today"))
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-ArchiveSandbox $sandbox }

# A file with no trailing newline must not have the stamp glued onto its last line.
$sandbox = New-ArchiveSandbox
try {
    $path = Join-Path (Join-Path $sandbox 'current') 'US-902-dates.prompt.md'
    [System.IO.File]::WriteAllText($path, "# US-902`n**ADO Link:** http://x/902")
    Save-SandboxState $sandbox
    $null = Invoke-Archive @{ File = 'US-902-dates.prompt.md' }

    $archived = Get-Content (Join-Path $sandbox 'archive/US-902-dates.prompt.md') -Raw
    Assert-True "Stamp starts on its own line" ($archived -match '(?m)^\*\*Closed:\*\*')
    Assert-True "Previous last line intact" ($archived -match '(?m)^\*\*ADO Link:\*\* http://x/902\s*$')
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-ArchiveSandbox $sandbox }

# -- The bytes the stamp writes (host independence) ---------------------------
#
# The stamp used to be appended with a bare "`n" and written with
# Set-Content -Encoding UTF8. Both of those are host-dependent: 5.1 emits a BOM
# where 7 does not, and a bare LF into a CRLF file leaves one odd line at the
# end. On a hub with storeSync: git that is a whole-file diff per archive on one
# host and a one-line diff on the other, for the same verb on the same card.
# The contract now: no BOM, ever, and the line ending the FILE already uses.
#

Write-Host "-- Stamp bytes are the same on every host -------------" -ForegroundColor Cyan

function Get-CardBytes {
    param([string]$Path)
    $bytes = [System.IO.File]::ReadAllBytes($Path)
    $text = [System.IO.File]::ReadAllText($Path)
    return [pscustomobject]@{
        HasBom  = ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
        Crlf    = ([regex]::Matches($text, "`r`n")).Count
        BareLf  = ([regex]::Matches($text, "(?<!`r)`n")).Count
        Text    = $text
    }
}

# A CRLF card, written with a BOM, exactly as NewPrompt used to leave one on a
# Windows hub.
$sandbox = New-ArchiveSandbox
try {
    $path = Join-Path (Join-Path $sandbox 'current') 'US-903-crlf.prompt.md'
    $body = "# US-903`r`n`r`n**ADO Link:** http://x/903`r`n**Created:** 2026-01-02`r`n"
    [System.IO.File]::WriteAllText($path, $body, (New-Object System.Text.UTF8Encoding($true)))
    Save-SandboxState $sandbox
    $null = Invoke-Archive @{ File = 'US-903-crlf.prompt.md' }

    $b = Get-CardBytes (Join-Path $sandbox 'archive/US-903-crlf.prompt.md')
    Assert-True "A CRLF card comes back with no BOM" (-not $b.HasBom)
    Assert-Equal "A CRLF card gains no bare LF" 0 $b.BareLf
    Assert-Equal "A CRLF card is still all CRLF, stamp included" 5 $b.Crlf
    Assert-True "The stamp is there" ($b.Text -match '(?m)^\*\*Closed:\*\* \d{4}-\d{2}-\d{2}')
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-ArchiveSandbox $sandbox }

# The same card with LF endings and no BOM -- what the tool writes now.
$sandbox = New-ArchiveSandbox
try {
    $path = Join-Path (Join-Path $sandbox 'current') 'US-904-lf.prompt.md'
    $body = "# US-904`n`n**ADO Link:** http://x/904`n**Created:** 2026-01-02`n"
    [System.IO.File]::WriteAllText($path, $body, (New-Object System.Text.UTF8Encoding($false)))
    Save-SandboxState $sandbox
    $null = Invoke-Archive @{ File = 'US-904-lf.prompt.md' }

    $b = Get-CardBytes (Join-Path $sandbox 'archive/US-904-lf.prompt.md')
    Assert-True "An LF card comes back with no BOM" (-not $b.HasBom)
    Assert-Equal "An LF card gains no CR" 0 $b.Crlf
    Assert-Equal "An LF card ends up with one more line" 5 $b.BareLf
    Assert-True "The stamp is there" ($b.Text -match '(?m)^\*\*Closed:\*\* \d{4}-\d{2}-\d{2}')
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-ArchiveSandbox $sandbox }

# Both endings parse the same. The stamp is a contract with agent/ado/
# reporting.py, so the PowerShell side asserts what the Python side asserts in
# Tests/test_parsers.py: a CRLF card and an LF card yield the same date.
$sandbox = New-ArchiveSandbox
try {
    $crlfPath = Join-Path (Join-Path $sandbox 'current') 'US-905-crlf.prompt.md'
    $lfPath = Join-Path (Join-Path $sandbox 'current') 'US-906-lf.prompt.md'
    [System.IO.File]::WriteAllText($crlfPath, "# US-905`r`n`r`n**Closed:** 2026-03-04`r`n", (New-Object System.Text.UTF8Encoding($true)))
    [System.IO.File]::WriteAllText($lfPath, "# US-906`n`n**Closed:** 2026-03-04`n", (New-Object System.Text.UTF8Encoding($false)))

    $crlfText = Get-Content $crlfPath -Raw -Encoding UTF8
    $lfText = Get-Content $lfPath -Raw -Encoding UTF8
    $crlfDate = [regex]::Match($crlfText, '(?m)^\*\*Closed:\*\*\s*(\d{4}-\d{2}-\d{2})').Groups[1].Value
    $lfDate = [regex]::Match($lfText, '(?m)^\*\*Closed:\*\*\s*(\d{4}-\d{2}-\d{2})').Groups[1].Value
    Assert-Equal "A CRLF stamp parses to the same date as an LF one" $lfDate $crlfDate
    Assert-Equal "and that date is the one in the file" '2026-03-04' $crlfDate
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-ArchiveSandbox $sandbox }

# -- The writer itself: create normalises, edit does not ----------------------
#
# The two halves of the byte contract, asserted on Write-CardText directly
# rather than through a verb, because the verbs are only correct if this is.
# The writer used to take the string it was given byte for byte and
# the create half was therefore untrue on Windows: `* text=auto` plus
# core.autocrlf=true checks the templates AND the scripts out CRLF, so every
# created card was CRLF there and LF on macOS, for the same verb into the
# same hub. -New is the fix,
# and it is on the ONE writer so no create path can implement it differently.

Write-Host "-- Write-CardText: -New creates LF, no -New edits -----" -ForegroundColor Cyan

. (Join-Path $pkgRoot 'Scripts/Write-CardText.ps1')

$writerDir = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-writer-" + [System.Guid]::NewGuid().Guid.Substring(0, 8))
New-Item -ItemType Directory -Path $writerDir -Force | Out-Null
try {
    $crlfBody = "# Card`r`n`r`n**Created:** 2026-01-02`r`n"

    $createPath = Join-Path $writerDir 'created.md'
    Write-CardText -Path $createPath -Content $crlfBody -New
    $c = Get-CardBytes $createPath
    Assert-Equal "-New turns a CRLF body into an LF file" 0 $c.Crlf
    Assert-Equal "-New keeps every line break it was given" 3 $c.BareLf
    Assert-True "-New writes no BOM" (-not $c.HasBom)

    $editPath = Join-Path $writerDir 'edited.md'
    Write-CardText -Path $editPath -Content $crlfBody
    $e = Get-CardBytes $editPath
    Assert-Equal "without -New a CRLF body stays CRLF" 3 $e.Crlf
    Assert-Equal "and gains no bare LF" 0 $e.BareLf
    Assert-True "and still writes no BOM" (-not $e.HasBom)

    # An LF body is LF either way -- -New must not be a second chance to get
    # the endings wrong.
    $lfPath = Join-Path $writerDir 'lf.md'
    Write-CardText -Path $lfPath -Content "# Card`n`n**Created:** 2026-01-02`n" -New
    $l = Get-CardBytes $lfPath
    Assert-Equal "-New leaves an LF body alone" 0 $l.Crlf
    Assert-Equal "and keeps its three line breaks" 3 $l.BareLf
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { if (Test-Path $writerDir) { Remove-Item $writerDir -Recurse -Force -ErrorAction SilentlyContinue } }

# Every create path in the package goes through it, with -New. A grep, because
# the alternative is one suite per verb for a rule that belongs to all of them.

Write-Host "-- Every create path passes -New ----------------------" -ForegroundColor Cyan

$createPaths = @(
    @{ Script = 'New-Meeting.ps1';             What = 'a manager session' }
    @{ Script = 'Get-MeetingAgenda.ps1';       What = 'a session scaffolded by MeetingAgenda' }
    @{ Script = 'New-PromptFromWorkItem.ps1';  What = 'a card' }
    @{ Script = 'New-GrowthItem.ps1';          What = 'a growth item' }
    @{ Script = 'Write-PeerReviewLog.ps1';     What = 'a peer-review record' }
)
foreach ($cp in $createPaths) {
    $srcPath = Join-Path $pkgRoot ('Scripts/' + $cp.Script)
    $src = Get-Content $srcPath -Raw
    Assert-True "$($cp.Script) creates $($cp.What) through Write-CardText -New" `
        ($src -match 'Write-CardText[^\r\n]*-New') 'no -New create call found'
    Assert-True "$($cp.Script) has no writer of its own" `
        ($src -notmatch '\[System\.IO\.File\]::WriteAllText') 'a second WriteAllText is still in this script'
}

Write-Host ""

# ── Summary ──────────────────────────────────────────────────────────────────

# ── Test: archive/ absent -- created, not silently skipped ─────────────────
# Found through the web bridge against the fixture hub: an org
# folder that has never archived anything has no archive/, Move-Item failed
# non-terminating, "Moved:" still printed, and the card stayed in current/.

Write-Host "── First archive into an org with no archive/ yet ──────" -ForegroundColor Cyan

$sandbox = New-ArchiveSandbox
try {
    Remove-Item -Path (Join-Path $sandbox 'archive') -Recurse -Force
    Add-CurrentFile $sandbox 'US-300-first-ever.prompt.md'
    Save-SandboxState $sandbox

    $r = Invoke-ArchiveCapture @{ File = 'US-300-first-ever.prompt.md' }

    Assert-True "archive/ was created" (Test-Path (Join-Path $sandbox 'archive'))
    Assert-True "Source file removed from current/" (-not (Test-Path (Join-Path $sandbox 'current/US-300-first-ever.prompt.md')))
    Assert-True "Destination file in archive/" (Test-Path (Join-Path $sandbox 'archive/US-300-first-ever.prompt.md'))

    # The round scan used to read archive/ before anything created it, so a
    # first archive printed a full red Get-ChildItem record and then reported
    # success -- exactly what docs/CLI.md's Errors section says this tool does
    # not do.
    $errText = ($r.Errors | ForEach-Object { $_.ToString() }) -join '; '
    Assert-True "Nothing was written to the error stream" ($r.Errors.Count -eq 0) $errText
    Assert-True "No 'cannot find path' in the output" ($r.Text -notmatch 'Cannot find path') $r.Text
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-ArchiveSandbox $sandbox }

Write-Host ""

# -- -WhatIf on a hub with no archive/ creates nothing --------------------------
# The create moved above the round scan; it must still stay behind -WhatIf, or a
# preview would leave a folder behind.

Write-Host "-- -WhatIf does not create archive/ --------------------" -ForegroundColor Cyan

$sandbox = New-ArchiveSandbox
try {
    Remove-Item -Path (Join-Path $sandbox 'archive') -Recurse -Force
    Add-CurrentFile $sandbox 'US-301-preview.prompt.md'
    Save-SandboxState $sandbox

    $r = Invoke-ArchiveCapture @{ File = 'US-301-preview.prompt.md'; WhatIf = $true }

    Assert-True "-WhatIf left archive/ absent" (-not (Test-Path (Join-Path $sandbox 'archive')))
    Assert-True "-WhatIf left the card in current/" (Test-Path (Join-Path $sandbox 'current/US-301-preview.prompt.md'))
    Assert-True "-WhatIf wrote nothing to the error stream" ($r.Errors.Count -eq 0) (($r.Errors | ForEach-Object { $_.ToString() }) -join '; ')
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-ArchiveSandbox $sandbox }

# -- A card archived before its first commit; a failed commit is a refusal ------
# A card created and archived with no commit in between has no tracked path in
# current/. The move used to stage exact file paths, so git aborted the whole
# add and the archive was left uncommitted behind a warning. It stages the two
# folders now, and a commit that fails is a stated refusal (exit 2) that says
# the file has already moved.

Write-Host "-- archive before the first commit ---------------------" -ForegroundColor Cyan

$sandbox = New-ArchiveSandbox
try {
    Add-CurrentFile $sandbox 'Task701-never-committed.prompt.md'
    $out = Invoke-Archive @{ File = '701' }
    Assert-Equal "an untracked card archives with exit 0" 0 $script:LastArchiveExit
    Assert-True "the card is in archive/" (Test-Path (Join-Path $sandbox 'archive/Task701-never-committed.prompt.md'))
    Assert-True "the archive commit is in the log" ((Get-CommitSubjects $sandbox) -contains 'archive: move Task701-never-committed.prompt.md to archive') ((Get-CommitSubjects $sandbox) -join '; ')
    Push-Location $sandbox
    try { $dirty = @(git status --short) } finally { Pop-Location }
    Assert-True "the working tree is clean afterwards" ($dirty.Count -eq 0) ($dirty -join '; ')
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-ArchiveSandbox $sandbox }

Write-Host "-- a tracked card still commits as a rename ------------" -ForegroundColor Cyan

$sandbox = New-ArchiveSandbox
try {
    Add-CurrentFile $sandbox 'Task702-tracked.prompt.md'
    Save-SandboxState $sandbox
    $out = Invoke-Archive @{ File = '702' }
    Assert-Equal "a tracked card archives with exit 0" 0 $script:LastArchiveExit
    Push-Location $sandbox
    try {
        $show = @(git show --name-status --format='%s' HEAD)
        $dirty = @(git status --short)
    }
    finally { Pop-Location }
    Assert-True "the last commit is the archive commit" ($show[0] -eq 'archive: move Task702-tracked.prompt.md to archive') ($show -join '; ')
    Assert-True "git records a rename" (($show -join ' ') -match 'R\d*\s+current/Task702-tracked\.prompt\.md\s+archive/Task702-tracked\.prompt\.md') ($show -join '; ')
    Assert-True "the working tree is clean afterwards" ($dirty.Count -eq 0) ($dirty -join '; ')
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-ArchiveSandbox $sandbox }

Write-Host "-- a failed commit is a stated refusal -----------------" -ForegroundColor Cyan

$sandbox = New-ArchiveSandbox
try {
    $hook = Join-Path $sandbox '.git/hooks/pre-commit'
    [System.IO.File]::WriteAllText($hook, "#!/bin/sh`necho 'hook says no'`nexit 1`n")
    # git runs a hook only when the file is executable; Windows has no execute bit, Unix does.
    if (Get-Command chmod -ErrorAction SilentlyContinue) { & chmod '+x' $hook }
    Add-CurrentFile $sandbox 'Task703-hook-refuses.prompt.md'
    $out = Invoke-Archive @{ File = '703' }
    Assert-Equal "a failed commit exits 2" 2 $script:LastArchiveExit
    Assert-Contains "the refusal says the file was moved" $out 'was moved to archive/'
    Assert-Contains "the refusal carries git's own sentence" $out 'hook says no'
    Assert-Contains "the refusal names the way out" $out 'Hint:'
    Assert-True "the card is in archive/" (Test-Path (Join-Path $sandbox 'archive/Task703-hook-refuses.prompt.md'))
    Assert-True "the card is gone from current/" (-not (Test-Path (Join-Path $sandbox 'current/Task703-hook-refuses.prompt.md')))
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-ArchiveSandbox $sandbox }

Write-Host "-- a failed round-history rename commit is a stated refusal --" -ForegroundColor Cyan

$sandbox = New-ArchiveSandbox
try {
    Add-ArchiveFile $sandbox 'Task704-second-round.prompt.md' '# first round'
    Add-CurrentFile $sandbox 'Task704-second-round.prompt.md' '# second round'
    Save-SandboxState $sandbox
    # The hook goes in after the fixture is committed, so only Archive's own commits meet it.
    $hook = Join-Path $sandbox '.git/hooks/pre-commit'
    [System.IO.File]::WriteAllText($hook, "#!/bin/sh`necho 'hook says no'`nexit 1`n")
    if (Get-Command chmod -ErrorAction SilentlyContinue) { & chmod '+x' $hook }
    $out = Invoke-Archive @{ File = '704' }
    Assert-Equal "a refused rename commit exits 2" 2 $script:LastArchiveExit
    Assert-Contains "the refusal carries git's own sentence" $out 'hook says no'
    Assert-Contains "the refusal names the rename" $out 'Task704-second-round-r1.prompt.md'
    Assert-Contains "the refusal says the rename is not committed" $out 'the rename is not committed'
    Assert-Contains "the refusal names the way out" $out 'Hint:'
    Assert-True "no generic exit-code block is printed" ($out -notmatch 'exit code') $out
    Assert-True "the rename is on disk" (Test-Path (Join-Path $sandbox 'archive/Task704-second-round-r1.prompt.md'))
    Assert-True "the incoming card is still in current/" (Test-Path (Join-Path $sandbox 'current/Task704-second-round.prompt.md'))
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-ArchiveSandbox $sandbox }

# -- <repo>#<n>: an id that names its repository ------------------------------------
# On a GitHub Space an argument may be <repo>#<n> or <owner>/<repo>#<n>, read in
# Resolve-P20CardArgument and nowhere else. A card's repository is the owner/repo of
# the issue URL on its **ADO Link:** line. Rows: what each argument reaches, on a
# Space reading two repositories, one repository, and on Azure DevOps.

Write-Host "-- <repo>#<n> names the repository, and only an id ----" -ForegroundColor Cyan

$repoBase = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-repoid-" + [System.Guid]::NewGuid().Guid.Substring(0, 8))
try {
    $repoCur = Join-Path $repoBase 'current'
    New-Item -ItemType Directory -Path $repoCur -Force | Out-Null
    $linkOf = { param($r, $n) "# card`n`n**ADO Link:** https://github.com/acme/$r/issues/$n`n" }
    Write-FixtureText (Join-Path $repoCur 'Task12-from-a.prompt.md') (& $linkOf 'a' 12)
    Write-FixtureText (Join-Path $repoCur 'Task12-from-b.prompt.md') (& $linkOf 'b' 12)
    Write-FixtureText (Join-Path $repoCur 'Task120-long-id.prompt.md') (& $linkOf 'a' 120)
    Write-FixtureText (Join-Path $repoCur 'Task13-no-link.prompt.md') "# card`n"
    Write-FixtureText (Join-Path $repoCur 'Task5-a#12-note.prompt.md') "# card`n"
    $repoTypes = @{ Task = @{ FilePrefix = 'Task' } }
    $two = @{ Github = $true; Repos = @('acme/a', 'acme/b') }
    $one = @{ Github = $true; Repos = @('acme/a') }
    $ado = @{ Github = $false; Repos = @() }
    $rows = @(
        @{ Arg = '12';          Space = $two; Names = 'Task12-from-a,Task12-from-b'; Fuzzy = $false; Why = 'a bare number on two repositories matches both cards, and never Task120' }
        @{ Arg = 'b#12';        Space = $two; Names = 'Task12-from-b'; Fuzzy = $false; Why = 'b#12 is b''s card' }
        @{ Arg = 'a#12';        Space = $two; Names = 'Task12-from-a'; Fuzzy = $false; Why = 'a#12 is a''s card, and never the file named for "a#12" by partial name' }
        @{ Arg = 'acme/b#12';   Space = $two; Names = 'Task12-from-b'; Fuzzy = $false; Why = 'owner/repo#12 names the repository in full' }
        @{ Arg = 'ACME/B#12';   Space = $two; Names = 'Task12-from-b'; Fuzzy = $false; Why = 'the repository is compared ignoring case' }
        @{ Arg = 'other/b#12';  Space = $two; Names = '';              Fuzzy = $false; Why = 'a repository under another owner is not the Space''s' }
        @{ Arg = 'c#12';        Space = $two; Names = '';              Fuzzy = $false; Why = 'a repository the Space does not read matches nothing, not a partial name' }
        @{ Arg = 'a#1';         Space = $two; Names = '';              Fuzzy = $false; Why = 'a#1 is id 1: never Task12 or Task120' }
        @{ Arg = 'a#120';       Space = $two; Names = 'Task120-long-id'; Fuzzy = $false; Why = 'a#120 is exactly 120' }
        @{ Arg = 'a#13';        Space = $two; Names = '';              Fuzzy = $false; Why = 'a card with no link has no repository, so a#13 does not reach it' }
        @{ Arg = '13';          Space = $two; Names = 'Task13-no-link'; Fuzzy = $false; Why = 'a bare number reaches a card with no repository' }
        @{ Arg = '12';          Space = $one; Names = 'Task12-from-a,Task12-from-b'; Fuzzy = $false; Why = 'a sole-repository Space reads a bare number as it always did' }
        @{ Arg = 'a#12';        Space = $one; Names = 'Task12-from-a'; Fuzzy = $false; Why = 'a sole-repository Space takes the form naming its repository' }
        @{ Arg = 'b#12';        Space = $one; Names = '';              Fuzzy = $false; Why = 'a sole-repository Space refuses a form naming another repository' }
        @{ Arg = '12';          Space = $ado; Names = 'Task12-from-a,Task12-from-b'; Fuzzy = $false; Why = 'on Azure DevOps a bare number reads as it always did' }
        @{ Arg = 'a#12';        Space = $ado; Names = 'Task5-a#12-note'; Fuzzy = $true; Why = 'on Azure DevOps a#12 is not an id and reads as a partial name, as before' }
    )
    foreach ($row in $rows) {
        $r = Resolve-P20CardArgument -Argument $row.Arg -Folder @($repoCur) -WorkItemTypes $repoTypes -Space $row.Space
        $got = (@($r.Match | ForEach-Object { $_.Name -replace '\.prompt\.md$', '' } | Sort-Object) -join ',')
        Assert-Equal "$($row.Arg): $($row.Why)" $row.Names $got
        Assert-Equal "$($row.Arg): and its partial-name flag is $($row.Fuzzy)" $row.Fuzzy ([bool]$r.Fuzzy)
    }
    $r = Resolve-P20CardArgument -Argument 'c#12' -Folder @($repoCur) -WorkItemTypes $repoTypes -Space $two
    Assert-True "c#12 reports the repository as unknown, and is an id" ($r.UnknownRepo -and $r.IsId)
    $r = Resolve-P20CardArgument -Argument '12' -Folder @($repoCur) -WorkItemTypes $repoTypes -Space $two
    Assert-Equal "the refusal names each card with its repository" 'Task12-from-a.prompt.md (acme/a), Task12-from-b.prompt.md (acme/b)' (Format-P20CardMatchList -Result $r)
    $r = Resolve-P20CardArgument -Argument '13' -Folder @($repoCur) -WorkItemTypes $repoTypes -Space $two
    Assert-Equal "and a card with no link as no repository" 'Task13-no-link.prompt.md (no repository)' (Format-P20CardMatchList -Result $r)
    $r = Resolve-P20CardArgument -Argument '12' -Folder @($repoCur) -WorkItemTypes $repoTypes -Space $ado
    Assert-True "on Azure DevOps the list is bare file names" ((Format-P20CardMatchList -Result $r) -notmatch '\(')
    $r = Resolve-P20CardArgument -Argument '12' -Folder @($repoCur) -WorkItemTypes $repoTypes -Space $two
    function Get-CliPrefix { 'zz' }
    Assert-Equal "the hint's prefix comes from Get-CliPrefix, so a non-default one is used" 'Name the repository: zzArchive <repo>#<n>, where <repo> is one of: a, b.' (Get-P20RepositoryHint -Result $r -Command 'Archive' -Default 'x')
    Remove-Item Function:\Get-CliPrefix
    Assert-True "the hint shows the form and lists the Space's repositories" ((Get-P20RepositoryHint -Result $r -Command 'Archive' -Default 'x') -match '^Name the repository: \S*Archive <repo>#<n>, where <repo> is one of: a, b\.$')
}
catch {
    Assert-True "the <repo>#<n> table ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-Item $repoBase -Recurse -Force -ErrorAction SilentlyContinue }

# -- <repo>#<n>, typed as the Archive verb ---------------------------------------------
Write-Host "-- Archive <repo>#<n>, typed as a verb ----------------" -ForegroundColor Cyan

$rvBase = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-archive-repo-" + [System.Guid]::NewGuid().Guid.Substring(0, 8))
try {
    $rvHub = Join-Path $rvBase 'hub'
    $rvLog = Join-Path $rvBase 'log'
    $rvCur = Join-Path $rvHub 'multi/current'
    New-Item -ItemType Directory -Path $rvCur, $rvLog -Force | Out-Null
    Write-FixtureText (Join-Path $rvHub 'hub.json') '{ "hub": 1, "spaces": [ { "slug": "multi", "name": "Multi", "status": "active", "promptsFolder": "multi", "org": "https://github.com/acme", "projects": [ { "name": "A", "repo": "a" }, { "name": "B", "repo": "b" } ] } ] }'
    Write-FixtureText (Join-Path $rvCur 'Task12-from-a.prompt.md') "# a`n`n**ADO Link:** https://github.com/acme/a/issues/12`n"
    Write-FixtureText (Join-Path $rvCur 'Task12-from-b.prompt.md') "# b`n`n**ADO Link:** https://github.com/acme/b/issues/12`n"
    $rvPrefix = (Get-Content (Join-Path $pkgRoot 'config.default.json') -Raw | ConvertFrom-Json).commandPrefix
    $rvRun = {
        param([string]$Commands)
        $ErrorActionPreference = 'Continue'
        $q = { param([string]$s) $s -replace "'", "''" }
        $pre = "`$env:PSModulePath = '$(& $q $pkgRoot)'; `$env:PROMPTS_ROOT = '$(& $q $rvHub)'; `$env:P20_ACTIVE_SPACE = 'multi'; " +
            "`$env:P20_USAGE_LOG_DIR = '$(& $q $rvLog)'; Set-Location '$(& $q $rvBase)'; " +
            "Import-Module '$(& $q $pkgRoot)/Prompt20Toolkit/Prompt20Toolkit.psd1' -Force 3>`$null 6>`$null; "
        return ((Invoke-P20TestHost -NonInteractive -Command ($pre + $Commands + "; 'EXIT=' + `$LASTEXITCODE") | ForEach-Object { "$_" }) -join "`n")
    }
    $out = & $rvRun "${rvPrefix}Archive 12"
    Assert-True "'Archive 12' with two cards carrying 12 is a stated refusal" ($out -match 'EXIT=2') $out
    Assert-True "and names each card with its repository" ($out -match 'Task12-from-a\.prompt\.md \(acme/a\)' -and $out -match 'Task12-from-b\.prompt\.md \(acme/b\)') $out
    Assert-True "and the hint names the form and the Space's repositories" ($out -match [regex]::Escape("Name the repository: ${rvPrefix}Archive <repo>#<n>, where <repo> is one of: a, b.")) $out
    # An unknown repository: one sentence, one hint, in every shape of verb. Archive, Move and
    # Plan and Tag and ThreadHash resolve in current/ and backlog/; Cover and Billable also in
    # archive/ (a loop); Land asks current/, backlog/ then archive/; PublishPR asks current/ alone,
    # under -WhatIf, because its wrapper asks for GitHub first and a runner with no signed-in gh
    # would refuse on the tier before the argument is read.
    $unknownRows = @(
        @{ Cmd = 'Archive c#12'; Verb = 'Archive' }
        @{ Cmd = 'Move c#12 -To Active'; Verb = 'Move' }
        @{ Cmd = 'Plan c#12 -Sprint x'; Verb = 'Plan' }
        @{ Cmd = 'Tag c#12 -Add x'; Verb = 'Tag' }
        @{ Cmd = 'ThreadHash c#12 -Hash abc1234'; Verb = 'ThreadHash' }
        @{ Cmd = 'Billable c#12 -No'; Verb = 'Billable' }
        @{ Cmd = 'Cover c#12 nothing.png'; Verb = 'Cover' }
        @{ Cmd = 'Land c#12'; Verb = 'Land' }
        @{ Cmd = 'PublishPR c#12 -WhatIf'; Verb = 'PublishPR' }
    )
    foreach ($row in $unknownRows) {
        $out = & $rvRun ($rvPrefix + $row.Cmd)
        Assert-True "$($row.Verb) c#12: a stated refusal, exit 2" ($out -match 'EXIT=2') $out
        Assert-True "$($row.Verb) c#12: says the Space does not read the repository" ($out -match [regex]::Escape("'c#12' names a repository this Space does not read.")) $out
        Assert-True "$($row.Verb) c#12: and the hint names the form and the repositories" ($out -match [regex]::Escape("Name the repository: $rvPrefix$($row.Verb) <repo>#<n>, where <repo> is one of: a, b.")) $out
    }
    Assert-True "and neither card moved" ((Test-Path (Join-Path $rvCur 'Task12-from-a.prompt.md')) -and (Test-Path (Join-Path $rvCur 'Task12-from-b.prompt.md'))) $out
    # Typed unquoted: a # inside a word is read literally, not as the start of a comment.
    $out = & $rvRun "${rvPrefix}Archive b#12"
    Assert-True "'Archive b#12', unquoted in a fresh shell, exits 0" ($out -match 'EXIT=0') $out
    Assert-True "and b's card is archived" (Test-Path (Join-Path $rvHub 'multi/archive/Task12-from-b.prompt.md')) $out
    Assert-True "and a's card is still in current/" (Test-Path (Join-Path $rvCur 'Task12-from-a.prompt.md')) $out
}
catch {
    Assert-True "the Archive <repo>#<n> cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-Item $rvBase -Recurse -Force -ErrorAction SilentlyContinue }

# -- A backup copy of a card is not a card, typed as the Archive verb --------------------
Write-Host "-- Archive <id> beside a backup copy, typed as a verb --" -ForegroundColor Cyan

$bkBase = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-archive-backup-" + [System.Guid]::NewGuid().Guid.Substring(0, 8))
try {
    $bkHub = Join-Path $bkBase 'hub'
    $bkLog = Join-Path $bkBase 'log'
    $bkCur = Join-Path $bkHub 'solo/current'
    New-Item -ItemType Directory -Path $bkCur, $bkLog -Force | Out-Null
    Write-FixtureText (Join-Path $bkHub 'hub.json') '{ "hub": 1, "spaces": [ { "slug": "solo", "name": "Solo", "status": "local", "promptsFolder": "solo" } ] }'
    Write-FixtureText (Join-Path $bkCur '141-x.prompt.md') "# 141: x`n"
    Write-FixtureText (Join-Path $bkCur '141-x.prompt.md.orig') "# 141: x (before the merge)`n"
    Write-FixtureText (Join-Path $bkCur '141-x.prompt.md~') "# 141: x (editor copy)`n"
    [System.IO.File]::WriteAllBytes((Join-Path $bkCur '141-diagram.png'), [byte[]](137, 80, 78, 71))
    $bkPrefix = (Get-Content (Join-Path $pkgRoot 'config.default.json') -Raw | ConvertFrom-Json).commandPrefix
    $bkRun = {
        param([string]$Commands)
        $ErrorActionPreference = 'Continue'
        $q = { param([string]$s) $s -replace "'", "''" }
        $pre = "`$env:PSModulePath = '$(& $q $pkgRoot)'; `$env:PROMPTS_ROOT = '$(& $q $bkHub)'; `$env:P20_ACTIVE_SPACE = 'solo'; " +
            "`$env:P20_USAGE_LOG_DIR = '$(& $q $bkLog)'; Set-Location '$(& $q $bkBase)'; " +
            "Import-Module '$(& $q $pkgRoot)/Prompt20Toolkit/Prompt20Toolkit.psd1' -Force 3>`$null 6>`$null; "
        return ((Invoke-P20TestHost -NonInteractive -Command ($pre + $Commands + "; 'EXIT=' + `$LASTEXITCODE") | ForEach-Object { "$_" }) -join "`n")
    }
    $out = & $bkRun "${bkPrefix}Archive -List"
    Assert-True "'Archive -List' offers the card, and neither its .orig and ~ copies nor its picture" ($out -match '141-x\.prompt\.md(\s|$)' -and $out -notmatch '\.orig' -and $out -notmatch 'prompt\.md~' -and $out -notmatch 'diagram\.png' -and $out -match 'Files in current/ \(1\)') $out
    $out = & $bkRun "${bkPrefix}Archive 141"
    Assert-True "'Archive 141' beside its .orig and ~ copies is not ambiguous, and exits 0" ($out -match 'EXIT=0' -and $out -notmatch 'matches') $out
    Assert-True "and the card is archived" (Test-Path (Join-Path $bkHub 'solo/archive/141-x.prompt.md')) $out
    Assert-True "and the picture named for the card stays where it is" (Test-Path (Join-Path $bkCur '141-diagram.png')) $out
    Assert-True "and the backup copies are left where they were, untouched" ((Test-Path (Join-Path $bkCur '141-x.prompt.md.orig')) -and (Test-Path (Join-Path $bkCur '141-x.prompt.md~'))) $out
}
catch {
    Assert-True "the backup-copy cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-Item $bkBase -Recurse -Force -ErrorAction SilentlyContinue }

# -- A run log that carries a card's id is not a round of the card ------------------------
# The shape a real hub holds: a release card in current/, and in archive/ the text logs of the
# test runs made for it, each named for the card's id. Archive's round numbering counts archived
# copies of the card, and a log is none; and the card is not "already archived" because a log is
# there. Typed as the verb, in a fresh shell.
Write-Host "-- Archive <id> beside run logs carrying the id, typed as a verb --" -ForegroundColor Cyan

$lgBase = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-archive-logs-" + [System.Guid]::NewGuid().Guid.Substring(0, 8))
try {
    $lgHub = Join-Path $lgBase 'hub'
    $lgLog = Join-Path $lgBase 'log'
    $lgCur = Join-Path $lgHub 'solo/current'
    $lgArc = Join-Path $lgHub 'solo/archive'
    New-Item -ItemType Directory -Path $lgCur, $lgArc, $lgLog -Force | Out-Null
    Write-FixtureText (Join-Path $lgHub 'hub.json') '{ "hub": 1, "spaces": [ { "slug": "solo", "name": "Solo", "status": "local", "promptsFolder": "solo" } ] }'
    $lgCard = 'TaskCG9H-release-v1-11-0.prompt.md'
    $lgRun1 = 'TaskCG9H-run1-009f8b85.txt'
    $lgRun2 = 'TaskCG9H-run2-14fea0ff.txt'
    Write-FixtureText (Join-Path $lgArc $lgRun1) "main 009f8b85c1d2e3f4a5b6c7d8e9f0a1b2c3d4e5f6 2026-12-22`
== tkTest: the agent half ==`
"
    Write-FixtureText (Join-Path $lgArc $lgRun2) "main 14fea0ffc1d2e3f4a5b6c7d8e9f0a1b2c3d4e5f6 2026-12-23`
== tkTest: the agent half ==`
"
    $lgBytes1 = [System.IO.File]::ReadAllText((Join-Path $lgArc $lgRun1))
    $lgBytes2 = [System.IO.File]::ReadAllText((Join-Path $lgArc $lgRun2))
    $lgPrefix = (Get-Content (Join-Path $pkgRoot 'config.default.json') -Raw | ConvertFrom-Json).commandPrefix
    $lgRun = {
        param([string]$Commands)
        $ErrorActionPreference = 'Continue'
        $q = { param([string]$s) $s -replace "'", "''" }
        $pre = "`$env:PSModulePath = '$(& $q $pkgRoot)'; `$env:PROMPTS_ROOT = '$(& $q $lgHub)'; `$env:P20_ACTIVE_SPACE = 'solo'; " +
            "`$env:P20_USAGE_LOG_DIR = '$(& $q $lgLog)'; Set-Location '$(& $q $lgBase)'; " +
            "Import-Module '$(& $q $pkgRoot)/Prompt20Toolkit/Prompt20Toolkit.psd1' -Force 3>`$null 6>`$null; "
        return ((Invoke-P20TestHost -NonInteractive -Command ($pre + $Commands + "; 'EXIT=' + `$LASTEXITCODE") | ForEach-Object { "$_" }) -join "`
")
    }
    Write-FixtureText (Join-Path $lgCur $lgCard) "# Task CG9H: Release v1.11.0`
"
    $out = & $lgRun "${lgPrefix}Archive CG9H"
    Assert-True "'Archive CG9H' beside two run logs exits 0 and moves the card" ($out -match 'EXIT=0' -and $out -match 'Moved:' -and -not (Test-Path (Join-Path $lgCur $lgCard))) $out
    Assert-True "and does not say the card is already archived" ($out -notmatch 'Already archived') $out
    Assert-True "and archives it under its own name, no round suffix" (Test-Path (Join-Path $lgArc $lgCard)) $out
    Assert-True "and the logs are left where they were, untouched" ((Test-Path (Join-Path $lgArc $lgRun1)) -and (Test-Path (Join-Path $lgArc $lgRun2)) -and [System.IO.File]::ReadAllText((Join-Path $lgArc $lgRun1)) -ceq $lgBytes1 -and [System.IO.File]::ReadAllText((Join-Path $lgArc $lgRun2)) -ceq $lgBytes2) $out
    Write-FixtureText (Join-Path $lgCur $lgCard) "# Task CG9H: Release v1.11.0, again`
"
    $out = & $lgRun "${lgPrefix}Archive CG9H"
    Assert-True "a second round beside the logs exits 0" ($out -match 'EXIT=0') $out
    Assert-True "and is round 2, the earlier copy renamed -r1: the logs are not counted" ((Test-Path (Join-Path $lgArc 'TaskCG9H-release-v1-11-0-r1.prompt.md')) -and (Test-Path (Join-Path $lgArc 'TaskCG9H-release-v1-11-0-r2.prompt.md')) -and -not (Test-Path (Join-Path $lgArc 'TaskCG9H-release-v1-11-0.prompt.md'))) ((Get-ChildItem $lgArc | ForEach-Object { $_.Name }) -join ', ')
    Assert-True "and the logs are still untouched" ((Test-Path (Join-Path $lgArc $lgRun1)) -and (Test-Path (Join-Path $lgArc $lgRun2)) -and (@(Get-ChildItem $lgArc).Count -eq 4)) ((Get-ChildItem $lgArc | ForEach-Object { $_.Name }) -join ', ')
}
catch {
    Assert-True "the run-log cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-Item $lgBase -Recurse -Force -ErrorAction SilentlyContinue }

# -- A card kept as .txt, or with no extension, archives like any other --------------------
# The card-file rule reads a card by its name and id, whatever its extension. Typed as the verb.
Write-Host "-- Archive a .txt card and one with no extension, typed as a verb --" -ForegroundColor Cyan

$txBase = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-archive-txt-" + [System.Guid]::NewGuid().Guid.Substring(0, 8))
try {
    $txHub = Join-Path $txBase 'hub'
    $txLog = Join-Path $txBase 'log'
    $txCur = Join-Path $txHub 'solo/current'
    $txArc = Join-Path $txHub 'solo/archive'
    New-Item -ItemType Directory -Path $txCur, $txArc, $txLog -Force | Out-Null
    Write-FixtureText (Join-Path $txHub 'hub.json') '{ "hub": 1, "spaces": [ { "slug": "solo", "name": "Solo", "status": "local", "promptsFolder": "solo" } ] }'
    $txPrefix = (Get-Content (Join-Path $pkgRoot 'config.default.json') -Raw | ConvertFrom-Json).commandPrefix
    $txRun = {
        param([string]$Commands)
        $ErrorActionPreference = 'Continue'
        $q = { param([string]$s) $s -replace "'", "''" }
        $pre = "`$env:PSModulePath = '$(& $q $pkgRoot)'; `$env:PROMPTS_ROOT = '$(& $q $txHub)'; `$env:P20_ACTIVE_SPACE = 'solo'; " +
            "`$env:P20_USAGE_LOG_DIR = '$(& $q $txLog)'; Set-Location '$(& $q $txBase)'; " +
            "Import-Module '$(& $q $pkgRoot)/Prompt20Toolkit/Prompt20Toolkit.psd1' -Force 3>`$null 6>`$null; "
        return ((Invoke-P20TestHost -NonInteractive -Command ($pre + $Commands + "; 'EXIT=' + `$LASTEXITCODE") | ForEach-Object { "$_" }) -join "`n")
    }
    Write-FixtureText (Join-Path $txCur 'TaskK7M2-a-text-card.txt') "# Task K7M2: A text card`n"
    $out = & $txRun "${txPrefix}Archive K7M2"
    Assert-True "'Archive K7M2' on a .txt card exits 0 and moves it, under its own name" ($out -match 'EXIT=0' -and (Test-Path (Join-Path $txArc 'TaskK7M2-a-text-card.txt')) -and -not (Test-Path (Join-Path $txCur 'TaskK7M2-a-text-card.txt'))) $out
    Assert-True "and stamps it Closed" ([System.IO.File]::ReadAllText((Join-Path $txArc 'TaskK7M2-a-text-card.txt')) -match '(?m)^\*\*Closed:\*\*') $out
    $out = & $txRun "${txPrefix}Archive K7M2"
    Assert-True "a second 'Archive K7M2' finds it archived: exit 0, already archived" ($out -match 'EXIT=0' -and $out -match 'Already archived') $out
    Write-FixtureText (Join-Path $txCur 'TaskK7M2-a-text-card.txt') "# Task K7M2: A text card, again`n"
    $out = & $txRun "${txPrefix}Archive K7M2"
    Assert-True "a second round of the .txt card is -r2, the first renamed -r1, in the card's own extension" ($out -match 'EXIT=0' -and (Test-Path (Join-Path $txArc 'TaskK7M2-a-text-card-r1.txt')) -and (Test-Path (Join-Path $txArc 'TaskK7M2-a-text-card-r2.txt')) -and -not (Test-Path (Join-Path $txArc 'TaskK7M2-a-text-card.txt'))) ((Get-ChildItem $txArc | ForEach-Object { $_.Name }) -join ', ')
    Write-FixtureText (Join-Path $txCur 'TaskM3PX-bare-name') "# Task M3PX: No extension`n"
    $out = & $txRun "${txPrefix}Archive M3PX"
    Assert-True "a card with no extension archives, exit 0, under its own name" ($out -match 'EXIT=0' -and (Test-Path (Join-Path $txArc 'TaskM3PX-bare-name')) -and -not (Test-Path (Join-Path $txCur 'TaskM3PX-bare-name'))) $out
    # A plain .md earlier copy of a .prompt.md card counts as its round, and keeps its own extension.
    Write-FixtureText (Join-Path $txArc 'TaskN4QR-plain-copy.md') "# Task N4QR: an earlier copy`n"
    Write-FixtureText (Join-Path $txCur 'TaskN4QR-plain-copy.prompt.md') "# Task N4QR: this round`n"
    $out = & $txRun "${txPrefix}Archive N4QR"
    Assert-True "an earlier .md copy is round 1 (kept as .md) and the card is round 2" ($out -match 'EXIT=0' -and (Test-Path (Join-Path $txArc 'TaskN4QR-plain-copy-r1.md')) -and (Test-Path (Join-Path $txArc 'TaskN4QR-plain-copy-r2.prompt.md'))) ((Get-ChildItem $txArc | ForEach-Object { $_.Name }) -join ', ')
}
catch {
    Assert-True "the .txt and no-extension cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-Item $txBase -Recurse -Force -ErrorAction SilentlyContinue }

Write-Host ""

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
