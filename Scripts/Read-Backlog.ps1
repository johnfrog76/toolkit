<#
.SYNOPSIS
    The Backlog's rows: the one reader in the CLI's half. Dot-source it.
.DESCRIPTION
    Not a command -- no alias, no menu row, no help entry of its own. The verb is
    Backlog (Scripts/Get-Backlog.ps1); this is the rule it prints.

    A milestone is a group when a card in the Space's backlog/ names it, or -Into
    names it (the release a carry puts cards into), and every member of a group is a row in its place -- a card in current/ too, marked InPlay
    -- so the ranks read 1, 2, 3. A card in play with no milestone, or in a milestone
    with no waiting card that -Into does not name, is no row. Groups go milestone by milestone: milestones with a file -- releases/<slug>.md, else the older
    milestones/<slug>.md (Select-P20ReleaseOrderFile), whose # heading names the title exactly -- by the file's **Created:** day (a file with none after the
    dated ones), ties by title; then milestones with no file, by title. Inside a
    milestone, its order's ranked ids, then its unranked ones (Get-P20MilestoneOrder).
    Then the backlog/ cards with no milestone: oldest **Created:** first, no date last, ties
    by id. Rank is the card's place among the ranked ids, 1-based -- the count
    Plan -Rank uses -- and empty when unranked. Age is the whole days since
    **Created:**, 0 for a future day, empty for none. -Milestone, -Tag and -Type
    filter, AND, ignoring case (-Type ignoring spaces too); a filtered row keeps
    its rank. docs/hub/milestones.md, "The Backlog: the order as a table".

    agent/core/parsers.py backlog_rows() is the same rule, and
    Tests/fixtures/parsers/backlog-order.json holds the two to one table.

.NOTES
    PowerShell 5.1 compatible (ASCII dashes only).
#>

if (-not (Get-Command Get-P20Consts -ErrorAction SilentlyContinue)) {
    . (Join-Path $PSScriptRoot 'Get-Consts.ps1')
}
if (-not (Get-Command Get-P20MilestoneOrder -ErrorAction SilentlyContinue)) {
    . (Join-Path $PSScriptRoot 'Get-MilestoneOrder.ps1')
}
if (-not (Get-Command Read-CardText -ErrorAction SilentlyContinue)) {
    . (Join-Path $PSScriptRoot 'Write-CardText.ps1')
}
if (-not (Test-Path Function:\Get-P20HubFiles)) {
    . (Join-Path $PSScriptRoot 'Resolve-HubLink.ps1')
}
# The carry is the Releases read's rule (Select-P20NextPlan, Get-P20ReleaseVersion, its words).
if (-not (Test-Path Function:\Select-P20NextPlan)) {
    . (Join-Path $PSScriptRoot 'Read-Releases.ps1')
}
# What stands for a card in a release is the Releases read's too: its commit bullets.
if (-not (Test-Path Function:\Get-P20CardSquashHashes)) {
    . (Join-Path $PSScriptRoot 'Add-CommitBullet.ps1')
}

function Get-P20CardHeading {
    # A card's # heading, whole and trimmed, a leading emoji dropped; '' for none.
    # agent/core/parsers.py card_heading(). The range is U+2600 to U+1FFFF: the BMP
    # part, or a surrogate pair whose high half is D800-D83F.
    param([AllowEmptyString()][AllowNull()][string]$Content)
    $m = [regex]::Match("$Content", '(?m)^#\s+(.+)')
    if (-not $m.Success) { return '' }
    return ($m.Groups[1].Value.Trim() -replace '^(?:[\u2600-\uD7FF\uE000-\uFFFF]|[\uD800-\uD83F][\uDC00-\uDFFF])\s*', '')
}

function Split-P20CardHeading {
    # 'Bug 141: Recipe search' -> @{ Type = 'Bug'; Name = 'Recipe search' }, against
    # the configured type names, longest first. A heading that names no known type
    # has none, and its whole text is its name. agent/core/parsers.py _split_heading.
    param([AllowEmptyString()][string]$Heading, [string[]]$TypeNames)
    $shape = [string](Get-P20Consts).regex.cardId
    foreach ($t in @($TypeNames | Where-Object { $_ } | Sort-Object -Property @{ Expression = { $_.Length }; Descending = $true })) {
        $m = [regex]::Match($Heading, '^(?i)' + [regex]::Escape($t) + '\s+(?:' + $shape + '|[A-Za-z0-9]+)\s*:\s*(.*)$')
        if ($m.Success) { return @{ Type = $t; Name = $m.Groups[1].Value.Trim() } }
    }
    return @{ Type = ''; Name = $Heading }
}

function Get-P20CardCreated {
    # The yyyy-MM-dd a card's (or a milestone file's) first **Created:** line starts
    # with; '' for none or a placeholder. agent/core/parsers.py card_created().
    param([AllowEmptyString()][AllowNull()][string]$Content)
    $value = (Get-P20CardLineValue -Content $Content -Stamp ([string](Get-P20Consts).stamps.created)).Value
    $m = [regex]::Match($value, '^\d{4}-\d{2}-\d{2}')
    if ($m.Success) { return $m.Value }
    return ''
}

