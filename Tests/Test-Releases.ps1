<#
.SYNOPSIS
    Releases -- which release each card shipped in, read from git (Team Agile).
.DESCRIPTION
    Holds Scripts/Read-Releases.ps1's rule and the Releases verb, typed in a
    fresh shell (AGENTS.md: a suite that runs a script directly does not test
    the verb).

    1. The rule       what a release tag is (v<major>.<minor>.<patch>, no
                      prerelease), tags ordered by version not by name, which
                      hash stands for a card (the squash bullet Land writes
                      first, the last one the clone has; else the last other
                      bullet the clone has), the squash bullet's one writer
                      and reader agreeing, and the fill: shipped in is the
                      earliest release holding the hash, a tag's cards are the
                      cards it shipped first, a card with no commit bullet
                      reads No commit, one whose commits the clone lacks
                      reads Its commits are not in this clone, and neither
                      is ever dropped.
    2. Typed          a scratch package and hub, and a scratch clone built
                      through Invoke-P20TestGit with a lightweight tag, an
                      annotated tag, an -rc tag and a tag that is no release:
                      the text and -AsJson; a squash bullet whose hash the
                      clone lacks falling to the card's other bullet; a hash
                      the clone lacks; a card with no commit; FETCH_HEAD absent
                      (never fetched) and present (its time); -Card by id, a
                      card's rounds, and a partial id refused exit 2; a Space
                      with no clone here naming spaceCheckouts.<slug>.path, an
                      Azure DevOps Space, a clone with no release tags -- each
                      a sentence and exit 0; an undeclared -Space exit 2;
                      Team Agile off means no verb; nothing written to the hub
                      or the clone, and no fetch.
#>
param([switch]$Help)
$ErrorActionPreference = 'Stop'
$pkgRoot = Split-Path $PSScriptRoot -Parent
$script:passed = 0
$script:failed = 0

if ($Help) {
    Write-Host "Test-Releases.ps1 -- the Releases read's rule over a table, and the verb typed in a fresh shell against a scratch clone and hub."
    return
}

function Assert-True($label, $cond, $detail = '') {
    if ($cond) { $script:passed++; Write-Host "  PASS  $label" -ForegroundColor Green }
    else { $script:failed++; Write-Host "  FAIL  $label$(if ($detail) { " -- $($detail.ToString().Trim())" })" -ForegroundColor Red }
}

. (Join-Path $PSScriptRoot 'Get-TestHost.ps1')
. (Join-Path $pkgRoot 'Scripts/Invoke-TrackerRead.ps1')
. (Join-Path $pkgRoot 'Scripts/Read-Releases.ps1')

Write-Host ""
Write-Host "  Releases -- what shipped, read from git" -ForegroundColor Cyan
Write-Host "  ---------------------------------------" -ForegroundColor DarkGray

# -- 1. The rule ---------------------------------------------------------------------
Write-Host "-- the rule -------------------------------------------------" -ForegroundColor Cyan
foreach ($row in @(
        @('v1.7.0', $true), @('v0.0.1', $true), @('v10.20.30', $true),
        @('v1.7.0-rc.1', $false), @('v1.7.0-rc1', $false), @('1.7.0', $false), @('v1.7', $false),
        @('V1.7.0', $false), @('v01.7.0', $false), @('v1.7.0.1', $false), @('nightly', $false), @('', $false))) {
    Assert-True "a release tag: '$($row[0])' is $(if ($row[1]) { '' } else { 'not ' })one" ((Test-P20ReleaseTag $row[0]) -eq $row[1])
}
$refs = @("v1.9.0`t2026-11-27", "v1.10.0`t2026-11-30", "v1.10.0-rc.1`t2026-11-29", "nightly`t2026-12-01", "v1.2.0`t2026-10-22")
$ordered = @(ConvertFrom-P20TagRefs -Lines $refs)
Assert-True 'tags: release tags only, newest VERSION first (v1.10.0 above v1.9.0)' ((@($ordered | ForEach-Object { $_.tag }) -join ',') -ceq 'v1.10.0,v1.9.0,v1.2.0') (@($ordered | ForEach-Object { $_.tag }) -join ',')
Assert-True 'tags: each carries its day' ([string]$ordered[0].date -ceq '2026-11-30')

