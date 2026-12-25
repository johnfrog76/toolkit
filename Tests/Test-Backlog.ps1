<#
.SYNOPSIS
    Tests for the Backlog verb -- the Space's waiting cards as one ranked table.
.DESCRIPTION
    The rule first, then the verb:

      - the one reader, Get-P20BacklogRows (Scripts/Read-Backlog.ps1), over the shared
        table Tests/fixtures/parsers/backlog-order.json, which Tests/test_backlog.py
        asserts from the agent's half too: rows milestone by milestone, ranked by the
        milestone's file, then the cards with no milestone; rank, age, the heading's type
        and title, the filters
      - as a VERB -- the real module imported in a fresh shell, typed the way a person
        types it, because a suite that runs a script directly does not test the verb:
        the order on disk, a card in play counting toward the rank and never a row, the
        rank agreeing with Plan -Rank after a move, -Milestone / -Tag / -Type, a non-ASCII
        title read as UTF-8, an empty backlog/ and a filter that matches nothing said in
        words, -Help, and nothing written by any of it
      - the tracker join, Get-P20BacklogIssues and Get-P20BacklogWraps, over the shared
        table Tests/fixtures/parsers/backlog-issues.json, which Tests/test_backlog.py
        asserts from the agent's half too: each row's issue, severity, opened day, state
        and release, the release a GitHub milestone is wrapped into, and the open issues
        no card holds
      - Backlog -AsJson typed as a verb: GET /api/backlog's keys, in its order, and on a
        Space the tracker is not asked about, the rows with the reason under tracker
      - on an Azure DevOps Space it refuses, exit 2, naming MyWork

    Run:  pwsh -File Tests/Test-Backlog.ps1
    Or:   {cliPrefix}TestToolkit -Backlog
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$pkgRoot = Split-Path $scriptDir -Parent
. (Join-Path $scriptDir 'Get-TestHost.ps1')
. (Join-Path $pkgRoot 'Scripts/Invoke-TrackerRead.ps1')

# -- Test harness ---------------------------------------------------------------

$script:passed = 0
$script:failed = 0
$script:errors = @()

function Assert-True {
    param([string]$TestName, [bool]$Condition, [string]$Detail = '')
    if ($Condition) {
        $script:passed++
        Write-Host "  PASS  $TestName" -ForegroundColor Green
    }
    else {
        $script:failed++
        $msg = "  FAIL  $TestName"
        if ($Detail) { $msg += " -- $Detail" }
        $script:errors += $msg
        Write-Host $msg -ForegroundColor Red
    }
}

function Assert-Equal {
    param([string]$TestName, $Expected, $Actual)
    if ($Expected -ceq $Actual) {
        $script:passed++
        Write-Host "  PASS  $TestName" -ForegroundColor Green
    }
    else {
        $script:failed++
        $msg = "  FAIL  $TestName -- expected [$Expected] got [$Actual]"
        $script:errors += $msg
        Write-Host $msg -ForegroundColor Red
    }
}

. (Join-Path $pkgRoot 'Scripts/Read-Backlog.ps1')