function ConvertTo-P20BacklogCard {
    <#
      One open card as the Backlog reads it: @{ Id; Title; Type; Milestone; Tags;
      Created; Folder; File; State; Link }, or $null for a file with no id. State is
      the card's derived state (Get-PromptFileStatus) and Link its own **ADO Link:**
      address, '' for none -- what Get-P20BacklogIssues joins an issue on.
      agent/core/parsers.py backlog_card().
    #>
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)][string]$Folder,
        [AllowEmptyString()][AllowNull()][string]$Content,
        [string[]]$TypeNames,
        [Parameter(Mandatory = $true)][string]$Pattern
    )
    $id = Get-P20CardId -Name $Name -Pattern $Pattern
    if (-not $id) { return $null }
    $heading = Get-P20CardHeading $Content
    $split = @{ Type = ''; Name = '' }
    if ($heading) { $split = Split-P20CardHeading -Heading $heading -TypeNames $TypeNames }
    return @{
        Id        = [string]$id
        Title     = [string]$split.Name
        Type      = [string]$split.Type
        Milestone = [string](Get-P20CardMilestone $Content)
        Tags      = @(Get-P20CardTags $Content)
        Created   = [string](Get-P20CardCreated $Content)
        Folder    = $Folder
        File      = $Name
        State     = [string](Get-PromptFileStatus -Content $Content -Folder $Folder)
        Link      = [string](Get-P20CardAdoUrl $Content)
    }
}

function Get-P20BacklogAge {
    # Whole days from Created to Today, 0 for a future day; $null for no date or an
    # impossible one.
    param([string]$Created, [string]$Today)
    if (-not $Created) { return $null }
    $inv = [System.Globalization.CultureInfo]::InvariantCulture
    $c = [datetime]::MinValue
    $t = [datetime]::MinValue
    if (-not [datetime]::TryParseExact($Created, 'yyyy-MM-dd', $inv, [System.Globalization.DateTimeStyles]::None, [ref]$c)) { return $null }
    if (-not [datetime]::TryParseExact($Today, 'yyyy-MM-dd', $inv, [System.Globalization.DateTimeStyles]::None, [ref]$t)) { return $null }
    return [int][Math]::Max(0, ($t - $c).Days)
}

function Test-P20SameRelease {
    # Whether two release titles are one group: equal ignoring case, or the same version
    # (1.9.0 and v1.9.0). Mirror: _same_release in agent/core/parsers.py.
    param([string]$A, [string]$B)
    if ($A.ToLowerInvariant() -ceq $B.ToLowerInvariant()) { return $true }
    $va = Get-P20ReleaseVersion $A; $vb = Get-P20ReleaseVersion $B
    return ($null -ne $va -and $null -ne $vb -and $va -eq $vb)
}

