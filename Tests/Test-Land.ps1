<#
.SYNOPSIS
    Land -- the merge recorded, the issue closed, the card archived, typed as
    the VERB in a fresh shell.
.DESCRIPTION
    Typed as the verb in a fresh child shell against a scratch package and hub
    (AGENTS.md: a suite that runs a script directly does not test the verb).
    `gh`, `az` and Invoke-RestMethod are stubbed as functions that write down
    every call and keep the tracker's state in files under the scratch root --
    an issue closed by one run reads closed to the next -- so nothing reaches a
    real tracker and no issue is ever closed.

    Holds: a merged GitHub pull request lands the card in order -- one bullet
    `- <hash> #<n> squash-merged to <base> <date>` in the Git section, the
    issue closed through CloseItem with a comment naming the commit and
    -Comment, the card in archive/ with its Closed stamp; a re-run asks the
    tracker, writes nothing, posts no second comment, makes no -r1 round and
    says so; an open and a closed-unmerged pull request are each exit 2 naming
    the state, with the card and the tracker untouched; a merged Azure DevOps
    pull request lands through az and the work item REST calls CloseItem
    makes; a -Title card (with -Pr) and a Space with no tracker record and
    archive with the issue step skipped and said; every run that lands ends
    with the line consts.json regex.landClose reads -- close=closed, or
    close=skipped with the reason the step printed; -WhatIf prints the three
    writes and makes none; a card a person archived by hand is landed where it
    is; an id is never a partial name.
#>
$ErrorActionPreference = 'Stop'
$pkgRoot = Split-Path $PSScriptRoot -Parent
. (Join-Path (Join-Path $pkgRoot 'Scripts') 'Get-Consts.ps1')
$landClose = [string](Get-P20Consts).regex.landClose
# Land's last line, as the web UI reads it: 'closed', or 'skipped|<reason>'; '' with none.
function Get-LandClose([string]$Text) {
    $m = [regex]::Match($Text, $landClose)
    if (-not $m.Success) { return '' }
    if ($m.Groups[1].Value -eq 'closed') { return 'closed' }
    return "skipped|$($m.Groups[2].Value)"
}
$script:passed = 0
$script:failed = 0

function Assert-True($label, $cond, $detail = '') {
    if ($cond) { $script:passed++; Write-Host "  PASS  $label" -ForegroundColor Green }
    else { $script:failed++; Write-Host "  FAIL  $label$(if ($detail) { " -- $($detail.ToString().Trim())" })" -ForegroundColor Red }
}

$root = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-land-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
$pkgDir = Join-Path $root 'pkg'
$hubDir = Join-Path $root 'hub'
$logDir = Join-Path $root 'log'
$stateDir = Join-Path $root 'tracker'
$callLog = Join-Path $root 'calls.log'
$utf8 = New-Object System.Text.UTF8Encoding($false)
# Children start in the host this suite runs in, with stderr read as text on 5.1
# (Tests/Get-TestHost.ps1).
. (Join-Path $PSScriptRoot 'Get-TestHost.ps1')

function New-LandSandbox {
    New-Item -ItemType Directory -Path $pkgDir, $hubDir, $logDir, $stateDir -Force | Out-Null
    foreach ($file in @('utilities.psm1', 'config.default.json', 'consts.json')) { Copy-Item (Join-Path $pkgRoot $file) $pkgDir -Force }
    Copy-Item (Join-Path $pkgRoot 'Scripts') $pkgDir -Recurse -Force
    Copy-Item (Join-Path $pkgRoot 'Config')  $pkgDir -Recurse -Force
    $hubJson = @'
{
  "hub": 1,
  "spaces": [
    { "slug": "widgets", "name": "Widgets", "status": "active", "promptsFolder": "widgets", "org": "https://github.com/acme/widgets" },
    { "slug": "board",   "name": "Board",   "status": "active", "promptsFolder": "board",   "org": "https://dev.azure.com/acme-org" },
    { "slug": "solo",    "name": "Solo",    "status": "local",  "promptsFolder": "solo",    "org": "" }
  ]
}
'@
    [System.IO.File]::WriteAllText((Join-Path $hubDir 'hub.json'), $hubJson, $utf8)
    foreach ($f in @('widgets', 'board', 'solo')) { New-Item -ItemType Directory -Path (Join-Path $hubDir "$f/current") -Force | Out-Null }
}

function Set-ActiveSpace([string]$slug, [string]$StoreSync = '') {
    $local = [ordered]@{ quietStart = $true; promptsRoot = $hubDir; activeSpace = $slug }
    if ($StoreSync) { $local.storeSync = $StoreSync }
    [System.IO.File]::WriteAllText((Join-Path $pkgDir 'config.local.json'), ($local | ConvertTo-Json -Depth 4), $utf8)
}

# A card the way the templates write one: a Git section with one branch
# commit under Commits:, a PR URL line when it has one, and the footer.
function New-Card {
    param([string]$Space, [string]$FileName, [string]$Heading, [string]$PrUrl = '',
        [string]$Link = '(not linked -- created offline with -Title)', [switch]$Crlf, [string]$Folder = 'current')
    $text = "# $Heading`n`n## Branch`nyou/x`n`n## Git`n<!-- One commit PER LINE -->`nCommits:`n- f776d39 the work itself`n`n## Summary`nDone.`n"
    if ($PrUrl) { $text += "`nPR URL: $PrUrl`n" }
    $text += "`n---`n`n**Sprint:** (not linked)`n**ADO Link:** $Link`n**Created:** 2026-10-01`n"
    if ($Crlf) { $text = $text -replace "`n", "`r`n" }
    $dir = Join-Path $hubDir "$Space/$Folder"
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $path = Join-Path $dir $FileName
    [System.IO.File]::WriteAllText($path, $text, $utf8)
    return $path
}

