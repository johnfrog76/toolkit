<#
.SYNOPSIS
    Releases -- which release each card shipped in, read from git (Team Agile).
.DESCRIPTION
    Holds Scripts/Read-Releases.ps1's rule and the Releases verb, typed in a
    fresh shell (AGENTS.md: a suite that runs a script directly does not test
    the verb).

    1. The rule       what a release tag is ([v]<major>.<minor>.<patch>, no
                      prerelease), tags ordered by version not by name, which
                      hash stands for a card (the squash bullet Land writes
                      first, the last one the clone has; else the last other
                      bullet the clone has), the squash bullet's one writer
                      and reader agreeing, and the fill: shipped in is the
                      earliest release holding the hash, a tag's cards are the
                      cards it shipped first, a card with no commit bullet
                      reads No commit, one whose commits the clone lacks
                      reads Commits not in this clone, and neither
                      is ever dropped. A release's notes: the dash lines
                      under its CHANGELOG.md section (wrapped lines and
                      headings not counted, either line ending, no section
                      none), changelog.d/'s entries (README.md not one, and
                      which file names count by the shared table
                      fixtures/changelog/file-names.json, the fold's own), and
                      the GitHub Release and compare addresses.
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
                      or the clone, and no fetch. Each release's GitHub
                      Release address and its CHANGELOG.md count at its tag
                      (no section said so); the release in progress -- the
                      commits since the last tag on local main, the compare
                      address, changelog.d/'s entries; with no tag the whole
                      of main and no changelog.d/; a clone with no local main
                      and a tag with no CHANGELOG.md, each a sentence.
                      The plan: the next release is the lowest plan above
                      the newest tag (by its file alone with no tag), named
                      for its tag, its cards in order with the one state
                      rule's word, the carried first and marked, the shipped,
                      a later plan and a release that is no plan left out,
                      and with no plan the sentence that starts one; the
                      notes so far grouped by kind. A plan that wraps GitHub
                      milestones: the shared table
                      (fixtures/rituals/plan-milestones.json) through the rule,
                      the order file's lines, the tracker read with gh stood in
                      for (one read of the milestones, one per milestone, -f/-F
                      fields, each failure its reason), and the verb typed with
                      a gh stub: issues beside the cards, a joined card once with
                      both sources, each milestone's progress, the tracker not
                      answering a sentence, and a plan with none asking nothing.
                      The timeline: the shared table
                      (fixtures/rituals/release-timeline.json) through the rule --
                      which names are checkpoints (-rc tags) and their order beside
                      the releases, each checkpoint's cards and the page it
                      belongs to (its own release's or plan's), a branch -rc tag
                      its release did not contain listing no card, a shipped
                      release's notes from its CHANGELOG.md section, and the plans
                      after the next; typed, a shipped release's notes and
                      checkpoint, a checkpoint cut since the last release, and a
                      later plan with its own checkpoint, in the text and the JSON.
                      A shipped release's cards by what was planned and the
                      GitHub milestones it reached: the same table's
                      shippedGroups and reachedMilestones through the rule, the
                      read behind the milestones with gh stood in for, and typed
                      over dated tags with a gh stub -- the groups, a shipped
                      release's theme and the milestones in the JSON and the
                      text, the milestones listed once a read (the plan's taken
                      from the same answer), -Card and -CardsOnly asking gh
                      nothing, and with no tracker answering the groups still
                      there and one sentence, said once in the text.
                      A release title's state: the shared table
                      (fixtures/parsers/release-states.json) through
                      Get-P20ReleaseStates -- shipped, in progress, planned, or none.
                      Where an open card sits among the Backlog's groups: the shared table
                      (fixtures/parsers/backlog-carry.json) through Invoke-P20ReleasePlan --
                      the cards it carries, the plan they come from and the release in
                      progress they go into.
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
        @('v1.7.0-rc.1', $false), @('v1.7.0-rc1', $false), @('1.7.0', $true), @('0.0.1', $true), @('1.7.0-rc.1', $false), @('1.7', $false), @('v1.7', $false),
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

# The hashes that stand for a card: Tests/fixtures/parsers/card-commit-hashes.json, which
# Tests/test_release_states.py asserts from the agent's half (card_commit_hashes).
$chTable = Get-Content -LiteralPath (Join-Path $pkgRoot 'Tests/fixtures/parsers/card-commit-hashes.json') -Raw -Encoding UTF8 | ConvertFrom-Json
foreach ($row in @($chTable.rows)) {
    $texts = @([string]$row.content)
    if ($row.crlf) { $texts += ([string]$row.content).Replace("`n", "`r`n") }
    foreach ($text in $texts) {
        $kind = if ($text.Contains("`r")) { 'CRLF' } else { 'LF' }
        $gotSquash = @(Get-P20CardSquashHashes -Content $text) -join ','
        $gotBullets = @(Get-P20CardBulletHashes -Content $text) -join ','
        Assert-True "card hashes ($kind): $($row.name)" ($gotSquash -ceq (@($row.squash) -join ',') -and $gotBullets -ceq (@($row.bullets) -join ',')) "squash '$gotSquash', bullets '$gotBullets'"
    }
}

