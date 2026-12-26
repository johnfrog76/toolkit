<#
.SYNOPSIS
    WorkReview -- a work review put away, typed in a fresh shell against a
    scratch package and a scratch git hub.

.DESCRIPTION
    1. Off            with features.growth unset there is no verb at all.
    2. Help           -Help prints both moves, from the module's own Help entry.
    3. -WhatIf        names the folder and writes nothing, for either move.
    4. -Archive       the folder moves under reviews/archive/, review.md carries
                      **Closed:**, summary.md moves untouched, and storeSync: git
                      commits it -- that review's paths only.
    5. -Delete        the folder is gone and the removal is committed; an
                      archived review is named archive/<slug-set>/<range>.
    6. Refusals       stated, exit 2, one block, nothing written.

    Run:  pwsh -File Tests/Test-WorkReview.ps1
#>
param([switch]$Help)

if ($Help) { Get-Help $MyInvocation.MyCommand.Path -Detailed; return }

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Get-TestHost.ps1')
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$pkgRoot = Split-Path -Parent $scriptDir

$script:passed = 0
$script:failed = 0
$script:errors = @()

function Assert-True {
    param([string]$Name, [bool]$Condition, [string]$Detail = '')
    if ($Condition) {
        $script:passed++
        Write-Host "  PASS  $Name" -ForegroundColor Green
    }
    else {
        $script:failed++
        $msg = "  FAIL  $Name"
        if ($Detail) { $msg += " -- $Detail" }
        Write-Host $msg -ForegroundColor Red
        $script:errors += $msg
    }
}

Write-Host ""
Write-Host "  WorkReview -- archive or delete a work review" -ForegroundColor Cyan
Write-Host "  -----------------------------------------------------" -ForegroundColor DarkGray
Write-Host ""

# -- The scratch package and hub -------------------------------------------------
$scratch = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-workreview-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
$pkg = Join-Path $scratch 'pkg'
$hub = Join-Path $scratch 'hub'
$logDir = Join-Path $scratch 'log'
New-Item -ItemType Directory -Path $pkg, $logDir, (Join-Path $hub 'first/current'), (Join-Path $hub 'second/current') -Force | Out-Null
foreach ($item in @('utilities.psm1', 'config.default.json', 'consts.json')) { Copy-Item (Join-Path $pkgRoot $item) $pkg -Force }
foreach ($folder in @('Scripts', 'Config', 'Prompt20Toolkit', 'templates')) { Copy-Item (Join-Path $pkgRoot $folder) $pkg -Recurse -Force }
New-Item -ItemType Directory -Path (Join-Path $pkg 'agent/ado') -Force | Out-Null
Copy-Item (Join-Path $pkgRoot 'agent/ado/bridge.ps1') (Join-Path $pkg 'agent/ado') -Force
$utf8 = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText((Join-Path $hub 'hub.json'),
    '{ "orgs": [ { "slug": "first", "name": "First", "status": "local", "promptsFolder": "first" }, { "slug": "second", "name": "Second", "status": "local", "promptsFolder": "second" } ] }', $utf8)
$hubJson = $hub -replace '\\', '/'
$localConfig = Join-Path $pkg 'config.local.json'

function New-ScratchReview {
    # The shape NewWorkReview writes, plus the summary.md the prose pass adds.
    param([string]$SlugSet, [string]$Range, [switch]$Summary)
    $dir = Join-Path $hub "reviews/$SlugSet/$($Range.Substring(0, 4))/$Range"
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $orgs = ($SlugSet -split '\+') -join ', '
    [System.IO.File]::WriteAllText((Join-Path $dir 'review.md'),
        "---`norgs: [$orgs]`nperiod: $Range`ngenerated: 2026-05-01`ngenerator: scaffold`n---`n`n# Review -- $Range`n`n**Period:** $Range`n", $utf8)
    if ($Summary) { [System.IO.File]::WriteAllText((Join-Path $dir 'summary.md'), "# Summary`n`nEverything.`n", $utf8) }
    return $dir
}

function Invoke-Git {
    param([string[]]$GitArgs)
    Push-Location $hub
    try { return ((Invoke-P20TestGit @GitArgs).Lines -join "`n") } finally { Pop-Location }
}

