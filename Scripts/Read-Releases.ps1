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

      - A RELEASE TAG is a local tag named v<major>.<minor>.<patch> and nothing
        else (Test-P20ReleaseTag). A prerelease tag (v1.7.0-rc.1) is not a
        release. Tags are ordered by version, never by date or name.
      - WHICH HASH stands for a card (Select-P20CardReleaseHash): the bullet
        Land writes, `- <hash> #<n> squash-merged to <base> <day>`, first --
        the last such bullet the repository has; otherwise the last of the
        card's other commit bullets the repository has. A hash the repository
        does not have is skipped. A card's bullets are written in order, so the
        last is the newest: the work was complete when it went in.
      - SHIPPED IN is the earliest release, by version, whose commits include
        that hash. A tag's cards are the cards whose shipped-in is that tag --
        those it contains and no earlier release does.
      - A card with no commit bullet at all reads "No commit". A card with
        bullet hashes none of which the clone has had commits -- they are
        branch commits since gone, or not fetched -- and reads "Its commits are
        not in this clone" (state notInClone), which is not "unreleased": the
        clone cannot say. One whose hash no release contains yet reads "Not in
        a release yet". None is ever dropped.

    The reads are local and never fetch: one `git for-each-ref` for the tags,
    one `git rev-list <tag>` per release tag (every commit it contains, held as
    a set), and one `git rev-list --no-walk --ignore-missing` per hundred card
    hashes to learn which the repository has. So the cost is a process per
    release, not a process per card per release. Every git call goes through
    Invoke-P20TrackerRead (AGENTS.md, "Traps worth knowing"), which the caller
    dot-sources.

.NOTES
    PowerShell 5.1 compatible (ASCII only). Reads no module state.
#>

if (-not (Test-Path Function:\Get-P20Consts)) { . (Join-Path $PSScriptRoot 'Get-Consts.ps1') }
if (-not (Test-Path Function:\Get-P20CardSquashHashes)) { . (Join-Path $PSScriptRoot 'Add-CommitBullet.ps1') }

