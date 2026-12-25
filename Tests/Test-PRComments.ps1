<#
.SYNOPSIS
    Regression tests for the Get-PRComments.ps1 actionable-thread filter.
.DESCRIPTION
    Get-PRComments.ps1 used to filter PR threads using comment.commentType,
    but the ADO REST API (v7.1, this org) never returns that property --
    so file-less human comments (e.g. a reviewer's "Overall PR Review"
    summary with no threadContext.filePath) were silently dropped.

    This suite extracts the Test-IsActionableThread function straight out of
    the script's source text (via regex) and evaluates it against small
    synthetic thread fixtures -- so it exercises the real filter logic
    without invoking the rest of the script (auth, network calls, etc.).

    On a GitHub Space the verb is TYPED, in a fresh child shell against a
    scratch package and hub, with `gh` and `git` replaced by functions that
    record every argv and answer from fixture files (Test-EditItem.ps1's
    shape): the three places GitHub keeps a review read and written as
    threads, the repository told by the card's PR URL: line, the refusals,
    and no '&' or '?' in any gh argument.

    Run:  pwsh -File toolkit/Tests/Test-PRComments.ps1
    Or:   {cliPrefix}TestToolkit -PRComments
#>
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', 'OutputFile', Justification = 'Read by the -OutputFile block the suite loads out of Get-PRComments.ps1 and runs in this scope.')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', 'newCount', Justification = 'Read by the -OutputFile block the suite loads out of Get-PRComments.ps1 and runs in this scope.')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', 'Repository', Justification = 'Read by the -OutputFile block the suite loads out of Get-PRComments.ps1 and runs in this scope.')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', 'prUrl', Justification = 'Read by the -OutputFile block the suite loads out of Get-PRComments.ps1 and runs in this scope.')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', 'prTitle', Justification = 'Read by the -OutputFile block the suite loads out of Get-PRComments.ps1 and runs in this scope.')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', 'PullRequestId', Justification = 'Read by the -OutputFile block the suite loads out of Get-PRComments.ps1 and runs in this scope.')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingInvokeExpression', '', Justification = 'Loads a function, or a block, out of the script under test by its source text, so it can be called alone.')]
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
# Children start in the host this suite runs in (Tests/Get-TestHost.ps1).
. (Join-Path $PSScriptRoot 'Get-TestHost.ps1')

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
# Package root is the parent of Tests/, from this file's own location:
# works wherever the package sits and needs no repo around it.
$pkgRoot  = Split-Path $scriptDir -Parent

$targetScript = Join-Path $pkgRoot 'Scripts/Get-PRComments.ps1'
if (-not (Test-Path $targetScript)) {
    Write-Error "Get-PRComments.ps1 not found at $targetScript"
    return
}

# ── Extract Test-IsActionableThread from the script source ──────────────────
# Pull just the function definition out of the file text and load it into
# this scope, so the test calls the exact same logic the script runs,
# without triggering auth/network/config side effects further down the file.
# Read as LF whatever the checkout: on Windows the script is CRLF on disk (* text=auto with
# core.autocrlf=true), and the regexes below that lift a function out of it expect "\n}\n".
$sourceText = (Get-Content -Path $targetScript -Raw) -replace "`r`n", "`n"
$funcMatch = [regex]::Match($sourceText, '(?s)function Test-IsActionableThread \{.*?\n\}')
if (-not $funcMatch.Success) {
    Write-Error "Could not find function Test-IsActionableThread in $targetScript"
    return
}
Invoke-Expression $funcMatch.Value

if (-not (Get-Command Test-IsActionableThread -ErrorAction SilentlyContinue)) {
    Write-Error "Test-IsActionableThread did not load correctly"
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
    param([string]$TestName, [bool]$Condition, $Detail = '')
    if ($Condition) {
        $script:passed++
        Write-Host "  PASS  $TestName" -ForegroundColor Green
    }
    else {
        $script:failed++
        $msg = "  FAIL  $TestName"
        $script:errors += $msg
        Write-Host $msg -ForegroundColor Red
        if ("$Detail".Trim()) { Write-Host "        $("$Detail".Trim())" -ForegroundColor DarkGray }
    }
}

# A skip is reported and counted, never scored as a pass.
$script:skipped = 0
function Skip-Case {
    param([string]$TestName, [string]$Reason)
    $script:skipped++
    Write-Host "  SKIP  $TestName -- $Reason" -ForegroundColor Yellow
}

# Whether the scratch hubs this suite builds sit on the package's own drive. They
# are made under the temp folder, so on a machine whose temp folder is on another
# drive no relative link between a card and the package exists, and a case whose
# premise is "the link resolves" has nothing to resolve.
$script:sameDrive = [string]::Equals(
    [System.IO.Path]::GetPathRoot([System.IO.Path]::GetFullPath([System.IO.Path]::GetTempPath())),
    [System.IO.Path]::GetPathRoot([System.IO.Path]::GetFullPath($pkgRoot)),
    [System.StringComparison]::OrdinalIgnoreCase)

function Assert-Relative {
    param([string]$TestName, [bool]$Condition)
    if ($script:sameDrive) { Assert-True $TestName $Condition; return }
    Skip-Case $TestName 'the scratch hub and the package are on different drives, so there is no relative link to resolve (the cross-drive cases below assert what a card carries instead)'
}

# ── Synthetic fixtures ───────────────────────────────────────────────────────
# Hand-built thread objects shaped like real ADO PR-thread API responses.
# Comment objects deliberately have NO commentType property, matching what
# the live API actually returns (this was the root cause of the bug).

function New-Comment {
    param([string]$DisplayName, [string]$Content)
    return [PSCustomObject]@{
        author        = [PSCustomObject]@{ displayName = $DisplayName }
        content       = $Content
        publishedDate = '2026-06-16T00:00:00Z'
    }
}

# (a) File-anchored human thread -- e.g. PR 81 thread 869.
$fileAnchoredThread = [PSCustomObject]@{
    id            = 869
    status        = 'active'
    threadContext = [PSCustomObject]@{ filePath = '/src/Foo.cs'; rightFileStart = [PSCustomObject]@{ line = 42 } }
    properties    = $null
    comments      = @(New-Comment -DisplayName 'A Reviewer' -Content 'This null check looks wrong.')
}

# (b) File-less human thread -- e.g. PR 81 thread 874, "Overall PR Review" summary.
$fileLessHumanThread = [PSCustomObject]@{
    id            = 874
    status        = 'active'
    threadContext = $null
    properties    = $null
    comments      = @(New-Comment -DisplayName 'A Reviewer' -Content 'Overall PR Review: looks good, a few nits inline.')
}

# (c) System/policy thread -- carries CodeReviewThreadType, no human content.
$systemThread = [PSCustomObject]@{
    id            = 900
    status        = 'fixed'
    threadContext = $null
    properties    = [PSCustomObject]@{ CodeReviewThreadType = [PSCustomObject]@{ '$type' = 'System.String'; value = 'VoteResultReset' } }
    comments      = @(New-Comment -DisplayName 'Microsoft.VisualStudio.Services.TFS' -Content '')
}

# (d) Build Service thread -- automated, should be dropped even though it
#     technically has "content".
$buildServiceThread = [PSCustomObject]@{
    id            = 901
    status        = 'closed'
    threadContext = $null
    properties    = $null
    comments      = @(New-Comment -DisplayName 'Project Collection Build Service (Org)' -Content 'Build succeeded.')
}

# (e) Bot review thread -- PR Assistant / AI Code Review, file-less, should be kept.
$botReviewThread = [PSCustomObject]@{
    id            = 902
    status        = 'active'
    threadContext = $null
    properties    = $null
    comments      = @(New-Comment -DisplayName 'PR Assistant' -Content '<small>PR Assistant / AI Code Review</small> found an issue.')
}

# (f)-(h) Activity-event threads -- vote / policy-status / PR-status updates. These carry a
#         CodeReviewThreadType BUT ADO stamps them with the triggering user's real display name
#         and synthetic content, so they look human. They must be dropped (regression: PR 84
#         threads 921/922/923 leaked into triage as fake "comments").
$voteThread = [PSCustomObject]@{
    id            = 921
    status        = ''
    threadContext = $null
    properties    = [PSCustomObject]@{ CodeReviewThreadType = [PSCustomObject]@{ '$type' = 'System.String'; '$value' = 'VoteUpdate' } }
    comments      = @(New-Comment -DisplayName 'A Reviewer' -Content 'A Reviewer voted 5')
}
$policyThread = [PSCustomObject]@{
    id            = 922
    status        = ''
    threadContext = $null
    properties    = [PSCustomObject]@{ CodeReviewThreadType = [PSCustomObject]@{ '$type' = 'System.String'; '$value' = 'PolicyStatusUpdate' } }
    comments      = @(New-Comment -DisplayName 'A Person' -Content 'Policy status has been updated')
}
$statusThread = [PSCustomObject]@{
    id            = 923
    status        = ''
    threadContext = $null
    properties    = [PSCustomObject]@{ CodeReviewThreadType = [PSCustomObject]@{ '$type' = 'System.String'; '$value' = 'StatusUpdate' } }
    comments      = @(New-Comment -DisplayName 'A Person' -Content 'A Person updated the pull request status to Completed')
}

Write-Host ""
Write-Host "===================================================" -ForegroundColor Cyan
Write-Host "  PR Comments Filter Tests" -ForegroundColor Cyan
Write-Host "===================================================" -ForegroundColor Cyan
Write-Host ""

Assert-True "File-anchored human thread (869) is kept" (Test-IsActionableThread $fileAnchoredThread)
Assert-True "File-less human thread (874, regression case) is kept" (Test-IsActionableThread $fileLessHumanThread)
Assert-True "System/policy thread is dropped" (-not (Test-IsActionableThread $systemThread))
Assert-True "Build Service thread is dropped" (-not (Test-IsActionableThread $buildServiceThread))
Assert-True "Bot review thread (file-less) is kept" (Test-IsActionableThread $botReviewThread)
Assert-True "Vote-event thread (921, human name) is dropped" (-not (Test-IsActionableThread $voteThread))
Assert-True "Policy-status thread (922, human name) is dropped" (-not (Test-IsActionableThread $policyThread))
Assert-True "PR-status thread (923, human name) is dropped" (-not (Test-IsActionableThread $statusThread))

# One matching comment is one object, not a list, and Windows PowerShell 5.1 gives
# a lone object no .Count: these two read "no match" there unless the filter
# counts a list. Each is a case where that count alone decides.
$buildServiceOnFile = [PSCustomObject]@{
    id            = 903
    status        = 'closed'
    threadContext = [PSCustomObject]@{ filePath = '/src/build.yml' }
    properties    = $null
    comments      = @(New-Comment -DisplayName 'Project Collection Build Service (Org)' -Content 'Build succeeded.')
}
$botReviewMarked = [PSCustomObject]@{
    id            = 904
    status        = 'active'
    threadContext = $null
    properties    = [PSCustomObject]@{ CodeReviewThreadType = [PSCustomObject]@{ '$type' = 'System.String'; '$value' = 'Review' } }
    comments      = @(New-Comment -DisplayName 'PR Assistant' -Content '<small>PR Assistant / AI Code Review</small> found an issue.')
}
Assert-True "a one-comment Build Service thread on a file is dropped (PowerShell $($PSVersionTable.PSVersion.Major))" (-not (Test-IsActionableThread $buildServiceOnFile))
Assert-True "a one-comment bot review on a marked thread is kept (PowerShell $($PSVersionTable.PSVersion.Major))" (Test-IsActionableThread $botReviewMarked)

$allThreads = @($fileAnchoredThread, $fileLessHumanThread, $systemThread, $buildServiceThread, $botReviewThread, $voteThread, $policyThread, $statusThread)
$actionable = @($allThreads | Where-Object { Test-IsActionableThread $_ })
Assert-True "End-to-end filter keeps exactly 3 of 8 threads" ($actionable.Count -eq 3)
Assert-True "End-to-end filter keeps thread 874" (874 -in @($actionable | ForEach-Object { $_.id }))
Assert-True "End-to-end filter drops all 3 activity events" (@(921, 922, 923 | Where-Object { $_ -in @($actionable | ForEach-Object { $_.id }) }).Count -eq 0)

Write-Host ""

# ── No-comments early-exit: PR URL always written ────────────────────────────
# Design: clicking fetch after creating a PR is the intentional trigger for the
# In Progress → Code Review transition. The PR URL is written regardless of
# whether there are review comments — the URL itself is the state gate.

Write-Host "===================================================" -ForegroundColor Cyan
Write-Host "  No-Comments Early-Exit Tests" -ForegroundColor Cyan
Write-Host "===================================================" -ForegroundColor Cyan
Write-Host ""

function Invoke-NoCommentsUrlDecision {
    param([string]$TempFile)
    # Mirror the logic from Get-PRComments.ps1 no-comments branch, including the
    # `-notmatch 'PR URL:'` guard that makes re-running idempotent.
    $fileContent = Get-Content -Path $TempFile -Raw
    if ($fileContent -notmatch 'PR URL:') {
        Add-FixtureText $TempFile "`nPR URL: https://dev.azure.com/fake/project/_git/repo/pullrequest/99"
        return $true
    }
    return $false
}

$tmpFile = [System.IO.Path]::GetTempFileName()
Write-FixtureText $tmpFile "# Prompt file"

# First run on a file with no PR URL: writes the line and flips the card.
$wroteFirst   = Invoke-NoCommentsUrlDecision -TempFile $tmpFile
$firstContent = Get-Content -Path $tmpFile -Raw

# Second run on the SAME file must skip the write (guard sees existing PR URL:).
$wroteSecond   = Invoke-NoCommentsUrlDecision -TempFile $tmpFile
$repeatContent = Get-Content -Path $tmpFile -Raw

Assert-True "No-comments → PR URL written (card flips to Code Review)" $wroteFirst
Assert-True "PR URL: line present in prompt file after write"           ($firstContent -match 'PR URL:')
Assert-True "Re-run skips the write (guard returns false)"             (-not $wroteSecond)
Assert-True "Re-running does not duplicate PR URL: line (idempotent)"   (($repeatContent -split 'PR URL:').Count -eq 2)

Remove-Item $tmpFile -ErrorAction SilentlyContinue

# A card is read as UTF-8 on every host. Get-Content with no -Encoding reads a
# file with no BOM in the ANSI code page under Windows PowerShell 5.1, and NewPR
# wrote what it read back through the card writer, so an accented name or an em
# dash became two or three characters for good. The first row is the host's own
# default, stated so the reason stays visible; the rest are the reader every
# card read goes through. The text is built from code points, so this file's own
# encoding is not what is tested.
. (Join-Path $pkgRoot 'Scripts/Write-CardText.ps1')
$u8Text = '# Bug 7: caf' + [char]0x00E9 + ' ' + [char]0x2014 + ' na' + [char]0x00EF + 've' + "`n`n## Summary`nr" + [char]0x00E9 + 'sum' + [char]0x00E9 + "`n"
$u8Card = Join-Path ([System.IO.Path]::GetTempPath()) ("cardread-" + [guid]::NewGuid().ToString('N') + '.prompt.md')
try {
    [System.IO.File]::WriteAllText($u8Card, $u8Text, (New-Object System.Text.UTF8Encoding($false)))
    $bare = Get-Content -LiteralPath $u8Card -Raw
    if ($PSVersionTable.PSEdition -eq 'Desktop') {
        Assert-True "PowerShell 5.1: Get-Content with no -Encoding misreads a UTF-8 card (the reason for the reader)" ($bare -ne $u8Text)
    }
    else {
        Assert-True "PowerShell $($PSVersionTable.PSVersion.Major): Get-Content with no -Encoding reads a UTF-8 card as UTF-8" ($bare -eq $u8Text)
    }
    Assert-True "Read-CardText reads a UTF-8 card as itself (PowerShell $($PSVersionTable.PSVersion.Major))" ((Read-CardText -Path $u8Card) -ceq $u8Text)
    $before = [System.IO.File]::ReadAllBytes($u8Card)
    Write-CardText -Path $u8Card -Content (Read-CardText -Path $u8Card)
    $after = [System.IO.File]::ReadAllBytes($u8Card)
    Assert-True "and a card read and written back keeps every byte" (($before.Length -eq $after.Length) -and (@(for ($i = 0; $i -lt $before.Length; $i++) { if ($before[$i] -ne $after[$i]) { $i } }).Count -eq 0))
    $lines = Read-CardText -Path $u8Card -Lines
    Assert-True "Read-CardText -Lines gives the lines, with no empty last one" (($lines.Count -eq 4) -and ($lines[0] -ceq ('# Bug 7: caf' + [char]0x00E9 + ' ' + [char]0x2014 + ' na' + [char]0x00EF + 've')) -and ($lines[3] -ceq ('r' + [char]0x00E9 + 'sum' + [char]0x00E9)))
    [System.IO.File]::WriteAllText($u8Card, "one`r`ntwo`rstill two`r`n", (New-Object System.Text.UTF8Encoding($false)))
    $crLines = Read-CardText -Path $u8Card -Lines
    Assert-True "Read-CardText -Lines splits CRLF and keeps a bare CR inside its line" (($crLines.Count -eq 2) -and ($crLines[1] -ceq "two`rstill two"))
    [System.IO.File]::WriteAllText($u8Card, 'only', (New-Object System.Text.UTF8Encoding($false)))
    $oneLine = Read-CardText -Path $u8Card -Lines
    Assert-True "a one-line card is an array of one line, not its characters" (($oneLine.Count -eq 1) -and ($oneLine[0] -ceq 'only'))
    [System.IO.File]::WriteAllText($u8Card, ('caf' + [char]0x00E9), (New-Object System.Text.UTF8Encoding($true)))
    Assert-True "Read-CardText leaves a BOM out of the text" ((Read-CardText -Path $u8Card) -ceq ('caf' + [char]0x00E9))
}
catch {
    Assert-True 'the card reader rows ran to the end' $false $_.Exception.Message
}
finally { Remove-Item -LiteralPath $u8Card -Force -ErrorAction SilentlyContinue }