function Invoke-Verbs {
    # A fresh shell per call, the package's own module and nothing else, the way
    # a person types a verb (AGENTS.md, "One toolkit per shell").
    param([string]$Snippet, [bool]$On = $true, [string]$HubRoot = $hubJson)
    $features = if ($On) { '{ "growth": true }' } else { '{}' }
    [System.IO.File]::WriteAllText($localConfig,
        "{ `"promptsRoot`": `"$HubRoot`", `"activeOrg`": `"first`", `"quietStart`": true, `"storeSync`": `"git`", `"features`": $features }", $utf8)
    $body = "`$env:PSModulePath = '$($pkg -replace "'", "''")'; `$env:PROMPTS_ROOT = ''; `$env:P20_USAGE_LOG_DIR = '$($logDir -replace "'", "''")'; " +
        "Import-Module '$($pkg -replace "'", "''")/Prompt20Toolkit/Prompt20Toolkit.psd1' -Force 3>`$null 6>`$null; $Snippet"
    # Continue for the one native call: under Windows PowerShell 5.1 a child's stderr line,
    # redirected with 'Stop' in force, throws before its output can be read.
    $ErrorActionPreference = 'Continue'
    return ((& pwsh -NoProfile -NonInteractive -Command $body 2>&1 | ForEach-Object { "$_" }) -join "`n")
}

function Get-TreeSnapshot {
    # Every file under reviews/ with its bytes: "wrote nothing" is this, unchanged.
    $root = Join-Path $hub 'reviews'
    if (-not (Test-Path $root)) { return '' }
    return ((Get-ChildItem $root -Recurse -File | Sort-Object FullName | ForEach-Object {
                $_.FullName.Substring($root.Length) + '=' + [System.IO.File]::ReadAllText($_.FullName)
            }) -join '|')
}

