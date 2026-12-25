<#
.SYNOPSIS
    Which release each card shipped in, and which cards each release shipped:
    the one reader behind Releases. Dot-source it.

.DESCRIPTION
    Not a command -- no alias, no menu row, no help entry of its own. The verb is
    Releases (Scripts/Get-Releases.ps1); the agent's GET /api/ritual/releases
    runs that verb, so this is the rule in both places
    (docs/modules/solitaire-agile.md, "Releases: what shipped, read from git").

    A release is a tag on main. Its record is derived from git each time and
    never stored:

      - A RELEASE TAG is a local tag named [v]<major>.<minor>.<patch> and nothing
        else (Test-P20ReleaseTag). A prerelease tag (v1.7.0-rc.1) is not a
        release. Tags are listed by version, never by date or name.
      - A CHECKPOINT is a tag [v]<major>.<minor>.<patch>-rc.<n> (Test-P20CheckpointTag):
        never a release, and never the base the next version counts from, but a
        point inside one. vX.Y.Z-rc.N belongs to X.Y.Z: the release where vX.Y.Z
        is tagged, else the plan for X.Y.Z (the next release or a later one), else
        the lowest release tag above it, else the release in progress. It holds
        the cards first shipped at it -- the shipped rule below run with the
        checkpoints as boundaries too -- that the page it belongs to shipped
        (Invoke-P20Checkpoints).
      - WHICH HASHES stand for a card (Get-P20CardRelease): the bullets Land
        writes, `- <hash> #<n> squash-merged to <base> <day>`, when the
        repository has any of them; otherwise every other commit bullet of the
        card the repository has. A hash the repository does not have is
        skipped. A hash cited in prose is never a bullet, and the order the
        bullets are written in decides nothing.
      - SHIPPED IN: each of those hashes is in an earliest release (a tag reaching another's
        commit is earlier; tags with no ancestry either way, by version);
        the card shipped in the LATEST of them in that order, because a card ships when
        its last commit ships. If any of them is in no release yet, neither is the
        card. A release's cards are the cards whose shipped-in is that release.
      - A card with no commit bullet at all reads "No commit". A card with
        bullet hashes none of which the clone has had commits -- they are
        branch commits since gone, or not fetched -- and reads "Commits not in
        this clone" (state notInClone), which is not "unreleased": the
        clone cannot say. One whose hash no release contains yet reads "Not in
        a release yet". None is ever dropped.

    Before its tag a release is a PLAN: a release whose title is a release tag,
    its cards the ones whose release line names it, in its order file's order
    (Invoke-P20ReleasePlan). The release in progress is named for the lowest plan
    not yet passed -- no release tag of its own major at or above it (a plan marked
    `**Maintenance:** yes`: none on its own major.minor line) -- and the cards that
    name a passed plan are carried into it -- derived on every read, never written. A plan may WRAP GitHub milestones,
    named by its order file's `**GitHub milestone:**` lines: their issues, open and
    closed, join its cards in one ordered list, an issue a card is joined to on its
    id shown once as that card (Read-P20PlanMilestones reads the tracker, read-only;
    Invoke-P20ReleasePlan places them).

    Every plan above the next release is a LATER PLAN (Invoke-P20LaterPlans), in
    version order: its cards and its wrapped milestones by the same rule, nothing
    carried in, no notes, no suggested version and no dates. A shipped release
    carries its own NOTES, its section of CHANGELOG.md at its tag grouped as the
    notes so far are (Read-P20ReleaseNotes); its cards BY WHAT WAS PLANNED --
    planned and shipped, planned and carried forward, shipped without being
    planned -- from the release lines as they stand and the one carried rule
    (Invoke-P20ShippedGroups, Test-P20CardCarried); and the GitHub milestones it
    REACHED, each one whose last issue closed between the release before it in
    time and its own tag (Select-P20ReachedMilestones).

    The release in progress SUGGESTS its version (Get-P20SuggestedVersion): the
    newest release tag bumped by the largest kind waiting in changelog.d/ --
    removed major, added minor, changed or fixed patch. A suggestion only: the
    number and the tag stay a person's call.

    The reads are local and never fetch: one `git for-each-ref` for the tags,
    one `git rev-list <previous release>..<release>` per release tag, oldest
    first (the oldest read whole), so each commit is listed once and kept with
    the first release that holds it -- and, where there are checkpoints, the same
    again over the releases and checkpoints together, one per tag -- and one `git rev-list --no-walk
    --ignore-missing` per hundred card hashes to learn which the repository
    has. So the cost is a process per release and one `git log`, and the lines read are the
    repository's commits once, not once per release. Every git call goes through
    Invoke-P20TrackerRead (AGENTS.md, "Traps worth knowing"), which the caller
    dot-sources -- and so does every gh call, read-only. Where a drawn plan -- the
    next release, or a later plan -- wraps a milestone: one read of the
    repository's milestones and one per wrapped milestone of its issues, for every
    plan at once. Where there is a release tag: one read of the milestones and one
    of every issue with a milestone (Read-P20RepoMilestones), for every shipped
    release at once. A tag's moment comes with its day, from the one for-each-ref.

.NOTES
    PowerShell 5.1 compatible (ASCII only). Reads no module state.
#>

if (-not (Test-Path Function:\Get-P20Consts)) { . (Join-Path $PSScriptRoot 'Get-Consts.ps1') }
if (-not (Test-Path Function:\Get-P20CardSquashHashes)) { . (Join-Path $PSScriptRoot 'Add-CommitBullet.ps1') }
# The order files and the one state rule's helpers: the plan reads releases/ by them.
if (-not (Test-Path Function:\Get-P20MilestoneOrder)) { . (Join-Path $PSScriptRoot 'Get-MilestoneOrder.ps1') }
# The one id rule: a card joins the issue its id names (Get-P20CardIssueNumber).
if (-not (Test-Path Function:\Get-P20CardIssueNumber)) { . (Join-Path $PSScriptRoot 'Resolve-CardName.ps1') }
# The changelog kinds and their headings, the fold's own table: the notes so far group by it.
if (-not (Test-Path Function:\Get-P20ChangelogFileName)) { . (Join-Path $PSScriptRoot 'Get-ChangelogKinds.ps1') }

function Get-P20ReleasesWords {
    <#
      Every fixed string the read prints, in one place: the card lines the web's
      card view shows verbatim (each card's `line`), and the sentences for the
      parts that are missing. {name} is filled by Format-P20ReleasesWord.
    #>
    return @{
        title        = 'Releases -- {space}'
        shipped      = 'Shipped in {tag}'
        shippedAlso  = 'Shipped in {tag}, also {also}'
        unreleased   = 'Not in a release yet'
        noCommit     = 'No commit'
        notInClone   = 'Commits not in this clone'
        readFrom     = 'Read from {root}, the clone of {repo} on this machine. Nothing is fetched.'
        fetched      = 'Tags are this clone''s own and may be behind the remote: last fetched {when}.'
        neverFetched = 'Tags are this clone''s own and may be behind the remote: never fetched.'
        notGitHub    = 'Releases are read for a GitHub Space, and {space}''s tracker is {kind}, so there is no repository to read.'
        noTracker    = '{space} has no tracker address, so there is no repository to read releases from.'
        noRepo       = '{space}''s address names no single repository ({why}), so there is no clone to read releases from.'
        noCheckout   = 'No release can be read here: {reason}.'
        noCheckoutHint = 'Name the clone with {prefix}Config -Set {key}=<the folder of your clone>.'
        noTags       = 'No release tags yet: the clone has no tag named <major>.<minor>.<patch>, with or without a leading v.'
        tagCards     = '{n} cards'
        tagOneCard   = '1 card'
        tagNoCards   = 'no cards'
        unknownCard  = 'No card {card} in {space}''s {folders}.'
        unknownHint  = 'Name a card by its id (an id is never a partial name), or leave -Card out for every card.'
        # A release's notes: the dash lines under its section of CHANGELOG.md at
        # its tag, or the entries waiting in changelog.d/ on main for the release
        # in progress. Lower case: each is one part of a release's line.
        entries      = '{n} changelog entries'
        oneEntry     = '1 changelog entry'
        noEntries    = 'no changelog entries'
        noChangelog  = 'no CHANGELOG.md at {tag}'
        noSection    = 'no [{version}] section in CHANGELOG.md at {tag}'
        noEntryDir   = 'no changelog.d/ on {branch}'
        # The release in progress: after the newest tag, to the tip of the clone's
        # default branch (origin/HEAD's, else main, else master). It has no tag
        # yet, so it goes by the changelog's own word.
        nextLabel    = 'Unreleased'
        commits      = '{n} commits since {tag}'
        oneCommit    = '1 commit since {tag}'
        noCommits    = 'no commits since {tag}'
        commitsAll   = '{n} commits on {branch}, and no release tag yet'
        oneCommitAll = '1 commit on {branch}, and no release tag yet'
        noBranch     = 'no local {branch} branch in this clone'
        noBranchNotes = 'no local branch to read changelog.d/ from'
        behind       = 'this clone''s {branch} is behind {tag}, so the release in progress cannot be read until {branch} is pulled'
        noCount      = 'the commits could not be counted'
        noEntryCount = 'the changelog entries could not be counted'
        closing      = 'From {tag} to the tip of {branch}. The tag moves this release to Shipped.'
        closingAll   = 'From the first commit to the tip of {branch}. The tag moves this release to Shipped.'
        # The plan: the order file titled with the next release's tag, and the
        # cards a tag already cut did not contain, carried into it.
        theme        = 'Theme: {theme}'
        progress     = '{done} of {total} cards done'
        carried      = [string](Get-P20Consts).rituals.releaseCarried
        noPlan       = 'No plan for the next release yet: {prefix}Plan <id> -Milestone <major>.<minor>.<patch>, with or without a leading v, starts one.'
        emptyPlan    = 'No card names {tag} yet.'
        noPlanCarried = 'No plan for the next release yet. The cards below were carried from releases already tagged; {prefix}Plan <id> -Milestone <major>.<minor>.<patch>, with or without a leading v, starts a plan.'
        emptyPlanCarried = 'No card names {tag} yet. The cards below were carried from releases already tagged.'
        notes        = 'Release notes so far'
        # The timeline: a shipped release's own notes (its CHANGELOG.md section at
        # its tag), a checkpoint (an -rc tag) with the cards first shipped at it,
        # and a plan after the next release, which has no tag and no date yet.
        shippedNotes = 'Release notes'
        checkpoint   = 'Checkpoint {tag}'
        planned      = 'Planned'
        # The GitHub milestones a plan wraps (its order file's **GitHub milestone:**
        # lines): where each entry of the plan's one list came from, an issue's
        # tracker state, each milestone's progress, and why the tracker was not read.
        # A row's source chips: none on a card the plan holds by its release line
        # alone (the default); the milestone's title on a milestone's row; that and
        # the release line on a card joined to a milestone's issue -- the line's tag
        # said only where it names another release. Each chip's name says what it is.
        sourceMilestone = '{title}'
        sourceMilestoneName = 'GitHub milestone: {title}'
        sourceRelease = 'release line'
        sourceReleaseOther = 'release line {tag}'
        sourceReleaseName = 'Release line: {tag}'
        issueOpen    = 'Open'
        issueClosed  = 'Closed'
        milestones   = 'GitHub milestones'
        milestoneProgress = '{done} of {total} issues closed'
        milestoneProgressOne = '{done} of 1 issue closed'
        milestoneNoIssues = 'no issues yet'
        milestoneMissing = 'No GitHub milestone titled {title} in {repo}.'
        # Each not-read sentence ends at its full stop; gh's own words (the why) travel
        # apart from it, on a line of their own (milestonesWhy), never inside it.
        milestonesUnread = 'The GitHub milestones this plan wraps were not read, so only its cards show.'
        whyGhMissing = 'gh is not installed here'
        whyNotAsked  = '{space} is {status}, so its tracker is not asked'
        whyGhNoAnswer = 'gh did not answer: {error}'
        whyGhSilent  = 'gh did not answer'
        whyNotJson   = 'gh answered with something that is not JSON'
        # The suggested version: the next number, worked out from the newest
        # release tag and the kinds of the changelog.d/ entries waiting to fold.
        # {from} is the counts by kind, as suggestedFromOne/Many say them.
        suggested    = 'Suggested version: {version} ({bump}, from {from})'
        suggestedFromOne  = '{parts} entry'
        suggestedFromMany = '{parts} entries'
        suggestedKind = '{n} {kind}'
        suggestedMaintenance = 'Suggested version: {version} (patch, from {from}; a maintenance line takes patch releases only)'
        noSuggestTag = 'No suggested version: there is no release tag to count from.'
        noSuggestEntries = 'No suggested version: nothing is waiting in changelog.d/.'
        # A shipped release's cards, by what was planned (Invoke-P20ShippedGroups),
        # and the GitHub milestones reached in its window (Select-P20ReachedMilestones).
        groupPlanned = 'Planned and shipped'
        groupCarried = 'Planned and carried forward'
        groupUnplanned = 'Shipped without being planned'
        reachedOn    = 'reached {day}'
        # Where every card planned for a release is in none of its groups: it shipped in
        # an earlier release, or it was archived with nothing to ship.
        plannedEarlier = 'Every card planned for {tag} shipped in an earlier release.'
        plannedClosed = 'Every card planned for {tag} was archived with nothing to ship.'
        plannedEarlierOrClosed = 'Every card planned for {tag} shipped in an earlier release or was archived with nothing to ship.'
        # The product's sentence ends at its full stop; gh's own words (the why) go on
        # a line of their own under it, never inside it.
        reachedUnread = 'The GitHub milestones reached in this release were not read.'
        # The terminal says it once, under the releases, not under each of them.
        reachedUnreadAll = 'The GitHub milestones the releases reached were not read.'
    }
}

function Format-P20ReleasesWord {
    # One of Get-P20ReleasesWords, each {name} filled from -Values.
    param([string]$Key, [hashtable]$Values = @{})
    $text = [string](Get-P20ReleasesWords)[$Key]
    foreach ($name in @($Values.Keys)) { $text = $text.Replace('{' + $name + '}', [string]$Values[$name]) }
    return $text
}

function Test-P20ReleaseTag {
    # [v]<major>.<minor>.<patch> and nothing after it: v1.7.0 and 1.7.0 are
    # releases, v1.7.0-rc.1 is not. The shape is consts.json regex.releaseTag,
    # which agent/core/parsers.py release_version reads too.
    param([AllowEmptyString()][AllowNull()][string]$Name)
    return ("$Name" -cmatch [string](Get-P20Consts).regex.releaseTag)
}

function Get-P20ReleaseVersion {
    # A release tag's version, as a System.Version to sort by; $null for any other name.
    param([AllowEmptyString()][AllowNull()][string]$Name)
    if (-not (Test-P20ReleaseTag $Name)) { return $null }
    # Each part must fit an Int32 (System.Version's own limit): a tag that does
    # not -- v3000000000.0.0 -- is no release, rather than an overflow.
    $parts = ("$Name" -replace '^v', '').Split('.')
    $n = @(0, 0, 0)
    for ($i = 0; $i -lt 3; $i++) {
        $v = 0
        if (-not [int]::TryParse($parts[$i], [System.Globalization.NumberStyles]::None, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$v)) { return $null }
        $n[$i] = $v
    }
    return (New-Object System.Version($n[0], $n[1], $n[2]))
}

function Test-P20CheckpointTag {
    # A CHECKPOINT is a pre-release tag on the way to a release:
    # [v]<major>.<minor>.<patch>-rc.<n> and nothing after it. v1.7.0-rc.1 and
    # 1.7.0-rc.1 are checkpoints; v1.7.0-rc1, v1.7.0-beta.1 and v1.7.0 are not.
    param([AllowEmptyString()][AllowNull()][string]$Name)
    return ("$Name" -cmatch '^v?(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)-rc\.(0|[1-9][0-9]*)$')
}

function Get-P20TagOrder {
    <#
      Where a release tag or a checkpoint stands on one line, as a four-part
      System.Version to sort by: v1.7.0-rc.1 is 1.7.0.1, and v1.7.0 is
      1.7.0.<Int32.MaxValue>, after every one of its checkpoints and before
      v1.7.1's. $null for any other name, or a part that does not fit an Int32.
    #>
    param([AllowEmptyString()][AllowNull()][string]$Name)
    $last = [int]::MaxValue
    $core = "$Name"
    if (Test-P20CheckpointTag $Name) {
        $at = $core.IndexOf('-rc.')
        if (-not [int]::TryParse($core.Substring($at + 4), [System.Globalization.NumberStyles]::None, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$last)) { return $null }
        if ($last -eq [int]::MaxValue) { return $null }
        $core = $core.Substring(0, $at)
    }
    $v = Get-P20ReleaseVersion $core
    if ($null -eq $v) { return $null }
    return (New-Object System.Version($v.Major, $v.Minor, $v.Build, $last))
}

function ConvertFrom-P20CheckpointRefs {
    <#
      `git for-each-ref` lines, as ConvertFrom-P20TagRefs reads them, into the
      checkpoints, oldest first: @{ tag; date; version } with version
      Get-P20TagOrder's. Any name that is not a checkpoint is left out.
    #>
    param([string[]]$Lines = @())
    $rows = @()
    foreach ($line in @($Lines)) {
        $cols = "$line".Split([char]9)
        $name = $cols[0].Trim()
        if (-not (Test-P20CheckpointTag $name)) { continue }
        $order = Get-P20TagOrder $name
        if ($null -eq $order) { continue }
        $date = ''
        if ($cols.Count -ge 2) { $date = $cols[1].Trim() }
        $rows += , @{ tag = $name; date = $date; version = $order }
    }
    return @($rows | Sort-Object -Property @{ Expression = { $_.version } })
}

function Get-P20TimelineTags {
    <#
      PURE. The release tags and the checkpoints on one line, each
      @{ tag; date; version } with version Get-P20TagOrder's: the boundaries the
      shipped rule runs over to say which checkpoint a card first shipped at
      (Read-P20ReleaseFirstIn, Get-P20CardRelease, Invoke-P20Checkpoints).
    #>
    param($Tags = @(), $Checkpoints = @())
    $rows = @()
    foreach ($t in @($Tags) + @($Checkpoints)) {
        if ($null -eq $t) { continue }
        $rows += , @{ tag = [string]$t.tag; date = [string]$t.date; version = (Get-P20TagOrder ([string]$t.tag)) }
    }
    return @($rows | Sort-Object -Property @{ Expression = { $_.version }; Descending = $true })
}

function Invoke-P20Checkpoints {
    <#
      PURE: each checkpoint's cards, and the page each checkpoint belongs to.
      A checkpoint goes in its OWN release's box: vX.Y.Z-rc.N belongs to X.Y.Z --
      to that release where vX.Y.Z is tagged, else to the plan for X.Y.Z where it
      is the next release (-NextTag) or a later plan (-Later), else to the lowest
      release tag above it, else to the release in progress.

      A card FIRST SHIPPED AT a checkpoint by the shipped rule run with the
      checkpoints as boundaries too: Get-P20CardRelease over -Timeline
      (Get-P20TimelineTags) with -FirstIn mapping each full hash to the earliest
      boundary holding it, release or checkpoint (Read-P20ReleaseFirstIn over the
      same rows). Where that answer is a checkpoint, the card is that checkpoint's;
      where it is a release tag, the card was not whole until the release itself,
      and no checkpoint holds it. And a checkpoint lists only a card its page
      shipped: on a release's page, a card whose release (Get-P20CardRelease over
      -Tags with -ReleaseFirstIn, the release-only map) is that release; on the
      release in progress's or a plan's, a card in no release yet. A commit on a
      branch tagged v1.1.0-rc.1 that v1.1.0 does not contain ships in whichever
      later release does, and v1.1.0's checkpoint does not list its card. -Cards
      are Invoke-P20ReleasesFill's input rows (@{ id; file; title; folder; squash;
      bullets }); -Known the short hash -> full hash map.

      Returns @{ releases; next; later }: releases a map of each release tag to
      its checkpoints, next the release in progress's, later a map of each later
      plan's title to its checkpoints -- each list oldest first, each checkpoint
      the ordered @{ tag; date; cards }, its cards @{ id; file; folder; title } in
      file order (ordinal, then folder), as a release's are.
    #>
    param($Cards = @(), $Tags = @(), $Checkpoints = @(), $Timeline = @(), $FirstIn = @{}, [hashtable]$Known = @{}, $ReleaseFirstIn = @{}, [string]$NextTag = '', [string[]]$Later = @())
    $releases = @{}
    foreach ($t in @($Tags)) { $releases[[string]$t.tag] = @() }
    $laterMap = @{}
    foreach ($l in @($Later)) { if ($l) { $laterMap[[string]$l] = @() } }
    $next = @()
    $oldestFirst = @(@($Checkpoints) | Where-Object { $null -ne $_ } | Sort-Object -Property @{ Expression = { Get-P20TagOrder ([string]$_.tag) } })
    if ($oldestFirst.Count -eq 0) { return @{ releases = $releases; next = [object[]]@(); later = $laterMap } }

    # Each checkpoint to its page: its own release, else its own plan, else the
    # lowest release tag above it, else the release in progress. A page is
    # @{ kind = 'release' | 'next' | 'later'; tag }.
    $byVersion = @{}
    foreach ($t in @($Tags)) { if ($null -ne $t) { $byVersion[[string](Get-P20ReleaseVersion ([string]$t.tag))] = [string]$t.tag } }
    $planOf = @{}
    if ($NextTag) { $v = Get-P20ReleaseVersion $NextTag; if ($null -ne $v) { $planOf[[string]$v] = @{ kind = 'next'; tag = $NextTag } } }
    foreach ($l in @($Later)) {
        $v = Get-P20ReleaseVersion ([string]$l)
        if ($null -ne $v -and -not $planOf.ContainsKey([string]$v)) { $planOf[[string]$v] = @{ kind = 'later'; tag = [string]$l } }
    }
    $releasesUp = @(@($Tags) | Where-Object { $null -ne $_ } | Sort-Object -Property @{ Expression = { $_.version } })
    $pageOf = @{}
    $rows = @{}
    foreach ($cp in $oldestFirst) {
        $name = [string]$cp.tag
        $rows[$name] = [ordered]@{ tag = $name; date = [string]$cp.date; cards = [object[]]@() }
        $order = Get-P20TagOrder $name
        $own = [string](New-Object System.Version($order.Major, $order.Minor, $order.Build))
        $page = $null
        if ($byVersion.ContainsKey($own)) { $page = @{ kind = 'release'; tag = $byVersion[$own] } }
        elseif ($planOf.ContainsKey($own)) { $page = $planOf[$own] }
        else {
            foreach ($t in $releasesUp) {
                if ((Get-P20TagOrder ([string]$t.tag)) -gt $order) { $page = @{ kind = 'release'; tag = [string]$t.tag }; break }
            }
            if ($null -eq $page) { $page = @{ kind = 'next'; tag = '' } }
        }
        $pageOf[$name] = $page
    }

    # The cards, in file order, each to the checkpoint it first shipped at --
    # where that checkpoint's page shipped it.
    $names = New-Object 'System.Collections.Generic.List[string]'
    $byFile = @{}
    foreach ($c in @($Cards)) {
        if ($null -eq $c) { continue }
        $key = [string]$c.file + [char]0 + [string]$c.folder
        if ($byFile.ContainsKey($key)) { continue }
        $byFile[$key] = $c
        $names.Add($key)
    }
    $names.Sort([System.StringComparer]::Ordinal)
    foreach ($key in $names) {
        $c = $byFile[$key]
        $pick = Get-P20CardRelease -Squash @($c.squash) -Bullets @($c.bullets) -Known $Known -FirstIn $FirstIn -Tags $Timeline
        $at = [string]$pick.tag
        if (-not $at -or -not $rows.ContainsKey($at)) { continue }
        $shipped = [string](Get-P20CardRelease -Squash @($c.squash) -Bullets @($c.bullets) -Known $Known -FirstIn $ReleaseFirstIn -Tags $Tags).tag
        $page = $pageOf[$at]
        if ($page.kind -eq 'release') { if ($shipped -cne [string]$page.tag) { continue } }
        elseif ($shipped) { continue }
        $rows[$at].cards = [object[]](@($rows[$at].cards) + , ([ordered]@{ id = [string]$c.id; file = [string]$c.file; folder = [string]$c.folder; title = [string]$c.title }))
    }

    foreach ($cp in $oldestFirst) {
        $name = [string]$cp.tag
        $page = $pageOf[$name]
        switch ($page.kind) {
            'release' { $releases[[string]$page.tag] = [object[]](@($releases[[string]$page.tag]) + , $rows[$name]) }
            'later' { $laterMap[[string]$page.tag] = [object[]](@($laterMap[[string]$page.tag]) + , $rows[$name]) }
            default { $next += , $rows[$name] }
        }
    }
    return @{ releases = $releases; next = [object[]]$next; later = $laterMap }
}