function Get-P20BacklogRows {
    <#
      The rows. -Cards are the Space's open cards (ConvertTo-P20BacklogCard, from
      current/ and backlog/); -MilestoneFiles maps an order file's '<folder>/<name>',
      in releases/ or the older milestones/, to its text, and Select-P20ReleaseOrderFile
      picks a title's; -Today is yyyy-MM-dd. Returns @{ Rank; Id; Title; Type; Milestone; Tags;
      Age; Created; File; InPlay } in order, Rank and Age $null when there is none. A
      milestone is a group when a card in backlog/ names it, or when -Into does -- the
      release a carry puts cards into (Get-P20BacklogCarryInto) -- so the cards in play
      that name it are its rows, as in a group a waiting card made.
    #>
    param(
        [object[]]$Cards = @(),
        [hashtable]$MilestoneFiles = @{},
        [Parameter(Mandatory = $true)][string]$Today,
        [string]$Milestone = '',
        [string]$Tag = '',
        [string]$Type = '',
        [string]$Into = ''
    )
    $backlogName = [string](Get-P20Consts).folders.backlog
    $waiting = @($Cards | Where-Object { $_ -and [string]$_.Folder -eq $backlogName })
    # Every open card by id: a group's rows are its members, in play or waiting.
    # A release is its VERSION: 1.9.0 and v1.9.0 are one group, titled by its order file's
    # spelling where it has a file, else the first card's, a card in play included -- first by file name,
    # ordinal, ties in the input's order -- else -Into's. Any other title is its own group.
    $spelled = @{}
    $groupOf = {
        param([string]$Title)
        $v = Get-P20ReleaseVersion $Title
        if ($null -eq $v) { return $Title }
        if (-not $spelled.ContainsKey([string]$v)) { $spelled[[string]$v] = $Title }
        return [string]$spelled[[string]$v]
    }
    # Explicit and ordinal, never Sort-Object (culture-aware, and not stable on 5.1).
    $byNameList = New-Object System.Collections.Generic.List[object]
    $allCards = @($Cards | Where-Object { $_ })
    for ($i = 0; $i -lt $allCards.Count; $i++) { [void]$byNameList.Add(@{ Card = $allCards[$i]; Index = $i }) }
    $byNameList.Sort([System.Comparison[object]] {
            param($a, $b)
            $byFile = [string]::CompareOrdinal([string]$a.Card.File, [string]$b.Card.File)
            if ($byFile -ne 0) { return $byFile }
            return $a.Index.CompareTo($b.Index)
        })
    foreach ($e in $byNameList) { if ([string]$e.Card.Milestone) { [void](& $groupOf ([string]$e.Card.Milestone)) } }
    if ($Into) { [void](& $groupOf $Into) }
    foreach ($key in @($MilestoneFiles.Keys | Sort-Object { $_ } )) {
        $ft = Get-P20MilestoneTitle ([string]$MilestoneFiles[$key])
        if (-not $ft) { continue }
        $fv = Get-P20ReleaseVersion $ft
        if ($null -ne $fv -and $spelled.ContainsKey([string]$fv) -and (Select-P20ReleaseOrderFile -Files $MilestoneFiles -Title $ft).Key -ceq [string]$key) { $spelled[[string]$fv] = $ft }
    }
    $titles = New-Object System.Collections.Generic.List[string]
    foreach ($e in $byNameList) {
        if (-not [string]$e.Card.Milestone -or [string]$e.Card.Folder -ne $backlogName) { continue }
        $t = [string](& $groupOf ([string]$e.Card.Milestone))
        if (-not $titles.Contains($t)) { [void]$titles.Add($t) }
    }
    if ($Into) { $t = [string](& $groupOf $Into); if (-not $titles.Contains($t)) { [void]$titles.Add($t) } }
    # Every card names its group by the group's spelling from here on.
    $Cards = @($Cards | Where-Object { $_ } | ForEach-Object {
            $copy = @{}
            foreach ($k in $_.Keys) { $copy[$k] = $_[$k] }
            if ([string]$copy.Milestone) { $copy.Milestone = [string](& $groupOf ([string]$copy.Milestone)) }
            $copy
        })
    $byId = @{}
    foreach ($c in $Cards) { $byId[[string]$c.Id] = $c }

    $groups = New-Object System.Collections.Generic.List[object]
    foreach ($t in $titles) {
        $found = Select-P20ReleaseOrderFile -Files $MilestoneFiles -Title $t
        $text = [string]$found.Text
        $exists = [bool]$found.Exists
        $created = ''
        if ($exists) { $created = Get-P20CardCreated $text }
        [void]$groups.Add(@{ Title = $t; Text = $text; Exists = $exists; Created = $created })
    }
    $groups.Sort([System.Comparison[object]] {
            param($a, $b)
            if ($a.Exists -ne $b.Exists) { if ($a.Exists) { return -1 } else { return 1 } }
            if ($a.Exists) {
                if (($a.Created -eq '') -ne ($b.Created -eq '')) { if ($a.Created -eq '') { return 1 } else { return -1 } }
                $byDate = [string]::CompareOrdinal($a.Created, $b.Created)
                if ($byDate -ne 0) { return $byDate }
            }
            return [string]::CompareOrdinal($a.Title, $b.Title)
        })

    $orderCards = @($Cards | Where-Object { $_ } | ForEach-Object { @{ Id = [string]$_.Id; Milestone = [string]$_.Milestone; Created = [string]$_.Created } })
    $rows = New-Object System.Collections.Generic.List[object]
    $add = {
        param($c, $rank)
        [void]$rows.Add(@{
                Rank      = $rank
                Id        = [string]$c.Id
                Title     = [string]$c.Title
                Type      = [string]$c.Type
                Milestone = [string]$c.Milestone
                Tags      = @($c.Tags)
                Age       = (Get-P20BacklogAge -Created ([string]$c.Created) -Today $Today)
                Created   = [string]$c.Created
                File      = [string]$c.File
                InPlay    = ([string]$c.Folder -ne $backlogName)
            })
    }
    foreach ($g in $groups) {
        $order = Get-P20MilestoneOrder -Text $g.Text -Title $g.Title -Cards $orderCards
        $ranked = @($order.Ranked)
        for ($i = 0; $i -lt $ranked.Count; $i++) {
            if ($byId.ContainsKey([string]$ranked[$i])) { & $add $byId[[string]$ranked[$i]] ($i + 1) }
        }
        foreach ($id in @($order.Unranked)) {
            if ($byId.ContainsKey([string]$id)) { & $add $byId[[string]$id] $null }
        }
    }
    $loose = New-Object System.Collections.Generic.List[object]
    foreach ($c in $waiting) { if (-not [string]$c.Milestone) { [void]$loose.Add($c) } }
    $loose.Sort([System.Comparison[object]] {
            param($a, $b)
            $ca = [string]$a.Created; $cb = [string]$b.Created
            if (($ca -eq '') -ne ($cb -eq '')) { if ($ca -eq '') { return 1 } else { return -1 } }
            $byDate = [string]::CompareOrdinal($ca, $cb)
            if ($byDate -ne 0) { return $byDate }
            return [string]::CompareOrdinal([string]$a.Id, [string]$b.Id)
        })
    foreach ($c in $loose) { & $add $c $null }

    $fold = { param([string]$v, [bool]$spaces) $v = "$v".ToLowerInvariant(); if ($spaces) { $v = $v -replace '\s+', '' }; $v }
    $out = $rows.ToArray()
    if ($Milestone) {
        $out = @($out | Where-Object { Test-P20SameRelease ([string]$_.Milestone) $Milestone })
    }
    if ($Tag) {
        $want = & $fold $Tag $false
        $out = @($out | Where-Object { @($_.Tags | Where-Object { (& $fold $_ $false) -ceq $want }).Count -gt 0 })
    }
    if ($Type) {
        $want = & $fold $Type $true
        $out = @($out | Where-Object { $_.Type -and (& $fold $_.Type $true) -ceq $want })
    }
    return , $out
}