$bullet = Format-P20SquashBullet -Hash 'c84c6e3' -Number '175' -Base 'main' -Day '2026-10-30'
Assert-True 'the squash bullet: Land''s shape, written in one place' ($bullet -ceq '- c84c6e3 #175 squash-merged to main 2026-10-30') $bullet
$card = "# Task 9: x`n`n## Git`nCommits:`n- 1111111 branch work`n$bullet`n- 2222222 a fix after`n- 3333333 #176 squash-merged to main 2026-11-02 (the second half)`n"
Assert-True 'its reader finds what the writer wrote, a note after the day too, in card order' ((@(Get-P20CardSquashHashes -Content $card) -join ',') -ceq 'c84c6e3,3333333') (@(Get-P20CardSquashHashes -Content $card) -join ',')
Assert-True 'a plain bullet is not a squash bullet' (@(Get-P20CardSquashHashes -Content "- 1111111 squash-merged to main`n- 2222222 #12 merged to main 2026-01-01`n").Count -eq 0)

foreach ($row in @(@('v1.7.0', '1.7.0'), @('v2147483647.0.0', '2147483647.0.0'), @('v3000000000.0.0', ''), @('v1.99999999999.0', ''))) {
    $v = Get-P20ReleaseVersion $row[0]
    Assert-True "a version: '$($row[0])' reads $(if ($row[1]) { $row[1] } else { 'as none, never an overflow' })" ("$v" -ceq $row[1]) "$v"
}
$big = @(ConvertFrom-P20TagRefs -Lines @("v3000000000.0.0`t2026-12-01", "v1.0.0`t2026-01-01"))
Assert-True 'tags: one whose version does not fit is skipped, the rest kept' ((@($big | ForEach-Object { $_.tag }) -join ',') -ceq 'v1.0.0')

# Each hash's earliest release, as Read-P20ReleaseFirstIn maps it.
$tagRows = @(ConvertFrom-P20TagRefs -Lines @("v1.0.0`t2026-01-01", "v1.1.0`t2026-02-01", "v2.0.0`t2026-03-01"))
$firstIn = @{ 'aaa1' = 'v1.0.0'; 'bbb2' = 'v1.1.0'; 'ccc3' = 'v2.0.0'; 'c84c6e3bbbb' = 'v1.0.0' }
$known = @{ '1111111' = '1111111aaaa'; 'c84c6e3' = 'c84c6e3bbbb'; '2222222' = '2222222cccc'; 'aaa1' = 'aaa1'; 'bbb2' = 'bbb2'; 'ccc3' = 'ccc3'; 'ddd4' = 'ddd4' }
foreach ($row in @(
        # label, squash, bullets, hash, source, tag
        @('the squash bullet first, though a bullet is in a later release (3333333 is not here)', @('c84c6e3', '3333333'), @('ccc3'), 'c84c6e3', 'squash', 'v1.0.0'),
        @('two squash bullets: the later release of the two', @('ccc3', 'aaa1'), @(), 'ccc3', 'squash', 'v2.0.0'),
        @('no squash bullet here: the LATEST release among the bullets, not the last bullet', @('3333333'), @('bbb2', 'aaa1'), 'bbb2', 'bullet', 'v1.1.0'),
        @('one bullet in no release: the card is in none', @(), @('aaa1', 'ddd4', 'bbb2'), 'ddd4', 'bullet', ''),
        @('a hash the clone lacks is skipped', @(), @('aaa1', '4444444'), 'aaa1', 'bullet', 'v1.0.0'),
        @('none the clone has is none', @(), @('4444444'), '', '', ''))) {
    $pick = Get-P20CardRelease -Squash $row[1] -Bullets $row[2] -Known $known -FirstIn $firstIn -Tags $tagRows
    Assert-True "which release: $($row[0])" ($pick.hash -ceq $row[3] -and $pick.source -ceq $row[4] -and $pick.tag -ceq $row[5]) "$($pick.hash) $($pick.source) $($pick.tag)"
}