function ConvertFrom-P20TagRefs {
    <#
      `git for-each-ref` lines -- name, a tab, its day (yyyy-MM-dd), and, after
      another tab, its moment (ISO 8601 with its offset) and, after a third, its
      object type (`tag` for an annotated tag, `commit` for a lightweight one) --
      into the release tags, newest version first: @{ tag; date; version; at;
      annotated; windowEnd }, at '' where the line has no moment, annotated true
      only where the type says `tag`, windowEnd '' until Set-P20TagWindowEnds
      fills it. Anything that is not a release tag, or whose version does not
      parse, is left out.
    #>
    param([string[]]$Lines = @())
    $rows = @()
    foreach ($line in @($Lines)) {
        $cols = "$line".Split([char]9)
        if ($cols.Count -lt 1) { continue }
        $name = $cols[0].Trim()
        $version = Get-P20ReleaseVersion $name
        if ($null -eq $version) { continue }
        $date = ''
        if ($cols.Count -ge 2) { $date = $cols[1].Trim() }
        $at = ''
        if ($cols.Count -ge 3) { $at = $cols[2].Trim() }
        $annotated = ($cols.Count -ge 4 -and $cols[3].Trim() -ceq 'tag')
        $rows += , @{ tag = $name; date = $date; version = $version; at = $at; annotated = $annotated; windowEnd = '' }
    }
    return @($rows | Sort-Object -Property @{ Expression = { $_.version }; Descending = $true })
}

function Get-P20ChangelogProseLines {
    <#
      PURE. The lines of a CHANGELOG.md that are not inside a fenced code block, in
      order: the one place the fence rule lives, so every reader of a release's
      section (its day, its count, its notes) skips what a heading or an entry
      only looks like. A fence is a line of three or more backticks or tildes
      (up to three spaces in); it is closed by a fence of the same character, at
      least as long, with no text after it, and one never closed runs to the end
      of the text. The fence lines themselves are not returned. Either line ending
      reads.
    #>
    param([AllowEmptyString()][AllowNull()][string]$Text)
    $mark = ''
    $width = 0
    $out = New-Object System.Collections.Generic.List[string]
    foreach ($line in @("$Text" -split "\r?\n")) {
        $f = [regex]::Match($line, '^\s{0,3}(`{3,}|~{3,})(.*)$')
        if ($mark) {
            if ($f.Success -and $f.Groups[1].Value.Substring(0, 1) -ceq $mark -and $f.Groups[1].Value.Length -ge $width -and -not $f.Groups[2].Value.Trim()) { $mark = '' }
            continue
        }
        if ($f.Success) {
            $mark = $f.Groups[1].Value.Substring(0, 1)
            $width = $f.Groups[1].Value.Length
            continue
        }
        [void]$out.Add($line)
    }
    return $out.ToArray()
}

function Get-P20ChangelogReleaseDay {
    <#
      PURE. The day a CHANGELOG.md dates a release: the date, as a DateTime with no
      zone, of the `## [x.y.z] - yyyy-MM-dd` heading whose version is -Tag's by
      Test-P20SameRelease (a tag with or without its v, a heading either way). The
      first such heading counts, and a line inside a fenced block
      (Get-P20ChangelogProseLines) is not a heading. $null when the text has none, or when its date is not a day --
      the caller then reads the commit's own time. Either line ending reads.
    #>
    param([AllowEmptyString()][AllowNull()][string]$Text, [string]$Tag)
    foreach ($line in @(Get-P20ChangelogProseLines -Text $Text)) {
        $m = [regex]::Match($line, '^##\s+\[([^\]]+)\]\s+-\s+(\S+)\s*$')
        if (-not $m.Success) { continue }
        if (-not (Test-P20SameRelease -A $m.Groups[1].Value -B $Tag)) { continue }
        $day = [DateTime]::MinValue
        $ok = [DateTime]::TryParseExact($m.Groups[2].Value, 'yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::None, [ref]$day)
        if (-not $ok) { return $null }
        return $day.Date
    }
    return $null
}

function Get-P20DayEnd {
    <#
      PURE. The one place a heading's day becomes a moment: the last second of -Day
      (23:59:59) at -Offset (a TimeSpan from UTC), as a UTC DateTime. Which offset is
      the caller's choice (Set-P20TagWindowEnds passes the tagged commit's own).
    #>
    param([DateTime]$Day, [TimeSpan]$Offset = ([TimeSpan]::Zero))
    return ([DateTimeOffset]::new($Day.Year, $Day.Month, $Day.Day, 23, 59, 59, $Offset)).UtcDateTime
}

function Get-P20MomentOffset {
    # The UTC offset an ISO 8601 moment's text carries (+02:00, -08:00, +05:30); Z, a
    # bare day or anything else is UTC.
    param([AllowEmptyString()][AllowNull()][string]$Text)
    $m = [regex]::Match("$Text", '([+-])([0-9]{2}):([0-9]{2})$')
    if (-not $m.Success) { return [TimeSpan]::Zero }
    $span = New-Object System.TimeSpan([int]$m.Groups[2].Value, [int]$m.Groups[3].Value, 0)
    if ($m.Groups[1].Value -ceq '-') { return $span.Negate() }
    return $span
}

function Set-P20TagWindowEnds {
    <#
      PURE. Where a release's milestone window ends, for the tags of
      ConvertFrom-P20TagRefs. An annotated tag keeps its own time (windowEnd stays
      ''). A lightweight tag records none, so its window ends at the last second of
      the day its CHANGELOG.md heading dates the release (Get-P20ChangelogReleaseDay,
      read at the tagged commit: -Changelogs maps each tag to that text), in the
      offset its commit carries (Get-P20DayEnd), taking the EARLIER of that and the
      next tag's own moment in time order -- its commit's time, or an annotated
      tag's own -- and never before its own commit. With no usable heading it stays
      '' and the commit's time stands. The end is an ISO 8601 UTC moment. Returns the
      same tags, filled, each with its place in time order (order).
    #>
    param($Tags = @(), [hashtable]$Changelogs = @{})
    $timed = @()
    foreach ($t in @($Tags)) {
        if ($null -eq $t) { continue }
        $t['windowEnd'] = ''
        $m = ConvertTo-P20Moment $t.at
        $text = [string]$t.at
        if ($null -eq $m) { $m = ConvertTo-P20Moment $t.date; $text = '' }
        if ($null -ne $m) { $timed += , @{ row = $t; m = $m; text = $text } }
    }
    $timed = @($timed | Sort-Object -Property @{ Expression = { $_.m } }, @{ Expression = { $_.row.version } })
    for ($i = 0; $i -lt $timed.Count; $i++) {
        $t = $timed[$i].row
        # The tags' own time order, which Select-P20ReachedMilestones keeps when two ends tie.
        $t['order'] = $i
        if ($t.annotated) { continue }
        $day = Get-P20ChangelogReleaseDay -Text ([string]$Changelogs[[string]$t.tag]) -Tag ([string]$t.tag)
        if ($null -eq $day) { continue }
        $end = Get-P20DayEnd -Day $day -Offset (Get-P20MomentOffset $timed[$i].text)
        if ($i + 1 -lt $timed.Count -and $timed[$i + 1].m -lt $end) { $end = $timed[$i + 1].m }
        if ($end -lt $timed[$i].m) { $end = $timed[$i].m }
        $t['windowEnd'] = $end.ToString('yyyy-MM-ddTHH:mm:ssZ', [System.Globalization.CultureInfo]::InvariantCulture)
    }
    return @($Tags)
}

function Get-P20CardRelease {
    <#
      Which release a card shipped in. -Squash and -Bullets are the card's
      hashes (Get-P20CardSquashHashes, Get-P20CardBulletHashes); -Known maps a
      short hash to the repository's full one (Find-P20RepoHashes), and a hash
      not in it is skipped; -FirstIn maps a full hash to the earliest release
      holding it (Read-P20ReleaseFirstIn); -Tags is ConvertFrom-P20TagRefs's, the rows
      Read-P20ReleaseFirstIn read (their `cut` says which of two releases is later).
      The hashes are the squash bullets the repository has, else the other
      bullets it has. Each is in its earliest release or in none; the card
      shipped in the LATEST of those, and in none if any hash is in none.
      Returns @{ hash; full; source; tag } -- hash the one that decided (the
      last in the card of those that did), source 'squash' or 'bullet', tag ''
      when the card is not in a release -- or every field '' when no hash is here.
    #>
    param([string[]]$Squash = @(), [string[]]$Bullets = @(), [hashtable]$Known = @{}, $FirstIn = @{}, $Tags = @())
    $version = Get-P20TagCutMap -Tags $Tags
    foreach ($pair in @(@('squash', @($Squash)), @('bullet', @($Bullets)))) {
        $here = @(@($pair[1]) | Where-Object { $_ -and $Known.ContainsKey([string]$_) })
        if ($here.Count -eq 0) { continue }
        $best = $null
        foreach ($h in $here) {
            $full = [string]$Known[[string]$h]
            $tag = ''
            if ($FirstIn.ContainsKey($full)) { $tag = [string]$FirstIn[$full] }
            $row = @{ hash = [string]$h; full = $full; source = $pair[0]; tag = $tag }
            if ($null -eq $best) { $best = $row; continue }
            if ($best.tag -eq '') { if ($tag -eq '') { $best = $row }; continue }
            if ($tag -eq '' -or $version[$tag] -ge $version[$best.tag]) { $best = $row }
        }
        # Every full hash the card has here, squash and bullet alike (the release is decided by one
        # source, the other releases it also shipped in by all of them): what Get-P20CardAlsoIn asks about.
        $best['fulls'] = [string[]]@(@(@($Squash) + @($Bullets)) | Where-Object { $_ -and $Known.ContainsKey([string]$_) } | ForEach-Object { [string]$Known[[string]$_] } | Select-Object -Unique)
        return $best
    }
    return @{ hash = ''; full = ''; source = ''; tag = ''; fulls = [string[]]@() }
}

function Get-P20TagCutMap {
    <#
      PURE. Each release tag's place in the one order "earlier" and "later" mean: the cut order
      Read-P20ReleaseFirstIn stamped on the rows (`cut`), so a map and a card agree; rows it
      never read (a hand-built table) are later by version. A hashtable of tag name -> a
      sortable value.
    #>
    param($Tags = @())
    $version = @{}
    $stamped = $true
    foreach ($t in @($Tags)) { if ($null -eq $t -or $null -eq $t.cut) { $stamped = $false } }
    foreach ($t in @($Tags)) { if ($stamped) { $version[[string]$t.tag] = [int]$t.cut } else { $version[[string]$t.tag] = $t.version } }
    return $version
}

function Get-P20HoldsPairThreshold {
    # Up to this many commits asked of one pair of releases, each is its own `git merge-base --is-ancestor`
    # (one process, a few tens of milliseconds); above it the pair is read once, `rev-list <first> --not <release>`.
    return 4
}

function New-P20ReleaseHolds {
    <#
      What "this release holds that commit" is read from: the tags' ancestry (-Merged, the map
      Read-P20TagAncestry returns -- a tag reaches itself and every tag below it; read here when
      not given) and, for what that cannot say, the clone. -Root '' reads no git, so only the
      ancestry answers. Only the answers are kept: `answers`, "<hash>|<release>" -> held or not.
      Get-P20CardAlsoAsks says what will be asked, Resolve-P20ReleaseHolds answers them together,
      Test-P20ReleaseHolds reads the answer.
    #>
    param([string]$Root = '', [hashtable]$Merged = $null)
    if ($null -eq $Merged) { $Merged = @{}; if ($Root) { $Merged = Read-P20TagAncestry -Root $Root } }
    return @{ root = $Root; merged = $Merged; answers = @{} }
}

function Test-P20ReleaseReaches {
    # The part the ancestry answers: -Release is -First, or reaches it, so holds every commit -First holds.
    param($Holds, [string]$Release, [string]$First)
    if ($Release -ceq $First) { return $true }
    return ($Holds.merged.ContainsKey($Release) -and @($Holds.merged[$Release]) -ccontains $First)
}

function Test-P20ReleaseHolds {
    <#
      Whether the release -Release holds the commit -Hash (a full hash), which -First (a release)
      holds first: reachable from the release's tag. -First being a tag the release reaches answers
      it from the ancestry; otherwise the commit may still sit in a base both releases share with no
      tag between (a patch branch and the line it left), or come in through a merge's second parent,
      and the answer is the one Resolve-P20ReleaseHolds kept (or, asked cold, one `merge-base
      --is-ancestor`). With no clone, or a read that fails, it is not held.
    #>
    param($Holds, [string]$Hash, [string]$Release, [string]$First)
    if (Test-P20ReleaseReaches -Holds $Holds -Release $Release -First $First) { return $true }
    if (-not $Holds.root) { return $false }
    $key = $Hash + '|' + $Release
    if (-not $Holds.answers.ContainsKey($key)) {
        $one = Invoke-P20TrackerRead 'git' @('-C', $Holds.root, 'merge-base', '--is-ancestor', $Hash, ('refs/tags/' + $Release))
        $Holds.answers[$key] = ($one.Code -eq 0)
    }
    return [bool]$Holds.answers[$key]
}

function Get-P20CardAlsoAsks {
    <#
      PURE. The questions Get-P20CardAlsoIn will ask git for one card: @{ hash; release; first } for each
      commit whose first release the card's release does not reach by the ancestry. -Release, -Fulls,
      -FirstIn and -Holds are Get-P20CardAlsoIn's.
    #>
    param([string]$Release = '', $Fulls = @(), $FirstIn = @{}, $Holds = $null)
    $asks = @()
    if (-not $Release -or $null -eq $Holds -or -not $Holds.root) { return $asks }
    foreach ($full in @($Fulls)) {
        if (-not $FirstIn.ContainsKey([string]$full)) { continue }
        $first = [string]$FirstIn[[string]$full]
        if (-not $first -or (Test-P20ReleaseReaches -Holds $Holds -Release $Release -First $first)) { continue }
        $asks += , @{ hash = [string]$full; release = $Release; first = $first }
    }
    return $asks
}