function Get-P20BacklogWraps {
    <#
      GitHub milestone title -> the release whose order file wraps it (the file's
      # heading), from its **GitHub milestone:** lines (Get-P20ReleaseGitHubMilestones).
      -Files is keyed '<folder>/<name>' as Get-P20BacklogRows takes them; releases/
      is read before the older milestones/, each by name (ordinal), and a milestone
      two files wrap is the first's. A file with no heading wraps nothing.
      agent/core/parsers.py backlog_wraps().
    #>
    param([hashtable]$Files = @{})
    $folders = @(Get-P20ReleaseFolderNames)
    $keys = New-Object System.Collections.Generic.List[string]
    foreach ($k in $Files.Keys) { [void]$keys.Add([string]$k) }
    $keys.Sort([System.Comparison[string]] {
            param($a, $b)
            $fa = [array]::IndexOf($folders, $a.Split('/')[0]); if ($fa -lt 0) { $fa = $folders.Count }
            $fb = [array]::IndexOf($folders, $b.Split('/')[0]); if ($fb -lt 0) { $fb = $folders.Count }
            if ($fa -ne $fb) { return $fa.CompareTo($fb) }
            $na = $a.Substring($a.IndexOf('/') + 1); $nb = $b.Substring($b.IndexOf('/') + 1)
            return [string]::CompareOrdinal($na, $nb)
        })
    $wraps = @{}
    foreach ($k in $keys) {
        $text = [string]$Files[$k]
        $release = Get-P20MilestoneTitle $text
        if (-not $release) { continue }
        foreach ($title in @(Get-P20ReleaseGitHubMilestones $text)) {
            if (-not $wraps.ContainsKey([string]$title)) { $wraps[[string]$title] = $release }
        }
    }
    return $wraps
}

function Get-P20BacklogIssues {
    <#
      The Backlog's tracker half: -Rows (Get-P20BacklogRows) joined to the Space's
      open -Issues (gh issue list rows), and the open issues no card holds. Pure.
      A card holds an issue when its own Link is the issue's address, ignoring case
      and a trailing slash. Each row gains Number and Url (its issue's, else $null and
      ''), Severity (the issue's first label in -Severities, '' for none), Opened
      (the day the issue was opened, else the card's Created), State (the card's)
      and Release: its card's line, else the release that wraps its issue's GitHub
      milestone (Get-P20BacklogWraps), else '' -- FromMilestone when the wrap placed
      it. Each open issue with no card is @{ Number; Title; Url; Severity; Opened;
      Milestone; Release; FromMilestone }, newest first (Opened, then Number,
      descending). A -Tag or -Type filter keeps no such issue (it has neither); a
      -Milestone filter keeps those whose Release it names, ignoring case.
      Returns @{ Rows; Issues }. agent/core/parsers.py backlog_issues(), held to
      it by Tests/fixtures/parsers/backlog-issues.json.
    #>
    param(
        [object[]]$Rows = @(),
        [object[]]$Cards = @(),
        [object[]]$Issues = @(),
        [hashtable]$Files = @{},
        [string[]]$Severities = @(),
        [string]$Milestone = '',
        [string]$Tag = '',
        [string]$Type = ''
    )
    $wraps = Get-P20BacklogWraps -Files $Files
    $key = { param([string]$u) "$u".Trim().TrimEnd('/').ToLowerInvariant() }
    $field = {
        param($o, [string]$name)
        if ($null -eq $o) { return $null }
        if ($o -is [System.Collections.IDictionary]) { if ($o.Contains($name)) { return $o[$name] } else { return $null } }
        $p = $o.PSObject.Properties[$name]
        if ($p) { return $p.Value }
        return $null
    }
    $day = {
        param($issue)
        $v = & $field $issue 'createdAt'
        # PowerShell 7's ConvertFrom-Json hands an ISO instant back as a [datetime]:
        # the day as written is its UTC one, as the agent reads the string's first ten.
        if ($v -is [datetime]) {
            if ($v.Kind -ne [System.DateTimeKind]::Unspecified) { $v = $v.ToUniversalTime() }
            return $v.ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture)
        }
        $m = [regex]::Match([string]$v, '^\d{4}-\d{2}-\d{2}')
        if ($m.Success) { return $m.Value }
        return ''
    }
    $ghMilestone = {
        param($issue)
        $m = & $field $issue 'milestone'
        if ($null -eq $m) { return '' }
        if ($m -is [string]) { return $m }
        return [string](& $field $m 'title')
    }
    $severity = {
        param($issue)
        foreach ($lab in @(& $field $issue 'labels')) {
            if ($null -eq $lab) { continue }
            $name = if ($lab -is [string]) { $lab } else { [string](& $field $lab 'name') }
            if ($Severities -ccontains $name) { return $name }
        }
        return ''
    }

    $open = @($Issues | Where-Object { $_ -and ([string](& $field $_ 'state')).ToUpperInvariant() -in @('', 'OPEN') })
    $byUrl = @{}
    foreach ($i in $open) {
        $u = [string](& $field $i 'url')
        if ($u) { $byUrl[(& $key $u)] = $i }
    }
    $byId = @{}
    $held = @{}
    foreach ($c in @($Cards | Where-Object { $_ })) {
        $byId[[string]$c.Id] = $c
        if ([string]$c.Link) { $held[(& $key ([string]$c.Link))] = $true }
    }

    $outRows = New-Object System.Collections.Generic.List[object]
    foreach ($r in @($Rows | Where-Object { $_ })) {
        $card = $byId[[string]$r.Id]
        $issue = $null
        if ($card -and [string]$card.Link) { $issue = $byUrl[(& $key ([string]$card.Link))] }
        $release = [string]$r.Milestone
        $wrapped = $false
        if (-not $release -and $issue) {
            $t = & $ghMilestone $issue
            if ($wraps.ContainsKey($t)) { $release = [string]$wraps[$t]; $wrapped = $true }
        }
        $row = @{}
        foreach ($k in $r.Keys) { $row[$k] = $r[$k] }
        $row.Number = $null
        $row.Url = ''
        $row.Severity = ''
        $row.Opened = [string]$r.Created
        if ($issue) {
            $row.Number = [int](& $field $issue 'number')
            $row.Url = [string](& $field $issue 'url')
            $row.Severity = & $severity $issue
            $opened = & $day $issue
            if ($opened) { $row.Opened = $opened }
        }
        $row.State = ''
        if ($card) { $row.State = [string]$card.State }
        $row.Release = $release
        $row.FromMilestone = $wrapped
        [void]$outRows.Add($row)
    }

    $outIssues = New-Object System.Collections.Generic.List[object]
    if (-not $Tag -and -not $Type) {
        foreach ($i in $open) {
            if ($held.ContainsKey((& $key ([string](& $field $i 'url'))))) { continue }
            $t = & $ghMilestone $i
            $release = ''
            if ($t -and $wraps.ContainsKey($t)) { $release = [string]$wraps[$t] }
            if ($Milestone -and $release.ToLowerInvariant() -cne $Milestone.ToLowerInvariant()) { continue }
            [void]$outIssues.Add(@{
                    Number        = [int](& $field $i 'number')
                    Title         = [string](& $field $i 'title')
                    Url           = [string](& $field $i 'url')
                    Severity      = & $severity $i
                    Opened        = & $day $i
                    Milestone     = $t
                    Release       = $release
                    FromMilestone = [bool]$release
                })
        }
    }
    $outIssues.Sort([System.Comparison[object]] {
            param($a, $b)
            $byDay = [string]::CompareOrdinal([string]$b.Opened, [string]$a.Opened)
            if ($byDay -ne 0) { return $byDay }
            return ([int]$b.Number).CompareTo([int]$a.Number)
        })
    return @{ Rows = $outRows.ToArray(); Issues = $outIssues.ToArray() }
}

function Get-P20BacklogCarryInto {
    <#
      The release a carry puts cards into, or '' where none is: the lowest ordinary plan in
      progress (Select-P20CarryPlan, never a plan marked `**Maintenance:** yes`), when a card in backlog/ names a passed plan (Test-P20PlanPassed: a release tag of its own
      major at or above it; a plan marked `**Maintenance:** yes`, one on its own major.minor
      line), which is what Get-P20BacklogCarried carries. -Cards are the Space's open
      cards (ConvertTo-P20BacklogCard), -CardPlans the @{ release; state } rows that decide
      the release in progress, -Tags ConvertFrom-P20TagRefs's or $null. Get-P20BacklogRows
      takes it as -Into. A row whose release came from a wrapped GitHub milestone has no
      line of its own and is not carried, so only a card's line counts. agent/core/parsers.py
      release_carry_into() is the same rule.
    #>
    param([object[]]$Cards = @(), [hashtable]$Files = @{}, [object[]]$CardPlans = @(), $Tags = $null)
    if ($null -eq $Tags) { return '' }
    $sorted = @(@($Tags) | Where-Object { $_ -and $null -ne $_.version } | Sort-Object -Property @{ Expression = { $_.version }; Descending = $true })
    if ($sorted.Count -eq 0) { return '' }
    $next = Select-P20CarryPlan -Cards @($CardPlans | Where-Object { $_ }) -Files $Files -Tags $sorted
    if (-not $next) { return '' }
    $backlogName = [string](Get-P20Consts).folders.backlog
    foreach ($c in @($Cards | Where-Object { $_ -and [string]$_.Folder -eq $backlogName })) {
        $v = Get-P20ReleaseVersion ([string]$c.Milestone)
        if ($null -ne $v -and (Test-P20PlanPassed -Title ([string]$c.Milestone) -Files $Files -Tags $sorted)) { return [string]$next }
    }
    return ''
}

function Get-P20BacklogCarried {
    <#
      The Backlog's rows with the cards a release tag was cut without carried into
      the release in progress, as the Releases read carries them (Invoke-P20ReleasePlan's
      CARRIED step). Pure. -Rows are Get-P20BacklogIssues' joined rows, each card open
      (current/ or backlog/); -Files the order files; -CardPlans every card's @{ release; state },
      archive/ included (Get-P20BacklogPlanCards: state 'shipped' for a card a release tag
      already holds, whose line then names no plan, as Releases drops it); -Tags ConvertFrom-P20TagRefs's, or $null
      where the clone's tags are not known (nothing is carried then). A row whose own
      release line names a passed plan (Test-P20PlanPassed: a release tag of its own
      major at or above it, tagged itself or not) gets Release = the lowest ordinary plan in progress (Select-P20CarryPlan), Rank $null,
      CarriedFrom the plan its line names and CarriedLine that plan in the words of
      consts.json rituals.releaseCarried; every row carries both keys, '' for none. A row
      whose release came from a wrapped GitHub milestone (FromMilestone) has no line of
      its own and stays. With no tag, or no release in progress, every row stays. The
      carried are a block, the oldest plan first and then by file name, set after the
      release in progress's ranked rows, first among its unranked ones (else where its own
      rows begin, else where the first of them was).
      agent/core/parsers.py release_plan_carried() is the same rule, and
      Tests/fixtures/parsers/backlog-carry.json holds the two to one table.
    #>
    param([object[]]$Rows = @(), [hashtable]$Files = @{}, [object[]]$CardPlans = @(), $Tags = $null)
    $sorted = @()
    $next = ''
    if ($null -ne $Tags) {
        $sorted = @(@($Tags) | Where-Object { $_ -and $null -ne $_.version } | Sort-Object -Property @{ Expression = { $_.version }; Descending = $true })
        $next = Select-P20CarryPlan -Cards @($CardPlans | Where-Object { $_ }) -Files $Files -Tags $sorted
    }
    $kept = New-Object System.Collections.Generic.List[object]
    $carried = New-Object System.Collections.Generic.List[object]
    $at = -1
    foreach ($r in @($Rows | Where-Object { $_ })) {
        $row = @{}
        foreach ($k in $r.Keys) { $row[$k] = $r[$k] }
        $row.CarriedFrom = ''
        $row.CarriedLine = ''
        $v = Get-P20ReleaseVersion ([string]$r.Release)
        if ($sorted.Count -eq 0 -or -not $next -or [bool]$r.FromMilestone -or $null -eq $v -or -not (Test-P20PlanPassed -Title ([string]$r.Release) -Files $Files -Tags $sorted)) {
            [void]$kept.Add($row)
            continue
        }
        if ($at -lt 0) { $at = $kept.Count }
        $row.CarriedFrom = [string]$r.Release
        $row.CarriedLine = Format-P20ReleasesWord 'carried' @{ tag = [string]$r.Release }
        $row.Release = $next
        $row.Rank = $null
        [void]$carried.Add(@{ Version = $v; File = [string]$r.File; Index = $carried.Count; Row = $row })
    }
    if ($carried.Count -eq 0) { return , $kept.ToArray() }
    $first = -1
    $afterRanked = -1
    for ($i = 0; $i -lt $kept.Count; $i++) {
        if ($null -eq (Get-P20ReleaseVersion ([string]$kept[$i].Release)) -or (Get-P20ReleaseVersion ([string]$kept[$i].Release)) -ne (Get-P20ReleaseVersion $next)) { continue }
        if ($first -lt 0) { $first = $i }
        if ($null -ne $kept[$i].Rank -and -not [bool]$kept[$i].FromMilestone) { $afterRanked = $i + 1 }
    }
    if ($afterRanked -ge 0) { $at = $afterRanked } elseif ($first -ge 0) { $at = $first }
    $carried.Sort([System.Comparison[object]] {
            param($a, $b)
            $byVersion = $a.Version.CompareTo($b.Version)
            if ($byVersion -ne 0) { return $byVersion }
            $byFile = [string]::CompareOrdinal($a.File, $b.File)
            if ($byFile -ne 0) { return $byFile }
            return $a.Index.CompareTo($b.Index)
        })
    $out = New-Object System.Collections.Generic.List[object]
    for ($i = 0; $i -lt $at; $i++) { [void]$out.Add($kept[$i]) }
    foreach ($c in $carried) { [void]$out.Add($c.Row) }
    for ($i = $at; $i -lt $kept.Count; $i++) { [void]$out.Add($kept[$i]) }
    return , $out.ToArray()
}