$fillCards = @(
    @{ id = '2'; file = 'Task2-b.prompt.md'; title = 'B'; folder = 'archive'; squash = @(); bullets = @('bbb2') },
    @{ id = '1'; file = 'Task1-a.prompt.md'; title = 'A'; folder = 'archive'; squash = @(); bullets = @('aaa1') },
    @{ id = '3'; file = 'Task3-c.prompt.md'; title = 'C'; folder = 'current'; squash = @(); bullets = @('ddd4') },
    @{ id = '4'; file = 'Task4-d.prompt.md'; title = 'D'; folder = 'current'; squash = @(); bullets = @() },
    @{ id = '5'; file = 'Task5-e.prompt.md'; title = 'E'; folder = 'archive'; squash = @('eee5'); bullets = @('fff6') },
    # A fresh card NewPrompt put in current/ under an archived round's name: two cards.
    @{ id = '1'; file = 'Task1-a.prompt.md'; title = 'A again'; folder = 'current'; squash = @(); bullets = @() }
)
$fillKnown = @{ 'aaa1' = 'aaa1'; 'bbb2' = 'bbb2'; 'ddd4' = 'ddd4' }
$fill = Invoke-P20ReleasesFill -Cards $fillCards -Tags $tagRows -FirstIn $firstIn -Known $fillKnown
$fillTags = @($fill.tags | ForEach-Object { "$($_.tag):" + (@($_.cards | ForEach-Object { $_.id }) -join '+') })
Assert-True 'the fill: each tag its own cards, newest first, a tag with none kept' (($fillTags -join ' ') -ceq 'v2.0.0: v1.1.0:2 v1.0.0:1') ($fillTags -join ' ')
$fillStates = @($fill.cards | ForEach-Object { "$($_.id)=$($_.state)/$($_.shippedIn)/$($_.line)" })
$sameName = @($fill.cards | Where-Object { $_.file -eq 'Task1-a.prompt.md' } | ForEach-Object { "$($_.folder)=$($_.state)/$($_.shippedIn)" })
Assert-True 'the fill: a fresh current/ card beside an archived one of its name -- both kept, each its own state' (($sameName -join ' ') -ceq 'archive=shipped/v1.0.0 current=noCommit/') ($sameName -join ' ')
$v100 = @($fill.tags | Where-Object { $_.tag -eq 'v1.0.0' })[0]
Assert-True 'the fill: the release keeps the archived round, by its folder' ((@($v100.cards | ForEach-Object { "$($_.folder)/$($_.file)" }) -join ',') -ceq 'archive/Task1-a.prompt.md') (@($v100.cards | ForEach-Object { "$($_.folder)/$($_.file)" }) -join ',')
Assert-True 'the fill: every card kept, in file order, with its state and line' (($fillStates -join ' | ') -ceq '1=shipped/v1.0.0/Shipped in v1.0.0 | 1=noCommit//No commit | 2=shipped/v1.1.0/Shipped in v1.1.0 | 3=unreleased//Not in a release yet | 4=noCommit//No commit | 5=notInClone//Its commits are not in this clone') ($fillStates -join ' | ')

# -- 2. Typed ------------------------------------------------------------------------
$scratch = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-releases-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
$pkg = Join-Path $scratch 'pkg'
$hub = Join-Path $scratch 'hub'
$logDir = Join-Path $scratch 'log'
$clone = Join-Path $scratch 'widgets'
$plain = Join-Path $scratch 'plain'
$utf8 = New-Object System.Text.UTF8Encoding($false)

function New-Clone {
    param([string]$Path, [string]$Origin)
    New-Item -ItemType Directory -Path $Path -Force | Out-Null
    foreach ($gitArgs in @(
            @('-C', $Path, 'init', '-q'),
            @('-C', $Path, 'symbolic-ref', 'HEAD', 'refs/heads/main'),
            @('-C', $Path, 'config', 'user.name', 'Release Test'),
            @('-C', $Path, 'config', 'user.email', 'release-test@example.com'),
            @('-C', $Path, 'config', 'core.autocrlf', 'false'),
            @('-C', $Path, 'config', 'commit.gpgsign', 'false'),
            @('-C', $Path, 'config', 'tag.gpgsign', 'false'),
            @('-C', $Path, 'remote', 'add', 'origin', $Origin))) {
        $null = Invoke-P20TestGit @gitArgs
    }
}

function Add-Commit {
    # One commit on the clone's branch; returns its 7-character hash.
    param([string]$Path, [string]$Name)
    [System.IO.File]::WriteAllText((Join-Path $Path "$Name.txt"), "$Name`n", $utf8)
    $null = Invoke-P20TestGit '-C' $Path 'add' '-A'
    $null = Invoke-P20TestGit '-C' $Path 'commit' '-q' '-m' $Name
    return ([string](Invoke-P20TestGit '-C' $Path 'rev-parse' '--short=7' 'HEAD').Out[0]).Trim()
}

function New-Card {
    param([string]$Space, [string]$Folder, [string]$FileName, [string]$Heading, [string[]]$Bullets = @())
    $dir = Join-Path $hub "$Space/$Folder"
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $text = "# $Heading`n`n## Git`nCommits:`n" + (@($Bullets | ForEach-Object { "$_`n" }) -join '') + "`n---`n`n**Created:** 2026-10-01`n"
    [System.IO.File]::WriteAllText((Join-Path $dir $FileName), $text, $utf8)
}