# The side record a fetch leaves in pr-comments/ is a hub file the tool creates, so it
# carries the card byte contract: UTF-8 with no byte-order mark, LF. Run the real
# Write-P20PRCommentsRecord against a scratch hub and read the bytes back.
. (Join-Path $pkgRoot 'Scripts/Write-CardText.ps1')
$recFunc = [regex]::Match($sourceText, '(?s)function Write-P20PRCommentsRecord \{.*?\n\}\n')
Assert-True "Write-P20PRCommentsRecord is found in the script source" $recFunc.Success
Invoke-Expression $recFunc.Value
$recHub = Join-Path ([System.IO.Path]::GetTempPath()) ("prrec-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $recHub -Force | Out-Null
$savedRecCfg = $global:P20Config
$savedRecConsts = $script:Consts
try {
    $global:P20Config = [pscustomobject]@{ PromptsRoot = $recHub; PromptsFolder = 'org' }
    $script:Consts = [pscustomobject]@{ tokens = [pscustomobject]@{ prUrl = 'PR URL:' } }
    Write-P20PRCommentsRecord -PullRequestId 42 -Title 'A title' -Url 'https://example.test/pr/42' -Repository 'repo' -Count 3 | Out-Null
    $recFiles = @(Get-ChildItem -Path (Join-Path $recHub 'org/pr-comments') -Filter '*-PR42.md' -ErrorAction SilentlyContinue)
    Assert-True "the fetch writes one pr-comments record" ($recFiles.Count -eq 1)
    if ($recFiles.Count -eq 1) {
        $recBytes = [System.IO.File]::ReadAllBytes($recFiles[0].FullName)
        Assert-True "the record has no byte-order mark" (-not ($recBytes.Length -ge 3 -and $recBytes[0] -eq 0xEF -and $recBytes[1] -eq 0xBB -and $recBytes[2] -eq 0xBF))
        Assert-True "the record has no carriage return" (-not ($recBytes -contains 13))
        Assert-True "the record carries the fetched count" ([System.Text.Encoding]::UTF8.GetString($recBytes) -match 'Comments: 3')
        Assert-True "the record's name carries the repository, since a PR number is per repository" ($recFiles[0].Name -match '^\d{4}-\d{2}-\d{2}-repo-PR42\.md$') $recFiles[0].Name
    }
    # Nothing overwrites a record: a second fetch the same day adds to it.
    Write-P20PRCommentsRecord -PullRequestId 42 -Title 'A title' -Url 'https://example.test/pr/42' -Repository 'repo' -Count 5 | Out-Null
    $recFiles = @(Get-ChildItem -LiteralPath (Join-Path $recHub 'org/pr-comments') -Filter '*-PR42.md' -ErrorAction SilentlyContinue)
    $recAgain = if ($recFiles.Count -eq 1) { [System.IO.File]::ReadAllText($recFiles[0].FullName) } else { '' }
    Assert-True "a second fetch the same day adds to the record: one file, the first count kept and the second added" (
        $recFiles.Count -eq 1 -and $recAgain -match 'Comments: 3' -and $recAgain -match 'Comments: 5' -and
        ([regex]::Matches($recAgain, '(?m)^Fetched: ').Count -eq 2) -and $recAgain -match '(?m)^# PR 42 - A title$') $recAgain
    $recAgainBytes = if ($recFiles.Count -eq 1) { [System.IO.File]::ReadAllBytes($recFiles[0].FullName) } else { [byte[]]@() }
    Assert-True "and the record is still LF only, no byte-order mark" (
        $recAgainBytes.Length -gt 0 -and -not ($recAgainBytes -contains 13) -and
        -not ($recAgainBytes.Length -ge 3 -and $recAgainBytes[0] -eq 0xEF -and $recAgainBytes[1] -eq 0xBB -and $recAgainBytes[2] -eq 0xBF))
    # The same PR number in another repository is another record.
    Write-P20PRCommentsRecord -PullRequestId 42 -Title 'Other' -Url 'https://example.test/other/pr/42' -Repository 'acme/other' -Count 1 | Out-Null
    $recNames = @(Get-ChildItem -LiteralPath (Join-Path $recHub 'org/pr-comments') -Filter '*-PR42.md' | ForEach-Object { $_.Name } | Sort-Object)
    Assert-True "PR 42 in a second repository the same day is a second record, named for that repository" (
        $recNames.Count -eq 2 -and @($recNames | Where-Object { $_ -match '-acme-other-PR42\.md$' }).Count -eq 1) ($recNames -join ', ')
    $firstAfter = [System.IO.File]::ReadAllText((Join-Path (Join-Path $recHub 'org/pr-comments') ($recNames | Where-Object { $_ -match '-repo-PR42\.md$' })))
    Assert-True "and the first repository's record is untouched by it" ($firstAfter -eq $recAgain)
}
catch {
    Assert-True 'the cases ran to the end without a terminating error' $false $_.Exception.Message
}
finally {
    $global:P20Config = $savedRecCfg
    $script:Consts = $savedRecConsts
    Remove-Item -Path $recHub -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host ""

# ── The agentic workflow link ────────────────────────────────────────────────
# The card lives in the hub -- a separate repo at an arbitrary depth -- while
# ado-comments.prompt.md ships with this package. The link used to be the
# hardcoded string "../../agentic/ado-comments.prompt.md", which was correct only
# while both sat in one repo and has pointed at nothing in every hub card since.
#
# Nothing caught it because a wrong relative link is still a valid line of
# markdown. These tests check the thing that actually matters: does the emitted
# path resolve to the file, from a directory at a depth nobody chose in advance.

# One file builds these lines and refreshes them, and Get-PRComments reads it
# rather than carrying its own copy of Resolve-P20PackageLink -- the second copy
# was in New-PromptFromWorkItem.ps1 and the two could drift.
#
Assert-True "Get-PRComments reads the shared link builder" `
    ($sourceText -match "Repair-CardLinks\.ps1")
Assert-True "Get-PRComments carries no second copy of Resolve-P20PackageLink" `
    (-not ($sourceText -match '(?s)function Resolve-P20PackageLink \{'))

. (Join-Path $pkgRoot 'Scripts/Repair-CardLinks.ps1')
Assert-True "the shared file supplies Resolve-P20PackageLink with no module loaded" `
    ([bool](Get-Command Resolve-P20PackageLink -ErrorAction SilentlyContinue))

$workflowPath = Join-Path $pkgRoot 'agentic/ado-comments.prompt.md'
Assert-True "the ado-comments workflow ships with the package" (Test-Path $workflowPath)

# A hub at a depth deliberately unlike the package's own layout.
$fakeHub = Join-Path ([System.IO.Path]::GetTempPath()) ("pkglink-" + [guid]::NewGuid().ToString('N'))
$fakeCardDir = Join-Path $fakeHub 'someone/someorg/current'
New-Item -ItemType Directory -Path $fakeCardDir -Force | Out-Null

$computed = Resolve-P20PackageLink -TargetPath $workflowPath -FromDirectory $fakeCardDir `
    -Fallback '../../agentic/ado-comments.prompt.md'

Assert-Relative "computed workflow link resolves to the real file" `
    (Test-Path (Join-Path $fakeCardDir $computed))
Assert-Relative "computed workflow link is not the old hardcoded depth" `
    ($computed -ne '../../agentic/ado-comments.prompt.md')
Assert-True "computed workflow link uses forward slashes" `
    (-not $computed.Contains([char]92))

# The console path passes no directory at all. A Mandatory parameter rejected
# null before the fallback could run, so the handled case threw instead.
$noDir = $null
try {
    $noDir = Resolve-P20PackageLink -TargetPath $workflowPath -FromDirectory $null -Fallback 'FALLBACK'
}
catch { $noDir = "THREW: $($_.Exception.Message)" }
Assert-True "a missing directory returns the fallback rather than throwing" ($noDir -eq 'FALLBACK')

$gone = Resolve-P20PackageLink -TargetPath (Join-Path $pkgRoot 'agentic/not-a-file.md') `
    -FromDirectory $fakeCardDir -Fallback 'FALLBACK'
Assert-True "a missing target returns the fallback" ($gone -eq 'FALLBACK')

Remove-Item $fakeHub -Recurse -Force -ErrorAction SilentlyContinue

# And the string itself must not come back. Get-PRComments emits no link text of
# its own at all now -- it asks the builder for the line.
Assert-True "Get-PRComments emits no literal workflow link" `
    (-not ($sourceText -match 'Triage these with the \['))
Assert-True "Get-PRComments asks the builder for the line" `
    ($sourceText -match 'New-P20WorkflowLine')

# -- A work item finds its own card, never one whose name merely contains it --
. (Join-Path $pkgRoot 'Scripts/Resolve-CardName.ps1')
$fm = [regex]::Match($sourceText, "(?s)function Find-P20CardForWorkItem \{.*?\n\}")
Assert-True "Find-P20CardForWorkItem is in the script" $fm.Success
Assert-True "Get-PRComments reads the one card-filename rule" ($sourceText -match 'Resolve-CardName\.ps1')
if ($fm.Success) {
    Invoke-Expression $fm.Value
    $cardDir = Join-Path ([System.IO.Path]::GetTempPath()) ("cardmatch-" + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $cardDir -Force | Out-Null
    foreach ($n in @('Task140-fix-39-bugs.prompt.md', '39-real.prompt.md', 'Feat-402-x.prompt.md')) {
        [System.IO.File]::WriteAllText((Join-Path $cardDir $n), 'x')
    }
    $files = @(Get-ChildItem -LiteralPath $cardDir -Filter '*.prompt.md' -File)
    $hit39 = @(Find-P20CardForWorkItem -PromptFiles $files -WorkItemId '39' -Config $null)
    Assert-True "work item 39 picks 39-real, not Task140-fix-39-bugs" ($hit39.Count -eq 1 -and $hit39[0].Name -eq '39-real.prompt.md')
    $hit402 = @(Find-P20CardForWorkItem -PromptFiles $files -WorkItemId '402' -Config $null)
    Assert-True "work item 402 matches Feat-402-x" ($hit402.Count -eq 1 -and $hit402[0].Name -eq 'Feat-402-x.prompt.md')
    Remove-Item -LiteralPath $cardDir -Recurse -Force -ErrorAction SilentlyContinue
}

# -- The link follows the card, not the machine that wrote it -----------------
# Every hub card written before a hub reorganisation had one `../` too many,
# and the only fix was counting them by hand. A card is now REFRESHED from
# wherever it currently sits.

# -- A thread is a conversation, not its opening remark -------------------------
# The script used to keep comments[0] and deduplicated on THREAD id, so a
# reviewer's follow-up inside a thread the card already had was skipped as a
# duplicate on every later run.
# The three functions that decide what a thread adds to a card are pure, so they
# are loaded out of the script the same way Test-IsActionableThread is.

Write-Host "-- Follow-up comments reach the card ------------------" -ForegroundColor Cyan

foreach ($fn in @('Get-P20ThreadTextComments', 'Get-P20RecordedComments', 'Get-P20ThreadDelta')) {
    $m = [regex]::Match($sourceText, "(?s)function $fn \{.*?\n\}")
    Assert-True "$fn is in the script" $m.Success
    if ($m.Success) { Invoke-Expression $m.Value }
}

function New-ThreadComment {
    param([int]$Id, [string]$DisplayName, [string]$Content, [string]$Type = 'text', [bool]$Deleted = $false)
    return [PSCustomObject]@{
        id            = $Id
        author        = [PSCustomObject]@{ displayName = $DisplayName }
        content       = $Content
        commentType   = $Type
        isDeleted     = $Deleted
        publishedDate = '2026-06-16T00:00:00Z'
    }
}

$conversation = [PSCustomObject]@{
    id            = 874
    status        = 'active'
    threadContext = [PSCustomObject]@{ filePath = '/src/Foo.cs'; rightFileStart = [PSCustomObject]@{ line = 42 } }
    properties    = $null
    comments      = @(
        (New-ThreadComment 1 'A Reviewer' 'This null check looks wrong.'),
        (New-ThreadComment 2 'The Engineer' 'Fixed in abc1234.'),
        (New-ThreadComment 3 'A Reviewer' 'That fix is not enough, see line 40.'),
        (New-ThreadComment 4 'Azure DevOps' 'The Engineer updated the status to fixed' 'system'),
        (New-ThreadComment 5 'A Reviewer' 'withdrawn' 'text' $true),
        (New-ThreadComment 6 'A Reviewer' '   ')
    )
}

$text = @(Get-P20ThreadTextComments $conversation)
Assert-True 'system, deleted and empty comments are not conversation' ($text.Count -eq 3) "got $($text.Count)"

# (1) A thread the card has never seen: the opener, and every later comment.
$d = Get-P20ThreadDelta -Thread $conversation -Recorded @{}
Assert-True 'an unseen thread is new' ($d.Kind -eq 'new') $d.Kind
Assert-True 'its opener is comment 1' ($d.Opener.Id -eq 1)
Assert-True 'and its two replies come with it' (@($d.FollowUps).Count -eq 2 -and @($d.FollowUps)[1].Comment.content -match 'not enough')

# (2) THE BUG. A card written by the old version holds the thread and nothing
# else -- and the old version only ever wrote the opener. The replies it dropped
# are recovered, once.
$legacyCard = "## PR Review Comments (PR 81)`n### Comment 1 (Thread 874)`nComment: This null check looks wrong.`nReply: `n"
$rec = Get-P20RecordedComments -FileContent $legacyCard
Assert-True 'a legacy card knows the thread' ($rec.ContainsKey([long]874))
$d = Get-P20ThreadDelta -Thread $conversation -Recorded $rec
Assert-True 'a known thread with unseen replies is a follow-up, not a duplicate' ($d.Kind -eq 'follow-up') $d.Kind
Assert-True 'the opener is NOT written again' ($null -eq $d.Opener)
Assert-True 'both dropped replies are recovered' ((@($d.FollowUps) | ForEach-Object { $_.Id }) -join ',' -eq '2,3')

# (3) Partly caught up: reply 2 is in the card, reply 3 is not.
$partCard = $legacyCard + "### Comment 2 (Thread 874)`nFollow-up: (Thread 874 / Comment 2) -- a later comment in this thread`nComment: Fixed in abc1234.`n"
$d = Get-P20ThreadDelta -Thread $conversation -Recorded (Get-P20RecordedComments -FileContent $partCard)
Assert-True 'only the reply the card lacks is added' ((@($d.FollowUps) | ForEach-Object { $_.Id }) -join ',' -eq '3')

# (4) Idempotent: everything recorded, nothing to add -- run it a hundred times.
$fullCard = $partCard + "### Comment 3 (Thread 874)`nFollow-up: (Thread 874 / Comment 3) -- a later comment in this thread`n"
$d = Get-P20ThreadDelta -Thread $conversation -Recorded (Get-P20RecordedComments -FileContent $fullCard)
Assert-True 'a fully recorded thread adds nothing' ($d.Kind -eq 'known' -and @($d.FollowUps).Count -eq 0) $d.Kind

# (5) A thread that reached the file as PROSE first is still known: its opener
# must not come back as a fake new comment (the rule the old dedup existed for).
$proseCard = "Reviewer summary: see thread **874** -- resolved by hand.`n"
$d = Get-P20ThreadDelta -Thread $conversation -Recorded (Get-P20RecordedComments -FileContent $proseCard)
Assert-True 'a prose mention makes the thread known' ($d.Kind -eq 'follow-up' -and $null -eq $d.Opener) $d.Kind

# (6) An id is not a substring: thread 87 is not thread 874.
$rec87 = Get-P20RecordedComments -FileContent "### Comment 1 (Thread 87)`n"
Assert-True 'thread 87 in the card does not make thread 874 known' (-not $rec87.ContainsKey([long]874))

# (6b) A number is ASCII digits: Arabic-Indic and full-width ones are no thread and
# no comment, and reading them neither throws nor records a key.
$arabic = -join ([char]0x0668, [char]0x0667, [char]0x0664)
$fullWidth = -join ([char]0xFF18, [char]0xFF17, [char]0xFF14)
$otherDigits = "### Comment 1 (Thread $arabic)`nreviewer thread **$fullWidth**`nFollow-up: (Thread $arabic / Comment $([char]0x0662))`n"
$recOther = $null
$threw = $false
try { $recOther = Get-P20RecordedComments -FileContent $otherDigits } catch { $threw = $true }
Assert-True 'a thread or comment number in other scripts does not throw' (-not $threw)
Assert-True 'and records no thread' (@($recOther.Keys).Count -eq 0) "got $(@($recOther.Keys).Count)"

# (7) A follow-up token belongs to ITS thread: (Thread 900 / Comment 2) says
# nothing about thread 874's comment 2.
$otherCard = $legacyCard + "Follow-up: (Thread 900 / Comment 2) -- a later comment in this thread`n"
$d = Get-P20ThreadDelta -Thread $conversation -Recorded (Get-P20RecordedComments -FileContent $otherCard)
Assert-True "another thread's token does not hide this thread's reply" ((@($d.FollowUps) | ForEach-Object { $_.Id }) -join ',' -eq '2,3')

# (8) A payload with no comment ids falls back to position.
$noIds = [PSCustomObject]@{
    id = 5; status = 'active'; threadContext = $null; properties = $null
    comments = @(
        [PSCustomObject]@{ author = [PSCustomObject]@{ displayName = 'A' }; content = 'one' },
        [PSCustomObject]@{ author = [PSCustomObject]@{ displayName = 'B' }; content = 'two' }
    )
}
$d = Get-P20ThreadDelta -Thread $noIds -Recorded @{ 5 = @() }
Assert-True 'comments without ids are numbered by position' ((@($d.FollowUps) | ForEach-Object { $_.Id }) -join ',' -eq '2')
Assert-True 'thread 87 in the card IS known as itself (the row above is not vacuous)' ($rec87.ContainsKey([long]87))

# (8b) A GitHub id is past the 32-bit range. [int] threw on it; the reader and
# the delta carry [long], and a recorded follow-up of that size is still found.
$bigThread = [PSCustomObject]@{
    id = 2412345678; status = 'review comment'; threadContext = $null; properties = $null
    comments = @((New-ThreadComment 1 'A' 'opener'), (New-ThreadComment 2 'B' 'reply'))
}
$bigThread.comments[0].id = 2412345678; $bigThread.comments[1].id = 2412345999
$d = Get-P20ThreadDelta -Thread $bigThread -Recorded @{}
Assert-True 'a thread id past 32 bits is read, not thrown on' ($d.Kind -eq 'new' -and $d.Opener.Id -eq 2412345678)
$bigCard = "### Comment 1 (Thread 2412345678)`nFollow-up: (Thread 2412345678 / Comment 2412345999) -- a later comment in this thread`n"
$d = Get-P20ThreadDelta -Thread $bigThread -Recorded (Get-P20RecordedComments -FileContent $bigCard)
Assert-True 'and its recorded follow-up of that size makes it known' ($d.Kind -eq 'known') $d.Kind

# (9) The WRITER and the READER agree on the token. The reader's regex is the
# only thing that makes a follow-up idempotent, so the line the script writes
# is pulled out of the source and read back with the script's own reader.
$writerLine = [regex]::Match($sourceText, '\$md \+= "(Follow-up: \(Thread \$threadId / Comment \$\(\$w\.Item\.Id\)\)[^"]*)"')
Assert-True 'the script writes a Follow-up token line' $writerLine.Success
if ($writerLine.Success) {
    $rendered = $writerLine.Groups[1].Value.Replace('$threadId', '874').Replace('$($w.Item.Id)', '3')
    $back = Get-P20RecordedComments -FileContent "### Comment 9 (Thread 874)`n$rendered`n"
    Assert-True 'and the reader finds exactly that comment in it' (@($back[[long]874]) -contains 3) $rendered
}

# (10) Every block keeps the heading the agent and the web UI split on.
Assert-True 'a follow-up uses the same "### Comment N (Thread T)" heading as an opener' `
    (([regex]::Matches($sourceText, '\$md \+= "### Comment \$commentNum \(Thread \$threadId\)"')).Count -eq 1)

Write-Host ""
Write-Host "-- ReplyPR writes the reply into the card -------------" -ForegroundColor Cyan

# One writer for a thread's Reply: slot (Scripts/Set-CardReply.ps1). ReplyPR
# posted to ADO and stopped; the slot GetPRComments wrote stayed empty.
#
. (Join-Path $pkgRoot 'Scripts/Set-CardReply.ps1')
$replyCard = Join-Path ([System.IO.Path]::GetTempPath()) ("reply-" + [guid]::NewGuid().ToString('N') + '.prompt.md')
try {
    $replyBody = "# Bug 140: a card`r`n`r`n## PR Review Comments`r`n`r`n### Comment 1 (Thread 77)`r`nReviewer/Bot: Sam`r`nStatus: active`r`nComment: rename this`r`nDecision: take / reject / modify`r`nReply: `r`n`r`n---`r`n`r`n### Comment 2 (Thread 78)`r`nStatus: active`r`nComment: and this`r`nDecision: take / reject / modify`r`nReply: `r`n`r`n---`r`n"
    [System.IO.File]::WriteAllText($replyCard, $replyBody, (New-Object System.Text.UTF8Encoding($false)))
    Assert-True "the thread's empty slot is filled, and its status set" (Set-P20CardReply -Path $replyCard -ThreadId 77 -Reply "Done in abc1234." -Status fixed)
    $filled = [System.IO.File]::ReadAllText($replyCard)
    Assert-True "the reply is in thread 77's block" ($filled -match "\(Thread 77\)\r\nReviewer/Bot: Sam\r\nStatus: fixed\r\nComment: rename this\r\nDecision: take / reject / modify\r\nReply: Done in abc1234\.") $filled
    Assert-True "thread 78 is untouched" ($filled -match "(?s)\(Thread 78\)\r\nStatus: active\r\n.*?Reply: \r\n") $filled
    Assert-True "the card kept its CRLF endings" (-not ($filled -replace "`r`n", '').Contains("`n")) $filled
    Assert-True "a second reply to an answered thread finds no slot and writes nothing" (-not (Set-P20CardReply -Path $replyCard -ThreadId 77 -Reply "again"))
    Assert-True "an unknown thread writes nothing" (-not (Set-P20CardReply -Path $replyCard -ThreadId 999 -Reply "nobody"))
    Assert-True "and the file is byte-for-byte what the one write left" ([System.IO.File]::ReadAllText($replyCard) -eq $filled)
    # The script itself resolves the card by the PR URL line, through the one
    # helper, when run under the module; that path needs ADO and is Gate 6's.
    Assert-True "Send-PRReply.ps1 dot-sources the one writer" ((Get-Content (Join-Path $pkgRoot 'Scripts/Send-PRReply.ps1') -Raw) -match "Set-CardReply\.ps1")
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-Item $replyCard -Force -ErrorAction SilentlyContinue }

Write-Host ""
Write-Host "-- The Posted: line: the shared table, through the one writer --" -ForegroundColor Cyan

# Tests/fixtures/pr-comments/posted.json is also asserted by Tests/test_pr_comments_posted.py
# (the agent serves a comment open or resolved by it). Here: the writer, row by row,
# on a card with LF endings and again on one with CRLF.
$postedTable = Get-Content -LiteralPath (Join-Path $scriptDir 'fixtures/pr-comments/posted.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$postedToken = (Get-P20Consts).tokens.posted
Assert-True "the Posted: token is the contract's" ($postedToken -eq 'Posted:')
Assert-True "GetPRComments writes the Posted: line under Reply:, from the contract's token" `
    ($sourceText -match '\$md \+= "Reply: "\s+\$md \+= "\$\(\$script:Consts\.tokens\.posted\) "')
foreach ($eol in @("`n", "`r`n")) {
    $eolName = if ($eol -eq "`n") { 'LF' } else { 'CRLF' }
    foreach ($row in @($postedTable.replies)) {
        $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("posted-" + [guid]::NewGuid().ToString('N') + '.prompt.md')
        try {
            $head = @('# Bug 1: a card', '', '## PR Review Comments (PR 9)', '', '### Comment 1 (Thread 77)')
            $tail = @('', '---', '', '### Comment 2 (Thread 78)', 'Decision: take / reject / modify', 'Reply: ', 'Posted: ', '', '---', '')
            $text = (@($head) + @($row.lines) + @($tail)) -join $eol
            [System.IO.File]::WriteAllText($tmp, $text, (New-Object System.Text.UTF8Encoding($false)))
            $state = Get-P20CardReplyState -Path $tmp -ThreadId 77
            Assert-True "[$eolName] $($row.name): the state before a post is $($row.state)" ($state.State -eq $row.state) ($state | Out-String)
            $wrote = Set-P20CardReply -Path $tmp -ThreadId 77 -Reply $row.replyIn -PostedDate '2026-12-22'
            $after = [System.IO.File]::ReadAllText($tmp)
            if ($row.result -eq 'filled') {
                Assert-True "[$eolName] $($row.name): the writer wrote" $wrote
                $want = (@($head) + @($row.after) + @($tail)) -join $eol
                Assert-True "[$eolName] $($row.name): the block is exactly the table's, endings kept" ($after -ceq $want) $after
            }
            else {
                Assert-True "[$eolName] $($row.name): nothing written" (-not $wrote -and $after -ceq $text) $after
            }
            if ($row.result -eq 'posted') {
                Assert-True "[$eolName] $($row.name): the state names the day" ($state.PostedDate -eq '2026-12-01') ($state | Out-String)
            }
        }
        finally { Remove-Item $tmp -Force -ErrorAction SilentlyContinue }
    }
}
# A thread with two unposted blocks (a later round): the reply goes to the block that drafted it.
foreach ($eol in @("`n", "`r`n")) {
    $eolName = if ($eol -eq "`n") { 'LF' } else { 'CRLF' }
    $mkCard = {
        param($blocks)
        $out = @('# Bug 1: a card', '', '## PR Review Comments (PR 9)', '')
        $n = 1
        foreach ($b in $blocks) { $out += @("### Comment $n (Thread 77)") + @($b) + @('', '---', ''); $n += 2 }
        ($out -join $eol)
    }
    foreach ($row in @($postedTable.twoBlocks)) {
        $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("posted2-" + [guid]::NewGuid().ToString('N') + '.prompt.md')
        try {
            $before = & $mkCard @($row.blocks | ForEach-Object { , @($_) })
            [System.IO.File]::WriteAllText($tmp, $before, (New-Object System.Text.UTF8Encoding($false)))
            $wrote = Set-P20CardReply -Path $tmp -ThreadId 77 -Reply $row.replyIn -PostedDate '2026-12-22'
            $want = & $mkCard @($row.after | ForEach-Object { , @($_) })
            $got = [System.IO.File]::ReadAllText($tmp)
            Assert-True "[$eolName] two blocks: $($row.name)" ($wrote -and $got -ceq $want) $got
        }
        finally { Remove-Item $tmp -Force -ErrorAction SilentlyContinue }
    }
    # Resolve on the later comment, then on the earlier one: both end posted, each with its own reply.
    $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("posted3-" + [guid]::NewGuid().ToString('N') + '.prompt.md')
    try {
        $row = $postedTable.twoBlocks[0]
        [System.IO.File]::WriteAllText($tmp, (& $mkCard @($row.blocks | ForEach-Object { , @($_) })), (New-Object System.Text.UTF8Encoding($false)))
        $w1 = Set-P20CardReply -Path $tmp -ThreadId 77 -Reply 'B' -PostedDate '2026-12-22'
        $w2 = Set-P20CardReply -Path $tmp -ThreadId 77 -Reply 'A' -PostedDate '2026-12-22'
        $final = [System.IO.File]::ReadAllText($tmp)
        $b1 = @('Status: active', 'Comment: rename this', 'Decision: take', 'Reply: A', 'Posted: 2026-12-22')
        $b2 = @('Status: active', 'Comment: rename this', 'Decision: reject', 'Reply: B', 'Posted: 2026-12-22')
        $wantBoth = & $mkCard @($b1, $b2 | ForEach-Object { , @($_) })
        Assert-True "[$eolName] two blocks: Resolve on Comment 3 and then on Comment 1 posts each its own reply" ($w1 -and $w2 -and $final -ceq $wantBoth) $final
        Assert-True "[$eolName] two blocks: nothing unposted is left, so a third post is refused" ((Get-P20CardReplyState -Path $tmp -ThreadId 77).State -eq 'posted')
    }
    finally { Remove-Item $tmp -Force -ErrorAction SilentlyContinue }
}
# -Comment names the block: a thread in two rounds, a reply for round 2 lands in round 2.
foreach ($eol in @("`n", "`r`n")) {
    $eolName = if ($eol -eq "`n") { 'LF' } else { 'CRLF' }
    $mkRounds = {
        param($r1, $r2)
        (@('# Bug 1: a card', '', '## PR Review Comments (PR 9)', '',
            '### Comment 1 (Thread 77)', 'Status: active', "Reply: $r1", 'Posted: ', '', '---', '',
            '### Comment 2 (Thread 77)', 'Status: active', "Reply: $r2", 'Posted: ', '', '---', '',
            '### Comment 3 (Thread 88)', 'Status: active', 'Reply: ', 'Posted: ', '', '---', '') -join $eol)
    }
    $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("comment-" + [guid]::NewGuid().ToString('N') + '.prompt.md')
    try {
        $before = & $mkRounds '' ''
        # Without -Comment the first open block takes the reply: the behaviour the number exists to override.
        [System.IO.File]::WriteAllText($tmp, $before, (New-Object System.Text.UTF8Encoding($false)))
        $null = Set-P20CardReply -Path $tmp -ThreadId 77 -Reply 'R' -PostedDate '2026-12-22'
        $wantFirst = (& $mkRounds 'R' '').Replace("Reply: R${eol}Posted: ", "Reply: R${eol}Posted: 2026-12-22")
        Assert-True "[$eolName] no -Comment: the first open block of the thread is filled (unchanged behaviour)" `
            ([System.IO.File]::ReadAllText($tmp) -ceq $wantFirst) ([System.IO.File]::ReadAllText($tmp))
        [System.IO.File]::WriteAllText($tmp, $before, (New-Object System.Text.UTF8Encoding($false)))
        Assert-True "[$eolName] -Comment 2 writes" (Set-P20CardReply -Path $tmp -ThreadId 77 -Reply 'R2' -Status fixed -PostedDate '2026-12-22' -Comment 2)
        $got = [System.IO.File]::ReadAllText($tmp)
        $want = (& $mkRounds '' 'R2').Replace("Reply: R2${eol}Posted: ", "Reply: R2${eol}Posted: 2026-12-22")
        $want = $want.Replace("### Comment 2 (Thread 77)${eol}Status: active", "### Comment 2 (Thread 77)${eol}Status: fixed")
        Assert-True "[$eolName] -Comment 2: block 2 is filled, block 1 and thread 88 are untouched, endings kept" ($got -ceq $want) $got
        Assert-True "[$eolName] -Comment 2 again: the block is posted, nothing is written" ((-not (Set-P20CardReply -Path $tmp -ThreadId 77 -Reply 'again' -Comment 2)) -and ([System.IO.File]::ReadAllText($tmp) -ceq $got))
        Assert-True "[$eolName] state of Comment 1 is still open, of Comment 2 posted" ((Get-P20CardReplyState -Path $tmp -ThreadId 77 -Comment 1).State -eq 'open' -and (Get-P20CardReplyState -Path $tmp -ThreadId 77 -Comment 2).State -eq 'posted')
        Assert-True "[$eolName] Test-P20CardComment: ok" ((Test-P20CardComment -Path $tmp -ThreadId 77 -Comment 2).Result -eq 'ok')
        Assert-True "[$eolName] Test-P20CardComment: unknown number" ((Test-P20CardComment -Path $tmp -ThreadId 77 -Comment 9).Result -eq 'missing')
        Assert-True "[$eolName] Test-P20CardComment: a block with a Reply: line says so" ((Test-P20CardComment -Path $tmp -ThreadId 77 -Comment 1).HasReply)
        $noReply = $got -replace "(?m)^Reply: R2\r?\n", ''
        [System.IO.File]::WriteAllText($tmp, $noReply, (New-Object System.Text.UTF8Encoding($false)))
        Assert-True "[$eolName] Test-P20CardComment: a block with no Reply: line says so, and the writer finds no slot" ((-not (Test-P20CardComment -Path $tmp -ThreadId 77 -Comment 2).HasReply) -and (-not (Set-P20CardReply -Path $tmp -ThreadId 77 -Reply 'x' -Comment 2)) -and ([System.IO.File]::ReadAllText($tmp) -ceq $noReply))
        [System.IO.File]::WriteAllText($tmp, $got, (New-Object System.Text.UTF8Encoding($false)))
        $other = Test-P20CardComment -Path $tmp -ThreadId 77 -Comment 3
        Assert-True "[$eolName] Test-P20CardComment: another thread's block names that thread" ($other.Result -eq 'otherThread' -and $other.Thread -eq '88')
    }
    finally { Remove-Item $tmp -Force -ErrorAction SilentlyContinue }
}
Assert-True "ReplyPR names the comment when -Comment names a posted block" `
    ((Get-Content (Join-Path $pkgRoot 'Scripts/Send-PRReply.ps1') -Raw) -match 'Comment \$Comment \(thread \$CardThread\)')
Assert-True "ReplyPR refuses a posted thread before it posts, naming the day, exit 2" `
    ((Get-Content (Join-Path $pkgRoot 'Scripts/Send-PRReply.ps1') -Raw) -match 'was already posted on \$\(\$state\.PostedDate\)')

Write-Host ""
Write-Host "-- The extension folder: a tuned prompt wins here, the package stays generic --" -ForegroundColor Cyan

# One resolver (Scripts/Resolve-AgenticPrompt.ps1): the configured folder's copy
# when it has the file, the package's otherwise, and nothing at all changes when
# no folder is set.
$extRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("agentic-ext-" + [guid]::NewGuid().ToString('N'))
try {
    $extPkg = Join-Path $extRoot 'pkg'
    $extHub = Join-Path $extRoot 'hub'
    New-Item -ItemType Directory -Path (Join-Path $extPkg 'Scripts'), (Join-Path $extPkg 'agentic'), (Join-Path $extHub 'mine') -Force | Out-Null
    foreach ($h in @('Resolve-AgenticPrompt.ps1', 'Resolve-HubConfig.ps1', 'Get-Consts.ps1', 'Write-ConfigParseWarning.ps1')) { Copy-Item (Join-Path $pkgRoot "Scripts/$h") (Join-Path $extPkg "Scripts/$h") }
    Copy-Item (Join-Path $pkgRoot 'consts.json') (Join-Path $extPkg 'consts.json')
    $utf8 = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText((Join-Path $extPkg 'agentic/pr-review.prompt.md'), "# shipped review`n", $utf8)
    [System.IO.File]::WriteAllText((Join-Path $extPkg 'agentic/ado-comments.prompt.md'), "# shipped comments`n", $utf8)
    [System.IO.File]::WriteAllText((Join-Path $extHub 'mine/pr-review.prompt.md'), "# my tuned review`n", $utf8)
    [System.IO.File]::WriteAllText((Join-Path $extPkg 'config.default.json'), '{ "promptsRoot": "", "agenticExtensionPath": "" }', $utf8)
    $savedCfg = $global:P20Config
    $savedRoot = $env:PROMPTS_ROOT
    $global:P20Config = $null
    $env:PROMPTS_ROOT = $extHub
    . (Join-Path $extPkg 'Scripts/Resolve-AgenticPrompt.ps1')

    $unset = Resolve-P20AgenticPrompt -Name 'pr-review.prompt.md' -PackageRoot $extPkg
    Assert-True "no folder set: the package copy, as it always was" ($unset.Source -eq 'package' -and $unset.Path -eq (Join-Path (Join-Path $extPkg 'agentic') 'pr-review.prompt.md')) ($unset | ConvertTo-Json -Compress)

    [System.IO.File]::WriteAllText((Join-Path $extPkg 'config.local.json'), '{ "agenticExtensionPath": "mine" }', $utf8)
    $tuned = Resolve-P20AgenticPrompt -Name 'pr-review.prompt.md' -PackageRoot $extPkg
    Assert-True "a hub-relative folder that carries the file wins" ($tuned.Source -eq 'extension' -and ([System.IO.File]::ReadAllText($tuned.Path)) -match 'my tuned review') ($tuned | ConvertTo-Json -Compress)
    $sibling = Resolve-P20AgenticPrompt -Name 'ado-comments.prompt.md' -PackageRoot $extPkg
    Assert-True "a name the folder does not carry falls back to the package" ($sibling.Source -eq 'package' -and $sibling.Path -like '*agentic*ado-comments.prompt.md') ($sibling | ConvertTo-Json -Compress)

    [System.IO.File]::WriteAllText((Join-Path $extPkg 'config.local.json'), ('{ "agenticExtensionPath": "' + (($extHub -replace '\\', '/') + '/mine') + '" }'), $utf8)
    $absolute = Resolve-P20AgenticPrompt -Name 'pr-review.prompt.md' -PackageRoot $extPkg
    Assert-True "an absolute folder works the same way" ($absolute.Source -eq 'extension') ($absolute | ConvertTo-Json -Compress)

    [System.IO.File]::WriteAllText((Join-Path $extPkg 'config.local.json'), '{ "agenticExtensionPath": "not-there" }', $utf8)
    $missingDir = Resolve-P20AgenticPrompt -Name 'pr-review.prompt.md' -PackageRoot $extPkg
    Assert-True "a folder that does not exist changes nothing" ($missingDir.Source -eq 'package') ($missingDir | ConvertTo-Json -Compress)
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally {
    $global:P20Config = $savedCfg
    if ($null -eq $savedRoot) { Remove-Item Env:\PROMPTS_ROOT -ErrorAction SilentlyContinue } else { $env:PROMPTS_ROOT = $savedRoot }
    Remove-Item $extRoot -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host ""
Write-Host "-- A tool-sent prompt: the instruction below the fence, nothing above it --" -ForegroundColor Cyan

# The shipped prompts open with frontmatter, so the fence is the first '---'
# line AFTER it. Read the real files, in both line endings: a Windows checkout
# is CRLF, and a split that only knew LF sent the person's prose to the model.
# The agent's suite asserts the same files through prompt_instruction().
. (Join-Path $pkgRoot 'Scripts/Resolve-AgenticPrompt.ps1')
foreach ($case in @(
        @{ Name = 'pr-review.prompt.md'; First = 'You are a code reviewer.'; Placeholder = '{diff}' }
        @{ Name = 'pr-suggest.prompt.md'; First = 'Analyze this PR code review comment'; Placeholder = '{comment_text}' }
    )) {
    $raw = [System.IO.File]::ReadAllText((Join-Path $pkgRoot "agentic/$($case.Name)")).Replace("`r`n", "`n")
    foreach ($ending in @("`n", "`r`n")) {
        $label = if ($ending -eq "`n") { 'LF' } else { 'CRLF' }
        $instruction = (Get-P20PromptInstruction -Text $raw.Replace("`n", $ending)).Trim()
        Assert-True "$($case.Name) ($label): the instruction starts at the fence" ($instruction.StartsWith($case.First)) $instruction.Substring(0, [Math]::Min(80, $instruction.Length))
        Assert-True "$($case.Name) ($label): its placeholder is in the instruction" ($instruction.Contains($case.Placeholder))
        Assert-True "$($case.Name) ($label): no frontmatter and no prose reach the model" (-not $instruction.Contains('description:') -and -not $instruction.Contains('is sent verbatim'))
    }
}
Assert-True "a file with no frontmatter fences on its first --- line" ((Get-P20PromptInstruction -Text "prose`n---`nsent") -eq 'sent')
Assert-True "a file with no fence is sent whole" ((Get-P20PromptInstruction -Text "just this") -eq 'just this')

Write-Host ""
Write-Host "-- Package links are refreshed, not frozen -----------" -ForegroundColor Cyan

$relinkHub = Join-Path ([System.IO.Path]::GetTempPath()) ("relink-" + [guid]::NewGuid().ToString('N'))
try {
    $deepDir = Join-Path $relinkHub 'someone/test/current'
    $shallowDir = Join-Path $relinkHub 'demo/current'
    New-Item -ItemType Directory -Path $deepDir -Force | Out-Null
    New-Item -ItemType Directory -Path $shallowDir -Force | Out-Null

    $card = Join-Path $deepDir '114-a-card.prompt.md'
    $body = (New-P20TemplateLine -TemplateName 'Bug.template.md' -CardDirectory $deepDir) + "`n`n" +
            "## Comments`n`n" + (New-P20WorkflowLine -CardDirectory $deepDir) + "`n"
    Write-CardText -Path $card -Content $body -New

    $written = Get-Content $card -Raw -Encoding UTF8
    $tplRel = [regex]::Match($written, '(?m)^> Template: \[[^\]]+\]\(([^)]*)\)').Groups[1].Value
    Assert-Relative "a freshly written template link resolves to the real file" `
        ((Test-Path (Join-Path $deepDir $tplRel)) -and $tplRel)

    Assert-True "refreshing an unchanged card writes nothing" `
        (-not (Repair-P20CardLinks -Path $card))

    # Now move the card one level shallower -- the hub reorganisation that broke
    # all six demo cards.
    $moved = Join-Path $shallowDir '114-a-card.prompt.md'
    Move-Item $card $moved
    # The frozen link now carries one `../` too many -- the exact shape all six
    # demo cards had after the hub reorganisation. (Whether an over-deep path
    # still happens to resolve depends on where the two trees sit relative to
    # the filesystem root, which is why the assertion is about the TEXT.)
    $staleTpl = [regex]::Match((Get-Content $moved -Raw -Encoding UTF8), '(?m)^> Template: \[[^\]]+\]\(([^)]*)\)').Groups[1].Value
    $staleHops = ([regex]::Matches($staleTpl, '\.\./')).Count

    Assert-Relative "the refresh reports that it changed the card" `
        (Repair-P20CardLinks -Path $moved)

    $after = Get-Content $moved -Raw -Encoding UTF8
    $newTpl = [regex]::Match($after, '(?m)^> Template: \[[^\]]+\]\(([^)]*)\)').Groups[1].Value
    $newWf = [regex]::Match($after, '\[ado-comments workflow\]\(([^)]*)\)').Groups[1].Value
    Assert-Relative "the refreshed template link resolves from the new folder" `
        ((Test-Path (Join-Path $shallowDir $newTpl)) -and $newTpl)
    Assert-Relative "the refreshed workflow link resolves from the new folder" `
        ((Test-Path (Join-Path $shallowDir $newWf)) -and $newWf)
    $newHops = ([regex]::Matches($newTpl, '\.\./')).Count
    Assert-Relative "the refreshed link climbs one level less than the frozen one" `
        ($newHops -eq ($staleHops - 1))
    Assert-True "a second refresh is a no-op" `
        (-not (Repair-P20CardLinks -Path $moved))

    # ...and back again: the rule is "wherever it is now", not "one level up".
    Move-Item $moved $card
    $null = Repair-P20CardLinks -Path $card
    $backTpl = [regex]::Match((Get-Content $card -Raw -Encoding UTF8), '(?m)^> Template: \[[^\]]+\]\(([^)]*)\)').Groups[1].Value
    Assert-Relative "moving the card back restores a link that resolves" `
        ((Test-Path (Join-Path $deepDir $backTpl)) -and $backTpl)

    # -- A CRLF card: the platform where hub moves happen -------------------
    # On Windows most cards are CRLF on disk. The template pattern could not
    # match one (its `$` could not step over the \r), and the workflow pattern
    # swallowed the \r and wrote the line back with a bare LF: links stayed
    # broken and every Sync left the card mixed.
    #
    Move-Item $card $moved
    $crlfText = (Get-Content $moved -Raw -Encoding UTF8) -replace "`r?`n", "`r`n"
    [System.IO.File]::WriteAllText($moved, $crlfText, (New-Object System.Text.UTF8Encoding($false)))
    Assert-Relative "a CRLF card with a stale link is repaired (reported changed)" (Repair-P20CardLinks -Path $moved)
    $crlfAfter = [System.IO.File]::ReadAllText($moved)
    Assert-True "the repaired card is CRLF on every line -- no bare LF anywhere" (-not ($crlfAfter -replace "`r`n", '').Contains("`n"))
    $crlfTpl = [regex]::Match($crlfAfter, '(?m)^> Template: \[[^\]]+\]\(([^)]*)\)').Groups[1].Value
    Assert-Relative "the CRLF card's template link now resolves" ((Test-Path (Join-Path $shallowDir $crlfTpl)) -and $crlfTpl)
    Assert-True "a second refresh of the CRLF card is a no-op" (-not (Repair-P20CardLinks -Path $moved))
    Move-Item $moved $card
    $null = Repair-P20CardLinks -Path $card

    # The writer itself: an edit keeps the file's endings whatever the caller
    # passed in, and a create is LF whatever the caller passed in.
    $endings = Join-Path $relinkHub 'endings.md'
    [System.IO.File]::WriteAllText($endings, "one`r`ntwo`r`n", (New-Object System.Text.UTF8Encoding($false)))
    Write-CardText -Path $endings -Content "one`ntwo`nthree`n"
    Assert-True "an edit with LF content keeps a CRLF file CRLF" ([System.IO.File]::ReadAllText($endings) -eq "one`r`ntwo`r`nthree`r`n")
    [System.IO.File]::WriteAllText($endings, "one`ntwo`n", (New-Object System.Text.UTF8Encoding($false)))
    Write-CardText -Path $endings -Content "one`r`ntwo`r`nthree`r`n"
    Assert-True "an edit with CRLF content keeps an LF file LF" ([System.IO.File]::ReadAllText($endings) -eq "one`ntwo`nthree`n")
    [System.IO.File]::WriteAllText($endings, "one`r`ntwo`nthree`r`n", (New-Object System.Text.UTF8Encoding($false)))
    Write-CardText -Path $endings -Content "x`ny`n"
    Assert-True "a mixed file is made consistent, as CRLF (it contained one)" ([System.IO.File]::ReadAllText($endings) -eq "x`r`ny`r`n")
    Write-CardText -Path $endings -Content "a`r`nb`r`n" -New
    Assert-True "a create is LF whatever the content carried" ([System.IO.File]::ReadAllText($endings) -eq "a`nb`n")

    # No guessed fallback: a package that cannot be found leaves the NAME, not
    # a legacy ../../templates/ path that is wrong for every toolkit hub.
    $orphan = New-P20TemplateLine -TemplateName 'NotAThing.template.md' -CardDirectory $deepDir
    Assert-True "an unfindable template is named, not guessed at" `
        ($orphan -eq '> Template: NotAThing.template.md')
    Assert-True "and carries no ../../templates/ fallback" `
        (-not ($orphan -match '\.\./'))
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally {
    Remove-Item $relinkHub -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host ""
Write-Host "-- Across drives a card names the file and keeps no machine path --" -ForegroundColor Cyan
# Resolve-Path -Relative has no answer between two drives (or onto a share) and
# returns the ABSOLUTE path, which a card would then keep and sync to a machine
# where it means nothing. The one builder falls back to the file's name instead,
# and the repair pass rebuilds a line that already holds a machine path.
#
# These cases need a hub on a different drive from the package. A machine whose
# temp folder is already on another drive has one. Otherwise, on Windows, `subst`
# makes one from a free letter and takes it away again. Where neither can be had
# the cases are skipped, and say so.

$xHub = $null
$xLetter = $null
$xBacking = $null
$xHow = ''
$xWhy = ''
if (-not $script:sameDrive) {
    $xHub = Join-Path ([System.IO.Path]::GetTempPath()) ("xdrive-" + [guid]::NewGuid().ToString('N'))
    $xHow = 'the temp folder is already on another drive'
}
elseif ([System.IO.Path]::DirectorySeparatorChar -ne [char]92) {
    $xWhy = 'this platform has one filesystem root, so a hub cannot be put on another drive'
}
elseif (-not (Get-Command subst.exe -ErrorAction SilentlyContinue)) {
    $xWhy = 'subst.exe is not available to make a second drive'
}
else {
    $xBacking = Join-Path ([System.IO.Path]::GetTempPath()) ("xdrive-backing-" + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $xBacking -Force | Out-Null
    $xTried = ''
    foreach ($l in [char[]]'ZYXWVUTSRQPONMLKJIHGFED') {
        if (Test-Path -LiteralPath "${l}:\") { continue }
        # A native command's stderr under Stop is a throw in Windows PowerShell 5.1.
        $prevEap = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try { $substOut = (& subst.exe "${l}:" $xBacking 2>&1 | Out-String); $substCode = $LASTEXITCODE }
        finally { $ErrorActionPreference = $prevEap }
        if ($substCode -eq 0 -and (Test-Path -LiteralPath "${l}:\")) { $xLetter = [string]$l; break }
        $xTried = "subst ${l}: failed ($($substOut.Trim()))"
        if ($substCode -eq 0) {
            $ErrorActionPreference = 'Continue'
            try { & subst.exe "${l}:" /D 2>&1 | Out-Null } finally { $ErrorActionPreference = $prevEap }
        }
    }
    if ($xLetter) {
        $xHub = "${xLetter}:\hub"
        $xHow = "subst ${xLetter}: onto a scratch folder"
    }
    else {
        $xWhy = "no free drive letter could be made with subst ($xTried)"
        Remove-Item $xBacking -Recurse -Force -ErrorAction SilentlyContinue
    }
}

if (-not $xHub) {
    Skip-Case 'the cross-drive cases' $xWhy
}
else {
    Write-Host "  (hub on another drive: $xHow)" -ForegroundColor DarkGray
    $machinePath = '(?<![A-Za-z])[A-Za-z]:[\\/]|\]\((?:/|\\\\)|\(//'
    $wantTpl = '> Template: Bug.template.md'
    $wantWf = 'Triage these with the ado-comments workflow -- agentic/ado-comments.prompt.md in the Toolkit package'
    $utf8 = New-Object System.Text.UTF8Encoding($false)
    try {
        $xCardDir = Join-Path $xHub 'someone/test/current'
        New-Item -ItemType Directory -Path $xCardDir -Force | Out-Null
        Assert-True 'the scratch hub really is on another drive from the package' `
            (-not [string]::Equals(
                [System.IO.Path]::GetPathRoot([System.IO.Path]::GetFullPath($xCardDir)),
                [System.IO.Path]::GetPathRoot([System.IO.Path]::GetFullPath($pkgRoot)),
                [System.StringComparison]::OrdinalIgnoreCase))

        # -- A card written here --------------------------------------------------
        $tplLine = New-P20TemplateLine -TemplateName 'Bug.template.md' -CardDirectory $xCardDir
        $wfLine = New-P20WorkflowLine -CardDirectory $xCardDir
        Assert-True "the template line is the file's name, not a link ($tplLine)" ($tplLine -eq $wantTpl)
        Assert-True "the workflow line is the file's name, not a link ($wfLine)" ($wfLine -eq $wantWf)
        $xCard = Join-Path $xCardDir '114-a-card.prompt.md'
        Write-CardText -Path $xCard -Content ($tplLine + "`n`n## Comments`n`n" + $wfLine + "`n") -New
        $written = [System.IO.File]::ReadAllText($xCard)
        Assert-True 'a card written there carries no drive letter and no absolute path in either line' `
            (-not [regex]::IsMatch($written, $machinePath)) $written
        Assert-True 'refreshing it writes nothing (idempotent)' (-not (Repair-P20CardLinks -Path $xCard))
        Assert-True 'and the bytes are untouched' ([System.IO.File]::ReadAllText($xCard) -eq $written)

        # -- A card that already carries a machine path -----------------------------
        $pkgFwd = $pkgRoot -replace '\\', '/'
        $variants = @(
            @{ Name = 'a drive letter, forward slashes'
               Tpl = '[Bug.template.md](Q:/work/toolkit/templates/Bug.template.md)'  # export:example
               Wf = '[ado-comments workflow](Q:/work/toolkit/agentic/ado-comments.prompt.md)' },  # export:example
            @{ Name = 'a drive letter, backslashes'
               Tpl = '[Bug.template.md](Q:\work\toolkit\templates\Bug.template.md)'  # export:example
               Wf = '[ado-comments workflow](Q:\work\toolkit\agentic\ado-comments.prompt.md)' },  # export:example
            @{ Name = 'a network share'
               Tpl = '[Bug.template.md](//fileserver/share/toolkit/templates/Bug.template.md)'
               Wf = '[ado-comments workflow](//fileserver/share/toolkit/agentic/ado-comments.prompt.md)' },
            @{ Name = 'a leading slash'
               Tpl = '[Bug.template.md](/srv/checkout/toolkit/templates/Bug.template.md)'
               Wf = '[ado-comments workflow](/srv/checkout/toolkit/agentic/ado-comments.prompt.md)' },
            @{ Name = 'this package, spelled absolutely (what an unfixed run wrote)'
               Tpl = "[Bug.template.md]($pkgFwd/templates/Bug.template.md)"
               Wf = "[ado-comments workflow]($pkgFwd/agentic/ado-comments.prompt.md)" },
            @{ Name = 'a bare path where the name goes'
               Tpl = 'Q:\work\toolkit\templates\Bug.template.md'  # export:example
               Wf = 'Q:\work\toolkit\agentic\ado-comments.prompt.md' }  # export:example
        )
        $n = 0
        foreach ($v in $variants) {
            $n++
            $vCard = Join-Path $xCardDir "$n-variant.prompt.md"
            $before = "# Bug ${n}: variant`n`n> Template: $($v.Tpl)`n`n## Comments`n`nTriage these with the $($v.Wf)`n"
            [System.IO.File]::WriteAllText($vCard, $before, $utf8)
            Assert-True "[$($v.Name)] the card starts with a machine path (the case is not vacuous)" `
                ([regex]::IsMatch($before, $machinePath))
            Assert-True "[$($v.Name)] the repair reports that it changed the card" (Repair-P20CardLinks -Path $vCard)
            $after = [System.IO.File]::ReadAllText($vCard)
            $tplAfter = [regex]::Match($after, '(?m)^> Template: [^\r\n]*').Value
            $wfAfter = [regex]::Match($after, '(?m)^Triage these with the [^\r\n]*').Value
            Assert-True "[$($v.Name)] the template line is now the file's name ($tplAfter)" ($tplAfter -eq $wantTpl)
            Assert-True "[$($v.Name)] the workflow line is now the file's name ($wfAfter)" ($wfAfter -eq $wantWf)
            Assert-True "[$($v.Name)] no drive letter and no absolute path is left" (-not [regex]::IsMatch($after, $machinePath)) $after
            Assert-True "[$($v.Name)] the rest of the card is untouched" `
                ($after -eq ($before -replace '(?m)^> Template: [^\r\n]*', $wantTpl -replace '(?m)^Triage these with the [^\r\n]*', $wantWf))
            Assert-True "[$($v.Name)] a second repair changes nothing" (-not (Repair-P20CardLinks -Path $vCard))
            Assert-True "[$($v.Name)] and the bytes are the same" ([System.IO.File]::ReadAllText($vCard) -eq $after)
        }

        # A CRLF card keeps its endings through the same repair.
        $crlfCard = Join-Path $xCardDir '200-crlf.prompt.md'
        $crlfBefore = "# Bug 200: crlf`r`n`r`n> Template: [Bug.template.md](Q:/work/toolkit/templates/Bug.template.md)`r`n`r`nTriage these with the [ado-comments workflow](Q:/work/toolkit/agentic/ado-comments.prompt.md)`r`n"  # export:example
        [System.IO.File]::WriteAllText($crlfCard, $crlfBefore, $utf8)
        Assert-True 'a CRLF card with machine paths is repaired (reported changed)' (Repair-P20CardLinks -Path $crlfCard)
        $crlfAfter = [System.IO.File]::ReadAllText($crlfCard)
        Assert-True 'and stays CRLF on every line' (-not ($crlfAfter -replace "`r`n", '').Contains("`n"))
        Assert-True 'with no machine path left' (-not [regex]::IsMatch($crlfAfter, $machinePath)) $crlfAfter
        Assert-True 'and a second repair changes nothing' (-not (Repair-P20CardLinks -Path $crlfCard))

        # -- Both copies of the builder, lifted out of their sources ---------------
        # The module carries one Resolve-P20PackageLink and Repair-CardLinks.ps1 carries
        # another for a caller with no module loaded. Neither may hand back an absolute path.
        $modSrc = (Get-Content -Path (Join-Path $pkgRoot 'utilities.psm1') -Raw) -replace "`r`n", "`n"
        $scrSrc = (Get-Content -Path (Join-Path $pkgRoot 'Scripts/Repair-CardLinks.ps1') -Raw) -replace "`r`n", "`n"
        $copies = @(
            @{ Name = 'module';
               Match = [regex]::Match($modSrc, '(?s)function global:Resolve-P20PackageLink \{.*?\n\}\n');
               From = 'function global:Resolve-P20PackageLink'; To = 'function script:Resolve-LinkModuleCopy'; Fn = 'Resolve-LinkModuleCopy' },
            @{ Name = 'no-module';
               Match = [regex]::Match($scrSrc, '(?s)    function Resolve-P20PackageLink \{.*?\n    \}\n');
               From = 'function Resolve-P20PackageLink'; To = 'function script:Resolve-LinkScriptCopy'; Fn = 'Resolve-LinkScriptCopy' }
        )
        foreach ($c in $copies) {
            Assert-True "the $($c.Name) copy of Resolve-P20PackageLink is found in its source" $c.Match.Success
            if (-not $c.Match.Success) { continue }
            Invoke-Expression ($c.Match.Value.Replace($c.From, $c.To))
            $got = & $c.Fn -TargetPath $workflowPath -FromDirectory $xCardDir -Fallback 'FALLBACK'
            Assert-True "the $($c.Name) copy returns the -Fallback across drives, not an absolute path ($got)" ($got -eq 'FALLBACK')
            $gotNone = & $c.Fn -TargetPath $workflowPath -FromDirectory $xCardDir
            Assert-True "the $($c.Name) copy returns an empty string across drives when no -Fallback is given" ([string]$gotNone -eq '')
            if ($script:sameDrive) {
                $nearDir = Join-Path ([System.IO.Path]::GetTempPath()) ("near-" + [guid]::NewGuid().ToString('N'))
                New-Item -ItemType Directory -Path $nearDir -Force | Out-Null
                try {
                    $near = & $c.Fn -TargetPath $workflowPath -FromDirectory $nearDir -Fallback 'FALLBACK'
                    Assert-True "the $($c.Name) copy still resolves a relative link on one drive ($near)" `
                        ($near -ne 'FALLBACK' -and -not [System.IO.Path]::IsPathRooted($near) -and (Test-Path (Join-Path $nearDir $near)))
                }
                finally { Remove-Item $nearDir -Recurse -Force -ErrorAction SilentlyContinue }
            }
            else {
                Skip-Case "the $($c.Name) copy still resolves a relative link on one drive" 'the temp folder and the package are on different drives here; the single-drive cases run where they share one'
            }
        }

        # -- Through the verb: Archive -Relink in a fresh shell, on this hub --------
        $verbHub = Join-Path $xHub 'verb'
        New-Item -ItemType Directory -Path (Join-Path $verbHub 'alpha/archive') -Force | Out-Null
        $hubJson = @{ orgs = @(@{ slug = 'alpha'; promptsFolder = 'alpha'; status = 'active' }) } | ConvertTo-Json -Depth 4
        [System.IO.File]::WriteAllText((Join-Path $verbHub 'hub.json'), $hubJson)
        $absCard = Join-Path $verbHub 'alpha/archive/1-absolute.prompt.md'
        [System.IO.File]::WriteAllText($absCard, "# Bug 1: absolute`n`n> Template: [Bug.template.md]($pkgFwd/templates/Bug.template.md)`n")
        $pkg = Split-Path -Parent $PSScriptRoot
        $prefix = (Get-Content (Join-Path $pkg 'config.default.json') -Raw | ConvertFrom-Json).commandPrefix
        $cmd = "`$env:PSModulePath = '$pkg'; `$env:PROMPTS_ROOT = '$verbHub'; " +
            "Import-Module '$pkg/Prompt20Toolkit/Prompt20Toolkit.psd1' -Force 3>`$null 6>`$null; " +
            "${prefix}Archive -Relink; 'EXIT=' + `$LASTEXITCODE"
        $verbOut = (Invoke-P20TestHost -NonInteractive -Command $cmd | ForEach-Object { "$_" }) -join "`n"
        Assert-True 'Archive -Relink as a verb exits 0 on the other drive' ($verbOut -match 'EXIT=0') $verbOut
        $verbTpl = [regex]::Match([System.IO.File]::ReadAllText($absCard), '(?m)^> Template: [^\r\n]*').Value
        Assert-True "and the card's absolute template link became the file's name ($verbTpl)" ($verbTpl -eq $wantTpl)
    }
    catch {
        Assert-True "the cross-drive cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
    }
    finally {
        if ($xLetter) {
            $prevEap = $ErrorActionPreference
            $ErrorActionPreference = 'Continue'
            try { & subst.exe "${xLetter}:" /D 2>&1 | Out-Null } finally { $ErrorActionPreference = $prevEap }
            Assert-True "the subst drive ${xLetter}: is removed again" (-not (Test-Path -LiteralPath "${xLetter}:\"))
        }
        if ($xBacking) { Remove-Item $xBacking -Recurse -Force -ErrorAction SilentlyContinue }
        elseif ($xHub) { Remove-Item $xHub -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

Write-Host ""
Write-Host "-- A link that reaches its file in another checkout is kept --" -ForegroundColor Cyan
# Sync and Archive run from a second, temporary checkout of the package rewrote
# every card's links to point into that checkout -- dead as soon as it was
# removed, and a whole-hub diff each way. A link that already reaches the same
# file in another copy of the package is left as written; one that reaches
# nothing is rebuilt from the running package, as before; and Archive -Relink
# rebuilds every link, which is how a hub is aimed at a new checkout.
$otherHub = Join-Path ([System.IO.Path]::GetTempPath()) ("otherpkg-" + [guid]::NewGuid().ToString('N'))
try {
    $otherPkg = Join-Path $otherHub 'other-checkout'
    $otherCards = Join-Path $otherHub 'hub/alpha/current'
    $otherArchive = Join-Path $otherHub 'hub/alpha/archive'
    foreach ($d in @((Join-Path $otherPkg 'templates'), (Join-Path $otherPkg 'agentic'), (Join-Path $otherPkg 'Prompt20Toolkit'), $otherCards, $otherArchive)) {
        New-Item -ItemType Directory -Path $d -Force | Out-Null
    }
    Write-CardText -Path (Join-Path $otherPkg 'templates/Bug.template.md') -Content "# Bug`n" -New
    Write-CardText -Path (Join-Path $otherPkg 'agentic/ado-comments.prompt.md') -Content "# Workflow`n" -New
    Write-CardText -Path (Join-Path $otherPkg 'Prompt20Toolkit/Prompt20Toolkit.psd1') -Content "@{}`n" -New
    $tplRelOther = Resolve-P20PackageLink -TargetPath (Join-Path $otherPkg 'templates/Bug.template.md') -FromDirectory $otherCards
    $wfRelOther = Resolve-P20PackageLink -TargetPath (Join-Path $otherPkg 'agentic/ado-comments.prompt.md') -FromDirectory $otherCards
    $otherText = "# Bug 7: kept`n`n> Template: [Bug.template.md]($tplRelOther)`n`n## Comments`n`nTriage these with the [ado-comments workflow]($wfRelOther)`n"
    $otherCard = Join-Path $otherCards '7-kept.prompt.md'
    Write-CardText -Path $otherCard -Content $otherText -New
    $otherBytes = [System.Convert]::ToBase64String([System.IO.File]::ReadAllBytes($otherCard))

    Assert-True "a card whose links reach the files in another checkout is not rewritten" `
        (-not (Repair-P20CardLinks -Path $otherCard))
    Assert-True "and its bytes are unchanged" `
        ([System.Convert]::ToBase64String([System.IO.File]::ReadAllBytes($otherCard)) -eq $otherBytes)

    # The same card with CRLF endings: the template line's match carries the \r.
    $crlfCard = Join-Path $otherCards '8-kept-crlf.prompt.md'
    [System.IO.File]::WriteAllText($crlfCard, (($otherText -replace 'Bug 7', 'Bug 8') -replace "`n", "`r`n"), (New-Object System.Text.UTF8Encoding($false)))
    $crlfBytes = [System.Convert]::ToBase64String([System.IO.File]::ReadAllBytes($crlfCard))
    Assert-True "a CRLF card whose links reach another checkout is not rewritten either" `
        ((-not (Repair-P20CardLinks -Path $crlfCard)) -and ([System.Convert]::ToBase64String([System.IO.File]::ReadAllBytes($crlfCard)) -eq $crlfBytes))

    # A templates/ folder that is not a copy of the package -- no module manifest
    # beside it, the legacy layout where templates sat in the hub -- is not kept.
    $legacyTpl = Join-Path $otherHub 'hub/templates'
    New-Item -ItemType Directory -Path $legacyTpl -Force | Out-Null
    Write-CardText -Path (Join-Path $legacyTpl 'Bug.template.md') -Content "# Bug`n" -New
    $legacyCard = Join-Path $otherCards '9-legacy.prompt.md'
    Write-CardText -Path $legacyCard -Content "# Bug 9: legacy`n`n> Template: [Bug.template.md](../../templates/Bug.template.md)`n" -New
    Assert-Relative "a link into a hub's own templates/ folder is still moved onto the package" (Repair-P20CardLinks -Path $legacyCard)
    Remove-Item $legacyCard -Force

    # Through the verbs, in a fresh shell, from THIS package.
    $hubRoot = Join-Path $otherHub 'hub'
    $hubJson = @{ orgs = @(@{ slug = 'alpha'; promptsFolder = 'alpha'; status = 'active' }) } | ConvertTo-Json -Depth 4
    [System.IO.File]::WriteAllText((Join-Path $hubRoot 'hub.json'), $hubJson)
    $pkg = Split-Path -Parent $PSScriptRoot
    $prefix = (Get-Content (Join-Path $pkg 'config.default.json') -Raw | ConvertFrom-Json).commandPrefix
    $verbHead = "`$env:PSModulePath = '$pkg'; `$env:PROMPTS_ROOT = '$hubRoot'; `$env:$((Get-P20Consts).env.activeSpace) = 'alpha'; " +
        "Import-Module '$pkg/Prompt20Toolkit/Prompt20Toolkit.psd1' -Force 3>`$null 6>`$null; "
    # Archive moves the card and refreshes its links: they still reach the other checkout.
    $out = (Invoke-P20TestHost -NonInteractive -Command ($verbHead + "${prefix}Archive 7; 'EXIT=' + `$LASTEXITCODE") | ForEach-Object { "$_" }) -join "`n"
    $archived = @(Get-ChildItem -LiteralPath $otherArchive -Filter '7-kept*.prompt.md')
    Assert-True "Archive as a verb moves the card and exits 0" (($out -match 'EXIT=0') -and $archived.Count -eq 1) $out
    if ($archived.Count -eq 1) {
        $movedText = [System.IO.File]::ReadAllText($archived[0].FullName)
        Assert-True "and the archived card still links into the other checkout" `
            ($movedText.Contains("($tplRelOther)") -and $movedText.Contains("($wfRelOther)"))
    }
    # Archive -Relink is the way to aim a hub at THIS checkout while the other is still there.
    $out = (Invoke-P20TestHost -NonInteractive -Command ($verbHead + "${prefix}Archive -Relink; 'EXIT=' + `$LASTEXITCODE") | ForEach-Object { "$_" }) -join "`n"
    Assert-True "Archive -Relink as a verb exits 0" ($out -match 'EXIT=0') $out
    $relinked = [System.IO.File]::ReadAllText($crlfCard)
    $relTpl = [regex]::Match($relinked, '(?m)^> Template: \[[^\]]+\]\(([^)]*)\)').Groups[1].Value
    Assert-Relative "and re-aims a card that linked into the other checkout at this package" `
        ($relTpl -and ((Resolve-Path (Join-Path $otherCards $relTpl)).Path -eq (Resolve-Path (Join-Path $pkgRoot 'templates/Bug.template.md')).Path))

    # The other checkout is removed: an unrepaired card's links reach nothing, and
    # the running package is where they are rebuilt from.
    $goneCard = Join-Path $otherCards '10-gone.prompt.md'
    Write-CardText -Path $goneCard -Content ($otherText -replace 'Bug 7', 'Bug 10') -New
    Remove-Item $otherPkg -Recurse -Force
    Assert-Relative "once that checkout is gone, the card is rewritten" (Repair-P20CardLinks -Path $goneCard)
    $goneText = Get-Content $goneCard -Raw -Encoding UTF8
    $goneTpl = [regex]::Match($goneText, '(?m)^> Template: \[[^\]]+\]\(([^)]*)\)').Groups[1].Value
    $goneWf = [regex]::Match($goneText, '\[ado-comments workflow\]\(([^)]*)\)').Groups[1].Value
    Assert-Relative "and its template link reaches this package's file" `
        ($goneTpl -and (Test-Path (Join-Path $otherCards $goneTpl)) -and ((Resolve-Path (Join-Path $otherCards $goneTpl)).Path -eq (Resolve-Path (Join-Path $pkgRoot 'templates/Bug.template.md')).Path))
    Assert-Relative "and its workflow link reaches this package's file" `
        ($goneWf -and (Test-Path (Join-Path $otherCards $goneWf)) -and ((Resolve-Path (Join-Path $otherCards $goneWf)).Path -eq (Resolve-Path (Join-Path $pkgRoot 'agentic/ado-comments.prompt.md')).Path))
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally {
    Remove-Item $otherHub -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host ""
Write-Host "-- Every org's cards are repaired, not only the active Space's --" -ForegroundColor Cyan
# Sync and Archive -Relink walked the ACTIVE org's two folders, so an org nobody
# switches to kept its links forever: every card of an archived Space.
#
$allOrgHub = Join-Path ([System.IO.Path]::GetTempPath()) ("allorgs-" + [guid]::NewGuid().ToString('N'))
try {
    foreach ($d in @('alpha/current', 'alpha/archive', 'beta/archive')) {
        New-Item -ItemType Directory -Path (Join-Path $allOrgHub $d) -Force | Out-Null
    }
    $spaces = @(
        [pscustomobject]@{ slug = 'alpha'; promptsFolder = 'alpha' },
        [pscustomobject]@{ slug = 'beta' },                    # no promptsFolder: the slug is the folder
        [pscustomobject]@{ slug = 'gone'; promptsFolder = 'gone' }  # declared, never created
    )
    $found = Get-P20CardFolders -Root $allOrgHub -Spaces $spaces -Also @((Join-Path $allOrgHub 'alpha/current'))
    $names = @($found | ForEach-Object { ($_.Substring($allOrgHub.Length + 1)) -replace '\\', '/' })
    Assert-True "every declared org's existing folders are found, each once ($($names -join ', '))" `
        ((@($names | Sort-Object) -join '|') -eq 'alpha/archive|alpha/current|beta/archive')

    # Through the VERB, in a fresh shell: a hub.json declaring two orgs, neither of
    # them the active one, each holding a card with the June-era legacy link.
    $hubJson = @{ orgs = @(@{ slug = 'alpha'; promptsFolder = 'alpha'; status = 'active' }, @{ slug = 'beta'; promptsFolder = 'beta'; status = 'archive' }) } | ConvertTo-Json -Depth 4
    [System.IO.File]::WriteAllText((Join-Path $allOrgHub 'hub.json'), $hubJson)
    $legacy = "# Bug 1: legacy`n`n> Template: [Bug.template.md](../../templates/Bug.template.md)`n"
    [System.IO.File]::WriteAllText((Join-Path $allOrgHub 'alpha/archive/1-legacy.prompt.md'), $legacy)
    [System.IO.File]::WriteAllText((Join-Path $allOrgHub 'beta/archive/2-legacy.prompt.md'), ($legacy -replace 'Bug 1', 'Bug 2'))
    $pkg = Split-Path -Parent $PSScriptRoot
    $prefix = (Get-Content (Join-Path $pkg 'config.default.json') -Raw | ConvertFrom-Json).commandPrefix
    $cmd = "`$env:PSModulePath = '$pkg'; `$env:PROMPTS_ROOT = '$allOrgHub'; " +
        "Import-Module '$pkg/Prompt20Toolkit/Prompt20Toolkit.psd1' -Force 3>`$null 6>`$null; " +
        "${prefix}Archive -Relink; 'EXIT=' + `$LASTEXITCODE"
    $out = (Invoke-P20TestHost -NonInteractive -Command $cmd | ForEach-Object { "$_" }) -join "`n"
    Assert-True "Archive -Relink as a verb exits 0" ($out -match 'EXIT=0') $out
    foreach ($c in @('alpha/archive/1-legacy.prompt.md', 'beta/archive/2-legacy.prompt.md')) {
        $cardDir = Split-Path (Join-Path $allOrgHub $c) -Parent
        $link = [regex]::Match([System.IO.File]::ReadAllText((Join-Path $allOrgHub $c)), '(?m)^> Template: \[[^\]]+\]\(([^)]*)\)').Groups[1].Value
        if ($script:sameDrive) {
            Assert-True "$c -- in an org that is not active -- now links to a template that exists ($link)" `
                ($link -and (Test-Path (Join-Path $cardDir $link)))
        }
        else {
            $tplLine = [regex]::Match([System.IO.File]::ReadAllText((Join-Path $allOrgHub $c)), '(?m)^> Template: [^\r\n]*').Value
            Assert-True "$c -- in an org that is not active -- now names the template, with no stale link, across drives ($tplLine)" `
                ($tplLine -eq '> Template: Bug.template.md')
        }
    }
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally {
    Remove-Item $allOrgHub -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host ""
Write-Host "-- The pr-comments/ side record, and -OutputFile --" -ForegroundColor Cyan
# Get-PRComments.ps1 needs az and the network, so the suite lifts the two pieces that decide
# the side record out of the source -- the writer function, and the block that gates it on
# -OutputFile -- and runs them against a scratch hub.
$recFunc = [regex]::Match($sourceText, '(?s)function Write-P20PRCommentsRecord \{.*?\n\}\n')
$recBlock = [regex]::Match($sourceText, '(?s)    # --- Write canonical pr-comments record ---.*?\n    \}\n(?=\s*\n\}\ncatch)')
Assert-True "the side-record writer and its -OutputFile gate are both found in the script" ($recFunc.Success -and $recBlock.Success)
if ($recFunc.Success -and $recBlock.Success) {
    Invoke-Expression $recFunc.Value
    $recHub = Join-Path ([System.IO.Path]::GetTempPath()) ("prrec-" + [guid]::NewGuid().ToString('N'))
    $savedCfg = $global:P20Config
    $savedConsts = $script:Consts
    try {
        New-Item -ItemType Directory -Path (Join-Path $recHub 'demo') -Force | Out-Null
        $global:P20Config = [pscustomobject]@{ PromptsRoot = $recHub; PromptsFolder = 'demo' }
        $script:Consts = [pscustomobject]@{ tokens = [pscustomobject]@{ prUrl = 'PR URL:' } }
        $PullRequestId = 34; $prTitle = 'A title'; $prUrl = 'https://example/pr/34'; $Repository = 'repo'; $newCount = 2
        $recDir = Join-Path $recHub 'demo/pr-comments'

        $OutputFile = Join-Path $recHub 'scratch.md'
        $skipOut = (Invoke-Expression $recBlock.Value 6>&1 | ForEach-Object { "$_" }) -join "`\n"
        Assert-True "with -OutputFile no pr-comments/ directory or record appears in the hub" `
            (-not (Test-Path $recDir))
        Assert-True "with -OutputFile the verb says the side record was skipped" ($skipOut -match 'Side record skipped: -OutputFile')

        $OutputFile = $null
        $null = (Invoke-Expression $recBlock.Value 6>&1 | ForEach-Object { "$_" })
        $recFiles = @(Get-ChildItem $recDir -Filter '*-PR34.md' -ErrorAction SilentlyContinue)
        Assert-True "without -OutputFile the record is written, one file named for the PR" ($recFiles.Count -eq 1)
        if ($recFiles.Count -eq 1) {
            $recText = [System.IO.File]::ReadAllText($recFiles[0].FullName)
            Assert-True "the record carries the PR URL, repository and comment count" `
                (($recText -match 'PR URL: https://example/pr/34') -and ($recText -match 'Repository: repo') -and ($recText -match 'Comments: 2'))
        }
    }
    finally {
        $global:P20Config = $savedCfg
        $script:Consts = $savedConsts
        Remove-Item $recHub -Recurse -Force -ErrorAction SilentlyContinue
    }
}

Write-Host ""
Write-Host "-- A comment's Published: line is ISO 8601 on every host and culture --" -ForegroundColor Cyan
# The shared table (Tests/fixtures/pr-comments/published-dates.json) is also asserted by
# Tests/test_pr_comments_published.py (the agent serves it) and web/src/utility/dates.test.ts
# (the page's age). Here: the writer, lifted out of the script like the filter above.
$pubFunc = [regex]::Match($sourceText, '(?s)function ConvertTo-P20PublishedDate \{.*?\n\}\n')
Assert-True "the Published: writer is found in the script" $pubFunc.Success
Assert-True "the card's Published: line goes through the writer, never a [datetime] in a string" `
    ($sourceText -match '\$publishedDate = ConvertTo-P20PublishedDate \$thisComment\.publishedDate')
if ($pubFunc.Success) {
    Invoke-Expression $pubFunc.Value
    # pwsh 7's ConvertFrom-Json turns a bare ISO string into a [datetime] -- the very
    # conversion this case is about -- so served is read with a prefix that keeps it text.
    $pubJson = Get-Content -LiteralPath (Join-Path $scriptDir 'fixtures/pr-comments/published-dates.json') -Raw -Encoding UTF8
    $pubTable = ($pubJson -replace '"served": "', '"served": "served=') | ConvertFrom-Json
    $invariant = [Globalization.CultureInfo]::InvariantCulture
    # ar-SA and th-TH count years on other calendars, fi-FI writes a time with dots:
    # a date formatted in the machine's culture is wrong in each.
    $cultures = @('en-US', 'en-GB', 'de-DE', 'ja-JP', 'ar-SA', 'th-TH', 'fi-FI')
    # The GitHub path: gh's created_at, which pwsh 7 hands over as a [datetime].
    . (Join-Path $pkgRoot 'Scripts/Read-GitHubPRThreads.ps1')
    $savedCulture = [Threading.Thread]::CurrentThread.CurrentCulture
    try {
        foreach ($row in @($pubTable.rows)) {
            $value = ([string]$row.line).Substring('Published:'.Length).Trim()
            $served = $null
            if ($null -ne $row.served) { $served = ([string]$row.served).Substring('served='.Length) }
            foreach ($c in $cultures) {
                [Threading.Thread]::CurrentThread.CurrentCulture = [Globalization.CultureInfo]::GetCultureInfo($c)
                if ($row.shape -eq 'iso') {
                    $asText = ConvertTo-P20PublishedDate $value
                    Assert-True "[$c] $($row.name): the tracker's string is written as $served" ($asText -eq $served) "got '$asText'"
                    $asDate = ConvertTo-P20PublishedDate ([DateTimeOffset]::Parse($value, $invariant).UtcDateTime)
                    Assert-True "[$c] $($row.name): the same moment as pwsh 7's [datetime] is written the same" ($asDate -eq $served) "got '$asDate'"
                    $asLocal = ConvertTo-P20PublishedDate ([DateTimeOffset]::Parse($value, $invariant).LocalDateTime)
                    Assert-True "[$c] $($row.name): and as a local [datetime], the same" ($asLocal -eq $served) "got '$asLocal'"
                    if ($served -notmatch '\.') {
                        # GitHub sends whole seconds; its reader formats them before this writer sees them.
                        $gh = ConvertTo-P20PublishedDate (ConvertTo-P20GitHubDate ([DateTimeOffset]::Parse($value, $invariant).UtcDateTime))
                        Assert-True "[$c] $($row.name): on a GitHub Space the same moment is written the same" ($gh -eq $served) "got '$gh'"
                    }
                }
                elseif ($row.shape -eq 'legacy') {
                    # What the old writer did: the tracker's UTC [datetime] in a string. The
                    # agent reads this shape as US order in UTC; this proves that is what it is.
                    $utc = [DateTimeOffset]::Parse($served, $invariant).UtcDateTime
                    Assert-True "[$c] $($row.name): the old writer's shape is the tracker's UTC moment, month first" ("$utc" -eq $value) "got '$utc'"
                    $now = ConvertTo-P20PublishedDate $utc
                    Assert-True "[$c] $($row.name): the same moment is now written as $served" ($now -eq $served) "got '$now'"
                }
                else {
                    $kept = ConvertTo-P20PublishedDate $value
                    Assert-True "[$c] $($row.name): a value that is not a date is kept as it came" ($kept -eq $value) "got '$kept'"
                    if ($value -match '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}$') {
                        # pwsh 7 reads ISO with no offset as a [datetime] with no zone; 5.1 keeps
                        # the string. Both are written as the tracker sent them, with no Z.
                        $unspecified = [datetime]::ParseExact($value, 'yyyy-MM-ddTHH:mm:ss', $invariant)
                        $asUnspecified = ConvertTo-P20PublishedDate $unspecified
                        Assert-True "[$c] $($row.name): as a [datetime] with no zone it is written as sent, with no Z" `
                            (($unspecified.Kind -eq [DateTimeKind]::Unspecified) -and ($asUnspecified -eq $value)) "got '$asUnspecified'"
                    }
                }
            }
        }
        Assert-True "no date at all writes nothing" ((ConvertTo-P20PublishedDate $null) -eq '')
    }
    finally {
        [Threading.Thread]::CurrentThread.CurrentCulture = $savedCulture
    }
}

Write-Host ""
Write-Host "-- GitHub: three channels become the card's threads (pure) --" -ForegroundColor Cyan
# Scripts/Read-GitHubPRThreads.ps1 turns gh's REST payloads into the thread
# shape the card writer reads. One row per input the filter distinguishes.

. (Join-Path $pkgRoot 'Scripts/Read-GitHubPRThreads.ps1')
function New-GhUser([string]$Login, [string]$Type = 'User') { return [PSCustomObject]@{ login = $Login; type = $Type } }
$ghReview = @(
    [PSCustomObject]@{ id = 2412345678; path = 'src/export.ts'; line = 40; original_line = 40; user = (New-GhUser 'reviewer-a'); body = "This loop is quadratic.`r`n``````suggestion`nfor (const x of xs) {}`n``````"; created_at = '2026-10-01T10:00:00Z' },
    [PSCustomObject]@{ id = 2412345690; in_reply_to_id = 2412345678; path = 'src/export.ts'; line = 40; original_line = 40; user = (New-GhUser 'author-b'); body = 'Fixed in abc1234.'; created_at = '2026-10-01T11:00:00Z' },
    [PSCustomObject]@{ id = 2412345700; path = 'src/old.ts'; line = $null; original_line = 7; user = (New-GhUser 'lint-bot[bot]' 'Bot'); body = 'Unused import.'; created_at = '2026-10-01T10:30:00Z' }
)
$ghIssue = @(
    [PSCustomObject]@{ id = 3300000001; user = (New-GhUser 'reviewer-a'); body = 'Overall: close, see inline.'; created_at = '2026-10-01T09:00:00Z' },
    [PSCustomObject]@{ id = 3300000002; user = (New-GhUser 'ci-bot[bot]' 'Bot'); body = 'Coverage 81%'; created_at = '2026-10-01T09:05:00Z' },
    [PSCustomObject]@{ id = 3300000003; user = (New-GhUser 'reviewer-a'); body = '   '; created_at = '2026-10-01T09:06:00Z' }
)
$ghReviews = @(
    [PSCustomObject]@{ id = 2900000001; state = 'CHANGES_REQUESTED'; user = (New-GhUser 'reviewer-a'); body = 'Please fix the loop before merge.'; submitted_at = '2026-10-01T10:01:00Z' },
    [PSCustomObject]@{ id = 2900000002; state = 'APPROVED'; user = (New-GhUser 'reviewer-c'); body = ''; submitted_at = '2026-10-01T12:00:00Z' },
    [PSCustomObject]@{ id = 2900000003; state = 'PENDING'; user = (New-GhUser 'reviewer-a'); body = 'my unsent draft'; submitted_at = $null }
)
$gt = ConvertTo-P20GitHubThreads -ReviewComments $ghReview -IssueComments $ghIssue -Reviews $ghReviews
$gtIds = @($gt.Threads | ForEach-Object { [long]$_.id })
$byId = @{}; foreach ($t in $gt.Threads) { $byId[[string]$t.id] = $t }
Assert-True 'four actionable threads: the inline thread, the bot inline comment, the review, the human conversation comment' `
    (($gtIds -join ',') -eq '3300000001,2412345678,2900000001,2412345700') ($gtIds -join ',')
Assert-True 'a reply joins its root: one thread, opener then reply' `
    (@($byId['2412345678'].comments).Count -eq 2 -and $byId['2412345678'].comments[1].content -eq 'Fixed in abc1234.')
Assert-True 'an inline thread carries its file and line' ($byId['2412345678'].threadContext.filePath -eq 'src/export.ts' -and $byId['2412345678'].threadContext.rightFileStart.line -eq 40)
Assert-True 'an inline comment by a Bot account is KEPT (anchored to code, as ADO keeps a file thread)' ($gtIds -contains 2412345700)
Assert-True 'and an outdated one says so, on its original line' ($byId['2412345700'].status -eq 'review comment, outdated' -and $byId['2412345700'].threadContext.rightFileStart.line -eq 7)
Assert-True 'a review with text is a thread, its state in words' ($byId['2900000001'].status -eq 'review, changes requested' -and $null -eq $byId['2900000001'].threadContext)
Assert-True 'a review with no text (an approval) is not a comment at all' (-not ($gtIds -contains 2900000002) -and -not (@($gt.NonActionable) -contains 2900000002))
Assert-True 'a pending review (an unsent draft) is not read' (-not ($gtIds -contains 2900000003))
Assert-True 'a conversation comment by a Bot account is not for triage...' (-not ($gtIds -contains 3300000002))
Assert-True '...but it is NAMED: its id comes back as non-actionable, for the card''s line' ((@($gt.NonActionable) -join ',') -eq '3300000002')
Assert-True 'an empty conversation comment is dropped and not counted' (-not ($gtIds -contains 3300000003) -and $gt.Total -eq 5) "total $($gt.Total)"
Assert-True 'every id is a [long] (they are past 32 bits)' (@($gt.Threads | Where-Object { $_.id -isnot [long] }).Count -eq 0)
Assert-True 'no channel at all: nothing, and no throw' (@((ConvertTo-P20GitHubThreads).Threads).Count -eq 0)
Assert-True 'a PR URL is read into its repository and number' (((ConvertFrom-P20GitHubPRUrl 'https://github.com/acme/widgets/pull/12').Repo -eq 'acme/widgets') -and ((ConvertFrom-P20GitHubPRUrl 'https://github.com/acme/widgets/pull/12').Number -eq 12))
Assert-True 'an Azure DevOps PR URL is not a GitHub one' ($null -eq (ConvertFrom-P20GitHubPRUrl 'https://dev.azure.com/o/p/_git/r/pullrequest/12'))
Assert-True 'the linked issues are NewPR''s Issue: line and closing keywords, not any #n' `
    (((Get-P20GitHubLinkedIssues "Adds export.`n`nIssue: #41`nFixes #8, and see #99 for context") -join ',') -eq '41,8')

Write-Host ""
Write-Host "-- GitHub: ReplyPR's answer is read back into the thread it answers (pure) --" -ForegroundColor Cyan
# The conversation tab has no "reply to", so ReplyPR posts a new comment that
# opens with the reply lead. One row per case the fold tells apart.

$ghUrl = 'https://github.com/acme/widgets/pull/12'
$leadConv = New-P20GitHubReplyLead -Url "$ghUrl#issuecomment-3300000001" -Id 3300000001
$leadSum = New-P20GitHubReplyLead -Url "$ghUrl#pullrequestreview-2900000001" -Id 2900000001
$leadBare = New-P20GitHubReplyLead -Url '' -Id 3300000005
Assert-True 'the lead names the URL, or the bare id when there is none' `
    ($leadConv -eq "In reply to $ghUrl#issuecomment-3300000001:" -and $leadBare -eq 'In reply to comment 3300000005:') "$leadConv | $leadBare"
$rtConv = ConvertFrom-P20GitHubReplyLead -Body "$leadConv`n`nThanks."
$rtSum = ConvertFrom-P20GitHubReplyLead -Body "$leadSum`n`nLoop fixed."
$rtBare = ConvertFrom-P20GitHubReplyLead -Body "$leadBare`n`nOk."
Assert-True 'round trip: the reader gives back what the writer named, kind and id' `
    ($rtConv.Kind -eq 'conversation' -and $rtConv.Id -eq 3300000001 -and $rtConv.Rest -eq 'Thanks.' -and
     $rtSum.Kind -eq 'summary' -and $rtSum.Id -eq 2900000001 -and
     $rtBare.Kind -eq '' -and $rtBare.Id -eq 3300000005) (($rtConv, $rtSum, $rtBare) | ConvertTo-Json -Compress)
$rtCrlf = ConvertFrom-P20GitHubReplyLead -Body "$leadConv`r`n`r`nThanks."
Assert-True 'a CRLF body reads the same' ($rtCrlf.Id -eq 3300000001 -and $rtCrlf.Rest -eq 'Thanks.') ($rtCrlf | ConvertTo-Json -Compress)
Assert-True 'prose that merely starts "In reply to" is not a lead' `
    ($null -eq (ConvertFrom-P20GitHubReplyLead -Body 'In reply to your question, yes.') -and
     $null -eq (ConvertFrom-P20GitHubReplyLead -Body "Thanks.`n$leadConv") -and
     $null -eq (ConvertFrom-P20GitHubReplyLead -Body "In reply to $ghUrl#discussion_r2412345678:`n`nx"))

$fIssue = @(
    [PSCustomObject]@{ id = 3300000001; user = (New-GhUser 'reviewer-a'); body = 'Overall: close, see inline.'; created_at = '2026-10-01T09:00:00Z' },
    [PSCustomObject]@{ id = 3300000002; user = (New-GhUser 'ci-bot[bot]' 'Bot'); body = 'Coverage 81%'; created_at = '2026-10-01T09:05:00Z' },
    [PSCustomObject]@{ id = 3300000010; user = (New-GhUser 'author-b'); body = "$leadConv`n`nThanks -- inline answers below."; created_at = '2026-10-02T09:00:00Z' },
    [PSCustomObject]@{ id = 3300000011; user = (New-GhUser 'author-b'); body = "$leadSum`n`nLoop fixed."; created_at = '2026-10-02T09:01:00Z' },
    [PSCustomObject]@{ id = 3300000012; user = (New-GhUser 'author-b'); body = "In reply to comment 3300000001:`r`n`r`nAnd one more."; created_at = '2026-10-02T09:02:00Z' },
    [PSCustomObject]@{ id = 3300000013; user = (New-GhUser 'author-b'); body = "In reply to $ghUrl#issuecomment-3300009999:`n`nIts comment was deleted."; created_at = '2026-10-02T09:03:00Z' },
    [PSCustomObject]@{ id = 3300000014; user = (New-GhUser 'author-b'); body = "In reply to $ghUrl#issuecomment-3300000002:`n`nAbout the coverage."; created_at = '2026-10-02T09:04:00Z' },
    [PSCustomObject]@{ id = 3300000015; user = (New-GhUser 'reviewer-a'); body = "In reply to $ghUrl#issuecomment-3300000010:`n`nThanks for the answers."; created_at = '2026-10-02T09:05:00Z' },
    [PSCustomObject]@{ id = 3300000016; user = (New-GhUser 'reviewer-a'); body = 'In reply to your question: yes, ship it.'; created_at = '2026-10-02T09:06:00Z' }
)
# Served out of date order, as a paginated read may: the fold reads them in date order.
$fIssue = @($fIssue[8], $fIssue[7], $fIssue[0], $fIssue[2], $fIssue[1], $fIssue[3], $fIssue[4], $fIssue[5], $fIssue[6])
$fReviews = @([PSCustomObject]@{ id = 2900000001; state = 'CHANGES_REQUESTED'; user = (New-GhUser 'reviewer-a'); body = 'Please fix the loop before merge.'; submitted_at = '2026-10-01T10:01:00Z' })
$ft = ConvertTo-P20GitHubThreads -IssueComments $fIssue -Reviews $fReviews
$ftIds = @($ft.Threads | ForEach-Object { [long]$_.id })
$ftBy = @{}; foreach ($t in $ft.Threads) { $ftBy[[string]$t.id] = $t }
$convIds = @($ftBy['3300000001'].comments | ForEach-Object { [long]$_.id })
Assert-True 'a reply to a conversation comment is a follow-up in its thread, not a thread of its own' `
    (-not ($ftIds -contains 3300000010) -and $convIds -contains 3300000010) ($ftIds -join ',')
Assert-True 'a reply by the bare "comment <id>" lead folds the same way' (-not ($ftIds -contains 3300000012) -and $convIds -contains 3300000012) ($convIds -join ',')
Assert-True 'a reply to a folded reply lands in the same root thread' (-not ($ftIds -contains 3300000015) -and $convIds -contains 3300000015) ($convIds -join ',')
Assert-True 'the thread reads in date order: the opener, then each reply' (($convIds -join ',') -eq '3300000001,3300000010,3300000012,3300000015') ($convIds -join ',')
Assert-True 'a folded reply keeps its whole body, lead included, and is marked' `
    ($ftBy['3300000001'].comments[1].content -match '^In reply to https://github\.com/acme/widgets/pull/12#issuecomment-3300000001:' -and $ftBy['3300000001'].comments[1].foldedReply -eq $true -and -not $ftBy['3300000001'].comments[0].PSObject.Properties['foldedReply'])
Assert-True 'a reply to a review summary is a follow-up in the summary''s thread' `
    (-not ($ftIds -contains 3300000011) -and (($ftBy['2900000001'].comments | ForEach-Object { [long]$_.id }) -join ',') -eq '2900000001,3300000011') ($ftIds -join ',')
Assert-True 'a reply whose comment is gone stays a thread of its own, as before' ($ftIds -contains 3300000013 -and $ftBy['3300000013'].status -eq 'conversation')
Assert-True 'a reply to a Bot comment (not a thread here) stays a thread of its own' ($ftIds -contains 3300000014)
Assert-True 'prose that starts "In reply to" stays a thread of its own' ($ftIds -contains 3300000016)
Assert-True 'Total counts threads, not the replies folded into them' ($ft.Total -eq 6 -and ($ftIds -join ',') -eq '3300000001,2900000001,3300000013,3300000014,3300000016') "total $($ft.Total); $($ftIds -join ',')"

# The delta: a folded reply is a follow-up a card does not have yet -- unless the
# card already holds it as a thread of its own, which every run before the fold wrote.
$d = Get-P20ThreadDelta -Thread $ftBy['3300000001'] -Recorded (Get-P20RecordedComments -FileContent "### Comment 1 (Thread 3300000001)`n")
Assert-True 'a card with the conversation thread gets each folded reply as a follow-up' `
    ($d.Kind -eq 'follow-up' -and ((@($d.FollowUps) | ForEach-Object { $_.Id }) -join ',') -eq '3300000010,3300000012,3300000015') ((@($d.FollowUps) | ForEach-Object { $_.Id }) -join ',')
$legacy = "### Comment 1 (Thread 3300000001)`n### Comment 2 (Thread 3300000010)`n### Comment 3 (Thread 3300000012)`n### Comment 4 (Thread 3300000015)`n"
$d = Get-P20ThreadDelta -Thread $ftBy['3300000001'] -Recorded (Get-P20RecordedComments -FileContent $legacy)
Assert-True 'a card that already holds each reply as its own thread gets nothing: no reply twice' ($d.Kind -eq 'known') $d.Kind
$d = Get-P20ThreadDelta -Thread $ftBy['3300000001'] -Recorded (Get-P20RecordedComments -FileContent "### Comment 1 (Thread 3300000001)`n### Comment 2 (Thread 3300000010)`n")
Assert-True '...and one that holds some of them gets only the others' `
    ($d.Kind -eq 'follow-up' -and ((@($d.FollowUps) | ForEach-Object { $_.Id }) -join ',') -eq '3300000012,3300000015') ((@($d.FollowUps) | ForEach-Object { $_.Id }) -join ',')

Write-Host ""
Write-Host "-- GitHub: the write side's rules (pure) --" -ForegroundColor Cyan
# ReplyPR's -Status on GitHub, what a -ThreadId is, the GraphQL node lookup,
# and AddPRReview's line positioning -- one row per case each rule tells apart.

foreach ($stName in @('fixed', 'closed')) {
    $plan = Get-P20GitHubReplyStatus -Status $stName
    Assert-True "-Status $stName resolves the thread" ($plan.Action -eq 'resolveReviewThread' -and $plan.Word -eq 'resolved' -and -not $plan.Error)
}
$plan = Get-P20GitHubReplyStatus -Status 'active'
Assert-True '-Status active reopens it (unresolveReviewThread): ADO''s open state is GitHub''s unresolved' ($plan.Action -eq 'unresolveReviewThread' -and $plan.Word -eq 'unresolved' -and -not $plan.Error)
$plan = Get-P20GitHubReplyStatus -Status ''
Assert-True 'no -Status: the reply alone' (-not $plan.Action -and -not $plan.Error)
foreach ($stName in @('byDesign', 'pending', 'wontFix')) {
    $plan = Get-P20GitHubReplyStatus -Status $stName
    Assert-True "-Status $stName is refused by name: GitHub keeps no reason" (-not $plan.Action -and $plan.Error -match [regex]::Escape("-Status $stName has no equivalent on GitHub") -and $plan.Hint -match 'Nothing was posted') $plan.Error
}

# The words -Status takes are ONE list, the contract's (consts.json
# replyStatuses.ado): the script checks against it, types no list of its own,
# and has Azure DevOps' number for every word on it. GitHub's three are a
# subset, so a word the page offers there is one the verb accepts.
$replySrc = [System.IO.File]::ReadAllText((Join-Path $pkgRoot 'Scripts/Send-PRReply.ps1'))
. (Join-Path $pkgRoot 'Scripts/Get-Consts.ps1')
$contractStatuses = @((Get-P20Consts).replyStatuses.ado)
Assert-True 'Send-PRReply.ps1 reads -Status'' words from consts.json replyStatuses.ado' ($replySrc -match '\(Get-P20Consts\)\.replyStatuses\.ado')
Assert-True '...and declares no ValidateSet of its own' ($replySrc -notmatch '\[ValidateSet\(')
foreach ($stName in $contractStatuses) {
    Assert-True "the Azure DevOps status table has a number for the contract's '$stName'" ($replySrc -cmatch "(?m)^\s+$([regex]::Escape($stName))\s+=\s+\d+\s*$")
}
$mapWords = @([regex]::Matches(([regex]::Match($replySrc, '(?s)\$statusMap = @\{(.*?)\}').Groups[1].Value), '(?m)^\s+(\w+)\s+=') | ForEach-Object { $_.Groups[1].Value })
Assert-True 'and no word the contract does not list' ($mapWords.Count -eq $contractStatuses.Count -and @($mapWords | Where-Object { $_ -cnotin $contractStatuses }).Count -eq 0) ($mapWords -join ',')
Assert-True 'every status GitHub keeps is one the verb accepts' (@((Get-P20Consts).replyStatuses.github | Where-Object { $_ -cnotin $contractStatuses }).Count -eq 0)

$rcRoot = [PSCustomObject]@{ id = 2412345678; pull_request_url = 'https://api.github.com/repos/acme/widgets/pulls/12'; html_url = 'https://github.com/acme/widgets/pull/12#discussion_r2412345678' }
$rcReply = [PSCustomObject]@{ id = 2412345690; in_reply_to_id = 2412345678; pull_request_url = 'https://api.github.com/repos/acme/widgets/pulls/12' }
$rcOther = [PSCustomObject]@{ id = 2412345678; pull_request_url = 'https://api.github.com/repos/acme/widgets/pulls/120' }
$icHere = [PSCustomObject]@{ id = 3300000001; issue_url = 'https://api.github.com/repos/acme/widgets/issues/12'; html_url = 'https://github.com/acme/widgets/pull/12#issuecomment-3300000001' }
$k = Get-P20GitHubCommentKind -Number 12 -ReviewComment $rcRoot
Assert-True 'an inline review comment on this PR is a review thread, its own root' ($k.Kind -eq 'review' -and $k.Root -eq 2412345678 -and $k.Root -is [long])
$k = Get-P20GitHubCommentKind -Number 12 -ReviewComment $rcReply
Assert-True 'a reply in the thread answers through its ROOT (GitHub replies to a top-level comment only)' ($k.Kind -eq 'review' -and $k.Root -eq 2412345678)
Assert-True 'a review comment on ANOTHER pull request (12 is not 120) is not this one''s' ($null -eq (Get-P20GitHubCommentKind -Number 12 -ReviewComment $rcOther))
$k = Get-P20GitHubCommentKind -Number 12 -ReviewComment $rcOther -IssueComment $icHere
Assert-True '...and the lookup falls through to the conversation tab' ($k.Kind -eq 'conversation' -and $k.Root -eq 3300000001 -and $k.Url -match 'issuecomment-3300000001')
$k = Get-P20GitHubCommentKind -Number 12 -Review ([PSCustomObject]@{ id = 2900000001; html_url = 'https://github.com/acme/widgets/pull/12#pullrequestreview-2900000001' })
Assert-True 'a review''s summary is its own kind' ($k.Kind -eq 'summary' -and $k.Root -eq 2900000001)
Assert-True 'nothing found is $null' ($null -eq (Get-P20GitHubCommentKind -Number 12))

$gqlNodes = @(
    [PSCustomObject]@{ id = 'PRRT_a'; isResolved = $false; comments = [PSCustomObject]@{ nodes = @([PSCustomObject]@{ databaseId = 2412345700 }) } },
    [PSCustomObject]@{ id = 'PRRT_b'; isResolved = $true; comments = [PSCustomObject]@{ nodes = @([PSCustomObject]@{ databaseId = 2412345678 }) } }
)
Assert-True 'the GraphQL thread is found by its first comment''s REST id (databaseId)' ((Find-P20GitHubReviewThreadNode -Nodes $gqlNodes -RootId 2412345678).id -eq 'PRRT_b')
Assert-True 'and a root on no node of the page is $null (the caller reads the next page)' ($null -eq (Find-P20GitHubReviewThreadNode -Nodes $gqlNodes -RootId 1))

$sampleDiff = @(
    'diff --git a/src/export.ts b/src/export.ts',
    'index 1111111..2222222 100644',
    '--- a/src/export.ts',
    '+++ b/src/export.ts',
    '@@ -38,4 +38,5 @@ export function run() {',
    ' const xs = load();',
    '-for (const x of xs) { for (const y of xs) {} }',
    '+for (const x of xs) {',
    '+  use(x);',
    ' }',
    ' return xs;',
    'diff --git a/src/gone.ts b/src/gone.ts',
    'deleted file mode 100644',
    '--- a/src/gone.ts',
    '+++ /dev/null',
    '@@ -1,1 +0,0 @@',
    '-old();'
) -join "`n"
$right = Get-P20DiffRightLines -Diff $sampleDiff
Assert-True 'the diff''s new-side lines: context and added, numbered from the hunk header' ((@($right['src/export.ts'].Keys | Sort-Object) -join ',') -eq '38,39,40,41,42') ((@($right['src/export.ts'].Keys | Sort-Object) -join ','))
Assert-True 'a deleted file has no new side to comment on' (-not $right.ContainsKey('src/gone.ts') -and -not $right.ContainsKey('/dev/null'))

$findings = @(
    [PSCustomObject]@{ file = 'b/src/export.ts'; line = 39; comment = 'use() can throw; nothing catches it.' },
    [PSCustomObject]@{ file = 'b/src/export.ts'; line = 400; comment = 'A line the diff does not show.' },
    [PSCustomObject]@{ file = 'src/elsewhere.ts'; line = 3; comment = 'A file the diff does not touch.' }
)
$rp = New-P20GitHubReviewPayload -Findings $findings -RightLines $right
Assert-True 'one review, event COMMENT' ($rp.Payload.event -eq 'COMMENT')
Assert-True 'a finding on a line the diff shows is inline: path without b/, the new-side line, side RIGHT' `
    ($rp.Inline -eq 1 -and $rp.Payload.comments[0].path -eq 'src/export.ts' -and $rp.Payload.comments[0].line -eq 39 -and $rp.Payload.comments[0].side -eq 'RIGHT')
Assert-True 'every inline body carries the marker GetPRComments reads as the bot''s' ($rp.Payload.comments[0].body -eq '[AI Code Review] use() can throw; nothing catches it.' -and $rp.Payload.comments[0].body -match 'PR Assistant|AI Code Review')
Assert-True 'a line or a file outside the diff is named in the body, not dropped and not guessed onto a line' `
    ($rp.Moved -eq 2 -and $rp.Payload.body -match '(?m)^- `src/export\.ts` L400 -- A line the diff does not show\.$' -and $rp.Payload.body -match '(?m)^- `src/elsewhere\.ts` L3 -- ') $rp.Payload.body
Assert-True 'the body opens with the marker too' ($rp.Payload.body.StartsWith('[AI Code Review] 3 finding(s).'))
$rp = New-P20GitHubReviewPayload -Findings $findings -RightLines @{}
Assert-True 'with no positions (the retry), every finding is in the body and comments is an empty list' ($rp.Inline -eq 0 -and $rp.Moved -eq 3 -and @($rp.Payload.comments).Count -eq 0 -and ((ConvertTo-Json -InputObject $rp.Payload -Depth 5 -Compress) -match '"comments":\[\]'))

Write-Host ""
Write-Host "-- Azure DevOps: a refused sign-in is a refusal, never an empty answer --" -ForegroundColor Cyan
# Scripts/Get-AdoToken.ps1 holds the rule every Azure DevOps REST call goes
# through (Invoke-P20AdoRest): a 401, a redirect or a page of HTML where JSON was
# asked for, and TF400813 or AADSTS<digits> in an error body, read as a refused
# sign-in, stated with exit 2. Before it, the sign-in page parsed as an answer with
# no threads, and GetPRComments said "Found 0 actionable thread(s) out of 0 total".
# One row per response shape the rule tells apart.
. (Join-Path (Join-Path $pkgRoot 'Scripts') 'Get-AdoToken.ps1')
$signInPage = '<!DOCTYPE html><html><head><title>Sign in to your account</title></head><body></body></html>'
$refusalRows = @(
    @{ Why = '200 JSON with threads';          Status = 200; Body = '{"count":1,"value":[{"id":1}]}';                                  Code = $null }
    @{ Why = '200 JSON with zero threads';     Status = 200; Body = '{"count":0,"value":[]}';                                          Code = $null }
    @{ Why = '200 JSON quoting TF400813 in a comment'; Status = 200; Body = '{"count":1,"value":[{"content":"TF400813 again?"}]}'; Code = $null }
    @{ Why = '401 with no body';               Status = 401; Body = '';                                                                Code = 'HTTP 401' }
    @{ Why = '302 to the sign-in page';        Status = 302; Body = $signInPage;                                                       Code = 'HTTP 302, the sign-in page' }
    @{ Why = '203 with the sign-in page';      Status = 203; Body = $signInPage;                                                       Code = 'HTTP 203, the sign-in page' }
    @{ Why = 'a followed redirect: HTML returned as the answer'; Status = 200; Body = $signInPage;                                     Code = 'the sign-in page' }
    @{ Why = '401 whose body says TF400813';   Status = 401; Body = '{"message":"TF400813: The user ''x'' is not authorized to access this resource."}'; Code = 'TF400813' }
    @{ Why = '400 whose body says AADSTS50020'; Status = 400; Body = '{"error":"AADSTS50020: User account does not exist in tenant."}'; Code = 'AADSTS50020' }
    @{ Why = '403 with no code';               Status = 403; Body = '{"message":"denied"}';                                            Code = $null }
    @{ Why = '404';                            Status = 404; Body = '{"message":"not found"}';                                         Code = $null }
    @{ Why = 'a network failure (no response)'; Status = 0;  Body = 'No such host is known.';                                          Code = $null }
)
foreach ($row in $refusalRows) {
    $got = Get-P20AdoRefusal -Status $row.Status -Body $row.Body -What 'the threads of PR #42' -Org 'https://dev.azure.com/contoso'
    if ($null -eq $row.Code) {
        Assert-True "sign-in rule: $($row.Why) is not a refusal" ($null -eq $got) "$($got.Message)"
    }
    else {
        $said = ''
        if ($got) { $said = $got.Message + ' | ' + $got.Hint }
        Assert-True "sign-in rule: $($row.Why) is a refusal naming $($row.Code)" ($got -and $got.Code -eq $row.Code -and $got.Message -like "Azure DevOps refused the sign-in ($($row.Code)) for the threads of PR #42.*") $said
        Assert-True "sign-in rule: $($row.Why) -- the hint names az login, the tenant, az devops login and the section" ($got -and $got.Hint -match "az login" -and $got.Hint -match 'spaces\.[^ ]+\.tenant' -and $got.Hint -match "az devops login --organization https://dev\.azure\.com/contoso" -and $got.Hint -match 'Signing in with a personal Microsoft account') $said
    }
}
$tfRow = Get-P20AdoRefusal -Status 401 -Body '{"message":"TF400813: The user ''x'' is not authorized to access this resource."}' -What 'x'
Assert-True 'sign-in rule: the service''s own words are quoted from its message' ($tfRow.Message -match "It said: TF400813: The user 'x' is not authorized") $tfRow.Message
$htmlRow = Get-P20AdoRefusal -Status 302 -Body $signInPage -What 'x'
Assert-True 'sign-in rule: a page of HTML is never quoted' ($htmlRow.Message -notmatch '<html|It said') $htmlRow.Message
# The sign-in page is one rule on both paths: the REST path reads every page the
# probe's shared table names (Tests/fixtures/ado-refusal/table.json) as the page,
# returned as a 2xx answer, and none of its unreachable rows' words as a refusal.
$probeTable = [System.IO.File]::ReadAllText((Join-Path $PSScriptRoot 'fixtures/ado-refusal/table.json')) | ConvertFrom-Json
$pageRows = 0
foreach ($row in @($probeTable.rows)) {
    if ($row.PSObject.Properties['raises'] -and $row.raises) { continue }
    if ([string]$row.code -eq 'the sign-in page') {
        $pageRows++
        $got = Get-P20AdoRefusal -Status 200 -Body ([string]$row.stdout) -What 'x'
        Assert-True "sign-in rule, the probe's table, $($row.case): the REST path reads the page too" ($got -and $got.Code -eq 'the sign-in page') "got [$(if ($got) { $got.Code })]"
    }
    elseif ($row.read -eq 'unreachable') {
        $text = (@([string]$row.stdout, [string]$row.stderr) | Where-Object { $_ }) -join ' '
        $got = Get-P20AdoRefusal -Status 200 -Body $text -What 'x'
        Assert-True "sign-in rule, the probe's table, $($row.case): the REST path reads no refusal either" ($null -eq $got) "got [$(if ($got) { $got.Code })]"
    }
}
Assert-True "sign-in rule: the probe's table names the page in more than one shape" ($pageRows -ge 5) "ran $pageRows"
foreach ($probeRow in @(
        @{ Text = 'ERROR: TF400813: The user is not authorized to access this resource.'; Code = 'TF400813' },
        @{ Text = 'ERROR: AADSTS50020: User account from identity provider does not exist in tenant'; Code = 'AADSTS50020' },
        @{ Text = 'ERROR: Operation returned a 401 status code'; Code = 'HTTP 401' },
        @{ Text = 'ERROR: The requested resource was not found'; Code = $null },
        @{ Text = ''; Code = $null })) {
    $probe = Get-P20AdoProbeRefusal -Text $probeRow.Text
    Assert-True "Env's probe rule: '$($probeRow.Text)' reads as $(if ($probeRow.Code) { $probeRow.Code } else { 'no refusal' })" ($probe -eq $probeRow.Code) "got [$probe]"
}

# The two hosts' shapes of a failed call. pwsh 7 throws an HttpResponseException
# carrying an HttpResponseMessage; Windows PowerShell 5.1 a WebException carrying
# an HttpWebResponse, read through GetResponseStream. Both put the body in
# ErrorDetails.Message when they can. Each is read for its status and body.
if (-not ('P20Fake51Response' -as [type])) {
    Add-Type -TypeDefinition @'
public class P20Fake51Response {
    public int StatusCode;
    private string body;
    public P20Fake51Response(int status, string text) { StatusCode = status; body = text; }
    public System.IO.Stream GetResponseStream() { return new System.IO.MemoryStream(System.Text.Encoding.UTF8.GetBytes(body)); }
}
public class P20Fake51WebException : System.Exception {
    public P20Fake51Response Response;
    public P20Fake51WebException(string message, P20Fake51Response response) : base(message) { Response = response; }
}
'@
}
$tfBody = '{"message":"TF400813: The user is not authorized to access this resource."}'
$ex51 = New-Object P20Fake51WebException('The remote server returned an error: (401) Unauthorized.', (New-Object P20Fake51Response(401, $tfBody)))
$rec51 = New-Object System.Management.Automation.ErrorRecord($ex51, 'WebCmdletWebResponseException', 'InvalidOperation', $null)
$facts51 = Get-P20AdoErrorFacts $rec51
Assert-True 'error facts, the 5.1 shape: the status off the response and the body off its stream' ($facts51.Status -eq 401 -and $facts51.Body -eq $tfBody) "$($facts51.Status) [$($facts51.Body)]"
$rec51.ErrorDetails = New-Object System.Management.Automation.ErrorDetails('{"message":"from ErrorDetails"}')
Assert-True 'error facts: ErrorDetails.Message is read first, as both hosts fill it' ((Get-P20AdoErrorFacts $rec51).Body -eq '{"message":"from ErrorDetails"}') ''
if ('Microsoft.PowerShell.Commands.HttpResponseException' -as [type]) {
    $msg7 = New-Object System.Net.Http.HttpResponseMessage([System.Net.HttpStatusCode]::Unauthorized)
    $msg7.Content = New-Object System.Net.Http.StringContent($tfBody)
    $ex7 = New-Object Microsoft.PowerShell.Commands.HttpResponseException('Response status code does not indicate success: 401 (Unauthorized).', $msg7)
    $rec7 = New-Object System.Management.Automation.ErrorRecord($ex7, 'WebCmdletWebResponseException', 'InvalidOperation', $null)
    $facts7 = Get-P20AdoErrorFacts $rec7
    Assert-True 'error facts, the pwsh 7 shape: the status off the HttpResponseMessage and the body off its content' ($facts7.Status -eq 401 -and $facts7.Body -eq $tfBody) "$($facts7.Status) [$($facts7.Body)]"
}
else {
    Skip-Case 'error facts, the pwsh 7 shape' 'this host has no HttpResponseException (Windows PowerShell 5.1); the 5.1 shape above is the one it throws'
}
$recNet = New-Object System.Management.Automation.ErrorRecord((New-Object System.Net.WebException 'No such host is known.'), 'x', 'ConnectionError', $null)
Assert-True 'error facts: a network failure has no response, status 0' ((Get-P20AdoErrorFacts $recNet).Status -eq 0) ''

# Invoke-P20AdoRest, for the rows that do not exit: a JSON answer comes back as
# it was, and a failure that is not a refusal is rethrown as the same error, so a
# caller's own 404 or network handling reads it as before. The refusal rows exit
# 2, so they are typed through the verb, in a fresh shell, below.
function Invoke-RestMethod {
    param($Uri, $Headers, $Method, $Body)
    $script:restSeen = $Headers
    if ($Uri -like '*json*') { return [pscustomobject]@{ count = 0; value = @() } }
    if ($Uri -like '*404*') {
        $ex = New-Object P20Fake51WebException('The remote server returned an error: (404) Not Found.', (New-Object P20Fake51Response(404, '{"message":"not found"}')))
        throw (New-Object System.Management.Automation.ErrorRecord($ex, 'stub', 'InvalidOperation', $null))
    }
    throw (New-Object System.Net.WebException 'No such host is known.')
}
$hdr = Get-P20AdoHeaders -Token 't' -OrgUrl 'https://dev.azure.com/contoso'
Assert-True 'the headers ask Azure DevOps to answer a refused sign-in in words: X-TFS-FedAuthRedirect: Suppress' ($hdr['X-TFS-FedAuthRedirect'] -eq 'Suppress') ''
$ok = Invoke-P20AdoRest -Uri 'https://dev.azure.com/contoso/json' -Headers $hdr -Method Get
Assert-True 'Invoke-P20AdoRest: a JSON answer with zero results comes back as it was' ($ok.count -eq 0 -and $null -ne $ok.value) ''
Assert-True 'Invoke-P20AdoRest: the headers reach the call' ($script:restSeen['X-TFS-FedAuthRedirect'] -eq 'Suppress') ''
$caught = $null
try { $null = Invoke-P20AdoRest -Uri 'https://dev.azure.com/contoso/404' -Headers $hdr -Method Get } catch { $caught = $_ }
Assert-True 'Invoke-P20AdoRest: a 404 is rethrown with its status, for the caller''s own message' ($caught -and (Get-P20AdoHttpStatus $caught) -eq 404) "$caught"
$caught = $null
try { $null = Invoke-P20AdoRest -Uri 'https://dev.azure.com/contoso/net' -Headers $hdr -Method Get } catch { $caught = $_ }
Assert-True 'Invoke-P20AdoRest: a network failure is rethrown as it was' ($caught -and $caught.Exception -is [System.Net.WebException]) "$caught"
Remove-Item Function:\Invoke-RestMethod

Write-Host ""
Write-Host "-- GitHub: GetPRComments typed as the verb, gh stubbed --" -ForegroundColor Cyan
# Typed as the verb in a fresh child shell against a scratch package and hub
# (AGENTS.md: a suite that runs a script directly does not test the verb) --
# Test-EditItem.ps1's shape. `gh` and `git` are replaced in the child by
# functions that WRITE DOWN every argv as JSON and answer from fixture files,
# so nothing reaches GitHub. Every call is held to the trap AGENTS.md names: no
# '&' and no '?' in any argument -- a query travels as -f / -F fields.

. (Join-Path (Join-Path $pkgRoot 'Scripts') 'Resolve-CliPrefix.ps1')
$cfgPrefix = Resolve-P20ConfigPrefix -PackageRoot $pkgRoot
$ghRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-ghcomments-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
$ghPkg = Join-Path $ghRoot 'pkg'
$ghHub = Join-Path $ghRoot 'hub'
$ghFx = Join-Path $ghRoot 'fx'
$ghCalls = Join-Path $ghRoot 'calls.log'
# A write's body travels in a file (--input); the stub copies each one here.
$ghInputs = Join-Path $ghRoot 'inputs.log'
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

function Set-GhFixture([string]$ApiPath, [string[]]$Lines) {
    [System.IO.File]::WriteAllText((Join-Path $ghFx (($ApiPath -replace '/', '_') + '.json')), (($Lines -join "`n") + "`n"), $utf8NoBom)
}
function Set-GhSpace([string]$Slug) {
    $local = [ordered]@{ quietStart = $true; promptsRoot = $ghHub; activeSpace = $Slug }
    [System.IO.File]::WriteAllText((Join-Path $ghPkg 'config.local.json'), ($local | ConvertTo-Json -Depth 4), $utf8NoBom)
}
function New-GhCard([string]$Space, [string]$FileName, [string]$Heading, [string]$PrUrl, [switch]$Crlf) {
    $prBlock = ''
    if ($PrUrl) { $prBlock = "PR URL: $PrUrl`n`n" }
    $text = "# $Heading`n`n## Branch`nyou/x`n`n## Git`nCommits:`n- a41c2e9 the change`n`n$prBlock## Work Item Info`nPriority: 2`n`n---`n`n**Created:** 2026-10-01`n"
    if ($Crlf) { $text = $text -replace "`n", "`r`n" }
    $path = Join-Path $ghHub "$Space/current/$FileName"
    [System.IO.File]::WriteAllText($path, $text, $utf8NoBom)
    return $path
}
function Invoke-GhVerb {
    param([string]$Snippet, [string]$Cwd = '', [string]$Branch = '')
    if (Test-Path $ghCalls) { Remove-Item $ghCalls -Force }
    if (Test-Path $ghInputs) { Remove-Item $ghInputs -Force }
    $p = $ghPkg -replace "'", "''"; $h = $ghHub -replace "'", "''"; $c = $ghCalls -replace "'", "''"; $f = $ghFx -replace "'", "''"
    $in = $ghInputs -replace "'", "''"
    $pre = @"
`$env:PSModulePath = '$p'
`$env:PROMPTS_ROOT = '$h'
`$env:P20_USAGE_LOG_DIR = '$((Join-Path $ghRoot 'log') -replace "'", "''")'
Get-ChildItem Env: | Where-Object { `$_.Name -like 'TEAMS_WEBHOOK_*' } | ForEach-Object { Remove-Item "Env:\`$(`$_.Name)" -ErrorAction SilentlyContinue }
Set-Location -LiteralPath '$((Join-Path $ghRoot 'cwd') -replace "'", "''")'
function global:gh {
    `$a = @(`$args | ForEach-Object { "`$_" })
    Add-Content -Path '$c' -Value (ConvertTo-Json -Compress -InputObject (@('gh') + `$a))
    `$path = @(`$a | Where-Object { `$_ -like 'repos/*' })[0]
    # The fixture's name: the API path; a POST's is prefixed POST_; the diff
    # media type ends .diff; a GraphQL call is graphql_query (_<cursor> past
    # page one) or graphql_<mutation>.
    `$key = (`$path -replace '/', '_')
    `$m = [array]::IndexOf(`$a, '--method')
    if (`$m -ge 0 -and `$a[`$m + 1] -eq 'POST') { `$key = 'POST_' + `$key }
    `$ext = '.json'
    if (`$a -contains 'Accept: application/vnd.github.diff') { `$ext = '.diff' }
    if (`$a[1] -eq 'graphql') {
        `$q = "`$(@(`$a | Where-Object { `$_ -like 'query=*' })[0])"
        `$key = 'graphql_query'
        if (`$q -cmatch '\b(resolveReviewThread|unresolveReviewThread)\(') { `$key = 'graphql_' + `$Matches[1] }
        `$cur = @(`$a | Where-Object { `$_ -like 'cursor=*' })[0]
        if (`$cur) { `$key += '_' + `$cur.Substring(7) }
        `$path = 'graphql'
    }
    `$i = [array]::IndexOf(`$a, '--input')
    if (`$i -ge 0) {
        `$sent = [System.IO.File]::ReadAllText(`$a[`$i + 1])
        Add-Content -Path '$in' -Value `$sent
        # GitHub refuses a whole review when an inline position does not resolve.
        if ((Test-Path -LiteralPath (Join-Path '$f' (`$key + '.reject-inline'))) -and `$sent -match '"comments":\[\{') { `$global:LASTEXITCODE = 1; return 'gh: Unprocessable Entity (HTTP 422)' }
    }
    `$file = Join-Path '$f' (`$key + `$ext)
    if (`$path -and (Test-Path -LiteralPath `$file)) { `$global:LASTEXITCODE = 0; return @(Get-Content -LiteralPath `$file | Where-Object { `$_ -ne '' }) }
    `$global:LASTEXITCODE = 1
    return 'gh: Not Found (HTTP 404)'
}
function global:git {
    `$a = @(`$args | ForEach-Object { "`$_" })
    Add-Content -Path '$c' -Value (ConvertTo-Json -Compress -InputObject (@('git') + `$a))
    `$global:LASTEXITCODE = 0
    if (`$a -contains '--absolute-git-dir') {
        if ('$Cwd' -eq 'code') { if (`$a[0] -eq '-C') { return '/fake/toolkit/.git' }; return '/fake/code/.git' }
        if ('$Cwd' -eq 'toolkit') { return '/fake/toolkit/.git' }
        `$global:LASTEXITCODE = 128; return 'fatal: not a git repository'
    }
    if (`$a -contains '--abbrev-ref') { return '$Branch' }
    if (`$a -contains 'get-url') { return 'git@github.com:acme/gadgets.git' }
}
Import-Module '$p/utilities.psm1' -Force -DisableNameChecking *>`$null
# Tier 1: the tracker "answers" -- the stubs above are what it answers with.
`$global:P20Env = [pscustomobject]@{ Tier = 1; Tracker = 'github' }
"@
    $runner = Join-Path $ghRoot ("run-" + [guid]::NewGuid().ToString('N').Substring(0, 8) + ".ps1")
    [System.IO.File]::WriteAllText($runner, ($pre + "`n" + $Snippet + "`n; `"EXIT=`$LASTEXITCODE`"`n"), $utf8NoBom)
    $out = Invoke-P20TestHost -File $runner
    $text = (($out | ForEach-Object { $_.ToString() }) -join "`n")
    $argv = @()
    # Each call's argv, enumerated: Windows PowerShell 5.1's ConvertFrom-Json hands a
    # JSON array on as ONE object, so @($_ | ConvertFrom-Json) was an array holding
    # the array, and every call read as one argument named System.Object[].
    if (Test-Path $ghCalls) {
        $argv = @(Get-Content $ghCalls -Encoding UTF8 | ForEach-Object {
                $parsed = ConvertFrom-Json -InputObject $_
                , @(foreach ($x in $parsed) { $x })
            })
    }
    $sentBodies = @()
    if (Test-Path $ghInputs) { $sentBodies = @(Get-Content $ghInputs | Where-Object { $_ } | ForEach-Object { $_ | ConvertFrom-Json }) }
    return [pscustomobject]@{ Text = $text; Calls = $argv; Inputs = $sentBodies }
}
# The tracker calls the verb made. The module's own tier probe (`gh auth
# status`, a read of the sign-in) is not the verb's and is left out.
function Get-GhCalls($r) { return @($r.Calls | Where-Object { $_[0] -eq 'gh' -and -not ($_[1] -eq 'auth' -and $_[2] -eq 'status') }) }
function Format-Calls($r) { return (@($r.Calls | ForEach-Object { $_ -join ' ' }) -join ' | ') }
function Test-NoQueryInArgv($r) {
    # No '&' anywhere, and no '?' in an API path: a query is -f / -F fields.
    foreach ($call in (Get-GhCalls $r)) {
        foreach ($arg in $call) { if ($arg.Contains('&')) { return $false } }
        foreach ($arg in @($call | Where-Object { $_ -like 'repos/*' })) { if ($arg.Contains('?')) { return $false } }
    }
    return $true
}
# The check has teeth: the call the trap warns about would fail it.
Assert-True 'the argv check refuses a query in the URL (it is not vacuous)' `
    (-not (Test-NoQueryInArgv ([pscustomobject]@{ Calls = @(, @('gh', 'api', 'repos/acme/widgets/pulls?state=all&per_page=50')) })))

$prFixture = @(
    '{',
    '  "number": 12, "title": "Widget export",',
    '  "html_url": "https://github.com/acme/widgets/pull/12",',
    '  "head": { "ref": "you/41-widget-export" },',
    '  "body": "Adds export.\n\nIssue: #41"',
    '}'
)
$reviewLines = @(
    '{"id":2412345678,"path":"src/export.ts","line":40,"original_line":40,"user":{"login":"reviewer-a","type":"User"},"body":"This loop is quadratic.\r\n```suggestion\nfor (const x of xs) {}\n```","created_at":"2026-10-01T10:00:00Z"}',
    '{"id":2412345690,"in_reply_to_id":2412345678,"path":"src/export.ts","line":40,"user":{"login":"author-b","type":"User"},"body":"Fixed in abc1234.","created_at":"2026-10-01T11:00:00Z"}',
    '{"id":2412345700,"path":"src/old.ts","line":null,"original_line":7,"user":{"login":"lint-bot[bot]","type":"Bot"},"body":"Unused import.","created_at":"2026-10-01T10:30:00Z"}'
)
$issueLines = @(
    '{"id":3300000001,"user":{"login":"reviewer-a","type":"User"},"body":"Overall: close, see inline.","created_at":"2026-10-01T09:00:00Z"}',
    '{"id":3300000002,"user":{"login":"ci-bot[bot]","type":"Bot"},"body":"Coverage 81%","created_at":"2026-10-01T09:05:00Z"}'
)
$reviewsLines = @(
    '{"id":2900000001,"state":"CHANGES_REQUESTED","user":{"login":"reviewer-a","type":"User"},"body":"Please fix the loop before merge.","submitted_at":"2026-10-01T10:01:00Z"}',
    '{"id":2900000002,"state":"APPROVED","user":{"login":"reviewer-c","type":"User"},"body":"","submitted_at":"2026-10-01T12:00:00Z"}'
)

try {
    New-Item -ItemType Directory -Path $ghPkg, $ghHub, $ghFx, (Join-Path $ghRoot 'log'), (Join-Path $ghRoot 'cwd') -Force | Out-Null
    foreach ($file in @('utilities.psm1', 'config.default.json', 'consts.json')) { Copy-Item (Join-Path $pkgRoot $file) $ghPkg -Force }
    foreach ($dir in @('Scripts', 'Config', 'templates', 'agentic')) { Copy-Item (Join-Path $pkgRoot $dir) $ghPkg -Recurse -Force }
    $hubJson = @'
{
  "hub": 1,
  "spaces": [
    { "slug": "widgets", "name": "Widgets", "status": "active", "promptsFolder": "widgets", "org": "https://github.com/acme/widgets" },
    { "slug": "acme", "name": "Acme", "status": "active", "promptsFolder": "acme", "org": "https://github.com/acme",
      "projects": [ { "name": "widgets", "repo": "widgets" }, { "name": "gadgets", "repo": "gadgets" } ] }
  ]
}
'@
    [System.IO.File]::WriteAllText((Join-Path $ghHub 'hub.json'), $hubJson, $utf8NoBom)
    foreach ($s in @('widgets', 'acme')) { New-Item -ItemType Directory -Path (Join-Path $ghHub "$s/current") -Force | Out-Null }

    foreach ($repo in @('widgets', 'gadgets')) {
        Set-GhFixture "repos/acme/$repo/pulls/12" ($prFixture -replace 'acme/widgets', "acme/$repo")
        Set-GhFixture "repos/acme/$repo/pulls/12/comments" $reviewLines
        Set-GhFixture "repos/acme/$repo/issues/12/comments" $issueLines
        Set-GhFixture "repos/acme/$repo/pulls/12/reviews" $reviewsLines
    }
    Set-GhFixture 'repos/acme/widgets/pulls' @('[{"number":12,"head":{"ref":"you/41-widget-export"}}]')
    Set-GhFixture 'repos/acme/gadgets/pulls/5' @('{"number":5,"title":"Gadget fix","html_url":"https://github.com/acme/gadgets/pull/5","head":{"ref":"someone/unrelated"},"body":"Fixes #8"}')
    foreach ($empty in @('repos/acme/gadgets/pulls/5/comments', 'repos/acme/gadgets/issues/5/comments', 'repos/acme/gadgets/pulls/5/reviews')) { Set-GhFixture $empty @() }

    # -- 1. The card names the PR: no checkout, no lookup, three channels read --
    Set-GhSpace 'widgets'
    $wCard = New-GhCard -Space 'widgets' -FileName '41-widget-export.prompt.md' -Heading 'Bug 41: Widget export' -PrUrl 'https://github.com/acme/widgets/pull/12' -Crlf
    $r = Invoke-GhVerb "${cfgPrefix}GetPRComments 12"
    $paths = @(Get-GhCalls $r | ForEach-Object { @($_ | Where-Object { $_ -like 'repos/*' })[0] })
    Assert-True 'it exits 0' ($r.Text -match 'EXIT=0') $r.Text
    Assert-True 'it says which space and tracker it is in' ($r.Text -match '\[\*\] In Widgets \(gh\)') $r.Text
    Assert-True 'the card answers which repository: no git call at all' (@($r.Calls | Where-Object { $_[0] -eq 'git' }).Count -eq 0) (Format-Calls $r)
    Assert-True 'it reads the PR, then inline comments, the conversation and the reviews -- and nothing else' `
        (($paths -join ',') -eq 'repos/acme/widgets/pulls/12,repos/acme/widgets/pulls/12/comments,repos/acme/widgets/issues/12/comments,repos/acme/widgets/pulls/12/reviews') (Format-Calls $r)
    Assert-True 'every gh call is a read through gh api' (@(Get-GhCalls $r | Where-Object { $_[1] -ne 'api' -or ($_ -contains 'POST') }).Count -eq 0) (Format-Calls $r)
    Assert-True 'the lists are paginated, as GET, with per_page as a field' (@(Get-GhCalls $r | Where-Object { ($_ -contains '--paginate') -and ($_ -contains 'GET') -and ($_ -contains 'per_page=100') }).Count -eq 3) (Format-Calls $r)
    Assert-True 'and no query string reaches gh: no & and no ? in any argument' (Test-NoQueryInArgv $r) (Format-Calls $r)
    $after = [System.IO.File]::ReadAllText($wCard)
    Assert-True 'the card gets the review heading for PR 12' ($after -match '## PR Review Comments \(PR 12\)') $after
    Assert-True 'with the GitHub PR URL in it' ($after -match 'PR URL: https://github\.com/acme/widgets/pull/12') $after
    Assert-True 'five blocks: the opener, its reply as a follow-up, the bot inline comment, the review, the conversation comment' `
        (([regex]::Matches($after, '(?m)^### Comment \d+ \(Thread \d+\)')).Count -eq 5) $after
    Assert-True 'the inline opener carries its file, line, reviewer and status' `
        ($after -match "### Comment \d+ \(Thread 2412345678\)\r\nLine: ``src/export\.ts`` L40\r\nReviewer/Bot: reviewer-a\r\nPublished: 2026-10-01T10:00:00Z\r\nStatus: review comment\r\n") $after
    Assert-True 'the reply is a follow-up of its thread, by its own GitHub id' ($after -match 'Follow-up: \(Thread 2412345678 / Comment 2412345690\)') $after
    Assert-True 'GitHub''s suggestion block is the code suggestion' ($after -match "Code suggestion:\r\n``````\r\nfor \(const x of xs\) \{\}\r\n``````") $after
    Assert-True 'the review summary is a thread with its state' ($after -match "\(Thread 2900000001\)[\s\S]*?Status: review, changes requested\r\nComment: Please fix the loop before merge\.") $after
    Assert-True 'the human conversation comment is a thread' ($after -match "\(Thread 3300000001\)[\s\S]*?Status: conversation\r\nComment: Overall: close, see inline\.") $after
    Assert-True 'the bot conversation comment is not triaged...' (-not ($after -match 'Coverage 81%')) $after
    Assert-True '...but named on the Non-actionable line' ($after -match 'Non-actionable threads \(bot comments on the conversation tab -- recorded for dedup, not for triage\): \(Thread 3300000002\)') $after
    Assert-True 'the approval with no text is nowhere in the card' (-not ($after -match '2900000002')) $after
    Assert-True 'a CRLF card stays CRLF: no bare LF anywhere' (-not ($after -match '(?<!\r)\n')) $after
    $recs = @(Get-ChildItem (Join-Path $ghHub 'widgets/pr-comments') -Filter '*-PR12.md' -ErrorAction SilentlyContinue)
    Assert-True 'the pr-comments side record is written, naming the repository' ($recs.Count -eq 1 -and ([System.IO.File]::ReadAllText($recs[0].FullName) -match 'Repository: acme/widgets'))

    # -- 2. Again: nothing new, nothing written ------------------------------------
    $once = [System.IO.File]::ReadAllText($wCard)
    $r = Invoke-GhVerb "${cfgPrefix}GetPRComments 12"
    Assert-True 're-run: no new comments, and the card is byte-for-byte as it was' ($r.Text -match 'No new comments' -and [System.IO.File]::ReadAllText($wCard) -eq $once -and $r.Text -match 'EXIT=0') $r.Text

    # -- 3. A reviewer answers in the thread: only that reply comes, as round 2 -----
    Set-GhFixture 'repos/acme/widgets/pulls/12/comments' ($reviewLines + '{"id":2412345800,"in_reply_to_id":2412345678,"path":"src/export.ts","line":40,"user":{"login":"reviewer-a","type":"User"},"body":"That fix is not enough.","created_at":"2026-10-02T09:00:00Z"}')
    $r = Invoke-GhVerb "${cfgPrefix}GetPRComments 12"
    $after = [System.IO.File]::ReadAllText($wCard)
    $added = $after.Substring($once.Length)
    Assert-True 'a new reply is appended as round 2, one block' ($added -match 'Round 2 \(PR 12\)' -and ([regex]::Matches($added, '(?m)^### Comment ')).Count -eq 1) $added
    Assert-True 'as a follow-up of its thread' ($added -match 'Follow-up: \(Thread 2412345678 / Comment 2412345800\)' -and $added -match 'That fix is not enough') $added
    Set-GhFixture 'repos/acme/widgets/pulls/12/comments' $reviewLines

    # -- 4. By branch: the PR is found with -f fields, not a URL query --------------
    $r = Invoke-GhVerb "${cfgPrefix}GetPRComments -BranchName you/41-widget-export"
    $list = @(Get-GhCalls $r | Where-Object { $_ -contains 'repos/acme/widgets/pulls' })
    Assert-True '-BranchName lists the repo''s pulls once, as GET' ($list.Count -eq 1 -and $list[0] -contains 'GET') (Format-Calls $r)
    Assert-True 'with head=<owner>:<branch> and state=all as -f fields' ($list.Count -eq 1 -and (($list[0] -join ' ') -match '-f head=acme:you/41-widget-export -f state=all')) (Format-Calls $r)
    Assert-True 'and no query string reaches gh: no & and no ? in any argument' (Test-NoQueryInArgv $r) (Format-Calls $r)
    Assert-True 'then reads PR 12 and finds the card by its branch (nothing new to add)' ($r.Text -match 'Matched prompt file by branch: 41-widget-export' -and $r.Text -match 'No new comments' -and $r.Text -match 'EXIT=0') $r.Text

    # -- 5. A PR the Space cannot place --------------------------------------------
    $r = Invoke-GhVerb "${cfgPrefix}GetPRComments 99"
    Assert-True 'a PR GitHub does not have is refused, exit 2, in one block' ($r.Text -match 'Error: PR #99 not found on acme/widgets' -and $r.Text -match 'EXIT=2' -and ([regex]::Matches($r.Text, '(?m)^Error: ')).Count -eq 1 -and -not ($r.Text -match 'exit code 2')) $r.Text

    # -- 5b. A bracket in the path is a name, not a pattern ----------------------
    # Read as a pattern it says "no file", and the file would be replaced by the
    # new comments alone.
    $bracketed = Join-Path $ghRoot 'notes[1].md'
    [System.IO.File]::WriteAllText($bracketed, "# Worked on`n`nA day of notes.`n", $utf8NoBom)
    Set-GhSpace 'widgets'
    $r = Invoke-GhVerb "${cfgPrefix}GetPRComments 12 -OutputFile '$($bracketed -replace "'", "''")'"
    $bracketedAfter = [System.IO.File]::ReadAllText($bracketed)
    Assert-True 'a bracket in the path keeps the file: what it held is still there' ($bracketedAfter -match 'A day of notes') $bracketedAfter
    Assert-True 'and the comments are added to it' ($bracketedAfter -match 'PR Review Comments') $r.Text

    # -- 5c. A card that is there and cannot be read is a stated refusal ----------
    # Before, the read threw into the generic block. Nothing is written either way;
    # now the verb says so, once, with exit 2.
    $unreadable = Join-Path $ghRoot 'notes-folder.md'
    [void][System.IO.Directory]::CreateDirectory($unreadable)
    $r = Invoke-GhVerb "${cfgPrefix}GetPRComments 12 -OutputFile '$($unreadable -replace "'", "''")'"
    Assert-True 'a card that cannot be read: refused once, exit 2, saying nothing was written' (
        $r.Text -match 'EXIT=2' -and $r.Text -match 'could not be read, so nothing was written' -and
        $r.Text -notmatch 'exit code' -and ([regex]::Matches($r.Text, 'Error:').Count -eq 1)) $r.Text
    Assert-True 'and nothing was written into it' (@(Get-ChildItem -LiteralPath $unreadable -Force).Count -eq 0)

    # -- 6. An owner-grained Space with two repositories --------------------------
    Set-GhSpace 'acme'
    $gCard = New-GhCard -Space 'acme' -FileName '7-gadget-fix.prompt.md' -Heading 'Bug 7: Gadget fix' -PrUrl 'https://github.com/acme/gadgets/pull/12'
    $r = Invoke-GhVerb "${cfgPrefix}GetPRComments 12"
    $paths = @(Get-GhCalls $r | ForEach-Object { @($_ | Where-Object { $_ -like 'repos/*' })[0] })
    Assert-True 'the card''s PR URL picks the repository among two: every read is acme/gadgets' ($paths.Count -eq 4 -and @($paths | Where-Object { $_ -notlike 'repos/acme/gadgets/*' }).Count -eq 0) (Format-Calls $r)
    Assert-True 'and the card is written' ([System.IO.File]::ReadAllText($gCard) -match '## PR Review Comments \(PR 12\)')

    $r = Invoke-GhVerb "${cfgPrefix}GetPRComments 5"
    Assert-True 'no card names PR 5 and the Space has two repos: refused, exit 2, naming both' ($r.Text -match 'Error: Issue numbers are per-repository, and this board has 2: widgets, gadgets' -and $r.Text -match 'EXIT=2') $r.Text
    Assert-True 'and the hint says -Repository' ($r.Text -match 'Hint:\s+Pass it: .*GetPRComments <PrId> -Repository <owner>/<name>') $r.Text
    Assert-True 'and gh is never asked: nothing is guessed' ((Get-GhCalls $r).Count -eq 0) (Format-Calls $r)

    $r = Invoke-GhVerb "${cfgPrefix}GetPRComments 5" -Cwd 'toolkit'
    Assert-True 'standing in the Toolkit''s own checkout, its remote is not read: still refused' ($r.Text -match 'EXIT=2' -and -not (@($r.Calls | Where-Object { $_ -contains 'get-url' }).Count)) (Format-Calls $r)

    $r = Invoke-GhVerb "${cfgPrefix}GetPRComments" -Cwd 'toolkit' -Branch 'main'
    Assert-True 'with nothing named in the Toolkit''s own checkout: the ADO refusal, before any lookup' ($r.Text -match "Error: .*the Toolkit's own checkout" -and $r.Text -match 'EXIT=2' -and (Get-GhCalls $r).Count -eq 0) $r.Text

    $scratch = Join-Path $ghRoot 'scratch.md'
    $r = Invoke-GhVerb "${cfgPrefix}GetPRComments 5 -Repository gadgets -OutputFile '$scratch'"
    $paths = @(Get-GhCalls $r | ForEach-Object { @($_ | Where-Object { $_ -like 'repos/*' })[0] })
    Assert-True '-Repository <name> is read under the Space''s owner' ($paths.Count -ge 1 -and $paths[0] -eq 'repos/acme/gadgets/pulls/5' -and $r.Text -match 'EXIT=0') (Format-Calls $r)

    $iCard = New-GhCard -Space 'acme' -FileName '8-gadget-thing.prompt.md' -Heading 'Bug 8: Gadget thing'
    $r = Invoke-GhVerb "${cfgPrefix}GetPRComments 5" -Cwd 'code'
    $paths = @(Get-GhCalls $r | ForEach-Object { @($_ | Where-Object { $_ -like 'repos/*' })[0] })
    Assert-True 'standing in a code checkout, its GitHub remote names the repository' ($paths.Count -ge 1 -and $paths[0] -eq 'repos/acme/gadgets/pulls/5') (Format-Calls $r)
    Assert-True 'the card is the issue the PR body closes ("Fixes #8")' ($r.Text -match 'Matched prompt file: 8-gadget-thing' -and $r.Text -match 'EXIT=0') $r.Text
    Assert-True 'with no comments yet, the PR URL alone is written: the card reads Code Review' ([System.IO.File]::ReadAllText($iCard) -match '(?m)^PR URL: https://github\.com/acme/gadgets/pull/5$') ([System.IO.File]::ReadAllText($iCard))

    $iBefore = [System.IO.File]::ReadAllText($iCard)
    $r = Invoke-GhVerb "${cfgPrefix}GetPRComments 5"
    Assert-True 'run again, the card itself now names PR 5: no checkout needed, and no git remote read' ($r.Text -match 'The card names it: 8-gadget-thing' -and -not (@($r.Calls | Where-Object { $_ -contains 'get-url' }).Count) -and $r.Text -match 'EXIT=0') $r.Text
    Assert-True 'and the PR URL line is not written twice' ([System.IO.File]::ReadAllText($iCard) -eq $iBefore)

    # == The write side: ReplyPR and AddPRReview, typed, with the same stubs ======
    Set-GhSpace 'widgets'
    $prApi = 'https://api.github.com/repos/acme/widgets'
    Set-GhFixture 'repos/acme/widgets/pulls/comments/2412345690' @("{`"id`":2412345690,`"in_reply_to_id`":2412345678,`"pull_request_url`":`"$prApi/pulls/12`",`"html_url`":`"https://github.com/acme/widgets/pull/12#discussion_r2412345690`"}")
    Set-GhFixture 'repos/acme/widgets/pulls/comments/2412345700' @("{`"id`":2412345700,`"pull_request_url`":`"$prApi/pulls/12`",`"html_url`":`"https://github.com/acme/widgets/pull/12#discussion_r2412345700`"}")
    Set-GhFixture 'repos/acme/widgets/issues/comments/3300000001' @("{`"id`":3300000001,`"issue_url`":`"$prApi/issues/12`",`"html_url`":`"https://github.com/acme/widgets/pull/12#issuecomment-3300000001`"}")
    Set-GhFixture 'repos/acme/widgets/pulls/12/reviews/2900000001' @('{"id":2900000001,"state":"CHANGES_REQUESTED","html_url":"https://github.com/acme/widgets/pull/12#pullrequestreview-2900000001"}')
    Set-GhFixture 'POST/repos/acme/widgets/pulls/12/comments/2412345678/replies' @('{"id":2412345999}')
    Set-GhFixture 'POST/repos/acme/widgets/pulls/12/comments/2412345700/replies' @('{"id":2412346000}')
    Set-GhFixture 'POST/repos/acme/widgets/issues/12/comments' @('{"id":3300000099}')
    # Page one of reviewThreads holds neither thread, so the lookup must page.
    Set-GhFixture 'graphql/query' @('{"data":{"repository":{"pullRequest":{"reviewThreads":{"pageInfo":{"hasNextPage":true,"endCursor":"CUR1"},"nodes":[{"id":"PRRT_other","isResolved":false,"comments":{"nodes":[{"databaseId":1}]}}]}}}}}')
    Set-GhFixture 'graphql/query/CUR1' @('{"data":{"repository":{"pullRequest":{"reviewThreads":{"pageInfo":{"hasNextPage":false,"endCursor":"CUR2"},"nodes":[{"id":"PRRT_x","isResolved":false,"comments":{"nodes":[{"databaseId":2412345678}]}},{"id":"PRRT_y","isResolved":true,"comments":{"nodes":[{"databaseId":2412345700}]}}]}}}}}')
    Set-GhFixture 'graphql/resolveReviewThread' @('{"data":{"resolveReviewThread":{"thread":{"isResolved":true}}}}')
    Set-GhFixture 'graphql/unresolveReviewThread' @('{"data":{"unresolveReviewThread":{"thread":{"isResolved":false}}}}')
    # A public repository: a write to it carries the one line (Get-RepoVisibility.ps1).
    Set-GhFixture 'repos/acme/widgets' @('{"full_name":"acme/widgets","visibility":"public"}')
    function Get-GqlCalls($r) { return @(Get-GhCalls $r | Where-Object { $_[2] -eq 'graphql' }) }

    # -- R1. A status GitHub has no word for: refused, before anything is asked --
    foreach ($bad in @('wontFix', 'byDesign', 'pending')) {
        $before = [System.IO.File]::ReadAllText($wCard)
        $r = Invoke-GhVerb "${cfgPrefix}ReplyPR 12 2412345690 -Reply 'Not this time.' -Status $bad"
        Assert-True "ReplyPR -Status $bad on GitHub: refused, exit 2, one block naming the status" `
            ($r.Text -match "Error: -Status $bad has no equivalent on GitHub" -and $r.Text -match 'EXIT=2' -and ([regex]::Matches($r.Text, '(?m)^Error: ')).Count -eq 1) $r.Text
        Assert-True "...and nothing was asked or posted: no gh call, no git call, the card untouched ($bad)" `
            ((Get-GhCalls $r).Count -eq 0 -and @($r.Calls | Where-Object { $_[0] -eq 'git' }).Count -eq 0 -and [System.IO.File]::ReadAllText($wCard) -eq $before) (Format-Calls $r)
    }

    # -- R1b. A word that is no status at all: the verb's own list is the contract's
    #    (consts.json replyStatuses.ado), stated once, before anything is asked.
    $before = [System.IO.File]::ReadAllText($wCard)
    $r = Invoke-GhVerb "${cfgPrefix}ReplyPR 12 2412345690 -Reply 'Not this time.' -Status resolved"
    Assert-True 'ReplyPR -Status <not a status>: refused, exit 2, one block naming the word and the contract''s six' `
        ($r.Text -match 'Error: -Status resolved is not a thread status' -and $r.Text -match [regex]::Escape("Use one of $($contractStatuses -join ', ')") -and $r.Text -match 'consts\.json replyStatuses\.ado' -and $r.Text -match 'EXIT=2' -and ([regex]::Matches($r.Text, '(?m)^Error: ')).Count -eq 1) $r.Text
    Assert-True '...and nothing was asked or posted: no gh call, the card untouched' `
        ((Get-GhCalls $r).Count -eq 0 -and [System.IO.File]::ReadAllText($wCard) -eq $before) (Format-Calls $r)

    # -- R2. A reply in an inline thread, -Status fixed: REST reply, GraphQL resolve --
    $replyText = 'Fixed in "abc1234" -- see a && b.'
    $r = Invoke-GhVerb "${cfgPrefix}ReplyPR 12 2412345690 -Reply '$replyText' -Status fixed"
    $paths = @(Get-GhCalls $r | ForEach-Object { @($_ | Where-Object { $_ -like 'repos/*' })[0] } | Where-Object { $_ })
    Assert-True 'ReplyPR on GitHub exits 0, with a -ThreadId past 32 bits' ($r.Text -match 'EXIT=0' -and 2412345690 -gt [int]::MaxValue) $r.Text
    Assert-True 'the card names the repository: no git call' (@($r.Calls | Where-Object { $_[0] -eq 'git' -and $_ -contains 'get-url' }).Count -eq 0) (Format-Calls $r)
    Assert-True 'it looks the id up, asks the repository''s visibility, then replies to the thread''s ROOT through REST' `
        (($paths -join ',') -eq 'repos/acme/widgets/pulls/comments/2412345690,repos/acme/widgets,repos/acme/widgets/pulls/12/comments/2412345678/replies') (Format-Calls $r)
    Assert-True 'a public repository: the line, once, before the write' (@([regex]::Matches($r.Text, '\[!\] This repository is public')).Count -eq 1 -and $r.Text.IndexOf('This repository is public') -lt $r.Text.IndexOf('Reply posted')) $r.Text
    $postCall = @(Get-GhCalls $r | Where-Object { $_ -contains 'repos/acme/widgets/pulls/12/comments/2412345678/replies' })[0]
    Assert-True 'the reply is a POST whose body travels as a file (--input), not in argv' ($postCall -contains 'POST' -and $postCall -contains '--input' -and -not (@($postCall | Where-Object { $_ -like 'body=*' }).Count)) (Format-Calls $r)
    Assert-True 'the body is the reply, byte for byte: quotes and ampersands intact' (@($r.Inputs).Count -eq 1 -and $r.Inputs[0].body -eq $replyText) ((@($r.Inputs) | ConvertTo-Json -Compress))
    $gql = @(Get-GqlCalls $r)
    Assert-True 'the thread''s node id is looked up by GraphQL, a page at a time: page two by its cursor' `
        ($gql.Count -eq 3 -and ($gql[0] -contains 'owner=acme') -and ($gql[0] -contains 'name=widgets') -and ($gql[0] -contains 'number=12') -and -not (@($gql[0] | Where-Object { $_ -like 'cursor=*' }).Count) -and ($gql[1] -contains 'cursor=CUR1')) (Format-Calls $r)
    Assert-True 'then resolveReviewThread on THAT node -- the id travels as a variable' (($gql[2] -join ' ') -match 'query=mutation\(\$threadId: ID!\) \{ resolveReviewThread\(' -and $gql[2] -contains 'threadId=PRRT_x') (Format-Calls $r)
    Assert-True 'no query string reaches gh, and no double quote rides in a GraphQL argument' `
        ((Test-NoQueryInArgv $r) -and -not (@($gql | ForEach-Object { $_ } | Where-Object { $_.Contains('"') }).Count)) (Format-Calls $r)
    Assert-True 'it says the thread is resolved' ($r.Text -match "Thread 2412345678 resolved \('fixed'\)") $r.Text
    $after = [System.IO.File]::ReadAllText($wCard)
    Assert-True 'the card''s slot for the ROOT thread is filled, and its Status reads resolved' `
        ($after -match "\(Thread 2412345678\)\r\nLine: [^\r]*\r\nReviewer/Bot: reviewer-a\r\nPublished: [^\r]*\r\nStatus: resolved\r\n[\s\S]*?Reply: Fixed in `"abc1234`"") $after
    Assert-True 'a CRLF card stays CRLF after the reply' (-not ($after -match '(?<!\r)\n')) $after

    # -- R3. -Status active reopens a resolved thread; on an open one it does nothing --
    $r = Invoke-GhVerb "${cfgPrefix}ReplyPR 12 2412345700 -Reply 'Reopening: the import is used after all.' -Status active"
    $gql = @(Get-GqlCalls $r)
    Assert-True '-Status active on a resolved thread: unresolveReviewThread on its node' ($r.Text -match 'EXIT=0' -and $gql.Count -eq 3 -and (($gql[2] -join ' ') -match 'unresolveReviewThread\(') -and $gql[2] -contains 'threadId=PRRT_y') (Format-Calls $r)
    # The slot is filled and Posted: holds the day: a second post to it is refused, nothing sent.
    $afterR3 = [System.IO.File]::ReadAllText($wCard)
    $todayStamp = (Get-Date).ToString('yyyy-MM-dd')
    Assert-True 'the card''s Posted: line for that thread holds today, in the card''s own CRLF endings' ($afterR3 -match "\(Thread 2412345700\)[\s\S]*?Reply: Reopening: the import is used after all\.\r\nPosted: $todayStamp\r\n") $afterR3
    $r = Invoke-GhVerb "${cfgPrefix}ReplyPR 12 2412345700 -Reply 'Again.' -Status fixed"
    Assert-True 'ReplyPR on a thread already posted: refused, exit 2, naming the day, once' `
        ($r.Text -match "Error: Thread 2412345700 was already posted on $todayStamp\." -and $r.Text -match 'EXIT=2' -and ([regex]::Matches($r.Text, '(?m)^Error: ')).Count -eq 1) $r.Text
    Assert-True '...and nothing was posted or resolved: no write call, the card untouched' `
        (@(Get-GhCalls $r | Where-Object { $_ -contains 'POST' -or $_ -contains 'graphql' }).Count -eq 0 -and [System.IO.File]::ReadAllText($wCard) -eq $afterR3) (Format-Calls $r)
    # Cleared by hand, as the hint says, the thread can be answered again.
    [System.IO.File]::WriteAllText($wCard, ($afterR3 -replace "(?<=Reply: Reopening: the import is used after all\.\r\n)Posted: $todayStamp", 'Posted: '), $utf8NoBom)
    $r = Invoke-GhVerb "${cfgPrefix}ReplyPR 12 2412345700 -Reply 'Done.' -Status fixed"
    $gql = @(Get-GqlCalls $r)
    Assert-True '-Status fixed on a thread already resolved: said, and no mutation sent' ($r.Text -match 'EXIT=0' -and $r.Text -match 'Thread 2412345700 is already resolved' -and $gql.Count -eq 2) (Format-Calls $r)

    # -- R3b. A status gh refuses is a warning on a reply that was posted: exit 0 --------------
    # The card names the PR, so no git call follows and gh's code would be the verb's last word.
    foreach ($gone in @(@{ File = 'graphql_unresolveReviewThread.json'; Why = 'the resolve mutation' }, @{ File = 'graphql_query_CUR1.json'; Why = 'the thread lookup' })) {
        $held = [System.IO.File]::ReadAllText($wCard)
        [System.IO.File]::WriteAllText($wCard, ($held -replace "(?<=\(Thread 2412345700\)[\s\S]*?Reply: [^\r]*\r\n)Posted: $todayStamp", 'Posted: '), $utf8NoBom)
        Move-Item -LiteralPath (Join-Path $ghFx $gone.File) -Destination (Join-Path $ghRoot ($gone.File + '.away'))
        $r = Invoke-GhVerb "${cfgPrefix}ReplyPR 12 2412345700 -Reply 'Again, done.' -Status active"
        Move-Item -LiteralPath (Join-Path $ghRoot ($gone.File + '.away')) -Destination (Join-Path $ghFx $gone.File)
        Assert-True "ReplyPR -Status with $($gone.Why) refused: the reply is posted, the warning, exit 0, no Error:" ($r.Text -match 'Warning: Reply posted, but' -and $r.Text -match 'EXIT=0' -and $r.Text -notmatch '(?m)^Error: ' -and $r.Text -notmatch 'exit code') $r.Text
    }

    # -- R4. A conversation comment: a new comment, and never a resolve --------------
    $r = Invoke-GhVerb "${cfgPrefix}ReplyPR 12 3300000001 -Reply 'Thanks -- inline answers below.' -Status fixed"
    $paths = @(Get-GhCalls $r | ForEach-Object { @($_ | Where-Object { $_ -like 'repos/*' })[0] } | Where-Object { $_ })
    Assert-True 'a conversation id: the review-comment lookup misses, the conversation one answers, a new comment is posted' `
        (($paths -join ',') -eq 'repos/acme/widgets/pulls/comments/3300000001,repos/acme/widgets/issues/comments/3300000001,repos/acme/widgets,repos/acme/widgets/issues/12/comments' -and $r.Text -match 'EXIT=0') (Format-Calls $r)
    Assert-True 'opening with a link to the comment it answers' (@($r.Inputs).Count -eq 1 -and $r.Inputs[0].body -eq "In reply to https://github.com/acme/widgets/pull/12#issuecomment-3300000001:`n`nThanks -- inline answers below.") ((@($r.Inputs) | ConvertTo-Json -Compress))
    $r4Body = [string]@($r.Inputs)[0].body
    Assert-True 'no GraphQL at all, and -Status is said not to apply' ((Get-GqlCalls $r).Count -eq 0 -and $r.Text -match '-Status fixed not applied: on GitHub a conversation comment has no thread to resolve') $r.Text
    $after = [System.IO.File]::ReadAllText($wCard)
    Assert-True 'the card''s slot for that comment is filled, its Status left as it was' ($after -match "\(Thread 3300000001\)[\s\S]*?Status: conversation\r\nComment: [^\r]*\r\nCode suggestion: \(none\)\r\nDecision: [^\r]*\r\nReply: Thanks -- inline answers below\.") $after

    # -- R5. A review's summary: the same new comment --------------------------------
    $r = Invoke-GhVerb "${cfgPrefix}ReplyPR 12 2900000001 -Reply 'Loop fixed.'"
    $paths = @(Get-GhCalls $r | ForEach-Object { @($_ | Where-Object { $_ -like 'repos/*' })[0] } | Where-Object { $_ })
    Assert-True 'a review summary id: found third, answered on the conversation tab' `
        ($paths[-1] -eq 'repos/acme/widgets/issues/12/comments' -and $paths -contains 'repos/acme/widgets/pulls/12/reviews/2900000001' -and $r.Inputs[0].body -match '^In reply to https://github\.com/acme/widgets/pull/12#pullrequestreview-2900000001:' -and $r.Text -match 'EXIT=0') (Format-Calls $r)

    $r5Body = [string]@($r.Inputs)[0].body

    # -- R4/R5 read back: GetPRComments folds each answer into the thread it answers --
    $replyLines = @(
        (@{ id = 3300000099; user = @{ login = 'you'; type = 'User' }; body = $r4Body; created_at = '2026-10-03T10:00:00Z' } | ConvertTo-Json -Compress),
        (@{ id = 3300000100; user = @{ login = 'you'; type = 'User' }; body = $r5Body; created_at = '2026-10-03T10:01:00Z' } | ConvertTo-Json -Compress)
    )
    Set-GhFixture 'repos/acme/widgets/issues/12/comments' ($issueLines + $replyLines)
    $r = Invoke-GhVerb "${cfgPrefix}GetPRComments 12"
    $after = [System.IO.File]::ReadAllText($wCard)
    Assert-True 'GetPRComments reads ReplyPR''s answer to a conversation comment back as a follow-up of that thread' `
        ($r.Text -match 'EXIT=0' -and $after -match '### Comment \d+ \(Thread 3300000001\)\r\nFollow-up: \(Thread 3300000001 / Comment 3300000099\)') $after
    Assert-True '...and its answer to a review summary as a follow-up of the summary''s thread' ($after -match '### Comment \d+ \(Thread 2900000001\)\r\nFollow-up: \(Thread 2900000001 / Comment 3300000100\)') $after
    Assert-True 'neither answer is a thread of its own' (-not ($after -match '\(Thread 3300000099\)') -and -not ($after -match '\(Thread 3300000100\)')) $after
    Assert-True 'the answer reads as GitHub has it, lead and all' ($after -match 'Comment: In reply to https://github\.com/acme/widgets/pull/12#issuecomment-3300000001:\s+Thanks -- inline answers below\.') $after
    $once = [System.IO.File]::ReadAllText($wCard)
    $r = Invoke-GhVerb "${cfgPrefix}GetPRComments 12"
    Assert-True 're-run after the fold: no new comments, and the card is byte-for-byte as it was' ($r.Text -match 'No new comments' -and $r.Text -match 'EXIT=0' -and [System.IO.File]::ReadAllText($wCard) -eq $once) $r.Text

    # A reply drafted in the file: with no -Reply, ReplyPR posts it and records the day.
    $draftCard = [System.IO.File]::ReadAllText($wCard)
    $draftRx = '(?s)(### Comment \d+ \(Thread 3300000001\)\r\nFollow-up: \(Thread 3300000001 / Comment 3300000099\).*?\r\nReply: )(\r\nPosted: \r\n)'
    Assert-True 'the follow-up block holds an empty Reply: and an empty Posted: for the draft' ($draftCard -match $draftRx) $draftCard
    [System.IO.File]::WriteAllText($wCard, ([regex]::Replace($draftCard, $draftRx, '${1}Drafted in the file.${2}')), $utf8NoBom)
    $r = Invoke-GhVerb "${cfgPrefix}ReplyPR 12 3300000001"
    Assert-True 'ReplyPR with no -Reply posts the reply drafted in the card' ($r.Text -match 'EXIT=0' -and @($r.Inputs).Count -eq 1 -and $r.Inputs[0].body -match 'Drafted in the file\.$') $r.Text
    $after = [System.IO.File]::ReadAllText($wCard)
    Assert-True '...and records the day under that Reply:, nowhere else' (([regex]::Matches($after, "Reply: Drafted in the file\.\r\nPosted: $todayStamp\r\n")).Count -eq 1) $after
    $r = Invoke-GhVerb "${cfgPrefix}ReplyPR 12 3300000001"
    Assert-True 'run again, the draft is posted: refused, nothing sent' ($r.Text -match 'EXIT=2' -and $r.Text -match "already posted on $todayStamp" -and @($r.Inputs).Count -eq 0) $r.Text
    $r = Invoke-GhVerb "${cfgPrefix}ReplyPR 12 2900000001"
    Assert-True 'no -Reply and nothing drafted: refused as before, -Reply is required' ($r.Text -match 'Error: -Reply is required' -and $r.Text -match 'EXIT=2' -and @($r.Inputs).Count -eq 0) $r.Text
    [System.IO.File]::WriteAllText($wCard, $once, $utf8NoBom)

    # A card written before the fold holds each answer as a thread of its own: it keeps them, once.
    $legacyCard = Join-Path $ghRoot 'legacy-fold.md'
    $legacyText = (@('## PR Review Comments (PR 12)', 'PR URL: https://github.com/acme/widgets/pull/12', 'Round: 1',
            'Non-actionable threads (bot comments on the conversation tab -- recorded for dedup, not for triage): (Thread 3300000002)', '',
            '### Comment 1 (Thread 2412345678)', '### Comment 2 (Thread 2412345678)', 'Follow-up: (Thread 2412345678 / Comment 2412345690) -- a later comment in this thread',
            '### Comment 3 (Thread 2412345700)', '### Comment 4 (Thread 2900000001)', '### Comment 5 (Thread 3300000001)',
            '### Comment 6 (Thread 3300000099)', '### Comment 7 (Thread 3300000100)', '') -join "`n")
    [System.IO.File]::WriteAllText($legacyCard, $legacyText, $utf8NoBom)
    $r = Invoke-GhVerb "${cfgPrefix}GetPRComments 12 -OutputFile '$($legacyCard -replace "'", "''")'"
    Assert-True 'a card that already holds the answers as threads of their own: nothing new, nothing shown twice' `
        ($r.Text -match 'No new comments' -and $r.Text -match 'EXIT=0' -and [System.IO.File]::ReadAllText($legacyCard) -eq $legacyText) $r.Text
    Set-GhFixture 'repos/acme/widgets/issues/12/comments' $issueLines

    # -- R6. An id the pull request does not have ------------------------------------
    $r = Invoke-GhVerb "${cfgPrefix}ReplyPR 12 4444444444 -Reply 'Hello?'"
    Assert-True 'an id with no comment or review on the PR: refused, exit 2, nothing posted' `
        ($r.Text -match 'Error: PR #12 on acme/widgets has no review comment, conversation comment or review 4444444444' -and $r.Text -match 'EXIT=2' -and @(Get-GhCalls $r | Where-Object { $_ -contains 'POST' }).Count -eq 0) $r.Text

    # -- A1. AddPRReview: the diff from GitHub, one review back -----------------------
    $diffText = @(
        'diff --git a/src/export.ts b/src/export.ts',
        'index 1111111..2222222 100644',
        '--- a/src/export.ts',
        '+++ b/src/export.ts',
        '@@ -38,4 +38,5 @@ export function run() {',
        ' const xs = load();',
        '-for (const x of xs) { for (const y of xs) {} }',
        '+for (const x of xs) {',
        '+  use(x);',
        ' }',
        ' return xs;'
    )
    [System.IO.File]::WriteAllText((Join-Path $ghFx 'repos_acme_widgets_pulls_12.diff'), (($diffText -join "`n") + "`n"), $utf8NoBom)
    Set-GhFixture 'POST/repos/acme/widgets/pulls/12/reviews' @('{"id":2900000050}')
    [System.IO.File]::WriteAllText((Join-Path $ghFx 'model-reply.json'), '[{"file":"b/src/export.ts","line":39,"comment":"use() can throw and nothing catches it."},{"file":"b/src/export.ts","line":400,"comment":"Off the diff."}]', $utf8NoBom)
    $fxq = $ghFx -replace "'", "''"
    $modelStub = @"
`$env:ANTHROPIC_API_KEY = 'sk-test-not-a-key'
function global:Invoke-RestMethod { param(`$Uri, `$Method, `$Headers, `$Body) `$isBytes = (`$Body -is [byte[]]); [System.IO.File]::WriteAllText('$fxq/model-request.json', `$(if (`$isBytes) { [System.Text.Encoding]::UTF8.GetString(`$Body) } else { [string]`$Body })); [System.IO.File]::WriteAllText('$fxq/model-body-type.txt', `$(if (`$isBytes) { 'bytes' } else { 'string' })); return [pscustomobject]@{ content = @([pscustomobject]@{ text = [System.IO.File]::ReadAllText('$fxq/model-reply.json') }) } }
"@
    $r = Invoke-GhVerb "$modelStub`n${cfgPrefix}AddPRReview 12"
    $paths = @(Get-GhCalls $r | ForEach-Object { @($_ | Where-Object { $_ -like 'repos/*' })[0] } | Where-Object { $_ })
    Assert-True 'AddPRReview on GitHub exits 0' ($r.Text -match 'EXIT=0') $r.Text
    Assert-True 'no checkout is read: the card names the repository and GitHub gives the diff' (@($r.Calls | Where-Object { $_[0] -eq 'git' }).Count -eq 0) (Format-Calls $r)
    Assert-True 'it reads the PR, its diff (as a media type, a header), the visibility, then posts ONE review' `
        (($paths -join ',') -eq 'repos/acme/widgets/pulls/12,repos/acme/widgets/pulls/12,repos/acme/widgets,repos/acme/widgets/pulls/12/reviews' -and (@(Get-GhCalls $r)[1] -contains 'Accept: application/vnd.github.diff')) (Format-Calls $r)
    $modelSent = [System.IO.File]::ReadAllText((Join-Path $ghFx 'model-request.json'))
    Assert-True 'the model is sent the diff GitHub gave' ($modelSent -match [regex]::Escape('+  use(x);')) $modelSent
    $modelBodyType = [System.IO.File]::ReadAllText((Join-Path $ghFx 'model-body-type.txt'))
    Assert-True 'and the model request goes as UTF-8 bytes, so a diff with an accent is valid JSON text on every host' ($modelBodyType -eq 'bytes') $modelBodyType
    $sent = @($r.Inputs)
    Assert-True 'the review is event COMMENT, sent as a file' ($sent.Count -eq 1 -and $sent[0].event -eq 'COMMENT' -and (@(Get-GhCalls $r)[3] -contains '--input')) ((@($r.Inputs) | ConvertTo-Json -Compress -Depth 5))
    Assert-True 'the finding on a diff line is inline: path, new-side line, RIGHT, the marker' `
        (@($sent[0].comments).Count -eq 1 -and $sent[0].comments[0].path -eq 'src/export.ts' -and $sent[0].comments[0].line -eq 39 -and $sent[0].comments[0].side -eq 'RIGHT' -and $sent[0].comments[0].body -eq '[AI Code Review] use() can throw and nothing catches it.') ((@($r.Inputs) | ConvertTo-Json -Compress -Depth 5))
    Assert-True 'the finding off the diff is in the review body, by file and line' ($sent[0].body -match 'src/export\.ts` L400 -- Off the diff\.') $sent[0].body
    Assert-True 'and no query string reaches gh' (Test-NoQueryInArgv $r) (Format-Calls $r)

    # -- A2. -DryRun posts nothing -----------------------------------------------------
    $r = Invoke-GhVerb "$modelStub`n${cfgPrefix}AddPRReview 12 -DryRun"
    Assert-True 'AddPRReview -DryRun: the review is printed with the public line, nothing is posted' ($r.Text -match 'EXIT=0' -and $r.Text -match '\[!\] This repository is public' -and $r.Text -match '\[DryRun\] Would post one review on acme/widgets PR #12 \(1 inline, 1 in the body\)' -and @(Get-GhCalls $r | Where-Object { $_ -contains 'POST' }).Count -eq 0) $r.Text

    # -- A3. GitHub refuses the inline positions: once more, all in the body ------------
    [System.IO.File]::WriteAllText((Join-Path $ghFx 'POST_repos_acme_widgets_pulls_12_reviews.reject-inline'), 'x', $utf8NoBom)
    $r = Invoke-GhVerb "$modelStub`n${cfgPrefix}AddPRReview 12"
    $sent = @($r.Inputs)
    Assert-True 'a refused inline review is retried once, every finding in the body, and posts' `
        ($r.Text -match 'EXIT=0' -and $sent.Count -eq 2 -and @($sent[0].comments).Count -eq 1 -and @($sent[1].comments).Count -eq 0 -and $sent[1].body -match 'L39 -- use\(\) can throw') $r.Text
    Remove-Item (Join-Path $ghFx 'POST_repos_acme_widgets_pulls_12_reviews.reject-inline') -Force

    # -- A4. The round trip: GetPRComments reads the review back as the bot's ---------
    Set-GhFixture 'repos/acme/widgets/pulls/12/comments' ($reviewLines + '{"id":2412346100,"path":"src/export.ts","line":39,"user":{"login":"you","type":"User"},"body":"[AI Code Review] use() can throw and nothing catches it.","created_at":"2026-10-03T09:00:00Z"}')
    $scratch2 = Join-Path $ghRoot 'roundtrip.md'
    $r = Invoke-GhVerb "${cfgPrefix}GetPRComments 12 -OutputFile '$scratch2'"
    $rt = [System.IO.File]::ReadAllText($scratch2)
    Assert-True 'GetPRComments reads AddPRReview''s inline comment back as the bot review, on its file and line' `
        ($rt -match "\(Thread 2412346100\)\r?\nLine: ``src/export\.ts`` L39\r?\nReviewer/Bot: PR Assistant \(AI Code Review\)") $rt
    Set-GhFixture 'repos/acme/widgets/pulls/12/comments' $reviewLines

    # -- Azure DevOps: GetPRComments typed, the REST call stubbed per shape -------
    # The same scratch package, with an Azure DevOps Space beside the GitHub
    # ones. az answers a token and Invoke-RestMethod is a function that writes
    # down each call and answers with the row's shape, so no organization is
    # contacted. A refused sign-in exits 2 with the sentence and the hint, never
    # "out of 0 total"; a real empty answer still reads as empty.
    $adoHubJson = $hubJson -replace '(?s)\]\s*\}\s*$', @'
,
    { "slug": "contoso", "name": "Contoso", "status": "active", "promptsFolder": "contoso", "org": "https://dev.azure.com/contoso",
      "projects": [ { "name": "Web", "repo": "web" } ] },
    { "slug": "fabrikam", "name": "Fabrikam", "status": "active", "promptsFolder": "fabrikam", "org": "https://dev.azure.com/fabrikam",
      "projects": [ { "name": "Planning", "repo": "planning", "hasRepo": false }, { "name": "Web", "repo": "web" } ] },
    { "slug": "boardsonly", "name": "Boards Only", "status": "active", "promptsFolder": "boardsonly", "org": "https://dev.azure.com/fabrikam",
      "projects": [ { "name": "Planning", "hasRepo": false } ] },
    { "slug": "stringfalse", "name": "String False", "status": "active", "promptsFolder": "stringfalse", "org": "https://dev.azure.com/fabrikam",
      "projects": [ { "name": "Planning", "repo": "planning", "hasRepo": "false" }, { "name": "Web", "repo": "web" } ] },
    { "slug": "noprojects", "name": "No Projects", "status": "active", "promptsFolder": "noprojects", "org": "https://dev.azure.com/fabrikam" },
    { "slug": "tworepos", "name": "Two Repos", "status": "active", "promptsFolder": "tworepos", "org": "https://dev.azure.com/fabrikam",
      "projects": [ { "name": "Api", "repo": "api" }, { "name": "Web", "repo": "web" } ] }
  ]
}
'@
    [System.IO.File]::WriteAllText((Join-Path $ghHub 'hub.json'), $adoHubJson, $utf8NoBom)
    foreach ($s in @('contoso', 'fabrikam', 'boardsonly', 'stringfalse', 'noprojects', 'tworepos')) { New-Item -ItemType Directory -Path (Join-Path $ghHub "$s/current") -Force | Out-Null }
    Set-GhSpace 'contoso'
    $adoOut = (Join-Path $ghRoot 'ado-comments.md') -replace "'", "''"
    $restStub = @'
$global:P20Env = [pscustomobject]@{ Tier = 1; Tracker = 'ado' }
function global:az { $global:LASTEXITCODE = 0; 'stub-token' }
function global:Invoke-RestMethod {
    param($Uri, $Headers, $Method, $Body)
    Add-Content -Path '__CALLS__' -Value ('["rest","' + $Method + '","' + $Headers['X-TFS-FedAuthRedirect'] + '"]')
    $mode = '__MODE__'
    if ($mode -eq 'threads') {
        return [pscustomobject]@{ count = 1; value = @([pscustomobject]@{ id = 7; status = 'active'; threadContext = $null; properties = $null
            comments = @([pscustomobject]@{ id = 1; content = 'Please rename this.'; author = [pscustomobject]@{ displayName = 'Reviewer A' }; publishedDate = '2026-10-01T10:00:00Z' }) }) }
    }
    if ($mode -eq 'empty') { return [pscustomobject]@{ count = 0; value = @() } }
    if ($mode -eq 'html') { return '<!DOCTYPE html><html><head><title>Sign in to your account</title></head><body></body></html>' }
    if ($mode -eq 'network') { throw (New-Object System.Net.WebException 'No such host is known.') }
    $ex = New-Object System.Exception ('Response status code does not indicate success: __STATUS__')
    $ex | Add-Member -NotePropertyName Response -NotePropertyValue ([pscustomobject]@{ StatusCode = __STATUS__ })
    $rec = New-Object System.Management.Automation.ErrorRecord($ex, 'WebCmdletWebResponseException', 'InvalidOperation', $null)
    if ('__BODY__') { $rec.ErrorDetails = New-Object System.Management.Automation.ErrorDetails('__BODY__') }
    throw $rec
}
'@
    $verbRows = @(
        @{ Why = '200 JSON with a thread';          Mode = 'threads'; Status = 200; Body = '';  Exit = 0; Says = 'Found 1 actionable thread\(s\) out of 1 total' }
        @{ Why = '200 JSON with zero threads';      Mode = 'empty';   Status = 200; Body = '';  Exit = 0; Says = 'Found 0 actionable thread\(s\) out of 0 total' }
        @{ Why = '401';                             Mode = 'status';  Status = 401; Body = '';  Exit = 2; Says = 'Error: Azure DevOps refused the sign-in \(HTTP 401\) for the threads of PR #42\.' }
        @{ Why = '302 with the sign-in page';       Mode = 'status';  Status = 302; Body = '<html><head><title>Sign in</title></head></html>'; Exit = 2; Says = 'Error: Azure DevOps refused the sign-in \(HTTP 302, the sign-in page\) for the threads of PR #42\.' }
        @{ Why = 'the sign-in page as the answer';  Mode = 'html';    Status = 200; Body = '';  Exit = 2; Says = 'Error: Azure DevOps refused the sign-in \(the sign-in page\) for the threads of PR #42\.' }
        @{ Why = '401 quoting TF400813';            Mode = 'status';  Status = 401; Body = '{"message":"TF400813: The user is not authorized to access this resource."}'; Exit = 2; Says = 'Error: Azure DevOps refused the sign-in \(TF400813\) for the threads of PR #42\. It said: TF400813: The user is not authorized' }
        @{ Why = '400 quoting AADSTS50020';         Mode = 'status';  Status = 400; Body = '{"error":"AADSTS50020: User account does not exist in tenant."}'; Exit = 2; Says = 'Error: Azure DevOps refused the sign-in \(AADSTS50020\) for the threads of PR #42\.' }
        @{ Why = 'a network failure';               Mode = 'network'; Status = 0;   Body = '';  Exit = 2; Says = 'Error: Failed to fetch threads for PR #42\.' }
    )
    foreach ($row in $verbRows) {
        if (Test-Path -LiteralPath ($adoOut -replace "''", "'")) { Remove-Item -LiteralPath ($adoOut -replace "''", "'") -Force }
        $stub = $restStub.Replace('__CALLS__', ($ghCalls -replace "'", "''")).Replace('__MODE__', $row.Mode).Replace('__STATUS__', [string]$row.Status).Replace('__BODY__', ($row.Body -replace "'", "''"))
        $r = Invoke-GhVerb "$stub`n${cfgPrefix}GetPRComments 42 -Project Web -Repository web -OutputFile '$adoOut'"
        $rest = @($r.Calls | Where-Object { $_[0] -eq 'rest' })
        Assert-True "GetPRComments, Azure DevOps, $($row.Why): exit $($row.Exit) and it says so" ($r.Text -match "EXIT=$($row.Exit)" -and $r.Text -match $row.Says) $r.Text
        Assert-True "GetPRComments, Azure DevOps, $($row.Why): every REST call asks for a 401 in words (X-TFS-FedAuthRedirect: Suppress)" ($rest.Count -gt 0 -and @($rest | Where-Object { $_[2] -ne 'Suppress' }).Count -eq 0) (Format-Calls $r)
        if ($row.Exit -eq 2) {
            Assert-True "GetPRComments, Azure DevOps, $($row.Why): one stated block, no generic exit-code block" ((@([regex]::Matches($r.Text, '(?m)^Error: ')).Count) -eq 1 -and $r.Text -notmatch 'exit code') $r.Text
            Assert-True "GetPRComments, Azure DevOps, $($row.Why): never read as an empty answer" ($r.Text -notmatch 'actionable thread\(s\) out of') $r.Text
        }
        if ($row.Says -like 'Error: Azure DevOps refused*') {
            Assert-True "GetPRComments, Azure DevOps, $($row.Why): the hint names az login, spaces.contoso.tenant, az devops login and the section" ($r.Text -match 'Hint:\s+Sign in again with ''az login' -and $r.Text -match 'spaces\.contoso\.tenant' -and $r.Text -match 'az devops login --organization https://dev\.azure\.com/contoso' -and $r.Text -match 'Signing in with a personal Microsoft account') $r.Text
        }
    }

    # -- Azure DevOps: a boards-only project is never asked for a pull request --
    # A project with hasRepo: false has work items and no repository. The
    # default project is the first that HAS one -- My Work's rule,
    # Get-P20RepoProjects -- so a Space whose first project is boards-only reads
    # the pull request where it lives. The stub writes each REST call's URI down
    # and answers by its shape; a URI naming Planning is the bug.
    $uriStub = @'
$global:P20Env = [pscustomobject]@{ Tier = 1; Tracker = 'ado' }
function global:az { $global:LASTEXITCODE = 0; 'stub-token' }
function global:Invoke-RestMethod {
    param($Uri, $Headers, $Method, $Body)
    Add-Content -Path '__CALLS__' -Value (ConvertTo-Json -Compress -InputObject @('rest', "$Method", "$Uri"))
    if ($Uri -match '/pullrequests/42\?') {
        return [pscustomobject]@{ pullRequestId = 42; title = 'Widget fix'; sourceRefName = 'refs/heads/you/42-widget-fix'
            repository = __LOOKUP_REPO__ }
    }
    if ($Uri -match 'pullRequests\?searchCriteria') {
        if ($Uri -match '/Web/_apis/git/repositories/web/') { return [pscustomobject]@{ count = 1; value = @([pscustomobject]@{ pullRequestId = 42; title = 'Widget fix' }) } }
        return [pscustomobject]@{ count = 0; value = @() }
    }
    if ($Uri -match '/threads\?') {
        return [pscustomobject]@{ count = 1; value = @([pscustomobject]@{ id = 7; status = 'active'; threadContext = $null; properties = $null
            comments = @([pscustomobject]@{ id = 1; content = 'Please rename this.'; author = [pscustomobject]@{ displayName = 'Reviewer A' }; publishedDate = '2026-10-01T10:00:00Z' }) }) }
    }
    if ($Uri -match '/workitems\?') { return [pscustomobject]@{ count = 0; value = @() } }
    throw "unexpected REST call: $Uri"
}
'@
    $webRepo = "[pscustomobject]@{ name = 'web'; project = [pscustomobject]@{ name = 'Web' } }"
    $boardsRows = @(
        @{ Why = 'a PR number, boards-only project first';       Space = 'fabrikam';   Args = '42';                          Lookup = $webRepo; Exit = 0; Says = 'Found 1 actionable thread\(s\) out of 1 total' }
        @{ Why = 'a branch, boards-only project first';          Space = 'fabrikam';   Args = '-BranchName you/42-widget-fix'; Lookup = $webRepo; Exit = 0; Says = 'Found 1 actionable thread\(s\) out of 1 total' }
        @{ Why = 'a PR number, only a boards-only project';      Space = 'boardsonly'; Args = '42';                          Lookup = $webRepo; Exit = 0; Says = 'Found 1 actionable thread\(s\) out of 1 total' }
        @{ Why = 'the project and repository named, as the web sends them'; Space = 'fabrikam'; Args = '42 -Project Web -Repository web'; Lookup = $webRepo; Exit = 0; Says = 'Found 1 actionable thread\(s\) out of 1 total' }
        @{ Why = 'a branch, only a boards-only project';         Space = 'boardsonly'; Args = '-BranchName you/42-widget-fix'; Lookup = $webRepo; Exit = 2; Says = 'Error: Could not tell which project and repository to read the pull request from: Boards Only has no project with a repository, so there is nowhere to look for a branch''s pull request\.' }
        @{ Why = '-Project naming the boards-only project';      Space = 'fabrikam';   Args = '42 -Project Planning';        Lookup = $webRepo; Exit = 2; Says = 'Error: Could not tell which project and repository to read the pull request from: Fabrikam names no repository for the project ''Planning''\.' }
        @{ Why = 'a lookup that names no repository';            Space = 'boardsonly'; Args = '42';                          Lookup = '$null';  Exit = 2; Says = 'Error: Could not tell which project and repository to read the pull request from: Azure DevOps did not name the repository of PR #42\.' }
        @{ Why = '-Project naming a project the Space does not list'; Space = 'fabrikam'; Args = '42 -Project Mobile';      Lookup = $webRepo; Exit = 2; Says = 'Error: Could not tell which project and repository to read the pull request from: Fabrikam names no repository for the project ''Mobile''\.' }
        @{ Why = 'hasRepo written as the string "false"';        Space = 'stringfalse'; Args = '-BranchName you/42-widget-fix'; Lookup = $webRepo; Exit = 0; Says = 'Found 1 actionable thread\(s\) out of 1 total' }
        # Today's behaviour, pinned: -Repository without -Project is overridden by the lookup's answer.
        @{ Why = '-Repository without -Project';                 Space = 'fabrikam';   Args = '42 -Repository other';        Lookup = $webRepo; Exit = 0; Says = 'Found 1 actionable thread\(s\) out of 1 total' }
        @{ Why = 'a Space with no projects, a PR number';        Space = 'noprojects'; Args = '42';                          Lookup = $webRepo; Exit = 2; Says = 'Error: No projects configured for the active Space\.'; Hint = 'Hint:\s+Pass -Project and -Repository, or add projects to the Space in hub\.json\.' }
    )
    foreach ($row in $boardsRows) {
        Set-GhSpace $row.Space
        if (Test-Path -LiteralPath ($adoOut -replace "''", "'")) { Remove-Item -LiteralPath ($adoOut -replace "''", "'") -Force }
        $stub = $uriStub.Replace('__CALLS__', ($ghCalls -replace "'", "''")).Replace('__LOOKUP_REPO__', $row.Lookup)
        $r = Invoke-GhVerb "$stub`n${cfgPrefix}GetPRComments $($row.Args) -OutputFile '$adoOut'"
        $rest = @($r.Calls | Where-Object { $_[0] -eq 'rest' })
        Assert-True "GetPRComments, boards-only, $($row.Why): exit $($row.Exit) and it says so" ($r.Text -match "EXIT=$($row.Exit)" -and $r.Text -match $row.Says) $r.Text
        Assert-True "GetPRComments, boards-only, $($row.Why): no REST call names the boards-only project" (@($rest | Where-Object { $_[2] -match '/Planning/|/planning/' }).Count -eq 0) (Format-Calls $r)
        Assert-True "GetPRComments, boards-only, $($row.Why): no REST call names a repository the PR is not in" (@($rest | Where-Object { $_[2] -match '/repositories/other/|/Mobile/' }).Count -eq 0) (Format-Calls $r)
        if ($row.Exit -eq 0) {
            Assert-True "GetPRComments, boards-only, $($row.Why): the threads are read from Web/web" (@($rest | Where-Object { $_[2] -match '/Web/_apis/git/repositories/web/pullRequests/42/threads\?' }).Count -eq 1) (Format-Calls $r)
            $written = if (Test-Path -LiteralPath ($adoOut -replace "''", "'")) { [System.IO.File]::ReadAllText(($adoOut -replace "''", "'")) } else { '' }
            Assert-True "GetPRComments, boards-only, $($row.Why): the pull request's title is on the record" ($written -match '(?m)^PR: Widget fix') $written
        }
        else {
            $hint = if ($row.Hint) { $row.Hint } else { 'Hint:\s+Name them: \S*GetPRComments <PullRequestId> -Project <project> -Repository <repository>\.' }
            Assert-True "GetPRComments, boards-only, $($row.Why): the hint names -Project and -Repository" ($r.Text -match $hint) $r.Text
            Assert-True "GetPRComments, boards-only, $($row.Why): refused before any REST call" ($rest.Count -eq 0 -or $row.Lookup -eq '$null') (Format-Calls $r)
            Assert-True "GetPRComments, boards-only, $($row.Why): one stated block, never read as empty" ((@([regex]::Matches($r.Text, '(?m)^Error: ')).Count) -eq 1 -and $r.Text -notmatch 'exit code' -and $r.Text -notmatch 'actionable thread\(s\) out of') $r.Text
        }
    }
    # -- Azure DevOps: a pull request that is not there is a stated refusal -------
    # Both 404s -- the org-wide lookup and the threads read -- refuse through the
    # one refusal writer: one Error, one Hint naming -Project and -Repository,
    # exit 2, and the usage log's ERR line carrying the sentence. The stub
    # answers 404 for the URI the row names and as the URI stub does otherwise.
    $notFoundStub = $uriStub.Replace('    if ($Uri -match ''/pullrequests/42\?'') {', @'
    if ($Uri -match '__NOTFOUND__') {
        $ex = New-Object System.Exception ('Response status code does not indicate success: 404 (Not Found).')
        $ex | Add-Member -NotePropertyName Response -NotePropertyValue ([pscustomobject]@{ StatusCode = 404 })
        $rec = New-Object System.Management.Automation.ErrorRecord($ex, 'WebCmdletWebResponseException', 'InvalidOperation', $null)
        $rec.ErrorDetails = New-Object System.Management.Automation.ErrorDetails('{"message":"TF401180: The requested pull request was not found."}')
        throw $rec
    }
    if ($Uri -match '/pullrequests/42\?') {
'@)
    $notFoundRows = @(
        @{ Why = 'the org-wide lookup answers 404'; Space = 'contoso'; Args = '42';                            NotFound = '/_apis/git/pullrequests/42\?'; Says = 'Error: PR #42 not found in https://dev\.azure\.com/contoso\.' }
        @{ Why = 'the threads read answers 404';    Space = 'contoso'; Args = '42 -Project Web -Repository web'; NotFound = '/threads\?';                   Says = 'Error: PR #42 not found in Web/web\.' }
    )
    $logDir = Join-Path $ghRoot 'log'
    foreach ($row in $notFoundRows) {
        Set-GhSpace $row.Space
        New-Item -ItemType Directory -Path $logDir -Force | Out-Null
        Get-ChildItem -Path $logDir -Filter 'usage.*.log' | Remove-Item -Force
        if (Test-Path -LiteralPath ($adoOut -replace "''", "'")) { Remove-Item -LiteralPath ($adoOut -replace "''", "'") -Force }
        $stub = $notFoundStub.Replace('__CALLS__', ($ghCalls -replace "'", "''")).Replace('__LOOKUP_REPO__', $webRepo).Replace('__NOTFOUND__', ($row.NotFound -replace "'", "''"))
        $r = Invoke-GhVerb "$stub`n${cfgPrefix}GetPRComments $($row.Args) -OutputFile '$adoOut'"
        Assert-True "GetPRComments, Azure DevOps, $($row.Why): exit 2 and it says so" ($r.Text -match 'EXIT=2' -and $r.Text -match $row.Says) $r.Text
        Assert-True "GetPRComments, Azure DevOps, $($row.Why): one Error and one Hint, no generic exit-code block" ((@([regex]::Matches($r.Text, '(?m)^Error: ')).Count) -eq 1 -and (@([regex]::Matches($r.Text, '(?m)^\s*Hint:')).Count) -eq 1 -and $r.Text -notmatch 'exit code') $r.Text
        Assert-True "GetPRComments, Azure DevOps, $($row.Why): the hint names -Project and -Repository" ($r.Text -match 'Hint:[^\r\n]*-Project <project> -Repository <repository>') $r.Text
        Assert-True "GetPRComments, Azure DevOps, $($row.Why): nothing is written" (-not (Test-Path -LiteralPath ($adoOut -replace "''", "'"))) ''
        $logText = ''
        foreach ($f in @(Get-ChildItem -Path $logDir -Filter 'usage.*.log' -ErrorAction SilentlyContinue)) { $logText += [System.IO.File]::ReadAllText($f.FullName) }
        $errLines = @($logText -split "`r?`n" | Where-Object { ($_ -split "`t")[1] -eq 'ERR' })
        Assert-True "GetPRComments, Azure DevOps, $($row.Why): the log's ERR line is the stated reason" ($errLines.Count -eq 1 -and $errLines[0] -match 'PR #42 not found') $logText
    }

    # -- Azure DevOps: a branch search the service refuses is a stated refusal --
    # A 403 on every project's search is "no access", not "no PR": one Error,
    # one Hint carrying the next step (az login, the org, az devops login),
    # nothing printed after it, exit 2, and the usage log's ERR line carrying
    # the sentence.
    $forbiddenStub = $uriStub.Replace('    if ($Uri -match ''pullRequests\?searchCriteria'') {', @'
    if ($Uri -match 'pullRequests\?searchCriteria') {
        $ex = New-Object System.Exception ('Response status code does not indicate success: 403 (Forbidden).')
        $ex | Add-Member -NotePropertyName Response -NotePropertyValue ([pscustomobject]@{ StatusCode = 403 })
        $rec = New-Object System.Management.Automation.ErrorRecord($ex, 'WebCmdletWebResponseException', 'InvalidOperation', $null)
        $rec.ErrorDetails = New-Object System.Management.Automation.ErrorDetails('{"message":"denied"}')
        throw $rec
    }
    if ($false) {
'@)
    Set-GhSpace 'contoso'
    New-Item -ItemType Directory -Path $logDir -Force | Out-Null
    Get-ChildItem -Path $logDir -Filter 'usage.*.log' | Remove-Item -Force
    if (Test-Path -LiteralPath ($adoOut -replace "''", "'")) { Remove-Item -LiteralPath ($adoOut -replace "''", "'") -Force }
    $stub = $forbiddenStub.Replace('__CALLS__', ($ghCalls -replace "'", "''")).Replace('__LOOKUP_REPO__', $webRepo)
    $r = Invoke-GhVerb "$stub`n${cfgPrefix}GetPRComments -BranchName you/42-widget-fix -OutputFile '$adoOut'"
    $why = 'the branch search answers 403'
    Assert-True "GetPRComments, Azure DevOps, ${why}: exit 2 and it says so" ($r.Text -match 'EXIT=2' -and $r.Text -match 'Error: Could not query PRs - access denied for branch ''you/42-widget-fix''\.') $r.Text
    Assert-True "GetPRComments, Azure DevOps, ${why}: one Error and one Hint, no generic exit-code block" ((@([regex]::Matches($r.Text, '(?m)^Error: ')).Count) -eq 1 -and (@([regex]::Matches($r.Text, '(?m)^\s*Hint:')).Count) -eq 1 -and $r.Text -notmatch 'exit code') $r.Text
    $deniedBlock = @(
        "Error: Could not query PRs - access denied for branch 'you/42-widget-fix'."
        '       Access denied (HTTP 403) by Azure DevOps -- the az sign-in may have expired, or your identity is not provisioned in this org yet.'
        "Hint:  Run 'az login'. If that is not enough, open the org in a browser and sign in once, then retry:"
        '         https://dev.azure.com/contoso'
        '       Or run: az devops login --organization https://dev.azure.com/contoso'
    ) -join "`n"
    $textLf = ($r.Text -split "`r?`n") -join "`n"
    Assert-True "GetPRComments, Azure DevOps, ${why}: the block is exactly the sentence, its cause under it, and the next step as the hint, a line each" ($textLf.Contains("`n$deniedBlock`nEXIT=2")) $r.Text
    # The lines from the Error: label to the verb's exit: the two labels, and
    # each other line indented under one of them -- nothing at column 0.
    $block = @($textLf -replace '(?s)^.*?\n(?=Error: )', '' -replace '(?s)\nEXIT=.*$', '' -split "`n" | Where-Object { $_ -ne '' })
    $loose = @($block | Where-Object { $_ -notmatch '^(Error: |Hint:  | {7})' })
    $continuation = @($block | Where-Object { $_ -match '^ {7}' })
    Assert-True "GetPRComments, Azure DevOps, ${why}: nothing at column 0 is printed in or after the refusal block" ($block.Count -eq 5 -and $loose.Count -eq 0 -and $continuation.Count -eq 3) $r.Text
    Assert-True "GetPRComments, Azure DevOps, ${why}: never read as no PR" ($r.Text -notmatch 'No PR found for branch') $r.Text
    Assert-True "GetPRComments, Azure DevOps, ${why}: nothing is written" (-not (Test-Path -LiteralPath ($adoOut -replace "''", "'"))) ''
    $logText = ''
    foreach ($f in @(Get-ChildItem -Path $logDir -Filter 'usage.*.log' -ErrorAction SilentlyContinue)) { $logText += [System.IO.File]::ReadAllText($f.FullName) }
    $errLines = @($logText -split "`r?`n" | Where-Object { ($_ -split "`t")[1] -eq 'ERR' })
    Assert-True "GetPRComments, Azure DevOps, ${why}: the log's ERR line is the stated reason, the sentence without its cause" ($errLines.Count -eq 1 -and $errLines[0] -match "access denied for branch 'you/42-widget-fix'\.\s*$" -and $logText -notmatch 'HTTP 403') $logText

    # -- Azure DevOps: a branch search keeps to the named repository ------------
    # -Repository with no -Project narrows the search to the projects whose
    # repository has that name; a name no project has is refused before any
    # REST call. A URI naming another repository is the bug.
    $repoRows = @(
        @{ Why = 'a branch and -Repository, no -Project';            Args = '-BranchName you/42-widget-fix -Repository web';    Exit = 0; Says = 'Found 1 actionable thread\(s\) out of 1 total' }
        @{ Why = 'a branch and a -Repository no project has';        Args = '-BranchName you/42-widget-fix -Repository mobile'; Exit = 2; Says = 'Error: Could not tell which project and repository to read the pull request from: Two Repos has no project whose repository is ''mobile''\.' }
    )
    foreach ($row in $repoRows) {
        Set-GhSpace 'tworepos'
        if (Test-Path -LiteralPath ($adoOut -replace "''", "'")) { Remove-Item -LiteralPath ($adoOut -replace "''", "'") -Force }
        $stub = $uriStub.Replace('__CALLS__', ($ghCalls -replace "'", "''")).Replace('__LOOKUP_REPO__', $webRepo)
        $r = Invoke-GhVerb "$stub`n${cfgPrefix}GetPRComments $($row.Args) -OutputFile '$adoOut'"
        $rest = @($r.Calls | Where-Object { $_[0] -eq 'rest' })
        Assert-True "GetPRComments, -Repository, $($row.Why): exit $($row.Exit) and it says so" ($r.Text -match "EXIT=$($row.Exit)" -and $r.Text -match $row.Says) $r.Text
        Assert-True "GetPRComments, -Repository, $($row.Why): no REST call names another repository" (@($rest | Where-Object { $_[2] -match '/repositories/(?!web/)' -or $_[2] -match '/Api/' }).Count -eq 0) (Format-Calls $r)
        if ($row.Exit -eq 0) {
            Assert-True "GetPRComments, -Repository, $($row.Why): the threads are read from Web/web" (@($rest | Where-Object { $_[2] -match '/Web/_apis/git/repositories/web/pullRequests/42/threads\?' }).Count -eq 1) (Format-Calls $r)
        }
        else {
            Assert-True "GetPRComments, -Repository, $($row.Why): refused before any REST call" ($rest.Count -eq 0) (Format-Calls $r)
            Assert-True "GetPRComments, -Repository, $($row.Why): one Error, the hint names -Project and -Repository" ((@([regex]::Matches($r.Text, '(?m)^Error: ')).Count) -eq 1 -and $r.Text -match 'Hint:\s+Name them: \S*GetPRComments <PullRequestId> -Project <project> -Repository <repository>\.' -and $r.Text -notmatch 'exit code') $r.Text
        }
    }

    # The rule itself, as a table: hasRepo false is the only thing that leaves a project out.
    . (Join-Path $pkgRoot 'Scripts/Resolve-Tracker.ps1')
    $ruleIn = @(
        [pscustomobject]@{ name = 'A'; hasRepo = $false }
        [pscustomobject]@{ name = 'B' }
        [pscustomobject]@{ name = 'C'; hasRepo = $true }
        [pscustomobject]@{ name = 'D'; hasRepo = $false; repo = 'd' }
    )
    Assert-True 'Get-P20RepoProjects keeps every project but a hasRepo: false one, in order' ((@(Get-P20RepoProjects -Projects $ruleIn | ForEach-Object { $_.name }) -join ',') -eq 'B,C')
    Assert-True 'Get-P20RepoProjects of no projects is empty' (@(Get-P20RepoProjects -Projects $null).Count -eq 0)
}
catch {
    Assert-True "the GitHub cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally {
    Remove-Item $ghRoot -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host ""

# ── Summary ──────────────────────────────────────────────────────────────────

Write-Host "═══════════════════════════════════════════════════════" -ForegroundColor Cyan
$total = $script:passed + $script:failed
Write-Host "  Results: $($script:passed)/$total passed" -ForegroundColor $(if ($script:failed -eq 0) { 'Green' } else { 'Red' })
if ($script:skipped -gt 0) {
    Write-Host "  Skipped: $($script:skipped) (a skip is not a pass)" -ForegroundColor Yellow
}
if ($script:errors.Count -gt 0) {
    Write-Host ""
    Write-Host "  Failures:" -ForegroundColor Red
    foreach ($e in $script:errors) { Write-Host $e -ForegroundColor Red }
}
Write-Host "═══════════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host ""

if ($script:failed -gt 0) { exit 1 }
exit 0