function Resolve-P20ReleaseHolds {
    <#
      Answer -Asks (Get-P20CardAlsoAsks's rows) and keep only the answers. The asks are grouped by pair
      (the first release and the card's): a pair with up to Get-P20HoldsPairThreshold commits is a
      `merge-base --is-ancestor` each; a larger one is read once, `rev-list <first> --not <release>` -- the
      commits the first release has and the card's lacks, which GROWS with how far apart the two lines are
      (a few where a patch branch left a line lately, a whole line's worth where they parted long ago) -- and
      each commit is answered from it, the list dropped as soon as the pair is done. So the processes are at
      most the commits of the small pairs plus one for each large pair, and what is kept is a yes or no per
      commit and release. A failed read answers not held.
    #>
    param($Holds, $Asks = @())
    if ($null -eq $Holds -or -not $Holds.root) { return }
    $pairs = @{}
    foreach ($ask in @($Asks)) {
        $key = [string]$ask.hash + '|' + [string]$ask.release
        if ($Holds.answers.ContainsKey($key)) { continue }
        $pk = [string]$ask.first + '|' + [string]$ask.release
        if (-not $pairs.ContainsKey($pk)) { $pairs[$pk] = @{ first = [string]$ask.first; release = [string]$ask.release; hashes = New-Object 'System.Collections.Generic.HashSet[string]' } }
        [void]$pairs[$pk].hashes.Add([string]$ask.hash)
    }
    $limit = Get-P20HoldsPairThreshold
    foreach ($pair in @($pairs.Values)) {
        $release = $pair.release
        if ($pair.hashes.Count -le $limit) {
            foreach ($h in @($pair.hashes)) {
                $one = Invoke-P20TrackerRead 'git' @('-C', $Holds.root, 'merge-base', '--is-ancestor', $h, ('refs/tags/' + $release))
                $Holds.answers[$h + '|' + $release] = ($one.Code -eq 0)
            }
            continue
        }
        $read = Invoke-P20TrackerRead 'git' @('-C', $Holds.root, 'rev-list', ('refs/tags/' + $pair.first), '--not', ('refs/tags/' + $release))
        $lacks = $null
        if ($read.Code -eq 0) {
            $lacks = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::Ordinal)
            foreach ($line in @($read.Out)) { $l = "$line".Trim(); if ($l) { [void]$lacks.Add($l) } }
        }
        foreach ($h in @($pair.hashes)) { $Holds.answers[$h + '|' + $release] = ($null -ne $lacks -and -not $lacks.Contains($h)) }
        $lacks = $null
    }
}

function Get-P20CardAlsoIn {
    <#
      The releases a card ALSO shipped in: where the card's release (-Release, the latest of its
      commits' first-in releases, Get-P20CardRelease's) does not hold every one of its commits
      (-Fulls), the release that first holds each commit it misses -- each named once, in cut
      order. A commit another release holds first and -Release holds anyway adds nothing, and a
      commit in no release was never a first-in. -Holds is New-P20ReleaseHolds's; none, and the
      list is empty. The card's release itself is never moved by this.
    #>
    param([string]$Release = '', $Fulls = @(), $FirstIn = @{}, $Tags = @(), $Holds = $null)
    if (-not $Release -or $null -eq $Holds) { return [string[]]@() }
    $order = Get-P20TagCutMap -Tags $Tags
    $also = @{}
    foreach ($full in @($Fulls)) {
        if (-not $FirstIn.ContainsKey([string]$full)) { continue }
        $first = [string]$FirstIn[[string]$full]
        if (-not $first -or $first -ceq $Release -or $also.ContainsKey($first)) { continue }
        if (Test-P20ReleaseHolds -Holds $Holds -Hash ([string]$full) -Release $Release -First $first) { continue }
        $also[$first] = $true
    }
    return [string[]]@($also.Keys | Sort-Object -Property @{ Expression = { $order[[string]$_] } })
}

function Invoke-P20ReleasesFill {
    <#
      PURE: the cards and the tags into the read. -Cards are rows of
      @{ id; file; title; folder; squash; bullets }; -Tags ConvertFrom-P20TagRefs's;
      -FirstIn each full hash's earliest release; -Known a short hash -> full
      hash map of what the repository has. A card is its folder AND its file: a
      fresh card in current/ beside an archived one of the same name is two.
      Returns @{ tags; cards }: each tag newest first with its cards in file
      order (ordinal, then folder), and each card with its state
      (shipped, unreleased, notInClone, noCommit), shippedIn, the hash that stood for it and
      its source, and the line the card view prints.
    #>
    param($Cards = @(), $Tags = @(), $FirstIn = @{}, [hashtable]$Known = @{}, $Holds = $null, [string[]]$AlsoFor = $null)
    $names = New-Object 'System.Collections.Generic.List[string]'
    $byFile = @{}
    foreach ($c in @($Cards)) {
        if ($null -eq $c) { continue }
        # File first, then folder, so the ordinal sort is by file name.
        $key = [string]$c.file + [char]0 + [string]$c.folder
        if ($byFile.ContainsKey($key)) { continue }
        $byFile[$key] = $c
        $names.Add($key)
    }
    $names.Sort([System.StringComparer]::Ordinal)
    $outCards = @()
    $perTag = @{}
    foreach ($t in @($Tags)) { $perTag[[string]$t.tag] = @() }
    # What the also rule has to ask git, asked together first: by pair of releases, not card by card.
    if ($null -ne $Holds) {
        $asks = @()
        foreach ($key in $names) {
            $c = $byFile[$key]
            if ($null -ne $AlsoFor -and ($AlsoFor -cnotcontains ([string]$c.folder + '/' + [string]$c.file))) { continue }
            $p = Get-P20CardRelease -Squash @($c.squash) -Bullets @($c.bullets) -Known $Known -FirstIn $FirstIn -Tags $Tags
            if ([string]$p.tag) { $asks += @(Get-P20CardAlsoAsks -Release ([string]$p.tag) -Fulls @($p.fulls) -FirstIn $FirstIn -Holds $Holds) }
        }
        Resolve-P20ReleaseHolds -Holds $Holds -Asks $asks
    }
    foreach ($key in $names) {
        $c = $byFile[$key]
        $f = [string]$c.file
        $pick = Get-P20CardRelease -Squash @($c.squash) -Bullets @($c.bullets) -Known $Known -FirstIn $FirstIn -Tags $Tags
        $tag = [string]$pick.tag
        $state = 'noCommit'
        $line = Format-P20ReleasesWord 'noCommit'
        $alsoIn = [string[]]@()
        if ($tag) {
            $state = [string](Get-P20Consts).rituals.releaseCardShipped; $line = Format-P20ReleasesWord 'shipped' @{ tag = $tag }
            # -AlsoFor: only these cards (folder/file) are asked, where a read keeps one card's row.
            $asking = $Holds
            if ($null -ne $AlsoFor -and ($AlsoFor -cnotcontains ([string]$c.folder + '/' + $f))) { $asking = $null }
            $alsoIn = [string[]]@(Get-P20CardAlsoIn -Release $tag -Fulls @($pick.fulls) -FirstIn $FirstIn -Tags $Tags -Holds $asking)
            if ($alsoIn.Count -gt 0) { $line = Format-P20ReleasesWord 'shippedAlso' @{ tag = $tag; also = ($alsoIn -join ', ') } }
        }
        elseif ($pick.hash) { $state = 'unreleased'; $line = Format-P20ReleasesWord 'unreleased' }
        elseif ((@($c.squash) + @($c.bullets) | Where-Object { $_ }).Count -gt 0) {
            # It had commits; the clone has none of them. Not "No commit", which
            # would be false, and not unreleased, which the clone cannot say.
            $state = 'notInClone'; $line = Format-P20ReleasesWord 'notInClone'
        }
        $hash = $null
        $source = $null
        if ($pick.hash) { $hash = [string]$pick.hash; $source = [string]$pick.source }
        $shippedIn = $null
        if ($tag) { $shippedIn = $tag }
        $row = [ordered]@{
            id         = [string]$c.id
            file       = $f
            title      = [string]$c.title
            folder     = [string]$c.folder
            state      = $state
            shippedIn  = $shippedIn
            alsoIn     = [string[]]@($alsoIn)
            hash       = $hash
            hashSource = $source
            line       = $line
        }
        $outCards += , $row
        if ($tag) { $perTag[$tag] += , ([ordered]@{ id = $row.id; file = $f; folder = $row.folder; title = $row.title }) }
    }
    $outTags = @()
    foreach ($t in @($Tags)) {
        $outTags += , ([ordered]@{ tag = [string]$t.tag; date = [string]$t.date; cards = [object[]]@($perTag[[string]$t.tag]) })
    }
    return @{ tags = [object[]]$outTags; cards = [object[]]$outCards }
}

function Get-P20CardRound {
    # An archived card's round, from its file name's -r<n> before the extension
    # (Task7-a-r10.prompt.md is 10); 0 for a file with none.
    param([string]$File)
    $m = [regex]::Match("$File", '-r([0-9]+)\.[^-]*$')
    if (-not $m.Success) { return 0 }
    $n = 0
    if (-not [int]::TryParse($m.Groups[1].Value, [ref]$n)) { return 0 }
    return $n
}

function Select-P20ReleaseCardOfId {
    <#
      One card for an id among -Rows that share it: a card still open (current/ or
      backlog/) before an archived one -- the work came back -- and among the same
      kind the later round (-r10 after -r9, by number), then the later file name,
      ordinal.
    #>
    param($Rows = @(), [string]$Archive = 'archive')
    $best = $null
    foreach ($r in @($Rows)) {
        if ($null -eq $best) { $best = $r; continue }
        $openR = ([string]$r.folder -ne $Archive)
        $openB = ([string]$best.folder -ne $Archive)
        if ($openR -ne $openB) { if ($openR) { $best = $r }; continue }
        $roundR = Get-P20CardRound ([string]$r.file)
        $roundB = Get-P20CardRound ([string]$best.file)
        if ($roundR -ne $roundB) { if ($roundR -gt $roundB) { $best = $r }; continue }
        if ([string]::CompareOrdinal([string]$r.file, [string]$best.file) -gt 0) { $best = $r }
    }
    return $best
}

function Get-P20PlanTitles {
    <#
      PURE: every plan's title. A PLAN'S TITLE comes from an order file whose
      heading names it and which the one rule resolves that title to (a file at
      another slug does not count), or from the release line of a card that has
      not shipped; only a title that is a release tag (Get-P20ReleaseVersion) is a
      plan. A plan is its VERSION: 1.9.0 and v1.9.0 are one plan, shown under the
      spelling of its order file where it has one, else of the first card that
      names it (first by file name, ordinal). Returns @{ title; version } rows, lowest version first -- one row
      a version, so the order needs no tie-break (Windows PowerShell 5.1's
      Sort-Object is not stable). Mirror: _plan_titles in agent/core/parsers.py.
    #>
    param($Cards = @(), [hashtable]$Files = @{})
    $byCard = @{}
    # "The first card" is the first by file name, compared ordinally; a card with no file keeps
    # its place in the input, after those that have one. Explicit: Sort-Object is not stable on 5.1.
    $ordered = New-Object System.Collections.Generic.List[object]
    $at = 0
    foreach ($row in @($Cards)) { if ($row) { [void]$ordered.Add(@{ Row = $row; Index = $at; File = [string]$row.file }) }; $at++ }
    $ordered.Sort([System.Comparison[object]] {
            param($a, $b)
            if (($a.File -eq '') -ne ($b.File -eq '')) { if ($a.File -eq '') { return 1 } else { return -1 } }
            $byFile = [string]::CompareOrdinal($a.File, $b.File)
            if ($byFile -ne 0) { return $byFile }
            return $a.Index.CompareTo($b.Index)
        })
    foreach ($entry in $ordered) {
        $row = $entry.Row
        if (-not $row -or -not [string]$row.release -or [string]$row.state -ceq [string](Get-P20Consts).rituals.releaseCardShipped) { continue }
        $v = Get-P20ReleaseVersion ([string]$row.release)
        if ($null -ne $v -and -not $byCard.ContainsKey([string]$v)) { $byCard[[string]$v] = [string]$row.release }
    }
    $byFile = @{}
    foreach ($key in @(Get-P20ReleaseFileKeys -Files $Files)) {
        $t = Get-P20MilestoneTitle ([string]$Files[$key])
        if (-not $t) { continue }
        # Only the file the one rule finds for its own title is that title's.
        if ((Select-P20ReleaseOrderFile -Files $Files -Title $t).Key -cne [string]$key) { continue }
        $v = Get-P20ReleaseVersion $t
        if ($null -ne $v -and -not $byFile.ContainsKey([string]$v)) { $byFile[[string]$v] = $t }
    }
    $rows = @()
    foreach ($k in @(@($byCard.Keys) + @($byFile.Keys) | Select-Object -Unique)) {
        $title = $byCard[$k]
        if ($byFile.ContainsKey($k)) { $title = $byFile[$k] }
        $rows += , @{ title = [string]$title; version = [System.Version]$k }
    }
    return @($rows | Sort-Object -Property @{ Expression = { $_.version } })
}

function Test-P20SameRelease {
    # Whether two release titles are one group: equal ignoring case, or the same version
    # (1.9.0 and v1.9.0). Mirror: _same_release in agent/core/parsers.py.
    param([string]$A, [string]$B)
    if ($A.ToLowerInvariant() -ceq $B.ToLowerInvariant()) { return $true }
    $va = Get-P20ReleaseVersion $A; $vb = Get-P20ReleaseVersion $B
    return ($null -ne $va -and $null -ne $vb -and $va -eq $vb)
}

function Select-P20PlanOrderFile {
    <#
      PURE: the order file of the PLAN a title names, matched by version: of the files whose
      own heading is that version in either spelling (and is the file the one rule finds for
      that heading), the first in Get-P20ReleaseFileKeys order -- releases/ before
      milestones/, then by name. A title that is no release tag, or a plan with no such file,
      is Select-P20ReleaseOrderFile's answer. The shape it returns.
      Mirror: release_plan_file in agent/core/parsers.py.
    #>
    param([hashtable]$Files = @{}, [AllowEmptyString()][string]$Title)
    $v = Get-P20ReleaseVersion $Title
    if ($null -ne $v) {
        foreach ($key in @(Get-P20ReleaseFileKeys -Files $Files)) {
            $heading = Get-P20MilestoneTitle ([string]$Files[$key])
            if (-not $heading) { continue }
            $hv = Get-P20ReleaseVersion $heading
            if ($null -eq $hv -or $hv -ne $v) { continue }
            if ((Select-P20ReleaseOrderFile -Files $Files -Title $heading).Key -cne [string]$key) { continue }
            return @{ Key = [string]$key; Text = [string]$Files[$key]; Exists = $true; Other = ''; OtherKey = '' }
        }
    }
    return (Select-P20ReleaseOrderFile -Files $Files -Title $Title)
}

function Test-P20PlanMaintenance {
    # PURE: whether the plan a title names has an order file marked `**Maintenance:** yes`,
    # the file found by version (Select-P20PlanOrderFile). Mirror: release_maintenance.
    param([string]$Title, [hashtable]$Files = @{})
    $found = Select-P20PlanOrderFile -Files $Files -Title $Title
    return [bool]($found -and $found.Exists -and (Test-P20ReleaseMaintenance ([string]$found.Text)))
}

function Test-P20PlanPassed {
    <#
      PURE: whether a plan has been passed. A plan (a release title, -Title) is
      PASSED when a release tag at or above its version exists in its own major,
      on any line, or when any release tag exists in the NEXT major (v2.0.0 passes
      every 1.x plan left behind). A tag two or more majors up passes nothing, so a
      stray far-ahead tag (v10.0.0) moves no 1.x plan. A plan whose order file
      carries `**Maintenance:** yes` (Test-P20ReleaseMaintenance) is judged within
      its own major.minor line only, so a v1.7.1 so marked stays in progress after
      v1.8.0 is tagged. The cards that name a passed plan are carried. -Tags are
      @{ tag; version } rows (ConvertFrom-P20TagRefs's); a pre-release tag is
      none of them. Mirror: release_passed in agent/core/parsers.py.
    #>
    param([string]$Title, [hashtable]$Files = @{}, $Tags = @())
    $v = Get-P20ReleaseVersion $Title
    if ($null -eq $v) { return $false }
    $maintenance = Test-P20PlanMaintenance -Title $Title -Files $Files
    foreach ($t in @($Tags)) {
        if (-not $t -or $null -eq $t.version) { continue }
        if ($maintenance) {
            if ($t.version.Major -ne $v.Major -or $t.version -lt $v -or $t.version.Minor -ne $v.Minor) { continue }
            return $true
        }
        if ($t.version.Major -eq $v.Major + 1) { return $true }
        if ($t.version.Major -ne $v.Major -or $t.version -lt $v) { continue }
        return $true
    }
    return $false
}

function Select-P20NextPlan {
    <#
      PURE: which plan is next. THE NEXT RELEASE is the lowest plan
      (Get-P20PlanTitles) that is not passed (Test-P20PlanPassed): no release tag
      of its own major at or above it, or -- for a plan marked
      `**Maintenance:** yes` -- none on its own major.minor line. With no tag, the
      lowest plan. '' for none.
    #>
    param($Cards = @(), [hashtable]$Files = @{}, $Tags = @())
    foreach ($p in @(Get-P20PlanTitles -Cards $Cards -Files $Files)) {
        if (Test-P20PlanPassed -Title ([string]$p.title) -Files $Files -Tags $Tags) { continue }
        return [string]$p.title
    }
    return ''
}

function Select-P20CarryPlan {
    <#
      PURE: the plan a carry puts cards into: the lowest plan not passed that is ORDINARY
      -- a plan marked `**Maintenance:** yes` is a line of its own and takes no card another
      release left behind (Test-P20PlanMaintenance). '' for none, and where there is no
      plan at all. Mirror: _carry_plan in agent/core/parsers.py.
    #>
    param($Cards = @(), [hashtable]$Files = @{}, $Tags = @())
    foreach ($p in @(Get-P20PlanTitles -Cards $Cards -Files $Files)) {
        if (Test-P20PlanPassed -Title ([string]$p.title) -Files $Files -Tags $Tags) { continue }
        if (Test-P20PlanMaintenance -Title ([string]$p.title) -Files $Files) { continue }
        return [string]$p.title
    }
    return ''
}

function Select-P20NextLineTags {
    <#
      PURE: the tags the release in progress is counted from -- its commits, compare link and
      notes -- newest first: every tag, so the newest overall, for an ordinary plan; for a plan
      marked `**Maintenance:** yes`, the tags of its own major.minor line (v1.7.1 counts from
      v1.7.0, not v1.8.0), else -- the line having no tag -- the tags below the plan (plan
      v1.7.1, tags v1.6.0 and v1.8.0: from v1.6.0), else none, which counts from the start of
      the branch as an ordinary plan with no tag does. -Tags newest first.
    #>
    param($Cards = @(), [hashtable]$Files = @{}, $Tags = @())
    $next = Select-P20NextPlan -Cards $Cards -Files $Files -Tags $Tags
    if (-not $next -or -not (Test-P20PlanMaintenance -Title $next -Files $Files)) { return @($Tags) }
    $v = Get-P20ReleaseVersion $next
    $all = @(@($Tags) | Where-Object { $_ -and $null -ne $_.version })
    $line = @($all | Where-Object { $_.version.Major -eq $v.Major -and $_.version.Minor -eq $v.Minor })
    if ($line.Count -gt 0) { return $line }
    return @($all | Where-Object { $_.version -lt $v })
}

function Select-P20LaterPlans {
    <#
      PURE: the plans after the next release, lowest version first -- every plan
      (Get-P20PlanTitles) above the next one that is not passed (Test-P20PlanPassed).
      None where there is no next release.
    #>
    param($Cards = @(), [hashtable]$Files = @{}, $Tags = @())
    $next = Select-P20NextPlan -Cards $Cards -Files $Files -Tags $Tags
    if (-not $next) { return @() }
    $nextVersion = Get-P20ReleaseVersion $next
    return @(@(Get-P20PlanTitles -Cards $Cards -Files $Files) | Where-Object { $_.version -gt $nextVersion -and -not (Test-P20PlanPassed -Title ([string]$_.title) -Files $Files -Tags $Tags) } | ForEach-Object { [string]$_.title })
}

function Get-P20ReleaseStates {
    <#
      PURE: the state of each release title in -Titles, by the rule the Releases
      read draws its pages by -- the words are consts.json rituals.releaseStates:
        - shipped: the title's version is a release tag's the clone has (-Tags, the rows
          ConvertFrom-P20TagRefs gives), whichever of v1.8.0 and 1.8.0 each is spelled;
        - inProgress: the title is the next release (Select-P20NextPlan);
        - planned: the title is a later plan (Select-P20LaterPlans).
      A title none of the three knows is left out: it has no state. -Cards are
      @{ release; state } rows, -Files the order files, as the plan reads them.
      -Tags are @{ tag; version } rows in any order: this sorts them newest first
      itself, which the two plan selectors read their first row as.
      Returns a case-sensitive hashtable, title -> state.

      Mirror: release_states in agent/core/parsers.py, which the Backlog's group
      line reads; Tests/fixtures/parsers/release-states.json holds both to one
      table. The agent has no git read of a card's hashes, so it passes no card
      state: a card whose commits already shipped still names its release there.
      The fixture states the one row where that answers differently.
    #>
    param($Titles = @(), $Cards = @(), [hashtable]$Files = @{}, $Tags = @())
    $words = @((Get-P20Consts).rituals.releaseStates)
    $Tags = @(@($Tags) | Where-Object { $_ -and $null -ne $_.version } | Sort-Object -Property @{ Expression = { $_.version }; Descending = $true })
    $out = New-Object System.Collections.Hashtable ([System.StringComparer]::Ordinal)
    $tagged = New-Object System.Collections.Hashtable ([System.StringComparer]::Ordinal)
    # Shipped by VERSION, not by name: a plan spelled v1.8.0 is shipped by a tag spelled 1.8.0, and the reverse.
    foreach ($t in @($Tags)) { if ($t -and $null -ne $t.version) { $tagged[[string]$t.version] = $true } }
    $next = Select-P20NextPlan -Cards $Cards -Files $Files -Tags $Tags
    $later = @(Select-P20LaterPlans -Cards $Cards -Files $Files -Tags $Tags)
    foreach ($title in @($Titles)) {
        $name = [string]$title
        if (-not $name -or $out.ContainsKey($name)) { continue }
        $titleVersion = Get-P20ReleaseVersion $name
        if ($null -ne $titleVersion -and $tagged.ContainsKey([string]$titleVersion)) { $out[$name] = [string]$words[2] }
        elseif ($next -and $null -ne $titleVersion -and $titleVersion -eq (Get-P20ReleaseVersion $next)) { $out[$name] = [string]$words[0] }
        elseif ($null -ne $titleVersion -and @($later | Where-Object { (Get-P20ReleaseVersion $_) -eq $titleVersion }).Count -gt 0) { $out[$name] = [string]$words[1] }
    }
    return $out
}

function Get-P20NextPlanMilestones {
    <#
      PURE: the GitHub milestones the next plan's order file names, in its order
      (Get-P20ReleaseGitHubMilestones); none with no plan or no file. What the
      verb asks the tracker for, before the plan is filled.
    #>
    param($Cards = @(), [hashtable]$Files = @{}, $Tags = @())
    $next = Select-P20NextPlan -Cards $Cards -Files $Files -Tags $Tags
    if (-not $next) { return @() }
    $found = Select-P20ReleaseOrderFile -Files $Files -Title $next
    if (-not $found.Exists) { return @() }
    return @(Get-P20ReleaseGitHubMilestones $found.Text)
}

function Get-P20PlanMilestones {
    <#
      PURE: the GitHub milestones every drawn plan names -- the next release's
      and each later plan's (Select-P20LaterPlans) -- each title once, in plan
      order then file order. What the verb asks the tracker for, once, before the
      plans are filled.
    #>
    param($Cards = @(), [hashtable]$Files = @{}, $Tags = @())
    $out = New-Object System.Collections.Generic.List[string]
    $next = Select-P20NextPlan -Cards $Cards -Files $Files -Tags $Tags
    if (-not $next) { return @() }
    foreach ($title in @(@($next) + @(Select-P20LaterPlans -Cards $Cards -Files $Files -Tags $Tags))) {
        $found = Select-P20ReleaseOrderFile -Files $Files -Title $title
        if (-not $found.Exists) { continue }
        foreach ($m in @(Get-P20ReleaseGitHubMilestones $found.Text)) { if (-not $out.Contains($m)) { [void]$out.Add($m) } }
    }
    return @($out.ToArray())
}

function ConvertTo-P20PlanMilestoneRow {
    # One wrapped milestone as the frame draws it: its progress from its issues
    # read (every issue closed, and at least one, is reached -- the Milestones
    # tab's rule), or the sentence that it is not in the repository.
    param([string]$Title, $Found, [string]$Repo)
    $row = [ordered]@{ title = $Title; found = $false; number = $null; url = ''; done = 0; total = 0; reached = $false; line = '' }
    if ($null -eq $Found) { $row.line = Format-P20ReleasesWord 'milestoneMissing' @{ title = $Title; repo = $Repo }; return $row }
    $issues = @($Found.issues | Where-Object { $null -ne $_ })
    $done = @($issues | Where-Object { ([string]$_.state).ToLowerInvariant() -eq 'closed' }).Count
    $row.found = $true
    if ($null -ne $Found.number) { $row.number = [int]$Found.number }
    $row.url = [string]$Found.url
    $row.done = $done
    $row.total = $issues.Count
    $row.reached = ($issues.Count -gt 0 -and $done -eq $issues.Count)
    if ($issues.Count -eq 0) { $row.line = Format-P20ReleasesWord 'milestoneNoIssues' }
    elseif ($issues.Count -eq 1) { $row.line = Format-P20ReleasesWord 'milestoneProgressOne' @{ done = $done } }
    else { $row.line = Format-P20ReleasesWord 'milestoneProgress' @{ done = $done; total = $issues.Count } }
    return $row
}

function Test-P20ShippedBy {
    # PURE. Whether a release at or below -Through (a release tag's System.Version)
    # holds the card: its shippedIn names a release tag no higher. A card in no
    # release is not. With -ShippedVersions (the versions of the tags cut at or before
    # a release, in time; possibly none) the card is held when its shippedIn reads as
    # one of them, since a patch tagged after a later minor is cut later and is not "by"
    # that minor, and a tag spelled with and without its v is one version.
    param($Row, $Through, $ShippedVersions = $null)
    if ($null -eq $Row) { return $false }
    if ($PSBoundParameters.ContainsKey('ShippedVersions')) {
        $sv = Get-P20ReleaseVersion ([string]$Row.shippedIn)
        return ($null -ne $sv -and (@($ShippedVersions) -contains $sv))
    }
    if ($null -eq $Through) { return $false }
    $v = Get-P20ReleaseVersion ([string]$Row.shippedIn)
    return ($null -ne $v -and $v -le $Through)
}

function Test-P20CardCarried {
    <#
      PURE: THE CARRIED RULE, once. A card is carried past -Through (a release
      tag's System.Version) when its release line names a plan PASSED by the
      tags at or below it (Test-P20PlanPassed: a release tag of its own major at
      or above it, any tag in the next major, or -- for a plan marked
      `**Maintenance:** yes` -- one on its own major.minor line), and it is still
      open -- in current/ or backlog/, whatever git says it shipped in: open work
      never disappears -- or archived with a commit no release at or below
      -Through holds (state unreleased, or shipped in a release above it). An
      archived card that shipped by then, or with no commit here, has nothing left
      to ship. -Row is a plan card row (release, folder, state, shippedIn); -Files
      are the order files and -Tags ConvertFrom-P20TagRefs's rows, which decide
      passed and maintenance. The release in progress asks it through the newest
      tag (Invoke-P20ReleasePlan), where no release is above; a shipped release
      through the tag before it and through its own (Invoke-P20ShippedGroups).
    #>
    param($Row, $Through, [hashtable]$Files = @{}, $Tags = @(), [string]$Archive = 'archive', $ShippedVersions = $null)
    if ($null -eq $Row -or $null -eq $Through) { return $false }
    $v = Get-P20ReleaseVersion ([string]$Row.release)
    if ($null -eq $v) { return $false }
    $upTo = @(@($Tags) | Where-Object { $_ -and $null -ne $_.version -and $_.version -le $Through })
    if (-not (Test-P20PlanPassed -Title ([string]$Row.release) -Files $Files -Tags $upTo)) { return $false }
    if ([string]$Row.folder -ne $Archive) { return $true }
    $state = [string]$Row.state
    if ($state -eq 'unreleased') { return $true }
    $sv = Get-P20ReleaseVersion ([string]$Row.shippedIn)
    if ($PSBoundParameters.ContainsKey('ShippedVersions')) { return ($state -eq 'shipped' -and $null -ne $sv -and -not (Test-P20ShippedBy -Row $Row -ShippedVersions $ShippedVersions)) }
    return ($state -eq 'shipped' -and $null -ne $sv -and $sv -gt $Through)
}

function ConvertTo-P20PlanCardRow {
    # One card as a plan row draws it: its id, file, folder, title and the one state
    # rule's word, "Shipped in <tag>" where it shipped, and "Carried from <tag>" where
    # -From names the plan it was carried from. No issue and no source chip: a
    # wrapped milestone's join adds those (Invoke-P20ReleasePlan).
    param($Card, [string]$From = '')
    $shippedIn = $null
    $shippedLine = ''
    if ([string]$Card.shippedIn) { $shippedIn = [string]$Card.shippedIn; $shippedLine = Format-P20ReleasesWord 'shipped' @{ tag = $shippedIn } }
    $fromTag = $null
    $fromLine = ''
    if ($From) { $fromTag = $From; $fromLine = Format-P20ReleasesWord 'carried' @{ tag = $From } }
    return [ordered]@{
        id          = [string]$Card.id
        file        = [string]$Card.file
        folder      = [string]$Card.folder
        title       = [string]$Card.title
        status      = [string]$Card.status
        shippedIn   = $shippedIn
        shippedLine = $shippedLine
        carriedFrom = $fromTag
        carriedLine = $fromLine
        kind        = 'card'
        issue       = $null
        state       = $null
        url         = ''
        sources     = [object[]]@()
    }
}

function Sort-P20TagsByTime {
    <#
      PURE. The release tags (ConvertFrom-P20TagRefs's rows), oldest first IN TIME: each
      tag's moment is its `at` (an annotated tag's own time, a lightweight tag's commit),
      else its `date` read as that day's first moment -- the same reading
      Set-P20TagWindowEnds makes -- and tags cut at one moment keep version order.
      FALLBACK: when any tag has no readable moment the whole set is in version order,
      since a mixed order would be a guess. Used where "the release before" a shipped
      release and "the tags up to it" must be the ones cut before it, which a patch
      tagged after a later minor is not by version.
    #>
    param($Tags = @())
    $rows = @(@($Tags) | Where-Object { $null -ne $_ })
    $timed = @()
    $allRead = $true
    foreach ($t in $rows) {
        $m = ConvertTo-P20Moment $t.at
        if ($null -eq $m) { $m = ConvertTo-P20Moment $t.date }
        if ($null -eq $m) { $allRead = $false; break }
        $timed += , @{ row = $t; m = $m }
    }
    if (-not $allRead) { return @($rows | Sort-Object -Property @{ Expression = { $_.version } }) }
    return @($timed | Sort-Object -Property @{ Expression = { $_.m } }, @{ Expression = { $_.row.version } } | ForEach-Object { $_.row })
}

function Invoke-P20ShippedGroups {
    <#
      PURE: each shipped release's cards, by what was planned for it. Nothing is
      stored: the release lines are the hub's as they stand (no verb moves one when
      a tag is cut), and the rest is the shipped rule's and the carried rule's.

      For a release T, with P the highest-versioned release tag below T's among those cut before it IN TIME
      (so v1.8.0, not v1.7.1, for a v1.8.1 cut after both; Sort-P20TagsByTime: tags at one moment, or with no readable date, fall back
      to version order; none for the first), and "the tags up to T" the ones cut at or before it:
        - PLANNED FOR T: a card whose release line names a version above P and at
          or below T -- T itself, or a plan passed over between them, one the tags
          up to T pass (Test-P20PlanPassed, so a plan marked `**Maintenance:** yes`
          is not planned for a release above its own line) -- and a card
          CARRIED INTO T: its line at or below P, carried past P by the one rule
          (Test-P20CardCarried) and in no release by P (a release cut at or before P in time, not merely a lower version). These are the cards the
          release in progress listed while T was being built, with one difference,
          on purpose: the release in progress still lists an OPEN card that already
          shipped (open work never disappears from it), and a shipped release does
          not -- a card that shipped by P is never planned for T, whatever its file.
        - PLANNED AND SHIPPED: planned for T, and shipped in T. A card carried
          into T keeps its "Carried from <tag>" mark.
        - PLANNED AND CARRIED FORWARD: planned for T, not shipped in T, carried
          past T by the one rule and in no release by T -- once per id
          (Select-P20ReleaseCardOfId), and not where a file of its id shipped in T;
          ordered as the release in progress orders the carried, by the plan they
          came from, then by file name. Each keeps its state and, where it shipped
          later, its "Shipped in <tag>".
        - SHIPPED WITHOUT BEING PLANNED: shipped in T, and not planned for it.
      The first and the last partition T's cards (Invoke-P20ReleasesFill's). A card
      planned for T that shipped in an earlier release, or archived with nothing to
      ship, is in none of the three; where that leaves T's planned cards in no group
      at all, plannedLine says which it was, so the page does not read as unplanned.

      -Cards are the plan's rows (id, file, folder, title, release, status, state,
      shippedIn -- state and shippedIn the git read's) from current/, backlog/ and
      archive/; -Files are the order files (Read-P20ReleaseOrderFiles's); -Tags ConvertFrom-P20TagRefs's. Returns a map of each tag to the
      ordered @{ plannedShipped; carried; unplanned; plannedLine }: each group
      ConvertTo-P20PlanCardRow's rows, the shipped two in file order (ordinal, then
      folder) and with no "Shipped in" line, the page being that release's;
      a release NO card was planned for has no planned groups -- plannedShipped and
      carried are $null, there being no plan to compare against -- and unplanned is
      every card it shipped, drawn as the one flat list with no heading; and
      plannedLine, where cards were planned and none is in either planned group, "Every card planned
      for <tag> shipped in an earlier release." (or "... was archived with nothing to
      ship.", or both); else ''.
    #>
    param($Cards = @(), $Tags = @(), [hashtable]$Files = @{}, [string]$Archive = 'archive')
    $out = @{}
    # Oldest first IN TIME (Sort-P20TagsByTime), so the release before T and the tags up to T
    # are the ones cut before it, whatever their versions say.
    $up = @(Sort-P20TagsByTime -Tags $Tags)
    $byFile = @{}
    $names = New-Object 'System.Collections.Generic.List[string]'
    foreach ($c in @($Cards)) {
        if ($null -eq $c) { continue }
        $key = [string]$c.file + [char]0 + [string]$c.folder
        if ($byFile.ContainsKey($key)) { continue }
        $byFile[$key] = $c
        $names.Add($key)
    }
    $names.Sort([System.StringComparer]::Ordinal)
    for ($ti = 0; $ti -lt $up.Count; $ti++) {
        $t = $up[$ti]
        $tag = [string]$t.tag
        $through = $t.version
        # The tags cut at or before T, in time: the only ones T's plan was judged against.
        $upTo = @($up[0..$ti])
        $shippedBy = @($upTo | ForEach-Object { $_.version })
        # P: the highest version below T among the tags cut before it -- the release T builds on.
        $prev = $null
        $prevShippedBy = @()
        $best = -1
        for ($pi = $ti - 1; $pi -ge 0; $pi--) {
            if ($up[$pi].version -lt $through -and ($best -lt 0 -or $up[$pi].version -gt $up[$best].version)) { $best = $pi }
        }
        if ($best -ge 0) { $prev = $up[$best].version; $prevShippedBy = @($up[0..$best] | ForEach-Object { $_.version }) }
        $plannedShipped = @()
        $unplanned = @()
        $shippedIds = @{}
        $carriedById = @{}
        $anyPlanned = $false
        $hiddenEarlier = $false
        $hiddenClosed = $false
        foreach ($key in $names) {
            $c = $byFile[$key]
            $line = Get-P20ReleaseVersion ([string]$c.release)
            $from = ''
            $planned = $false
            if ($null -ne $line -and $line -le $through) {
                if (($null -eq $prev -or $line -gt $prev) -and (Test-P20PlanPassed -Title ([string]$c.release) -Files $Files -Tags @($upTo | Where-Object { $_.version -le $through }))) { $planned = $true }
                elseif ($null -ne $prev -and $line -le $prev -and -not (Test-P20PlanMaintenance -Title $tag -Files $Files) -and (Test-P20CardCarried -Row $c -Through $prev -Files $Files -Tags $upTo -Archive $Archive -ShippedVersions $prevShippedBy) -and -not (Test-P20ShippedBy -Row $c -Through $prev -ShippedVersions $prevShippedBy)) {
                    $planned = $true
                    $from = [string]$c.release
                }
            }
            if ($planned) { $anyPlanned = $true }
            if ([string]$c.state -eq 'shipped' -and [string]$c.shippedIn -ceq $tag) {
                $row = ConvertTo-P20PlanCardRow -Card $c -From $from
                $row.shippedLine = ''
                $shippedIds[[string]$c.id] = $true
                if ($planned) { $plannedShipped += , $row } else { $unplanned += , $row }
                continue
            }
            if (-not $planned) { continue }
            if (-not (Test-P20CardCarried -Row $c -Through $through -Files $Files -Tags $upTo -Archive $Archive -ShippedVersions $shippedBy) -or (Test-P20ShippedBy -Row $c -Through $through -ShippedVersions $shippedBy)) {
                # Planned, and in neither planned group: it shipped before T, or it was
                # archived with nothing to ship.
                if (Test-P20ShippedBy -Row $c -Through $through -ShippedVersions $shippedBy) { $hiddenEarlier = $true } else { $hiddenClosed = $true }
                continue
            }
            $id = [string]$c.id
            if (-not $carriedById.ContainsKey($id)) { $carriedById[$id] = @() }
            $carriedById[$id] += , @{ card = $c; from = $from }
        }
        $carried = New-Object System.Collections.Generic.List[object]
        foreach ($id in @($carriedById.Keys)) {
            if ($shippedIds.ContainsKey($id)) { continue }
            $one = Select-P20ReleaseCardOfId -Rows @($carriedById[$id] | ForEach-Object { $_.card }) -Archive $Archive
            $from = ''
            foreach ($pair in @($carriedById[$id])) { if ([object]::ReferenceEquals($pair.card, $one)) { $from = [string]$pair.from } }
            [void]$carried.Add(@{ card = $one; from = $from })
        }
        $carried.Sort([System.Comparison[object]] {
                param($a, $b)
                $va = Get-P20ReleaseVersion ([string]$a.card.release); $vb = Get-P20ReleaseVersion ([string]$b.card.release)
                $byVersion = $va.CompareTo($vb)
                if ($byVersion -ne 0) { return $byVersion }
                return [string]::CompareOrdinal([string]$a.card.file, [string]$b.card.file)
            })
        $carriedRows = @()
        foreach ($pair in $carried.ToArray()) { $carriedRows += , (ConvertTo-P20PlanCardRow -Card $pair.card -From $pair.from) }
        $plannedLine = ''
        # Said where cards were planned and neither planned group holds one: why not.
        if ($anyPlanned -and $plannedShipped.Count -eq 0 -and $carriedRows.Count -eq 0 -and ($hiddenEarlier -or $hiddenClosed)) {
            $word = 'plannedEarlierOrClosed'
            if ($hiddenEarlier -and -not $hiddenClosed) { $word = 'plannedEarlier' }
            elseif ($hiddenClosed -and -not $hiddenEarlier) { $word = 'plannedClosed' }
            $plannedLine = Format-P20ReleasesWord $word @{ tag = $tag }
        }
        if (-not $anyPlanned) {
            # No plan to compare against: no planned groups ($null), and unplanned is its
            # cards, the one flat list -- the same rows the groups draw, with no heading.
            $out[$tag] = [ordered]@{ plannedShipped = $null; carried = $null; unplanned = [object[]]$unplanned; plannedLine = '' }
        }
        else {
            $out[$tag] = [ordered]@{
                plannedShipped = [object[]]$plannedShipped
                carried        = [object[]]$carriedRows
                unplanned      = [object[]]$unplanned
                plannedLine    = $plannedLine
            }
        }
    }
    return $out
}

function ConvertTo-P20Moment {
    # A moment as a UTC DateTime: an ISO 8601 text with its offset (one with none,
    # or a bare day, read as UTC), or a DateTime ConvertFrom-Json made of one; $null
    # for anything that does not read.
    param($Value)
    if ($null -eq $Value) { return $null }
    if ($Value -is [DateTimeOffset]) { return $Value.UtcDateTime }
    if ($Value -is [DateTime]) {
        if ($Value.Kind -eq [DateTimeKind]::Unspecified) { return [DateTime]::SpecifyKind($Value, [DateTimeKind]::Utc) }
        return $Value.ToUniversalTime()
    }
    $text = ([string]$Value).Trim()
    if (-not $text) { return $null }
    $dto = [DateTimeOffset]::MinValue
    $styles = [System.Globalization.DateTimeStyles]::AssumeUniversal
    if ([DateTimeOffset]::TryParse($text, [System.Globalization.CultureInfo]::InvariantCulture, $styles, [ref]$dto)) { return $dto.UtcDateTime }
    return $null
}

function Select-P20ReachedMilestones {
    <#
      PURE: the GitHub milestones each shipped release REACHED. -Tracker is
      Read-P20RepoMilestones's @{ ok; why; milestones } -- every milestone of the
      repository with its issues, each issue's closedAt -- or $null where nothing
      was asked; -Tags ConvertFrom-P20TagRefs's, each with its moment (at).

        - REACHED is the Milestones panel's rule, as ConvertTo-P20PlanMilestoneRow
          applies it: every issue closed, and at least one. So a milestone with no
          issues is never reached, and never listed.
        - It was reached WHEN its last issue closed: the latest closedAt of its
          issues. One whose closes do not all read is not placed.
        - A release's WINDOW runs from the moment the release tag before it IN TIME
          was cut, not included, to its own moment, included; the first in time has
          no start. Windows go by time, not version, so a patch tagged on an older
          line after a newer release does not overlap it: every moment is in one
          window at most, and a milestone is listed under that release and no other,
          whatever its title says or a plan wrapped -- one reached earlier than
          planned is listed where it was reached. One reached after the newest tag
          is in no shipped release's window. A tag's moment is its windowEnd where
          Set-P20TagWindowEnds gave one (a lightweight tag's dated changelog
          heading), else its at, else its day (read as its first moment, UTC); a tag
          with none is no window.

      Returns a map of each tag to the ordered @{ milestones; line }: milestones
      ConvertTo-P20PlanMilestoneRow's rows with reachedAt (the moment, ISO 8601 UTC)
      and reachedLine ("reached <yyyy-MM-dd>"), in the order they were reached then
      by title; line the sentence where the tracker was not read and why its reason --
      gh's own words, said on a line of their own -- ('' otherwise).
    #>
    param($Tracker = $null, $Tags = @(), [string]$Repo = '')
    $out = @{}
    $timed = @()
    foreach ($t in @($Tags)) {
        if ($null -eq $t) { continue }
        $out[[string]$t.tag] = [ordered]@{ milestones = [object[]]@(); line = ''; why = '' }
        $at = ConvertTo-P20Moment $t.windowEnd
        if ($null -eq $at) { $at = ConvertTo-P20Moment $t.at }
        if ($null -eq $at) { $at = ConvertTo-P20Moment $t.date }
        if ($null -ne $at) { $timed += , @{ tag = [string]$t.tag; at = $at; version = $t.version; order = $t.order } }
    }
    if ($null -eq $Tracker) { return $out }
    if (-not $Tracker.ok) {
        foreach ($key in @($out.Keys)) { $out[$key].line = Format-P20ReleasesWord 'reachedUnread'; $out[$key].why = [string]$Tracker.why }
        return $out
    }
    # Ties on the end keep the tags' own time order (Set-P20TagWindowEnds's), else version.
    $timed = @($timed | Sort-Object -Property @{ Expression = { $_.at } }, @{ Expression = { $_.order } }, @{ Expression = { $_.version } })
    $found = @()
    foreach ($m in @($Tracker.milestones)) {
        if ($null -eq $m) { continue }
        $row = ConvertTo-P20PlanMilestoneRow -Title ([string]$m.title) -Found $m -Repo $Repo
        if (-not $row.reached) { continue }
        $last = $null
        $unread = $false
        foreach ($i in @($m.issues | Where-Object { $null -ne $_ })) {
            $when = ConvertTo-P20Moment $i.closedAt
            if ($null -eq $when) { $unread = $true; break }
            if ($null -eq $last -or $when -gt $last) { $last = $when }
        }
        if ($unread -or $null -eq $last) { continue }
        $start = $null
        foreach ($t in $timed) {
            if ($last -le $t.at -and ($null -eq $start -or $last -gt $start)) {
                $row['reachedAt'] = $last.ToString('yyyy-MM-ddTHH:mm:ssZ', [System.Globalization.CultureInfo]::InvariantCulture)
                $row['reachedLine'] = Format-P20ReleasesWord 'reachedOn' @{ day = $last.ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture) }
                $found += , @{ tag = $t.tag; at = $last; row = $row }
                break
            }
            $start = $t.at
        }
    }
    foreach ($f in @($found | Sort-Object -Property @{ Expression = { $_.at } }, @{ Expression = { [string]$_.row.title } })) {
        $out[$f.tag].milestones = [object[]](@($out[$f.tag].milestones) + , $f.row)
    }
    return $out
}

function Invoke-P20ReleasePlan {
    <#
      PURE: the release in progress's plan. A PLAN is a release whose title is a
      release tag, [v]<major>.<minor>.<patch> (Test-P20ReleaseTag): its cards are the
      cards whose release line names that title, and its order the order file the
      one rule finds for it (Select-P20ReleaseOrderFile, Get-P20MilestoneOrder). Any
      other release reads as it always has, and is no plan.

        - THE NEXT RELEASE is Select-P20NextPlan's. A card that shipped in an
          earlier tag does not, alone, make its plan.
        - CARRIED is derived, never written (Test-P20CardCarried through the
          newest tag): a card whose line names a PASSED plan -- a release tag of
          its own major at or above it, or on its own major.minor line for a plan
          marked `**Maintenance:** yes` (Test-P20PlanPassed) -- and which is still
          open in current/ or backlog/ (whatever git says it shipped in), or
          archived with a commit no release holds yet. It shows first in the
          release in progress, marked with the plan it came from; its own line is
          not touched. An archived card that shipped, or with no commit here, has
          nothing left to ship.
        - Each card's STATUS is the one state rule's word (Get-PromptFileStatus),
          the progress the Done ones of the cards, and a card that shipped
          carries its "Shipped in <tag>" line beside its status.
        - THE GITHUB MILESTONES the plan wraps -- its order file's
          `**GitHub milestone:**` lines -- add their issues, open and closed, to
          the one list, each with its milestone's title as its chip. -Tracker is
          the read (Read-P20PlanMilestones): $null when the plan names none, else
          @{ ok; why; milestones } -- each found milestone @{ title; number; url;
          issues } and its issues @{ number; title; state; url }. Each row's
          SOURCES are its chips, @{ kind; text; name }: none on a card held by its
          release line alone, the milestone's title on a milestone's row.
          JOINED ON ID: an issue whose number is a card's id is that card's row
          (its state, its title), once, with the milestone's chip and a release
          line chip where the card has a line -- its tag said where it names
          another release, so a disagreement shows and nothing is rewritten. THE ORDER: the order file's
          own for every entry it lists, card or issue; then the cards it does not
          list, by Created; then the issues it does not list, by milestone in the
          plan's order, then by number. A tracker that was not read leaves the
          cards as they are and says why, once (milestonesLine).

      -Cards are rows of @{ id; file; folder; title; release; created; status;
      state; shippedIn } -- state and shippedIn the git read's -- from current/,
      backlog/ and archive/; an id several files share is one card
      (Select-P20ReleaseCardOfId). -Files is Read-P20ReleaseOrderFiles's; -Tags
      ConvertFrom-P20TagRefs's, newest first; -Repo the repository a missing
      milestone is said of. -Title names the plan to fill instead of the next one,
      and only the lowest ordinary plan in progress (Select-P20CarryPlan) takes the carried in.
      Returns the ordered fields the JSON's `next` carries: tag, theme, planFile,
      planLine, cards (id, file, folder, title, status, shippedIn, shippedLine,
      carriedFrom, carriedLine, kind, issue, url, sources), done, total,
      progressLine, milestones (title, found, number, url, done, total, reached,
      line) and milestonesLine.
    #>
    param($Cards = @(), [hashtable]$Files = @{}, $Tags = @(), [string]$Prefix = '', $Tracker = $null, [string]$Repo = '',
        [string]$Title = '')
    $c = Get-P20Consts
    $archive = [string]$c.folders.archive
    $doneWord = [string]$c.status.done
    # -Title fills a later plan (Invoke-P20LaterPlans) by the same rule.
    $next = $Title
    if (-not $next) { $next = Select-P20NextPlan -Cards $Cards -Files $Files -Tags $Tags }
    $found = $null
    if ($next) { $found = Select-P20PlanOrderFile -Files $Files -Title $next }

    # -- The milestones the plan wraps, and their issues -----------------------------
    $wrapped = @()
    if ($found -and $found.Exists) { $wrapped = @(Get-P20ReleaseGitHubMilestones $found.Text) }
    $milestones = @()
    $milestonesLine = ''
    $milestonesWhy = ''
    $issueOf = @{}          # issue number (string) -> @{ issue; title; rank }
    $issueOrder = New-Object System.Collections.Generic.List[string]
    if ($wrapped.Count -gt 0 -and $null -ne $Tracker) {
        if (-not $Tracker.ok) {
            $milestonesLine = Format-P20ReleasesWord 'milestonesUnread'
            $milestonesWhy = [string]$Tracker.why
        }
        else {
            $rank = 0
            foreach ($title in $wrapped) {
                $hit = $null
                foreach ($m in @($Tracker.milestones)) { if ($m -and [string]$m.title -ceq $title) { $hit = $m; break } }
                $milestones += , (ConvertTo-P20PlanMilestoneRow -Title $title -Found $hit -Repo $Repo)
                if ($null -eq $hit) { continue }
                $sorted = @(@($hit.issues | Where-Object { $null -ne $_ }) | Sort-Object -Property @{ Expression = { [int]$_.number } })
                foreach ($i in $sorted) {
                    $key = [string][int]$i.number
                    if ($issueOf.ContainsKey($key)) { continue }
                    $issueOf[$key] = @{ issue = $i; title = $title; rank = $rank }
                    [void]$issueOrder.Add($key)
                }
                $rank++
            }
        }
    }

    # The key an id has in $issueOf, or $null: the one id rule (Get-P20CardIssueNumber),
    # and no billing filter -- this reads what shipped, not what is billable.
    $issueKeyOf = {
        param($Id)
        $n = Get-P20CardIssueNumber ([string]$Id)
        if ($null -ne $n -and $issueOf.ContainsKey([string]$n)) { return [string]$n }
        return $null
    }

    # -- Every card of the Space by id, for the join -----------------------------------
    $allById = @{}
    foreach ($row in @($Cards)) {
        if (-not $row) { continue }
        $id = [string]$row.id
        if (-not $allById.ContainsKey($id)) { $allById[$id] = @() }
        $allById[$id] += , $row
    }

    # -- The plan's cards, in its order ----------------------------------------------
    $byId = @{}
    $entries = @()   # @{ card; issueKey } in the plan's order
    if ($next) {
        $named = @{}
        $nextVersion = Get-P20ReleaseVersion $next
        foreach ($row in @($Cards)) {
            if (-not $row) { continue }
            # A plan is its version: a card naming 1.9.0 is in the plan v1.9.0 is.
            $rv = Get-P20ReleaseVersion ([string]$row.release)
            if ($null -ne $nextVersion) { if ($null -eq $rv -or $rv -ne $nextVersion) { continue } }
            elseif ([string]$row.release -cne $next) { continue }
            $id = [string]$row.id
            if (-not $named.ContainsKey($id)) { $named[$id] = @() }
            $named[$id] += , $row
        }
        $orderCards = @()
        foreach ($id in @($named.Keys)) {
            $one = Select-P20ReleaseCardOfId -Rows $named[$id] -Archive $archive
            $byId[$id] = $one
            $orderCards += , @{ Id = $id; Milestone = $next; Created = [string]$one.created }
        }
        $order = Get-P20MilestoneOrder -Text $found.Text -Title $next -Cards $orderCards
        $placed = @{}
        $ranked = @{}
        foreach ($id in @($order.Ranked)) { if ($id) { $ranked[[string]$id] = $true } }
        # The order file's own order, for a card it ranks and for an issue it lists.
        foreach ($id in (Get-P20MilestoneOrderIds $found.Text)) {
            $id = [string]$id
            if ($placed.ContainsKey($id)) { continue }
            if ($ranked.ContainsKey($id)) { $entries += , @{ card = $byId[$id]; issueKey = $id }; $placed[$id] = $true }
            elseif ($null -ne (& $issueKeyOf $id)) { $entries += , @{ card = $null; issueKey = $id }; $placed[$id] = $true }
        }
        # The cards it does not list, by Created.
        foreach ($id in @($order.Unranked)) {
            if ($id -and -not $placed.ContainsKey([string]$id)) { $entries += , @{ card = $byId[[string]$id]; issueKey = [string]$id }; $placed[[string]$id] = $true }
        }
        # The issues it does not list, by milestone in the plan's order, then number.
        $rest = New-Object System.Collections.Generic.List[string]
        foreach ($key in $issueOrder) { if (-not $placed.ContainsKey($key)) { [void]$rest.Add($key) } }
        $restSorted = @($rest.ToArray() | Sort-Object -Property @{ Expression = { $issueOf[$_].rank } }, @{ Expression = { [int]$_ } })
        foreach ($key in $restSorted) { $entries += , @{ card = $null; issueKey = $key }; $placed[$key] = $true }
    }

    # -- The cards carried from a plan whose tag was cut ------------------------------
    $carriedById = @{}
    # Only the lowest ORDINARY plan in progress takes the carried in (Select-P20CarryPlan);
    # with no plan at all they show under the sentence that says so.
    $newest = $null
    foreach ($t in @($Tags)) { if ($t -and $null -ne $t.version -and ($null -eq $newest -or $t.version -gt $newest)) { $newest = $t.version } }
    $takesCarried = $true
    if ($next) {
        $carryTo = Select-P20CarryPlan -Cards $Cards -Files $Files -Tags $Tags
        $takesCarried = [bool]$carryTo -and ((Get-P20ReleaseVersion $carryTo) -eq (Get-P20ReleaseVersion $next))
    }
    if (@($Tags).Count -gt 0 -and $takesCarried) {
        foreach ($row in @($Cards)) {
            if (-not $row) { continue }
            if (-not (Test-P20CardCarried -Row $row -Through $newest -Files $Files -Tags $Tags -Archive $archive)) { continue }
            $id = [string]$row.id
            # A card the plan holds is there once, as the plan's.
            if ($byId.ContainsKey($id)) { continue }
            if (-not $carriedById.ContainsKey($id)) { $carriedById[$id] = @() }
            $carriedById[$id] += , $row
        }
    }
    $carried = New-Object System.Collections.Generic.List[object]
    foreach ($id in @($carriedById.Keys)) { [void]$carried.Add((Select-P20ReleaseCardOfId -Rows $carriedById[$id] -Archive $archive)) }
    # A carried card whose issue a wrapped milestone holds keeps its mark and its
    # place first: its issue is not listed again among the milestone's.
    $entries = @($entries | Where-Object { $null -ne $_.card -or -not $carriedById.ContainsKey([string]$_.issueKey) })
    # By the plan they came from, oldest first, then by file name.
    $carried.Sort([System.Comparison[object]] {
            param($a, $b)
            $va = Get-P20ReleaseVersion ([string]$a.release); $vb = Get-P20ReleaseVersion ([string]$b.release)
            $byVersion = $va.CompareTo($vb)
            if ($byVersion -ne 0) { return $byVersion }
            return [string]::CompareOrdinal([string]$a.file, [string]$b.file)
        })

    # -- The rows, the progress and the sentences ------------------------------------
    $rows = @()
    $milestoneSource = {
        param([string]$Title)
        return [ordered]@{ kind = 'milestone'; text = (Format-P20ReleasesWord 'sourceMilestone' @{ title = $Title }); name = (Format-P20ReleasesWord 'sourceMilestoneName' @{ title = $Title }) }
    }
    $newRow = { param($Card, [string]$From) return (ConvertTo-P20PlanCardRow -Card $Card -From $From) }
    # The progress counts the cards this plan holds: its own by their release line,
    # and the carried. A card shown only because its issue is in a wrapped milestone,
    # its line naming another release (or none), is not this plan's to count.
    $counted = New-Object System.Collections.Generic.List[object]
    foreach ($row in @($carried.ToArray())) {
        if (-not $row) { continue }
        $out = & $newRow $row ([string]$row.release)
        $cid = [string]$row.id
        # Carried, and its issue in a wrapped milestone: its mark and its place stay,
        # and the milestone's chip says where else it is. Its line is the mark's tag.
        $cidKey = & $issueKeyOf $cid
        if ($null -ne $cidKey) {
            $out.issue = [int]$issueOf[$cidKey].issue.number
            $out.url = [string]$issueOf[$cidKey].issue.url
            $out.sources = [object[]]@(, (& $milestoneSource $issueOf[$cidKey].title))
        }
        $rows += , $out
        [void]$counted.Add($out)
    }
    foreach ($e in $entries) {
        $key = [string]$e.issueKey
        $hit = $null
        $hitKey = & $issueKeyOf $key
        if ($null -ne $hitKey) { $hit = $issueOf[$hitKey] }
        $card = $e.card
        # An issue a card is joined to: the card's row, whoever's line names what.
        if ($null -eq $card -and $null -ne $hit -and $allById.ContainsKey($key)) { $card = Select-P20ReleaseCardOfId -Rows $allById[$key] -Archive $archive }
        if ($null -ne $card) {
            $out = & $newRow $card ''
            $sources = @()
            # A card the plan holds by its release line alone has no chip: that is the default.
            if ($null -ne $hit) {
                $out.issue = [int]$hit.issue.number
                $out.url = [string]$hit.issue.url
                $sources += , (& $milestoneSource $hit.title)
                $line = [string]$card.release
                if ($line) {
                    $said = Format-P20ReleasesWord 'sourceRelease'
                    if (-not (Test-P20OrderMember -Line $line -Title $next)) { $said = Format-P20ReleasesWord 'sourceReleaseOther' @{ tag = $line } }
                    $sources += , ([ordered]@{ kind = 'release'; text = $said; name = (Format-P20ReleasesWord 'sourceReleaseName' @{ tag = $line }) })
                }
            }
            $out.sources = [object[]]$sources
            $rows += , $out
            if (Test-P20OrderMember -Line ([string]$card.release) -Title $next) { [void]$counted.Add($out) }
            continue
        }
        $i = $hit.issue
        $word = 'issueOpen'
        if (([string]$i.state).ToLowerInvariant() -eq 'closed') { $word = 'issueClosed' }
        $rows += , ([ordered]@{
                id          = $key
                file        = ''
                folder      = ''
                title       = [string]$i.title
                status      = (Format-P20ReleasesWord $word)
                shippedIn   = $null
                shippedLine = ''
                carriedFrom = $null
                carriedLine = ''
                kind        = 'issue'
                issue       = [int]$i.number
                state       = ([string]$i.state).ToLowerInvariant()
                url         = [string]$i.url
                sources     = [object[]]@(, (& $milestoneSource $hit.title))
            })
    }
    $done = @($counted.ToArray() | Where-Object { $_.status -ceq $doneWord }).Count
    $total = $counted.Count
    $theme = ''
    $planFile = ''
    $planLine = ''
    $anyCarried = ($carried.Count -gt 0)
    if ($next) {
        if ($found.Exists) {
            $planFile = [string]$found.Key
            $theme = [string](Get-P20CardLineValue -Content $found.Text -Stamp (Get-P20ReleaseThemeStamp)).Value
        }
        if (@($entries).Count -eq 0) {
            if ($anyCarried) { $planLine = Format-P20ReleasesWord 'emptyPlanCarried' @{ tag = $next } }
            else { $planLine = Format-P20ReleasesWord 'emptyPlan' @{ tag = $next } }
        }
    }
    elseif ($anyCarried) { $planLine = Format-P20ReleasesWord 'noPlanCarried' @{ prefix = $Prefix } }
    else { $planLine = Format-P20ReleasesWord 'noPlan' @{ prefix = $Prefix } }
    $progressLine = ''
    if ($total -gt 0) { $progressLine = Format-P20ReleasesWord 'progress' @{ done = $done; total = $total } }
    $tag = $null
    if ($next) { $tag = $next }
    return [ordered]@{
        tag            = $tag
        theme          = $theme
        planFile       = $planFile
        planLine       = $planLine
        cards          = [object[]]$rows
        done           = $done
        total          = $total
        progressLine   = $progressLine
        milestones     = [object[]]$milestones
        milestonesLine = $milestonesLine
        milestonesWhy  = $milestonesWhy
    }
}

function Invoke-P20LaterPlans {
    <#
      PURE: every plan after the next release (Select-P20LaterPlans), lowest
      version first, each filled by Invoke-P20ReleasePlan's own rule with -Title: its cards whose release line names it, in its order file's
      order, each with its state; the GitHub milestones it wraps, read the way the
      next release's are (-Tracker is the one read for every drawn plan,
      Get-P20PlanMilestones); its progress. Only the lowest ordinary plan
      in progress takes the carried in (Select-P20CarryPlan), and a later plan has no notes, no suggested
      version and no dates: nothing about it is tagged yet. Returns the rows the
      JSON's `later` carries, each the fields `next` carries for its plan (tag,
      theme, planFile, planLine, cards, done, total, progressLine, milestones,
      milestonesLine).
    #>
    param($Cards = @(), [hashtable]$Files = @{}, $Tags = @(), [string]$Prefix = '', $Tracker = $null, [string]$Repo = '')
    $out = @()
    foreach ($title in @(Select-P20LaterPlans -Cards $Cards -Files $Files -Tags $Tags)) {
        $out += , (Invoke-P20ReleasePlan -Cards $Cards -Files $Files -Tags $Tags -Prefix $Prefix -Tracker $Tracker -Repo $Repo -Title $title)
    }
    return [object[]]$out
}