function Get-Snapshot {
    # Every file under the hub and the clones' .git: name, size and last write.
    param([string[]]$Roots)
    $rows = @()
    foreach ($r in $Roots) {
        $rows += @(Get-ChildItem -LiteralPath $r -Recurse -Force -File | ForEach-Object { $_.FullName + '|' + $_.Length + '|' + $_.LastWriteTimeUtc.Ticks })
    }
    return ((@($rows | Sort-Object)) -join "`n")
}

function Invoke-Verb {
    # A fresh shell per call: the package's own manifest and nothing else, gh
    # replaced so the import's tier probe asks nothing, the scratch folder as
    # the folder it stands in (so no clone is found by accident).
    param([string]$Snippet, [bool]$On = $true)
    $features = '{}'
    if ($On) { $features = '{ "solitaireAgile": true }' }
    $local = "{ `"promptsRoot`": `"$($hub -replace '\\', '/')`", `"activeSpace`": `"widgets`", `"quietStart`": true, `"features`": $features, " +
    "`"spaceCheckouts`": { `"widgets`": { `"path`": `"$($clone -replace '\\', '/')`" }, `"plain`": { `"path`": `"$($plain -replace '\\', '/')`" } } }"
    [System.IO.File]::WriteAllText((Join-Path $pkg 'config.local.json'), $local, $utf8)
    $q = { param($p) $p -replace "'", "''" }
    $body = @"
`$env:PSModulePath = '$(& $q $pkg)'
`$env:PROMPTS_ROOT = ''
`$env:WS_ROOT = ''
`$env:P20_USAGE_LOG_DIR = '$(& $q $logDir)'
Get-ChildItem Env: | Where-Object { `$_.Name -like 'TEAMS_WEBHOOK_*' } | ForEach-Object { Remove-Item "Env:\`$(`$_.Name)" -ErrorAction SilentlyContinue }
function global:gh { `$global:LASTEXITCODE = 1; return '' }
Set-Location -LiteralPath '$(& $q $scratch)'
Import-Module '$(& $q $pkg)/Prompt20Toolkit/Prompt20Toolkit.psd1' -Force 3>`$null 6>`$null
'<<<'
$Snippet
'>>>'
'EXIT=' + `$LASTEXITCODE
"@
    $runner = Join-Path $scratch ("run-" + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.ps1')
    [System.IO.File]::WriteAllText($runner, $body, $utf8)
    $out = (Invoke-P20TestHost -NonInteractive -File $runner | ForEach-Object { "$_" }) -join "`n"
    $inner = ''
    $m = [regex]::Match($out, '(?s)<<<\n(.*?)\n?>>>')
    if ($m.Success) { $inner = $m.Groups[1].Value }
    $code = ''
    $mc = [regex]::Match($out, 'EXIT=(\d*)')
    if ($mc.Success) { $code = $mc.Groups[1].Value }
    return [pscustomobject]@{ All = $out; Inner = $inner; Exit = $code }
}

function ConvertFrom-RunJson($Run) {
    $start = $Run.Inner.IndexOf('{')
    if ($start -lt 0) { return $null }
    try { return ($Run.Inner.Substring($start) | ConvertFrom-Json) } catch { return $null }
}

try {
    Write-Host "-- typed in a fresh shell ------------------------------------" -ForegroundColor Cyan
    New-Item -ItemType Directory -Path $pkg, $logDir, $hub -Force | Out-Null
    foreach ($item in @('utilities.psm1', 'config.default.json', 'consts.json')) { Copy-Item (Join-Path $pkgRoot $item) $pkg -Force }
    foreach ($folder in @('Scripts', 'Config', 'Prompt20Toolkit', 'templates')) { Copy-Item (Join-Path $pkgRoot $folder) $pkg -Recurse -Force }
    [System.IO.File]::WriteAllText((Join-Path $hub 'hub.json'), @'
{
  "hub": 1,
  "spaces": [
    { "slug": "widgets", "name": "Widgets", "status": "active", "promptsFolder": "widgets", "org": "https://github.com/acme/widgets", "howIWork": "agents" },
    { "slug": "plain", "name": "Plain", "status": "active", "promptsFolder": "plain", "org": "https://github.com/acme/plain" },
    { "slug": "gadgets", "name": "Gadgets", "status": "active", "promptsFolder": "gadgets", "org": "https://github.com/acme/gadgets" },
    { "slug": "board", "name": "Board", "status": "active", "promptsFolder": "board", "org": "https://dev.azure.com/acme-org" }
  ]
}
'@, $utf8)

    # The clone: a lightweight release tag, an -rc tag, an annotated release tag,
    # a commit no release holds, and a tag that is no release.
    New-Clone -Path $clone -Origin 'https://github.com/acme/widgets.git'
    $c1 = Add-Commit $clone 'one'
    $null = Invoke-P20TestGit '-C' $clone 'tag' 'v1.0.0'
    $c2 = Add-Commit $clone 'two'
    $null = Invoke-P20TestGit '-C' $clone 'tag' 'v1.1.0-rc.1'
    $c3 = Add-Commit $clone 'three'
    $null = Invoke-P20TestGit '-C' $clone 'tag' '-a' 'v1.1.0' '-m' 'Release 1.1.0'
    $c4 = Add-Commit $clone 'four'
    $null = Invoke-P20TestGit '-C' $clone 'tag' 'nightly'
    Assert-True 'the scratch clone has its four commits' (@($c1, $c2, $c3, $c4 | Where-Object { $_ -match '^[0-9a-f]{7}$' }).Count -eq 4) "$c1 $c2 $c3 $c4"

    New-Clone -Path $plain -Origin 'https://github.com/acme/plain.git'
    $p1 = Add-Commit $plain 'only'

    New-Card 'widgets' 'archive' 'Task101-the-first.prompt.md' 'Task 101: The first' @("- $c1 the first")
    New-Card 'widgets' 'archive' 'K7M2-landed.prompt.md' 'Task K7M2: Landed by Land' @('- deadbee branch work, gone with the branch', (Format-P20SquashBullet -Hash $c3 -Number '7' -Base 'main' -Day '2026-11-01'))
    New-Card 'widgets' 'archive' 'K7M2-landed-r1.prompt.md' 'Task K7M2: Landed again' @("- $c4 the second round")
    New-Card 'widgets' 'current' '102-behind-the-rc.prompt.md' 'Bug 102: Behind the rc tag' @("- $c2 under the rc")
    New-Card 'widgets' 'current' 'P4Q7-not-yet.prompt.md' 'Task P4Q7: Not tagged yet' @("- $c4 after the last tag")
    New-Card 'widgets' 'current' 'Task103-no-commit.prompt.md' 'Task 103: A card with no commit' @()
    New-Card 'widgets' 'archive' '104-gone.prompt.md' 'Bug 104: Its hash is not here' @('- abcdef0 never in this clone')
    New-Card 'widgets' 'archive' 'Task105-two-commits.prompt.md' 'Task 105: Work across two releases' @("- $c1 the start", "- $c3 the end")
    New-Card 'widgets' 'archive' 'Task106-squash-not-here.prompt.md' 'Task 106: Its squash hash is not here' @("- $c2 the branch", '- 0000000 #9 squash-merged to main 2026-11-01')
    New-Card 'widgets' 'archive' 'Task107-older-last.prompt.md' 'Task 107: An older hash written last' @("- $c3 the end", "- $c1 the start, noted again below")
    New-Card 'widgets' 'current' 'Task101-the-first.prompt.md' 'Task 101: The first, worked again' @()
    New-Card 'plain' 'current' 'Task201-plain.prompt.md' 'Task 201: In a clone with no tags' @("- $p1 the only commit")
    [System.IO.File]::WriteAllText((Join-Path $hub 'widgets/archive/2026-10-02-PR42.prompt.md'), "# PR 42 comments`n- $c1 not a card`n", $utf8)

    $before = Get-Snapshot @($hub, (Join-Path $clone '.git'), (Join-Path $plain '.git'))

    # -- The text -----------------------------------------------------------------
    $r = Invoke-Verb 'tkReleases'
    Assert-True 'Releases: exit 0' ($r.Exit -eq '0') $r.All
    Assert-True 'the title names the Space' ($r.Inner -match '(?m)^Releases -- widgets$') $r.Inner
    Assert-True 'it says where it read and that nothing is fetched' ($r.Inner -match 'the clone of acme/widgets on this machine\. Nothing is fetched\.') $r.Inner
    Assert-True 'FETCH_HEAD absent: the tags may be behind, and the clone never fetched' ($r.Inner -match 'may be behind the remote: never fetched\.') $r.Inner
    Assert-True 'releases newest first; the rc and the tag that is no release are not releases' ($r.Inner -match '(?s)\nv1\.1\.0  \d{4}-\d{2}-\d{2}  5 cards\n.*\nv1\.0\.0  \d{4}-\d{2}-\d{2}  1 card\n' -and $r.Inner -notmatch 'rc\.1' -and $r.Inner -notmatch 'nightly') $r.Inner
    Assert-True 'v1.1.0 lists the cards it shipped first, the card behind the rc among them' ($r.Inner -match '(?s)v1\.1\.0 .*  102  Behind the rc tag.*  K7M2  Landed by Land.*  105  Work across two releases.*  106  Its squash hash is not here.*v1\.0\.0') $r.Inner
    Assert-True 'v1.0.0 lists the first card' ($r.Inner -match '(?s)v1\.0\.0  [^\n]*\n  101  The first') $r.Inner
    Assert-True 'cards no release holds yet are listed, never dropped' ($r.Inner -match '(?s)Not in a release yet  2 cards\n  K7M2  Landed again\n  P4Q7  Not tagged yet') $r.Inner
    Assert-True 'cards whose commits the clone does not have are their own group, listed, never dropped' ($r.Inner -match '(?s)Commits not in this clone  1 card\n  104  Its hash is not here\n') $r.Inner
    Assert-True 'a card with no commit bullet at all reads No commit, and only it' ($r.Inner -match '(?s)No commit  2 cards\n  101  The first, worked again\n  103  A card with no commit' -and $r.Inner -notmatch '(?s)No commit[^\n]*\n(  [^\n]*\n)*  104 ') $r.Inner
    Assert-True 'a dated PR record is not a card' ($r.Inner -notmatch 'PR 42') $r.Inner

    # -- The JSON the route serves ----------------------------------------------
    $r = Invoke-Verb 'tkReleases -AsJson'
    $j = ConvertFrom-RunJson $r
    Assert-True '-AsJson: exit 0 and one JSON object' ($r.Exit -eq '0' -and $null -ne $j) $r.All
    if ($j) {
        Assert-True '-AsJson: ok, the repository and the clone it read' ($j.ok -eq $true -and $j.repo -ceq 'acme/widgets' -and $j.checkoutSource -ceq 'configured' -and $j.checkout) $r.Inner
        Assert-True '-AsJson: fetchedAt is null where the clone never fetched' ($null -eq $j.fetchedAt)
        Assert-True '-AsJson: the release tags, newest version first' ((@($j.tags | ForEach-Object { $_.tag }) -join ',') -ceq 'v1.1.0,v1.0.0')
        $byFile = @{}
        foreach ($c in @($j.cards)) { $byFile[[string]$c.folder + '/' + [string]$c.file] = $c }
        Assert-True '-AsJson: every card of current/ and archive/, nothing else' ($byFile.Count -eq 11) (@($byFile.Keys) -join ', ')
        $expect = @(
            @('archive/Task101-the-first.prompt.md', 'shipped', 'v1.0.0', $c1, 'bullet', 'Shipped in v1.0.0'),
            @('archive/K7M2-landed.prompt.md', 'shipped', 'v1.1.0', $c3, 'squash', 'Shipped in v1.1.0'),
            @('archive/K7M2-landed-r1.prompt.md', 'unreleased', $null, $c4, 'bullet', 'Not in a release yet'),
            @('current/102-behind-the-rc.prompt.md', 'shipped', 'v1.1.0', $c2, 'bullet', 'Shipped in v1.1.0'),
            @('current/P4Q7-not-yet.prompt.md', 'unreleased', $null, $c4, 'bullet', 'Not in a release yet'),
            @('current/Task103-no-commit.prompt.md', 'noCommit', $null, $null, $null, 'No commit'),
            @('archive/104-gone.prompt.md', 'notInClone', $null, $null, $null, 'Its commits are not in this clone'),
            @('archive/Task105-two-commits.prompt.md', 'shipped', 'v1.1.0', $c3, 'bullet', 'Shipped in v1.1.0'),
            @('archive/Task106-squash-not-here.prompt.md', 'shipped', 'v1.1.0', $c2, 'bullet', 'Shipped in v1.1.0'),
            @('archive/Task107-older-last.prompt.md', 'shipped', 'v1.1.0', $c3, 'bullet', 'Shipped in v1.1.0'),
            @('current/Task101-the-first.prompt.md', 'noCommit', $null, $null, $null, 'No commit'))
        foreach ($e in $expect) {
            $c = $byFile[$e[0]]
            $got = if ($c) { "$($c.state)|$($c.shippedIn)|$($c.hash)|$($c.hashSource)|$($c.line)" } else { 'missing' }
            Assert-True "-AsJson: $($e[0]) reads $($e[1]) $($e[2]), by its $($e[4]) hash" ($got -ceq "$($e[1])|$($e[2])|$($e[3])|$($e[4])|$($e[5])") $got
        }
        $v110 = @($j.tags | Where-Object { $_.tag -eq 'v1.1.0' })[0]
        Assert-True '-AsJson: a tag carries its day and its cards by id, file and title' ($v110.date -match '^\d{4}-\d{2}-\d{2}$' -and (@($v110.cards | ForEach-Object { $_.id }) -join ',') -ceq '102,K7M2,105,106,107' -and $v110.cards[0].title -ceq 'Behind the rc tag') ((@($v110.cards | ForEach-Object { $_.id }) -join ','))
        Assert-True '-AsJson: the text rides along' ($j.text -match '^Releases -- widgets')
    }

    # -- FETCH_HEAD present: when the clone last fetched -----------------------------
    $fetchHead = Join-Path $clone '.git/FETCH_HEAD'
    [System.IO.File]::WriteAllText($fetchHead, "$c4`t`tbranch 'main' of https://github.com/acme/widgets`n", $utf8)
    $stamp = New-Object DateTime(2026, 11, 30, 9, 15, 0, [DateTimeKind]::Local)
    (Get-Item -LiteralPath $fetchHead).LastWriteTime = $stamp
    $r = Invoke-Verb 'tkReleases -AsJson'
    $j = ConvertFrom-RunJson $r
    Assert-True 'FETCH_HEAD present: the line says when the clone last fetched' ($j -and $j.stale -ceq 'Tags are this clone''s own and may be behind the remote: last fetched 2026-11-30 09:15.') $(if ($j) { $j.stale } else { $r.All })
    # Read off the text: ConvertFrom-Json on 7 turns an ISO string into a DateTime.
    Assert-True 'FETCH_HEAD present: fetchedAt is that time, with its offset' ($r.Inner -match '"fetchedAt":\s*"2026-11-30T09:15:00[+-]\d{2}:\d{2}"') $r.Inner
    Remove-Item -LiteralPath $fetchHead -Force

    # -- One card ---------------------------------------------------------------------
    $r = Invoke-Verb 'tkReleases -Card 101'
    Assert-True '-Card 101: exit 0, the archived round and the fresh card of its name, each its own line' ($r.Exit -eq '0' -and $r.Inner -match '(?m)^101  The first -- Shipped in v1\.0\.0$' -and $r.Inner -match '(?m)^101  The first, worked again -- No commit$' -and $r.Inner -notmatch 'P4Q7') $r.Inner
    $r = Invoke-Verb 'tkReleases -Card 101 -AsJson'
    $j = ConvertFrom-RunJson $r
    Assert-True '-Card 101 -AsJson: both cards, told apart by folder' ($j -and (@($j.cards | ForEach-Object { "$($_.folder)=$($_.state)" }) -join ',') -ceq 'archive=shipped,current=noCommit') $r.All
    $firstInRead = Read-P20ReleaseFirstIn -Root $clone -Tags @(Read-P20ReleaseTags -Root $clone)
    $firstInRows = @(@($c1, $c2, $c3, $c4) | ForEach-Object { $h = $_; $full = @($firstInRead.Keys | Where-Object { $_.StartsWith($h) })[0]; if ($full) { [string]$firstInRead[$full] } else { 'none' } })
    Assert-True 'the range read: each commit kept with its earliest release, a commit after the last none' (($firstInRows -join ',') -ceq 'v1.0.0,v1.1.0,v1.1.0,none') ($firstInRows -join ',')
    Assert-True 'the range read: each commit listed once' ($firstInRead.Count -eq 3) "$($firstInRead.Count)"
    $r = Invoke-Verb 'tkReleases -Card K7M2'
    Assert-True '-Card K7M2: each round of an archived card is said, in file order' ($r.Exit -eq '0' -and $r.Inner -match '(?m)^K7M2  Landed again -- Not in a release yet\nK7M2  Landed by Land -- Shipped in v1\.1\.0$') $r.Inner
    $r = Invoke-Verb 'tkReleases -Card Task103-no-commit.prompt.md -AsJson'
    $j = ConvertFrom-RunJson $r
    Assert-True '-Card <file> -AsJson: cards is that card alone, No commit' ($j -and @($j.cards).Count -eq 1 -and $j.cards[0].line -ceq 'No commit' -and @($j.tags).Count -eq 2) $r.All
    $r = Invoke-Verb 'tkReleases -Card 10'
    Assert-True '-Card 10: an id is never a partial name -- exit 2, one Error' ($r.Exit -eq '2' -and @([regex]::Matches($r.All, '(?m)^Error: ')).Count -eq 1 -and $r.All -match 'No card 10 in Widgets' -and $r.All -notmatch 'exit code') $r.All

    # -- Missing parts are sentences, exit 0 --------------------------------------------
    $r = Invoke-Verb 'tkReleases -Space gadgets'
    Assert-True 'no clone here: exit 0, a sentence, and the key that names one' ($r.Exit -eq '0' -and $r.Inner -match 'No release can be read here: no clone of acme/gadgets was found on this machine' -and $r.Inner -match 'tkConfig -Set spaceCheckouts\.gadgets\.path=<the folder of your clone>' -and $r.All -notmatch '(?m)^Error:') $r.All
    $r = Invoke-Verb 'tkReleases -Space gadgets -AsJson'
    $j = ConvertFrom-RunJson $r
    Assert-True 'no clone here, -AsJson: ok false, the reason and the hint, no tags and no cards' ($j -and $j.ok -eq $false -and $j.reason -match 'no clone of acme/gadgets' -and $j.hint -match 'spaceCheckouts\.gadgets\.path' -and @($j.tags).Count -eq 0 -and @($j.cards).Count -eq 0) $r.All
    $r = Invoke-Verb 'tkReleases -Space board'
    Assert-True 'an Azure DevOps Space: exit 0 and a sentence' ($r.Exit -eq '0' -and $r.Inner -match 'Releases are read for a GitHub Space, and Board''s tracker is Azure DevOps' -and $r.All -notmatch '(?m)^Error:') $r.All
    $r = Invoke-Verb 'tkReleases -Space plain'
    Assert-True 'a clone with no release tags: exit 0, a sentence, and its cards still listed' ($r.Exit -eq '0' -and $r.Inner -match 'No release tags yet' -and $r.Inner -match '(?s)Not in a release yet  1 card\n  201  In a clone with no tags') $r.Inner
    $r = Invoke-Verb 'tkReleases -Space nowhere'
    Assert-True 'an undeclared -Space: exit 2, one Error' ($r.Exit -eq '2' -and @([regex]::Matches($r.All, '(?m)^Error: ')).Count -eq 1 -and $r.All -match "No Space 'nowhere' is declared") $r.All

    # -- Help, and off means absent ---------------------------------------------------------
    $r = Invoke-Verb 'tkReleases -Help'
    Assert-True '-Help: the usage line' ($r.Inner -match 'Releases \[-Space <slug>\] \[-Card <id>\] \[-AsJson\]') $r.Inner
    $r = Invoke-Verb "if (Get-Command tkReleases -ErrorAction SilentlyContinue) { 'THERE' } else { 'ABSENT' }; if (Get-Command Get-P20Releases -ErrorAction SilentlyContinue) { 'FN' } else { 'NOFN' }" -On $false
    Assert-True 'Team Agile off: no Releases verb and no function' ($r.Inner -match 'ABSENT' -and $r.Inner -match 'NOFN') $r.Inner

    # -- A read writes nothing and fetches nothing ------------------------------------------
    $after = Get-Snapshot @($hub, (Join-Path $clone '.git'), (Join-Path $plain '.git'))
    Assert-True 'nothing under the hub or either clone''s .git changed, and no FETCH_HEAD appeared' ($after -ceq $before -and -not (Test-Path -LiteralPath $fetchHead)) 'a file changed'
}
catch {
    Assert-True 'the suite ran to the end without a terminating error' $false "$($_.Exception.Message) at $($_.InvocationInfo.PositionMessage)"
}
finally {
    if (Test-Path -LiteralPath $scratch) { Remove-Item -LiteralPath $scratch -Recurse -Force -ErrorAction SilentlyContinue }
}

Write-Host ""
$total = $script:passed + $script:failed
Write-Host "  Results: $($script:passed)/$total passed" -ForegroundColor $(if ($script:failed -eq 0) { 'Green' } else { 'Red' })
Write-Host ""
if ($script:failed -gt 0) { exit 1 }
exit 0