function Get-P20ReleasesWords {
    <#
      Every fixed string the read prints, in one place: the card lines the web's
      card view shows verbatim (each card's `line`), and the sentences for the
      parts that are missing. {name} is filled by Format-P20ReleasesWord.
    #>
    return @{
        title        = 'Releases -- {space}'
        shipped      = 'Shipped in {tag}'
        unreleased   = 'Not in a release yet'
        noCommit     = 'No commit'
        notInClone   = 'Its commits are not in this clone'
        readFrom     = 'Read from {root}, the clone of {repo} on this machine. Nothing is fetched.'
        fetched      = 'Tags are this clone''s own and may be behind the remote: last fetched {when}.'
        neverFetched = 'Tags are this clone''s own and may be behind the remote: never fetched.'
        notGitHub    = 'Releases are read for a GitHub Space, and {space}''s tracker is {kind}, so there is no repository to read.'
        noTracker    = '{space} has no tracker address, so there is no repository to read releases from.'
        noRepo       = '{space}''s address names no single repository ({why}), so there is no clone to read releases from.'
        noCheckout   = 'No release can be read here: {reason}.'
        noCheckoutHint = 'Name the clone with {prefix}Config -Set {key}=<the folder of your clone>.'
        noTags       = 'No release tags yet: the clone has no tag named v<major>.<minor>.<patch>.'
        tagCards     = '{n} cards'
        tagOneCard   = '1 card'
        tagNoCards   = 'no cards'
        notReleased  = 'Not in a release yet'
        noCommitHead = 'No commit'
        notInCloneHead = 'Commits not in this clone'
        unknownCard  = 'No card {card} in {space}''s current/ or archive/.'
        unknownHint  = 'Name a card by its id (an id is never a partial name), or leave -Card out for every card.'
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
    # v<major>.<minor>.<patch> and nothing after it: v1.7.0 is a release,
    # v1.7.0-rc.1 and 1.7.0 are not.
    param([AllowEmptyString()][AllowNull()][string]$Name)
    return ("$Name" -cmatch '^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$')
}

function Get-P20ReleaseVersion {
    # A release tag's version, as a System.Version to sort by; $null for any other name.
    param([AllowEmptyString()][AllowNull()][string]$Name)
    if (-not (Test-P20ReleaseTag $Name)) { return $null }
    $parts = "$Name".Substring(1).Split('.')
    return (New-Object System.Version([int]$parts[0], [int]$parts[1], [int]$parts[2]))
}

function ConvertFrom-P20TagRefs {
    <#
      `git for-each-ref` lines -- name, a tab, its day (yyyy-MM-dd), a tab, the
      commit it points at -- into the release tags, newest version first:
      @{ tag; date; version }. Anything that is not a release tag is left out.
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
        $rows += , @{ tag = $name; date = $date; version = $version }
    }
    return @($rows | Sort-Object -Property @{ Expression = { $_.version }; Descending = $true })
}

function Select-P20CardReleaseHash {
    <#
      Which hash stands for a card: the last squash bullet the repository has,
      else the last other bullet it has. -Known maps a card's short hash to the
      repository's full one (Find-P20RepoHashes); a hash not in it is skipped.
      Returns @{ hash; full; source } -- source 'squash' or 'bullet' -- or
      @{ hash = ''; full = ''; source = '' } when no bullet's hash is here.
    #>
    param([string[]]$Squash = @(), [string[]]$Bullets = @(), [hashtable]$Known = @{})
    foreach ($pair in @(@('squash', @($Squash)), @('bullet', @($Bullets)))) {
        $list = @($pair[1] | Where-Object { $_ })
        for ($i = $list.Count - 1; $i -ge 0; $i--) {
            $h = [string]$list[$i]
            if ($Known.ContainsKey($h)) { return @{ hash = $h; full = [string]$Known[$h]; source = $pair[0] } }
        }
    }
    return @{ hash = ''; full = ''; source = '' }
}

function Get-P20ShippedIn {
    <#
      The earliest release, by version, whose commit set holds -Full; '' for none.
      -Tags is ConvertFrom-P20TagRefs's list (newest first); -Sets maps a tag to
      its HashSet of full hashes.
    #>
    param([string]$Full, $Tags = @(), [hashtable]$Sets = @{})
    if (-not $Full) { return '' }
    $found = ''
    foreach ($t in @($Tags)) {
        $set = $Sets[[string]$t.tag]
        if ($set -and $set.Contains($Full)) { $found = [string]$t.tag }
    }
    return $found
}

function Invoke-P20ReleasesFill {
    <#
      PURE: the cards and the tags into the read. -Cards are rows of
      @{ id; file; title; folder; squash; bullets }; -Tags ConvertFrom-P20TagRefs's;
      -Sets each tag's commit set; -Known a short hash -> full hash map of what
      the repository has. Returns @{ tags; cards }: each tag newest first with
      its cards in file order (ordinal), and each card with its state
      (shipped, unreleased, notInClone, noCommit), shippedIn, the hash that stood for it and
      its source, and the line the card view prints.
    #>
    param($Cards = @(), $Tags = @(), [hashtable]$Sets = @{}, [hashtable]$Known = @{})
    $names = New-Object 'System.Collections.Generic.List[string]'
    $byFile = @{}
    foreach ($c in @($Cards)) {
        if ($null -eq $c) { continue }
        $f = [string]$c.file
        if ($byFile.ContainsKey($f)) { continue }
        $byFile[$f] = $c
        $names.Add($f)
    }
    $names.Sort([System.StringComparer]::Ordinal)
    $outCards = @()
    $perTag = @{}
    foreach ($t in @($Tags)) { $perTag[[string]$t.tag] = @() }
    foreach ($f in $names) {
        $c = $byFile[$f]
        $pick = Select-P20CardReleaseHash -Squash @($c.squash) -Bullets @($c.bullets) -Known $Known
        $tag = Get-P20ShippedIn -Full $pick.full -Tags $Tags -Sets $Sets
        $state = 'noCommit'
        $line = Format-P20ReleasesWord 'noCommit'
        if ($tag) { $state = 'shipped'; $line = Format-P20ReleasesWord 'shipped' @{ tag = $tag } }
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
            hash       = $hash
            hashSource = $source
            line       = $line
        }
        $outCards += , $row
        if ($tag) { $perTag[$tag] += , ([ordered]@{ id = $row.id; file = $f; title = $row.title }) }
    }
    $outTags = @()
    foreach ($t in @($Tags)) {
        $outTags += , ([ordered]@{ tag = [string]$t.tag; date = [string]$t.date; cards = [object[]]@($perTag[[string]$t.tag]) })
    }
    return @{ tags = [object[]]$outTags; cards = [object[]]$outCards }
}