# From a card's hashes to whether a release tag holds it: Tests/fixtures/parsers/card-shipped.json,
# which Tests/test_release_states.py asserts from the agent's half (card_shipped). Shipped is
# Get-P20CardRelease naming a tag.
$csTable = Get-Content -LiteralPath (Join-Path $pkgRoot 'Tests/fixtures/parsers/card-shipped.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$csTags = @(ConvertFrom-P20TagRefs -Lines @("v1.0.0`t2026-01-01"))
foreach ($row in @($csTable.rows)) {
    $csKnown = @{}
    foreach ($p in @($row.known.PSObject.Properties)) { $csKnown[[string]$p.Name] = [string]$p.Value }
    $csFirstIn = @{}
    foreach ($full in @($row.released)) { $csFirstIn[[string]$full] = 'v1.0.0' }
    $pick = Get-P20CardRelease -Squash @($row.squash) -Bullets @($row.bullets) -Known $csKnown -FirstIn $csFirstIn -Tags $csTags
    $shippedGot = [bool]([string]$pick.tag)
    Assert-True "card shipped: $($row.name)" ($shippedGot -eq [bool]$row.expected) "got $shippedGot, want $($row.expected)"
}

foreach ($row in @(@('v1.7.0', '1.7.0'), @('1.7.0', '1.7.0'), @('v2147483647.0.0', '2147483647.0.0'), @('v3000000000.0.0', ''), @('v1.99999999999.0', ''))) {
    $v = Get-P20ReleaseVersion $row[0]
    Assert-True "a version: '$($row[0])' reads $(if ($row[1]) { $row[1] } else { 'as none, never an overflow' })" ("$v" -ceq $row[1]) "$v"
}
$big = @(ConvertFrom-P20TagRefs -Lines @("v3000000000.0.0`t2026-12-01", "v1.0.0`t2026-01-01"))
Assert-True 'tags: one whose version does not fit is skipped, the rest kept' ((@($big | ForEach-Object { $_.tag }) -join ',') -ceq 'v1.0.0')

$bare = @(ConvertFrom-P20TagRefs -Lines @("1.7.0`t2026-12-01", "v1.8.0`t2026-12-02", "1.9.0-rc.1`t2026-12-03", "1.6.0`t2026-01-01"))
Assert-True 'tags: a tag with no v is a release, ordered by version beside one with it, a prerelease left out' ((@($bare | ForEach-Object { $_.tag }) -join ',') -ceq 'v1.8.0,1.7.0,1.6.0')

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
Assert-True 'the fill: every card kept, in file order, with its state and line' (($fillStates -join ' | ') -ceq '1=shipped/v1.0.0/Shipped in v1.0.0 | 1=noCommit//No commit | 2=shipped/v1.1.0/Shipped in v1.1.0 | 3=unreleased//Not in a release yet | 4=noCommit//No commit | 5=notInClone//Commits not in this clone') ($fillStates -join ' | ')

# The plan, pure: an id several files share is one card -- the open one before an
# archived round -- and a card the plan holds is never carried as well.
$planTags = @(ConvertFrom-P20TagRefs -Lines @("v1.0.0`t2026-01-01"))
$planIn = @(
    @{ id = '7'; file = 'Task7-a.prompt.md'; folder = 'archive'; title = 'Seven, the first round'; release = 'v1.1.0'; created = '2026-01-01'; status = 'Done'; state = 'shipped' },
    @{ id = '7'; file = 'Task7-a.prompt.md'; folder = 'current'; title = 'Seven, back again'; release = 'v1.1.0'; created = '2026-02-01'; status = 'Active'; state = 'noCommit' },
    @{ id = '8'; file = 'Task8-b-r1.prompt.md'; folder = 'archive'; title = 'Eight, merged late'; release = 'v1.0.0'; created = '2026-01-01'; status = 'Done'; state = 'unreleased' },
    @{ id = '8'; file = 'Task8-b.prompt.md'; folder = 'current'; title = 'Eight, planned again'; release = 'v1.1.0'; created = '2026-03-01'; status = 'Active'; state = 'noCommit' },
    @{ id = '9'; file = 'Task9-c.prompt.md'; folder = 'current'; title = 'Nine'; release = 'v1.1.0-rc.1'; created = '2026-01-01'; status = 'Active'; state = 'noCommit' })
$planOut = Invoke-P20ReleasePlan -Cards $planIn -Files @{ 'releases/v1-1-0.md' = "# v1.1.0`r`n`r`n**Theme:** (not set)`r`n`r`n## Order`r`n`r`n- 8`r`n- 7`r`n" } -Tags $planTags -Prefix 'tk'
$planGot = @($planOut.cards | ForEach-Object { "$($_.id)=$($_.title)/$($_.carriedFrom)" })
Assert-True 'the plan: one card an id, the open before the archived; a card the plan holds is not carried too; a prerelease title is no plan; CRLF reads' (($planGot -join ' | ') -ceq '8=Eight, planned again/ | 7=Seven, back again/') ($planGot -join ' | ')
Assert-True 'the plan: a theme left as its placeholder is none' ($planOut.tag -ceq 'v1.1.0' -and $planOut.theme -ceq '' -and $planOut.planFile -ceq 'releases/v1-1-0.md') "$($planOut.tag) [$($planOut.theme)] $($planOut.planFile)"
$rounds = @(
    @{ id = '9'; file = 'Task9-x-r9.prompt.md'; folder = 'archive' },
    @{ id = '9'; file = 'Task9-x-r10.prompt.md'; folder = 'archive' },
    @{ id = '9'; file = 'Task9-x.prompt.md'; folder = 'archive' })
Assert-True 'one card an id: the later round by its number, -r10 after -r9, not by the name' ((Select-P20ReleaseCardOfId -Rows $rounds).file -ceq 'Task9-x-r10.prompt.md') (Select-P20ReleaseCardOfId -Rows $rounds).file
$stray = Invoke-P20ReleasePlan -Cards @() -Files @{ 'releases/notes.md' = "# v1.1.0`n`n## Order`n`n- 1`n" } -Tags $planTags -Prefix 'tk'
Assert-True 'an order file headed with a tag at another title''s slug is no plan: the one rule does not resolve that title to it' ($null -eq $stray.tag) "$($stray.tag)"
$early = @(
    @{ id = '21'; file = 'Task21-a.prompt.md'; folder = 'archive'; title = 'Shipped before its plan'; release = 'v1.1.0'; created = ''; status = 'Done'; state = 'shipped'; shippedIn = 'v1.0.0' },
    @{ id = '22'; file = 'Task22-b.prompt.md'; folder = 'archive'; title = 'Shipped, in the next plan'; release = 'v1.2.0'; created = ''; status = 'Done'; state = 'shipped'; shippedIn = 'v1.0.0' },
    @{ id = '23'; file = 'Task23-c.prompt.md'; folder = 'current'; title = 'Open in the next plan'; release = 'v1.2.0'; created = ''; status = 'Active'; state = 'noCommit'; shippedIn = '' })
$earlyOut = Invoke-P20ReleasePlan -Cards $early -Files @{} -Tags $planTags -Prefix 'tk'
$earlyRows = @($earlyOut.cards | ForEach-Object { "$($_.id)=$($_.status)/$($_.shippedLine)" })
Assert-True 'a card that shipped in an earlier tag does not alone make its plan next (v1.1.0), and a shipped member shows its Shipped in beside Done' ($earlyOut.tag -ceq 'v1.2.0' -and ($earlyRows -join ' ') -ceq '22=Done/Shipped in v1.0.0 23=Active/') "$($earlyOut.tag) $($earlyRows -join ' ')"
$carriedOnly = Invoke-P20ReleasePlan -Cards @(@{ id = '24'; file = 'Task24-d.prompt.md'; folder = 'current'; title = 'Left behind'; release = 'v1.0.0'; created = ''; status = 'Active'; state = 'noCommit'; shippedIn = '' }) -Files @{} -Tags $planTags -Prefix 'tk'
Assert-True 'carried cards and no plan: the sentence names them as carried, never "No card names"' ($carriedOnly.planLine -ceq 'No plan for the next release yet. The cards below were carried from releases already tagged; tkPlan <id> -Milestone <major>.<minor>.<patch>, with or without a leading v, starts a plan.' -and @($carriedOnly.cards).Count -eq 1) $carriedOnly.planLine
$carriedEmpty = Invoke-P20ReleasePlan -Cards @(@{ id = '24'; file = 'Task24-d.prompt.md'; folder = 'current'; title = 'Left behind'; release = 'v1.0.0'; created = ''; status = 'Active'; state = 'noCommit'; shippedIn = '' }) -Files @{ 'releases/v1-1-0.md' = "# v1.1.0`n`n## Order`n" } -Tags $planTags -Prefix 'tk'
Assert-True 'carried cards and a plan no card names: the sentence says the cards below were carried' ($carriedEmpty.tag -ceq 'v1.1.0' -and $carriedEmpty.planLine -ceq 'No card names v1.1.0 yet. The cards below were carried from releases already tagged.') $carriedEmpty.planLine

# The notes so far: the waiting entries, grouped as the fold will group them.
$noteLines = @(
    'refs/heads/main:changelog.d/README.md:- not an entry',
    'refs/heads/main:changelog.d/20.fixed.md:- a fix',
    'refs/heads/main:changelog.d/21.added.md:- one thing',
    'refs/heads/main:changelog.d/21.added.md:  wrapped onto a second line',
    'refs/heads/main:changelog.d/21.added.md:- another: with a colon',
    'refs/heads/main:changelog.d/22.removed.md:- gone',
    'refs/heads/main:changelog.d/23.odd.md:- a kind the fold has no heading for',
    'refs/heads/main:changelog.d/notes.txt:- not .md')
$noteLog = "# Changelog`n`n## [Unreleased]`n`n- no heading`n`n### Added`n`n- by hand, first`n`n### Security`n`n- by hand, its own heading`n`n## [1.0.0]`n`n- shipped`n"
$notes = @(ConvertTo-P20ReleaseNotes -EntryLines $noteLines -Changelog $noteLog)
$noteRows = @($notes | ForEach-Object { "$($_.kind)/$($_.heading): " + (@($_.entries) -join ' | ') })
Assert-True 'notes: the fold''s order (Added, Changed, Removed, Fixed), a heading by hand next, the unheaded last; by hand first in a kind; a wrapped entry joined; README.md and a .txt left out' (($noteRows -join ' # ') -ceq 'added/Added: by hand, first | one thing wrapped onto a second line | another: with a colon # removed/Removed: gone # fixed/Fixed: a fix # security/Security: by hand, its own heading # other/Other: no heading | a kind the fold has no heading for') ($noteRows -join ' # ')
Assert-True 'notes: none waiting is none' (@(ConvertTo-P20ReleaseNotes -EntryLines @() -Changelog "## [Unreleased]`n`n## [1.0.0]`n- x`n").Count -eq 0)

# Which changelog.d/ file names count: the shared table, the one Test-Changelog.ps1
# asserts from the fold's -Check. A file that folds under a heading is listed under
# it and counted toward its kind; one the fold skips is not read at all.
$nameTable = [System.IO.File]::ReadAllText((Join-Path $PSScriptRoot 'fixtures/changelog/file-names.json')) | ConvertFrom-Json
Assert-True 'file names: the shared table has rows' (@($nameTable.rows).Count -gt 0)
foreach ($row in @($nameTable.rows)) {
    $name = [string]$row.name
    $lines = @("refs/heads/main:changelog.d/${name}:- an entry")
    $rowNotes = @(ConvertTo-P20ReleaseNotes -EntryLines $lines -Changelog '')
    $gotNotes = (@($rowNotes | ForEach-Object { "$($_.heading)=$(@($_.entries) -join '|')" }) -join ' # ')
    $wantNotes = ''
    if ($null -ne $row.notes) { $wantNotes = "$($row.notes)=an entry" }
    Assert-True "file names: $name is listed under $(if ($null -ne $row.notes) { $row.notes } else { 'nothing' }) in the notes so far" ($gotNotes -ceq $wantNotes) $gotNotes
    $kc = Get-P20EntryKindCounts -EntryLines $lines
    $gotKinds = (@($kc.Keys | Where-Object { $kc[$_] -gt 0 } | ForEach-Object { "$_=$($kc[$_])" }) -join ',')
    $wantKinds = ''
    if ($null -ne $row.counts) { $wantKinds = "$($row.counts)=1" }
    Assert-True "file names: $name counts toward $(if ($null -ne $row.counts) { $row.counts } else { 'no kind' }) for the suggested version" ($gotKinds -ceq $wantKinds) $gotKinds
    $wantWaiting = 0
    if ($null -ne $row.notes) { $wantWaiting = 1 }
    $gotWaiting = Get-P20EntryDirCount -Lines @("refs/heads/main:changelog.d/${name}:1")
    Assert-True "file names: $name is $(if ($wantWaiting) { 'one entry' } else { 'no entry' }) waiting" ($gotWaiting -eq $wantWaiting) "$gotWaiting"
    # The table itself agrees with the fold's column: a heading is the same heading
    # and its kind, a skip is not read, a refusal counts toward nothing.
    $agrees = switch ([string]$row.fold) {
        'skip' { ($null -eq $row.notes) -and ($null -eq $row.counts) }
        'refuse' { $null -eq $row.counts }
        default { ([string]$row.notes -ceq [string]$row.fold) -and ([string]$row.counts -ceq ([string]$row.fold).ToLowerInvariant()) }
    }
    Assert-True "file names: what the read says of $name is what the fold says of it ($($row.fold))" $agrees "$($row.notes)/$($row.counts) vs $($row.fold)"
}

# A plan that wraps GitHub milestones: the shared table
# (Tests/fixtures/rituals/plan-milestones.json), every row through the CLI's own rule.
$wrapTable = Get-Content -LiteralPath (Join-Path $pkgRoot 'Tests/fixtures/rituals/plan-milestones.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$wrapTags = @(ConvertFrom-P20TagRefs -Lines @($wrapTable.tags))
$asJson = { param($v) ConvertTo-Json -InputObject $v -Depth 8 -Compress }
foreach ($row in @($wrapTable.rows)) {
    $rowFiles = @{}
    foreach ($f in @($row.files.PSObject.Properties)) { $rowFiles[$f.Name] = [string]$f.Value }
    $asked = @(Get-P20NextPlanMilestones -Cards @($row.cards) -Files $rowFiles -Tags $wrapTags)
    $got = Invoke-P20ReleasePlan -Cards @($row.cards) -Files $rowFiles -Tags $wrapTags -Prefix 'tk' -Tracker $row.tracker -Repo ([string]$wrapTable.repo)
    $want = $row.expect
    $gotRow = (& $asJson @($asked)) + ' ' + (& $asJson @($got.cards)) + ' ' + (& $asJson @($got.milestones)) + " [$($got.progressLine)] [$($got.planLine)] [$($got.milestonesLine)] [$($got.milestonesWhy)]"
    $wantRow = (& $asJson @($want.asked)) + ' ' + (& $asJson @($want.cards)) + ' ' + (& $asJson @($want.milestones)) + " [$($want.progressLine)] [$($want.planLine)] [$($want.milestonesLine)] [$($want.milestonesWhy)]"
    Assert-True "a plan wraps GitHub milestones: $($row.name) -- $($row.why)" ($gotRow -ceq $wantRow) $gotRow
}
Assert-True 'a plan wraps GitHub milestones: the table has a row for each input the rule distinguishes' ((@($wrapTable.rows | ForEach-Object { $_.name }) -join ',') -ceq 'noMilestone,oneMilestone,twoMilestones,issueIsCard,disagree,orderedIssue,closedIssue,trackerUnread,missingTitle,carriedWrapped')
$wrapText = "# v1.2.0`r`n`r`n**GitHub milestone:** Sprint 4`r`n**GitHub milestone:**   Sprint 5  `r`n**GitHub milestone:** Sprint 4`r`n**GitHub milestone:** (none)`r`n**GitHub milestone:**`r`n - **GitHub milestone:** not at a line's start`r`n"
Assert-True 'the GitHub milestone lines: every one, in file order, trimmed, each title once; a placeholder, an empty line and one not at a line''s start name nothing; CRLF reads' ((@(Get-P20ReleaseGitHubMilestones $wrapText) -join '|') -ceq 'Sprint 4|Sprint 5') (@(Get-P20ReleaseGitHubMilestones $wrapText) -join '|')
Assert-True 'the GitHub milestone lines: a file with none names none' (@(Get-P20ReleaseGitHubMilestones "# v1.2.0`n`n## Order`n").Count -eq 0)

# The timeline: the shared table (Tests/fixtures/rituals/release-timeline.json) -- which
# names are checkpoints, their order beside the releases, each checkpoint's cards and
# the release it belongs to, a shipped release's notes, and the plans after the next.
$tl = Get-Content -LiteralPath (Join-Path $pkgRoot 'Tests/fixtures/rituals/release-timeline.json') -Raw -Encoding UTF8 | ConvertFrom-Json
foreach ($row in @($tl.tagRows.rows)) {
    Assert-True "a checkpoint: '$($row.name)' is $(if ($row.checkpoint) { '' } else { 'not ' })one, and $(if ($row.release) { '' } else { 'not ' })a release" ((Test-P20CheckpointTag $row.name) -eq $row.checkpoint -and (Test-P20ReleaseTag $row.name) -eq $row.release)
}
$tlOrder = @(Get-P20TimelineTags -Tags @(ConvertFrom-P20TagRefs -Lines @($tl.tagRows.order.refs)) -Checkpoints @(ConvertFrom-P20CheckpointRefs -Lines @($tl.tagRows.order.refs)) | ForEach-Object { $_.tag })
[array]::Reverse($tlOrder)
Assert-True 'releases and checkpoints on one line: by version, a release''s checkpoints by number before it, a name that is neither left out' (($tlOrder -join ',') -ceq (@($tl.tagRows.order.expect) -join ',')) ($tlOrder -join ',')
Assert-True 'the release tags read beside them are unchanged: no checkpoint among them' ((@(ConvertFrom-P20TagRefs -Lines @($tl.tagRows.order.refs) | ForEach-Object { $_.tag }) -join ',') -ceq 'v1.1.0,v1.0.0')
# Each checkpoint case: the main one, then the cases of its placement and its cards
# (a branch the release did not contain; each rc in its own release's or plan's box).
$cpCases = @(@($tl.checkpoints) + @($tl.checkpointCases))
foreach ($cpCase in $cpCases) {
    $cpTags = @(ConvertFrom-P20TagRefs -Lines @($cpCase.refs))
    $cpRows = @(ConvertFrom-P20CheckpointRefs -Lines @($cpCase.refs))
    $cpKnown = @{}
    foreach ($p in @($cpCase.known.PSObject.Properties)) { $cpKnown[$p.Name] = [string]$p.Value }
    $cpIn = @{}
    foreach ($p in @($cpCase.firstIn.PSObject.Properties)) { $cpIn[$p.Name] = [string]$p.Value }
    $cpShipped = @{}
    foreach ($p in @($cpCase.releaseFirstIn.PSObject.Properties)) { $cpShipped[$p.Name] = [string]$p.Value }
    $cpLater = [string[]]@($cpCase.later | Where-Object { $_ })
    $cpGot = Invoke-P20Checkpoints -Cards @($cpCase.cards) -Tags $cpTags -Checkpoints $cpRows -Timeline @(Get-P20TimelineTags -Tags $cpTags -Checkpoints $cpRows) -FirstIn $cpIn -Known $cpKnown -ReleaseFirstIn $cpShipped -NextTag ([string]$cpCase.nextTag) -Later $cpLater
    $cpName = [string]$cpCase.name
    foreach ($t in $cpTags) {
        $got = & $asJson @($cpGot.releases[[string]$t.tag])
        $want = & $asJson @($cpCase.expect.releases.([string]$t.tag))
        Assert-True "checkpoints ($cpName): $($t.tag) holds its own -rc tags, oldest first, each with the cards first shipped at it that it shipped" ($got -ceq $want) $got
    }
    $got = & $asJson @($cpGot.next)
    Assert-True "checkpoints ($cpName): the release in progress holds its own and those above every release; a card a release shipped, or not whole yet, is not its" ($got -ceq (& $asJson @($cpCase.expect.next))) $got
    $wantLater = @($cpCase.expect.later.PSObject.Properties | ForEach-Object { $_.Name })
    Assert-True "checkpoints ($cpName): a later plan holds its own -rc tags, and only a later plan named" ((@($cpGot.later.Keys | Sort-Object) -join ',') -ceq (@($wantLater | Sort-Object) -join ',')) (@($cpGot.later.Keys) -join ',')
    foreach ($name in $wantLater) {
        $got = & $asJson @($cpGot.later[$name])
        Assert-True "checkpoints ($cpName): later plan $name holds its own -rc tags" ($got -ceq (& $asJson @($cpCase.expect.later.$name))) $got
    }
}
$cpCase = $tl.checkpoints
$cpTags = @(ConvertFrom-P20TagRefs -Lines @($cpCase.refs))
$cpKnown = @{}
foreach ($p in @($cpCase.known.PSObject.Properties)) { $cpKnown[$p.Name] = [string]$p.Value }
$cpIn = @{}
foreach ($p in @($cpCase.firstIn.PSObject.Properties)) { $cpIn[$p.Name] = [string]$p.Value }
$none = Invoke-P20Checkpoints -Cards @($cpCase.cards) -Tags $cpTags -Checkpoints @() -Timeline $cpTags -FirstIn $cpIn -Known $cpKnown
Assert-True 'checkpoints: none cut is none anywhere, every release kept' (@($none.next).Count -eq 0 -and @($none.releases.Keys).Count -eq 2 -and @($none.releases['v1.1.0']).Count -eq 0)
foreach ($row in @($tl.notes.rows)) {
    $got = & $asJson @(ConvertTo-P20ReleaseNotes -Changelog ([string]$tl.notes.changelog) -Section ([string]$row.version))
    Assert-True "a shipped release's notes: $($row.name) -- its [$($row.version)] section, grouped as the notes so far are" ($got -ceq (& $asJson @($row.expect))) $got
}
foreach ($row in @($tl.notes.fenced.rows)) {
    $got = & $asJson @(ConvertTo-P20ReleaseNotes -Changelog ([string]$row.changelog) -Section ([string]$row.version))
    Assert-True "a shipped release's notes, fenced: $($row.name)" ($got -ceq (& $asJson @($row.expect))) $got
    $count = Get-P20ChangelogEntryCount -Text ([string]$row.changelog) -Version ([string]$row.version)
    $wantCount = if ($null -eq $row.count) { '' } else { [string]$row.count }
    Assert-True "the CHANGELOG.md count, fenced: $($row.name)" ("$count" -ceq $wantCount) "$count"
}
$lc = $tl.later
$lcFiles = @{}
foreach ($f in @($lc.files.PSObject.Properties)) { $lcFiles[$f.Name] = [string]$f.Value }
$lcTags = @(ConvertFrom-P20TagRefs -Lines @($lc.tags))
Assert-True 'later plans: the next release is still the lowest plan above the newest tag' ((Select-P20NextPlan -Cards @($lc.cards) -Files $lcFiles -Tags $lcTags) -ceq [string]$lc.expect.next)
$got = & $asJson @(Get-P20PlanMilestones -Cards @($lc.cards) -Files $lcFiles -Tags $lcTags)
Assert-True 'later plans: the tracker is asked once for every drawn plan''s GitHub milestones' ($got -ceq (& $asJson @($lc.expect.asked))) $got
$got = & $asJson @(Invoke-P20LaterPlans -Cards @($lc.cards) -Files $lcFiles -Tags $lcTags -Prefix 'tk' -Tracker $lc.tracker -Repo ([string]$tl.repo))
Assert-True 'later plans: every plan above the next, in version order, each its cards in its order file''s order and its wrapped milestone, nothing carried in; a plan passed over and a release that is no plan not among them' ($got -ceq (& $asJson @($lc.expect.later))) $got

# A shipped release's cards by what was planned, every case of the shared table: planned
# and shipped, planned and carried forward, shipped without being planned.
foreach ($sg in @($tl.shippedGroups.cases)) {
    $sgTags = @(ConvertFrom-P20TagRefs -Lines @($sg.refs))
    $sgFiles = @{}
    if ($sg.PSObject.Properties['files']) { foreach ($f in @($sg.files.PSObject.Properties)) { $sgFiles[$f.Name] = [string]$f.Value } }
    $sgGot = Invoke-P20ShippedGroups -Cards @($sg.cards) -Tags $sgTags -Files $sgFiles
    foreach ($t in $sgTags) {
        $want = $sg.expect.([string]$t.tag)
        foreach ($key in @('plannedShipped', 'carried', 'unplanned')) {
            $got = & $asJson @($sgGot[[string]$t.tag][$key])
            Assert-True "shipped groups ($($sg.name)): $($t.tag) $key" ($got -ceq (& $asJson @($want.$key))) $got
        }
        Assert-True "shipped groups ($($sg.name)): $($t.tag) plannedLine" ([string]$sgGot[[string]$t.tag].plannedLine -ceq [string]$want.plannedLine) ([string]$sgGot[[string]$t.tag].plannedLine)
    }
}
# Which tags were cut before a shipped release, by time and not by version: the shared table's
# second key (a patch after a later minor; tags at one moment and a tag with no date fall back
# to version order). Tests/test_ritual_releases.py asserts the same table from the agent's half.
foreach ($sg in @($tl.shippedGroupsByTime.cases)) {
    $sgTags = @(ConvertFrom-P20TagRefs -Lines @($sg.refs))
    $sgFiles = @{}
    if ($sg.PSObject.Properties['files']) { foreach ($f in @($sg.files.PSObject.Properties)) { $sgFiles[$f.Name] = [string]$f.Value } }
    $sgGot = Invoke-P20ShippedGroups -Cards @($sg.cards) -Tags $sgTags -Files $sgFiles
    foreach ($t in $sgTags) {
        $want = $sg.expect.([string]$t.tag)
        foreach ($key in @('plannedShipped', 'carried', 'unplanned')) {
            $got = & $asJson @($sgGot[[string]$t.tag][$key])
            Assert-True "shipped groups by time ($($sg.name)): $($t.tag) $key" ($got -ceq (& $asJson @($want.$key))) $got
        }
        Assert-True "shipped groups by time ($($sg.name)): $($t.tag) plannedLine" ([string]$sgGot[[string]$t.tag].plannedLine -ceq [string]$want.plannedLine) ([string]$sgGot[[string]$t.tag].plannedLine)
    }
}
# Every card a release shipped is in one of its two shipped groups, once.
$sg = @($tl.shippedGroups.cases)[0]
$sgGot = Invoke-P20ShippedGroups -Cards @($sg.cards) -Tags @(ConvertFrom-P20TagRefs -Lines @($sg.refs))
foreach ($tag in @('v1.0.0', 'v1.1.0', 'v1.2.0')) {
    $shippedFiles = @(@($sg.cards) | Where-Object { $_.state -eq 'shipped' -and $_.shippedIn -ceq $tag } | ForEach-Object { [string]$_.file } | Sort-Object)
    $grouped = @(@($sgGot[$tag].plannedShipped) + @($sgGot[$tag].unplanned) | ForEach-Object { [string]$_.file } | Sort-Object)
    Assert-True "shipped groups: $tag's planned-and-shipped and unplanned are exactly the cards it shipped" (($shippedFiles -join ',') -ceq ($grouped -join ',')) ($grouped -join ',')
}
# The carried rule is one: the release in progress's carried are what the newest release
# carries forward, by the same rule (an open card that shipped is the release in
# progress's alone: open work never disappears there).
$sgTags = @(ConvertFrom-P20TagRefs -Lines @($sg.refs))
$inProgress = Invoke-P20ReleasePlan -Cards @($sg.cards) -Files @{} -Tags $sgTags -Prefix 'tk'
$carriedNow = @($inProgress.cards | Where-Object { $_.carriedFrom } | ForEach-Object { [string]$_.id } | Sort-Object)
$carriedForward = @($sgGot['v1.2.0'].carried | ForEach-Object { [string]$_.id } | Sort-Object)
Assert-True 'the carried rule is one: what the newest release carries forward is what the release in progress carries in, but for an open card already shipped' ((@($carriedNow | Where-Object { $_ -ne '10' }) -join ',') -ceq ($carriedForward -join ',') -and $carriedNow -contains '10') "now [$($carriedNow -join ',')] forward [$($carriedForward -join ',')]"

# The GitHub milestones each shipped release reached, by time windows: every release of
# the shared table, and the tracker unread.
$rm = $tl.reachedMilestones
$rmTags = @(ConvertFrom-P20TagRefs -Lines @($rm.refs))
$rmGot = Select-P20ReachedMilestones -Tracker $rm.tracker -Tags $rmTags -Repo ([string]$tl.repo)
foreach ($t in $rmTags) {
    $got = & $asJson $rmGot[[string]$t.tag]
    Assert-True "reached milestones: $($t.tag) lists the milestones whose last issue closed in its window, and only those" ($got -ceq (& $asJson $rm.expect.([string]$t.tag))) $got
}
$listed = @($rmTags | ForEach-Object { @($rmGot[[string]$_.tag].milestones) } | ForEach-Object { [string]$_.title })
Assert-True 'reached milestones: each listed once, under one release; still open, no issues and reached after the newest tag under none' ($listed.Count -eq @($listed | Select-Object -Unique).Count -and $listed -notcontains 'Still open' -and $listed -notcontains 'No issues' -and $listed -notcontains 'After the last tag') ($listed -join ',')
$rmGot = Select-P20ReachedMilestones -Tracker $rm.unread.tracker -Tags $rmTags -Repo ([string]$tl.repo)
foreach ($t in $rmTags) {
    $got = & $asJson $rmGot[[string]$t.tag]
    Assert-True "reached milestones, the tracker unread: $($t.tag) says why, and lists none" ($got -ceq (& $asJson $rm.unread.expect.([string]$t.tag))) $got
}
$rmGot = Select-P20ReachedMilestones -Tracker $null -Tags $rmTags
Assert-True 'reached milestones, nothing asked: none, and no sentence' (@($rmTags | Where-Object { @($rmGot[[string]$_.tag].milestones).Count -gt 0 -or [string]$rmGot[[string]$_.tag].line }).Count -eq 0)

# Where a window ends: a lightweight tag's dated changelog heading, its commit's time
# without one, an annotated tag's own time. Tests/test_ritual_releases.py asserts the
# same table from the agent's half.
foreach ($case in @($rm.windowEnds.cases)) {
    $weTags = @(ConvertFrom-P20TagRefs -Lines @($case.refs))
    $weLogs = @{}
    foreach ($prop in $case.changelogs.PSObject.Properties) { if ($null -ne $prop.Value) { $weLogs[[string]$prop.Name] = [string]$prop.Value } }
    $weTags = @(Set-P20TagWindowEnds -Tags $weTags -Changelogs $weLogs)
    $weGot = Select-P20ReachedMilestones -Tracker $case.tracker -Tags $weTags -Repo ([string]$tl.repo)
    foreach ($t in $weTags) {
        $got = & $asJson $weGot[[string]$t.tag]
        Assert-True "window ends, $($case.name): $($t.tag) lists what the table says" ($got -ceq (& $asJson $case.expect.([string]$t.tag))) $got
    }
}
$weCase = @($rm.windowEnds.cases | Where-Object { $_.name -like 'two tags on one commit with dated*' })[0]
$weTwo = @(Set-P20TagWindowEnds -Tags @(ConvertFrom-P20TagRefs -Lines @($weCase.refs)) -Changelogs @{ 'v1.1.0' = "## [1.1.0] - 2026-11-20`n"; 'v1.1.1' = "## [1.1.1] - 2026-11-22`n" })
Assert-True 'window ends: two lightweight tags on one commit with dated headings: the lower ends at the commit, the higher at its day' ((@($weTwo | Where-Object { $_.tag -ne 'v1.0.0' } | Sort-Object { $_.version } | ForEach-Object { $_.windowEnd }) -join ',') -ceq '2026-11-20T12:00:00Z,2026-11-22T23:59:59Z') (($weTwo | ForEach-Object { "$($_.tag)=$($_.windowEnd)" }) -join ' ')
$weAnn = @(Set-P20TagWindowEnds -Tags @(ConvertFrom-P20TagRefs -Lines @("v1.0.0`t2026-10-01`t2026-10-01T12:00:00Z`ttag")) -Changelogs @{ 'v1.0.0' = "## [1.0.0] - 2026-10-05`n" })
Assert-True 'window ends: an annotated tag has no window end of its own to set' ($weAnn[0].windowEnd -ceq '' -and $weAnn[0].annotated)
$weNone = @(ConvertFrom-P20TagRefs -Lines @("v1.0.0`t2026-10-01"))
Assert-True 'window ends: a line with no object type reads as lightweight' (-not $weNone[0].annotated)

# -- A release title's state: the shared table ------------------------------------------
# Tests/fixtures/parsers/release-states.json, which Tests/test_release_states.py asserts
# from the agent's half (release_states, the Backlog's group line). A row carrying
# agentExpected is the one step the agent leaves out; the CLI answers expected.
$stTable = Get-Content -LiteralPath (Join-Path $pkgRoot 'Tests/fixtures/parsers/release-states.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$stWords = @((Get-P20Consts).rituals.releaseStates)
$stSeen = @{}
foreach ($row in @($stTable.rows)) {
    $stFiles = @{}
    foreach ($f in @($row.files.PSObject.Properties)) { $stFiles[$f.Name] = [string]$f.Value }
    # The tags in the table's own order, never sorted here: the rule sorts them itself.
    $stTags = @()
    foreach ($t in @($row.tags)) {
        $v = Get-P20ReleaseVersion ([string]$t)
        if ($null -ne $v) { $stTags += , @{ tag = [string]$t; version = $v } }
    }
    $states = Get-P20ReleaseStates -Titles @($row.titles | ForEach-Object { [string]$_ }) -Cards @($row.cards) -Files $stFiles -Tags $stTags
    $got = (@($states.Keys | Sort-Object -CaseSensitive | ForEach-Object { $_ + '=' + $states[$_] }) -join ',')
    $want = (@($row.expected.PSObject.Properties | Sort-Object -Property Name -CaseSensitive | ForEach-Object { $_.Name + '=' + [string]$_.Value }) -join ',')
    Assert-True "release states: $($row.name)" ($got -ceq $want) "got '$got', want '$want'"
    foreach ($v in @($states.Values)) { $stSeen[[string]$v] = $true }
}
Assert-True 'release states: the table answers every word of rituals.releaseStates, and only those' ((@($stSeen.Keys | Sort-Object) -join ',') -ceq (@($stWords | Sort-Object) -join ','))
Assert-True 'release states: a tag test reads consts.json regex.releaseTag' ((Test-P20ReleaseTag 'v1.10.0') -and (Test-P20ReleaseTag '1.10.0') -and -not (Test-P20ReleaseTag 'v1.10.0-rc.1') -and -not (Test-P20ReleaseTag '1.10.0-rc.1') -and -not (Test-P20ReleaseTag 'V1.10.0'))

# -- Where an open card sits: the carry, the shared table ---------------------------------
# Tests/fixtures/parsers/backlog-carry.json, which Tests/test_backlog_carry.py asserts from
# the Backlog's half. The table's carried and plan columns are this read's answer: the cards
# it carries (an id and the plan it came from) and the release in progress it carries them into.
$bcTable = Get-Content -LiteralPath (Join-Path $pkgRoot 'Tests/fixtures/parsers/backlog-carry.json') -Raw -Encoding UTF8 | ConvertFrom-Json
foreach ($row in @($bcTable.rows)) {
    $bcFiles = @{}
    foreach ($f in @($row.files.PSObject.Properties)) { $bcFiles[$f.Name] = [string]$f.Value }
    # No clone is no tag to this read.
    $bcTags = @(ConvertFrom-P20TagRefs -Lines @(@($row.tags) | Where-Object { $null -ne $_ } | ForEach-Object { "$_`t2026-01-01" }))
    $bcCards = @(foreach ($c in @($row.cards)) {
            @{ id = [string]$c.id; file = "$($c.id)-card.prompt.md"; folder = [string]$c.folder; title = "Card $($c.id)"; release = [string]$c.release; created = ''; status = 'Active'; state = $(if ($c.state) { [string]$c.state } else { 'noCommit' }); shippedIn = '' }
        })
    # carriedInto, where a row has it, is the plan the carried go to when that is not the release in progress.
    $bcInto = [string]$row.plan
    $bcOut = $null
    if ($row.carriedInto) { $bcInto = [string]$row.carriedInto; $bcOut = Invoke-P20ReleasePlan -Cards $bcCards -Files $bcFiles -Tags $bcTags -Prefix 'tk' -Title $bcInto }
    else { $bcOut = Invoke-P20ReleasePlan -Cards $bcCards -Files $bcFiles -Tags $bcTags -Prefix 'tk' }
    $got = (@($bcOut.cards | Where-Object { $_.carriedFrom } | ForEach-Object { "$($_.id)=$($_.carriedFrom)" } | Sort-Object -CaseSensitive) -join ',')
    $want = (@($row.carried.PSObject.Properties | ForEach-Object { "$($_.Name)=$([string]$_.Value)" } | Sort-Object -CaseSensitive) -join ',')
    if ($null -ne $row.PSObject.Properties['planTotal']) {
        Assert-True "the carry, the plan's total: $($row.name)" ([int]$bcOut.total -eq [int]$row.planTotal) "total $($bcOut.total), want $($row.planTotal)"
    }
    Assert-True "the carry: $($row.name)" ($got -ceq $want -and [string]$bcOut.tag -ceq $bcInto) "carried '$got' into '$($bcOut.tag)', want '$want' into '$bcInto'"
}

# -- A maintenance plan counts from its own line; a plan is its version ---------------------
$mtTags = @(ConvertFrom-P20TagRefs -Lines @("v1.7.0`t2026-01-01", "v1.8.0`t2026-02-01"))
$mtFiles = @{ 'releases/v1-7-1.md' = "# v1.7.1`n`n**Maintenance:** yes`n" }
$mtCards = @(@{ id = '1'; file = 'a.prompt.md'; folder = 'backlog'; title = 'A'; release = 'v1.7.1'; created = ''; status = 'Active'; state = 'noCommit'; shippedIn = '' })
$mtLine = @(Select-P20NextLineTags -Cards $mtCards -Files $mtFiles -Tags $mtTags)
Assert-True 'a maintenance plan in progress counts from the newest tag of its own line (v1.7.0), not the newest overall (v1.8.0)' ($mtLine.Count -eq 1 -and [string]$mtLine[0].tag -ceq 'v1.7.0') (($mtLine | ForEach-Object { $_.tag }) -join ',')
$mtSuggest = Get-P20SuggestedVersion -Tags $mtLine -Counts ([ordered]@{ added = 0; changed = 0; fixed = 2; removed = 0 })
Assert-True 'a maintenance plan suggests its patch from its own line: v1.7.1, not v1.8.1' ([string]$mtSuggest.version -ceq 'v1.7.1') ([string]$mtSuggest.version)
$mtBelow = @(ConvertFrom-P20TagRefs -Lines @("v1.6.0`t2026-01-01", "v1.8.0`t2026-02-01"))
$mtBelowLine = @(Select-P20NextLineTags -Cards $mtCards -Files $mtFiles -Tags $mtBelow)
Assert-True 'a maintenance plan whose own line has no tag counts from the newest tag below the plan (v1.7.1, tags v1.6.0 and v1.8.0: from v1.6.0)' ($mtBelowLine.Count -ge 1 -and [string]$mtBelowLine[0].tag -ceq 'v1.6.0' -and @($mtBelowLine | Where-Object { [string]$_.tag -ceq 'v1.8.0' }).Count -eq 0) (($mtBelowLine | ForEach-Object { $_.tag }) -join ',')
$mtNone = @(Select-P20NextLineTags -Cards $mtCards -Files $mtFiles -Tags @(ConvertFrom-P20TagRefs -Lines @("v1.8.0`t2026-02-01")))
Assert-True 'a maintenance plan with no tag below it counts from the start of the branch: no tag' ($mtNone.Count -eq 0)
$mtOrdinary = @(Select-P20NextLineTags -Cards $mtCards -Files @{} -Tags $mtTags)
Assert-True 'an ordinary plan in progress counts from the newest tag overall' ($mtOrdinary.Count -eq 2 -and [string]$mtOrdinary[0].tag -ceq 'v1.8.0')
$spCards = @(
    @{ id = '1'; file = 'a.prompt.md'; folder = 'backlog'; title = 'A'; release = '1.9.0'; created = ''; status = 'Active'; state = 'noCommit'; shippedIn = '' },
    @{ id = '2'; file = 'b.prompt.md'; folder = 'backlog'; title = 'B'; release = 'v1.9.0'; created = ''; status = 'Active'; state = 'noCommit'; shippedIn = '' })
$spOut = Invoke-P20ReleasePlan -Cards $spCards -Files @{} -Tags $mtTags -Prefix 'tk'
Assert-True 'plans by version: cards naming 1.9.0 and v1.9.0 are one plan, under the first card''s spelling' ([string]$spOut.tag -ceq '1.9.0' -and (@($spOut.cards | ForEach-Object { $_.id }) -join ',') -ceq '1,2') "$($spOut.tag) $(@($spOut.cards | ForEach-Object { $_.id }) -join ',')"
# A card joined to a wrapped GitHub milestone names its release in the plan's other spelling: the same release.
$jnFiles = @{ 'releases/v1-9-0.md' = "# v1.9.0`n`n**GitHub milestone:** Sprint 4`n" }
$jnTracker = @{ ok = $true; why = ''; milestones = @(@{ title = 'Sprint 4'; number = 1; url = 'u'; issues = @(@{ number = 5; title = 'Issue'; state = 'open'; url = 'https://x/5' }) }) }
$jnCards = @(@{ id = '5'; file = '5-a.prompt.md'; folder = 'backlog'; title = 'Five'; release = '1.9.0'; created = ''; status = 'Active'; state = 'noCommit'; shippedIn = '' })
$jnOut = Invoke-P20ReleasePlan -Cards $jnCards -Files $jnFiles -Tags $mtTags -Prefix 'tk' -Tracker $jnTracker -Repo 'a/b'
$jnRelease = @(@($jnOut.cards)[0].sources | Where-Object { $_.kind -ceq 'release' })
Assert-True 'plans by version: a card joined to a milestone and naming 1.9.0 in a v1.9.0 plan reads the plain release line, not another release' ($jnRelease.Count -eq 1 -and [string]$jnRelease[0].text -ceq (Format-P20ReleasesWord 'sourceRelease') -and $jnOut.total -eq 1) (($jnRelease | ForEach-Object { $_.text }) -join '|')
# A line that is no release tag is its own text: V1.9.0 is not the plan v1.9.0, so it is not counted and its chip says so.
$nmCards = @(@{ id = '5'; file = '5-a.prompt.md'; folder = 'backlog'; title = 'Five'; release = 'V1.9.0'; created = ''; status = 'Active'; state = 'noCommit'; shippedIn = '' })
$nmOut = Invoke-P20ReleasePlan -Cards $nmCards -Files $jnFiles -Tags $mtTags -Prefix 'tk' -Tracker $jnTracker -Repo 'a/b'
$nmRelease = @(@($nmOut.cards)[0].sources | Where-Object { $_.kind -ceq 'release' })
Assert-True 'plans by version: a card whose line is V1.9.0, no release tag, is not counted in plan v1.9.0 and its chip shows its own line' ($nmOut.total -eq 0 -and $nmRelease.Count -eq 1 -and [string]$nmRelease[0].text -ceq (Format-P20ReleasesWord 'sourceReleaseOther' @{ tag = 'V1.9.0' })) "$($nmOut.total) $(($nmRelease | ForEach-Object { $_.text }) -join '|')"
# How a card joins its issue, and that Releases applies no billing filter: the shared table
# (fixtures/rituals/card-issue-join.json; Tests/test_rituals.py holds the three readers that
# have a Python half, and Releases has none). A not-billable card joins like any other.
$cijTable = [System.IO.File]::ReadAllText((Join-Path $PSScriptRoot 'fixtures/rituals/card-issue-join.json')) | ConvertFrom-Json
Assert-True 'the join table says Releases applies no billing filter' (-not [bool]$cijTable.readers.releases.billingFilter)
$cijCards = @($cijTable.cards | ForEach-Object { @{ id = [string]$_.id; file = [string]$_.file; folder = 'current'; title = [string]$_.title; release = [string]$_.release; created = ''; status = 'Active'; state = 'noCommit'; shippedIn = ''; billable = [bool]$_.billable } })
$cijTracker = @{ ok = $true; why = ''; milestones = @(@{ title = 'Sprint 4'; number = 1; url = 'u'; issues = @($cijTable.issues | ForEach-Object { @{ number = [int]$_.number; title = [string]$_.title; state = 'open'; url = "https://x/$($_.number)" } }) }) }
$cijOut = Invoke-P20ReleasePlan -Cards $cijCards -Files $jnFiles -Tags $mtTags -Prefix 'tk' -Tracker $cijTracker -Repo 'a/b'
$cijJoined = @($cijOut.cards | Where-Object { $_.file -and $null -ne $_.issue } | ForEach-Object { "$($_.issue)=$($_.id)" } | Sort-Object) -join ';'
$cijAlone = @($cijOut.cards | Where-Object { $_.file -and $null -eq $_.issue } | ForEach-Object { [string]$_.id } | Sort-Object) -join ','
$cijWantJoined = @($cijTable.readers.releases.joined.PSObject.Properties | Sort-Object { [int]$_.Name } | ForEach-Object { "$($_.Name)=$($_.Value -join ',')" }) -join ';'
$cijWantAlone = @($cijTable.readers.releases.alone | ForEach-Object { [string]$_ } | Sort-Object) -join ','
Assert-True 'Releases joins a card to its issue on the id, a not-billable card included' ($cijJoined -ceq $cijWantJoined) "$cijJoined want $cijWantJoined"
Assert-True 'and a card with no issue, a short id and a not-billable one with no issue are cards alone' ($cijAlone -ceq $cijWantAlone) "$cijAlone want $cijWantAlone"
$spFile = @{ 'releases/v1-9-0.md' = "# v1.9.0`n" }
$spTitles = @(Get-P20PlanTitles -Cards $spCards -Files $spFile)
Assert-True 'plans by version: one title a version, in the plan file''s spelling where there is a file' ($spTitles.Count -eq 1 -and [string]$spTitles[0].title -ceq 'v1.9.0') (($spTitles | ForEach-Object { $_.title }) -join ',')

# -- The shared Releases table's counts agree with its notes ----------------------------
# Tests/fixtures/rituals/releases.json is what the verb prints, so every row in it that
# carries a changelog count and notes -- the release in progress and each tag, in every
# read -- must be one the verb could print: the count is the entries its notes list
# (Read-P20NextRelease and Read-P20ReleaseNotes count the same dash lines they group),
# and a null count, a part that could not be read, lists none.
$countDrift = {
    param($Reads)
    $out = New-Object System.Collections.Generic.List[string]
    $rows = 0
    $walk = $null
    $walk = {
        param($Node, [string]$Where)
        if ($null -eq $Node) { return }
        if ($Node -is [System.Array]) { $i = 0; foreach ($n in $Node) { & $walk $n "$Where[$i]"; $i++ }; return }
        if ($Node -isnot [System.Management.Automation.PSCustomObject]) { return }
        $names = @($Node.PSObject.Properties | ForEach-Object { $_.Name })
        if ($names -contains 'entries' -and $names -contains 'notes' -and -not ($Node.entries -is [System.Array])) {
            $script:countRows++
            $listed = 0
            foreach ($g in @($Node.notes)) { $listed += @($g.entries).Count }
            if ($null -eq $Node.entries) { if ($listed -ne 0) { $out.Add("$Where`: no count, but its notes list $listed") } }
            elseif ([int]$Node.entries -ne $listed) { $out.Add("$Where`: entries $($Node.entries), but its notes list $listed") }
        }
        foreach ($p in @($Node.PSObject.Properties)) { if ($p.Name -ne 'notes') { & $walk $p.Value "$Where.$($p.Name)" } }
    }
    $script:countRows = 0
    foreach ($p in @($Reads.PSObject.Properties)) { & $walk $p.Value $p.Name }
    return [pscustomobject]@{ drift = @($out); rows = $script:countRows }
}
$sharedReads = (Get-Content -LiteralPath (Join-Path $pkgRoot 'Tests/fixtures/rituals/releases.json') -Raw -Encoding UTF8 | ConvertFrom-Json).reads
$counted = & $countDrift $sharedReads
Assert-True "the shared Releases table: every count is the entries its notes list ($($counted.rows) rows, the release in progress and each tag of every read)" ($counted.rows -gt 0 -and @($counted.drift).Count -eq 0) (@($counted.drift) -join '; ')
$skewed = (Get-Content -LiteralPath (Join-Path $pkgRoot 'Tests/fixtures/rituals/releases.json') -Raw -Encoding UTF8 | ConvertFrom-Json).reads
$plannedListed = 0
foreach ($g in @($skewed.planned.next.notes)) { $plannedListed += @($g.entries).Count }
$tagListed = 0
foreach ($g in @(@($skewed.shipped.tags)[0].notes)) { $tagListed += @($g.entries).Count }
$skewed.planned.next.entries = $plannedListed + 1
@($skewed.shipped.tags)[0].entries = $null
$skewDrift = @((& $countDrift $skewed).drift)
Assert-True 'the shared Releases table''s check has teeth: a count one past its notes, and a null count beside notes, each named' ($skewDrift.Count -eq 2 -and $tagListed -gt 0 -and @($skewDrift | Where-Object { $_ -ceq "planned.next: entries $($plannedListed + 1), but its notes list $plannedListed" }).Count -eq 1 -and @($skewDrift | Where-Object { $_ -ceq "shipped.tags[0]: no count, but its notes list $tagListed" }).Count -eq 1) ($skewDrift -join '; ')

# The tracker read behind it: gh stood in for by a table of answers, keyed by what
# is read (the milestones, or one milestone's issues); every call is recorded.
function Invoke-WrapRead {
    param([hashtable]$Answers, [string[]]$Titles, [switch]$All)
    $script:wrapCalls = New-Object System.Collections.Generic.List[string]
    function Invoke-P20TrackerRead {
        param([string]$Tool, [string[]]$GhArgs)
        [void]$script:wrapCalls.Add($Tool + ' ' + ($GhArgs -join ' '))
        $key = 'list'
        if (($GhArgs -join ' ') -match 'repos/[^ ]+/issues') { $key = 'issues ' + (@($GhArgs | Where-Object { $_ -like 'milestone=*' })[0]) }
        $a = $Answers[$key]
        if ($null -eq $a) { $a = @{ Code = 0; Out = @() } }
        $err = @()
        if ($a.ContainsKey('Err')) { $err = @($a.Err) }
        return [pscustomobject]@{ Code = $a.Code; Out = @($a.Out); Err = $err; Lines = @($a.Out) + $err }
    }
    # -All: the read behind the milestones a shipped release reached, every milestone.
    if ($All) { return (Read-P20RepoMilestones -Repo 'acme/widgets') }
    return (Read-P20PlanMilestones -Repo 'acme/widgets' -Titles $Titles)
}
# --paginate with --jq map(tojson)[]: one milestone object a line, every page's.
$msList = @('{"title":"Sprint 4","number":4,"html_url":"https://github.com/acme/widgets/milestone/4","state":"open"}', '{"title":"Sprint 5","number":5,"html_url":"https://github.com/acme/widgets/milestone/5","state":"closed"}')
$wr = Invoke-WrapRead @{
    'list'               = @{ Code = 0; Out = $msList }
    'issues milestone=4' = @{ Code = 0; Out = @('{"number":412,"title":"Open one","state":"open","html_url":"https://github.com/acme/widgets/issues/412"}', '{"number":413,"title":"A pull request","state":"closed","html_url":"x","pull_request":{}}', '{"number":410,"title":"Closed one","state":"closed","html_url":"https://github.com/acme/widgets/issues/410"}') }
} @('Sprint 4', 'Sprint 99')
$wrRows = @($wr.milestones | ForEach-Object { "$($_.title)#$($_.number):" + (@($_.issues | ForEach-Object { "$($_.number)/$($_.state)" }) -join ',') })
Assert-True 'the tracker read: the found milestone with its issues, open and closed, a pull request left out; a title the repository lacks not found' ($wr.ok -and ($wrRows -join ' ') -ceq 'Sprint 4#4:412/open,410/closed') ($wrRows -join ' ')
Assert-True 'the tracker read: one read of every page of the milestones and one of the found milestone''s issues, each a GET with its query as -f/-F fields and never in the path' ($script:wrapCalls.Count -eq 2 -and $script:wrapCalls[0] -ceq 'gh api --method GET --paginate repos/acme/widgets/milestones -f state=all -F per_page=100 --jq map(tojson)[]' -and $script:wrapCalls[1] -ceq 'gh api --method GET --paginate repos/acme/widgets/issues -f milestone=4 -f state=all -F per_page=100 --jq map(tojson)[]' -and -not (@($script:wrapCalls) -join ' ').Contains('?')) (@($script:wrapCalls) -join ' | ')
# Two pages: a hundred milestones on the first, the one asked for on the second --
# gh --paginate answers both, one object a line, and the title is found.
$twoPages = @(1..100 | ForEach-Object { '{"title":"Old ' + $_ + '","number":' + $_ + ',"html_url":"https://github.com/acme/widgets/milestone/' + $_ + '","state":"closed"}' }) + @('{"title":"Sprint 101","number":101,"html_url":"https://github.com/acme/widgets/milestone/101","state":"open"}')
$wr = Invoke-WrapRead @{
    'list'                 = @{ Code = 0; Out = $twoPages }
    'issues milestone=101' = @{ Code = 0; Out = @('{"number":7,"title":"On page two","state":"open","html_url":"https://github.com/acme/widgets/issues/7"}') }
} @('Sprint 101')
$wrRows = @($wr.milestones | ForEach-Object { "$($_.title)#$($_.number):" + (@($_.issues | ForEach-Object { "$($_.number)/$($_.state)" }) -join ',') })
Assert-True 'the tracker read, two pages: a milestone past the first hundred is found, and its issues read' ($wr.ok -and ($wrRows -join ' ') -ceq 'Sprint 101#101:7/open' -and $script:wrapCalls.Count -eq 2) ($wrRows -join ' ')
foreach ($case in @(
        @('gh not on the PATH', @{ 'list' = @{ Code = 127; Out = @(); Err = @('gh is not installed, or not on the PATH, so it was not run.') } }, 'gh is not installed here'),
        @('gh signed out', @{ 'list' = @{ Code = 4; Out = @(); Err = @('To get started with GitHub CLI, please run:  gh auth login') } }, 'gh did not answer: To get started with GitHub CLI, please run:  gh auth login'),
        @('gh silent', @{ 'list' = @{ Code = 1; Out = @(); Err = @() } }, 'gh did not answer'),
        @('not JSON', @{ 'list' = @{ Code = 0; Out = @('<html>') } }, 'gh answered with something that is not JSON'),
        @('the issues read failing', @{ 'list' = @{ Code = 0; Out = $msList }; 'issues milestone=4' = @{ Code = 1; Out = @(); Err = @('HTTP 502') } }, 'gh did not answer: HTTP 502'))) {
    $wr = Invoke-WrapRead $case[1] @('Sprint 4')
    Assert-True "the tracker read: $($case[0]) is not ok, and says why: '$($case[2])'" ($wr.ok -eq $false -and $wr.why -ceq $case[2]) "$($wr.ok) [$($wr.why)]"
}
# The read behind the milestones a shipped release reached: every milestone, and one
# read of every issue with a milestone, each to its milestone by number, a pull request
# left out, each issue's close kept as a moment.
$wr = Invoke-WrapRead -All @{
    'list'               = @{ Code = 0; Out = $msList }
    'issues milestone=*' = @{ Code = 0; Out = @('{"number":412,"title":"Open one","state":"open","html_url":"https://github.com/acme/widgets/issues/412","closed_at":null,"milestone":{"number":4}}', '{"number":413,"title":"A pull request","state":"closed","html_url":"x","pull_request":{},"closed_at":"2026-11-02T10:00:00Z","milestone":{"number":4}}', '{"number":510,"title":"Closed one","state":"closed","html_url":"https://github.com/acme/widgets/issues/510","closed_at":"2026-11-03T10:00:00+02:00","milestone":{"number":5}}') }
}
$wrRows = @($wr.milestones | ForEach-Object { "$($_.title)#$($_.number):" + (@($_.issues | ForEach-Object { "$($_.number)/$($_.state)/$($_.closedAt)" }) -join ',') })
Assert-True 'the reached read: every milestone with its issues, a pull request left out, each close a UTC moment and an open issue none' ($wr.ok -and ($wrRows -join ' ') -ceq 'Sprint 4#4:412/open/ Sprint 5#5:510/closed/2026-11-03T08:00:00Z') ($wrRows -join ' ')
Assert-True 'the reached read: one read of every page of the milestones and one of every issue with a milestone, each a GET with its query as -f/-F fields' ($script:wrapCalls.Count -eq 2 -and $script:wrapCalls[1] -ceq 'gh api --method GET --paginate repos/acme/widgets/issues -f milestone=* -f state=all -F per_page=100 --jq map(tojson)[]') (@($script:wrapCalls) -join ' | ')
$wr = Invoke-WrapRead -All @{ 'list' = @{ Code = 0; Out = @() } }
Assert-True 'the reached read: a repository with no milestone asks for no issue' ($wr.ok -and @($wr.milestones).Count -eq 0 -and $script:wrapCalls.Count -eq 1) (@($script:wrapCalls) -join ' | ')
$wr = Invoke-WrapRead -All @{ 'list' = @{ Code = 0; Out = $msList }; 'issues milestone=*' = @{ Code = 1; Out = @(); Err = @('HTTP 502') } }
Assert-True 'the reached read: the issues read failing is not ok, and says why' ($wr.ok -eq $false -and $wr.why -ceq 'gh did not answer: HTTP 502') $wr.why
# The plan's wrapped milestones taken from that same answer, so a read with both lists
# the milestones once: each wrapped title the repository has, in the plan's order, with
# its issues; a title it lacks not found; a failed read failed with its reason.
$repoRead = @{ ok = $true; why = ''; milestones = @(@{ title = 'Sprint 4'; number = 4; url = 'u4'; issues = @(@{ number = 412; state = 'open' }) }, @{ title = 'Sprint 5'; number = 5; url = 'u5'; issues = @() }) }
$sel = Select-P20PlanMilestones -Read $repoRead -Titles @('Sprint 5', 'Sprint 99', 'Sprint 4')
$selRows = @($sel.milestones | ForEach-Object { "$($_.title)#$($_.number):$(@($_.issues).Count)" })
Assert-True 'the plan''s milestones from the shared read: the wrapped titles it has, in the plan''s order, with their issues' ($sel.ok -and ($selRows -join ' ') -ceq 'Sprint 5#5:0 Sprint 4#4:1') ($selRows -join ' ')
$sel = Select-P20PlanMilestones -Read @{ ok = $false; why = 'gh did not answer'; milestones = @() } -Titles @('Sprint 4')
Assert-True 'the plan''s milestones from the shared read: a failed read is failed, with its reason' ($sel.ok -eq $false -and $sel.why -ceq 'gh did not answer') $sel.why

$noPlan = Invoke-P20ReleasePlan -Cards @() -Files @{} -Tags $planTags -Prefix 'tk'
Assert-True 'no plan: no tag, no cards, and the sentence that starts one' ($null -eq $noPlan.tag -and @($noPlan.cards).Count -eq 0 -and $noPlan.planLine -ceq 'No plan for the next release yet: tkPlan <id> -Milestone <major>.<minor>.<patch>, with or without a leading v, starts one.') $noPlan.planLine

# The suggested version: the shared table (Tests/fixtures/rituals/suggested-version.json),
# one row per input the rule distinguishes, run through the CLI's own rule.
$suggestTable = Get-Content -LiteralPath (Join-Path $pkgRoot 'Tests/fixtures/rituals/suggested-version.json') -Raw -Encoding UTF8 | ConvertFrom-Json
foreach ($row in @($suggestTable.rows)) {
    $rowTags = @(ConvertFrom-P20TagRefs -Lines @($row.tags))
    $rowCounts = $null
    if ($null -ne $row.files) {
        $rowLines = @()
        foreach ($f in @($row.files.PSObject.Properties)) { foreach ($l in @($f.Value)) { $rowLines += ('refs/heads/main:changelog.d/' + $f.Name + ':' + $l) } }
        $rowCounts = Get-P20EntryKindCounts -EntryLines $rowLines
    }
    $rowMaintenance = ''
    if ($null -ne $row.PSObject.Properties['maintenance']) { $rowMaintenance = [string]$row.maintenance }
    $got = Get-P20SuggestedVersion -Tags $rowTags -Counts $rowCounts -Maintenance $rowMaintenance
    $want = $row.expect
    $gotCounts = 'null'
    if ($null -ne $got.counts) { $gotCounts = (@($got.counts.Keys | ForEach-Object { "$_=$($got.counts[$_])" }) -join ',') }
    $wantCounts = 'null'
    if ($null -ne $want.counts) { $wantCounts = (@($want.counts.PSObject.Properties | ForEach-Object { "$($_.Name)=$($_.Value)" }) -join ',') }
    $gotRow = "$($got.version)|$($got.bump)|$gotCounts|$($got.line)"
    $wantRow = "$($want.version)|$($want.bump)|$wantCounts|$($want.line)"
    Assert-True "the suggested version: $($row.name) reads '$($want.line)'" ($gotRow -ceq $wantRow -and ($null -eq $got.version) -eq ($null -eq $want.version)) $gotRow
}
Assert-True 'the suggested version: the table has a row for each input the rule distinguishes' ((@($suggestTable.rows | ForEach-Object { $_.name }) -join ',') -ceq 'removed,added,fixedOnly,changedOnly,mixed,noEntries,noTag,rcNewer,notRead,noVTag,zeroAdded,zeroRemoved,outOfOrder,maintenanceFixed,maintenanceAdded,maintenanceNoLineTag,maintenanceNoTag')

# A release's notes: its CHANGELOG.md section's entries, and changelog.d/'s.
$changelog = "# Changelog`n`n## [Unreleased]`n`n- waiting, not 1.1.0's`n`n## [1.10.0] - 2026-11-30`n`n- not 1.1.0's either`n`n## [1.1.0] - 2026-11-20`n`n### Added`n`n- one`n  wrapped onto a second line`n- two`n`n### Fixed`n`n- three`n-not a dash and a space`n`n## [1.0.0] - 2026-10-01`n`n- the first`n"
foreach ($row in @(
        # label, text, version, expected ('' for none)
        @('the section''s dash lines, wrapped lines and ### headings not counted, up to the next ## heading', $changelog, '1.1.0', '3'),
        @('1.1.0 is not 1.10.0: the heading is matched whole', $changelog, '1.10.0', '1'),
        @('the last section runs to the end', $changelog, '1.0.0', '1'),
        @('CRLF reads the same', ($changelog -replace "`n", "`r`n"), '1.1.0', '3'),
        @('no section for the version is none, never 0', $changelog, '2.0.0', ''),
        @('a section with no entries is 0', "## [3.0.0] - 2026-12-01`n`n### Added`n`n## [2.0.0]`n- x`n", '3.0.0', '0'),
        @('an empty file is none', '', '1.0.0', ''),
        @('[Unreleased] is read by the same rule: the entries written by hand, waiting', $changelog, 'Unreleased', '1'))) {
    $got = Get-P20ChangelogEntryCount -Text $row[1] -Version $row[2]
    Assert-True "the CHANGELOG.md count: $($row[0])" ("$got" -ceq $row[3]) "$got"
}
foreach ($row in @(
        # label, git grep -c lines, expected
        @('one entry a file', @('refs/heads/main:changelog.d/214.added.md:1', 'refs/heads/main:changelog.d/215.fixed.md:1'), 2),
        @('a file holding two entries counts two, as a shipped release would', @('refs/heads/main:changelog.d/214.added.md:1', 'refs/heads/main:changelog.d/216.changed.md:2'), 3),
        @('README.md''s dash lines are not entries', @('refs/heads/main:changelog.d/README.md:6', 'refs/heads/main:changelog.d/214.added.md:1'), 1),
        @('a file that is not .md is not an entry', @('refs/heads/main:changelog.d/notes.txt:4'), 0),
        @('nothing matched is none waiting', @(), 0))) {
    $got = Get-P20EntryDirCount -Lines $row[1]
    Assert-True "changelog.d/: $($row[0])" ($got -eq $row[2]) "$got"
}
foreach ($row in @(@(0, 'no changelog entries'), @(1, '1 changelog entry'), @(4, '4 changelog entries'))) {
    Assert-True "the count's words: $($row[0]) reads '$($row[1])'" ((Format-P20EntriesWord $row[0]) -ceq $row[1])
}
Assert-True 'a release''s page: the tag''s GitHub Release' ((Get-P20ReleaseUrl -Repo 'acme/widgets' -Tag 'v1.1.0') -ceq 'https://github.com/acme/widgets/releases/tag/v1.1.0')
Assert-True 'the release in progress: the compare view from the last tag to main' ((Get-P20NextReleaseUrl -Repo 'acme/widgets' -Since 'v1.1.0') -ceq 'https://github.com/acme/widgets/compare/v1.1.0...main')
Assert-True 'the release in progress with no tag: main''s commits' ((Get-P20NextReleaseUrl -Repo 'acme/widgets') -ceq 'https://github.com/acme/widgets/commits/main')
Assert-True 'the release in progress on master: the compare view to master' ((Get-P20NextReleaseUrl -Repo 'acme/widgets' -Since 'v1.1.0' -Branch 'master') -ceq 'https://github.com/acme/widgets/compare/v1.1.0...master')
Assert-True 'with no tag on master: master''s commits' ((Get-P20NextReleaseUrl -Repo 'acme/widgets' -Branch 'master') -ceq 'https://github.com/acme/widgets/commits/master')

# A read that fails is a null count and a sentence, never 0: git stood in for by a
# table of answers, keyed by the subcommand (a function here shadows the reader).
function Invoke-NextWith {
    param([hashtable]$Answers)
    function Invoke-P20TrackerRead {
        param([string]$Tool, [string[]]$GitArgs)
        $verb = [string]$GitArgs[2]
        # `git grep -e ^` (the entries' lines) may answer apart from `git grep -c`.
        if ($verb -eq 'grep' -and [string]$GitArgs[3] -eq '-e' -and $Answers.ContainsKey('grep-lines')) { $verb = 'grep-lines' }
        $a = $Answers[$verb]
        if ($null -eq $a) { $a = @{ Code = 0; Out = @() } }
        $err = @()
        if ($a.ContainsKey('Err')) { $err = @($a.Err) }
        return [pscustomobject]@{ Code = $a.Code; Out = @($a.Out); Err = $err; Lines = @($a.Out) + $err }
    }
    $tags = @(@{ tag = 'v1.1.0'; date = '2026-11-20'; version = (Get-P20ReleaseVersion 'v1.1.0') })
    return (Read-P20NextRelease -Root '/nowhere' -Repo 'acme/widgets' -Tags $tags)
}
$ok = @{
    'symbolic-ref' = @{ Code = 1; Out = @() }
    'rev-parse'    = @{ Code = 0; Out = @('abc') }
    'merge-base'   = @{ Code = 0; Out = @() }
    'rev-list'     = @{ Code = 0; Out = @('5') }
    'ls-tree'      = @{ Code = 0; Out = @('7.added.md') }
    'grep'         = @{ Code = 0; Out = @('refs/heads/main:changelog.d/7.added.md:2') }
    'show'         = @{ Code = 0; Out = @('## [Unreleased]', '', '- by hand') }
}
$with = { param($Key, $Answer) $t = @{}; foreach ($k in $ok.Keys) { $t[$k] = $ok[$k] }; $t[$Key] = $Answer; return $t }
$n = Invoke-NextWith $ok
Assert-True 'the counts when every read answers: commits, changelog.d/ and [Unreleased] together' ($n.commits -eq 5 -and $n.entries -eq 3 -and $n.branch -ceq 'main') "$($n.commits) $($n.entries) $($n.branch)"
$n = Invoke-NextWith (& $with 'grep' @{ Code = 0; Out = @('refs/heads/main:changelog.d/7.added.md:- seven') })
Assert-True 'the suggested version: from the changelog.d/ entries by kind, the newest tag bumped' ($n.suggested.version -ceq 'v1.2.0' -and $n.suggested.line -ceq 'Suggested version: v1.2.0 (minor, from 1 added entry)') "$($n.suggested.version) $($n.suggested.line)"
$n = Invoke-NextWith (& $with 'grep' @{ Code = 2; Out = @() })
Assert-True 'the suggested version: entries that could not be read suggest nothing and say nothing more' ($null -eq $n.suggested.version -and $null -eq $n.suggested.counts -and $n.suggested.line -ceq '') "$($n.suggested.version) [$($n.suggested.line)]"
$n = Invoke-NextWith (& $with 'grep-lines' @{ Code = 128; Out = @() })
Assert-True 'the entries'' lines failing after their count: a failed read, the entries line says why, and no suggestion' ($null -eq $n.entries -and $n.entriesLine -ceq 'the changelog entries could not be counted' -and $null -eq $n.suggested.version -and $null -eq $n.suggested.counts -and $n.suggested.line -ceq '') "$($n.entries) $($n.entriesLine) [$($n.suggested.line)]"
$n = Invoke-NextWith (& $with 'grep' @{ Code = 1; Out = @() })
Assert-True 'the suggested version: nothing in changelog.d/ is its sentence' ($null -eq $n.suggested.version -and $n.suggested.line -ceq 'No suggested version: nothing is waiting in changelog.d/.') "$($n.suggested.line)"
$n = Invoke-NextWith (& $with 'ls-tree' @{ Code = 128; Out = @() })
Assert-True 'the suggested version: no changelog.d/ on the branch suggests nothing and adds no sentence of its own' ($null -eq $n.suggested.version -and $null -eq $n.suggested.counts -and $n.suggested.line -ceq '') "$($n.suggested.line)"
$n = Invoke-NextWith (& $with 'merge-base' @{ Code = 1; Out = @() })
Assert-True 'the suggested version: a branch behind its tag suggests nothing, the read''s sentence says why' ($null -eq $n.suggested.version -and $n.suggested.line -ceq '') "$($n.suggested.line)"
$n = Invoke-NextWith (& $with 'rev-list' @{ Code = 128; Out = @() })
Assert-True 'rev-list --count failing: commits null and a sentence, never 0' ($null -eq $n.commits -and $n.commitsLine -ceq 'the commits could not be counted' -and $n.entries -eq 3) "$($n.commits) $($n.commitsLine)"
$n = Invoke-NextWith (& $with 'merge-base' @{ Code = 128; Out = @() })
Assert-True 'merge-base failing: commits null and a sentence' ($null -eq $n.commits -and $n.commitsLine -ceq 'the commits could not be counted' -and $n.behind -eq $false) "$($n.commits) $($n.commitsLine)"
$n = Invoke-NextWith (& $with 'grep' @{ Code = 2; Out = @() })
Assert-True 'git grep failing (exit 2): entries null and a sentence, never 0' ($null -eq $n.entries -and $n.entriesLine -ceq 'the changelog entries could not be counted' -and $n.commits -eq 5) "$($n.entries) $($n.entriesLine)"
$n = Invoke-NextWith (& $with 'grep' @{ Code = 1; Out = @() })
Assert-True 'git grep matching nothing (exit 1): no changelog.d/ entries, [Unreleased]''s still counted' ($n.entries -eq 1 -and $n.entriesLine -ceq '1 changelog entry') "$($n.entries) $($n.entriesLine)"
$n = Invoke-NextWith (& $with 'show' @{ Code = 128; Out = @(); Err = @('fatal: bad object') })
Assert-True 'CHANGELOG.md unreadable: entries null and a sentence' ($null -eq $n.entries -and $n.entriesLine -ceq 'the changelog entries could not be counted') "$($n.entries) $($n.entriesLine)"
$n = Invoke-NextWith (& $with 'show' @{ Code = 128; Out = @(); Err = @("fatal: path 'CHANGELOG.md' does not exist in 'refs/heads/main'") })
Assert-True 'no CHANGELOG.md on the branch: changelog.d/ alone' ($n.entries -eq 2) "$($n.entries)"
$n = Invoke-NextWith (& $with 'merge-base' @{ Code = 1; Out = @() })
Assert-True 'the newest tag not on the branch: behind, nothing counted, one sentence' ($n.behind -eq $true -and $null -eq $n.commits -and $null -eq $n.entries -and $n.commitsLine -ceq 'this clone''s main is behind v1.1.0, so the release in progress cannot be read until main is pulled' -and $n.entriesLine -ceq '') "$($n.commitsLine)|$($n.entriesLine)"
$n = Invoke-NextWith (& $with 'symbolic-ref' @{ Code = 0; Out = @('origin/trunk') })
Assert-True 'origin/HEAD names the default branch, origin/ taken off' ($n.branch -ceq 'trunk' -and $n.url -ceq 'https://github.com/acme/widgets/compare/v1.1.0...trunk' -and $n.closing -ceq 'From v1.1.0 to the tip of trunk. The tag moves this release to Shipped.') "$($n.branch) $($n.url)"


# -- 2. Typed ------------------------------------------------------------------------
$scratch = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-releases-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
$pkg = Join-Path $scratch 'pkg'
$hub = Join-Path $scratch 'hub'
$logDir = Join-Path $scratch 'log'
$clone = Join-Path $scratch 'widgets'
$plain = Join-Path $scratch 'plain'
$trunk = Join-Path $scratch 'trunk'
$mastered = Join-Path $scratch 'mastered'
$behind = Join-Path $scratch 'behind'
$nobranch = Join-Path $scratch 'nobranch'
$dated = Join-Path $scratch 'dated'
$planned = Join-Path $scratch 'planned'
$patched = Join-Path $scratch 'patched'
$wrapped = Join-Path $scratch 'wrapped'
$walks = Join-Path $scratch 'walks'
$split = Join-Path $scratch 'split'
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
    # One commit on the clone's branch; returns its 7-character hash. -Files
    # writes more: a path under the clone -> its text.
    param([string]$Path, [string]$Name, [hashtable]$Files = @{})
    [System.IO.File]::WriteAllText((Join-Path $Path "$Name.txt"), "$Name`n", $utf8)
    foreach ($rel in @($Files.Keys)) {
        $file = Join-Path $Path $rel
        New-Item -ItemType Directory -Path (Split-Path $file -Parent) -Force | Out-Null
        [System.IO.File]::WriteAllText($file, [string]$Files[$rel], $utf8)
    }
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

function New-PlanCard {
    # A card with a release line, its own Created day and any lines under its Git
    # section: a commit bullet, a PR URL.
    param([string]$Space, [string]$Folder, [string]$FileName, [string]$Heading, [string]$Release, [string]$Created = '2026-10-01', [string[]]$Lines = @())
    $dir = Join-Path $hub "$Space/$Folder"
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $text = "# $Heading`n`n**Release:** $Release`n`n## Git`n" + (@($Lines | ForEach-Object { "$_`n" }) -join '') + "`n---`n`n**Created:** $Created`n"
    [System.IO.File]::WriteAllText((Join-Path $dir $FileName), $text, $utf8)
}

function New-OrderFile {
    param([string]$Space, [string]$Folder, [string]$Name, [string]$Text)
    $dir = Join-Path $hub "$Space/$Folder"
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $dir $Name), $Text, $utf8)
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
    param([string]$Snippet, [bool]$On = $true, [string]$Gh = '$global:LASTEXITCODE = 1; return ''''')
    $features = '{}'
    if ($On) { $features = '{ "solitaireAgile": true }' }
    $local = "{ `"promptsRoot`": `"$($hub -replace '\\', '/')`", `"activeSpace`": `"widgets`", `"quietStart`": true, `"features`": $features, " +
    "`"spaceCheckouts`": { `"widgets`": { `"path`": `"$($clone -replace '\\', '/')`" }, `"plain`": { `"path`": `"$($plain -replace '\\', '/')`" }, `"trunk`": { `"path`": `"$($trunk -replace '\\', '/')`" }, " +
    "`"mastered`": { `"path`": `"$($mastered -replace '\\', '/')`" }, `"behind`": { `"path`": `"$($behind -replace '\\', '/')`" }, `"nobranch`": { `"path`": `"$($nobranch -replace '\\', '/')`" }, `"planned`": { `"path`": `"$($planned -replace '\\', '/')`" }, `"patched`": { `"path`": `"$($patched -replace '\\', '/')`" }, `"wrapped`": { `"path`": `"$($wrapped -replace '\\', '/')`" }, `"walks`": { `"path`": `"$($walks -replace '\\', '/')`" }, `"split`": { `"path`": `"$($split -replace '\\', '/')`" } } }"
    [System.IO.File]::WriteAllText((Join-Path $pkg 'config.local.json'), $local, $utf8)
    $q = { param($p) $p -replace "'", "''" }
    $body = @"
`$env:PSModulePath = '$(& $q $pkg)'
`$env:PROMPTS_ROOT = ''
`$env:WS_ROOT = ''
`$env:P20_USAGE_LOG_DIR = '$(& $q $logDir)'
Get-ChildItem Env: | Where-Object { `$_.Name -like 'TEAMS_WEBHOOK_*' } | ForEach-Object { Remove-Item "Env:\`$(`$_.Name)" -ErrorAction SilentlyContinue }
function global:gh { $Gh }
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

# A clone is built with fixed commit days through this variable; the value the shell held
# before is put back at the end, whether or not the suite finishes.
$priorCommitterDate = $env:GIT_COMMITTER_DATE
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
    { "slug": "trunk", "name": "Trunk", "status": "active", "promptsFolder": "trunk", "org": "https://github.com/acme/trunk" },
    { "slug": "mastered", "name": "Mastered", "status": "active", "promptsFolder": "mastered", "org": "https://github.com/acme/mastered" },
    { "slug": "behind", "name": "Behind", "status": "active", "promptsFolder": "behind", "org": "https://github.com/acme/behind" },
    { "slug": "nobranch", "name": "No branch", "status": "active", "promptsFolder": "nobranch", "org": "https://github.com/acme/nobranch" },
    { "slug": "planned", "name": "Planned", "status": "active", "promptsFolder": "planned", "org": "https://github.com/acme/planned" },
    { "slug": "patched", "name": "Patched", "status": "active", "promptsFolder": "patched", "org": "https://github.com/acme/patched" },
    { "slug": "wrapped", "name": "Wrapped", "status": "active", "promptsFolder": "wrapped", "org": "https://github.com/acme/wrapped" },
    { "slug": "walks", "name": "Walks", "status": "active", "promptsFolder": "walks", "org": "https://github.com/acme/walks" },
    { "slug": "split", "name": "Split", "status": "active", "promptsFolder": "split", "org": "https://github.com/acme/split" },
    { "slug": "gadgets", "name": "Gadgets", "status": "active", "promptsFolder": "gadgets", "org": "https://github.com/acme/gadgets" },
    { "slug": "board", "name": "Board", "status": "active", "promptsFolder": "board", "org": "https://dev.azure.com/acme-org" }
  ]
}
'@, $utf8)

    # The clone: a lightweight release tag, an -rc tag, an annotated release tag,
    # a commit no release holds, a tag that is no release and an -rc tag after
    # the last release.
    # v1.0.0's CHANGELOG.md has no section for it; v1.1.0's has three entries.
    # After the last release, changelog.d/ on main holds three entries in two
    # files (one holding two), its README.md and a file that is no entry.
    New-Clone -Path $clone -Origin 'https://github.com/acme/widgets.git'
    $c1 = Add-Commit $clone 'one' @{ 'CHANGELOG.md' = "# Changelog`n`n## [Unreleased]`n`n- not yet`n" }
    $null = Invoke-P20TestGit '-C' $clone 'tag' 'v1.0.0'
    $c2 = Add-Commit $clone 'two'
    $null = Invoke-P20TestGit '-C' $clone 'tag' 'v1.1.0-rc.1'
    $c3 = Add-Commit $clone 'three' @{ 'CHANGELOG.md' = "# Changelog`n`n## [Unreleased]`n`n## [1.1.0] - 2026-11-20`n`n### Added`n`n- one`n  wrapped`n- two`n`n### Fixed`n`n- three`n" }
    $null = Invoke-P20TestGit '-C' $clone 'tag' '-a' 'v1.1.0' '-m' 'Release 1.1.0'
    $c4 = Add-Commit $clone 'four'
    $null = Invoke-P20TestGit '-C' $clone 'tag' 'nightly'
    # A checkpoint cut since the last release: the release in progress's.
    $null = Invoke-P20TestGit '-C' $clone 'tag' 'v1.2.0-rc.1'
    $null = Add-Commit $clone 'five' @{ 'changelog.d/README.md' = "# changelog.d`n`n- not an entry`n"; 'changelog.d/7.added.md' = "- seven`n"; 'changelog.d/8.fixed.md' = "- eight`n- eight again, one file two entries`n"; 'changelog.d/notes.txt' = "- not an entry, not .md`n"; 'CHANGELOG.md' = "# Changelog`n`n## [Unreleased]`n`n- written by hand, waiting`n`n## [1.1.0] - 2026-11-20`n`n### Added`n`n- one`n  wrapped`n- two`n`n### Fixed`n`n- three`n" }
    Assert-True 'the scratch clone has its four commits' (@($c1, $c2, $c3, $c4 | Where-Object { $_ -match '^[0-9a-f]{7}$' }).Count -eq 4) "$c1 $c2 $c3 $c4"

    New-Clone -Path $plain -Origin 'https://github.com/acme/plain.git'
    $p1 = Add-Commit $plain 'only'

    # A clone whose branch is master, not main, with a release tag and no CHANGELOG.md.
    New-Clone -Path $trunk -Origin 'https://github.com/acme/trunk.git'
    $null = Invoke-P20TestGit '-C' $trunk 'symbolic-ref' 'HEAD' 'refs/heads/master'
    $null = Add-Commit $trunk 'first'
    $null = Invoke-P20TestGit '-C' $trunk 'tag' 'v0.1.0'
    $null = Add-Commit $trunk 'second'

    # origin/HEAD names master, and both main and master are local: master's counts.
    New-Clone -Path $mastered -Origin 'https://github.com/acme/mastered.git'
    $null = Add-Commit $mastered 'm1'
    $null = Invoke-P20TestGit '-C' $mastered 'tag' 'v1.0.0'
    $null = Add-Commit $mastered 'm2'
    $null = Invoke-P20TestGit '-C' $mastered 'checkout' '-q' '-b' 'master'
    $null = Add-Commit $mastered 'm3'
    $null = Add-Commit $mastered 'm4'
    $null = Invoke-P20TestGit '-C' $mastered 'update-ref' 'refs/remotes/origin/master' 'refs/heads/master'
    $null = Invoke-P20TestGit '-C' $mastered 'symbolic-ref' 'refs/remotes/origin/HEAD' 'refs/remotes/origin/master'

    # A clone that answers for its tags but not for one release's range: v1.2.0's parent commit is
    # missing from the object store, so its range read fails while v1.1.0's answers.
    New-Clone -Path $walks -Origin 'https://github.com/acme/walks.git'
    $w1 = Add-Commit $walks 'w1'
    $null = Invoke-P20TestGit '-C' $walks 'tag' 'v1.1.0'
    $null = Add-Commit $walks 'w2'
    $w3 = Add-Commit $walks 'w3'
    $null = Invoke-P20TestGit '-C' $walks 'tag' 'v1.2.0'
    $lostFull = ([string](Invoke-P20TestGit '-C' $walks 'rev-parse' 'v1.2.0~1').Out[0]).Trim()
    Remove-Item -LiteralPath (Join-Path $walks (".git/objects/{0}/{1}" -f $lostFull.Substring(0, 2), $lostFull.Substring(2))) -Force
    foreach ($card in @(
            @('201-early', "# Bug 201: Early`n`n- $w1 fix`n`n---`n`n**Created:** 2026-01-01`n"),
            @('202-in-the-lost-range', "# Bug 202: In the lost range`n`n- $w3 fix`n`n---`n`n**Created:** 2026-01-02`n"))) {
        New-Item -ItemType Directory -Path (Join-Path $hub 'walks/archive') -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $hub "walks/archive/$($card[0]).prompt.md"), $card[1], $utf8)
    }

    # A tag fetched that main does not have yet: tagged on a commit main lacks.
    New-Clone -Path $behind -Origin 'https://github.com/acme/behind.git'
    $null = Add-Commit $behind 'b1'
    $null = Invoke-P20TestGit '-C' $behind 'tag' 'v1.0.0'
    $null = Invoke-P20TestGit '-C' $behind 'checkout' '-q' '-b' 'upstream'
    $null = Add-Commit $behind 'b2' @{ 'changelog.d/9.added.md' = "- shipped already`n" }
    $null = Invoke-P20TestGit '-C' $behind 'tag' 'v2.0.0'
    $null = Invoke-P20TestGit '-C' $behind 'checkout' '-q' 'main'

    # Neither main nor master, and no origin/HEAD.
    New-Clone -Path $nobranch -Origin 'https://github.com/acme/nobranch.git'
    $null = Invoke-P20TestGit '-C' $nobranch 'symbolic-ref' 'HEAD' 'refs/heads/develop'
    $null = Add-Commit $nobranch 'd1'
    $null = Invoke-P20TestGit '-C' $nobranch 'tag' 'v0.1.0'

    # A clone read for its windows: a lightweight tag whose commit carries a dated heading
    # (one with CRLF endings), a lightweight tag with no changelog, an annotated tag with a
    # heading it must not read. The read is typed through Read-P20TagRefs, the git half.
    New-Clone -Path $dated -Origin 'https://github.com/acme/dated.git'
    $env:GIT_COMMITTER_DATE = '2026-10-01T12:00:00Z'
    $null = Add-Commit $dated 'd1'
    $null = Invoke-P20TestGit '-C' $dated 'tag' 'v1.0.0'
    $env:GIT_COMMITTER_DATE = '2026-11-20T12:00:00Z'
    $null = Add-Commit $dated 'd2' @{ 'CHANGELOG.md' = "# Changelog`r`n`r`n## [1.1.0] - 2026-11-22`r`n`r`n- two`r`n" }
    $null = Invoke-P20TestGit '-C' $dated 'tag' 'v1.1.0'
    $env:GIT_COMMITTER_DATE = '2026-12-01T12:00:00Z'
    $null = Add-Commit $dated 'd3' @{ 'CHANGELOG.md' = "## [1.2.0] - 2026-12-05`n" }
    $null = Invoke-P20TestGit '-C' $dated 'tag' '-a' 'v1.2.0' '-m' 'Release 1.2.0'
    $env:GIT_COMMITTER_DATE = $priorCommitterDate
    $dRead = (Read-P20TagRefs -Root $dated -Windows).tags
    $dEnds = @($dRead | Sort-Object { $_.version } | ForEach-Object { "$($_.tag)=$($_.annotated)/$($_.windowEnd)" }) -join ' '
    Assert-True 'a clone read: a lightweight tag with a dated heading ends at its day, one with no changelog at its commit, an annotated tag keeps its own time' ($dEnds -ceq 'v1.0.0=False/ v1.1.0=False/2026-11-22T23:59:59Z v1.2.0=True/') $dEnds

    # A Space with plans: v1.0.0 and v1.1.0 cut, a commit after them. The next
    # release is v1.2.0, the lowest plan above the newest tag; v1.3.0 is later, M2
    # no plan at all, and v0.9.0 a plan passed over when v1.0.0 was cut.
    # The two release commits carry fixed days, so each tag has a moment a milestone's
    # last close can fall either side of (a lightweight tag's moment is its commit's).
    New-Clone -Path $planned -Origin 'https://github.com/acme/planned.git'
    $env:GIT_COMMITTER_DATE = '2026-10-01T12:00:00Z'
    $q1 = Add-Commit $planned 'q1'
    $null = Invoke-P20TestGit '-C' $planned 'tag' 'v1.0.0'
    $env:GIT_COMMITTER_DATE = '2026-11-20T12:00:00Z'
    $q2 = Add-Commit $planned 'q2'
    $null = Invoke-P20TestGit '-C' $planned 'tag' 'v1.1.0'
    $env:GIT_COMMITTER_DATE = $priorCommitterDate
    # A checkpoint of the later plan: v1.3.0-rc.1 goes in v1.3.0's box, not the
    # release in progress's, though it is above every release tag.
    $null = Invoke-P20TestGit '-C' $planned 'tag' 'v1.3.0-rc.1'
    $q3 = Add-Commit $planned 'q3'
    New-OrderFile 'planned' 'releases' 'v1-2-0.md' "# v1.2.0`n`n**Theme:** the plan comes first`n**Created:** 2026-10-01`n`n## Order`n`n- 302`n- 301 waits in the backlog`n- 999`n"
    New-OrderFile 'planned' 'releases' 'v1-3-0.md' "# v1.3.0`n`n**Theme:** (not set)`n**Created:** 2026-10-02`n`n## Order`n`n- 310`n"
    New-OrderFile 'planned' 'releases' 'v1-1-0.md' "# v1.1.0`n`n**Theme:** what shipped first`n**Created:** 2026-09-01`n`n## Order`n`n- 307`n"
    New-OrderFile 'planned' 'milestones' 'm2.md' "# M2`n`n## Order`n`n- 311`n"
    New-PlanCard 'planned' 'backlog' 'Task301-planned.prompt.md' 'Task 301: Planned, waiting' 'v1.2.0'
    New-PlanCard 'planned' 'current' 'Task302-started.prompt.md' 'Task 302: Started' 'v1.2.0' -Lines @("- $q3 begun")
    New-PlanCard 'planned' 'archive' 'Task303-done.prompt.md' 'Task 303: Done already' 'v1.2.0' -Created '2026-10-05' -Lines @("- $q3 finished")
    New-PlanCard 'planned' 'current' 'Task304-review.prompt.md' 'Task 304: In review' 'v1.2.0' -Created '2026-10-03' -Lines @('PR URL: https://github.com/acme/planned/pull/4')
    New-PlanCard 'planned' 'current' 'Task305-carried-open.prompt.md' 'Task 305: Still open' 'v1.1.0'
    New-PlanCard 'planned' 'archive' 'Task306-carried-merged.prompt.md' 'Task 306: Merged after the tag' 'v1.0.0' -Lines @("- $q3 after v1.1.0")
    New-PlanCard 'planned' 'archive' 'Task307-shipped.prompt.md' 'Task 307: Shipped on time' 'v1.1.0' -Lines @("- $q2 in v1.1.0")
    New-PlanCard 'planned' 'archive' 'Task308-nothing-left.prompt.md' 'Task 308: Closed with no commit' 'v1.1.0'
    New-PlanCard 'planned' 'current' 'Task309-late.prompt.md' 'Task 309: Shipped a release late' 'v1.0.0' -Lines @("- $q2 in v1.1.0")
    New-PlanCard 'planned' 'backlog' 'Task310-later.prompt.md' 'Task 310: A later plan' 'v1.3.0'
    New-PlanCard 'planned' 'backlog' 'Task311-m2.prompt.md' 'Task 311: Not a plan' 'M2'
    New-PlanCard 'planned' 'current' 'Task312-old-plan.prompt.md' 'Task 312: A plan passed over' 'v0.9.0'
    # A patch cut after a later minor: v1.7.0, v1.8.0, then v1.7.1, each at its own commit's
    # day. A card still open on the v1.7.1 line was planned for v1.8.0, which was cut before
    # v1.7.1 existed, so it is never "Carried from v1.7.1" there.
    New-Clone -Path $patched -Origin 'https://github.com/acme/patched.git'
    $env:GIT_COMMITTER_DATE = '2026-09-01T12:00:00Z'
    $null = Add-Commit $patched 'p1'
    $null = Invoke-P20TestGit '-C' $patched 'tag' 'v1.7.0'
    $env:GIT_COMMITTER_DATE = '2026-10-01T12:00:00Z'
    $p2 = Add-Commit $patched 'p2'
    $null = Invoke-P20TestGit '-C' $patched 'tag' 'v1.8.0'
    # The patch is cut on a maintenance branch from v1.7.0, as a patch after a later minor is.
    $null = Invoke-P20TestGit '-C' $patched 'checkout' '-q' '-b' 'maint' 'v1.7.0'
    $env:GIT_COMMITTER_DATE = '2026-10-15T12:00:00Z'
    $null = Add-Commit $patched 'p3'
    $null = Invoke-P20TestGit '-C' $patched 'tag' 'v1.7.1'
    $env:GIT_COMMITTER_DATE = $priorCommitterDate
    New-PlanCard 'patched' 'current' 'Task71-open-on-the-patch.prompt.md' 'Task 71: Open on the patch plan' 'v1.7.1'
    New-PlanCard 'patched' 'archive' 'Task73-shipped-in-the-minor.prompt.md' 'Task 73: Shipped in the minor' 'v1.8.0' -Lines @("- $p2 in v1.8.0")
    # A fix on main and its backport on a maintenance branch, both on the card: v2.0.0 does not hold the
    # backport and v1.9.1 does not hold the fix.
    New-Clone -Path $split -Origin 'https://github.com/acme/split.git'
    $null = Add-Commit $split 's0'
    $null = Invoke-P20TestGit '-C' $split 'tag' 'v1.9.0'
    $null = Invoke-P20TestGit '-C' $split 'checkout' '-q' '-b' 'maint' 'v1.9.0'
    $sf = Add-Commit $split 'sf'
    $null = Invoke-P20TestGit '-C' $split 'tag' 'v1.9.1'
    $null = Invoke-P20TestGit '-C' $split 'checkout' '-q' 'main'
    $sm = Add-Commit $split 'sm'
    $null = Invoke-P20TestGit '-C' $split 'tag' 'v2.0.0'
    New-Card 'split' 'archive' 'Task81-fix-and-backport.prompt.md' 'Task 81: Fix and backport' @("- $sm the fix", "- $sf the backport")
    New-Card 'split' 'archive' 'Task82-backport-only.prompt.md' 'Task 82: Backport only' @("- $sf the backport")
    New-Card 'split' 'archive' 'Task83-main-only.prompt.md' 'Task 83: Main only' @("- $sm the fix")
    # Files that carry a card's id and are no card: a saved log and a note. Read as cards they would
    # give 83 a second release and 82 the main one; the rows below say they do not.
    New-Card 'split' 'archive' 'Task83-run1-009f8b85.txt' 'Task 83: A saved log' @("- $sf the backport")
    New-Card 'split' 'archive' 'Task82-backport-only.notes.md' 'Task 82: A note' @("- $sm the fix")
    # A plan named only by its file, in a clone with no tag: it is next, and no card names it.
    New-OrderFile 'plain' 'releases' 'v0-1-0.md' "# v0.1.0`n`n**Theme:** (not set)`n**Created:** 2026-10-01`n`n## Order`n`n- 999`n"
    New-PlanCard 'plain' 'backlog' 'Task202-later.prompt.md' 'Task 202: Two plans out' 'v0.2.0'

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

    # A plan that wraps GitHub milestones: v1.0.0 cut, the plan v1.1.0 names Sprint 4
    # (on the stubbed tracker) and Sprint 99 (not there), and lists issue 412 first.
    New-Clone -Path $wrapped -Origin 'https://github.com/acme/wrapped.git'
    $null = Add-Commit $wrapped 'w1'
    $null = Invoke-P20TestGit '-C' $wrapped 'tag' 'v1.0.0'
    New-OrderFile 'wrapped' 'releases' 'v1-1-0.md' "# v1.1.0`n`n**Theme:** (not set)`n**GitHub milestone:** Sprint 4`n**GitHub milestone:** Sprint 99`n**Created:** 2026-10-01`n`n## Order`n`n- 412`n- 501`n"
    New-PlanCard 'wrapped' 'current' '501-joined.prompt.md' 'Bug 501: The card of issue 501' 'v1.1.0' -Lines @('PR URL: https://github.com/acme/wrapped/pull/9')
    New-PlanCard 'wrapped' 'current' '502-elsewhere.prompt.md' 'Bug 502: Aimed at another release' 'v2.0.0'
    New-PlanCard 'wrapped' 'backlog' 'Task503-card-only.prompt.md' 'Task 503: A card with no issue' 'v1.1.0'
    New-PlanCard 'wrapped' 'current' '504-carried.prompt.md' 'Bug 504: Carried, and in the milestone' 'v1.0.0'

    $before = Get-Snapshot @($hub, (Join-Path $clone '.git'), (Join-Path $plain '.git'), (Join-Path $trunk '.git'), (Join-Path $mastered '.git'), (Join-Path $behind '.git'), (Join-Path $nobranch '.git'), (Join-Path $planned '.git'), (Join-Path $wrapped '.git'), (Join-Path $walks '.git'))

    # -- The text -----------------------------------------------------------------
    $r = Invoke-Verb 'tkReleases'
    Assert-True 'Releases: exit 0' ($r.Exit -eq '0') $r.All
    Assert-True 'the title names the Space' ($r.Inner -match '(?m)^Releases -- widgets$') $r.Inner
    Assert-True 'it says where it read and that nothing is fetched' ($r.Inner -match 'the clone of acme/widgets on this machine\. Nothing is fetched\.') $r.Inner
    Assert-True 'FETCH_HEAD absent: the tags may be behind, and the clone never fetched' ($r.Inner -match 'may be behind the remote: never fetched\.') $r.Inner
    Assert-True 'the release in progress first: its commits since the last tag, its waiting entries, its suggested version, where it runs' ($r.Inner -match '(?s)never fetched\.\n\nUnreleased  2 commits since v1\.1\.0  4 changelog entries\n  Suggested version: v1\.2\.0 \(minor, from 1 added and 2 fixed entries\)\n  No plan for the next release yet: tkPlan <id> -Milestone <major>\.<minor>\.<patch>, with or without a leading v, starts one\.\n  Checkpoint v1\.2\.0-rc\.1  \d{4}-\d{2}-\d{2}  2 cards\n    K7M2  Landed again\n    P4Q7  Not tagged yet\n  Release notes so far\n    Added\n      - seven\n    Fixed\n      - eight\n      - eight again, one file two entries\n    Other\n      - written by hand, waiting\n  From v1\.1\.0 to the tip of main\. The tag moves this release to Shipped\.\nv1\.1\.0 ') $r.Inner
    Assert-True 'releases newest first, each with its notes; the rc tags and the tag that is no release are not releases' ($r.Inner -match '(?s)\nv1\.1\.0  \d{4}-\d{2}-\d{2}  5 cards  3 changelog entries\n.*\nv1\.0\.0  \d{4}-\d{2}-\d{2}  1 card  no \[1\.0\.0\] section in CHANGELOG\.md at v1\.0\.0\n' -and $r.Inner -notmatch '(?m)^v1\.1\.0-rc\.1' -and $r.Inner -notmatch '(?m)^v1\.2\.0-rc\.1' -and $r.Inner -notmatch 'nightly') $r.Inner
    Assert-True 'a shipped release, the text: no card was planned for it, so its cards are the one flat list, with no group heading and no sentence; then its checkpoint with the cards first shipped at it, then its notes from CHANGELOG.md at its tag, and no milestones block of its own' ($r.Inner -match '(?s)\nv1\.1\.0  [^\n]*\n  102  Behind the rc tag\n  K7M2  Landed by Land\n  105  Work across two releases\n  106  Its squash hash is not here\n  107  An older hash written last\n  Checkpoint v1\.1\.0-rc\.1  \d{4}-\d{2}-\d{2}  2 cards\n    102  Behind the rc tag\n    106  Its squash hash is not here\n  Release notes\n    Added\n      - one wrapped\n      - two\n    Fixed\n      - three\nv1\.0\.0 ' -and $r.Inner -notmatch 'No card was planned' -and $r.Inner -notmatch 'Shipped without being planned') $r.Inner
    Assert-True 'the GitHub milestones unread: said once, under the releases -- the product''s sentence ending at its full stop, gh''s own words on the next line' ($r.Inner -match '(?s)\n\nThe GitHub milestones the releases reached were not read\.\n  gh did not answer\n\nNot in a release yet' -and @([regex]::Matches($r.Inner, 'were not read')).Count -eq 1) $r.Inner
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
            @('archive/104-gone.prompt.md', 'notInClone', $null, $null, $null, 'Commits not in this clone'),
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
        $v100 = @($j.tags | Where-Object { $_.tag -eq 'v1.0.0' })[0]
        Assert-True '-AsJson: a release carries its GitHub Release address' ($v110.url -ceq 'https://github.com/acme/widgets/releases/tag/v1.1.0' -and $v100.url -ceq 'https://github.com/acme/widgets/releases/tag/v1.0.0') "$($v110.url) $($v100.url)"
        Assert-True '-AsJson: its entries, counted at its tag' ($v110.entries -eq 3 -and $v110.entriesLine -ceq '3 changelog entries') "$($v110.entries) $($v110.entriesLine)"
        Assert-True '-AsJson: a tag whose CHANGELOG.md has no section for it: null, and says so' ($null -eq $v100.entries -and $v100.entriesLine -ceq 'no [1.0.0] section in CHANGELOG.md at v1.0.0') "$($v100.entries) $($v100.entriesLine)"
        $v110Notes = @($v110.notes | ForEach-Object { "$($_.kind)/$($_.heading): " + (@($_.entries) -join ' | ') })
        Assert-True '-AsJson: a shipped release''s notes -- its section of CHANGELOG.md at its tag, under its headings, a wrapped entry joined' (($v110Notes -join ' # ') -ceq 'added/Added: one wrapped | two # fixed/Fixed: three') ($v110Notes -join ' # ')
        Assert-True '-AsJson: a tag with no section has no notes' (@($v100.notes).Count -eq 0)
        $cpOf = { param($List) @($List | ForEach-Object { "$($_.tag):" + (@($_.cards | ForEach-Object { "$($_.folder)/$($_.id)" }) -join '+') }) -join ' ' }
        Assert-True '-AsJson: a shipped release''s checkpoints -- the -rc tag before it, with the cards first shipped at it' ((& $cpOf $v110.checkpoints) -ceq 'v1.1.0-rc.1:current/102+archive/106' -and @($v110.checkpoints)[0].date -match '^\d{4}-\d{2}-\d{2}$') (& $cpOf $v110.checkpoints)
        Assert-True '-AsJson: a release with no -rc tag before it has no checkpoints' (@($v100.checkpoints).Count -eq 0)
        Assert-True '-AsJson: the release in progress''s checkpoints -- cut since the newest release, the cards first shipped at it; still Not in a release yet' ((& $cpOf $j.next.checkpoints) -ceq 'v1.2.0-rc.1:archive/K7M2+current/P4Q7' -and @($j.cards | Where-Object { $_.file -eq 'P4Q7-not-yet.prompt.md' })[0].state -ceq 'unreleased') (& $cpOf $j.next.checkpoints)
        Assert-True '-AsJson: no plan after the next, no later plans' (@($j.later).Count -eq 0)
        $n = $j.next
        Assert-True '-AsJson: the release in progress, after the newest tag' ($n -and $n.label -ceq 'Unreleased' -and $n.since -ceq 'v1.1.0' -and $n.branch -ceq 'main' -and $n.behind -eq $false) $r.Inner
        Assert-True '-AsJson: its commits since the last tag on local main' ($n.commits -eq 2 -and $n.commitsLine -ceq '2 commits since v1.1.0') "$($n.commits) $($n.commitsLine)"
        Assert-True '-AsJson: its entries waiting -- changelog.d/ by their dash lines (a file holding two counting two, README.md and a .txt not among them) and the one under [Unreleased] by hand' ($n.entries -eq 4 -and $n.entriesLine -ceq '4 changelog entries') "$($n.entries) $($n.entriesLine)"
        Assert-True '-AsJson: no plan -- no tag, no cards, the label the changelog''s word, and the sentence that says how to start one' ($null -eq $n.tag -and $n.label -ceq 'Unreleased' -and @($n.cards).Count -eq 0 -and $n.total -eq 0 -and $n.done -eq 0 -and $n.progressLine -ceq '' -and $n.planFile -ceq '' -and $n.theme -ceq '' -and $n.planLine -ceq 'No plan for the next release yet: tkPlan <id> -Milestone <major>.<minor>.<patch>, with or without a leading v, starts one.') "$($n.tag) $($n.label) $($n.planLine)"
        $noteRows = @($n.notes | ForEach-Object { "$($_.heading): " + (@($_.entries) -join ' | ') })
        Assert-True '-AsJson: the notes so far -- changelog.d/''s entries by kind, the one by hand with no heading last, README.md and a .txt not among them' (($noteRows -join ' # ') -ceq 'Added: seven # Fixed: eight | eight again, one file two entries # Other: written by hand, waiting') ($noteRows -join ' # ')
        $sv = $n.suggested
        Assert-True '-AsJson: the suggested version -- the newest tag bumped by the largest kind waiting in changelog.d/, its counts by kind, the one line' ($sv.version -ceq 'v1.2.0' -and $sv.bump -ceq 'minor' -and "$($sv.counts.added),$($sv.counts.changed),$($sv.counts.removed),$($sv.counts.fixed)" -ceq '1,0,0,2' -and $sv.line -ceq 'Suggested version: v1.2.0 (minor, from 1 added and 2 fixed entries)') "$($sv.version) $($sv.bump) $($sv.line)"
        # The fixture the web and the route are held to has the verb's shape: the same
        # keys, and the same type wherever both have a value.
        $fixture = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'fixtures/rituals/releases.json') -Raw -Encoding UTF8 | ConvertFrom-Json
        $shape = {
            param($A, $B, [string]$Where)
            $kind = { param($v) if ($null -eq $v) { 'null' } elseif ($v -is [bool]) { 'bool' } elseif ($v -is [string] -or $v -is [datetime]) { 'string' } elseif ($v -is [int] -or $v -is [long] -or $v -is [double] -or $v -is [decimal]) { 'number' } elseif ($v -is [array]) { 'array' } else { 'object' } }
            $ka = @($A.PSObject.Properties | ForEach-Object { $_.Name } | Sort-Object)
            $kb = @($B.PSObject.Properties | ForEach-Object { $_.Name } | Sort-Object)
            $diff = @()
            if (($ka -join ',') -cne ($kb -join ',')) { $diff += "$Where keys: verb [$($ka -join ',')] fixture [$($kb -join ',')]" }
            foreach ($k in $ka) {
                if ($kb -notcontains $k) { continue }
                $ta = & $kind $A.$k
                $tb = & $kind $B.$k
                if ($ta -ne 'null' -and $tb -ne 'null' -and $ta -ne $tb) { $diff += "$Where.$k`: verb $ta, fixture $tb" }
            }
            return $diff
        }
        $drift = @()
        $drift += & $shape $j $fixture.reads.shipped 'top'
        $drift += & $shape $j.next $fixture.reads.shipped.next 'next'
        $drift += & $shape @($j.tags)[0] @($fixture.reads.shipped.tags)[0] 'tag'
        $drift += & $shape $j.next $fixture.reads.planned.next 'planned next'
        $drift += & $shape @($j.next.notes)[0] @($fixture.reads.planned.next.notes)[0] 'a notes group'
        $drift += & $shape $j.next.suggested $fixture.reads.planned.next.suggested 'suggested'
        $drift += & $shape $j.next.suggested.counts $fixture.reads.planned.next.suggested.counts 'suggested counts'
        $drift += & $shape $j $fixture.reads.timeline 'timeline top'
        $drift += & $shape @($j.tags)[0] @($fixture.reads.timeline.tags)[0] 'timeline tag'
        $drift += & $shape @(@($j.tags)[0].checkpoints)[0] @(@($fixture.reads.timeline.tags)[0].checkpoints)[0] 'a checkpoint'
        $drift += & $shape @(@(@($j.tags)[0].checkpoints)[0].cards)[0] @(@(@($fixture.reads.timeline.tags)[0].checkpoints)[0].cards)[0] 'a checkpoint card'
        $drift += & $shape @(@($j.tags)[0].notes)[0] @(@($fixture.reads.timeline.tags)[0].notes)[0] 'a shipped notes group'
        Assert-True 'the shared fixture''s shipped and timeline reads have the verb''s keys and types: top level, next, a tag, a notes group, the suggested version, a checkpoint and its card' ($drift.Count -eq 0) ($drift -join '; ')
        Assert-True '-AsJson: the compare view from the last tag to main' ($n.url -ceq 'https://github.com/acme/widgets/compare/v1.1.0...main') $n.url
        Assert-True '-AsJson: its closing line' ($n.closing -ceq 'From v1.1.0 to the tip of main. The tag moves this release to Shipped.') $n.closing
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
    # -- First in, by the order the tags were cut: a table of histories -------------------
    # Each row builds a clone: commits a, b, c, ... and the tags, in the order they are made.
    # A tag is @(name, the commit it points at, 'light' or 'note'); want is each commit's first release.
    $firstRows = @(
        @{ name = 'a patch tagged after a later minor on a straight history'; commits = 'a', 'b', 'c'
           tags = @(@('v1.7.0', 'a', 'light'), @('v1.8.0', 'b', 'light'), @('v1.7.1', 'c', 'light')); want = 'a=v1.7.0,b=v1.8.0,c=v1.7.1'
           cards = @(@('b', 'v1.8.0'), @('a', 'b', 'v1.8.0'), @('b', 'c', 'v1.7.1')) },
        @{ name = 'the same history with the minor annotated and the patch lightweight'; commits = 'a', 'b', 'c'
           tags = @(@('v1.7.0', 'a', 'light'), @('v1.8.0', 'b', 'note'), @('v1.7.1', 'c', 'light')); want = 'a=v1.7.0,b=v1.8.0,c=v1.7.1' },
        @{ name = 'a patch cut on a branch from the earlier minor'; commits = 'a', 'b'; branch = @('a', 'p')
           tags = @(@('v1.7.0', 'a', 'light'), @('v1.8.0', 'b', 'light'), @('v1.7.1', 'p', 'light')); want = 'a=v1.7.0,b=v1.8.0,p=v1.7.1' },
        @{ name = 'a maintenance branch longer than the line it left: neither tag reaches the other, the shared commit goes to the lower version'; commits = 'a', 'x'; branch = @('x', 'f1', 'f2', 'f3'); mainAfter = @('m1')
           tags = @(@('v1.9.0', 'a', 'light'), @('v1.9.1', 'f3', 'light'), @('v2.0.0', 'm1', 'light')); want = 'a=v1.9.0,f1=v1.9.1,f2=v1.9.1,f3=v1.9.1,m1=v2.0.0,x=v1.9.1'
           cards = @(@('x', 'v1.9.1'), @('x', 'f1', 'v1.9.1'), @('x', 'm1', 'v2.0.0')) },
        @{ name = 'two branches off one commit, neither reaching the other, sharing it'; commits = 'a', 'x'; branch = @('x', 'f1'); mainAfter = @('m1')
           tags = @(@('v1.1.0', 'm1', 'light'), @('v1.0.5', 'f1', 'light'), @('v1.0.0', 'a', 'light')); want = 'a=v1.0.0,f1=v1.0.5,m1=v1.1.0,x=v1.0.5' },
        @{ name = 'two tags on one commit: the lower version holds it'; commits = 'a', 'b'
           tags = @(@('v1.1.0', 'b', 'light'), @('v1.0.0', 'a', 'light'), @('v1.0.1', 'a', 'note')); want = 'a=v1.0.0,b=v1.1.0' },
        @{ name = 'tags on one commit, the higher version made first'; commits = 'a'
           tags = @(@('v1.0.1', 'a', 'note'), @('v1.0.0', 'a', 'light')); want = 'a=v1.0.0' },
        @{ name = 'a straight history in version order reads as before'; commits = 'a', 'b', 'c', 'd'
           tags = @(@('v1.0.0', 'a', 'light'), @('v1.1.0', 'b', 'light'), @('v1.2.0', 'c', 'note')); want = 'a=v1.0.0,b=v1.1.0,c=v1.2.0,d=none' })
    $firstN = 0
    foreach ($fr in $firstRows) {
        $firstN++
        $fc = Join-Path $scratch ("first" + $firstN)
        New-Clone -Path $fc -Origin 'https://github.com/acme/first.git'
        $fh = [ordered]@{}
        foreach ($cn in @($fr.commits)) { $fh[$cn] = Add-Commit $fc $cn }
        if ($fr.branch) {
            $null = Invoke-P20TestGit '-C' $fc 'checkout' '-q' '-b' 'maint' $fh[[string]$fr.branch[0]]
            foreach ($bn in @($fr.branch | Select-Object -Skip 1)) { $fh[[string]$bn] = Add-Commit $fc ([string]$bn) }
            $null = Invoke-P20TestGit '-C' $fc 'checkout' '-q' 'main'
        }
        foreach ($mn in @($fr.mainAfter)) { if ($mn) { $fh[[string]$mn] = Add-Commit $fc ([string]$mn) } }
        foreach ($tg in @($fr.tags)) {
            if ($tg[2] -ceq 'note') { $null = Invoke-P20TestGit '-C' $fc 'tag' '-a' '-m' $tg[0] $tg[0] $fh[$tg[1]] }
            else { $null = Invoke-P20TestGit '-C' $fc 'tag' $tg[0] $fh[$tg[1]] }
        }
        $fTags = @(Read-P20ReleaseTags -Root $fc)
        $fRead = Read-P20ReleaseFirstIn -Root $fc -Tags $fTags
        $fKnown = Find-P20RepoHashes -Root $fc -Hashes @($fh.Values)
        $fGot = @()
        foreach ($cn in @($fh.Keys | Sort-Object)) {
            $hit = @($fRead.Keys | Where-Object { $_.StartsWith([string]$fh[$cn]) })[0]
            $fGot += ($cn + '=' + $(if ($hit) { [string]$fRead[$hit] } else { 'none' }))
        }
        Assert-True "first in: $($fr.name)" (($fGot -join ',') -ceq [string]$fr.want) "got $($fGot -join ',') want $($fr.want)"
        # A card of several commits: the latest of its hashes' earliest releases, in the same order the map was
        # built in -- so the release it names holds every one of its commits (a tag reaches a commit it names).
        foreach ($cc in @($fr.cards | Where-Object { $_ })) {
            $cNames = @($cc | Select-Object -First ($cc.Count - 1))
            $cWant = [string]$cc[$cc.Count - 1]
            $cPick = Get-P20CardRelease -Squash @() -Bullets @($cNames | ForEach-Object { $fh[$_] }) -Known $fKnown -FirstIn $fRead -Tags $fTags
            Assert-True "first in: $($fr.name): a card holding $($cNames -join '+') reads $cWant" ([string]$cPick.tag -ceq $cWant) "got '$($cPick.tag)'"
            $holds = @((Invoke-P20TestGit '-C' $fc 'rev-list' ('refs/tags/' + [string]$cPick.tag)).Out | ForEach-Object { "$_".Trim() })
            $allHeld = $true
            foreach ($cn in $cNames) { if (-not (@($holds | Where-Object { $_.StartsWith([string]$fh[$cn]) }).Count)) { $allHeld = $false } }
            Assert-True "first in: $($fr.name): the release of $($cNames -join '+') holds every one of its commits" $allHeld "$($cPick.tag) lacks one"
        }
        # The card's line: Get-P20CardRelease over the same read, the latest of its hashes' earliest releases.
        foreach ($cn in @($fh.Keys)) {
            $wantTag = [regex]::Match(",$($fr.want),", ",$cn=([^,]*),").Groups[1].Value
            $pick = Get-P20CardRelease -Squash @() -Bullets @($fh[$cn]) -Known $fKnown -FirstIn $fRead -Tags $fTags
            Assert-True "first in: $($fr.name): a card holding $cn reads $wantTag" ([string]$pick.tag -ceq $(if ($wantTag -ceq 'none') { '' } else { $wantTag })) "got '$($pick.tag)'"
        }
    }
    # -- Also shipped in: the release that first holds each commit the card's release misses -----
    # A table of histories. commits are made on main first; each branch is @(base, c1, c2, ...) on its own
    # branch off that base; mainAfter goes on main last; tags are @(name, commit). A card is @(commits..., want
    # shippedIn, want alsoIn joined by '+', want state).
    $alsoRows = @(
        @{ name = 'a fix on main and its backport on a maintenance branch'; commits = 'a'; branches = @(, @('a', 'f')); mainAfter = @('m1')
           tags = @(@('v1.9.0', 'a'), @('v1.9.1', 'f'), @('v2.0.0', 'm1'))
           cards = @(@('m1', 'f', 'v2.0.0', 'v1.9.1', 'shipped'), @('f', 'v1.9.1', '', 'shipped'), @('m1', 'v2.0.0', '', 'shipped'), @('a', 'm1', 'v2.0.0', '', 'shipped'), @('f', 'a', 'v1.9.1', '', 'shipped')) },
        @{ name = 'the backport and the fix, the later release first in the card'; commits = 'a'; branches = @(, @('a', 'f')); mainAfter = @('m1')
           tags = @(@('v1.9.0', 'a'), @('v1.9.1', 'f'), @('v2.0.0', 'm1'))
           cards = @(, @('f', 'm1', 'v2.0.0', 'v1.9.1', 'shipped')) },
        @{ name = 'two commits of the backport first in one release: it is named once'; commits = 'a'; branches = @(, @('a', 'f1', 'f2')); mainAfter = @('m1')
           tags = @(@('v1.9.0', 'a'), @('v1.9.1', 'f2'), @('v2.0.0', 'm1'))
           cards = @(, @('m1', 'f1', 'f2', 'v2.0.0', 'v1.9.1', 'shipped')) },
        @{ name = 'three release lines: each missed release once, in cut order, a shared base held through the main release'; commits = 'a'; branches = @(@('a', 'g'), @('a', 'f')); mainAfter = @('m1')
           tags = @(@('v1.8.4', 'g'), @('v1.9.1', 'f'), @('v2.0.0', 'm1'))
           cards = @(@('m1', 'f', 'g', 'v2.0.0', 'v1.8.4+v1.9.1', 'shipped'), @('a', 'm1', 'g', 'v2.0.0', 'v1.8.4', 'shipped'), @('a', 'm1', 'v2.0.0', '', 'shipped')) },
        @{ name = 'a commit in no release yet: the card is not in a release and names none'; commits = 'a'; branches = @(, @('a', 'f')); mainAfter = @('m1', 'u')
           tags = @(@('v1.9.0', 'a'), @('v1.9.1', 'f'), @('v2.0.0', 'm1'))
           cards = @(@('m1', 'f', 'u', '', '', 'unreleased'), @('u', '', '', 'unreleased')) },
        @{ name = 'a straight history: the later release holds the earlier commits'; commits = 'a', 'b', 'c'; branches = @(); mainAfter = @()
           tags = @(@('v1.0.0', 'a'), @('v1.1.0', 'b'), @('v1.2.0', 'c'))
           cards = @(@('a', 'b', 'c', 'v1.2.0', '', 'shipped'), @('a', 'c', 'v1.2.0', '', 'shipped')) },
        @{ name = 'the fix a squash bullet (Land) and the backport a plain bullet (ThreadHash)'; commits = 'a'; branches = @(, @('a', 'f')); mainAfter = @('m1')
           tags = @(@('v1.9.0', 'a'), @('v1.9.1', 'f'), @('v2.0.0', 'm1'))
           cards = @(@('s:m1', 'f', 'v2.0.0', 'v1.9.1', 'shipped'), @('m1', 's:f', 'v1.9.1', 'v2.0.0', 'shipped'), @('s:m1', 's:f', 'v2.0.0', 'v1.9.1', 'shipped'),
                     @('s:m1', 'm1', 'v2.0.0', '', 'shipped'), @('s:m1', 'u', 'v2.0.0', '', 'shipped')) },
        @{ name = 'a plain bullet in no release beside a squash bullet that shipped'; commits = 'a'; branches = @(, @('a', 'f')); mainAfter = @('m1', 'u')
           tags = @(@('v1.9.0', 'a'), @('v1.9.1', 'f'), @('v2.0.0', 'm1'))
           cards = @(@('s:m1', 'u', 'v2.0.0', '', 'shipped'), @('s:m1', 'f', 'u', 'v2.0.0', 'v1.9.1', 'shipped')) },
        @{ name = 'the backport release tag annotated'; commits = 'a'; branches = @(, @('a', 'f')); mainAfter = @('m1')
           tags = @(@('v1.9.0', 'a'), @('v1.9.1', 'f', 'note'), @('v2.0.0', 'm1', 'note'))
           cards = @(, @('m1', 'f', 'v2.0.0', 'v1.9.1', 'shipped')) },
        @{ name = 'two tags on the backport commit: the lower version first holds it'; commits = 'a'; branches = @(, @('a', 'f')); mainAfter = @('m1')
           tags = @(@('v1.9.0', 'a'), @('v1.9.2', 'f'), @('v1.9.1', 'f'), @('v2.0.0', 'm1'))
           cards = @(, @('m1', 'f', 'v2.0.0', 'v1.9.1', 'shipped')) },
        @{ name = 'a commit the main release holds only through a merge''s second parent'; commits = 'a'; branches = @(@('a', 'x'), @('x', 'f')); mainAfter = @('m0'); merge = @('maint1', 'mg')
           tags = @(@('v1.9.0', 'a'), @('v1.9.1', 'f'), @('v2.0.0', 'mg'))
           cards = @(@('x', 'mg', 'v2.0.0', '', 'shipped'), @('f', 'mg', 'v2.0.0', 'v1.9.1', 'shipped'), @('x', 'f', 'v1.9.1', '', 'shipped')) },
        @{ name = 'many commits asked of one pair of releases: the pair is read once'; commits = 'a', 'x'; branches = @(, @('x', 'g1','g2','g3','g4','g5','g6','g7','g8','g9','g10')); mainAfter = @('m1')
           tags = @(@('v1.9.0', 'a'), @('v1.9.1', 'g10'), @('v2.0.0', 'm1'))
           cards = @(@('m1', 'g1', 'v2.0.0', 'v1.9.1', 'shipped'), @('m1', 'g2', 'v2.0.0', 'v1.9.1', 'shipped'), @('m1', 'g3', 'v2.0.0', 'v1.9.1', 'shipped'), @('m1', 'g4', 'v2.0.0', 'v1.9.1', 'shipped'), @('m1', 'g5', 'v2.0.0', 'v1.9.1', 'shipped'), @('m1', 'g6', 'v2.0.0', 'v1.9.1', 'shipped'), @('m1', 'g7', 'v2.0.0', 'v1.9.1', 'shipped'), @('m1', 'g8', 'v2.0.0', 'v1.9.1', 'shipped'), @('m1', 'g9', 'v2.0.0', 'v1.9.1', 'shipped'), @('m1', 'g10', 'v2.0.0', 'v1.9.1', 'shipped'), @('x', 'm1', 'v2.0.0', '', 'shipped'), @('x', 'g10', 'v1.9.1', '', 'shipped')) },
        @{ name = 'a patch branch shorter than the line it left, its commit and the line''s'; commits = 'a', 'x'; branches = @(, @('x', 'f1')); mainAfter = @('m1')
           tags = @(@('v1.9.0', 'a'), @('v1.9.1', 'f1'), @('v2.0.0', 'm1'))
           cards = @(@('x', 'm1', 'v2.0.0', '', 'shipped'), @('x', 'f1', 'm1', 'v2.0.0', 'v1.9.1', 'shipped'), @('x', 'f1', 'v1.9.1', '', 'shipped')) })
    $alsoN = 0
    foreach ($ar in $alsoRows) {
        $alsoN++
        $ac = Join-Path $scratch ('also' + $alsoN)
        New-Clone -Path $ac -Origin 'https://github.com/acme/also.git'
        $ah = [ordered]@{}
        foreach ($cn in @($ar.commits)) { $ah[$cn] = Add-Commit $ac $cn }
        $bn = 0
        foreach ($br in @($ar.branches)) {
            $bn++
            $null = Invoke-P20TestGit '-C' $ac 'checkout' '-q' '-b' "maint$bn" $ah[[string]$br[0]]
            foreach ($cn in @($br | Select-Object -Skip 1)) { $ah[[string]$cn] = Add-Commit $ac ([string]$cn) }
            $null = Invoke-P20TestGit '-C' $ac 'checkout' '-q' 'main'
        }
        foreach ($mn in @($ar.mainAfter)) { if ($mn) { $ah[[string]$mn] = Add-Commit $ac ([string]$mn) } }
        if ($ar.merge) {
            $null = Invoke-P20TestGit '-C' $ac 'merge' '-q' '--no-ff' '-m' ([string]$ar.merge[1]) ([string]$ar.merge[0])
            $ah[[string]$ar.merge[1]] = ([string](Invoke-P20TestGit '-C' $ac 'rev-parse' '--short=7' 'HEAD').Out[0]).Trim()
        }
        foreach ($tg in @($ar.tags)) {
            if ($tg.Count -gt 2 -and $tg[2] -ceq 'note') { $null = Invoke-P20TestGit '-C' $ac 'tag' '-a' '-m' $tg[0] $tg[0] $ah[$tg[1]] }
            else { $null = Invoke-P20TestGit '-C' $ac 'tag' $tg[0] $ah[$tg[1]] }
        }
        $aTags = @(Read-P20ReleaseTags -Root $ac)
        $aFirst = Read-P20ReleaseFirstIn -Root $ac -Tags $aTags
        $aKnown = Find-P20RepoHashes -Root $ac -Hashes @($ah.Values)
        $aCards = @()
        $aWant = @{}
        $ci = 0
        foreach ($cc in @($ar.cards)) {
            $ci++
            $wantState = [string]$cc[$cc.Count - 1]; $wantAlso = [string]$cc[$cc.Count - 2]; $wantTag = [string]$cc[$cc.Count - 3]
            $names = @($cc | Select-Object -First ($cc.Count - 3) | Where-Object { $_ })
            if ($wantState -ceq 'unreleased') { $wantTag = ''; $names = @($cc | Select-Object -First ($cc.Count - 3) | Where-Object { $_ }) }
            # A name written s:<commit> is a squash bullet (what Land writes), any other a plain bullet.
            $sq = @($names | Where-Object { $_ -like 's:*' } | ForEach-Object { $ah[$_.Substring(2)] })
            $bl = @($names | Where-Object { $_ -notlike 's:*' } | ForEach-Object { $ah[$_] })
            $aCards += , @{ id = "T$ci"; file = "Task$ci-x.prompt.md"; title = "c$ci"; folder = 'archive'; squash = $sq; bullets = $bl }
            $aWant["Task$ci-x.prompt.md"] = @($wantTag, $wantAlso, $wantState, ($names -join '+'))
        }
        $aHolds = New-P20ReleaseHolds -Root $ac
        $aFill = Invoke-P20ReleasesFill -Cards $aCards -Tags $aTags -FirstIn $aFirst -Known $aKnown -Holds $aHolds
        $aPlain = Invoke-P20ReleasesFill -Cards $aCards -Tags $aTags -FirstIn $aFirst -Known $aKnown
        foreach ($fc in @($aFill.cards)) {
            $w = $aWant[[string]$fc.file]
            $gotAlso = (@($fc.alsoIn) -join '+')
            $label = "also in: $($ar.name): a card of $($w[3]) reads shipped in '$($w[0])', also '$($w[1])'"
            Assert-True $label ([string]$fc.shippedIn -ceq $w[0] -or ($w[0] -ceq '' -and -not $fc.shippedIn)) "shippedIn '$($fc.shippedIn)'"
            Assert-True "$label (alsoIn)" ($gotAlso -ceq $w[1] -and [string]$fc.state -ceq $w[2]) "alsoIn '$gotAlso' state $($fc.state)"
            $wantLine = $(if ($w[0] -and $w[1]) { "Shipped in $($w[0]), also " + ($w[1] -replace '\+', ', ') } elseif ($w[0]) { "Shipped in $($w[0])" } else { 'Not in a release yet' })
            Assert-True "$label (line)" ([string]$fc.line -ceq $wantLine) "line '$($fc.line)' want '$wantLine'"
        }
        # The release itself is the rule as it was: the same card, read with no ancestry to ask, has the same
        # shippedIn, state and the plain "Shipped in" line, and an empty alsoIn.
        $same = $true
        for ($i = 0; $i -lt @($aFill.cards).Count; $i++) {
            $x = @($aFill.cards)[$i]; $y = @($aPlain.cards)[$i]
            if ([string]$x.shippedIn -cne [string]$y.shippedIn -or [string]$x.state -cne [string]$y.state -or @($y.alsoIn).Count -ne 0) { $same = $false }
        }
        if ($ar.name -like 'many commits*') { Assert-True "also in: $($ar.name): past the threshold the pair is read once and only the yes or no of each commit is kept" ((Get-P20HoldsPairThreshold) -lt 11 -and $aHolds.answers.Count -ge 11 -and @($aHolds.answers.Values | Where-Object { $_ -is [bool] }).Count -eq $aHolds.answers.Count) "$($aHolds.answers.Count) answers" }
        Assert-True "also in: $($ar.name): the release and the state are those of the read with no also, to the card" $same
        # The plan rows: a card of the plan whose shippedIn is the release's, drawn the same with and without the also.
        $planRows = { param($Fill) @($Fill.cards | ForEach-Object { @{ id = [string]$_.id; file = [string]$_.file; folder = 'archive'; title = [string]$_.title; release = 'v2.0.0'; created = ''; status = 'Done'; state = [string]$_.state; shippedIn = [string]$_.shippedIn } }) }
        $planA = Invoke-P20ReleasePlan -Cards (& $planRows $aFill) -Files @{} -Tags $aTags -Prefix 'tk'
        $planB = Invoke-P20ReleasePlan -Cards (& $planRows $aPlain) -Files @{} -Tags $aTags -Prefix 'tk'
        Assert-True "also in: $($ar.name): the plan's rows are identical with and without the also" ((($planA | ConvertTo-Json -Depth 8 -Compress)) -ceq (($planB | ConvertTo-Json -Depth 8 -Compress))) 'the plan read differs'
        $firstShipped = @($aFill.cards | Where-Object { $_.shippedIn })[0]
        if ($firstShipped) {
            $pr = @($planA.cards | Where-Object { $_.id -ceq $firstShipped.id })[0]
            if ($pr) { Assert-True "also in: $($ar.name): a plan row's own line is the plain 'Shipped in' of its release" ([string]$pr.shippedLine -ceq ('Shipped in ' + $firstShipped.shippedIn)) "$($pr.shippedLine)" }
        }
    }
    # Pure: the rule over a hand-built ancestry, with no clone to ask.
    $pureTags = @(ConvertFrom-P20TagRefs -Lines @("v1.8.4`t2026-01-01", "v1.9.1`t2026-01-02", "v2.0.0`t2026-01-03"))
    $pureFirst = @{ 'm1' = 'v2.0.0'; 'f' = 'v1.9.1'; 'g' = 'v1.8.4'; 'u0' = '' }
    $pureHolds = New-P20ReleaseHolds -Root '' -Merged @{ 'v1.8.4' = @('v1.8.4'); 'v1.9.1' = @('v1.9.1'); 'v2.0.0' = @('v2.0.0', 'v1.9.1') }
    $pureApart = New-P20ReleaseHolds -Root '' -Merged @{ 'v1.8.4' = @('v1.8.4'); 'v1.9.1' = @('v1.9.1'); 'v2.0.0' = @('v2.0.0') }
    foreach ($row in @(
            @('the release holds the commit through a release it reaches: nothing', 'v2.0.0', @('m1', 'f'), '', $pureHolds),
            @('two releases it does not reach, in cut order whatever the order of the commits', 'v2.0.0', @('f', 'g', 'm1'), 'v1.8.4,v1.9.1', $pureApart),
            @('one of two it reaches and one it does not: the one it does not', 'v2.0.0', @('g', 'f', 'm1'), 'v1.8.4', $pureHolds),
            @('a commit in no release names nothing', 'v2.0.0', @('m1', 'u0'), '', $pureApart),
            @('a card in no release names nothing', '', @('m1', 'g'), '', $pureApart))) {
        $pureGot = @(Get-P20CardAlsoIn -Release $row[1] -Fulls $row[2] -FirstIn $pureFirst -Tags $pureTags -Holds $row[4]) -join ','
        Assert-True "also in, pure: $($row[0])" ($pureGot -ceq $row[3]) "got '$pureGot'"
    }
    Assert-True 'also in, pure: with no ancestry asked there is no also' (@(Get-P20CardAlsoIn -Release 'v2.0.0' -Fulls @('g') -FirstIn $pureFirst -Tags $pureTags -Holds $null).Count -eq 0)
    # The verb: the card page's line and the -AsJson row, the plan's rows unchanged.
    $rs = Invoke-Verb 'tkReleases -Space split -AsJson'
    $js = ConvertFrom-RunJson $rs
    $splitRows = @(if ($js) { $js.cards | ForEach-Object { "$($_.id)=$($_.shippedIn)|$(@($_.alsoIn) -join '+')|$($_.line)" } })
    Assert-True 'the verb: a card of a fix and its backport reads Shipped in v2.0.0, also v1.9.1; the backport alone and the fix alone read as before, a .txt log and a .notes.md note carrying their ids changing neither' ($rs.Exit -eq '0' -and ($splitRows -join ' ; ') -ceq '81=v2.0.0|v1.9.1|Shipped in v2.0.0, also v1.9.1 ; 82=v1.9.1||Shipped in v1.9.1 ; 83=v2.0.0||Shipped in v2.0.0') ($splitRows -join ' ; ')
    Assert-True 'the verb: v2.0.0 still lists the card once, and v1.9.1 only the backport alone' (((@($js.tags | ForEach-Object { "$($_.tag):" + (@($_.cards | ForEach-Object { $_.id }) -join '+') })) -join ' ') -ceq 'v2.0.0:81+83 v1.9.1:82 v1.9.0:') ((@($js.tags | ForEach-Object { "$($_.tag):" + (@($_.cards | ForEach-Object { $_.id }) -join '+') })) -join ' ')
    $rc = Invoke-Verb 'tkReleases -Space split -Card 81 -AsJson'
    $jc = ConvertFrom-RunJson $rc
    Assert-True 'the verb, -Card: only the named card is asked, and it still names its also' ($rc.Exit -eq '0' -and @($jc.cards).Count -eq 1 -and (@($jc.cards[0].alsoIn) -join '+') -ceq 'v1.9.1') $rc.All
    $rt = Invoke-Verb 'tkReleases -Space split -Card 81'
    Assert-True 'the verb, the text: the card line says the also' ($rt.Exit -eq '0' -and $rt.Inner -match '(?m)^81  Fix and backport -- Shipped in v2\.0\.0, also v1\.9\.1$') $rt.Inner
    $r = Invoke-Verb 'tkReleases -Card K7M2'
    Assert-True '-Card K7M2: each round of an archived card is said, in file order' ($r.Exit -eq '0' -and $r.Inner -match '(?m)^K7M2  Landed again -- Not in a release yet\nK7M2  Landed by Land -- Shipped in v1\.1\.0$') $r.Inner
    $r = Invoke-Verb 'tkReleases -Card Task103-no-commit.prompt.md -AsJson'
    $j = ConvertFrom-RunJson $r
    Assert-True '-Card <file> -AsJson: cards is that card alone, No commit' ($j -and @($j.cards).Count -eq 1 -and $j.cards[0].line -ceq 'No commit' -and @($j.tags).Count -eq 2) $r.All
    $r = Invoke-Verb 'tkReleases -Card c#12'
    Assert-True '-Card c#12: a repository the Space does not read -- exit 2, the one sentence, one Error' ($r.Exit -eq '2' -and @([regex]::Matches($r.All, '(?m)^Error: ')).Count -eq 1 -and $r.All -match [regex]::Escape("'c#12' names a repository this Space does not read.") -and $r.All -notmatch 'exit code') $r.All
    Assert-True '-Card c#12: and the hint names the form and the Space''s repository' ($r.All -match [regex]::Escape('Name the repository: tkReleases <repo>#<n>, where <repo> is one of: widgets.')) $r.All
    $r = Invoke-Verb 'tkReleases -Card 10'
    Assert-True '-Card 10: an id is never a partial name -- exit 2, one Error' ($r.Exit -eq '2' -and @([regex]::Matches($r.All, '(?m)^Error: ')).Count -eq 1 -and $r.All -match 'No card 10 in Widgets''s current/, backlog/ or archive/\.' -and $r.All -notmatch 'exit code') $r.All

    # -- A release whose commits could not be read -----------------------------------------
    $r = Invoke-Verb 'tkReleases -Space walks -AsJson'
    $j = ConvertFrom-RunJson $r
    $joinStatus = New-P20ReleaseReadStatus
    $joinStatus.failed.Add('v1.1.0'); $joinStatus.failed.Add('v1.2.0'); $joinStatus.unread = 1
    $joinWords = (Get-P20Consts).rituals
    $joinFailed = 'The commits of v1.1.0, v1.2.0 could not be read, so a card that shipped there is not recognised; those releases are read by their tag names alone.'
    $joinUnread = 'The clone could not be asked about some cards'' commits, so those cards are not recognised as shipped.'
    Assert-True 'the reason: failed tags joined with a comma and a space, failed first, one space, then the unread sentence' ((Format-P20ReleaseReadReason -Status $joinStatus) -ceq ($joinFailed + ' ' + $joinUnread)) (Format-P20ReleaseReadReason -Status $joinStatus)
    $joinStatus.unread = 0
    Assert-True 'the reason: failed only' ((Format-P20ReleaseReadReason -Status $joinStatus) -ceq $joinFailed) (Format-P20ReleaseReadReason -Status $joinStatus)
    $joinStatus.failed.Clear(); $joinStatus.unread = 2
    Assert-True 'the reason: unread only' ((Format-P20ReleaseReadReason -Status $joinStatus) -ceq $joinUnread) (Format-P20ReleaseReadReason -Status $joinStatus)
    $joinStatus.unread = 0
    Assert-True 'the reason: neither is empty, and so is no status' ((Format-P20ReleaseReadReason -Status $joinStatus) -ceq '' -and (Format-P20ReleaseReadReason) -ceq '')
    Assert-True 'a read where every range answered says nothing' ($r.Exit -eq '0' -and (ConvertFrom-RunJson (Invoke-Verb 'tkReleases -Space mastered -AsJson')).releasesReason -ceq '') $r.All
    Assert-True 'a range that fails: the verb still answers, exit 0, with both tags' ($r.Exit -eq '0' -and $j -and $j.ok -and @($j.tags).Count -eq 2) $r.All
    if ($j) {
        $walkStates = (@($j.cards | ForEach-Object { "$($_.id)=$($_.state)" }) | Sort-Object) -join ','
        Assert-True 'a card of the release whose range was read is shipped; one in the range that failed is read as in no release' ($walkStates -ceq '201=shipped,202=unreleased') $walkStates
        $wantWalk = ([string](Get-P20Consts).rituals.releaseWalkFailed).Replace('{tags}', 'v1.2.0')
        Assert-True 'the expected sentence exists and names v1.2.0 (a missing or renamed key fails here)' ($wantWalk.StartsWith('The commits of v1.2.0 ') -and $wantWalk.Length -gt 40) $wantWalk
        Assert-True '-AsJson: releasesReason names the release whose range could not be read, by consts.json''s words' ([string]$j.releasesReason -ceq $wantWalk) ([string]$j.releasesReason)
        Assert-True 'the text says it once, under the clone''s lines and before the first release' (([regex]::Matches([string]$j.text, [regex]::Escape($wantWalk))).Count -eq 1 -and ([string]$j.text).IndexOf($wantWalk) -gt ([string]$j.text).IndexOf([string]$j.stale) -and ([string]$j.text).IndexOf($wantWalk) -lt ([string]$j.text).IndexOf('v1.2.0  ')) ([string]$j.text)
    }

    # -- Missing parts are sentences, exit 0 --------------------------------------------
    $r = Invoke-Verb 'tkReleases -Space gadgets'
    Assert-True 'no clone here: exit 0, a sentence, and the key that names one' ($r.Exit -eq '0' -and $r.Inner -match 'No release can be read here: no clone of acme/gadgets was found on this machine' -and $r.Inner -match 'tkConfig -Set spaceCheckouts\.gadgets\.path=<the folder of your clone>' -and $r.All -notmatch '(?m)^Error:') $r.All
    $r = Invoke-Verb 'tkReleases -Space mastered -AsJson'
    $j = ConvertFrom-RunJson $r
    $n = if ($j) { $j.next } else { $null }
    Assert-True 'origin/HEAD names master: master read, not main, though both are local' ($n -and $n.branch -ceq 'master' -and $n.commits -eq 3 -and $n.commitsLine -ceq '3 commits since v1.0.0' -and $n.url -ceq 'https://github.com/acme/mastered/compare/v1.0.0...master') $r.Inner
    $r = Invoke-Verb 'tkReleases -Space behind -AsJson'
    $j = ConvertFrom-RunJson $r
    $n = if ($j) { $j.next } else { $null }
    Assert-True 'a tag fetched that main lacks: behind, nothing counted (no shipped note counted again), one sentence' ($r.Exit -eq '0' -and $n -and $n.behind -eq $true -and $n.since -ceq 'v2.0.0' -and $null -eq $n.commits -and $null -eq $n.entries -and $n.commitsLine -ceq 'this clone''s main is behind v2.0.0, so the release in progress cannot be read until main is pulled' -and $n.entriesLine -ceq '') $r.Inner
    $r = Invoke-Verb 'tkReleases -Space nobranch -AsJson'
    $j = ConvertFrom-RunJson $r
    $n = if ($j) { $j.next } else { $null }
    Assert-True 'neither main nor master, no origin/HEAD: nothing counted, each part a sentence' ($r.Exit -eq '0' -and $n -and $null -eq $n.branch -and $null -eq $n.commits -and $n.commitsLine -ceq 'no local main or master branch in this clone' -and $null -eq $n.entries -and $n.entriesLine -ceq 'no local branch to read changelog.d/ from' -and $n.url -ceq 'https://github.com/acme/nobranch/compare/v0.1.0...main') $r.Inner
    $r = Invoke-Verb 'tkReleases -Space gadgets -AsJson'
    $j = ConvertFrom-RunJson $r
    Assert-True 'no clone here, -AsJson: ok false, the reason and the hint, no tags and no cards' ($j -and $j.ok -eq $false -and $j.reason -match 'no clone of acme/gadgets' -and $j.hint -match 'spaceCheckouts\.gadgets\.path' -and @($j.tags).Count -eq 0 -and @($j.cards).Count -eq 0) $r.All
    $r = Invoke-Verb 'tkReleases -Space board'
    Assert-True 'an Azure DevOps Space: exit 0 and a sentence' ($r.Exit -eq '0' -and $r.Inner -match 'Releases are read for a GitHub Space, and Board''s tracker is Azure DevOps' -and $r.All -notmatch '(?m)^Error:') $r.All
    $r = Invoke-Verb 'tkReleases -Space plain'
    Assert-True 'a clone with no release tags: exit 0, a sentence, and its cards still listed' ($r.Exit -eq '0' -and $r.Inner -match 'No release tags yet' -and $r.Inner -match '(?s)Not in a release yet  1 card\n  201  In a clone with no tags') $r.Inner
    $r = Invoke-Verb 'tkReleases -Space plain -AsJson'
    $j = ConvertFrom-RunJson $r
    $n = if ($j) { $j.next } else { $null }
    Assert-True 'no release tag: the release in progress is the whole of main' ($n -and $null -eq $n.since -and $n.commits -eq 1 -and $n.commitsLine -ceq '1 commit on main, and no release tag yet' -and $n.url -ceq 'https://github.com/acme/plain/commits/main' -and $n.closing -ceq 'From the first commit to the tip of main. The tag moves this release to Shipped.') $r.Inner
    Assert-True 'no changelog.d/ on main: none counted, and it says so' ($n -and $null -eq $n.entries -and $n.entriesLine -ceq 'no changelog.d/ on main') $r.Inner
    $r = Invoke-Verb 'tkReleases -Space trunk -AsJson'
    $j = ConvertFrom-RunJson $r
    $n = if ($j) { $j.next } else { $null }
    Assert-True 'no main, no origin/HEAD: master is the branch read, its commits counted' ($r.Exit -eq '0' -and $n -and $n.branch -ceq 'master' -and $n.commits -eq 1 -and $n.commitsLine -ceq '1 commit since v0.1.0' -and $null -eq $n.entries -and $n.entriesLine -ceq 'no changelog.d/ on master' -and $n.since -ceq 'v0.1.0' -and $n.url -ceq 'https://github.com/acme/trunk/compare/v0.1.0...master' -and $n.closing -ceq 'From v0.1.0 to the tip of master. The tag moves this release to Shipped.') $r.Inner
    $t010 = if ($j) { @($j.tags)[0] } else { $null }
    Assert-True 'a tag with no CHANGELOG.md: null, and says so' ($t010 -and $t010.tag -ceq 'v0.1.0' -and $null -eq $t010.entries -and $t010.entriesLine -ceq 'no CHANGELOG.md at v0.1.0') $r.Inner
    $r = Invoke-Verb 'tkReleases -Space trunk'
    Assert-True 'master, the text: the release in progress on master' ($r.Inner -match '(?m)^Unreleased  1 commit since v0\.1\.0  no changelog\.d/ on master$' -and $r.Inner -match '(?m)^v0\.1\.0  \d{4}-\d{2}-\d{2}  no cards  no CHANGELOG\.md at v0\.1\.0$') $r.Inner
    $r = Invoke-Verb 'tkReleases -Space gadgets -AsJson'
    $j = ConvertFrom-RunJson $r
    Assert-True 'no clone here: no release in progress either' ($j -and $null -eq $j.next) $r.All

    # -- The plan: the next release by its tag, its cards in order, the carried first --
    $r = Invoke-Verb 'tkReleases -Space planned -AsJson'
    $j = ConvertFrom-RunJson $r
    $n = if ($j) { $j.next } else { $null }
    Assert-True 'a plan: the next release is the lowest plan above the newest tag, and its legend is its tag' ($r.Exit -eq '0' -and $n -and $n.tag -ceq 'v1.2.0' -and $n.label -ceq 'v1.2.0' -and $n.since -ceq 'v1.1.0') $r.Inner
    Assert-True 'a plan: its order file and its theme' ($n.planFile -ceq 'releases/v1-2-0.md' -and $n.theme -ceq 'the plan comes first' -and $n.planLine -ceq '') "$($n.planFile) | $($n.theme) | $($n.planLine)"
    $planRows = @($n.cards | ForEach-Object { "$($_.id)=$($_.status)/$($_.folder)/$($_.carriedFrom)" })
    Assert-True 'a plan: the carried first, by the plan they came from; then the order file''s; then the unranked by Created -- each with the one state rule''s word, an open card carried though it shipped late; the later plan, M2 and the archived shipped left out' (($planRows -join ' ') -ceq '312=Active/current/v0.9.0 306=Done/archive/v1.0.0 309=In Progress/current/v1.0.0 305=Active/current/v1.1.0 302=In Progress/current/ 301=Backlog/backlog/ 304=Code Review/current/ 303=Done/archive/') ($planRows -join ' ')
    $c305 = @($n.cards | Where-Object { $_.id -eq '305' })[0]
    Assert-True 'a carried card: marked with the plan it came from, its title and file kept' ($c305 -and $c305.carriedLine -ceq 'Carried from v1.1.0' -and $c305.title -ceq 'Still open' -and $c305.file -ceq 'Task305-carried-open.prompt.md') "$($c305.carriedLine)"
    $c302 = @($n.cards | Where-Object { $_.id -eq '302' })[0]
    Assert-True 'a planned card: not carried' ($c302 -and $null -eq $c302.carriedFrom -and $c302.carriedLine -ceq '') "$($c302.carriedFrom)"
    Assert-True 'a plan: the progress, the Done of all of them' ($n.done -eq 2 -and $n.total -eq 8 -and $n.progressLine -ceq '2 of 8 cards done') "$($n.done) $($n.total) $($n.progressLine)"
    $c309 = @($n.cards | Where-Object { $_.id -eq '309' })[0]
    Assert-True 'open work never disappears: a card still in current/ that shipped late is carried, its Shipped in beside it' ($c309 -and $c309.carriedFrom -ceq 'v1.0.0' -and $c309.shippedLine -ceq 'Shipped in v1.1.0') "$($c309.carriedFrom) $($c309.shippedLine)"
    $p308 = @($j.cards | Where-Object { $_.file -eq 'Task308-nothing-left.prompt.md' })[0]
    Assert-True 'a plan: what shipped is unchanged -- backlog/ is not read for it, an archived card with no commit still No commit' ($p308 -and $p308.state -ceq 'noCommit' -and @($j.cards | Where-Object { $_.folder -eq 'backlog' }).Count -eq 0) $r.Inner
    $r = Invoke-Verb 'tkReleases -Space planned'
    Assert-True 'a plan after the next, the text: first, the furthest out, its tag and Planned, its progress and its cards, then the next release' ($r.Inner -match '(?s)never fetched\.\n\nv1\.3\.0  Planned\n  0 of 1 cards done\n    310  Backlog  A later plan\n  Checkpoint v1\.3\.0-rc\.1  \d{4}-\d{2}-\d{2}  no cards\nv1\.2\.0  ') $r.Inner
    Assert-True 'a plan, the text: the tag, the theme, the progress, then each card with its state, the carried marked' ($r.Inner -match '(?s)\nv1\.2\.0  1 commit since v1\.1\.0  no changelog\.d/ on main\n  Theme: the plan comes first\n  2 of 8 cards done\n    312  Active  A plan passed over  -- Carried from v0\.9\.0\n    306  Done  Merged after the tag  -- Carried from v1\.0\.0\n    309  In Progress  Shipped a release late  -- Shipped in v1\.1\.0  -- Carried from v1\.0\.0\n    305  Active  Still open  -- Carried from v1\.1\.0\n    302  In Progress  Started\n    301  Backlog  Planned, waiting\n    304  Code Review  In review\n    303  Done  Done already\n  From v1\.1\.0 to the tip of main\.') $r.Inner
    # A card only in backlog/ is asked as the tab lists it: its line, never a refusal.
    $r = Invoke-Verb 'tkReleases -Space planned -Card 301'
    Assert-True '-Card of a card only in backlog/: exit 0 and its line, No commit' ($r.Exit -eq '0' -and $r.Inner -match '(?m)^301  Planned, waiting -- No commit$' -and $r.All -notmatch '(?m)^Error:') $r.All
    $r = Invoke-Verb 'tkReleases -Space planned -Card 301 -AsJson'
    $jb = ConvertFrom-RunJson $r
    Assert-True '-Card of a backlog card -AsJson: cards is that card alone, folder backlog, noCommit' ($jb -and @($jb.cards).Count -eq 1 -and "$($jb.cards[0].folder)=$($jb.cards[0].state)=$($jb.cards[0].file)" -ceq 'backlog=noCommit=Task301-planned.prompt.md') $r.All
    $later = if ($j) { @($j.later) } else { @() }
    $laterRows = @($later | ForEach-Object { "$($_.tag)|$($_.theme)|$($_.planFile)|$($_.planLine)|$($_.progressLine)|" + (@($_.cards | ForEach-Object { "$($_.id)=$($_.status)/$($_.carriedFrom)" }) -join '+') })
    Assert-True 'a plan after the next release: a later plan by its tag, its cards and its progress, nothing carried, and the next release unchanged' ($n.tag -ceq 'v1.2.0' -and ($laterRows -join ' ') -ceq 'v1.3.0||releases/v1-3-0.md||0 of 1 cards done|310=Backlog/' -and @($later)[0].total -eq 1) ($laterRows -join ' ')
    $laterCp = @(@($later)[0].checkpoints | ForEach-Object { "$($_.tag):" + @($_.cards).Count })
    Assert-True 'a later plan''s checkpoint: v1.3.0-rc.1 in v1.3.0''s box, none in the release in progress''s' (($laterCp -join ' ') -ceq 'v1.3.0-rc.1:0' -and @($n.checkpoints).Count -eq 0) "$($laterCp -join ' ') / $(@($n.checkpoints).Count)"
    $r = Invoke-Verb 'tkReleases -Space plain -AsJson'
    $j = ConvertFrom-RunJson $r
    $n = if ($j) { $j.next } else { $null }
    Assert-True 'no tag yet: the lowest plan is next, named by its file alone, and with no card it says so' ($n -and $n.tag -ceq 'v0.1.0' -and $n.label -ceq 'v0.1.0' -and @($n.cards).Count -eq 0 -and $n.planLine -ceq 'No card names v0.1.0 yet.' -and $n.progressLine -ceq '' -and $n.theme -ceq '') "$($n.tag) $($n.planLine)"
    # The shared table's planned read has the verb's keys and types, a plan card's too.
    $r = Invoke-Verb 'tkReleases -Space planned -AsJson'
    $j = ConvertFrom-RunJson $r
    $fixture = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'fixtures/rituals/releases.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    $pa = @($j.next.cards)[0]
    $pb = @($fixture.reads.planned.next.cards)[0]
    $ka = @($pa.PSObject.Properties | ForEach-Object { $_.Name } | Sort-Object) -join ','
    $kb = @($pb.PSObject.Properties | ForEach-Object { $_.Name } | Sort-Object) -join ','
    Assert-True 'the shared fixture''s planned read: a plan card has the verb''s keys' ($ka -ceq $kb) "verb [$ka] fixture [$kb]"

    # -- A shipped release by what was planned, and the milestones reached in it -----------
    # gh stood in for: the repository's milestones, and every issue with a milestone, each
    # with when it closed. Sprint A's last issue closed before v1.0.0 was cut, Sprint B's
    # between v1.0.0 and v1.1.0 (a pull request open in it does not count), Later's after
    # v1.1.0, and Open has an issue open.
    $ghReached = @'
$a = $args -join ' '
if ($a -match 'milestone=\d') { Write-Host 'GH-CALLED-PLAN' }
if ($a -match '/milestones ') { Write-Host 'GH-CALLED-LIST' }
$global:LASTEXITCODE = 0
if ($a -match 'repos/acme/planned/milestones') {
    return @('{"title":"Sprint A","number":1,"html_url":"https://github.com/acme/planned/milestone/1","state":"closed"}',
        '{"title":"Sprint B","number":2,"html_url":"https://github.com/acme/planned/milestone/2","state":"open"}',
        '{"title":"Later","number":3,"html_url":"https://github.com/acme/planned/milestone/3","state":"open"}',
        '{"title":"Open","number":4,"html_url":"https://github.com/acme/planned/milestone/4","state":"open"}')
}
if ($a -match 'repos/acme/planned/issues' -and $a -match 'milestone=\*') {
    return @('{"number":11,"title":"A","state":"closed","html_url":"https://github.com/acme/planned/issues/11","closed_at":"2026-09-20T10:00:00Z","milestone":{"number":1}}',
        '{"number":21,"title":"B","state":"closed","html_url":"https://github.com/acme/planned/issues/21","closed_at":"2026-11-01T10:00:00Z","milestone":{"number":2}}',
        '{"number":22,"title":"A pull request","state":"open","html_url":"https://github.com/acme/planned/pull/22","closed_at":null,"pull_request":{},"milestone":{"number":2}}',
        '{"number":31,"title":"Late","state":"closed","html_url":"https://github.com/acme/planned/issues/31","closed_at":"2026-11-25T10:00:00Z","milestone":{"number":3}}',
        '{"number":41,"title":"Still open","state":"open","html_url":"https://github.com/acme/planned/issues/41","closed_at":null,"milestone":{"number":4}}')
}
$global:LASTEXITCODE = 1
return ''
'@
    $r = Invoke-Verb 'tkReleases -Space planned -AsJson' -Gh $ghReached
    $j = ConvertFrom-RunJson $r
    $tagOf = @{}
    foreach ($t in @(if ($j) { $j.tags } else { @() })) { $tagOf[[string]$t.tag] = $t }
    $groupsOf = {
        param($T)
        if (-not $T) { return '' }
        return (@('plannedShipped', 'carried', 'unplanned') | ForEach-Object { $k = $_; "$k=" + (@($T.$k | ForEach-Object { "$($_.id)$(if ($_.carriedLine) { '<' + $_.carriedLine + '>' })$(if ($_.shippedLine) { '[' + $_.shippedLine + ']' })" }) -join ',') }) -join ' '
    }
    $g110 = & $groupsOf $tagOf['v1.1.0']
    Assert-True 'a shipped release by what was planned, typed: v1.1.0''s planned and shipped (one carried into it from v1.0.0), its planned and carried forward in the carried order, none unplanned' ($r.Exit -eq '0' -and $g110 -ceq 'plannedShipped=307,309<Carried from v1.0.0> carried=312<Carried from v0.9.0>,306<Carried from v1.0.0>,305 unplanned=' -and [string]$tagOf['v1.1.0'].plannedLine -ceq '') $g110
    $g100 = & $groupsOf $tagOf['v1.0.0']
    Assert-True 'a shipped release by what was planned, typed: v1.0.0, the first release, shipped nothing it planned, and carried forward a card that shipped in v1.1.0 with its Shipped in' ($g100 -ceq 'plannedShipped= carried=312,306,309[Shipped in v1.1.0] unplanned=') $g100
    # The same, for a patch tagged after a later minor, typed: v1.8.0 was cut before v1.7.1
    # existed, so a card open on the v1.7.1 line is planned for v1.8.0 and carried forward,
    # with no "Carried from v1.7.1"; the patch, cut last, builds on v1.7.0 and carries the open card of its own line forward.
    $rp = Invoke-Verb 'tkReleases -Space patched -AsJson'
    $jp = ConvertFrom-RunJson $rp
    $pTag = @{}
    foreach ($t in @(if ($jp) { $jp.tags } else { @() })) { $pTag[[string]$t.tag] = $t }
    $pg = (@('v1.7.0', 'v1.7.1', 'v1.8.0') | ForEach-Object { "$_ " + (& $groupsOf $pTag[$_]) }) -join ' | '
    Assert-True 'a patch tagged after a later minor, typed: the minor''s carried card is not marked Carried from the patch, and the patch carries its own open card forward' ($rp.Exit -eq '0' -and $pg -ceq 'v1.7.0 plannedShipped= carried= unplanned= | v1.7.1 plannedShipped= carried=71 unplanned= | v1.8.0 plannedShipped=73 carried=71 unplanned=') $pg
    $rp = Invoke-Verb 'tkReleases -Space patched'
    # The release in progress still carries the card in (its own rule, unchanged); the shipped releases below it do not.
    $shippedText = [regex]::Match([string]$rp.Inner, '(?s)\nv1\.8\.0  .*').Value
    Assert-True 'a patch tagged after a later minor, the text: the shipped releases carry no Carried from line' ($rp.Exit -eq '0' -and $shippedText -match 'Planned and carried forward' -and $shippedText -notmatch 'Carried from') $rp.Inner
    $ms = @(@('v1.0.0', 'v1.1.0') | ForEach-Object { $t = $tagOf[$_]; "$_=" + (@($t.milestones | ForEach-Object { "$($_.title)/$($_.reached)/$($_.line)/$($_.reachedLine)" }) -join ',') + "|$($t.milestonesLine)" })
    $fixtureMs = @(@($fixture.reads.timeline.tags | Where-Object { $_.tag -ceq 'v1.9.0' })[0].milestones)[0]
    $verbMs = @($tagOf['v1.1.0'].milestones)[0]
    $kv = @($verbMs.PSObject.Properties | ForEach-Object { $_.Name } | Sort-Object) -join ','
    $kx = @($fixtureMs.PSObject.Properties | ForEach-Object { $_.Name } | Sort-Object) -join ','
    Assert-True 'the shared fixture''s timeline read: a reached milestone has the verb''s keys' ($kv -ceq $kx) "verb [$kv] fixture [$kx]"
    Assert-True 'the milestones a shipped release reached, typed: each under the release whose window its last close fell in, a pull request not counted; one reached since the newest tag, and one still open, under none' (($ms -join ' ') -ceq 'v1.0.0=Sprint A/True/1 of 1 issue closed/reached 2026-09-20| v1.1.0=Sprint B/True/1 of 1 issue closed/reached 2026-11-01|' -and $r.All -notmatch 'GH-CALLED-PLAN') ($ms -join ' ')
    # A shipped group row of the shared fixture has the verb's keys: no card was planned
    # for any release of the read above, so the planned Space's read is the one to hold.
    $firstRow = { param($Tags) @(@($Tags) | ForEach-Object { $t = $_; @('plannedShipped', 'carried', 'unplanned') | ForEach-Object { @($t.$_) } } | Where-Object { $null -ne $_ })[0] }
    $verbRow = & $firstRow @(if ($j) { $j.tags } else { @() })
    $fixtureRow = & $firstRow $fixture.reads.timeline.tags
    $kv = @($verbRow.PSObject.Properties | ForEach-Object { $_.Name } | Sort-Object) -join ','
    $kx = @($fixtureRow.PSObject.Properties | ForEach-Object { $_.Name } | Sort-Object) -join ','
    Assert-True 'the shared fixture''s timeline read: a shipped group row has the verb''s keys' ($null -ne $verbRow -and $kv -ceq $kx) "verb [$kv] fixture [$kx]"
    Assert-True 'one Releases read lists the repository''s milestones once' (@([regex]::Matches($r.All, 'GH-CALLED-LIST')).Count -eq 1) $r.All
    Assert-True 'a shipped release whose plan has a theme carries it, read from the order file titled with its tag; one with no order file none' ($tagOf['v1.1.0'].theme -ceq 'what shipped first' -and [string]$tagOf['v1.0.0'].theme -ceq '') "[$($tagOf['v1.1.0'].theme)] [$($tagOf['v1.0.0'].theme)]"
    # -Card and -CardsOnly: a card's line is git's alone, so the tracker is not asked.
    $r = Invoke-Verb 'tkReleases -Space planned -Card 307' -Gh $ghReached
    Assert-True '-Card asks the tracker nothing: no milestone list, no issue read' ($r.Exit -eq '0' -and $r.All -notmatch 'GH-CALLED' -and $r.Inner -match '(?m)^307  Shipped on time -- Shipped in v1\.1\.0$') $r.All
    $r = Invoke-Verb 'tkReleases -Space planned -CardsOnly -AsJson' -Gh $ghReached
    $j = ConvertFrom-RunJson $r
    Assert-True '-CardsOnly asks the tracker nothing, and its read carries the cards and no milestone' ($r.Exit -eq '0' -and $r.All -notmatch 'GH-CALLED' -and $j -and @($j.cards).Count -gt 0 -and @($j.tags | Where-Object { @($_.milestones).Count -gt 0 -or $_.milestonesLine }).Count -eq 0 -and @($j.next.milestones).Count -eq 0) $r.All
    # Each tag's CHANGELOG.md is one `git show` however many callers want it: the notes
    # and the window share the read, and -Card or -CardsOnly, which compute no milestone,
    # read none for a window (the notes' own read is the one that remains). git's trace
    # file counts the calls.
    $traceFile = Join-Path $scratch 'git-trace.txt'
    $showCount = {
        param([string]$verb)
        if (Test-Path -LiteralPath $traceFile) { Remove-Item -LiteralPath $traceFile -Force }
        $env:GIT_TRACE = $traceFile
        try { $null = Invoke-Verb $verb -Gh $ghReached } finally { Remove-Item Env:\GIT_TRACE -ErrorAction SilentlyContinue }
        if (-not (Test-Path -LiteralPath $traceFile)) { return -1 }
        return @(Get-Content -LiteralPath $traceFile -Encoding UTF8 | Where-Object { $_ -match 'refs/tags/\S+:CHANGELOG\.md' }).Count
    }
    $tagCount = @($j.tags).Count
    Assert-True 'a Releases read shows each tag''s CHANGELOG.md once, the notes and the window sharing it' ((& $showCount 'tkReleases -Space planned -AsJson') -eq $tagCount) "tags $tagCount"
    Assert-True '-CardsOnly reads no CHANGELOG.md for a window: one show per tag, the notes'' own' ((& $showCount 'tkReleases -Space planned -CardsOnly -AsJson') -eq $tagCount)
    Assert-True '-Card reads no CHANGELOG.md for a window: one show per tag, the notes'' own' ((& $showCount 'tkReleases -Space planned -Card 307') -eq $tagCount)
    $r = Invoke-Verb 'tkReleases -Space planned' -Gh $ghReached
    Assert-True 'a shipped release by what was planned, the text: each group with its count, the carried with their state, then the milestones it reached' ($r.Inner -match '(?s)\nv1\.1\.0  [^\n]*\n  Theme: what shipped first\n  Planned and shipped  2 cards\n    307  Shipped on time\n    309  Shipped a release late  -- Carried from v1\.0\.0\n  Planned and carried forward  3 cards\n    312  Active  A plan passed over  -- Carried from v0\.9\.0\n    306  Done  Merged after the tag  -- Carried from v1\.0\.0\n    305  Active  Still open\n  GitHub milestones\n    Sprint B  1 of 1 issue closed  -- reached 2026-11-01\nv1\.0\.0 ') $r.Inner
    $r = Invoke-Verb 'tkReleases -Space planned -AsJson'
    $j = ConvertFrom-RunJson $r
    $t110 = @(if ($j) { @($j.tags | Where-Object { $_.tag -ceq 'v1.1.0' }) } else { @() })[0]
    Assert-True 'no tracker answering: the groups from git still show, and the milestones line says why they are missing' ($t110 -and (& $groupsOf $t110) -ceq $g110 -and @($t110.milestones).Count -eq 0 -and $t110.milestonesLine -ceq 'The GitHub milestones reached in this release were not read.' -and $t110.milestonesWhy -ceq 'gh did not answer') "$($t110.milestonesLine) | $($t110.milestonesWhy) | $(& $groupsOf $t110)"

    # -- A plan that wraps GitHub milestones, gh stood in for -----------------------------
    # The stub answers the two reads the verb makes and nothing else -- the milestones,
    # and every issue with one, the one answer the plan and the shipped releases share
    # (the clone has a release tag) -- and says on the host which it was asked, so a
    # read can be seen to list the milestones once, and a plan with no milestone line
    # to ask for no milestone's issues.
    $ghWrapped = @'
$a = $args -join ' '
if ($a -match 'milestone=\d') { Write-Host 'GH-CALLED-PLAN' }
if ($a -match '/milestones ') { Write-Host 'GH-CALLED-LIST' }
if ($a -match '/issues ') { Write-Host 'GH-CALLED-ISSUES' }
$global:LASTEXITCODE = 0
if ($a -match 'repos/acme/wrapped/milestones') { return '{"title":"Sprint 4","number":4,"html_url":"https://github.com/acme/wrapped/milestone/4","state":"open"}' }
if ($a -match 'repos/acme/wrapped/issues' -and $a -match 'milestone=\*') {
    return @('{"number":502,"title":"Issue 502","state":"closed","html_url":"https://github.com/acme/wrapped/issues/502","closed_at":"2026-11-01T10:00:00Z","milestone":{"number":4}}',
        '{"number":412,"title":"Listed first","state":"open","html_url":"https://github.com/acme/wrapped/issues/412","closed_at":null,"milestone":{"number":4}}',
        '{"number":501,"title":"Issue 501","state":"open","html_url":"https://github.com/acme/wrapped/issues/501","closed_at":null,"milestone":{"number":4}}',
        '{"number":410,"title":"Closed already","state":"closed","html_url":"https://github.com/acme/wrapped/issues/410","closed_at":"2026-11-01T10:00:00Z","milestone":{"number":4}}',
        '{"number":504,"title":"Issue 504","state":"open","html_url":"https://github.com/acme/wrapped/issues/504","closed_at":null,"milestone":{"number":4}}')
}
$global:LASTEXITCODE = 1
return ''
'@
    $r = Invoke-Verb 'tkReleases -Space wrapped -AsJson' -Gh $ghWrapped
    $j = ConvertFrom-RunJson $r
    $n = if ($j) { $j.next } else { $null }
    $wrapRows = @($n.cards | ForEach-Object { "$($_.id)=$($_.kind)/$($_.status)/" + (@($_.sources | ForEach-Object { "$($_.text)[$($_.name)]" }) -join '+') })
    Assert-True 'a plan wraps a milestone, typed: the carried card first though its issue is wrapped too, then the order file''s issue, its card joined once, the unlisted card, then the unlisted issues by number -- chips: the milestone''s title, a release line on a joined card (its tag where it names another release), none on a card held by its line alone' ($r.Exit -eq '0' -and ($wrapRows -join ' | ') -ceq '504=card/Active/Sprint 4[GitHub milestone: Sprint 4] | 412=issue/Open/Sprint 4[GitHub milestone: Sprint 4] | 501=card/Code Review/Sprint 4[GitHub milestone: Sprint 4]+release line[Release line: v1.1.0] | 503=card/Backlog/ | 410=issue/Closed/Sprint 4[GitHub milestone: Sprint 4] | 502=card/Active/Sprint 4[GitHub milestone: Sprint 4]+release line v2.0.0[Release line: v2.0.0]') ($wrapRows -join ' | ')
    $wrapMs = @($n.milestones | ForEach-Object { "$($_.title)/$($_.found)/$($_.done)/$($_.total)/$($_.url)/$($_.line)" })
    Assert-True 'a plan wraps a milestone, typed: each milestone with its own progress and its page, the missing one its sentence, nothing unread; the plan''s progress counts the carried card and the cards whose line names it, not the joined card aimed at another release' (($wrapMs -join ' | ') -ceq 'Sprint 4/True/2/5/https://github.com/acme/wrapped/milestone/4/2 of 5 issues closed | Sprint 99/False/0/0//No GitHub milestone titled Sprint 99 in acme/wrapped.' -and $n.milestonesLine -ceq '' -and $n.progressLine -ceq '0 of 3 cards done' -and $n.total -eq 3) ($wrapMs -join ' | ')
    $c501 = @($n.cards | Where-Object { $_.id -eq '501' })[0]
    Assert-True 'a plan wraps a milestone, typed: the joined card keeps its own title and file, and carries its issue''s number and page' ($c501 -and $c501.title -ceq 'The card of issue 501' -and $c501.file -ceq '501-joined.prompt.md' -and $c501.issue -eq 501 -and $c501.url -ceq 'https://github.com/acme/wrapped/issues/501') "$($c501.title) $($c501.issue) $($c501.url)"
    $c504 = @($n.cards | Where-Object { $_.id -eq '504' })[0]
    Assert-True 'a plan wraps a milestone, typed: the carried card whose issue is wrapped keeps its Carried from mark, and carries its issue''s number' ($c504 -and $c504.carriedLine -ceq 'Carried from v1.0.0' -and $c504.issue -eq 504 -and @($n.cards | Where-Object { [string]$_.id -eq '504' }).Count -eq 1) "$($c504.carriedLine) $($c504.issue)"
    $states = @($n.cards | ForEach-Object { "$($_.id)=$($_.state)" })
    Assert-True 'a plan wraps a milestone, typed: an issue row carries the tracker''s state, open or closed; a card row none' (($states -join ' ') -ceq '504= 412=open 501= 503= 410=closed 502=') ($states -join ' ')
    $fixtureNext = (Get-Content -LiteralPath (Join-Path $PSScriptRoot 'fixtures/rituals/releases.json') -Raw -Encoding UTF8 | ConvertFrom-Json).reads.wrapped.next
    $ka = @($n.PSObject.Properties | ForEach-Object { $_.Name } | Sort-Object) -join ','
    $kb = @($fixtureNext.PSObject.Properties | ForEach-Object { $_.Name } | Sort-Object) -join ','
    $kc = @(@($n.cards)[0].PSObject.Properties | ForEach-Object { $_.Name } | Sort-Object) -join ','
    $kd = @(@($fixtureNext.cards)[0].PSObject.Properties | ForEach-Object { $_.Name } | Sort-Object) -join ','
    $ke = @(@($n.milestones)[0].PSObject.Properties | ForEach-Object { $_.Name } | Sort-Object) -join ','
    $kf = @(@($fixtureNext.milestones)[0].PSObject.Properties | ForEach-Object { $_.Name } | Sort-Object) -join ','
    Assert-True 'the shared fixture''s wrapped read has the verb''s keys: next, a plan row and a milestone' ($ka -ceq $kb -and $kc -ceq $kd -and $ke -ceq $kf) "next [$ka] [$kb]; row [$kc] [$kd]; milestone [$ke] [$kf]"
    Assert-True 'a plan that wraps milestones and a release tag share one tracker read: the milestones listed once, every issue with one read once, no milestone''s issues read on their own' (@([regex]::Matches($r.All, 'GH-CALLED-LIST')).Count -eq 1 -and @([regex]::Matches($r.All, 'GH-CALLED-ISSUES')).Count -eq 1 -and $r.All -notmatch 'GH-CALLED-PLAN') $r.All
    $r = Invoke-Verb 'tkReleases -Space wrapped' -Gh $ghWrapped
    Assert-True 'a plan wraps a milestone, the text: an issue by its number, each chip after the state (none on a card held by its line alone), then the milestones with their progress' ($r.Inner -match '(?m)^    504  Active  Carried, and in the milestone  -- Carried from v1\.0\.0  -- Sprint 4$' -and $r.Inner -match '(?m)^    #412  Open  Listed first  -- Sprint 4$' -and $r.Inner -match '(?m)^    501  Code Review  The card of issue 501  -- Sprint 4  -- release line$' -and $r.Inner -match '(?m)^    503  Backlog  A card with no issue$' -and $r.Inner -match '(?m)^    502  Active  Aimed at another release  -- Sprint 4  -- release line v2\.0\.0$' -and $r.Inner -match '(?s)\n  GitHub milestones\n    Sprint 4  2 of 5 issues closed\n    Sprint 99  No GitHub milestone titled Sprint 99 in acme/wrapped\.\n') $r.Inner
    $r = Invoke-Verb 'tkReleases -Space wrapped -AsJson'
    $j = ConvertFrom-RunJson $r
    $n = if ($j) { $j.next } else { $null }
    Assert-True 'a plan wraps a milestone, the tracker not answering: exit 0, the plan''s cards still there unlabelled, one sentence, no milestone rows' ($r.Exit -eq '0' -and $n -and (@($n.cards | ForEach-Object { $_.id }) -join ',') -ceq '504,501,503' -and @($n.cards | Where-Object { @($_.sources).Count -gt 0 }).Count -eq 0 -and @($n.milestones).Count -eq 0 -and $n.milestonesLine -ceq 'The GitHub milestones this plan wraps were not read, so only its cards show.' -and $n.milestonesWhy -ceq 'gh did not answer') "$($n.milestonesLine) [$($n.milestonesWhy)] $(@($n.cards | ForEach-Object { $_.id }) -join ',')"
    $r = Invoke-Verb 'tkReleases -Space wrapped'
    Assert-True 'a plan wraps a milestone, the tracker not answering, the text: the sentence ends at its full stop, gh''s own words on the line under it -- the one not-read rule, as the shipped releases'' (said once, under them)' ($r.Inner -match '(?s)\n  GitHub milestones\n    The GitHub milestones this plan wraps were not read, so only its cards show\.\n      gh did not answer\n' -and $r.Inner -match '(?s)\nThe GitHub milestones the releases reached were not read\.\n  gh did not answer\n') $r.Inner
    $r = Invoke-Verb 'tkReleases -Space planned -AsJson' -Gh $ghWrapped
    $j = ConvertFrom-RunJson $r
    # The milestones a shipped release reached are read on their own (one list, one read
    # of every issue with a milestone); the plan asks for no milestone's issues.
    Assert-True 'a plan that names no milestone asks the tracker for no milestone''s issues, and its read has no milestones' ($r.All -notmatch 'GH-CALLED-PLAN' -and $j -and @($j.next.milestones).Count -eq 0 -and $j.next.milestonesLine -ceq '' -and @($j.next.cards | Where-Object { @($_.sources).Count -gt 0 -or $_.kind -ne 'card' }).Count -eq 0) $r.All

    $r = Invoke-Verb 'tkReleases -Space nowhere'
    Assert-True 'an undeclared -Space: exit 2, one Error' ($r.Exit -eq '2' -and @([regex]::Matches($r.All, '(?m)^Error: ')).Count -eq 1 -and $r.All -match "No Space 'nowhere' is declared") $r.All

    # -- Help, and off means absent ---------------------------------------------------------
    $r = Invoke-Verb 'tkReleases -Help'
    Assert-True '-Help: the usage line' ($r.Inner -match 'Releases \[-Space <slug>\] \[-Card <id>\] \[-CardsOnly\] \[-AsJson\]') $r.Inner
    $r = Invoke-Verb "if (Get-Command tkReleases -ErrorAction SilentlyContinue) { 'THERE' } else { 'ABSENT' }; if (Get-Command Get-P20Releases -ErrorAction SilentlyContinue) { 'FN' } else { 'NOFN' }" -On $false
    Assert-True 'Team Agile off: no Releases verb and no function' ($r.Inner -match 'ABSENT' -and $r.Inner -match 'NOFN') $r.Inner

    # -- A read writes nothing and fetches nothing ------------------------------------------
    $after = Get-Snapshot @($hub, (Join-Path $clone '.git'), (Join-Path $plain '.git'), (Join-Path $trunk '.git'), (Join-Path $mastered '.git'), (Join-Path $behind '.git'), (Join-Path $nobranch '.git'), (Join-Path $planned '.git'), (Join-Path $wrapped '.git'), (Join-Path $walks '.git'))
    Assert-True 'nothing under the hub or either clone''s .git changed, and no FETCH_HEAD appeared' ($after -ceq $before -and -not (Test-Path -LiteralPath $fetchHead)) 'a file changed'
}
catch {
    Assert-True 'the suite ran to the end without a terminating error' $false "$($_.Exception.Message) at $($_.InvocationInfo.PositionMessage)"
}
finally {
    if ($null -eq $priorCommitterDate) { Remove-Item Env:\GIT_COMMITTER_DATE -ErrorAction SilentlyContinue } else { $env:GIT_COMMITTER_DATE = $priorCommitterDate }
    if (Test-Path -LiteralPath $scratch) { Remove-Item -LiteralPath $scratch -Recurse -Force -ErrorAction SilentlyContinue }
}

Write-Host ""
$total = $script:passed + $script:failed
Write-Host "  Results: $($script:passed)/$total passed" -ForegroundColor $(if ($script:failed -eq 0) { 'Green' } else { 'Red' })
Write-Host ""
if ($script:failed -gt 0) { exit 1 }
exit 0