function Get-P20BacklogRead {
    <#
      The Backlog as the verb reads it, pure: Get-P20BacklogRows, joined to the open
      -Issues (Get-P20BacklogIssues), the cards a tag was cut without carried
      (Get-P20BacklogCarried), then the -Milestone filter on the group a row ends in --
      the release it was carried into, else its card's line. -Tag and -Type filter the
      rows first. Returns @{ Rows; Issues }. agent/ado/backlog.py backlog_for() is the
      same read.
    #>
    param(
        [object[]]$Cards = @(),
        [hashtable]$Files = @{},
        [string]$Today = '',
        [object[]]$Issues = @(),
        [string[]]$Severities = @(),
        [object[]]$CardPlans = @(),
        $Tags = $null,
        [string]$Milestone = '',
        [string]$Tag = '',
        [string]$Type = ''
    )
    $into = Get-P20BacklogCarryInto -Cards $Cards -Files $Files -CardPlans $CardPlans -Tags $Tags
    $rows = Get-P20BacklogRows -Cards $Cards -MilestoneFiles $Files -Today $Today -Tag $Tag -Type $Type -Into $into
    $joined = Get-P20BacklogIssues -Rows $rows -Cards $Cards -Issues $Issues -Files $Files -Severities $Severities -Milestone $Milestone -Tag $Tag -Type $Type
    # Not wrapped in @(): the carry returns its array whole, an empty one included.
    $out = Get-P20BacklogCarried -Rows $joined.Rows -Files $Files -CardPlans $CardPlans -Tags $Tags
    if ($Milestone) {
        $out = @($out | Where-Object {
                $group = [string]$_.Milestone
                if ($_.CarriedFrom) { $group = [string]$_.Release }
                Test-P20SameRelease $group $Milestone
            })
    }
    return @{ Rows = $out; Issues = $joined.Issues }
}