function Read-P20ReleaseTags {
    # The clone's local release tags, newest version first. Never fetches.
    param([string]$Root)
    $read = Invoke-P20TrackerRead 'git' @('-C', $Root, 'for-each-ref', '--format=%(refname:strip=2)%09%(creatordate:short)', 'refs/tags')
    if ($read.Code -ne 0) { return @() }
    return @(ConvertFrom-P20TagRefs -Lines @($read.Out))
}

function Read-P20ReleaseSets {
    # Each release tag's commits, as a HashSet of full hashes: one rev-list per tag.
    param([string]$Root, $Tags = @())
    $sets = @{}
    foreach ($t in @($Tags)) {
        $set = New-Object 'System.Collections.Generic.HashSet[string]'
        $read = Invoke-P20TrackerRead 'git' @('-C', $Root, 'rev-list', ('refs/tags/' + [string]$t.tag))
        if ($read.Code -eq 0) {
            foreach ($line in @($read.Out)) { $h = "$line".Trim(); if ($h) { [void]$set.Add($h) } }
        }
        $sets[[string]$t.tag] = $set
    }
    return $sets
}

function Find-P20RepoHashes {
    <#
      Which of -Hashes (short or full, lowercase) the repository has as a commit:
      a map of each one it has to its full hash. `git rev-list --no-walk
      --ignore-missing` names the ones it has and passes over the rest, a
      hundred at a time; its order is not the asked order, so each answer is
      matched back by prefix.
    #>
    param([string]$Root, [string[]]$Hashes = @())
    $known = @{}
    $asked = @($Hashes | Where-Object { $_ } | Select-Object -Unique)
    for ($at = 0; $at -lt $asked.Count; $at += 100) {
        $chunk = @($asked[$at..([Math]::Min($at + 100, $asked.Count) - 1)])
        $read = Invoke-P20TrackerRead 'git' (@('-C', $Root, 'rev-list', '--no-walk', '--ignore-missing') + $chunk)
        if ($read.Code -ne 0) { continue }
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

function Format-P20ReleasesText {
    <#
      The read as text: the title, where it was read from and when the clone last
      fetched, then each release newest first with its cards, then the cards not
      in a release yet and the cards with no commit. With -Card, the one card's line.
      A read that could not happen is its sentence.
    #>
    param($Read, [string]$Card = '')
    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add((Format-P20ReleasesWord 'title' @{ space = $Read.space }))
    if (-not $Read.ok) {
        $lines.Add([string]$Read.reason)
        if ($Read.hint) { $lines.Add([string]$Read.hint) }
        return (($lines.ToArray()) -join "`n")
    }
    $lines.Add((Format-P20ReleasesWord 'readFrom' @{ root = $Read.checkout; repo = $Read.repo }))
    $lines.Add([string]$Read.stale)
    $lines.Add('')
    if ($Card) {
        foreach ($c in @($Read.cards)) { $lines.Add(('{0}  {1} -- {2}' -f $c.id, $c.title, $c.line)) }
        return (($lines.ToArray()) -join "`n")
    }
    if (@($Read.tags).Count -eq 0) { $lines.Add((Format-P20ReleasesWord 'noTags')) }
    $count = {
        param([int]$N)
        if ($N -eq 0) { return (Format-P20ReleasesWord 'tagNoCards') }
        if ($N -eq 1) { return (Format-P20ReleasesWord 'tagOneCard') }
        return (Format-P20ReleasesWord 'tagCards' @{ n = $N })
    }
    foreach ($t in @($Read.tags)) {
        $lines.Add(('{0}  {1}  {2}' -f $t.tag, $t.date, (& $count @($t.cards).Count)))
        foreach ($c in @($t.cards)) { $lines.Add(('  {0}  {1}' -f $c.id, $c.title)) }
    }
    foreach ($group in @(@('unreleased', 'notReleased'), @('notInClone', 'notInCloneHead'), @('noCommit', 'noCommitHead'))) {
        $members = @($Read.cards | Where-Object { $_.state -eq $group[0] })
        if ($members.Count -eq 0) { continue }
        $lines.Add('')
        $lines.Add(('{0}  {1}' -f (Format-P20ReleasesWord $group[1]), (& $count $members.Count)))
        foreach ($c in $members) { $lines.Add(('  {0}  {1}' -f $c.id, $c.title)) }
    }
    return (($lines.ToArray()) -join "`n")
}