function Read-P20PlanMilestones {
    <#
      The tracker read behind a plan's GitHub milestones: what Invoke-P20ReleasePlan
      takes as -Tracker. Read-only, through Invoke-P20TrackerRead, a query as gh api
      -f/-F fields and never in the path: ONE read of the repository's milestones,
      every state and every page (`gh api --method GET --paginate
      repos/<repo>/milestones -f state=all -F per_page=100`), then ONE read per wrapped milestone that is there, of its
      issues, open and closed (`gh api --method GET --paginate repos/<repo>/issues
      -f milestone=<number> -f state=all -F per_page=100`, a pull request left
      out). A title the repository has no milestone for is simply not found.
      Returns @{ ok; why; milestones }: ok false with why -- the sentence's
      reason -- when gh is not here or does not answer; nothing throws.
    #>
    param([string]$Repo, [string[]]$Titles = @())
    $list = Read-P20GhObjects -Repo $Repo -Path 'milestones'
    if (-not $list.ok) { return @{ ok = $false; why = $list.why; milestones = @() } }
    $out = @()
    foreach ($title in @($Titles)) {
        $hit = $null
        foreach ($m in @($list.items)) { if ([string]$m.title -ceq $title) { $hit = $m; break } }
        if ($null -eq $hit) { continue }
        $read = Read-P20GhObjects -Repo $Repo -Path 'issues' -Fields @(('milestone=' + [string]$hit.number))
        if (-not $read.ok) { return @{ ok = $false; why = $read.why; milestones = @() } }
        $issues = @()
        foreach ($i in @($read.items)) {
            # The issues endpoint lists pull requests too; a milestone's issues are issues.
            if ($i.PSObject.Properties.Name -contains 'pull_request') { continue }
            $issues += , (ConvertTo-P20GhIssue $i)
        }
        $out += , @{ title = [string]$hit.title; number = [int]$hit.number; url = [string]$hit.html_url; issues = $issues }
    }
    return @{ ok = $true; why = ''; milestones = $out }
}