# -- The one reader, over the shared table ---------------------------------------
Write-Host "-- The Backlog's rows: the shared table ----------------" -ForegroundColor Cyan
$table = [System.IO.File]::ReadAllText((Join-Path $scriptDir 'fixtures/parsers/backlog-order.json'), (New-Object System.Text.UTF8Encoding($false))) | ConvertFrom-Json
$types = @{}
for ($i = 0; $i -lt @($table.typeNames).Count; $i++) { $types[[string]$table.typeNames[$i]] = @{ FilePrefix = [string]$table.prefixes[$i] } }
$pattern = Get-P20CardIdPattern -WorkItemTypes $types
$typeNames = @($table.typeNames | ForEach-Object { [string]$_ })
$show = { param($r) "$($r.rank)|$($r.id)|$($r.title)|$($r.type)|$($r.milestone)|$(@($r.tags) -join ',')|$($r.age)|$([bool]$r.in_play)" }
foreach ($case in $table.cases) {
    $eol = "`n"
    if ($case.crlf) { $eol = "`r`n" }
    $cards = @()
    foreach ($k in @($case.cards)) {
        $card = ConvertTo-P20BacklogCard -Name ([string]$k.file) -Folder ([string]$k.folder) -Content ((@($k.lines) | ForEach-Object { [string]$_ }) -join $eol) -TypeNames $typeNames -Pattern $pattern
        if ($card) { $cards += $card }
    }
    $files = @{}
    # Keyed <folder>/<name>, as Read-P20ReleaseOrderFiles reads them from releases/ and milestones/.
    foreach ($m in @($case.milestones)) { $files["$([string]$m.folder)/$([string]$m.file)"] = (@($m.lines) | ForEach-Object { [string]$_ }) -join $eol }
    $rows = Get-P20BacklogRows -Cards $cards -MilestoneFiles $files -Today ([string]$case.today) `
        -Milestone ([string]$case.filter.milestone) -Tag ([string]$case.filter.tag) -Type ([string]$case.filter.type)
    $got = (@($rows) | ForEach-Object { "$($_.Rank)|$($_.Id)|$($_.Title)|$($_.Type)|$($_.Milestone)|$(@($_.Tags) -join ',')|$($_.Age)|$([bool]$_.InPlay)" }) -join ' ; '
    $want = (@($case.rows) | ForEach-Object { & $show $_ }) -join ' ; '
    Assert-True "rows: $($case.name)" ($got -ceq $want) "got [$got] want [$want]"
}
$names = (@($table.cases | ForEach-Object { [string]$_.name })) -join ' | '
foreach ($shape in @('with a file first', 'a card in play is a row in its ranked place', 'a card in play the order does not list', 'stale id', "not at the title's slug", 'no Created',
        'no milestone', 'impossible date', 'emoji', 'BMP symbol', 'accented letter', 'Sprint line', 'filter by milestone', 'filter by tag', 'filter by type',
        'filters AND', 'CRLF', 'cards are all in play is no group', 'an empty Space', 'releases/ and milestones/')) {
    Assert-True "the table has a case for: $shape" ($names.Contains($shape))
}
Write-Host ""

# -- The tracker join, over its shared table ---------------------------------------
Write-Host "-- The Backlog's tracker join: the shared table --------" -ForegroundColor Cyan
$join = [System.IO.File]::ReadAllText((Join-Path $scriptDir 'fixtures/parsers/backlog-issues.json'), (New-Object System.Text.UTF8Encoding($false))) | ConvertFrom-Json
$jTypes = @{}
for ($i = 0; $i -lt @($join.typeNames).Count; $i++) { $jTypes[[string]$join.typeNames[$i]] = @{ FilePrefix = [string]$join.prefixes[$i] } }
$jPattern = Get-P20CardIdPattern -WorkItemTypes $jTypes
$jNames = @($join.typeNames | ForEach-Object { [string]$_ })
$jSev = @($join.severities | ForEach-Object { [string]$_ })
$showRow = { param($r) "$($r.id)|$($r.number)|$($r.url)|$($r.severity)|$($r.opened)|$($r.state)|$($r.release)|$([bool]$r.from_milestone)" }
$showIssue = { param($i) "$($i.number)|$($i.title)|$($i.url)|$($i.severity)|$($i.opened)|$($i.milestone)|$($i.release)|$([bool]$i.from_milestone)" }
foreach ($case in $join.cases) {
    $eol = "`n"
    if ($case.crlf) { $eol = "`r`n" }
    $cards = @()
    foreach ($k in @($case.cards)) {
        $card = ConvertTo-P20BacklogCard -Name ([string]$k.file) -Folder ([string]$k.folder) -Content ((@($k.lines) | ForEach-Object { [string]$_ }) -join $eol) -TypeNames $jNames -Pattern $jPattern
        if ($card) { $cards += $card }
    }
    $files = @{}
    foreach ($m in @($case.milestones)) { $files["$([string]$m.folder)/$([string]$m.file)"] = (@($m.lines) | ForEach-Object { [string]$_ }) -join $eol }
    $f = $case.filter
    $rows = Get-P20BacklogRows -Cards $cards -MilestoneFiles $files -Today ([string]$case.today) -Milestone ([string]$f.milestone) -Tag ([string]$f.tag) -Type ([string]$f.type)
    $joined = Get-P20BacklogIssues -Rows $rows -Cards $cards -Issues @($case.issues) -Files $files -Severities $jSev -Formerly $join.formerly `
        -Milestone ([string]$f.milestone) -Tag ([string]$f.tag) -Type ([string]$f.type)
    $got = (@($joined.Rows) | ForEach-Object { & $showRow (ConvertTo-P20BacklogJsonRow $_) }) -join ' ; '
    $want = (@($case.rows) | ForEach-Object { & $showRow $_ }) -join ' ; '
    Assert-True "joined rows: $($case.name)" ($got -ceq $want) "got [$got] want [$want]"
    $got = (@($joined.Issues) | ForEach-Object { & $showIssue (ConvertTo-P20BacklogJsonIssue $_) }) -join ' ; '
    $want = (@($case.openIssues) | ForEach-Object { & $showIssue $_ }) -join ' ; '
    Assert-True "issues with no card: $($case.name)" ($got -ceq $want) "got [$got] want [$want]"
}
foreach ($w in $join.wraps) {
    $files = @{}
    foreach ($prop in $w.files.PSObject.Properties) { $files[[string]$prop.Name] = [string]$prop.Value }
    $got = Get-P20BacklogWraps -Files $files
    $gotText = (@($got.Keys | Sort-Object { $_ } -CaseSensitive | ForEach-Object { "$_=$($got[$_])" })) -join ' ; '
    $wantText = (@($w.expect.PSObject.Properties | Sort-Object Name -CaseSensitive | ForEach-Object { "$($_.Name)=$($_.Value)" })) -join ' ; '
    Assert-True "wraps: $($w.name)" ($gotText -ceq $wantText) "got [$gotText] want [$wantText]"
}
$jAll = (@($join.cases + $join.wraps | ForEach-Object { [string]$_.name })) -join ' | '
foreach ($shape in @("a card's link joins its issue", "wrapping its issue's milestone", 'its own line wins', 'newest first', 'a closed one and a held one left out',
        'first label', 'no tracker read', 'filter by tag or type', 'filter by milestone', 'releases/ is read before', 'the first by name', 'a placeholder',
        'no heading', 'more than one milestone')) {
    Assert-True "the join table has a case for: $shape" ($jAll.Contains($shape))
}
Write-Host ""

# -- Where an open card sits: the carry, over its shared table ---------------------------
# Tests/fixtures/parsers/backlog-carry.json, which Tests/test_backlog_carry.py asserts from the
# agent's half and Tests/Test-Releases.ps1 from the Releases read's. This runs Get-P20BacklogRead,
# the read the verb calls: the rows, the tracker join, the carry, then the milestone filter.
Write-Host "-- Where an open card sits: the shared table (carry) ---" -ForegroundColor Cyan
$carry = [System.IO.File]::ReadAllText((Join-Path $scriptDir 'fixtures/parsers/backlog-carry.json'), (New-Object System.Text.UTF8Encoding($false))) | ConvertFrom-Json
foreach ($row in @($carry.rows)) {
    $cards = @()
    $plans = @()
    foreach ($k in @($row.cards)) {
        $plans += , @{ release = [string]$k.release; file = "$($k.id)-card.prompt.md"; state = [string]$k.state }
        if ([string]$k.folder -ceq 'archive') { continue }
        $text = "# Bug $($k.id): Card $($k.id)`n`n"
        if ([string]$k.release) { $text += "**Release:** $($k.release)`n`n" }
        if ($k.issue) { $text += "**ADO Link:** https://github.com/someone/product/issues/$($k.issue)`n" }
        $card = ConvertTo-P20BacklogCard -Name "$($k.id)-card.prompt.md" -Folder ([string]$k.folder) -Content $text -TypeNames $jNames -Pattern $jPattern
        if ($card) { $cards += $card }
    }
    $files = @{}
    foreach ($prop in $row.files.PSObject.Properties) { $files[[string]$prop.Name] = [string]$prop.Value }
    $issues = @(foreach ($i in @($row.issues)) {
            @{ number = [int]$i.number; title = [string]$i.title; url = "https://github.com/someone/product/issues/$($i.number)"; state = 'OPEN'; createdAt = '2026-01-01T00:00:00Z'; milestone = @{ title = [string]$i.milestone }; labels = @() }
        })
    $tags = $null
    if ($null -ne $row.tags) { $tags = @(ConvertFrom-P20TagRefs -Lines @(@($row.tags) | ForEach-Object { "$_`t2026-01-01" })) }
    $read = Get-P20BacklogRead -Cards $cards -Files $files -Today '2026-02-01' -Issues $issues -CardPlans $plans -Tags $tags
    $got = @{}
    foreach ($r in @($read.Rows)) { $got[[string]$r.Id] = [string]$r.Release }
    foreach ($i in @($read.Issues)) { $got["#$($i.Number)"] = [string]$i.Release }
    $gotText = (@($got.Keys | Sort-Object -CaseSensitive | ForEach-Object { "$_=$($got[$_])" })) -join ' ; '
    $wantText = (@($row.expected.PSObject.Properties | Sort-Object Name -CaseSensitive | ForEach-Object { "$($_.Name)=$($_.Value)" })) -join ' ; '
    Assert-True "the carry, rows: $($row.name)" ($gotText -ceq $wantText) "got [$gotText] want [$wantText]"
    $gotOrder = (@(@($read.Rows) | ForEach-Object { [string]$_.Id })) -join ','
    $wantOrder = (@(@($row.order) | ForEach-Object { [string]$_ })) -join ','
    Assert-True "the carry, row order: $($row.name)" ($gotOrder -ceq $wantOrder) "got [$gotOrder] want [$wantOrder]"
    # The carried cards are the ones Releases carries, only where a release is in progress.
    $marked = (@(@($read.Rows) | Where-Object { $_.CarriedFrom } | ForEach-Object { "$($_.Id)=$($_.CarriedFrom)" } | Sort-Object -CaseSensitive)) -join ' ; '
    $want = ''
    if ([string]$row.plan) { $want = (@($row.carried.PSObject.Properties | ForEach-Object { "$($_.Name)=$($_.Value)" } | Sort-Object -CaseSensitive)) -join ' ; ' }
    Assert-True "the carry, marks: $($row.name)" ($marked -ceq $want) "got [$marked] want [$want]"
    $badMark = @(@($read.Rows) | Where-Object { $_.CarriedFrom -and ($_.CarriedLine -cne "Carried from $($_.CarriedFrom)" -or $null -ne $_.Rank -or $_.Release -cne $(if ($row.carriedInto) { [string]$row.carriedInto } else { [string]$row.plan })) })
    Assert-True "the carry, mark and place: $($row.name)" ($badMark.Count -eq 0) (($badMark | ForEach-Object { $_.Id }) -join ',')
    if ($row.shown) {
        foreach ($prop in $row.shown.PSObject.Properties) {
            $gotShown = (@(@($read.Rows) | Where-Object { [string]$_.Release -ceq [string]$prop.Name } | ForEach-Object { "$($_.Id):$($_.Rank):$([bool]$_.InPlay)" })) -join ' ; '
            $wantShown = (@(@($prop.Value) | ForEach-Object { "$($_.id):$($_.rank):$([bool]$_.in_play)" })) -join ' ; '
            Assert-True "the carry, group $($prop.Name) shows its rows in order: $($row.name)" ($gotShown -ceq $wantShown) "got [$gotShown] want [$wantShown]"
        }
    }
    if ($row.filtered) {
        foreach ($prop in $row.filtered.PSObject.Properties) {
            $f = Get-P20BacklogRead -Cards $cards -Files $files -Today '2026-02-01' -Issues $issues -CardPlans $plans -Tags $tags -Milestone ([string]$prop.Name)
            $ids = (@(@($f.Rows) | ForEach-Object { [string]$_.Id } | Sort-Object -CaseSensitive)) -join ','
            $wantIds = (@(@($prop.Value) | ForEach-Object { [string]$_ } | Sort-Object -CaseSensitive)) -join ','
            Assert-True "the carry, -Milestone $($prop.Name) matches the group a row ends in: $($row.name)" ($ids -ceq $wantIds) "got [$ids] want [$wantIds]"
        }
    }
}
$carryWords = [string](Get-P20Consts).rituals.releaseCarried
Assert-True 'the mark is consts.json rituals.releaseCarried, as Releases says it' ((Format-P20ReleasesWord 'carried' @{ tag = 'v1.1.0' }) -ceq $carryWords.Replace('{tag}', 'v1.1.0'))
Write-Host ""