function ConvertTo-P20BacklogJsonRow {
    # A joined row in the agent's own keys and order (agent/ado/backlog.py BacklogRow),
    # so Backlog -AsJson and GET /api/backlog print one shape.
    param($Row)
    return [ordered]@{
        rank           = $Row.Rank
        id             = [string]$Row.Id
        title          = [string]$Row.Title
        type           = [string]$Row.Type
        milestone      = [string]$Row.Milestone
        tags           = @($Row.Tags)
        age            = $Row.Age
        created        = [string]$Row.Created
        file           = [string]$Row.File
        in_play        = [bool]$Row.InPlay
        number         = $Row.Number
        url            = [string]$Row.Url
        severity       = [string]$Row.Severity
        opened         = [string]$Row.Opened
        state          = [string]$Row.State
        release        = [string]$Row.Release
        from_milestone = [bool]$Row.FromMilestone
        carried_from   = [string]$Row.CarriedFrom
        carried_line   = [string]$Row.CarriedLine
    }
}

function ConvertTo-P20BacklogJsonIssue {
    # An open issue no card holds, in the agent's keys and order (BacklogIssue).
    param($Issue)
    return [ordered]@{
        number         = [int]$Issue.Number
        title          = [string]$Issue.Title
        url            = [string]$Issue.Url
        severity       = [string]$Issue.Severity
        opened         = [string]$Issue.Opened
        milestone      = [string]$Issue.Milestone
        release        = [string]$Issue.Release
        from_milestone = [bool]$Issue.FromMilestone
    }
}