function Select-P20PlanMilestones {
    <#
      PURE: Read-P20PlanMilestones's answer, taken from Read-P20RepoMilestones's
      instead of a read of its own -- so a Releases read that wants both the plan's
      wrapped milestones and the milestones the shipped releases reached lists the
      repository's milestones ONCE. -Read is @{ ok; why; milestones } (every
      milestone with its issues); -Titles the wrapped titles. Returns the same
      @{ ok; why; milestones }: a read that failed as it failed, else each title the
      repository has a milestone for, in -Titles' order, with its issues. A title
      it has none for is simply not found.
    #>
    param($Read, [string[]]$Titles = @())
    if ($null -eq $Read) { return $null }
    if (-not $Read.ok) { return @{ ok = $false; why = [string]$Read.why; milestones = @() } }
    $out = @()
    foreach ($title in @($Titles)) {
        foreach ($m in @($Read.milestones)) {
            if ($m -and [string]$m.title -ceq $title) { $out += , $m; break }
        }
    }
    return @{ ok = $true; why = ''; milestones = $out }
}

function Read-P20GhObjects {
    <#
      One read-only gh api list, every page: `gh api --method GET --paginate
      repos/<repo>/<path> [-f <field>]... -f state=all -F per_page=100 --jq
      map(tojson)[]`, one JSON object a line, through Invoke-P20TrackerRead.
      Returns @{ ok; why; items }: ok false with why -- the sentence's reason --
      when gh is not here, does not answer, or answers with something that is not
      JSON; nothing throws.
    #>
    param([string]$Repo, [string]$Path, [string[]]$Fields = @())
    $ghArgs = @('api', '--method', 'GET', '--paginate', ('repos/' + $Repo + '/' + $Path))
    foreach ($f in @($Fields)) { $ghArgs += @('-f', $f) }
    $ghArgs += @('-f', 'state=all', '-F', 'per_page=100', '--jq', 'map(tojson)[]')
    $read = Invoke-P20TrackerRead 'gh' $ghArgs
    if ($read.Code -ne 0) {
        if ($read.Code -eq 127) { return @{ ok = $false; why = (Format-P20ReleasesWord 'whyGhMissing'); items = @() } }
        $first = @(@($read.Err) + @($read.Out) | ForEach-Object { ([string]$_).Trim() } | Where-Object { $_ }) | Select-Object -First 1
        if ($first) { return @{ ok = $false; why = (Format-P20ReleasesWord 'whyGhNoAnswer' @{ error = ([string]$first).TrimEnd('.') }); items = @() } }
        return @{ ok = $false; why = (Format-P20ReleasesWord 'whyGhSilent'); items = @() }
    }
    $items = @()
    foreach ($line in @($read.Out)) {
        $text = ([string]$line).Trim()
        if (-not $text) { continue }
        try { $o = ConvertFrom-Json -InputObject $text }
        catch { return @{ ok = $false; why = (Format-P20ReleasesWord 'whyNotJson'); items = @() } }
        if ($null -ne $o) { $items += , $o }
    }
    return @{ ok = $true; why = ''; items = $items }
}