# -- A card a release tag already holds, read from a real clone ---------------------------
# Get-P20BacklogPlanCards is Releases' own read of a card's commits (Read-P20ReleaseFirstIn,
# Find-P20RepoHashes, Get-P20CardRelease): shipped when every commit the clone has is in a
# release tag, and the checkpoint's commit is in none.
Write-Host "-- A card a release tag already holds (the clone) ---------" -ForegroundColor Cyan
$gitBase = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-backlog-ship-" + [System.Guid]::NewGuid().Guid.Substring(0, 8))
New-Item -ItemType Directory -Path $gitBase -Force | Out-Null
foreach ($gitArgs in @(
        @('-C', $gitBase, 'init', '-q'),
        @('-C', $gitBase, 'symbolic-ref', 'HEAD', 'refs/heads/main'),
        @('-C', $gitBase, 'config', 'user.name', 'Backlog Test'),
        @('-C', $gitBase, 'config', 'user.email', 'backlog-test@example.com'),
        @('-C', $gitBase, 'config', 'core.autocrlf', 'false'),
        @('-C', $gitBase, 'config', 'commit.gpgsign', 'false'),
        @('-C', $gitBase, 'config', 'tag.gpgsign', 'false'))) {
    $null = Invoke-P20TestGit @gitArgs
}
$shas = @{}
foreach ($name in @('one', 'two', 'three')) {
    [System.IO.File]::WriteAllText((Join-Path $gitBase "$name.txt"), "$name`n", (New-Object System.Text.UTF8Encoding($false)))
    $null = Invoke-P20TestGit '-C' $gitBase 'add' '-A'
    $null = Invoke-P20TestGit '-C' $gitBase 'commit' '-q' '-m' $name
    $shas[$name] = ([string](Invoke-P20TestGit '-C' $gitBase 'rev-parse' '--short=7' 'HEAD').Out[0]).Trim()
    if ($name -eq 'one') { $null = Invoke-P20TestGit '-C' $gitBase 'tag' 'v1.1.0' }
    if ($name -eq 'two') { $null = Invoke-P20TestGit '-C' $gitBase 'tag' 'v1.2.0-rc.1' }
}
$shipTags = Read-P20BacklogTags -Root $gitBase
Assert-True 'the clone''s tags are its release tags only' (@($shipTags).Count -eq 1 -and [string]@($shipTags)[0].tag -ceq 'v1.1.0')
Assert-True 'no clone is no tags' ($null -eq (Read-P20BacklogTags -Root ''))
$planRows = @(
    @{ release = 'v1.2.0'; squash = @($shas.one); bullets = @($shas.one) },
    @{ release = 'v1.3.0'; squash = @(); bullets = @($shas.three) },
    @{ release = 'v1.3.0'; squash = @(); bullets = @($shas.two) },
    @{ release = 'v1.4.0'; squash = @(); bullets = @($shas.one, $shas.three) },
    @{ release = 'v1.5.0'; squash = @(); bullets = @($shas.one, 'feedbee') },
    @{ release = 'v1.6.0'; squash = @(); bullets = @() }
)
$planCards = @(Get-P20BacklogPlanCards -Plans $planRows -Root $gitBase -Tags $shipTags)
$gotStates = (@($planCards | ForEach-Object { "$($_.release)=$($_.state)" }) -join ' ; ')
Assert-Equal 'a card whose commits a release holds is shipped; one past it, one in a checkpoint only, or one half past it is not; a commit the clone lacks is skipped; no commit is not shipped' 'v1.2.0=shipped ; v1.3.0= ; v1.3.0= ; v1.4.0= ; v1.5.0=shipped ; v1.6.0=' $gotStates
# A patch tagged after a later minor on the same straight history (v1.7.0, v1.8.0, v1.7.1): the
# first-in read puts each commit in the release it was cut for, and a card whose commits are
# all in a release is shipped, one past the last tag is not.
$straight = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-backlog-straight-" + [System.Guid]::NewGuid().Guid.Substring(0, 8))
New-Item -ItemType Directory -Path $straight -Force | Out-Null
foreach ($gitArgs in @(
        @('-C', $straight, 'init', '-q'),
        @('-C', $straight, 'symbolic-ref', 'HEAD', 'refs/heads/main'),
        @('-C', $straight, 'config', 'user.name', 'Backlog Test'),
        @('-C', $straight, 'config', 'user.email', 'backlog-test@example.com'),
        @('-C', $straight, 'config', 'core.autocrlf', 'false'),
        @('-C', $straight, 'config', 'commit.gpgsign', 'false'),
        @('-C', $straight, 'config', 'tag.gpgsign', 'false'))) {
    $null = Invoke-P20TestGit @gitArgs
}
$st = @{}
foreach ($name in @('minor7', 'minor8', 'patch', 'after')) {
    [System.IO.File]::WriteAllText((Join-Path $straight "$name.txt"), "$name`n", (New-Object System.Text.UTF8Encoding($false)))
    $null = Invoke-P20TestGit '-C' $straight 'add' '-A'
    $null = Invoke-P20TestGit '-C' $straight 'commit' '-q' '-m' $name
    $st[$name] = ([string](Invoke-P20TestGit '-C' $straight 'rev-parse' '--short=7' 'HEAD').Out[0]).Trim()
    if ($name -eq 'minor7') { $null = Invoke-P20TestGit '-C' $straight 'tag' 'v1.7.0' }
    if ($name -eq 'minor8') { $null = Invoke-P20TestGit '-C' $straight 'tag' '-a' '-m' 'v1.8.0' 'v1.8.0' }
    if ($name -eq 'patch') { $null = Invoke-P20TestGit '-C' $straight 'tag' 'v1.7.1' }
}
$stTags = Read-P20BacklogTags -Root $straight
$stRead = Read-P20ReleaseFirstIn -Root $straight -Tags $stTags
$stKnown = Find-P20RepoHashes -Root $straight -Hashes @($st.Values)
$stReleases = @('minor7', 'minor8', 'patch', 'after' | ForEach-Object { $full = $stKnown[$st[$_]]; $_ + '=' + $(if ($stRead.ContainsKey($full)) { $stRead[$full] } else { 'none' }) }) -join ','
Assert-Equal 'a patch tagged after a later minor on a straight history: each commit is first in the release it was cut for' 'minor7=v1.7.0,minor8=v1.8.0,patch=v1.7.1,after=none' $stReleases
$stRows = @(
    @{ release = 'v1.8.0'; squash = @(); bullets = @($st.minor8) },
    @{ release = 'v1.7.1'; squash = @(); bullets = @($st.patch) },
    @{ release = 'v1.9.0'; squash = @(); bullets = @($st.after) })