function Get-P20BacklogClone {
    <#
      The root of the Space's clone on this machine, or '' where there is none to read: a
      Space that does not name one GitHub repository, or no clone. Local git reads, none
      fetching, as the Releases verb finds its clone (Resolve-P20SpaceCheckout). The agent's
      _release_clone is the same read. -Space is Resolve-P20RitualSpace's.
    #>
    param($Space, [string]$CliPrefix = '')
    if ((Resolve-P20Tracker -OrgUrl ([string]$Space.org)) -ne 'github') { return '' }
    $target = Resolve-P20TrackerRepo -OrgUrl ([string]$Space.org) -Projects $Space.projects -CliPrefix $CliPrefix
    if (-not $target.Repo) { return '' }
    $slug = [string]$Space.slug
    $checkout = Resolve-P20SpaceCheckout -OrgUrl ([string]$Space.org) -Projects $Space.projects `
        -Configured (Get-P20ConfiguredCheckout -Slug $slug) -ConfiguredKey (Get-P20SpaceCheckoutKey -Slug $slug) `
        -Candidates (Get-P20SpaceCheckoutCandidates)
    if (-not $checkout.Root) { return '' }
    return [string]$checkout.Root
}

function Read-P20BacklogTags {
    <#
      The local release tags of the clone at -Root (Get-P20BacklogClone), as
      ConvertFrom-P20TagRefs gives them, or $null where there is none to read: no clone, or
      a read that fails. One local git read, nothing fetched. The agent's _release_tags_at
      is the same read.
    #>
    param([string]$Root = '')
    if (-not $Root) { return $null }
    $read = Invoke-P20TrackerRead 'git' @('-C', $Root, 'for-each-ref', '--format=%(refname:strip=2)%09%(creatordate:short)', 'refs/tags')
    if ($read.Code -ne 0) { return $null }
    return , @(ConvertFrom-P20TagRefs -Lines @($read.Out))
}

function Get-P20BacklogShipRead {
    <#
      Get-P20BacklogPlanCards's rows and the sentence for what could not be read:
      @{ cards; reason }, the reason "" when every range and hash read answered
      (Format-P20ReleaseReadReason), the agent's releases_reason. See Get-P20BacklogPlanCards.
    #>
    param([object[]]$Plans = @(), [string]$Root = '', $Tags = $null)
    $out = @()
    $asked = @()
    foreach ($p in @($Plans | Where-Object { $_ })) { $asked += @($p.squash) + @($p.bullets) }
    $asked = @($asked | Where-Object { $_ })
    $firstIn = @{}
    $known = @{}
    $status = New-P20ReleaseReadStatus
    if ($Root -and $null -ne $Tags -and @($Tags).Count -gt 0 -and $asked.Count -gt 0) {
        $firstIn = Read-P20ReleaseFirstIn -Root $Root -Tags $Tags -Status $status
        $known = Find-P20RepoHashes -Root $Root -Hashes $asked -Status $status
    }
    foreach ($p in @($Plans | Where-Object { $_ })) {
        $state = ''
        if ($known.Count -gt 0) {
            $pick = Get-P20CardRelease -Squash @($p.squash) -Bullets @($p.bullets) -Known $known -FirstIn $firstIn -Tags $Tags
            if ([string]$pick.tag) { $state = [string](Get-P20Consts).rituals.releaseCardShipped }
        }
        $out += , @{ release = [string]$p.release; file = [string]$p.file; state = $state }
    }
    return @{ cards = $out; reason = (Format-P20ReleaseReadReason -Status $status) }
}