function ConvertTo-P20GhIssue {
    # One issue gh answered, as the milestone reads keep it: its number, title,
    # state (lower case), page, and closedAt -- the moment it closed, ISO 8601 UTC,
    # '' while it is open.
    param($Issue)
    $closedAt = ''
    $when = ConvertTo-P20Moment $Issue.closed_at
    if ($null -ne $when) { $closedAt = $when.ToString('yyyy-MM-ddTHH:mm:ssZ', [System.Globalization.CultureInfo]::InvariantCulture) }
    return @{ number = [int]$Issue.number; title = [string]$Issue.title; state = ([string]$Issue.state).ToLowerInvariant(); url = [string]$Issue.html_url; closedAt = $closedAt }
}

function Read-P20RepoMilestones {
    <#
      The tracker read behind the milestones a shipped release reached
      (Select-P20ReachedMilestones takes it as -Tracker): every milestone of the
      repository, every state, and its issues. Read-only, through
      Invoke-P20TrackerRead, a query as gh api -f/-F fields and never in the path:
      ONE read of the milestones, as Read-P20PlanMilestones makes it, and where
      there is any, ONE read of every issue that has a milestone, open and closed
      (`gh api --method GET --paginate repos/<repo>/issues -f milestone=* -f
      state=all -F per_page=100`, a pull request left out), each issue to its
      milestone by number. Returns @{ ok; why; milestones }, Read-P20PlanMilestones's
      shape, each issue's closedAt with it; nothing throws.
    #>
    param([string]$Repo)
    $list = Read-P20GhObjects -Repo $Repo -Path 'milestones'
    if (-not $list.ok) { return @{ ok = $false; why = $list.why; milestones = @() } }
    if (@($list.items).Count -eq 0) { return @{ ok = $true; why = ''; milestones = @() } }
    $read = Read-P20GhObjects -Repo $Repo -Path 'issues' -Fields @('milestone=*')
    if (-not $read.ok) { return @{ ok = $false; why = $read.why; milestones = @() } }
    $byNumber = @{}
    foreach ($i in @($read.items)) {
        if ($i.PSObject.Properties.Name -contains 'pull_request') { continue }
        if ($null -eq $i.milestone -or $null -eq $i.milestone.number) { continue }
        $key = [string][int]$i.milestone.number
        if (-not $byNumber.ContainsKey($key)) { $byNumber[$key] = @() }
        $byNumber[$key] += , (ConvertTo-P20GhIssue $i)
    }
    $out = @()
    foreach ($m in @($list.items)) {
        $key = [string][int]$m.number
        $issues = @()
        if ($byNumber.ContainsKey($key)) { $issues = @($byNumber[$key]) }
        $out += , @{ title = [string]$m.title; number = [int]$m.number; url = [string]$m.html_url; issues = $issues }
    }
    return @{ ok = $true; why = ''; milestones = $out }
}

function Read-P20ReleaseTags {
    # The clone's local release tags, newest version first. Never fetches.
    param([string]$Root)
    return @((Read-P20TagRefs -Root $Root).tags)
}

function Read-P20TagChangelog {
    # A tag's CHANGELOG.md as it stood at the tag: @{ Code; Text }. -Cache (a hashtable
    # the caller holds for one read) keeps the answer, so the window and the notes share
    # one `git show` per tag.
    param([string]$Root, [string]$Tag, [hashtable]$Cache = $null)
    if ($null -ne $Cache -and $Cache.ContainsKey($Tag)) { return $Cache[$Tag] }
    $shown = Invoke-P20TrackerRead 'git' @('-C', $Root, 'show', ('refs/tags/' + $Tag + ':CHANGELOG.md'))
    $got = @{ Code = [int]$shown.Code; Text = (@($shown.Out) -join "`n") }
    if ($null -ne $Cache) { $Cache[$Tag] = $got }
    return $got
}

function Read-P20TagRefs {
    # The clone's local tags, read once: @{ tags; checkpoints } -- the release
    # tags newest version first (ConvertFrom-P20TagRefs) and the checkpoints
    # oldest first (ConvertFrom-P20CheckpointRefs). Never fetches. -Windows also
    # fills each lightweight tag's windowEnd (Set-P20TagWindowEnds) from its changelog,
    # read through -Cache; without it no CHANGELOG.md is read.
    param([string]$Root, [switch]$Windows, [hashtable]$Cache = $null)
    $read = Invoke-P20TrackerRead 'git' @('-C', $Root, 'for-each-ref', '--format=%(refname:strip=2)%09%(creatordate:short)%09%(creatordate:iso-strict)%09%(objecttype)', 'refs/tags')
    if ($read.Code -ne 0) { return @{ tags = @(); checkpoints = @() } }
    $tags = @(ConvertFrom-P20TagRefs -Lines @($read.Out))
    if ($Windows) {
        $changelogs = @{}
        foreach ($t in $tags) {
            if ($t.annotated) { continue }
            $got = Read-P20TagChangelog -Root $Root -Tag ([string]$t.tag) -Cache $Cache
            if ($got.Code -eq 0) { $changelogs[[string]$t.tag] = [string]$got.Text }
        }
        $tags = @(Set-P20TagWindowEnds -Tags $tags -Changelogs $changelogs)
    }
    return @{ tags = $tags; checkpoints = @(ConvertFrom-P20CheckpointRefs -Lines @($read.Out)) }
}

function New-P20ReleaseReadStatus {
    <#
      What a release read could not finish, filled in by Read-P20ReleaseFirstIn and
      Find-P20RepoHashes when they are passed it: @{ failed; unread } -- the release tags
      whose range read failed, in version order, and how many groups of hashes the clone
      could not be asked about. The agent's ReleaseRead (release_hash_read) holds the same two.
    #>
    return @{ failed = (New-Object 'System.Collections.Generic.List[string]'); unread = 0 }
}

function Format-P20ReleaseReadReason {
    <#
      The sentence for a read's -Status (New-P20ReleaseReadStatus): "" when every read
      answered, else consts.json rituals.releaseWalkFailed ({tags} the failed tags joined
      with ", ") and rituals.releaseHashesUnread, each when it applies, joined with one
      space. A release whose range failed holds nothing known, so it is read by its tag
      name alone; agent/ado/backlog.py _with_state says the same words.
    #>
    param($Status = $null)
    if ($null -eq $Status) { return '' }
    $r = (Get-P20Consts).rituals
    $said = @()
    if (@($Status.failed).Count -gt 0) { $said += ([string]$r.releaseWalkFailed).Replace('{tags}', (@($Status.failed) -join ', ')) }
    if ([int]$Status.unread -gt 0) { $said += [string]$r.releaseHashesUnread }
    return ($said -join ' ')
}