$stStates = (@(Get-P20BacklogPlanCards -Plans $stRows -Root $straight -Tags $stTags) | ForEach-Object { "$($_.release)=$($_.state)" }) -join ' ; '
Assert-Equal 'the same history: a card in the minor or the patch is shipped, one past the last tag is not' 'v1.8.0=shipped ; v1.7.1=shipped ; v1.9.0=' $stStates
$none = @(Get-P20BacklogPlanCards -Plans $planRows -Root '' -Tags $null)
Assert-True 'with no clone nothing is shipped' (@($none | Where-Object { $_.state }).Count -eq 0 -and $none.Count -eq $planRows.Count)
Remove-Item -LiteralPath $gitBase -Recurse -Force -ErrorAction SilentlyContinue
Write-Host ""

$base = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-backlog-" + [System.Guid]::NewGuid().Guid.Substring(0, 8))
New-Item -ItemType Directory -Path $base -Force | Out-Null

try {
    # -- Through the VERB ---------------------------------------------------------
    Write-Host "-- Backlog, typed as a verb ----------------------------" -ForegroundColor Cyan

    $hub = Join-Path $base 'hub'
    $log = Join-Path $base 'log'
    New-Item -ItemType Directory -Path $hub, $log -Force | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $hub 'hub.json'),
        '{ "hub": 1, "spaces": [ { "slug": "home", "name": "Home", "status": "local", "org": "", "promptsFolder": "home" } ] }',
        (New-Object System.Text.UTF8Encoding($false)))
    $prefix = ([System.IO.File]::ReadAllText((Join-Path $pkgRoot 'config.default.json')) | ConvertFrom-Json).commandPrefix
    $preamble = "`$env:PSModulePath = '$pkgRoot'; `$env:PROMPTS_ROOT = '$hub'; `$env:P20_ACTIVE_SPACE = 'home'; `$env:P20_USAGE_LOG_DIR = '$log'; " +
        "Import-Module '$pkgRoot/Prompt20Toolkit/Prompt20Toolkit.psd1' -Force 3>`$null 6>`$null; "

    function Invoke-Verbs {
        param([string]$Commands)
        return (@(Invoke-P20TestHost -NonInteractive -Command ($preamble + $Commands)) | ForEach-Object { "$_" }) -join "`n"
    }
    function Get-HubBytes {
        $map = @{}
        foreach ($f in @(Get-ChildItem $hub -Recurse -File)) { $map[$f.FullName] = [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($f.FullName)) }
        return $map
    }

    $out = Invoke-Verbs ("${prefix}Backlog; 'EMPTY-EXIT=' + `$LASTEXITCODE")
    Assert-True 'an empty backlog/ says so, exit 0' ($out -match 'EMPTY-EXIT=0' -and $out -match 'backlog/ is empty') $out

    # Three waiting cards and one in play; two of them in M2, whose order the
    # in-play card leads.
    $out = Invoke-Verbs ("${prefix}NewPrompt -Title 'Bench reading' -Type Task -Id K7M2 | Out-Null; " +
        "${prefix}NewPrompt -Title 'Write the guide' -Type Bug -Id Q4R9 | Out-Null; " +
        "${prefix}NewPrompt -Title 'Caf$([char]0x00E9) menu' -Type Task -Id P7NX | Out-Null; " +
        "${prefix}NewPrompt -Now -Title 'In play' -Type Task -Id H3RE | Out-Null; " +
        "${prefix}Plan H3RE -Milestone 'M2' | Out-Null; ${prefix}Plan Q4R9 -Milestone 'M2' | Out-Null; ${prefix}Plan K7M2 -Milestone 'M2' | Out-Null; " +
        "${prefix}Tag K7M2 docs | Out-Null; 'SETUP-DONE'")
    Assert-True 'the scratch Space is set up through the verbs' ($out -match 'SETUP-DONE') $out

    $before = Get-HubBytes
    $out = Invoke-Verbs ("${prefix}Backlog; 'ALL-EXIT=' + `$LASTEXITCODE")
    Assert-True 'Backlog exits 0' ($out -match 'ALL-EXIT=0') $out
    Assert-True 'it counts the waiting cards and the one in play apart' ($out -match 'Backlog -- 3 cards waiting, 1 in play') $out
    $lines = @($out -split "`n" | Where-Object { $_ -match '^\s+(\d+\s+)?(in play\s+)?(H3RE|K7M2|Q4R9|P7NX)\s' })
    $order = (@($lines | ForEach-Object { [regex]::Match($_, '(H3RE|K7M2|Q4R9|P7NX)').Value })) -join ','
    Assert-Equal 'the rows: M2 in its order, its card in play in its place, then the card with no release' 'H3RE,Q4R9,K7M2,P7NX' $order
    Assert-True 'the ranks read 1, 2, 3, the card in play marked' ($lines[0] -match '^\s+1\s+in play\s+H3RE' -and $lines[1] -match '^\s+2\s+Q4R9' -and $lines[2] -match '^\s+3\s+K7M2') ($lines -join ' / ')
    Assert-True 'a card with no release has no rank' ($lines[3] -match '^\s+P7NX\s') ($lines -join ' / ')
    Assert-True 'type, release, tags and age are columns' ($lines[2] -match 'Task\s+M2\s+docs\s+0d\s+Bench reading') $lines[2]
    Assert-True 'the column is headed Release' (@($out -split "`n" | Where-Object { $_ -match '^\s+Rank\s+State\s+Id\s+Type\s+Release\s+Tags\s+Age\s+Title' }).Count -eq 1) $out
    Assert-True 'a non-ASCII title reads as UTF-8' ($out.Contains("Caf$([char]0x00E9) menu")) $out
    $after = Get-HubBytes
    $same = ($before.Count -eq $after.Count) -and (@($before.Keys | Where-Object { $after[$_] -cne $before[$_] }).Count -eq 0)
    Assert-True 'reading writes nothing' $same

    $out = Invoke-Verbs ("${prefix}Plan K7M2 -Rank top | Out-Null; ${prefix}Backlog -Milestone m2")
    $lines = @($out -split "`n" | Where-Object { $_ -match '^\s+\d+\s+(in play\s+)?(H3RE|K7M2|Q4R9)\s' })
    Assert-True "after 'Plan K7M2 -Rank top', K7M2 is 1, H3RE 2 and Q4R9 3" ($lines.Count -eq 3 -and $lines[0] -match '^\s+1\s+K7M2' -and $lines[1] -match '^\s+2\s+in play\s+H3RE' -and $lines[2] -match '^\s+3\s+Q4R9') ($lines -join ' / ')
    Assert-True '-Milestone, ignoring case, keeps the release and says the filter' ($out -match "Backlog -- 2 cards waiting, 1 in play -- release 'm2'" -and $out -notmatch 'P7NX') $out

    $out = Invoke-Verbs ("${prefix}Backlog -Tag DOCS; ${prefix}Backlog -Type bug -Milestone M2")
    Assert-True '-Tag matches one of the tags, ignoring case' ($out -match "Backlog -- 1 card waiting -- tag 'DOCS'" -and $out -match 'K7M2') $out
    Assert-True '-Type and -Milestone go together' ($out -match "1 card waiting -- release 'M2', type 'bug'") $out
    $out = Invoke-Verbs ("${prefix}Backlog -Type 'user story'; 'NONE-EXIT=' + `$LASTEXITCODE")
    Assert-True 'a filter nothing matches says so, exit 0' ($out -match "No card in backlog/ matches -- type 'user story'" -and $out -match 'NONE-EXIT=0') $out

    # -AsJson: GET /api/backlog's shape. The Space is local, so the tracker is not
    # asked: the rows come with their state and the reason under tracker.
    $before = Get-HubBytes
    $out = Invoke-Verbs ("${prefix}Backlog -AsJson; 'JSON-EXIT=' + `$LASTEXITCODE")
    Assert-True 'Backlog -AsJson exits 0' ($out -match 'JSON-EXIT=0') $out
    $jsonText = $out.Substring(0, $out.LastIndexOf('JSON-EXIT='))
    $doc = $null
    try { $doc = $jsonText | ConvertFrom-Json } catch { $doc = $null }
    Assert-True '-AsJson prints one JSON object' ($null -ne $doc) $jsonText
    if ($doc) {
        # The route's keys, in its order, less releases, the group line's state words, which the page
        # alone draws (Tests/test_backlog.py holds the route's).
        Assert-Equal "-AsJson's keys are the route's, in its order" 'space,count,rows,issues,severities,tracker,releases_reason' ((@($doc.PSObject.Properties | ForEach-Object { $_.Name })) -join ',')
        Assert-Equal "a row's keys are BacklogRow's, in its order" 'rank,id,title,type,milestone,tags,age,created,file,in_play,number,url,severity,opened,state,release,from_milestone,carried_from,carried_line' ((@($doc.rows[0].PSObject.Properties | ForEach-Object { $_.Name })) -join ',')
        Assert-Equal '-AsJson has the same rows, in order' 'K7M2,H3RE,Q4R9,P7NX' ((@($doc.rows | ForEach-Object { $_.id })) -join ',')
        Assert-Equal "each row carries its card's state" 'Backlog,Active,Backlog,Backlog' ((@($doc.rows | ForEach-Object { $_.state })) -join ',')
        Assert-Equal "each row's release is its card's line" 'M2,M2,M2,' ((@($doc.rows | ForEach-Object { $_.release })) -join ',')
        Assert-True 'every read answered: releases_reason is empty' ($doc.releases_reason -is [string] -and [string]$doc.releases_reason -ceq '') ([string]$doc.releases_reason)
        Assert-True 'a local Space asks no tracker, and says so' ((-not $doc.tracker.ok) -and [string]$doc.tracker.reason -and @($doc.issues).Count -eq 0) ($doc.tracker | ConvertTo-Json -Compress)
        Assert-Equal 'the space is named' 'home' ([string]$doc.space)
        Assert-True "the severities are Triage's labels, in the ceremony's order" (@($doc.severities).Count -gt 0 -and [string]@($doc.severities)[0] -match '1') (($doc.severities) -join ',')
    }
    $after = Get-HubBytes
    $same = ($before.Count -eq $after.Count) -and (@($before.Keys | Where-Object { $after[$_] -cne $before[$_] }).Count -eq 0)
    Assert-True '-AsJson writes nothing' $same

    $out = Invoke-Verbs ("${prefix}Backlog -Help; 'HELP-EXIT=' + `$LASTEXITCODE")
    Assert-True '-Help shows the switches and names Plan -Rank' ($out -match "${prefix}Backlog -Milestone" -and $out -match "${prefix}Plan <id> -Rank" -and $out -match 'HELP-EXIT=0') $out

    # -- A connected GitHub Space with a clone: the carry, typed as a verb -----------------
    Write-Host "-- A card a tag was cut without, typed as a verb -------" -ForegroundColor Cyan
    $gHub = Join-Path $base 'gh-hub'
    $clone = Join-Path $base 'widgets'
    foreach ($d in @("$gHub/widgets/backlog", $clone)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
    [System.IO.File]::WriteAllText((Join-Path $gHub 'hub.json'),
        '{ "hub": 1, "spaces": [ { "slug": "widgets", "name": "Widgets", "status": "active", "org": "https://github.com/acme/widgets", "promptsFolder": "widgets" } ] }',
        (New-Object System.Text.UTF8Encoding($false)))
    foreach ($card in @(
            @('101-shipped-without-it.prompt.md', "# Bug 101: Shipped without it`n`n**Release:** v1.1.0`n`n---`n`n**Created:** 2026-01-01`n"),
            @('102-planned.prompt.md', "# Bug 102: Planned`n`n**Release:** v1.2.0`n`n---`n`n**Created:** 2026-01-02`n"))) {
        [System.IO.File]::WriteAllText((Join-Path $gHub "widgets/backlog/$($card[0])"), $card[1], (New-Object System.Text.UTF8Encoding($false)))
    }
    foreach ($gitArgs in @(
            @('-C', $clone, 'init', '-q'), @('-C', $clone, 'symbolic-ref', 'HEAD', 'refs/heads/main'),
            @('-C', $clone, 'config', 'user.name', 'Backlog Test'), @('-C', $clone, 'config', 'user.email', 'backlog-test@example.com'),
            @('-C', $clone, 'config', 'commit.gpgsign', 'false'), @('-C', $clone, 'config', 'tag.gpgsign', 'false'),
            @('-C', $clone, 'remote', 'add', 'origin', 'https://github.com/acme/widgets.git'),
            @('-C', $clone, 'commit', '-q', '--allow-empty', '-m', 'one'), @('-C', $clone, 'tag', 'v1.0.0'),
            @('-C', $clone, 'commit', '-q', '--allow-empty', '-m', 'two'), @('-C', $clone, 'tag', 'v1.1.0'))) {
        $null = Invoke-P20TestGit @gitArgs
    }
    $gPre = "`$env:PSModulePath = '$pkgRoot'; `$env:PROMPTS_ROOT = '$gHub'; `$env:P20_ACTIVE_SPACE = 'widgets'; `$env:P20_USAGE_LOG_DIR = '$log'; `$env:WS_ROOT = ''; " +
        "function global:gh { `$global:LASTEXITCODE = 1; return '' }; Set-Location -LiteralPath '$clone'; " +
        "Import-Module '$pkgRoot/Prompt20Toolkit/Prompt20Toolkit.psd1' -Force 3>`$null 6>`$null; "
    $gRun = { param([string]$Commands) (@(Invoke-P20TestHost -NonInteractive -Command ($gPre + $Commands)) | ForEach-Object { "$_" }) -join "`n" }
    $out = & $gRun "${prefix}Backlog"
    $carriedLine = @($out -split "`n" | Where-Object { $_ -match '\b101\b' })
    Assert-True 'the table shows the shipped card in the release in progress, the mark beside it' ($carriedLine.Count -eq 1 -and $carriedLine[0] -match 'v1\.2\.0 \(Carried from v1\.1\.0\)') $out
    Assert-True 'the card whose line is the release in progress carries nothing' (@($out -split "`n" | Where-Object { $_ -match '\b102\b' -and $_ -match 'v1\.2\.0' -and $_ -notmatch 'Carried' }).Count -eq 1) $out
    Assert-True 'the carried card has no rank, and leads the release' ($carriedLine[0] -notmatch '^\s+\d+\s+101' -and $out.IndexOf('101') -lt $out.IndexOf('102')) $out
    $out = & $gRun "${prefix}Backlog -Milestone v1.1.0; 'EXIT=' + `$LASTEXITCODE"
    Assert-True '-Milestone of the shipped release no longer returns the carried card' ($out -match 'No card in backlog/ matches' -and $out -notmatch '\b101\b') $out
    $out = & $gRun "${prefix}Backlog -Milestone V1.2.0"
    Assert-True '-Milestone of the release in progress, ignoring case, returns it and its own card' ($out -match 'Backlog -- 2 cards waiting' -and $out -match '\b101\b' -and $out -match '\b102\b') $out
    $out = & $gRun "${prefix}Backlog -AsJson; 'JSON-EXIT=' + `$LASTEXITCODE"
    $jdoc = $null
    try { $jdoc = $out.Substring(0, $out.LastIndexOf('JSON-EXIT=')) | ConvertFrom-Json } catch { $jdoc = $null }
    Assert-True '-AsJson carries the same keys the route does: carried_from and carried_line' ($null -ne $jdoc -and $out -match 'JSON-EXIT=0') $out
    if ($jdoc) {
        $r101 = @($jdoc.rows | Where-Object { $_.id -ceq '101' })[0]
        Assert-True '-AsJson: the carried row is in the release in progress, unranked, with the plan and the mark' ($r101.release -ceq 'v1.2.0' -and $null -eq $r101.rank -and $r101.carried_from -ceq 'v1.1.0' -and $r101.carried_line -ceq 'Carried from v1.1.0' -and $r101.milestone -ceq 'v1.1.0') ($r101 | ConvertTo-Json -Compress)
    }
    $out = & $gRun "Set-Location -LiteralPath '$base'; ${prefix}Backlog"
    Assert-True 'with no clone to read (no tag known) nothing is carried' ($out -match '\b101\b' -and $out -match 'v1\.1\.0' -and $out -notmatch 'Carried from') $out

    # -- A release whose commits could not be read -----------------------------------------
    # A clone that answers for its tags but not for one release's range: v1.2.0's parent commit
    # is missing from the object store, so `rev-list v1.2.0 ^v1.1.0` fails while v1.1.0's own
    # read, and the question of which hashes the clone has, still answer.
    Write-Host "-- A release whose commits could not be read -----------" -ForegroundColor Cyan
    $wHub = Join-Path $base 'walk-hub'
    $wClone = Join-Path $base 'walkers'
    foreach ($d in @("$wHub/walkers/backlog", "$wHub/walkers/archive", $wClone)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
    [System.IO.File]::WriteAllText((Join-Path $wHub 'hub.json'),
        '{ "hub": 1, "spaces": [ { "slug": "walkers", "name": "Walkers", "status": "active", "org": "https://github.com/acme/walkers", "promptsFolder": "walkers" } ] }',
        (New-Object System.Text.UTF8Encoding($false)))
    foreach ($gitArgs in @(
            @('-C', $wClone, 'init', '-q'), @('-C', $wClone, 'symbolic-ref', 'HEAD', 'refs/heads/main'),
            @('-C', $wClone, 'config', 'user.name', 'Backlog Test'), @('-C', $wClone, 'config', 'user.email', 'backlog-test@example.com'),
            @('-C', $wClone, 'config', 'commit.gpgsign', 'false'), @('-C', $wClone, 'config', 'tag.gpgsign', 'false'),
            @('-C', $wClone, 'remote', 'add', 'origin', 'https://github.com/acme/walkers.git'),
            @('-C', $wClone, 'commit', '-q', '--allow-empty', '-m', 'one'), @('-C', $wClone, 'tag', 'v1.1.0'),
            @('-C', $wClone, 'commit', '-q', '--allow-empty', '-m', 'two'),
            @('-C', $wClone, 'commit', '-q', '--allow-empty', '-m', 'three'), @('-C', $wClone, 'tag', 'v1.2.0'))) {
        $null = Invoke-P20TestGit @gitArgs
    }
    $wFull = @{}
    foreach ($pair in @(@('one', 'v1.1.0'), @('two', 'v1.2.0~1'), @('three', 'v1.2.0'))) { $wFull[$pair[0]] = ([string](Invoke-P20TestGit '-C' $wClone 'rev-parse' $pair[1]).Out[0]).Trim() }
    $wShort = @{}
    foreach ($k in $wFull.Keys) { $wShort[$k] = $wFull[$k].Substring(0, 7) }
    $lostObject = Join-Path $wClone (".git/objects/{0}/{1}" -f $wFull.two.Substring(0, 2), $wFull.two.Substring(2))
    Remove-Item -LiteralPath $lostObject -Force
    foreach ($card in @(
            @('archive/201-shipped-early.prompt.md', "# Bug 201: Shipped early`n`n**Release:** v1.0.0`n`n- $($wShort.one) the fix`n`n---`n`n**Created:** 2026-01-01`n"),
            @('archive/202-in-the-lost-range.prompt.md', "# Bug 202: In the lost range`n`n**Release:** v1.2.0`n`n- $($wShort.three) the fix`n`n---`n`n**Created:** 2026-01-02`n"),
            @('backlog/203-waiting.prompt.md', "# Bug 203: Waiting`n`n**Release:** v1.3.0`n`n---`n`n**Created:** 2026-01-03`n"))) {
        [System.IO.File]::WriteAllText((Join-Path $wHub "walkers/$($card[0])"), $card[1], (New-Object System.Text.UTF8Encoding($false)))
    }
    $wTags = Read-P20BacklogTags -Root $wClone
    Assert-True 'a clone with a lost parent commit still answers for its release tags' (@($wTags).Count -eq 2) (@($wTags | ForEach-Object { $_.tag }) -join ',')
    $wPlans = @(
        @{ release = 'v1.0.0'; squash = @(); bullets = @($wShort.one) },
        @{ release = 'v1.2.0'; squash = @(); bullets = @($wShort.three) }
    )
    $wCards = @(Get-P20BacklogPlanCards -Plans $wPlans -Root $wClone -Tags $wTags)
    $wantWalkWords = ([string](Get-P20Consts).rituals.releaseWalkFailed).Replace('{tags}', 'v1.2.0')
    $wSay = (Get-P20BacklogShipRead -Plans $wPlans -Root $wClone -Tags $wTags).reason
    Assert-True 'the expected sentence exists and names v1.2.0 (a missing or renamed key fails here)' ($wantWalkWords.StartsWith('The commits of v1.2.0 ') -and $wantWalkWords.Length -gt 40) $wantWalkWords
    Assert-True 'the read says which release could not be read, by consts.json''s words' ($wSay -ceq ([string](Get-P20Consts).rituals.releaseWalkFailed).Replace('{tags}', 'v1.2.0')) $wSay
    Assert-True 'a read that answered says nothing' ([string](Get-P20BacklogShipRead -Plans $wPlans -Root $wClone -Tags @($wTags | Where-Object { $_.tag -ceq 'v1.1.0' })).reason -ceq '')
    Assert-Equal 'the release whose range was read still holds its card; the one whose range failed holds nothing known, so its card is not shipped' 'v1.0.0=shipped ; v1.2.0=' ((@($wCards | ForEach-Object { "$($_.release)=$($_.state)" })) -join ' ; ')
    $wPre = "`$env:PSModulePath = '$pkgRoot'; `$env:PROMPTS_ROOT = '$wHub'; `$env:P20_ACTIVE_SPACE = 'walkers'; `$env:P20_USAGE_LOG_DIR = '$log'; `$env:WS_ROOT = ''; " +
        "function global:gh { `$global:LASTEXITCODE = 1; return '' }; Set-Location -LiteralPath '$wClone'; " +
        "Import-Module '$pkgRoot/Prompt20Toolkit/Prompt20Toolkit.psd1' -Force 3>`$null 6>`$null; "
    $wRun = { param([string]$Commands) (@(Invoke-P20TestHost -NonInteractive -Command ($wPre + $Commands)) | ForEach-Object { "$_" }) -join "`n" }
    $out = & $wRun "${prefix}Backlog; 'WALK-EXIT=' + `$LASTEXITCODE"
    Assert-True 'the table lists the waiting card, exit 0' ($out -match 'WALK-EXIT=0' -and $out -match '\b203\b') $out
    $wantWalk = $wantWalkWords
    Assert-True 'the table says which release could not be read, once, under the table, as consts.json words it' (([regex]::Matches($out, [regex]::Escape($wantWalk))).Count -eq 1 -and $out.IndexOf($wantWalk) -gt $out.IndexOf('203')) $out
    Assert-True 'and the release that was read is not named' ($out -notmatch 'commits of v1\.1\.0') $out
    $out = & $wRun "${prefix}Backlog -AsJson; 'WALK-JSON-EXIT=' + `$LASTEXITCODE"
    $wDoc = $null
    try { $wDoc = $out.Substring(0, $out.LastIndexOf('WALK-JSON-EXIT=')) | ConvertFrom-Json } catch { $wDoc = $null }
    Assert-True '-AsJson prints one object, exit 0' ($null -ne $wDoc -and $out -match 'WALK-JSON-EXIT=0') $out
    if ($wDoc) {
        Assert-True '-AsJson says it in releases_reason, the route''s key, last' ([string]$wDoc.releases_reason -ceq $wantWalk -and @($wDoc.PSObject.Properties)[-1].Name -ceq 'releases_reason') (@($wDoc.PSObject.Properties | ForEach-Object { $_.Name }) -join ',')
    }

    # -- A card kept as .md: the release in progress, as Releases reads it ----------------
    Write-Host "-- A card kept as .md; a .txt or a .notes.md file is no card ----------------" -ForegroundColor Cyan
    $tHub = Join-Path $base 'txt-hub'
    foreach ($d in @("$tHub/widgets/backlog", "$tHub/widgets/current")) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
    Copy-Item -LiteralPath (Join-Path $gHub 'hub.json') -Destination (Join-Path $tHub 'hub.json')
    foreach ($card in @(
            @('backlog/101-shipped-without-it.prompt.md', "# Bug 101: Shipped without it`n`n**Release:** v1.1.0`n`n---`n`n**Created:** 2026-01-01`n"),
            @('current/102-kept.md', "# Bug 102: Kept as text`n`n**Release:** v1.2.0`n`n---`n`n**Created:** 2026-01-02`n"),
            @('current/104-run1-009f8b85.txt', "# Bug 104: A saved log`n`n**Release:** v1.8.0`n`n---`n`n**Created:** 2026-01-03`n"),
            @('backlog/299-presenter-notes.notes.md', "# Bug 299: A note`n`n**Release:** v1.7.0`n`n---`n`n**Created:** 2026-01-03`n"),
            @('current/.103-hidden.md', "# Bug 103: Hidden`n`n**Release:** v1.9.0`n`n---`n`n**Created:** 2026-01-03`n"))) {
        [System.IO.File]::WriteAllText((Join-Path $tHub "widgets/$($card[0])"), $card[1], (New-Object System.Text.UTF8Encoding($false)))
    }
    $tRun = { param([string]$Commands) (@(Invoke-P20TestHost -NonInteractive -Command (($gPre -replace [regex]::Escape("'$gHub'"), "'$tHub'") + $Commands)) | ForEach-Object { "$_" }) -join "`n" }
    $out = & $tRun "${prefix}Backlog"
    $keptLine = @($out -split "`n" | Where-Object { $_ -match '\b101\b' })
    # 102 names v1.2.0 as `.md`, so v1.2.0 is the release in progress, as Releases reads it.
    Assert-True 'a card kept as .md names the release in progress, and the waiting card is carried into it' ($keptLine.Count -eq 1 -and $keptLine[0] -match 'v1\.2\.0 \(Carried from v1\.1\.0\)') $out
    Assert-True 'the card kept as .md is a row of the release in progress, marked in play' (@($out -split "`n" | Where-Object { $_ -match '\b102\b' -and $_ -match 'Kept as text' }).Count -eq 1) $out
    Assert-True 'a .txt log and a .notes.md note carrying an id are no cards to the Backlog, whatever their release line' ($out -notmatch 'v1\.8\.0' -and $out -notmatch 'v1\.7\.0' -and $out -notmatch '\b104\b' -and $out -notmatch '\b299\b') $out
    Assert-True 'a dot-file is no card to the Backlog, whatever its release line' ($out -notmatch 'v1\.9\.0' -and $out -notmatch '\b103\b') $out

    # -- On an Azure DevOps Space ---------------------------------------------------
    Write-Host "-- On an Azure DevOps Space it refuses ----------------" -ForegroundColor Cyan
    $aHub = Join-Path $base 'ado-hub'
    New-Item -ItemType Directory -Path $aHub -Force | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $aHub 'hub.json'),
        '{ "hub": 1, "spaces": [ { "slug": "acme", "name": "Acme", "status": "local", "org": "https://dev.azure.com/acme", "promptsFolder": "acme" } ] }',
        (New-Object System.Text.UTF8Encoding($false)))
    $aPre = "`$env:PSModulePath = '$pkgRoot'; `$env:PROMPTS_ROOT = '$aHub'; `$env:P20_ACTIVE_SPACE = 'acme'; `$env:P20_USAGE_LOG_DIR = '$log'; " +
        "Import-Module '$pkgRoot/Prompt20Toolkit/Prompt20Toolkit.psd1' -Force 3>`$null 6>`$null; "
    $out = (@(Invoke-P20TestHost -NonInteractive -Command ($aPre + "${prefix}Backlog; 'ADO-EXIT=' + `$LASTEXITCODE")) | ForEach-Object { "$_" }) -join "`n"
    Assert-True "'Backlog' refuses on an Azure DevOps Space, exit 2, naming MyWork" ($out -match 'ADO-EXIT=2' -and $out -match "backlog is in Azure DevOps" -and $out -match [regex]::Escape("${prefix}MyWork")) $out
    Assert-True 'and says it once' (([regex]::Matches($out, 'Error:')).Count -eq 1) $out
}
catch {
    Assert-True 'the cases ran to the end without a terminating error' $false $_.Exception.Message
}
finally {
    Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host ""
Write-Host "=======================================================" -ForegroundColor Cyan
$total = $script:passed + $script:failed
Write-Host "  Results: $($script:passed)/$total passed" -ForegroundColor $(if ($script:failed -eq 0) { 'Green' } else { 'Red' })
if ($script:errors.Count -gt 0) {
    Write-Host ""
    Write-Host "  Failures:" -ForegroundColor Red
    foreach ($e in $script:errors) { Write-Host $e -ForegroundColor Red }
}
Write-Host "=======================================================" -ForegroundColor Cyan
Write-Host ""

if ($script:failed -gt 0) { exit 1 }
exit 0