try {
    $null = Invoke-Git @('init', '-q')
    $null = Invoke-Git @('config', 'user.email', 'test@example.invalid')
    $null = Invoke-Git @('config', 'user.name', 'Test')
    $null = Invoke-Git @('config', 'commit.gpgsign', 'false')
    $aprilDir = New-ScratchReview -SlugSet 'first' -Range '2026-04-01_2026-04-30' -Summary
    $comboDir = New-ScratchReview -SlugSet 'first+second' -Range '2026-01-01_2026-03-31'
    $null = Invoke-Git @('add', '-A')
    $null = Invoke-Git @('commit', '-q', '-m', 'seed')

    # -- 1. Off means absent ---------------------------------------------------------
    Write-Host "-- Off: no verb ----------------------------------------" -ForegroundColor Cyan
    $off = Invoke-Verbs "'CMD=' + [bool](Get-Command tkWorkReview -ErrorAction SilentlyContinue); 'MAP=' + (Get-P20CommandMap)" -On $false
    Assert-True 'with growth off WorkReview does not exist' ($off -match 'CMD=False') $off
    Assert-True 'and the bridge has nothing to call' ($off -notmatch '"WorkReview"') $off
    $on = Invoke-Verbs "'MAP=' + (Get-P20CommandMap)"
    Assert-True 'with growth on the bridge table carries it' ($on -match '"WorkReview"\s*:\s*"Set-P20WorkReview"') $on

    # -- 2. Help ---------------------------------------------------------------------
    Write-Host ""
    Write-Host "-- -Help: the two moves --------------------------------" -ForegroundColor Cyan
    $out = Invoke-Verbs "tkWorkReview -Help; 'H=' + `$LASTEXITCODE"
    Assert-True '-Help prints both moves' ($out -match '-Archive' -and $out -match '-Delete' -and $out -match '-WhatIf') $out
    Assert-True '-Help names the review the way the row does' ($out -match '<slug-set>/<start>_<end>') $out

    # -- 3. -WhatIf ------------------------------------------------------------------
    Write-Host ""
    Write-Host "-- -WhatIf: names the folder, writes nothing -----------" -ForegroundColor Cyan
    $before = Get-TreeSnapshot
    $head = Invoke-Git @('rev-parse', 'HEAD')
    $out = Invoke-Verbs "tkWorkReview first/2026-04-01_2026-04-30 -Archive -WhatIf; 'W=' + `$LASTEXITCODE; tkWorkReview first+second/2026-01-01_2026-03-31 -Delete -WhatIf; 'D=' + `$LASTEXITCODE"
    Assert-True '-Archive -WhatIf names the folder and its destination' ($out -match 'reviews/first/2026/2026-04-01_2026-04-30/' -and $out -match 'reviews/archive/first/2026/2026-04-01_2026-04-30/' -and $out -match 'W=0') $out
    Assert-True '-Delete -WhatIf names the folder and its files' ($out -match 'remove reviews/first\+second/2026/2026-01-01_2026-03-31/' -and $out -match 'review\.md' -and $out -match 'D=0') $out
    Assert-True 'and nothing was written' ((Get-TreeSnapshot) -ceq $before) 'the tree changed'
    Assert-True 'and nothing was committed' ((Invoke-Git @('rev-parse', 'HEAD')) -eq $head) 'HEAD moved'

    # -- 4. -Archive -----------------------------------------------------------------
    Write-Host ""
    Write-Host "-- -Archive: moved, stamped, committed -----------------" -ForegroundColor Cyan
    # Something else staged: the commit must leave it staged and out of it.
    [System.IO.File]::WriteAllText((Join-Path $hub 'first/current/other.md'), "# Other`n", $utf8)
    $null = Invoke-Git @('add', 'first/current/other.md')
    $summaryBytes = [System.IO.File]::ReadAllText((Join-Path $aprilDir 'summary.md'))
    $out = Invoke-Verbs "tkWorkReview first/2026-04-01_2026-04-30 -Archive; 'A=' + `$LASTEXITCODE"
    $archived = Join-Path $hub 'reviews/archive/first/2026/2026-04-01_2026-04-30'
    Assert-True 'Archive says what it did and exits 0' ($out -match 'Archived: reviews/first/2026/2026-04-01_2026-04-30/ -> reviews/archive/first/2026/2026-04-01_2026-04-30/' -and $out -match 'A=0') $out
    Assert-True 'the folder is gone from reviews/first/' (-not (Test-Path $aprilDir)) $aprilDir
    Assert-True 'and is under reviews/archive/, both files with it' ((Test-Path (Join-Path $archived 'review.md')) -and (Test-Path (Join-Path $archived 'summary.md'))) $archived
    $reviewText = [System.IO.File]::ReadAllText((Join-Path $archived 'review.md'))
    Assert-True 'review.md carries **Closed:** with the date' ($reviewText -match "(?m)^\*\*Closed:\*\* $(Get-Date -Format 'yyyy-MM-dd')$") $reviewText
    Assert-True 'review.md keeps its frontmatter and body' ($reviewText.StartsWith("---`norgs: [first]") -and $reviewText -match '\*\*Period:\*\*') $reviewText
    Assert-True 'review.md stays LF with no BOM' (-not $reviewText.Contains("`r`n") -and [System.IO.File]::ReadAllBytes((Join-Path $archived 'review.md'))[0] -ne 0xEF)
    Assert-True 'summary.md is moved untouched' ([System.IO.File]::ReadAllText((Join-Path $archived 'summary.md')) -ceq $summaryBytes)
    $log = Invoke-Git @('log', '-1', '--name-status', '--format=%s')
    Assert-True 'storeSync: git commits it, named' ($log -match '(?m)^review: archive first/2026-04-01_2026-04-30$') $log
    Assert-True 'the commit is the move' ($log -match 'reviews/archive/first/2026/2026-04-01_2026-04-30/review\.md' -and $log -match 'reviews/first/2026/2026-04-01_2026-04-30/review\.md') $log
    Assert-True 'and nothing else: what a person had staged stays staged, out of it' ($log -notmatch 'other\.md' -and (Invoke-Git @('diff', '--cached', '--name-only')) -match 'first/current/other\.md') $log
    $null = Invoke-Git @('reset', '-q', '--', 'first/current/other.md')

    $out = Invoke-Verbs "tkWorkReview first/2026-04-01_2026-04-30 -Archive; 'A2=' + `$LASTEXITCODE"
    Assert-True 'a second Archive is a report, not an error' ($out -match 'Already archived' -and $out -match 'A2=0') $out
    Assert-True 'and the stamp is not written twice' (@([regex]::Matches([System.IO.File]::ReadAllText((Join-Path $archived 'review.md')), '\*\*Closed:\*\*')).Count -eq 1)

    # -- 5. -Delete ------------------------------------------------------------------
    Write-Host ""
    Write-Host "-- -Delete: removed, committed -------------------------" -ForegroundColor Cyan
    # The slug-set is a set: second+first names the same review.
    $out = Invoke-Verbs "tkWorkReview second+first/2026-01-01_2026-03-31 -Delete; 'D=' + `$LASTEXITCODE"
    Assert-True 'Delete says what it did and exits 0' ($out -match 'Deleted: reviews/first\+second/2026/2026-01-01_2026-03-31/' -and $out -match 'D=0') $out
    Assert-True 'the folder is gone' (-not (Test-Path $comboDir)) $comboDir
    $log = Invoke-Git @('log', '-1', '--name-status', '--format=%s')
    Assert-True 'storeSync: git commits the removal' ($log -match '(?m)^review: delete first\+second/2026-01-01_2026-03-31$' -and $log -match '(?m)^D\s+reviews/first\+second/2026/2026-01-01_2026-03-31/review\.md') $log

    $out = Invoke-Verbs "tkWorkReview archive/first/2026-04-01_2026-04-30 -Delete; 'DA=' + `$LASTEXITCODE"
    Assert-True 'an archived review is deleted by archive/<slug-set>/<range>' ($out -match 'DA=0' -and -not (Test-Path $archived)) $out
    $log = Invoke-Git @('log', '-1', '--format=%s')
    Assert-True 'and that removal is committed too' ($log -match '^review: delete archive/first/2026-04-01_2026-04-30$') $log
    Assert-True 'the working tree is clean afterwards' ([string]::IsNullOrWhiteSpace((Invoke-Git @('status', '--porcelain', '--', 'reviews')))) (Invoke-Git @('status', '--porcelain'))

    $fresh = New-ScratchReview -SlugSet 'second' -Range '2026-05-01_2026-05-31'
    $out = Invoke-Verbs "tkWorkReview second/2026-05-01_2026-05-31 -Delete; 'U=' + `$LASTEXITCODE"
    Assert-True 'a review never committed is deleted, with nothing to commit' ($out -match 'never committed' -and $out -match 'U=0' -and -not (Test-Path $fresh)) $out

    # -- 6. Refusals -----------------------------------------------------------------
    Write-Host ""
    Write-Host "-- Refusals: stated, exit 2, one block -----------------" -ForegroundColor Cyan
    $null = New-ScratchReview -SlugSet 'first' -Range '2026-06-01_2026-06-30'
    $null = New-ScratchReview -SlugSet 'archive/first' -Range '2026-06-01_2026-06-30'
    $refusals = @(
        @{ Name = 'no move'; Snippet = 'tkWorkReview first/2026-06-01_2026-06-30'; Want = '-Archive or -Delete' }
        @{ Name = 'both moves'; Snippet = 'tkWorkReview first/2026-06-01_2026-06-30 -Archive -Delete'; Want = 'not both' }
        @{ Name = 'no review named'; Snippet = 'tkWorkReview -Archive'; Want = 'does not name a review' }
        @{ Name = 'a range that is not one'; Snippet = 'tkWorkReview first/2026-06 -Archive'; Want = 'does not name a review' }
        @{ Name = 'a path out of reviews/'; Snippet = 'tkWorkReview ../2026-06-01_2026-06-30 -Delete'; Want = 'does not name a review' }
        @{ Name = 'a review that is not there'; Snippet = 'tkWorkReview second/2026-06-01_2026-06-30 -Delete'; Want = 'no review second/2026-06-01_2026-06-30' }
        @{ Name = 'an archive that would overwrite one'; Snippet = 'tkWorkReview first/2026-06-01_2026-06-30 -Archive'; Want = 'nothing in the archive is overwritten' }
    )
    $before = Get-TreeSnapshot
    foreach ($r in $refusals) {
        $out = Invoke-Verbs "$($r.Snippet); 'X=' + `$LASTEXITCODE"
        Assert-True "refused: $($r.Name)" ($out -match [regex]::Escape($r.Want) -and $out -match 'X=2' -and (@([regex]::Matches($out, '(?m)^Error: ')).Count -eq 1) -and $out -notmatch 'exit code') $out
    }
    Assert-True 'a refusal wrote nothing' ((Get-TreeSnapshot) -ceq $before) 'the tree changed'

    # NewWorkReview with a date left out: the same contract, and not a success in the log.
    Get-ChildItem $logDir -File -ErrorAction SilentlyContinue | Remove-Item -Force
    $out = Invoke-Verbs "tkNewWorkReview -StartDate 2026-05-11; 'X=' + `$LASTEXITCODE"
    Assert-True 'refused: NewWorkReview with an end date left out states it, with an example, exit 2' ($out -match '(?m)^Error: -StartDate and -EndDate are required\.' -and $out -match '(?m)^Hint:\s+For example: tkNewWorkReview -StartDate 2026-01-01 -EndDate 2026-04-18' -and $out -match 'X=2' -and (@([regex]::Matches($out, '(?m)^Error: ')).Count -eq 1) -and $out -notmatch 'exit code' -and $out -notmatch 'USAGE:') $out
    $usage = ((Get-ChildItem $logDir -File -ErrorAction SilentlyContinue | ForEach-Object { Get-Content -LiteralPath $_.FullName -Encoding UTF8 }) -join "`n")
    Assert-True 'and the log says ERR with the reason, not ok' ($usage -match "ERR\t[^\t]*\ttkNewWorkReview\t-StartDate and -EndDate are required" -and $usage -notmatch 'CMD\t[^\t]*\ttkNewWorkReview') $usage
    # A hub that is not a repository: git's failing read is tolerated, and its exit code is not the verb's.
    $plain = Join-Path $scratch 'plainhub'
    New-Item -ItemType Directory -Path (Join-Path $plain 'first/current'), (Join-Path $plain 'second/current') -Force | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $plain 'hub.json'),
        '{ "orgs": [ { "slug": "first", "name": "First", "status": "local", "promptsFolder": "first" } ] }', $utf8)
    [System.IO.File]::WriteAllText((Join-Path $plain 'first/current/Task1-a-card.prompt.md'), "# A card`n`n- [x] done`n`n**Created:** 2026-05-12`n", $utf8)
    $plainJson = $plain -replace '\\', '/'
    $bridge = Join-Path $pkg 'agent/ado/bridge.ps1'
    $bridgeQ = $bridge -replace "'", "''"
    Get-ChildItem $logDir -File -ErrorAction SilentlyContinue | Remove-Item -Force
    $out = Invoke-Verbs "tkNewWorkReview -StartDate 2026-05-01 -EndDate 2026-05-31 -Slugs first; 'X=' + `$LASTEXITCODE" -HubRoot $plainJson
    $json = ($out -split "`n" | Where-Object { $_ -match '^\s*[{}"]' }) -join "`n"
    $parsed = try { $json -replace '(?s)\s*X=\d+\s*$', '' | ConvertFrom-Json } catch { $null }
    Assert-True 'on a hub that is not a repository the typed verb writes the review, exit 0, JSON and no Error' ($out -match 'X=0' -and $out -notmatch '(?m)^Error: ' -and $parsed -and $parsed.file_path) $out
    $usage = ((Get-ChildItem $logDir -File -ErrorAction SilentlyContinue | ForEach-Object { Get-Content -LiteralPath $_.FullName -Encoding UTF8 }) -join "`n")
    Assert-True 'and the log says ok' ($usage -match "CMD\t[^\t]*\ttkNewWorkReview" -and $usage -notmatch 'ERR\t') $usage
    Remove-Item (Join-Path $plain 'reviews') -Recurse -Force -ErrorAction SilentlyContinue
    $out = Invoke-Verbs "& '$bridgeQ' New-P20WorkReview -StartDate 2026-05-01 -EndDate 2026-05-31 -Slugs first; 'B=' + `$LASTEXITCODE" -HubRoot $plainJson
    Assert-True 'and through the bridge: exit 0 and JSON on stdout, nothing after it' ($out -match 'B=0' -and $out -match '"file_path"' -and $out -notmatch 'exit code' -and $out -notmatch '(?m)^Error: ') $out
    # An empty range there is a stated refusal like any other: exit 2, one Error and its Hint, no JSON, ERR in the log.
    Get-ChildItem $logDir -File -ErrorAction SilentlyContinue | Remove-Item -Force
    $out = Invoke-Verbs "tkNewWorkReview -StartDate 2020-01-01 -EndDate 2020-01-31 -Slugs first; 'X=' + `$LASTEXITCODE" -HubRoot $plainJson
    Assert-True 'an empty range after the git read there is exit 2, one Error and a Hint, and no JSON' ($out -match 'X=2' -and $out -match '(?m)^Error: No work artifacts found between 2020-01-01 and 2020-01-31' -and (@([regex]::Matches($out, '(?m)^Error: ')).Count -eq 1) -and $out -match '(?m)^Hint:\s+Widen the date range' -and $out -notmatch '"error"' -and $out -notmatch '(?m)^\s*\{' -and $out -notmatch 'exit code') $out
    $usage = ((Get-ChildItem $logDir -File -ErrorAction SilentlyContinue | ForEach-Object { Get-Content -LiteralPath $_.FullName -Encoding UTF8 }) -join "`n")
    Assert-True 'and the usage log says ERR with the reason, not ok' ($usage -match "ERR\t[^\t]*\ttkNewWorkReview\tNo work artifacts found" -and $usage -notmatch 'CMD\t[^\t]*\ttkNewWorkReview') $usage
    $out = Invoke-Verbs "& '$bridgeQ' New-P20WorkReview -StartDate 2020-01-01 -EndDate 2020-01-31 -Slugs first; 'B=' + `$LASTEXITCODE" -HubRoot $plainJson
    Assert-True 'and through the bridge it is non-zero with the stated sentence' ($out -notmatch 'B=0' -and $out -match '(?m)^No work artifacts found between 2020-01-01 and 2020-01-31\s*$' -and $out -notmatch '"error"') $out
    # The other refusals of the verb, typed, each one Error and its Hint at exit 2 with nothing on stdout as JSON.
    $dateRefusals = @(
        @{ Name = 'a date that is not ISO'; Args = '-StartDate May1 -EndDate May31'; Want = 'Dates must be YYYY-MM-DD format'; Hint = 'For example: tkNewWorkReview' }
        @{ Name = 'a start date that is not on the calendar'; Args = '-StartDate 2026-02-30 -EndDate 2026-03-31'; Want = '-StartDate 2026-02-30 is not a date on the calendar.'; Hint = 'For example: tkNewWorkReview' }
        @{ Name = 'an end date that is not on the calendar'; Args = '-StartDate 2026-02-01 -EndDate 2026-04-31'; Want = '-EndDate 2026-04-31 is not a date on the calendar.'; Hint = 'For example: tkNewWorkReview' }
        @{ Name = 'an end date before the start'; Args = '-StartDate 2026-05-31 -EndDate 2026-05-01'; Want = 'StartDate must be before or equal to EndDate'; Hint = 'Swap the two dates' }
    )
    foreach ($r in $dateRefusals) {
        $out = Invoke-Verbs "tkNewWorkReview $($r.Args) -Slugs first; 'X=' + `$LASTEXITCODE" -HubRoot $plainJson
        Assert-True "refused: NewWorkReview with $($r.Name) is one Error, a Hint, exit 2 and no JSON" ($out -match 'X=2' -and $out -match ('(?m)^Error: ' + [regex]::Escape($r.Want)) -and (@([regex]::Matches($out, '(?m)^Error: ')).Count -eq 1) -and $out -match ('(?m)^Hint:\s+' + [regex]::Escape($r.Hint)) -and $out -notmatch '"error"' -and $out -notmatch 'exit code') $out
    }

    # A review folder that leads out of the hub is refused before anything is made: one Error, its Hint, exit 2, no JSON.
    $outsideDir = Join-Path $scratch 'outside-reviews'
    New-Item -ItemType Directory -Path $outsideDir -Force | Out-Null
    $reviewsLink = Join-Path $plain 'reviews'
    Remove-Item $reviewsLink -Recurse -Force -ErrorAction SilentlyContinue
    $linked = $true
    try { $null = New-Item -ItemType SymbolicLink -Path $reviewsLink -Target $outsideDir -ErrorAction Stop } catch { $linked = $false }
    if ($linked) {
        $out = Invoke-Verbs "tkNewWorkReview -StartDate 2026-05-01 -EndDate 2026-05-31 -Slugs first; 'X=' + `$LASTEXITCODE" -HubRoot $plainJson
        Assert-True 'refused: NewWorkReview into a reviews folder that leads out of the hub is one Error, its Hint, exit 2 and no JSON' ($out -match 'X=2' -and $out -match '(?m)^Error: .* is a link that leads out of the hub; not followed\. Nothing was written\.' -and (@([regex]::Matches($out, '(?m)^Error: ')).Count -eq 1) -and $out -match '(?m)^Hint:\s+Make the reviews folder a real folder inside the hub' -and $out -notmatch '"error"' -and $out -notmatch '(?m)^\s*\{' -and $out -notmatch 'exit code') $out
        Assert-True 'and nothing was written out of the hub' (@(Get-ChildItem $outsideDir -Recurse -Force).Count -eq 0) $outsideDir
        $reviewsItem = Get-Item -LiteralPath $reviewsLink -Force
        if ($reviewsItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) { $reviewsItem.Delete() } else { Remove-Item $reviewsLink -Recurse -Force }
    }
    else { Write-Host '  SKIP  a link could not be made on this host; the outside-the-hub refusal is not asserted' -ForegroundColor Yellow }

    # A range whose history names only a file that is gone from disk has nothing readable.
    $goneCard = Join-Path $hub 'first/archive/Task7-gone.prompt.md'
    New-Item -ItemType Directory -Path (Split-Path $goneCard) -Force | Out-Null
    [System.IO.File]::WriteAllText($goneCard, "# Task 7: Gone`n`n**Created:** 2026-03-05`n", $utf8)
    $env:GIT_AUTHOR_DATE = '2026-03-05T10:00:00'; $env:GIT_COMMITTER_DATE = '2026-03-05T10:00:00'
    $null = Invoke-Git @('add', '--', 'first/archive'); $null = Invoke-Git @('commit', '-q', '-m', 'a card', '--', 'first/archive')
    Remove-Item $goneCard -Force
    $env:GIT_AUTHOR_DATE = '2026-03-06T10:00:00'; $env:GIT_COMMITTER_DATE = '2026-03-06T10:00:00'
    $null = Invoke-Git @('add', '--', 'first/archive'); $null = Invoke-Git @('commit', '-q', '-m', 'the card goes', '--', 'first/archive')
    $env:GIT_AUTHOR_DATE = $null; $env:GIT_COMMITTER_DATE = $null
    Get-ChildItem $logDir -File -ErrorAction SilentlyContinue | Remove-Item -Force
    $out = Invoke-Verbs "tkNewWorkReview -StartDate 2026-03-01 -EndDate 2026-03-31 -Slugs first; 'X=' + `$LASTEXITCODE"
    Assert-True 'refused: NewWorkReview over a range whose files are gone is one Error, its Hint, exit 2 and no JSON' ($out -match 'X=2' -and $out -match '(?m)^Error: No readable files found in date range' -and (@([regex]::Matches($out, '(?m)^Error: ')).Count -eq 1) -and $out -match '(?m)^Hint:\s+Widen the date range, or check that the cards in it can be read\.' -and $out -notmatch '"error"' -and $out -notmatch '(?m)^\s*\{' -and $out -notmatch 'exit code') $out
    $usage = ((Get-ChildItem $logDir -File -ErrorAction SilentlyContinue | ForEach-Object { Get-Content -LiteralPath $_.FullName -Encoding UTF8 }) -join "`n")
    Assert-True 'and the usage log says ERR for it' ($usage -match "ERR\t[^\t]*\ttkNewWorkReview\tNo readable files" -and $usage -notmatch 'CMD\t[^\t]*\ttkNewWorkReview') $usage

    # The generic bridge, the way POST /api/cmd/NewWorkReview runs it: non-zero, the stated sentence on stderr,
    # which the route reports as status error carrying that sentence.
    $bridge = Join-Path $pkg 'agent/ado/bridge.ps1'
    $out = Invoke-Verbs "& '$($bridge -replace "'", "''")' New-P20WorkReview -StartDate 2026-05-11; 'B=' + `$LASTEXITCODE"
    Assert-True 'through the bridge a missing date exits non-zero with the stated sentence' ($out -match '(?m)^-StartDate and -EndDate are required\.\s*$' -and $out -notmatch 'B=0') $out
}
catch {
    Assert-True 'the cases ran to the end without a terminating error' $false $_.Exception.Message
}
finally {
    Remove-Item $scratch -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host ""
$total = $script:passed + $script:failed
Write-Host "  Results: $script:passed/$total passed" -ForegroundColor $(if ($script:failed -eq 0) { 'Green' } else { 'Red' })
if ($script:failed -gt 0) {
    Write-Host ""
    foreach ($e in $script:errors) { Write-Host $e -ForegroundColor Red }
}
Write-Host ""
if (Get-Command Write-P20TestResult -ErrorAction SilentlyContinue) {
    Write-P20TestResult -Suite 'WorkReview' -Result $(if ($script:failed -eq 0) { 'pass' } else { 'fail' }) -Passed $script:passed -Total $total
}
if ($script:failed -gt 0) { exit 1 }
exit 0