function Read-P20TagAncestry {
    <#
      Which tags each tag reaches: a hashtable of tag name -> the names of every tag whose
      commit is the tag's own or one of its ancestors. ONE `git log --simplify-by-decoration
      --topo-order` reads the graph of the commits that carry a tag (parents rewritten to the
      nearest tagged ancestors), and the sets are built in-process, parents first -- where a
      `git tag --merged` per tag walked the whole history for each tag. An empty table where the
      read fails: no ancestry is known and the tags go by version (Get-P20ReleaseCutOrder).
    #>
    param([string]$Root)
    $read = Invoke-P20TrackerRead 'git' @('-C', $Root, 'log', '--simplify-by-decoration', '--topo-order', '--decorate=full', '--decorate-refs=refs/tags/', '--format=%H%x09%P%x09%D', '--tags')
    if ($read.Code -ne 0) { return @{} }
    $parents = @{}
    $own = @{}
    $commits = @()
    foreach ($line in @($read.Out)) {
        $cols = "$line".Split([char]9)
        if ($cols.Count -lt 1 -or -not $cols[0].Trim()) { continue }
        $h = $cols[0].Trim()
        $commits += $h
        $parents[$h] = @(@(if ($cols.Count -ge 2) { $cols[1].Trim().Split(' ') } else { @() }) | Where-Object { $_ })
        $names = @()
        if ($cols.Count -ge 3) {
            foreach ($d in $cols[2].Split(',')) { $d = $d.Trim(); if ($d.StartsWith('tag: refs/tags/')) { $names += $d.Substring(15) } }
        }
        $own[$h] = $names
    }
    $upto = @{}
    for ($i = $commits.Count - 1; $i -ge 0; $i--) {
        $h = $commits[$i]
        $set = New-Object 'System.Collections.Generic.HashSet[string]'
        foreach ($par in $parents[$h]) { if ($upto.ContainsKey($par)) { $set.UnionWith($upto[$par]) } }
        foreach ($n in $own[$h]) { [void]$set.Add($n) }
        $upto[$h] = $set
    }
    $merged = @{}
    foreach ($h in $commits) { foreach ($n in $own[$h]) { $merged[$n] = $upto[$h] } }
    return $merged
}

function Get-P20ReleaseCutOrder {
    <#
      PURE. The order the tags are read in, and the one order "earliest" and "latest"
      mean for a release: ANCESTORS BEFORE DESCENDANTS, then version. A tag whose
      commit is an ancestor of another's comes first; tags with no ancestry either
      way (a patch branch and the line it left, or two tags on one commit) go by
      version, as the old rule did. -Merged maps each tag to the set of tag names
      reachable from it, itself included (Read-P20TagAncestry); a tag it has no entry
      for is taken to reach itself alone. Returns the tag names, first first.
    #>
    param($Tags = @(), [hashtable]$Merged = @{})
    $rows = @(@($Tags) | Where-Object { $null -ne $_ } | Sort-Object -Property @{ Expression = { $_.version } })
    $names = @($rows | ForEach-Object { [string]$_.tag })
    $reach = @{}
    foreach ($n in $names) {
        $set = New-Object 'System.Collections.Generic.HashSet[string]'
        [void]$set.Add($n)
        if ($Merged.ContainsKey($n)) { foreach ($m in @($Merged[$n])) { [void]$set.Add([string]$m) } }
        $reach[$n] = $set
    }
    # a is strictly before t when t reaches a and a does not reach t (two tags on one commit reach each other).
    $waiting = @{}
    $after = @{}
    foreach ($n in $names) { $waiting[$n] = 0; $after[$n] = New-Object 'System.Collections.Generic.List[string]' }
    foreach ($t in $names) {
        foreach ($a in $reach[$t]) {
            if ($a -ceq $t -or -not $reach.ContainsKey($a)) { continue }
            if ($reach[$a].Contains($t)) { continue }
            $waiting[$t] = $waiting[$t] + 1
            $after[$a].Add($t)
        }
    }
    $ordered = New-Object 'System.Collections.Generic.List[string]'
    $done = @{}
    while ($ordered.Count -lt $names.Count) {
        $pick = ''
        foreach ($n in $names) { if (-not $done.ContainsKey($n) -and $waiting[$n] -eq 0) { $pick = $n; break } }
        if (-not $pick) { foreach ($n in $names) { if (-not $done.ContainsKey($n)) { $pick = $n; break } } }
        $done[$pick] = $true
        $ordered.Add($pick)
        foreach ($d in $after[$pick]) { $waiting[$d] = $waiting[$d] - 1 }
    }
    return @($ordered)
}

function Read-P20ReleaseFirstIn {
    <#
      Each commit a release tag holds, mapped to the EARLIEST release that holds
      it: a Dictionary of full hash -> tag. "Earliest" is Get-P20ReleaseCutOrder's
      order -- ancestors before descendants, then version -- from one
      `git log` over the tagged commits (Read-P20TagAncestry). Each tag is read as `<tag> --not <the tags
      read before it that no other read-before tag reaches>`: the commits it adds
      (the dominated tags add nothing to the exclusion, so the list stays as short as
      the number of open lines, not the number of releases). A patch tagged after a
      later minor on the same line (v1.7.0, v1.8.0, v1.7.1) reaches the minor, so it
      is read after it and holds only its own commits; a patch branch cut before the
      minor and tagged first holds the commits it shares with the line. Each row in
      -Tags is stamped with `cut`, its place in that order, which Get-P20CardRelease
      reads, so the map and a card's release always agree on which of two releases is
      later. One `rev-list` per release besides. A tag whose reads fail adds nothing
      and is added to -Status's failed list (New-P20ReleaseReadStatus), as the agent's
      walk does: the release holds nothing known. The agent reads only the union of the
      releases, which this order does not change (agent/core/git_history.py).
    #>
    param([string]$Root, $Tags = @(), $Status = $null, [hashtable]$Merged = $null)
    $first = New-Object 'System.Collections.Generic.Dictionary[string,string]'
    # -Merged: the ancestry a caller already read, so it is not read twice.
    $merged = $Merged
    if ($null -eq $merged) { $merged = Read-P20TagAncestry -Root $Root }
    $order = @(Get-P20ReleaseCutOrder -Tags $Tags -Merged $merged)
    $at = 0
    foreach ($n in $order) {
        foreach ($t in @($Tags)) {
            if ($null -ne $t -and [string]$t.tag -ceq $n) {
                if ($t -is [hashtable]) { $t['cut'] = $at } else { Add-Member -InputObject $t -NotePropertyName cut -NotePropertyValue $at -Force }
            }
        }
        $at++
    }
    $heads = New-Object 'System.Collections.Generic.List[string]'
    foreach ($tag in $order) {
        $walk = @('-C', $Root, 'rev-list', ('refs/tags/' + $tag))
        if ($heads.Count -gt 0) { $walk += '--not'; $walk += @($heads | ForEach-Object { 'refs/tags/' + $_ }) }
        $read = Invoke-P20TrackerRead 'git' $walk
        if ($read.Code -eq 0) {
            foreach ($line in @($read.Out)) {
                $h = "$line".Trim()
                if ($h -and -not $first.ContainsKey($h)) { $first[$h] = $tag }
            }
        }
        elseif ($null -ne $Status) { $Status.failed.Add($tag) }
        # The read-before tags no other one reaches: this tag takes the ones it reaches off the list,
        # and joins it unless one already there reaches it (a tag on the same commit).
        $mine = $merged[$tag]
        $covered = $false
        foreach ($h in @($heads)) {
            if ($null -ne $mine -and @($mine) -ccontains $h) { [void]$heads.Remove($h) }
            elseif ($merged.ContainsKey($h) -and @($merged[$h]) -ccontains $tag) { $covered = $true }
        }
        if (-not $covered) { $heads.Add($tag) }
    }
    return $first
}

function Find-P20RepoHashes {
    <#
      Which of -Hashes (short or full, lowercase) the repository has as a commit:
      a map of each one it has to its full hash. `git rev-list --no-walk
      --ignore-missing` names the ones it has and passes over the rest, a
      hundred at a time; its order is not the asked order, so each answer is
      matched back by prefix. A group the clone could not be asked about counts in
      -Status's unread (New-P20ReleaseReadStatus).
    #>
    param([string]$Root, [string[]]$Hashes = @(), $Status = $null)
    $known = @{}
    $asked = @($Hashes | Where-Object { $_ } | Select-Object -Unique)
    for ($at = 0; $at -lt $asked.Count; $at += 100) {
        $chunk = @($asked[$at..([Math]::Min($at + 100, $asked.Count) - 1)])
        $read = Invoke-P20TrackerRead 'git' (@('-C', $Root, 'rev-list', '--no-walk', '--ignore-missing') + $chunk)
        if ($read.Code -ne 0) {
            if ($null -ne $Status) { $Status.unread = [int]$Status.unread + 1 }
            continue
        }
        foreach ($line in @($read.Out)) {
            $full = "$line".Trim().ToLowerInvariant()
            if (-not $full) { continue }
            foreach ($h in $chunk) { if ($full.StartsWith($h)) { $known[$h] = $full } }
        }
    }
    return $known
}

function Get-P20ReleasesFetchedAt {
    <#
      When this clone last fetched: the newest FETCH_HEAD git keeps for it --
      the worktree's own, then the repository's -- as a local DateTime, or $null
      when it never has. Read from the file's last write; nothing is fetched.
    #>
    param([string]$Root)
    $paths = @()
    foreach ($ask in @(@('rev-parse', '--git-path', 'FETCH_HEAD'), @('rev-parse', '--git-common-dir'))) {
        $read = Invoke-P20TrackerRead 'git' (@('-C', $Root) + $ask)
        if ($read.Code -ne 0) { continue }
        $p = ([string](@($read.Out) | Select-Object -First 1)).Trim()
        if (-not $p) { continue }
        if (-not [System.IO.Path]::IsPathRooted($p)) { $p = Join-Path $Root $p }
        if ($ask[1] -eq '--git-common-dir') { $p = Join-Path $p 'FETCH_HEAD' }
        $paths += $p
    }
    $newest = $null
    foreach ($p in $paths) {
        if (-not (Test-Path -LiteralPath $p -PathType Leaf)) { continue }
        $when = (Get-Item -LiteralPath $p).LastWriteTime
        if ($null -eq $newest -or $when -gt $newest) { $newest = $when }
    }
    return $newest
}

function Get-P20ReleaseUrl {
    # A shipped release's page on GitHub: the tag's GitHub Release.
    param([string]$Repo, [string]$Tag)
    return ('https://github.com/' + $Repo + '/releases/tag/' + $Tag)
}

function Get-P20NextReleaseUrl {
    # The release in progress on GitHub: the compare view from the last tag to
    # the default branch, or the branch's commits when there is no tag.
    param([string]$Repo, [string]$Since = '', [string]$Branch = 'main')
    if (-not $Branch) { $Branch = 'main' }
    if ($Since) { return ('https://github.com/' + $Repo + '/compare/' + $Since + '...' + $Branch) }
    return ('https://github.com/' + $Repo + '/commits/' + $Branch)
}

function Resolve-P20ReleaseBranch {
    <#
      The clone's default branch, as a LOCAL branch: the one origin/HEAD names
      (`symbolic-ref --short refs/remotes/origin/HEAD`, its `origin/` taken
      off), else main, else master. Returns @{ branch; named }: branch '' when
      no such local branch exists, named the branch(es) that were looked for --
      what the sentence says. Nothing is fetched.
    #>
    param([string]$Root)
    $candidates = @('main', 'master')
    $head = Invoke-P20TrackerRead 'git' @('-C', $Root, 'symbolic-ref', '--quiet', '--short', 'refs/remotes/origin/HEAD')
    if ($head.Code -eq 0) {
        $name = "$(@($head.Out) | Select-Object -First 1)".Trim()
        if ($name.StartsWith('origin/')) { $name = $name.Substring(7) }
        if ($name) { $candidates = @($name) }
    }
    foreach ($b in $candidates) {
        $there = Invoke-P20TrackerRead 'git' @('-C', $Root, 'rev-parse', '--verify', '--quiet', ('refs/heads/' + $b))
        if ($there.Code -eq 0) { return @{ branch = $b; named = $b } }
    }
    return @{ branch = ''; named = ($candidates -join ' or ') }
}

function Get-P20ChangelogEntryCount {
    <#
      PURE. How many entries a release's section of CHANGELOG.md holds: the
      lines that start with a dash and a space under its `## [<version>]`
      heading (any date after it), up to the next `## ` heading; nothing inside
      a fenced block is read (Get-P20ChangelogProseLines). A wrapped
      entry's indented lines and the `### Added` headings are not entries.
      $null when the text has no such section. Either line ending reads.
    #>
    param([AllowEmptyString()][AllowNull()][string]$Text, [string]$Version)
    $head = '^##\s+\[' + [regex]::Escape($Version) + '\]'
    $inside = $false
    $n = 0
    foreach ($line in @(Get-P20ChangelogProseLines -Text $Text)) {
        if ($line -match '^##\s') {
            if ($inside) { break }
            if ($line -match $head) { $inside = $true }
            continue
        }
        if ($inside -and $line.StartsWith('- ')) { $n++ }
    }
    if (-not $inside) { return $null }
    return $n
}

function Test-P20WaitingEntryFile {
    <#
      PURE. Whether a file in changelog.d/ holds entries waiting to fold: a *.md
      name the fold does not skip (Get-P20ChangelogFileName -- README.md in any
      case, or a name starting with '.'). One the fold would refuse for its name
      is still waiting, and its notes go under Other; a file that is not .md
      (notes.txt) is not read.
    #>
    param([string]$Name)
    if ("$Name" -notmatch '\.md$') { return $false }
    return (-not (Get-P20ChangelogFileName -Name $Name).Skip)
}

function Get-P20EntryDirCount {
    <#
      PURE. The entries waiting in changelog.d/, counted the way a shipped
      release's are: the lines that start with a dash and a space, in its
      entry files (Test-P20WaitingEntryFile) -- the fold puts every such line
      under a heading. -Lines is
      `git grep -c` output, `<rev>:changelog.d/<file>:<count>`, one per file
      with a match.
    #>
    param([string[]]$Lines = @())
    $n = 0
    foreach ($line in @($Lines)) {
        $m = [regex]::Match("$line".Trim(), 'changelog\.d/([^/:]+):([0-9]+)$')
        if (-not $m.Success) { continue }
        if (-not (Test-P20WaitingEntryFile -Name $m.Groups[1].Value)) { continue }
        $n += [int]$m.Groups[2].Value
    }
    return $n
}

function ConvertTo-P20ReleaseNotes {
    <#
      PURE. The release in progress's notes so far, grouped as the fold will group
      them: @{ kind; heading; entries } per kind, in the fold's order (Added,
      Changed, Removed, Fixed), then any other heading written by hand, then the
      entries no heading names ('other', 'Other'). Inside a kind, the entries
      written by hand under `## [Unreleased]` in -Changelog first, then
      changelog.d/'s -- the fold puts the folder's after the hand-written ones.

      -Section names the CHANGELOG.md section read instead of `Unreleased`: a
      shipped release's notes are its own `## [x.y.z]` section at its tag, read by
      the same rule with no -EntryLines (Read-P20ReleaseNotes). Nothing inside a
      fenced block is read (Get-P20ChangelogProseLines).

      -EntryLines is `git grep -e ^ <rev> -- changelog.d/` output,
      `<rev>:changelog.d/<file>:<line>`: an entry file (Test-P20WaitingEntryFile)
      goes under the heading the fold puts it under, by the fold's own file-name
      rule (Get-P20ChangelogFileName: the kind in any case), any other 'other'.
      An entry is a line that starts with a dash and a space -- the lines the count
      counts -- and the indented lines under it, joined with a space; the dash is
      not kept.
    #>
    param([string[]]$EntryLines = @(), [AllowEmptyString()][AllowNull()][string]$Changelog = '', [string]$Section = 'Unreleased')
    $kinds = Get-P20ChangelogKinds
    $sectionHead = '^##\s+\[' + [regex]::Escape($Section) + '\]'
    $groups = [ordered]@{}
    $headings = @{}
    $add = {
        param([string]$Kind, [string]$Heading, [string]$Text)
        if (-not $groups.Contains($Kind)) { $groups[$Kind] = New-Object System.Collections.Generic.List[string]; $headings[$Kind] = $Heading }
        [void]$groups[$Kind].Add($Text)
    }
    $parse = {
        # Lines into entries: a dash starts one, an indented line continues it.
        param([object[]]$Rows)
        $out = @()
        $current = $null
        foreach ($r in $Rows) {
            $line = [string]$r.line
            if ($line.StartsWith('- ')) {
                if ($null -ne $current) { $out += , $current }
                $current = @{ kind = $r.kind; heading = $r.heading; text = $line.Substring(2).Trim() }
            }
            elseif ($null -ne $current -and $line -match '^[ \t]+\S') { $current.text = $current.text + ' ' + $line.Trim() }
            else { if ($null -ne $current) { $out += , $current }; $current = $null }
        }
        if ($null -ne $current) { $out += , $current }
        return $out
    }

    # -- Written by hand under ## [Unreleased], each under its ### heading ----------
    $hand = @()
    $inside = $false
    $kind = 'other'
    $heading = 'Other'
    foreach ($line in @(Get-P20ChangelogProseLines -Text $Changelog)) {
        if ($line -match '^##\s') {
            if ($inside) { break }
            if ($line -match $sectionHead) { $inside = $true }
            continue
        }
        if (-not $inside) { continue }
        $m = [regex]::Match($line, '^###\s+(.+?)\s*$')
        if ($m.Success) {
            $heading = $m.Groups[1].Value
            $kind = $heading.ToLowerInvariant()
            if ($kinds.Contains($kind)) { $heading = [string]$kinds[$kind] }
            $hand += , @{ line = ''; kind = $kind; heading = $heading }
            continue
        }
        $hand += , @{ line = $line; kind = $kind; heading = $heading }
    }

    # -- changelog.d/, file by file ----------------------------------------------------
    $files = [ordered]@{}
    foreach ($raw in @($EntryLines)) {
        $m = [regex]::Match("$raw", '^[^:]*:changelog\.d/([^/:]+):(.*)$')
        if (-not $m.Success) { continue }
        $name = $m.Groups[1].Value
        if (-not (Test-P20WaitingEntryFile -Name $name)) { continue }
        if (-not $files.Contains($name)) { $files[$name] = @() }
        $files[$name] += , $m.Groups[2].Value
    }
    $dirRows = @()
    foreach ($name in @($files.Keys)) {
        $k = 'other'
        $h = 'Other'
        # The heading the fold puts it under (Get-P20ChangelogFileName), else Other.
        $named = Get-P20ChangelogFileName -Name $name
        if ($named.Known) { $k = $named.Kind; $h = $named.Heading }
        foreach ($line in @($files[$name])) { $dirRows += , @{ line = [string]$line; kind = $k; heading = $h } }
        # A file ends an entry: the next file's first line never continues it.
        $dirRows += , @{ line = ''; kind = $k; heading = $h }
    }

    foreach ($e in @(& $parse $hand) + @(& $parse $dirRows)) { & $add $e.kind $e.heading $e.text }

    # -- In the fold's order, then other headings as met, then 'other' last ----------
    $order = @($kinds.Keys | Where-Object { $groups.Contains($_) })
    $order += @($groups.Keys | Where-Object { -not $kinds.Contains($_) -and $_ -ne 'other' })
    if ($groups.Contains('other')) { $order += 'other' }
    $notes = @()
    foreach ($k in $order) {
        $notes += , ([ordered]@{ kind = [string]$k; heading = [string]$headings[$k]; entries = [object[]]@($groups[$k].ToArray()) })
    }
    return $notes
}