function Get-P20BacklogPlanCards {
    <#
      The cards' @{ release; state } rows, as the plan rule reads them. -Plans are
      Read-P20SpaceBacklog's CardPlans, @{ release; squash; bullets }; -Root the clone
      (Get-P20BacklogClone); -Tags Read-P20BacklogTags's. A card whose commits a release tag
      holds is state 'shipped', by the Releases read's own helpers (Read-P20ReleaseFirstIn,
      Find-P20RepoHashes, Get-P20CardRelease): the squash bullets the clone has, else the
      other bullets it has, every one of them in a release. Any other card is state ''.
      Local git reads, none fetching: one rev-list a release, and one per hundred hashes.
      With no clone, no tag, or no hash, nothing is shipped.
      agent/ado/backlog.py _with_state is the same read.
    #>
    param([object[]]$Plans = @(), [string]$Root = '', $Tags = $null)
    return (Get-P20BacklogShipRead -Plans $Plans -Root $Root -Tags $Tags).cards
}

function Read-P20SpaceBacklog {
    <#
      The rows for a Space, read from disk: current/ and backlog/ as cards (through
      Read-CardText, so a BOM-less UTF-8 card reads right on 5.1), releases/ and the
      older milestones/ as files (Read-P20ReleaseOrderFiles). Read-only. -Parts
      returns @{ Rows; Cards; Files; CardPlans } -- what Get-P20BacklogIssues joins, and
      every card's release line with the hashes of its commit bullets (current/ and
      archive/ only, as Releases reads them: backlog/ has no commit) -- rather than the
      rows alone.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$SpaceDir,
        [Parameter(Mandatory = $true)][string]$Today,
        $WorkItemTypes = $null,
        [string]$Milestone = '',
        [string]$Tag = '',
        [string]$Type = '',
        [switch]$Parts
    )
    $c = Get-P20Consts
    if ($null -eq $WorkItemTypes) { $WorkItemTypes = Get-P20WorkItemTypes -Config $global:P20Config }
    $pattern = Get-P20CardIdPattern -WorkItemTypes $WorkItemTypes
    $typeNames = @($WorkItemTypes.Keys | ForEach-Object { [string]$_ })
    $cards = @()
    $plans = @()
    # The hub's link rule (Scripts/Resolve-HubLink.ps1), as the agent's backlog
    # route lists: a folder or a card that is a link leading out of the hub is
    # named and not read.
    $hubRoot = Get-P20HubLinkRoot
    foreach ($name in @([string]$c.folders.current, [string]$c.folders.backlog)) {
        $dir = Join-Path $SpaceDir $name
        if (-not (Test-Path -LiteralPath $dir)) { continue }
        foreach ($f in @((Get-P20HubFiles -Folder $dir -Root $hubRoot).Files | Where-Object { Test-P20CardFileName -Name $_.Name -Pattern $pattern } | Sort-Object Name)) {
            $text = Read-CardText -Path $f.FullName
            $card = ConvertTo-P20BacklogCard -Name $f.Name -Folder $name -Content $text -TypeNames $typeNames -Pattern $pattern
            if ($card) {
                $cards += $card
                $plan = @{ release = [string]$card.Milestone; file = [string]$f.Name; squash = @(); bullets = @() }
                if ($name -ne [string]$c.folders.backlog) {
                    $plan.squash = @(Get-P20CardSquashHashes -Content $text)
                    $plan.bullets = @(Get-P20CardBulletHashes -Content $text)
                }
                $plans += , $plan
            }
        }
    }
    $files = Read-P20ReleaseOrderFiles -SpaceDir $SpaceDir
    $rows = Get-P20BacklogRows -Cards $cards -MilestoneFiles $files -Today $Today -Milestone $Milestone -Tag $Tag -Type $Type
    if ($Parts) {
        # Every card's release line, archive/ too, as Releases reads them: what the carry's plan rule reads.
        $archiveDir = Join-Path $SpaceDir ([string]$c.folders.archive)
        if (Test-Path -LiteralPath $archiveDir) {
            foreach ($f in @((Get-P20HubFiles -Folder $archiveDir -Root $hubRoot).Files | Where-Object { Test-P20CardFileName -Name $_.Name -Pattern $pattern } | Sort-Object Name)) {
                $text = Read-CardText -Path $f.FullName
                $card = ConvertTo-P20BacklogCard -Name $f.Name -Folder ([string]$c.folders.archive) -Content $text -TypeNames $typeNames -Pattern $pattern
                if ($card) {
                    $plans += , @{ release = [string]$card.Milestone; file = [string]$f.Name; squash = @(Get-P20CardSquashHashes -Content $text); bullets = @(Get-P20CardBulletHashes -Content $text) }
                }
            }
        }
        return @{ Rows = $rows; Cards = $cards; Files = $files; CardPlans = $plans }
    }
    return , $rows
}