# The child: the package alone on PSModulePath, no webhook in reach, and the
# trackers replaced by functions that WRITE DOWN what they were asked. The
# pull request's state is P20_TEST_PR_STATE; an issue or work item is closed
# once a run has closed it -- a file under the scratch root -- so a re-run
# reads what the first run did.
function New-ChildPreamble {
    $pkg = $pkgDir -replace "'", "''"; $hub = $hubDir -replace "'", "''"; $log = $logDir -replace "'", "''"
    $calls = $callLog -replace "'", "''"; $state = $stateDir -replace "'", "''"
    return @"
`$env:PSModulePath = '$pkg'
`$env:PROMPTS_ROOT = '$hub'
`$env:P20_USAGE_LOG_DIR = '$log'
Get-ChildItem Env: | Where-Object { `$_.Name -like 'TEAMS_WEBHOOK_*' } | ForEach-Object { Remove-Item "Env:\`$(`$_.Name)" -ErrorAction SilentlyContinue }
function global:gh {
    Add-Content -Path '$calls' -Value ("gh " + ((`$args | ForEach-Object { ("`$_" -replace "``r?``n", '\n') }) -join ' '))
    `$global:LASTEXITCODE = 0
    if (`$args[0] -eq 'pr' -and `$args[1] -eq 'view') {
        `$s = if (`$env:P20_TEST_PR_STATE) { `$env:P20_TEST_PR_STATE } else { 'MERGED' }
        if (`$s -eq 'UNREAD') { `$global:LASTEXITCODE = 1; return 'GraphQL: Could not resolve to a PullRequest with the number of 176.' }
        if (`$s -eq 'MERGED') { return '{"state":"MERGED","mergeCommit":{"oid":"c84c6e3f00dbeef1234567890abcdef12345678"},"mergedAt":"2026-10-30T12:00:00Z","baseRefName":"main"}' }
        return ('{"state":"' + `$s + '","mergeCommit":null,"mergedAt":null,"baseRefName":"main"}')
    }
    if (`$args[0] -eq 'issue' -and `$args[1] -eq 'view') {
        `$n = "`$(`$args[2])"
        `$st = if (Test-Path (Join-Path '$state' "issue-`$n-closed")) { 'CLOSED' } else { 'OPEN' }
        return ('{"title":"Issue ' + `$n + '","state":"' + `$st + '","url":"https://github.com/acme/widgets/issues/' + `$n + '"}')
    }
    if (`$args[0] -eq 'issue' -and `$args[1] -eq 'close') { New-Item -ItemType File -Force -Path (Join-Path '$state' "issue-`$(`$args[2])-closed") | Out-Null; return }
    if (`$args[0] -eq 'api') { return '{"visibility":"private"}' }
}
function global:az {
    Add-Content -Path '$calls' -Value ("az " + (`$args -join ' '))
    `$global:LASTEXITCODE = 0
    if (`$args[0] -eq 'account' -and `$args[1] -eq 'get-access-token') { return 'stub-token' }
    if (`$args[0] -eq 'repos' -and `$args[1] -eq 'pr' -and `$args[2] -eq 'show') {
        `$s = if (`$env:P20_TEST_ADO_STATUS) { `$env:P20_TEST_ADO_STATUS } else { 'completed' }
        return ('{"pullRequestId":901,"status":"' + `$s + '","lastMergeCommit":{"commitId":"0a1b2c3d4e5f60718293a4b5c6d7e8f901234567"},"closedDate":"2026-10-29T12:00:00Z","targetRefName":"refs/heads/main"}')
    }
    if (`$args[0] -eq 'boards' -and `$args[1] -eq 'work-item' -and `$args[2] -eq 'show') {
        `$st = if (Test-Path (Join-Path '$state' 'wi-closed')) { `$w = (Get-Content -Raw -Encoding UTF8 (Join-Path '$state' 'wi-closed')); if (`$w) { `$w.Trim() } else { 'Closed' } } else { 'Active' }
        return ('{"id":4242,"fields":{"System.State":"' + `$st + '","System.Title":"A scratch item"}}')
    }
}
function global:Invoke-RestMethod {
    param(`$Uri, `$Headers, `$Method, `$Body)
    `$line = "REST `$Method `$Uri"
    `$text = if (`$Body -is [byte[]]) { [System.Text.Encoding]::UTF8.GetString(`$Body) } else { [string]`$Body }
    if (`$Body) { `$line += " " + (`$text -replace '\s+', ' ') }
    Add-Content -Path '$calls' -Value `$line
    if ("`$Method" -eq 'Get') {
        `$st = if (Test-Path (Join-Path '$state' 'wi-closed')) { `$w = (Get-Content -Raw -Encoding UTF8 (Join-Path '$state' 'wi-closed')); if (`$w) { `$w.Trim() } else { 'Closed' } } else { 'Active' }
        return [pscustomobject]@{ fields = [pscustomobject]@{ 'System.State' = `$st; 'System.Title' = 'A scratch item'; 'System.WorkItemType' = 'Task'; 'System.TeamProject' = 'Acme Project' } }
    }
    if ("`$Method" -eq 'Patch') { New-Item -ItemType File -Force -Path (Join-Path '$state' 'wi-closed') | Out-Null }
    return [pscustomobject]@{ id = 4242 }
}
Import-Module '$pkg/utilities.psm1' -Force -DisableNameChecking *>`$null
"@
}

function Invoke-Land {
    param([string]$Snippet, [string]$PrState = '', [string]$AdoStatus = '')
    if (Test-Path $callLog) { Remove-Item $callLog -Force }
    $runner = Join-Path $root ("run-" + [guid]::NewGuid().ToString('N').Substring(0, 8) + ".ps1")
    $pre = New-ChildPreamble
    if ($PrState) { $pre = "`$env:P20_TEST_PR_STATE = '$PrState'`n" + $pre }
    if ($AdoStatus) { $pre = "`$env:P20_TEST_ADO_STATUS = '$AdoStatus'`n" + $pre }
    [System.IO.File]::WriteAllText($runner, ($pre + "`n" + $Snippet + "`n; `"EXIT=`$LASTEXITCODE`"`n"), $utf8)
    $out = Invoke-P20TestHost -File $runner
    $text = (($out | ForEach-Object { $_.ToString() }) -join "`n")
    $calls = if (Test-Path $callLog) { @(Get-Content $callLog) } else { @() }
    return [pscustomobject]@{ Text = $text; Calls = $calls }
}

function Get-Bytes64([string]$Path) { [System.Convert]::ToBase64String([System.IO.File]::ReadAllBytes($Path)) }
function Get-FolderNames([string]$Path) { if (Test-Path $Path) { @(Get-ChildItem -LiteralPath $Path -File | ForEach-Object { $_.Name } | Sort-Object) } else { @() } }

Write-Host ""
Write-Host "  Land -- record, close, archive, typed" -ForegroundColor Cyan
Write-Host "  -------------------------------------" -ForegroundColor DarkGray
Write-Host ""

try {
    New-LandSandbox

    # -- GitHub, merged: the full path ------------------------------------------
    Set-ActiveSpace 'widgets'
    $name146 = 'Task146-a-card-whose-pr-merged.prompt.md'
    New-Card -Space 'widgets' -FileName $name146 -Heading 'Task 146: A card whose PR merged' `
        -PrUrl 'https://github.com/acme/widgets/pull/175' -Link 'https://github.com/acme/widgets/issues/146' -Crlf | Out-Null
    $archived146 = Join-Path $hubDir "widgets/archive/$name146"

    $r = Invoke-Land "tkLand 146 -Comment 'Thanks for the review.'"
    Assert-True 'merged on GitHub: exit 0' ($r.Text -match 'EXIT=0') $r.Text
    Assert-True 'the pull request is asked about by its number, its repo and the fields that say merged' (@($r.Calls) -contains 'gh pr view 175 --repo acme/widgets --json state,mergeCommit,mergedAt,baseRefName') ($r.Calls -join ' | ')
    Assert-True 'no gh argument carries a query string (& is cmd''s on Windows)' (-not (@($r.Calls) -match '^gh .*&')) ($r.Calls -join ' | ')
    Assert-True 'the card is no longer in current/' (-not (Test-Path (Join-Path $hubDir "widgets/current/$name146")))
    Assert-True 'the card is in archive/ under its own name -- no round suffix' (Test-Path $archived146) ((Get-FolderNames (Join-Path $hubDir 'widgets/archive')) -join ', ')
    $landed = if (Test-Path $archived146) { [System.IO.File]::ReadAllText($archived146) } else { '' }
    Assert-True 'the merge is ONE bullet, in the house shape' (([regex]::Matches($landed, '(?m)^- c84c6e3 #175 squash-merged to main 2026-10-30\r?$')).Count -eq 1) $landed
    Assert-True 'under Commits:, after the branch''s own commit' ($landed -match "Commits:\r\n- f776d39 the work itself\r\n- c84c6e3 #175 squash-merged to main 2026-10-30\r\n") $landed
    Assert-True 'the bullet is in the archived file: recorded BEFORE the archive' ($landed -match 'c84c6e3 #175')
    Assert-True 'Archive stamped it Closed' ($landed -match '(?m)^\*\*Closed:\*\*') $landed
    Assert-True 'a CRLF card stays CRLF, with no bare LF line' (-not ($landed -replace "`r`n", '' -match "`n"))
    $bytes = [System.IO.File]::ReadAllBytes($archived146)
    Assert-True 'and it is written with no BOM' (-not ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF))
    $closeCalls = @($r.Calls | Where-Object { $_ -match '^gh issue close' })
    Assert-True 'the issue behind the card is closed once, through CloseItem''s gh issue close' ($closeCalls.Count -eq 1 -and $closeCalls[0] -match '^gh issue close 146 --repo acme/widgets --reason completed --comment ') ($r.Calls -join ' | ')
    Assert-True 'the comment names the commit and the pull request' ($closeCalls.Count -eq 1 -and $closeCalls[0] -match 'Landed in c84c6e3' -and $closeCalls[0] -match '\[pull request 175\]\(https://github\.com/acme/widgets/pull/175\)') ($closeCalls -join ' | ')
    Assert-True 'and carries -Comment after it' ($closeCalls.Count -eq 1 -and $closeCalls[0] -match '2026-10-30\. Thanks for the review\.$') ($closeCalls -join ' | ')
    $iPr = [array]::IndexOf(@($r.Calls), 'gh pr view 175 --repo acme/widgets --json state,mergeCommit,mergedAt,baseRefName')
    $iClose = [array]::IndexOf(@($r.Calls), $closeCalls[0])
    Assert-True 'the merged check comes before the close' ($iPr -ge 0 -and $iClose -gt $iPr) ($r.Calls -join ' | ')
    Assert-True 'the output walks the three steps in order' ($r.Text -match '(?s)\[1/3\] Recorded.*\[2/3\] Closing issue #146.*\[3/3\] Archiving') $r.Text
    Assert-True 'and says it landed' ($r.Text -match 'Landed Task146') $r.Text
    Assert-True 'and its last line says the issue closed (regex.landClose)' ((Get-LandClose $r.Text) -eq 'closed') $r.Text

    # -- A re-run changes nothing --------------------------------------------
    $before = Get-Bytes64 $archived146
    $namesBefore = Get-FolderNames (Join-Path $hubDir 'widgets/archive')
    $r = Invoke-Land 'tkLand 146'
    Assert-True 're-run: exit 0' ($r.Text -match 'EXIT=0') $r.Text
    Assert-True 're-run: the card is found in archive/ and not written' ((Get-Bytes64 $archived146) -eq $before)
    Assert-True 're-run: no -r1 round, nothing new in archive/' (((Get-FolderNames (Join-Path $hubDir 'widgets/archive')) -join ',') -eq ($namesBefore -join ',')) ((Get-FolderNames (Join-Path $hubDir 'widgets/archive')) -join ', ')
    Assert-True 're-run: no close and no second comment' (-not (@($r.Calls) -match '^gh issue (close|comment)')) ($r.Calls -join ' | ')
    Assert-True 're-run: each step says it was skipped' ($r.Text -match '\[1/3\] Skipped: .*already carries c84c6e3' -and $r.Text -match '\[2/3\] Skipped: issue #146 is already closed' -and $r.Text -match '\[3/3\] Skipped: .*already in archive/') $r.Text
    Assert-True 're-run: and says nothing changed' ($r.Text -match 'already landed' -and $r.Text -match 'Nothing changed') $r.Text
    Assert-True 're-run: its last line says the close was skipped, in the step''s words' ((Get-LandClose $r.Text) -eq 'skipped|issue #146 is already closed') $r.Text

    # -- An id is not a substring ---------------------------------------------
    # (The import itself asks who is signed in -- gh auth status, gh api user --
    # as every shell does; a refusal asks nothing about a pull request or issue.)
    $r = Invoke-Land 'tkLand 46'
    Assert-True '"46" is not Task146: exit 2, and the tracker is not asked' ($r.Text -match "No card with id '46'" -and $r.Text -match 'EXIT=2' -and -not (@($r.Calls) -match '^gh (pr|issue) ')) ($r.Text + ' || ' + ($r.Calls -join ' | '))

    # -- Open: refused, nothing written -----------------------------------------
    $p147 = New-Card -Space 'widgets' -FileName 'Task147-still-in-review.prompt.md' -Heading 'Task 147: Still in review' -PrUrl 'https://github.com/acme/widgets/pull/176'
    $b147 = Get-Bytes64 $p147
    $r = Invoke-Land 'tkLand 147' -PrState 'OPEN'
    Assert-True 'an open pull request is a stated refusal (exit 2) naming its state' ($r.Text -match 'is open, not merged' -and $r.Text -match 'EXIT=2') $r.Text
    Assert-True 'said once, not wrapped in a generic error' (-not ($r.Text -match 'exit code 2')) $r.Text
    Assert-True 'the card is not written and stays in current/' ((Test-Path $p147) -and (Get-Bytes64 $p147) -eq $b147)
    Assert-True 'and no issue is touched' (-not (@($r.Calls) -match '^gh issue')) ($r.Calls -join ' | ')

    # -- Closed without merging: refused ----------------------------------------
    $r = Invoke-Land 'tkLand 147' -PrState 'CLOSED'
    Assert-True 'a pull request closed unmerged is refused (exit 2) and says so' ($r.Text -match 'is closed without merging, not merged' -and $r.Text -match 'EXIT=2') $r.Text
    Assert-True 'the card is not written, and no issue is touched' ((Get-Bytes64 $p147) -eq $b147 -and -not (@($r.Calls) -match '^gh issue')) ($r.Calls -join ' | ')

    # -- -WhatIf asks the same question ------------------------------------------
    # The board's drop on Done asks Land -WhatIf before it lands a card, and lands
    # only on a clean answer: any refusal there means the card is archived instead.
    $r = Invoke-Land 'tkLand 147 -WhatIf' -PrState 'OPEN'
    Assert-True '-WhatIf on an open pull request is the same stated refusal (exit 2)' ($r.Text -match 'is open, not merged' -and $r.Text -match 'EXIT=2') $r.Text
    Assert-True 'and writes nothing' ((Get-Bytes64 $p147) -eq $b147 -and -not (@($r.Calls) -match '^gh issue')) ($r.Calls -join ' | ')

    # -- A pull request the tracker cannot answer for ----------------------------
    $r = Invoke-Land 'tkLand 147 -WhatIf' -PrState 'UNREAD'
    Assert-True 'a pull request gh cannot read is a stated refusal under -WhatIf too (exit 2), naming it' ($r.Text -match 'Could not read pull request #176' -and $r.Text -match 'EXIT=2') $r.Text
    Assert-True 'and writes nothing' ((Get-Bytes64 $p147) -eq $b147) ($r.Calls -join ' | ')

    # -- No PR URL and no -Pr ---------------------------------------------------
    New-Card -Space 'widgets' -FileName 'Task149-no-pull-request-yet.prompt.md' -Heading 'Task 149: No pull request yet' | Out-Null
    $r = Invoke-Land 'tkLand 149'
    Assert-True 'a card with no PR URL: and no -Pr is refused (exit 2), naming -Pr, asking nothing' ($r.Text -match 'has no PR URL' -and $r.Text -match '-Pr <n>' -and $r.Text -match 'EXIT=2' -and -not (@($r.Calls) -match '^gh (pr|issue) ')) ($r.Text + ' || ' + ($r.Calls -join ' | '))

    # -- -WhatIf: the three writes, none made -----------------------------------
    $p148 = New-Card -Space 'widgets' -FileName 'Task148-ready-to-land.prompt.md' -Heading 'Task 148: Ready to land' -PrUrl 'https://github.com/acme/widgets/pull/180'
    $b148 = Get-Bytes64 $p148
    $r = Invoke-Land 'tkLand 148 -WhatIf'
    Assert-True '-WhatIf: exit 0' ($r.Text -match 'EXIT=0') $r.Text
    Assert-True '-WhatIf prints the bullet it would add' ($r.Text -match 'Would add to Task148-ready-to-land\.prompt\.md: - c84c6e3 #180 squash-merged to main 2026-10-30') $r.Text
    Assert-True '-WhatIf prints the close and its comment' ($r.Text -match 'Would close issue #148 with the comment: Landed in c84c6e3') $r.Text
    Assert-True '-WhatIf prints the archive' ($r.Text -match 'Would archive Task148-ready-to-land\.prompt\.md') $r.Text
    Assert-True '-WhatIf writes nothing: the card is unchanged in current/' ((Test-Path $p148) -and (Get-Bytes64 $p148) -eq $b148)
    Assert-True '-WhatIf closes nothing and comments nothing' (-not (@($r.Calls) -match '^gh issue (close|comment)')) ($r.Calls -join ' | ')

    # -- A -Title card: the issue step skipped, with -Pr ------------------------
    $nameK = 'TaskK7M2-a-card-of-my-own.prompt.md'
    New-Card -Space 'widgets' -FileName $nameK -Heading 'Task K7M2: A card of my own' | Out-Null
    $r = Invoke-Land 'tkLand K7M2 -Pr 177'
    Assert-True 'a -Title card with -Pr: exit 0' ($r.Text -match 'EXIT=0') $r.Text
    Assert-True '-Pr is asked about on the Space''s repo' (@($r.Calls) -contains 'gh pr view 177 --repo acme/widgets --json state,mergeCommit,mergedAt,baseRefName') ($r.Calls -join ' | ')
    Assert-True 'the issue step is skipped, and said' ($r.Text -match '\[2/3\] Skipped: .*has no issue behind it') $r.Text
    Assert-True 'and no issue is asked about or closed' (-not (@($r.Calls) -match '^gh issue')) ($r.Calls -join ' | ')
    $kArch = Join-Path $hubDir "widgets/archive/$nameK"
    Assert-True 'the merge is recorded and the card archived' ((Test-Path $kArch) -and ([System.IO.File]::ReadAllText($kArch) -match '(?m)^- c84c6e3 #177 squash-merged to main 2026-10-30$')) $(if (Test-Path $kArch) { [System.IO.File]::ReadAllText($kArch) })

    # -- A card archived by hand: landed where it is ------------------------------
    $name150 = 'Task150-archived-by-hand.prompt.md'
    $p150 = New-Card -Space 'widgets' -FileName $name150 -Heading 'Task 150: Archived by hand' -PrUrl 'https://github.com/acme/widgets/pull/181' -Folder 'archive'
    $r = Invoke-Land 'tkLand 150'
    Assert-True 'a card already in archive/: exit 0' ($r.Text -match 'EXIT=0') $r.Text
    Assert-True 'the merge is written into the archived card' ([System.IO.File]::ReadAllText($p150) -match '(?m)^- c84c6e3 #181 squash-merged to main 2026-10-30$') ([System.IO.File]::ReadAllText($p150))
    Assert-True 'its issue is still closed (it was open)' (@($r.Calls | Where-Object { $_ -match '^gh issue close 150 ' }).Count -eq 1) ($r.Calls -join ' | ')
    Assert-True 'and Archive is not run again: no round, one file' (((Get-FolderNames (Join-Path $hubDir 'widgets/archive')) -match '^Task150').Count -eq 1 -and -not (Test-Path (Join-Path $hubDir 'widgets/current/Task150-archived-by-hand.prompt.md'))) ((Get-FolderNames (Join-Path $hubDir 'widgets/archive')) -join ', ')
    Assert-True 'and the archive step says it was skipped' ($r.Text -match '\[3/3\] Skipped: .*already in archive/') $r.Text

    # -- A Space with no tracker: the PR from its URL, the issue skipped ----------
    Set-ActiveSpace 'solo'
    $nameS = 'TaskH7KP-solo-work.prompt.md'
    New-Card -Space 'solo' -FileName $nameS -Heading 'Task H7KP: Solo work' -PrUrl 'https://github.com/acme/widgets/pull/178' | Out-Null
    $r = Invoke-Land 'tkLand H7KP'
    Assert-True 'no tracker on the Space: exit 0, the PR read from the card''s own URL' ($r.Text -match 'EXIT=0' -and (@($r.Calls) -contains 'gh pr view 178 --repo acme/widgets --json state,mergeCommit,mergedAt,baseRefName')) $r.Text
    Assert-True 'the issue step is skipped, and said' ($r.Text -match '\[2/3\] Skipped: this Space has no tracker') $r.Text
    Assert-True 'and its last line says the close was skipped, and why' ((Get-LandClose $r.Text) -eq 'skipped|this Space has no tracker, so there is no issue to close') $r.Text
    Assert-True 'and the card is recorded and archived' ((Test-Path (Join-Path $hubDir "solo/archive/$nameS")) -and ([System.IO.File]::ReadAllText((Join-Path $hubDir "solo/archive/$nameS")) -match '- c84c6e3 #178 squash-merged to main 2026-10-30')) $r.Text

    # -- The card's line names the pull request, never where to go -------------
    Set-ActiveSpace 'board'
    $n = 5100
    foreach ($bad in @(
            'https://x&calc&.visualstudio.com/pullrequest/1',
            'https://dev.azure.com/x&calc&/pullrequest/1',
            'https://dev.azure.com/other-org/p/_git/r/pullrequest/1',
            'https://evil.example/acme-org/_git/r/pullrequest/1',
            'https://evil.example#.visualstudio.com/pullrequest/1',
            'https://dev.azure.com/acme-org.evil.example/p/_git/r/pullrequest/1',
            'https://github.com/o/r/pull/1'
        )) {
        $n++
        $name = "$n-a-forged-line.prompt.md"
        New-Card -Space 'board' -FileName $name -Heading "Bug ${n}: A forged line" -PrUrl $bad | Out-Null
        $r = Invoke-Land "tkLand $n"
        Assert-True "a line off this Space's tracker is refused: $bad" ($r.Text -match 'EXIT=2' -and $r.Text -match "not on this Space's tracker") $r.Text
        Assert-True 'and nothing was asked' (@($r.Calls | Where-Object { $_ -match '^(az repos|gh pr|REST)' }).Count -eq 0) ($r.Calls -join ' | ')
    }

    # The same on a GitHub Space: the line's repository is the Space's, or nothing
    # is asked and no issue of the Space's is touched.
    Set-ActiveSpace 'widgets'
    $n = 5200
    foreach ($bad in @(
            'https://github.com/someone/else/pull/1',
            'https://github.com/acme/other/pull/1',
            'https://github.com/acme/widgets.evil/pull/1',
            'https://dev.azure.com/acme-org/p/_git/r/pullrequest/1'
        )) {
        $n++
        $name = "$n-a-forged-line.prompt.md"
        New-Card -Space 'widgets' -FileName $name -Heading "Bug ${n}: A forged line" -PrUrl $bad | Out-Null
        $r = Invoke-Land "tkLand $n"
        Assert-True "on a GitHub Space, a line off its repository is refused: $bad" ($r.Text -match 'EXIT=2' -and ($r.Text -match "not on this Space's tracker")) $r.Text
        Assert-True 'and nothing was asked or closed' (@($r.Calls | Where-Object { $_ -match '^(az repos|gh pr|gh issue|REST)' }).Count -eq 0) ($r.Calls -join ' | ')
        $r = Invoke-Land "tkLand $n -Pr 7"
        Assert-True '-Pr does not send a number to that repository' ($r.Text -match 'EXIT=2' -and -not (@($r.Calls) -match 'gh pr view 7 --repo (?!acme/widgets)')) (($r.Calls -join ' | ') + $r.Text)
    }

    # A line that is no pull request at all: -Pr names the number on the Space's own
    # repository, and the line stays out of the public closing comment.
    New-Card -Space 'widgets' -FileName '5301-a-stray-line.prompt.md' -Heading 'Bug 5301: A stray line' -PrUrl 'https://stray.example.test/landing' | Out-Null
    $r = Invoke-Land 'tkLand 5301 -Pr 9'
    Assert-True 'a stray line asks the Space''s own repository' (@($r.Calls) -match 'gh pr view 9 --repo acme/widgets') ($r.Calls -join ' | ')
    Assert-True 'and never reaches the closing comment' ($r.Text -notmatch 'stray\.example' -and -not (@($r.Calls) -match 'stray\.example')) (($r.Calls -join ' | ') + $r.Text)

    # A card's link gives the issue number only when it is this Space's: on GitHub,
    # one of the Space's repositories, not another repository of the same owner.
    $k = 0
    foreach ($elsewhereLink in @(
            'https://github.com/someone/else/issues/77',
            'https://github.com/acme/other/issues/77',
            'https://github.com/acme/widgets.evil/issues/77',
            'https://github.com/acme/widgets/pull/77'
        )) {
        $k++
        New-Card -Space 'widgets' -FileName "Task530$k-a-linked-card.prompt.md" -Heading "Task 530${k}: A linked card" `
            -PrUrl 'https://github.com/acme/widgets/pull/12' -Link $elsewhereLink | Out-Null
        $r = Invoke-Land "tkLand 530$k"
        Assert-True "a link off the Space's repositories does not name the issue: $elsewhereLink" (-not (@($r.Calls) -match 'gh issue \w+ 77')) ($r.Calls -join ' | ')
    }
    New-Card -Space 'widgets' -FileName 'Task5309-a-linked-card.prompt.md' -Heading 'Task 5309: A linked card' `
        -PrUrl 'https://github.com/acme/widgets/pull/12' -Link 'https://github.com/acme/widgets/issues/78' | Out-Null
    $r = Invoke-Land 'tkLand 5309'
    Assert-True "and a link on the Space's repository does" (@($r.Calls) -match 'gh issue \w+ 78') ($r.Calls -join ' | ')

    # Land takes an id or a filename in the active Space, never a path: a path could
    # name another Space's card and close this Space's issue of the same number.
    $elsewhere = New-Card -Space 'board' -FileName '5310-in-another-space.prompt.md' -Heading 'Bug 5310: In another Space' `
        -PrUrl 'https://github.com/acme/widgets/pull/12'
    $here = New-Card -Space 'widgets' -FileName '5311-in-this-space.prompt.md' -Heading 'Bug 5311: In this Space' `
        -PrUrl 'https://github.com/acme/widgets/pull/12'
    foreach ($cardPath in @($elsewhere, $here)) {
        $before = Get-Bytes64 $cardPath
        $r = Invoke-Land "tkLand '$cardPath'"
        Assert-True "a path is refused, said once: $(Split-Path $cardPath -Leaf)" ($r.Text -match 'EXIT=2' -and $r.Text -match 'not a path' -and ([regex]::Matches($r.Text, 'Error:')).Count -eq 1) $r.Text
        Assert-True 'and nothing was asked, closed or written' (@($r.Calls | Where-Object { $_ -match '^(az repos|gh pr|gh issue|REST)' }).Count -eq 0 -and (Get-Bytes64 $cardPath) -eq $before) ($r.Calls -join ' | ')
    }
    $r = Invoke-Land 'tkLand 5311-in-this-space.prompt.md'
    Assert-True 'the same card by its filename lands' ($r.Text -match 'EXIT=0') $r.Text
    Set-ActiveSpace 'board'

    # -- Azure DevOps, merged ---------------------------------------------------
    Set-ActiveSpace 'board'
    $nameA = '4242-a-board-bug.prompt.md'
    New-Card -Space 'board' -FileName $nameA -Heading 'Bug 4242: A board bug' `
        -PrUrl 'https://dev.azure.com/acme-org/Acme%20Project/_git/widgets/pullrequest/901' `
        -Link 'https://dev.azure.com/acme-org/Acme%20Project/_workitems/edit/4242' | Out-Null
    $r = Invoke-Land 'tkLand 4242'
    Assert-True 'merged on Azure DevOps: exit 0' ($r.Text -match 'EXIT=0') $r.Text
    Assert-True 'the pull request is read through az repos pr show, in the PR''s own org' (@($r.Calls) -contains 'az repos pr show --id 901 --org https://dev.azure.com/acme-org --output json') ($r.Calls -join ' | ')
    $patch = @($r.Calls | Where-Object { $_ -match '^REST Patch https://dev\.azure\.com/acme-org/_apis/wit/workitems/4242' })
    Assert-True 'the work item is closed through CloseItem''s PATCH' ($patch.Count -eq 1 -and $patch[0] -match 'Closed') ($r.Calls -join ' | ')
    $post = @($r.Calls | Where-Object { $_ -match '^REST Post .*/workItems/4242/comments' })
    Assert-True 'and the comment names the commit' ($post.Count -eq 1 -and $post[0] -match 'Landed in 0a1b2c3') ($r.Calls -join ' | ')
    $aArch = Join-Path $hubDir "board/archive/$nameA"
    Assert-True 'the bullet is recorded and the card archived' ((Test-Path $aArch) -and ([System.IO.File]::ReadAllText($aArch) -match '(?m)^- 0a1b2c3 #901 squash-merged to main 2026-10-29$')) $(if (Test-Path $aArch) { [System.IO.File]::ReadAllText($aArch) })

    $r = Invoke-Land 'tkLand 4242'
    Assert-True 'ADO re-run: exit 0, no PATCH, no comment' ($r.Text -match 'EXIT=0' -and -not (@($r.Calls) -match '^REST (Patch|Post)')) ($r.Text + ' || ' + ($r.Calls -join ' | '))
    Assert-True 'ADO re-run: the work item reads closed and is skipped' ($r.Text -match '\[2/3\] Skipped: work item #4242 is already closed\.') $r.Text
    Assert-True 'ADO re-run: its last line says the close was skipped, the state lowercased' ((Get-LandClose $r.Text) -eq 'skipped|work item #4242 is already closed') $r.Text
    # A done state that is not Closed is named, lowercased: Resolved reads resolved.
    [System.IO.File]::WriteAllText((Join-Path $stateDir 'wi-closed'), 'Resolved', $utf8)
    $r = Invoke-Land 'tkLand 4242'
    Assert-True 'ADO re-run on a Resolved item: skipped, the state named and lowercased, nothing posted' ($r.Text -match 'EXIT=0' -and $r.Text -match '\[2/3\] Skipped: work item #4242 is already resolved\.' -and (Get-LandClose $r.Text) -eq 'skipped|work item #4242 is already resolved' -and -not (@($r.Calls) -match '^REST (Patch|Post)')) ($r.Text + ' || ' + ($r.Calls -join ' | '))

    $nameB = '4243-abandoned.prompt.md'
    $pB = New-Card -Space 'board' -FileName $nameB -Heading 'Bug 4243: Abandoned' -PrUrl 'https://dev.azure.com/acme-org/Acme%20Project/_git/widgets/pullrequest/902'
    $bB = Get-Bytes64 $pB
    $r = Invoke-Land 'tkLand 4243' -AdoStatus 'abandoned'
    Assert-True 'an abandoned Azure DevOps pull request is refused (exit 2), named, nothing written' ($r.Text -match 'is abandoned, not merged' -and $r.Text -match 'EXIT=2' -and (Get-Bytes64 $pB) -eq $bB -and -not (@($r.Calls) -match '^REST ')) $r.Text

    # -- What reaches a .cmd ------------------------------------------------------
    # PowerShell quotes an argument holding a space, and nothing else. One row each.
    . (Join-Path $pkgRoot 'Scripts/Invoke-TrackerRead.ps1')
    foreach ($row in @(
            @{ Arg = 'plain'; Ok = $true }
            @{ Arg = 'https://dev.azure.com/acme-org'; Ok = $true }
            @{ Arg = 'System.Tags=a; b'; Ok = $true }
            @{ Arg = 'R&D work'; Ok = $true }
            @{ Arg = '100% of it'; Ok = $true }
            @{ Arg = 'repos/acme/widgets/branches/you%2Fa-widget'; Ok = $true }
            @{ Arg = 'a%2Fb%2Fc'; Ok = $true }
            @{ Arg = '%2F%2F'; Ok = $true }
            @{ Arg = '100% of 50% done'; Ok = $true }
            @{ Arg = 'about 50% done'; Ok = $true }
            @{ Arg = "[State] <> 'Closed'"; Ok = $true }
            @{ Arg = ''; Ok = $true }
            @{ Arg = 'https://x&calc&.visualstudio.com'; Ok = $false }
            @{ Arg = 'a|b'; Ok = $false }
            @{ Arg = 'a<b'; Ok = $false }
            @{ Arg = 'a>b'; Ok = $false }
            @{ Arg = 'a^b'; Ok = $false }
            @{ Arg = '%PATH%'; Ok = $false }
            @{ Arg = '%CD%'; Ok = $false }
            @{ Arg = '%CD%00'; Ok = $false }
            @{ Arg = '%ADO_PAT%00'; Ok = $false }
            @{ Arg = 'a b %PATH%'; Ok = $false }
            @{ Arg = 'a b %=ExitCode%'; Ok = $false }
            @{ Arg = 'a b %=C:%'; Ok = $false }
            @{ Arg = '%ProgramFiles(x86)%'; Ok = $false }
            @{ Arg = '%C3%A9'; Ok = $false }
            @{ Arg = '100%'; Ok = $false }
            @{ Arg = 'say "hi" there'; Ok = $false }
            @{ Arg = '"'; Ok = $false }
            @{ Arg = "two`nlines"; Ok = $false }
        )) {
        Assert-True "a .cmd may take [$($row.Arg)]: $($row.Ok)" ($row.Ok -eq (Test-P20CmdArgument $row.Arg))
    }
    # A tool that is not there, or will not start, is a failure with its own
    # code -- never the 0 a write that never ran would read as done.
    $missing = Invoke-P20TrackerRead 'p20-no-such-tool' @('issue', 'close', '5')
    Assert-True 'a tool that is not found is Code 127, with a sentence' ($missing.Code -eq 127 -and "$($missing.Lines)" -match 'not installed, or not on the PATH' -and $LASTEXITCODE -eq 127) "$($missing.Code): $($missing.Lines)"
    Assert-True 'and its sentence is in Err, with no Out' (@($missing.Out).Count -eq 0 -and "$($missing.Err)" -match 'not installed') "$($missing.Err)"
    # Past every host's limit for one argument (Linux 128 KB, macOS 1 MB in all,
    # Windows 32 KB for the line): the process never starts.
    $tooLong = Invoke-P20TrackerRead 'git' @('--version', ('x' * 1500000))
    Assert-True 'a tool that cannot be started is Code 126, with the reason' ($tooLong.Code -eq 126 -and "$($tooLong.Lines)" -match 'could not be started' -and $LASTEXITCODE -eq 126) "$($tooLong.Code): $(("$($tooLong.Lines)").Substring(0, [Math]::Min(200, "$($tooLong.Lines)".Length)))"
    $fine = Invoke-P20TrackerRead 'git' @('--version')
    Assert-True 'and the same tool with a normal argument runs, Code 0' ($fine.Code -eq 0 -and "$($fine.Out)" -match 'git version') "$($fine.Code): $($fine.Lines)"

    # -- The bytes a tool writes ---------------------------------------------------
    # gh writes UTF-8 to a pipe, and PowerShell decodes a native command's output
    # with the console's encoding: on Windows the OEM code page, so a review
    # comment's em dash reached the card as three other characters. The console is
    # set to Latin-1 for this call, which is what that code page does to the same
    # bytes, so the row bites on every host; the tool is this host, writing raw
    # UTF-8 to its stdout.
    $u8Words = 'caf' + [char]0x00E9 + ' ' + [char]0x2014 + ' ok'
    $u8B64 = [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($u8Words))
    $emit = "`$b = [Convert]::FromBase64String('$u8B64'); `$o = [Console]::OpenStandardOutput(); `$o.Write(`$b, 0, `$b.Length); `$o.Flush()"
    $emitArgs = @('-NoProfile', '-NonInteractive', '-EncodedCommand', [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($emit)))
    $thisHost = [string](Get-Process -Id $PID).Path
    $savedConsole = $null
    $consoleSet = $false
    $afterName = ''
    $decoded = $null
    try { $savedConsole = [Console]::OutputEncoding; [Console]::OutputEncoding = [System.Text.Encoding]::GetEncoding(28591); $consoleSet = $true } catch { $consoleSet = $false }
    try {
        if ($consoleSet) {
            $decoded = Invoke-P20TrackerRead $thisHost $emitArgs
            $afterName = [Console]::OutputEncoding.WebName
        }
    }
    finally { if ($consoleSet) { [Console]::OutputEncoding = $savedConsole } }
    Assert-True 'the console takes Latin-1 for the row' $consoleSet
    Assert-True "a tool's UTF-8 output is read as UTF-8 under a Latin-1 console (PowerShell $($PSVersionTable.PSVersion.Major))" ($null -ne $decoded -and ((@($decoded.Out) -join '') -ceq $u8Words)) "$(if ($decoded) { @($decoded.Lines) -join '|' })"
    Assert-True "and the console's own encoding is put back after the call" ($afterName -eq 'iso-8859-1') $afterName

    # az is Python, which encodes a pipe in the locale's code page unless
    # PYTHONIOENCODING says otherwise. A stub az first on the PATH says what it
    # was handed; the caller's own value is put back after.
    $azDir = Join-Path $root 'aztool'
    New-Item -ItemType Directory -Path $azDir -Force | Out-Null
    $onWindows = ($IsWindows -or $PSVersionTable.PSEdition -eq 'Desktop')
    if ($onWindows) { [System.IO.File]::WriteAllText((Join-Path $azDir 'az.cmd'), "@echo %PYTHONIOENCODING%`r`n") }
    else {
        [System.IO.File]::WriteAllText((Join-Path $azDir 'az'), "#!/bin/sh`necho `"`$PYTHONIOENCODING`"`n")
        & chmod +x (Join-Path $azDir 'az')
    }
    $savedPath = $env:PATH
    $savedPython = $env:PYTHONIOENCODING
    $env:PYTHONIOENCODING = 'p20-caller-value'
    try {
        $env:PATH = $azDir + [System.IO.Path]::PathSeparator + $savedPath
        $azRead = Invoke-P20TrackerRead 'az' @('version')
        $pythonAfter = $env:PYTHONIOENCODING
    }
    finally {
        $env:PATH = $savedPath
        if ($null -eq $savedPython) { Remove-Item Env:\PYTHONIOENCODING -ErrorAction SilentlyContinue } else { $env:PYTHONIOENCODING = $savedPython }
    }
    Assert-True 'az is handed PYTHONIOENCODING=utf-8' ($azRead.Code -eq 0 -and ((@($azRead.Out) -join '').Trim() -eq 'utf-8')) "$($azRead.Code): $(@($azRead.Lines) -join '|')"
    Assert-True "and the caller's own value is back after the call" ($pythonAfter -eq 'p20-caller-value') $pythonAfter

    if ($IsWindows -or $PSVersionTable.PSEdition -eq 'Desktop') {
        # The real thing: a .cmd on the PATH, a value that would write a marker.
        $cmdDir = Join-Path $root 'cmdtool'
        New-Item -ItemType Directory -Path $cmdDir -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $cmdDir 'p20tool.cmd'), "@echo ran %*`r`n")
        $marker = Join-Path $cmdDir 'marker.txt'
        $before = $env:PATH
        # No whitespace in the value, or PowerShell quotes it: the marker is named
        # from the folder it lands in, so a temp path with a space changes nothing.
        Push-Location $cmdDir
        try {
            $env:PATH = "$cmdDir;$before"
            $ok = Invoke-P20TrackerRead 'p20tool' @('--name', 'a b')
            Assert-True 'a .cmd still runs' ($ok.Code -eq 0 -and ($ok.Out -join ' ') -match 'ran --name') ($ok.Lines -join ' | ')
            $no = Invoke-P20TrackerRead 'p20tool' @('x&echo.hit>marker.txt&')
            Assert-True 'and takes no bare syntax' ($no.Code -eq 2) ($no.Lines -join ' | ')
            Assert-True 'and nothing ran' (-not (Test-Path -LiteralPath $marker)) ($no.Lines -join ' | ')

            # What arrives. Called directly, a .cmd shows a variable's value in the
            # argument, which is why the shape is refused; through the read, nothing
            # starts. An argument the rule passes arrives as it was written.
            $arrived = Join-Path $cmdDir 'arrived.log'
            [System.IO.File]::WriteAllText((Join-Path $cmdDir 'p20arrive.cmd'), "@>>`"$arrived`" echo %*`r`n")
            $env:AD_P20_PROBE = 'probe-value'
            $env:P20_PROBE_VAR = 'probe-value'
            foreach ($value in @('%AD_P20_PROBE%00', 'a b %P20_PROBE_VAR%')) {
                Remove-Item -LiteralPath $arrived -ErrorAction SilentlyContinue
                & p20arrive $value
                $direct = if (Test-Path -LiteralPath $arrived) { [System.IO.File]::ReadAllText($arrived) } else { '' }
                Assert-True "called directly, [$value] arrives with the variable's value" ($direct -match 'probe-value') $direct
                Remove-Item -LiteralPath $arrived -ErrorAction SilentlyContinue
                $read = Invoke-P20TrackerRead 'p20arrive' @($value)
                Assert-True "through the read, [$value] is refused and nothing starts" ($read.Code -eq 2 -and -not (Test-Path -LiteralPath $arrived)) ($read.Lines -join ' | ')
            }
            $cwdValue = '%CD%00'
            Remove-Item -LiteralPath $arrived -ErrorAction SilentlyContinue
            & p20arrive $cwdValue
            $direct = if (Test-Path -LiteralPath $arrived) { [System.IO.File]::ReadAllText($arrived) } else { '' }
            Assert-True "called directly, [$cwdValue] arrives with the folder in it" ($direct -match 'cmdtool') $direct
            Remove-Item -LiteralPath $arrived -ErrorAction SilentlyContinue
            $read = Invoke-P20TrackerRead 'p20arrive' @($cwdValue)
            Assert-True "through the read, [$cwdValue] is refused and nothing starts" ($read.Code -eq 2 -and -not (Test-Path -LiteralPath $arrived)) ($read.Lines -join ' | ')
            # cmd.exe's own =names are set only once it has run something, so what a
            # direct call shows here varies. The rule is the same either way.
            foreach ($value in @('a b %=ExitCode%', 'a b %=C:%')) {
                Remove-Item -LiteralPath $arrived -ErrorAction SilentlyContinue
                $read = Invoke-P20TrackerRead 'p20arrive' @($value)
                Assert-True "through the read, [$value] is refused and nothing starts" ($read.Code -eq 2 -and -not (Test-Path -LiteralPath $arrived)) ($read.Lines -join ' | ')
            }
            foreach ($value in @('a%2Fb%2Fc', '%2F%2F', 'about 50% done', '100% of 50% done')) {
                Remove-Item -LiteralPath $arrived -ErrorAction SilentlyContinue
                $read = Invoke-P20TrackerRead 'p20arrive' @($value)
                $got = if (Test-Path -LiteralPath $arrived) { [System.IO.File]::ReadAllText($arrived) } else { '' }
                Assert-True "[$value] arrives as it was written" ($read.Code -eq 0 -and $got.Contains($value)) "$($read.Code): $got"
            }
        }
        finally {
            $env:PATH = $before
            Remove-Item Env:AD_P20_PROBE, Env:P20_PROBE_VAR -ErrorAction SilentlyContinue
            Pop-Location
        }
    }

    # -- A backlog card, in a hub that is a git repository ------------------------
    # The bullet puts a backlog card in play (backlog/ to current/), then Archive
    # moves it on and commits: the commit has to carry the whole move, so the hub
    # is clean after a verb that said "Committed.".
    if (Get-Command git -ErrorAction SilentlyContinue) {
        $gitIn = { param([string[]]$GitArgs) $null = Invoke-P20TestGit -C $hubDir @GitArgs }
        & $gitIn @('init', '-q')
        & $gitIn @('config', 'user.email', 'land@example.test')
        & $gitIn @('config', 'user.name', 'Land Test')
        & $gitIn @('config', 'commit.gpgsign', 'false')
        $nameB = 'TaskC3QN-a-planned-card.prompt.md'
        New-Card -Space 'widgets' -FileName $nameB -Heading 'Task C3QN: A planned card' -Folder 'backlog' | Out-Null
        & $gitIn @('add', '-A')
        & $gitIn @('commit', '-q', '-m', 'the hub before Land')
        $unrelated = Join-Path $hubDir 'widgets/backlog/TaskC4RT-not-this-card.prompt.md'
        [System.IO.File]::WriteAllText($unrelated, "# Task C4RT: Not this card`n", $utf8)
        Set-ActiveSpace 'widgets' -StoreSync 'git'
        $r = Invoke-Land 'tkLand C3QN -Pr 190'
        Assert-True 'a backlog card in a git hub lands: exit 0, committed' ($r.Text -match 'EXIT=0' -and $r.Text -match 'Committed\.') $r.Text
        $porcelain = @((Invoke-P20TestGit -C $hubDir status --porcelain --untracked-files=all).Lines)
        Assert-True 'and the hub is clean but for a card the verb never touched' (($porcelain -join '|') -ceq '?? widgets/backlog/TaskC4RT-not-this-card.prompt.md') ($porcelain -join ' | ')
        $last = (Invoke-P20TestGit -C $hubDir show --stat --format=%s HEAD).Lines -join "`n"
        Assert-True 'the archive commit records the card leaving backlog/' ($last -match [regex]::Escape("widgets/{backlog => archive}/$nameB") -or ($last -match "backlog/$nameB" -and $last -match "archive/$nameB")) $last
        Set-ActiveSpace 'widgets'
    }
    else {
        Write-Host '  SKIP  git is not on PATH: the backlog card in a git hub' -ForegroundColor Yellow
    }

    # -- An id past 32 bits: handled, never a cast error --------------------------
    Set-ActiveSpace 'widgets'
    foreach ($bigId in @('3000000000', '9223372036854775807')) {
        $nameBig = "$bigId-a-card-with-a-large-id.prompt.md"
        New-Card -Space 'widgets' -FileName $nameBig -Heading "Bug ${bigId}: A card with a large id" `
            -PrUrl 'https://github.com/acme/widgets/pull/177' | Out-Null
        foreach ($mode in @('-WhatIf', '')) {
            $r = Invoke-Land "tkLand $bigId $mode"
            Assert-True "Land $bigId $mode : no cast error, exit 0" ($r.Text -match 'EXIT=0' -and $r.Text -notmatch 'Cannot convert|System\.Int32') $r.Text
        }
        Assert-True "Land $bigId closes the issue by the id as written" (@($r.Calls) -contains "gh issue view $bigId --repo acme/widgets --json state" -and (@($r.Calls) -match "^gh issue close $bigId ").Count -eq 1) ($r.Calls -join ' | ')
        Assert-True "Land $bigId archives the card" (Test-Path (Join-Path $hubDir "widgets/archive/$nameBig")) ((Get-FolderNames (Join-Path $hubDir 'widgets/archive')) -join ', ')
    }

    # The link's own number past 32 bits is the issue, as written.
    New-Card -Space 'widgets' -FileName 'Task4301-a-card-with-a-large-link.prompt.md' -Heading 'Task 4301: A card with a large link' `
        -PrUrl 'https://github.com/acme/widgets/pull/179' -Link 'https://github.com/acme/widgets/issues/3000000002' | Out-Null
    $r = Invoke-Land 'tkLand 4301'
    Assert-True 'Land with a link ending 3000000002: no cast error, exit 0, the issue closed by the link''s number' ($r.Text -match 'EXIT=0' -and $r.Text -notmatch 'Cannot convert|System\.Int32' -and (@($r.Calls) -match '^gh issue close 3000000002 ').Count -eq 1) ($r.Text + ' | ' + ($r.Calls -join ' | '))

    # A link whose number is past the rule's range names no issue: the card's own id is used, as for a link with no number.
    $nameLong = 'Task3000000001-a-card-with-a-long-link.prompt.md'
    New-Card -Space 'widgets' -FileName $nameLong -Heading 'Task 3000000001: A card with a long link' `
        -PrUrl 'https://github.com/acme/widgets/pull/178' -Link 'https://github.com/acme/widgets/issues/99999999999999999999' | Out-Null
    $r = Invoke-Land 'tkLand 3000000001'
    Assert-True 'Land with a 20-digit link: no cast error, exit 0' ($r.Text -match 'EXIT=0' -and $r.Text -notmatch 'Cannot convert|System\.') $r.Text
    Assert-True 'Land with a 20-digit link closes the card''s own issue' ((@($r.Calls) -match '^gh issue close 3000000001 ').Count -eq 1 -and -not (@($r.Calls) -match '99999999999999999999')) ($r.Calls -join ' | ')

    # -- Run logs that carry the card's id, in archive/ ---------------------------
    # The shape a real hub holds: the card in current/, and in archive/ the text logs of the test
    # runs made for it. Land lands the card in current/ and archives it under its own name, and a
    # re-run finds the card where it went: a log is not a second card, and not a round.
    Set-ActiveSpace 'widgets'
    $cgName = 'TaskCG9H-release-v1-11-0.prompt.md'
    $cgArc = Join-Path $hubDir 'widgets/archive'
    New-Item -ItemType Directory -Path $cgArc -Force | Out-Null
    $cgLogs = @('TaskCG9H-run1-009f8b85.txt', 'TaskCG9H-run2-14fea0ff.txt')
    foreach ($log in $cgLogs) {
        [System.IO.File]::WriteAllText((Join-Path $cgArc $log), "main 009f8b85c1d2e3f4a5b6c7d8e9f0a1b2c3d4e5f6 2026-12-22`n== tkTest: the agent half ==`n", $utf8)
    }
    $logBytes = @($cgLogs | ForEach-Object { Get-Bytes64 (Join-Path $cgArc $_) })
    New-Card -Space 'widgets' -FileName $cgName -Heading 'Task CG9H: Release v1.11.0' -PrUrl 'https://github.com/acme/widgets/pull/175' | Out-Null
    $r = Invoke-Land 'tkLand CG9H'
    Assert-True 'Land <id> beside run logs in archive/: exit 0, landed' ($r.Text -match 'EXIT=0' -and $r.Text -match 'Landed TaskCG9H') $r.Text
    Assert-True 'the card is archived under its own name, no round suffix' ((Test-Path (Join-Path $cgArc $cgName)) -and -not (Test-Path (Join-Path $hubDir "widgets/current/$cgName"))) ((Get-FolderNames $cgArc) -join ', ')
    Assert-True 'and the logs are untouched' ((@($cgLogs | ForEach-Object { Get-Bytes64 (Join-Path $cgArc $_) }) -join ',') -eq ($logBytes -join ',')) ((Get-FolderNames $cgArc) -join ', ')
    $r = Invoke-Land 'tkLand CG9H'
    Assert-True 'a re-run beside the logs finds the archived card: exit 0, nothing archived again' ($r.Text -match 'EXIT=0' -and $r.Text -notmatch 'matches \d+ cards' -and $r.Text -match '\[3/3\] Skipped: .*already in archive/') $r.Text

    # -- A card kept as .txt: landed like any other -----------------------------------
    # The card-file rule reads a card by its name and id, whatever its extension. A .txt card in current/
    # has its merge recorded, its issue closed and itself archived, under its own name.
    $txtName = 'TaskD4K7-a-text-card.txt'
    New-Card -Space 'widgets' -FileName $txtName -Heading 'Task D4K7: A text card' -PrUrl 'https://github.com/acme/widgets/pull/175' | Out-Null
    $r = Invoke-Land 'tkLand D4K7'
    Assert-True 'Land <id> on a .txt card: exit 0, landed' ($r.Text -match 'EXIT=0' -and $r.Text -match 'Landed TaskD4K7') $r.Text
    $txtArchived = Join-Path $hubDir "widgets/archive/$txtName"
    Assert-True 'the card is archived under its own name, with the merge recorded and the Closed stamp' ((Test-Path $txtArchived) -and -not (Test-Path (Join-Path $hubDir "widgets/current/$txtName")) -and ([System.IO.File]::ReadAllText($txtArchived) -match '(?m)^- c84c6e3 #175 squash-merged to main 2026-10-30\r?$') -and ([System.IO.File]::ReadAllText($txtArchived) -match '(?m)^\*\*Closed:\*\*')) ((Get-FolderNames (Join-Path $hubDir 'widgets/archive')) -join ', ')
    $r = Invoke-Land 'tkLand D4K7'
    Assert-True 'a re-run finds the archived .txt card: exit 0, nothing archived again' ($r.Text -match 'EXIT=0' -and $r.Text -match '\[3/3\] Skipped: .*already in archive/') $r.Text

    # -- The help --------------------------------------------------------------
    $r = Invoke-Land 'tkLand -Help'
    Assert-True '-Help names -Pr, -Comment and -WhatIf' ($r.Text -match '-Pr <n>' -and $r.Text -match '-Comment' -and $r.Text -match '-WhatIf') $r.Text
}
catch {
    Assert-True 'the cases ran to the end without a terminating error' $false $_.Exception.Message
}
finally {
    if (Test-Path $root) { Remove-Item $root -Recurse -Force -ErrorAction SilentlyContinue }
}

Write-Host ""
$total = $script:passed + $script:failed
Write-Host "  Results: $($script:passed)/$total passed" -ForegroundColor $(if ($script:failed -eq 0) { 'Green' } else { 'Red' })
Write-Host ""
if ($script:failed -gt 0) { exit 1 }
exit 0