function Get-P20EntryKindCounts {
    <#
      PURE. The entries waiting in changelog.d/, counted by kind: an ordered map
      of each kind Get-P20ChangelogKinds names (added, changed, removed, fixed,
      in the fold's order) to how many entry lines its files hold. -EntryLines
      is `git grep -e ^ <rev> -- changelog.d/` output, the lines
      ConvertTo-P20ReleaseNotes reads: an entry file (Test-P20WaitingEntryFile)
      counts toward the kind the fold folds it under (Get-P20ChangelogFileName,
      the kind in any case), and an entry is a line that starts with a dash and
      a space. A file the fold would refuse counts toward none.
    #>
    param([string[]]$EntryLines = @())
    $kinds = Get-P20ChangelogKinds
    $counts = [ordered]@{}
    foreach ($k in @($kinds.Keys)) { $counts[$k] = 0 }
    foreach ($raw in @($EntryLines)) {
        $m = [regex]::Match("$raw", '^[^:]*:changelog\.d/([^/:]+):(.*)$')
        if (-not $m.Success) { continue }
        $name = $m.Groups[1].Value
        if (-not (Test-P20WaitingEntryFile -Name $name)) { continue }
        $named = Get-P20ChangelogFileName -Name $name
        if (-not $named.Known) { continue }
        if ($m.Groups[2].Value.StartsWith('- ')) { $counts[$named.Kind]++ }
    }
    return $counts
}

function Get-P20SuggestedVersion {
    <#
      PURE. The version the release in progress suggests: the newest release tag
      (-Tags, ConvertFrom-P20TagRefs's, newest first -- a prerelease tag is never
      one) bumped by the largest kind waiting in changelog.d/ (-Counts,
      Get-P20EntryKindCounts's): any removed entry is major (x+1.0.0), else any
      added entry minor (x.y+1.0), else changed or fixed entries patch (x.y.z+1).
      Nothing marks an entry as breaking: a breaking change is the owner's call.

      Returns the ordered row the JSON's `next.suggested` carries: version and
      bump ($null when there is no suggestion), counts (each kind's entries;
      $null when they could not be read) and line, the one sentence both halves
      print. With no release tag, or nothing waiting, the line says why; where
      the entries were not counted by kind -- no changelog.d/ on the branch, a
      read that failed, a branch behind its tag -- the read's own line already
      says why, and this line is ''. A suggestion only: nothing tags, folds or
      publishes.
    #>
    param($Tags = @(), $Counts = $null, [string]$Maintenance = '')
    $row = [ordered]@{ version = $null; bump = $null; counts = $null; line = '' }
    $kinds = Get-P20ChangelogKinds
    $total = 0
    if ($null -ne $Counts) {
        $row.counts = [ordered]@{}
        foreach ($k in @($kinds.Keys)) {
            $n = 0
            if ($Counts.Contains($k)) { $n = [int]$Counts[$k] }
            $row.counts[$k] = $n
            $total += $n
        }
    }
    $newest = $null
    if (@($Tags).Count -gt 0) { $newest = @($Tags)[0].version }
    $mv = $null
    if ($Maintenance) { $mv = Get-P20ReleaseVersion $Maintenance }
    # A maintenance plan needs no tag to count from: with none on its line the suggestion is x.y.0.
    if ($null -eq $newest -and $null -eq $mv) { $row.line = Format-P20ReleasesWord 'noSuggestTag'; return $row }
    if ($null -eq $row.counts) { return $row }
    if ($total -eq 0) { $row.line = Format-P20ReleasesWord 'noSuggestEntries'; return $row }
    $spell = ''
    if ($null -ne $newest -and "$(@($Tags)[0].tag)" -cmatch '^v') { $spell = 'v' }
    $overridden = $false
    if ($null -ne $mv) {
        # A maintenance line takes patch releases only: the next patch after the newest tag on the
        # line, or x.y.0 where the line has none; a bigger kind waiting is said, not obeyed.
        $onLine = @(@($Tags) | Where-Object { $_ -and $null -ne $_.version -and $_.version.Major -eq $mv.Major -and $_.version.Minor -eq $mv.Minor } | Select-Object -First 1)
        $row.bump = 'patch'
        if ($onLine.Count -gt 0) {
            $v = New-Object System.Version($mv.Major, $mv.Minor, ($onLine[0].version.Build + 1))
            $spell = ''; if ("$($onLine[0].tag)" -cmatch '^v') { $spell = 'v' }
        }
        else {
            $v = New-Object System.Version($mv.Major, $mv.Minor, 0)
            $spell = ''; if ($Maintenance -cmatch '^v') { $spell = 'v' }
        }
        $overridden = ($row.counts['removed'] -gt 0 -or $row.counts['added'] -gt 0)
    }
    elseif ($row.counts['removed'] -gt 0) { $row.bump = 'major'; $v = New-Object System.Version(($newest.Major + 1), 0, 0) }
    elseif ($row.counts['added'] -gt 0) { $row.bump = 'minor'; $v = New-Object System.Version($newest.Major, ($newest.Minor + 1), 0) }
    else { $row.bump = 'patch'; $v = New-Object System.Version($newest.Major, $newest.Minor, ($newest.Build + 1)) }
    # The suggestion is spelled as the newest tag is: a repository that tags 1.7.0 is told 1.8.0.
    $row.version = $spell + $v.ToString(3)
    # "2 added", "1 added and 2 fixed", "1 added, 1 changed and 2 fixed", in the fold's order.
    $parts = @()
    foreach ($k in @($kinds.Keys)) {
        if ($row.counts[$k] -gt 0) { $parts += (Format-P20ReleasesWord 'suggestedKind' @{ n = $row.counts[$k]; kind = $k }) }
    }
    $joined = $parts[-1]
    if ($parts.Count -gt 1) { $joined = (@($parts[0..($parts.Count - 2)]) -join ', ') + ' and ' + $parts[-1] }
    $from = Format-P20ReleasesWord 'suggestedFromMany' @{ parts = $joined }
    if ($total -eq 1) { $from = Format-P20ReleasesWord 'suggestedFromOne' @{ parts = $joined } }
    $row.line = Format-P20ReleasesWord 'suggested' @{ version = $row.version; bump = $row.bump; from = $from }
    if ($overridden) { $row.line = Format-P20ReleasesWord 'suggestedMaintenance' @{ version = $row.version; from = $from } }
    return $row
}

function Format-P20EntriesWord {
    # "3 changelog entries", "1 changelog entry", "no changelog entries".
    param([int]$N)
    if ($N -eq 0) { return (Format-P20ReleasesWord 'noEntries') }
    if ($N -eq 1) { return (Format-P20ReleasesWord 'oneEntry') }
    return (Format-P20ReleasesWord 'entries' @{ n = $N })
}

function Read-P20ReleaseNotes {
    <#
      A shipped release's changelog entry count and its notes, read from
      CHANGELOG.md as it stood AT ITS TAG (`git show <tag>:CHANGELOG.md`; the
      release folds its entries in before the tag, so the section is there): the
      notes its `## [x.y.z]` section's entries under its `###` headings, grouped as
      the notes so far are (ConvertTo-P20ReleaseNotes -Section). Returns
      @{ entries; line; notes }: entries $null and no notes, with its sentence,
      when the tag has no CHANGELOG.md or the file has no section for it -- a
      state, never an error.
    #>
    param([string]$Root, [string]$Tag, [hashtable]$Cache = $null)
    $version = "$Tag" -replace '^v', ''
    $read = Read-P20TagChangelog -Root $Root -Tag $Tag -Cache $Cache
    if ($read.Code -ne 0) { return @{ entries = $null; line = (Format-P20ReleasesWord 'noChangelog' @{ tag = $Tag }); notes = [object[]]@() } }
    $text = [string]$read.Text
    $n = Get-P20ChangelogEntryCount -Text $text -Version $version
    if ($null -eq $n) { return @{ entries = $null; line = (Format-P20ReleasesWord 'noSection' @{ version = $version; tag = $Tag }); notes = [object[]]@() } }
    $notes = [object[]]@(ConvertTo-P20ReleaseNotes -Changelog $text -Section $version)
    return @{ entries = [int]$n; line = (Format-P20EntriesWord $n); notes = $notes }
}

function Read-P20NextRelease {
    <#
      The release in progress: everything after the newest release tag on the
      clone's LOCAL default branch (Resolve-P20ReleaseBranch; nothing is
      fetched), or the whole branch when there is no tag. The reads, in order:
      the branch (origin/HEAD's symbolic ref, then a rev-parse per candidate);
      `merge-base --is-ancestor <tag> <branch>` -- a tag fetched but not yet
      pulled is not on the branch, and then nothing is counted, one sentence
      says so; `rev-list --count <tag>..<branch>`; `ls-tree <branch>:changelog.d`
      for whether the folder is there and one `git grep -c` for its dash lines;
      and `show <branch>:CHANGELOG.md` for the entries written by hand under
      `## [Unreleased]`, which the fold keeps and a shipped count includes. A
      read that fails is a null count and a sentence, never 0. The changelog.d/
      entries are counted by kind too (Get-P20EntryKindCounts), for the
      suggested version (Get-P20SuggestedVersion). Returns the ordered row the
      JSON carries as `next`.
    #>
    param([string]$Root, [string]$Repo, $Tags = @(), $AllTags = $null, [string]$Maintenance = '')
    if ($null -eq $AllTags) { $AllTags = $Tags }
    $since = ''
    if (@($Tags).Count -gt 0) { $since = [string]@($Tags)[0].tag }
    $found = Resolve-P20ReleaseBranch -Root $Root
    $branch = [string]$found.branch
    $shown = $branch
    if (-not $shown) { $shown = 'main' }
    $row = [ordered]@{
        label       = (Format-P20ReleasesWord 'nextLabel')
        since       = $null
        branch      = $null
        behind      = $false
        commits     = $null
        commitsLine = ''
        entries     = $null
        entriesLine = ''
        notes       = [object[]]@()
        # The checkpoints this release holds (Invoke-P20Checkpoints), filled in
        # by the verb.
        checkpoints = [object[]]@()
        url         = (Get-P20NextReleaseUrl -Repo $Repo -Since $since -Branch $shown)
        closing     = (Format-P20ReleasesWord 'closingAll' @{ branch = $shown })
        # Until the entries are counted by kind: no tag's sentence, or none.
        suggested   = (Get-P20SuggestedVersion -Tags $AllTags -Counts $null -Maintenance $Maintenance)
    }
    if ($since) {
        $row.since = $since
        $row.closing = Format-P20ReleasesWord 'closing' @{ tag = $since; branch = $shown }
    }
    if (-not $branch) {
        $row.commitsLine = Format-P20ReleasesWord 'noBranch' @{ branch = $found.named }
        $row.entriesLine = Format-P20ReleasesWord 'noBranchNotes'
        return $row
    }
    $row.branch = $branch
    $ref = 'refs/heads/' + $branch

    # -- The commits since the tag, once the tag is on the branch ---------------------
    $range = $ref
    if ($since) {
        $on = Invoke-P20TrackerRead 'git' @('-C', $Root, 'merge-base', '--is-ancestor', ('refs/tags/' + $since), $ref)
        if ($on.Code -eq 1) {
            $row.behind = $true
            $row.commitsLine = Format-P20ReleasesWord 'behind' @{ branch = $branch; tag = $since }
            return $row
        }
        if ($on.Code -ne 0) {
            $row.commitsLine = Format-P20ReleasesWord 'noCount'
            $range = ''
        }
        else { $range = 'refs/tags/' + $since + '..' + $ref }
    }
    if ($range) {
        $count = Invoke-P20TrackerRead 'git' @('-C', $Root, 'rev-list', '--count', $range)
        $n = 0
        $text = "$(@($count.Out) | Select-Object -First 1)".Trim()
        if ($count.Code -ne 0 -or -not [int]::TryParse($text, [ref]$n)) {
            $row.commitsLine = Format-P20ReleasesWord 'noCount'
        }
        else {
            $row.commits = $n
            if ($since) {
                if ($n -eq 0) { $row.commitsLine = Format-P20ReleasesWord 'noCommits' @{ tag = $since } }
                elseif ($n -eq 1) { $row.commitsLine = Format-P20ReleasesWord 'oneCommit' @{ tag = $since } }
                else { $row.commitsLine = Format-P20ReleasesWord 'commits' @{ n = $n; tag = $since } }
            }
            elseif ($n -eq 1) { $row.commitsLine = Format-P20ReleasesWord 'oneCommitAll' @{ branch = $branch } }
            else { $row.commitsLine = Format-P20ReleasesWord 'commitsAll' @{ n = $n; branch = $branch } }
        }
    }

    # -- The entries waiting: changelog.d/'s dash lines, and [Unreleased]'s ----------
    $waiting = $null
    $failed = $false
    $entryLines = @()
    $kindCounts = $null
    $logText = ''
    $dir = Invoke-P20TrackerRead 'git' @('-C', $Root, 'ls-tree', '--name-only', ($ref + ':changelog.d'))
    if ($dir.Code -eq 0) {
        # git grep exits 1 when no line matches: none waiting, not a failure.
        $grep = Invoke-P20TrackerRead 'git' @('-C', $Root, 'grep', '-c', '-e', '^- ', $ref, '--', 'changelog.d/')
        if ($grep.Code -eq 0) {
            $waiting = Get-P20EntryDirCount -Lines @($grep.Out)
            # The entries themselves: every line of the folder's files at the branch,
            # read the same way (no checkout), for the notes so far.
            $all = Invoke-P20TrackerRead 'git' @('-C', $Root, 'grep', '-e', '^', $ref, '--', 'changelog.d/')
            # A count with no lines behind it is a read that failed: the entries
            # line says so, rather than the suggestion going quiet.
            if ($all.Code -eq 0) { $entryLines = @($all.Out); $kindCounts = Get-P20EntryKindCounts -EntryLines $entryLines }
            else { $failed = $true }
        }
        elseif ($grep.Code -eq 1) { $waiting = 0; $kindCounts = Get-P20EntryKindCounts }
        else { $failed = $true }
    }
    # No changelog.d/ on the branch: the entries line already says so, and the
    # suggestion adds nothing to it ($kindCounts stays $null).
    $log = Invoke-P20TrackerRead 'git' @('-C', $Root, 'show', ($ref + ':CHANGELOG.md'))
    if ($log.Code -eq 0) {
        $logText = (@($log.Out) -join "`n")
        $byHand = Get-P20ChangelogEntryCount -Text (@($log.Out) -join "`n") -Version 'Unreleased'
        if ($null -ne $byHand -and $byHand -gt 0) {
            if ($null -eq $waiting) { $waiting = 0 }
            $waiting += [int]$byHand
        }
    }
    elseif (-not ((@($log.Err) -join ' ') -match 'does not exist|exists on disk, but not in')) { $failed = $true }
    if ($failed) {
        $row.entriesLine = Format-P20ReleasesWord 'noEntryCount'
        return $row
    }
    $row.suggested = Get-P20SuggestedVersion -Tags $AllTags -Counts $kindCounts -Maintenance $Maintenance
    if ($null -eq $waiting) {
        $row.entriesLine = Format-P20ReleasesWord 'noEntryDir' @{ branch = $branch }
        return $row
    }
    $row.entries = [int]$waiting
    $row.entriesLine = Format-P20EntriesWord $waiting
    $row.notes = [object[]]@(ConvertTo-P20ReleaseNotes -EntryLines $entryLines -Changelog $logText)
    return $row
}

function Format-P20ReleasesText {
    <#
      The read as text, newest first as a timeline reads back: the title, where it
      was read from and when the clone last fetched; then each plan after the next
      release, the furthest first, each `<tag>  Planned` with its plan and its
      checkpoints; then the
      release in progress with its plan, its checkpoints and its notes so far; then
      each release newest first with its cards, its checkpoints and its notes; then
      the cards not in a release yet and the cards with no commit. With -Card, the
      one card's line. A read that could not happen is its sentence. -ReachedWhy is
      why the GitHub milestones the releases reached were not read, where they were
      not: the one read failed for every release alike, so the sentence is printed
      once, under the releases, and not under each (each tag's milestonesLine still
      says it, for a page that shows one release).
    #>
    param($Read, [string]$Card = '', [string]$ReachedWhy = '')
    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add((Format-P20ReleasesWord 'title' @{ space = $Read.space }))
    if (-not $Read.ok) {
        $lines.Add([string]$Read.reason)
        if ($Read.hint) { $lines.Add([string]$Read.hint) }
        return (($lines.ToArray()) -join "`n")
    }
    $lines.Add((Format-P20ReleasesWord 'readFrom' @{ root = $Read.checkout; repo = $Read.repo }))
    $lines.Add([string]$Read.stale)
    if ([string]$Read.releasesReason) { $lines.Add([string]$Read.releasesReason) }
    $lines.Add('')
    if ($Card) {
        foreach ($c in @($Read.cards)) { $lines.Add(('{0}  {1} -- {2}' -f $c.id, $c.title, $c.line)) }
        return (($lines.ToArray()) -join "`n")
    }
    $count = {
        param([int]$N)
        if ($N -eq 0) { return (Format-P20ReleasesWord 'tagNoCards') }
        if ($N -eq 1) { return (Format-P20ReleasesWord 'tagOneCard') }
        return (Format-P20ReleasesWord 'tagCards' @{ n = $N })
    }
    # A plan's lines, the next release's and a later one's alike: its theme, its
    # progress (or why there is none), its cards in order -- each with the one state
    # rule's word and its marks -- then the GitHub milestones it wraps.
    # THE NOT-READ RULE, once, for a plan's wrapped milestones and a shipped release's
    # reached ones alike: the product's sentence, ending at its full stop, then gh's
    # own words on the next line at the same indent -- never inside the sentence.
    $unreadLines = {
        param([string]$Line, [string]$Why, [string]$Indent)
        if (-not $Line) { return }
        $lines.Add($Indent + $Line)
        if ($Why) { $lines.Add($Indent + '  ' + $Why) }
    }
    $planLines = {
        param($Plan)
        if ($Plan.theme) { $lines.Add('  ' + (Format-P20ReleasesWord 'theme' @{ theme = $Plan.theme })) }
        foreach ($said in @([string]$Plan.progressLine, [string]$Plan.planLine)) { if ($said) { $lines.Add('  ' + $said) } }
        foreach ($pc in @($Plan.cards)) {
            if (-not $pc) { continue }
            # An issue no card is joined to goes by its number, as the tracker names it.
            $rowId = [string]$pc.id
            if ([string]$pc.kind -eq 'issue') { $rowId = '#' + $rowId }
            $row = '    {0}  {1}  {2}' -f $rowId, $pc.status, $pc.title
            $chips = @($pc.sources | Where-Object { $_ } | ForEach-Object { [string]$_.text })
            foreach ($said in @(@([string]$pc.shippedLine, [string]$pc.carriedLine) + $chips)) { if ($said) { $row += '  -- ' + [string]$said } }
            $lines.Add($row)
        }
        if (@($Plan.milestones).Count -gt 0 -or [string]$Plan.milestonesLine) {
            $lines.Add('  ' + (Format-P20ReleasesWord 'milestones'))
            & $unreadLines ([string]$Plan.milestonesLine) ([string]$Plan.milestonesWhy) '    '
            foreach ($m in @($Plan.milestones)) { if ($m) { $lines.Add(('    {0}  {1}' -f $m.title, $m.line)) } }
        }
    }
    # A release's checkpoints, oldest first: each its tag, its day and its cards.
    $checkpointLines = {
        param($Checkpoints)
        foreach ($cp in @($Checkpoints)) {
            if (-not $cp) { continue }
            $lines.Add(('  {0}  {1}  {2}' -f (Format-P20ReleasesWord 'checkpoint' @{ tag = $cp.tag }), $cp.date, (& $count @($cp.cards).Count)))
            foreach ($c in @($cp.cards)) { $lines.Add(('    {0}  {1}' -f $c.id, $c.title)) }
        }
    }
    # Notes under a label, each kind's heading and its entries.
    $noteLines = {
        param($Notes, [string]$Label)
        if (@($Notes).Count -eq 0) { return }
        $lines.Add('  ' + $Label)
        foreach ($group in @($Notes)) {
            $lines.Add('    ' + [string]$group.heading)
            foreach ($entry in @($group.entries)) { $lines.Add('      - ' + [string]$entry) }
        }
    }
    # The plans after the next release, the furthest first.
    $later = @($Read.later | Where-Object { $_ })
    [array]::Reverse($later)
    foreach ($plan in $later) {
        $lines.Add(('{0}  {1}' -f $plan.tag, (Format-P20ReleasesWord 'planned')))
        & $planLines $plan
        & $checkpointLines $plan.checkpoints
    }
    if ($Read.next) {
        $parts = @([string]$Read.next.label, [string]$Read.next.commitsLine, [string]$Read.next.entriesLine) | Where-Object { $_ }
        $lines.Add((@($parts) -join '  '))
        # The suggested version, or why there is none.
        if ($Read.next.suggested -and $Read.next.suggested.line) { $lines.Add('  ' + [string]$Read.next.suggested.line) }
        & $planLines $Read.next
        & $checkpointLines $Read.next.checkpoints
        # The notes so far: the waiting entries, under the headings the fold will use.
        & $noteLines $Read.next.notes (Format-P20ReleasesWord 'notes')
        $lines.Add('  ' + [string]$Read.next.closing)
    }
    if (@($Read.tags).Count -eq 0) { $lines.Add((Format-P20ReleasesWord 'noTags')) }
    foreach ($t in @($Read.tags)) {
        $head = '{0}  {1}  {2}' -f $t.tag, $t.date, (& $count @($t.cards).Count)
        if ($t.entriesLine) { $head += '  ' + [string]$t.entriesLine }
        $lines.Add($head)
        # Its plan's theme, where an order file titled with its tag names one -- as
        # the release in progress prints its own.
        if ([string]$t.theme) { $lines.Add('  ' + (Format-P20ReleasesWord 'theme' @{ theme = [string]$t.theme })) }
        # Its cards by what was planned (Invoke-P20ShippedGroups): planned and
        # shipped, planned and carried forward -- each with its state -- then
        # shipped without being planned; each group only where it has a card. A
        # release no card was planned for has no planned groups, and its cards are
        # the one flat list; a read with no groups at all (built by hand) keeps its
        # cards' flat list too.
        if ($null -ne $t.plannedShipped) {
            if ([string]$t.plannedLine) { $lines.Add('  ' + [string]$t.plannedLine) }
            foreach ($group in @(@('plannedShipped', 'groupPlanned', $false), @('carried', 'groupCarried', $true), @('unplanned', 'groupUnplanned', $false))) {
                $members = @($t[$group[0]] | Where-Object { $_ })
                if ($members.Count -eq 0) { continue }
                $lines.Add(('  {0}  {1}' -f (Format-P20ReleasesWord $group[1]), (& $count $members.Count)))
                foreach ($c in $members) {
                    $row = '    {0}  {1}' -f $c.id, $c.title
                    if ($group[2]) { $row = '    {0}  {1}  {2}' -f $c.id, $c.status, $c.title }
                    foreach ($said in @([string]$c.shippedLine, [string]$c.carriedLine)) { if ($said) { $row += '  -- ' + $said } }
                    $lines.Add($row)
                }
            }
        }
        # A release no card was planned for: its cards, the one flat list, no heading.
        elseif ($null -ne $t.unplanned) { foreach ($c in @($t.unplanned | Where-Object { $_ })) { $lines.Add(('  {0}  {1}' -f $c.id, $c.title)) } }
        else { foreach ($c in @($t.cards)) { $lines.Add(('  {0}  {1}' -f $c.id, $c.title)) } }
        & $checkpointLines $t.checkpoints
        & $noteLines $t.notes (Format-P20ReleasesWord 'shippedNotes')
        # The GitHub milestones reached in its window, or why they were not read --
        # that once for every release, after them, where -ReachedWhy says it.
        $unreadLine = [string]$t.milestonesLine
        if ($ReachedWhy) { $unreadLine = '' }
        if (@($t.milestones | Where-Object { $_ }).Count -gt 0 -or $unreadLine) {
            $lines.Add('  ' + (Format-P20ReleasesWord 'milestones'))
            & $unreadLines $unreadLine ([string]$t.milestonesWhy) '    '
            foreach ($m in @($t.milestones | Where-Object { $_ })) { $lines.Add(('    {0}  {1}  -- {2}' -f $m.title, $m.line, $m.reachedLine)) }
        }
    }
    if ($ReachedWhy -and @($Read.tags).Count -gt 0) {
        $lines.Add('')
        & $unreadLines (Format-P20ReleasesWord 'reachedUnreadAll') $ReachedWhy ''
    }
    foreach ($group in @(@('unreleased', 'unreleased'), @('notInClone', 'notInClone'), @('noCommit', 'noCommit'))) {
        $members = @($Read.cards | Where-Object { $_.state -eq $group[0] })
        if ($members.Count -eq 0) { continue }
        $lines.Add('')
        $lines.Add(('{0}  {1}' -f (Format-P20ReleasesWord $group[1]), (& $count $members.Count)))
        foreach ($c in $members) { $lines.Add(('  {0}  {1}' -f $c.id, $c.title)) }
    }
    return (($lines.ToArray()) -join "`n")
}
