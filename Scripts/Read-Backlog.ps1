<#
.SYNOPSIS
    The Backlog's rows: the one reader in the CLI's half. Dot-source it.
.DESCRIPTION
    Not a command -- no alias, no menu row, no help entry of its own. The verb is
    Backlog (Scripts/Get-Backlog.ps1); this is the rule it prints.

    A milestone is a group when a card in the Space's backlog/ names it, and every
    member of a group is a row in its place -- a card in current/ too, marked InPlay
    -- so the ranks read 1, 2, 3. A card in play with no milestone, or in a milestone
    with no waiting card, is no row. Groups go milestone by milestone: milestones with a file -- releases/<slug>.md, else the older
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

function Get-P20BacklogRows {
    <#
      The rows. -Cards are the Space's open cards (ConvertTo-P20BacklogCard, from
      current/ and backlog/); -MilestoneFiles maps an order file's '<folder>/<name>',
      in releases/ or the older milestones/, to its text, and Select-P20ReleaseOrderFile
      picks a title's; -Today is yyyy-MM-dd. Returns @{ Rank; Id; Title; Type; Milestone; Tags;
      Age; Created; File; InPlay } in order, Rank and Age $null when there is none.
    #>
    param(
        [object[]]$Cards = @(),
        [hashtable]$MilestoneFiles = @{},
        [Parameter(Mandatory = $true)][string]$Today,
        [string]$Milestone = '',
        [string]$Tag = '',
        [string]$Type = ''
    )
    $backlogName = [string](Get-P20Consts).folders.backlog
    $waiting = @($Cards | Where-Object { $_ -and [string]$_.Folder -eq $backlogName })
    # Every open card by id: a group's rows are its members, in play or waiting.
    $byId = @{}
    foreach ($c in @($Cards | Where-Object { $_ })) { $byId[[string]$c.Id] = $c }
    $titles = New-Object System.Collections.Generic.List[string]
    foreach ($c in $waiting) {
        $t = [string]$c.Milestone
        if ($t -and -not $titles.Contains($t)) { [void]$titles.Add($t) }
    }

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
        $want = & $fold $Milestone $false
        $out = @($out | Where-Object { (& $fold $_.Milestone $false) -ceq $want })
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

function Read-P20SpaceBacklog {
    <#
      The rows for a Space, read from disk: current/ and backlog/ as cards (through
      Read-CardText, so a BOM-less UTF-8 card reads right on 5.1), releases/ and the
      older milestones/ as files (Read-P20ReleaseOrderFiles). Read-only. -Parts
      returns @{ Rows; Cards; Files } -- what Get-P20BacklogIssues joins -- rather
      than the rows alone.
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
    # The hub's link rule (Scripts/Resolve-HubLink.ps1), as the agent's backlog
    # route lists: a folder or a card that is a link leading out of the hub is
    # named and not read.
    $hubRoot = Get-P20HubLinkRoot
    foreach ($name in @([string]$c.folders.current, [string]$c.folders.backlog)) {
        $dir = Join-Path $SpaceDir $name
        if (-not (Test-Path -LiteralPath $dir)) { continue }
        foreach ($f in @((Get-P20HubFiles -Folder $dir -Root $hubRoot -Filter '*.md').Files | Sort-Object Name)) {
            $card = ConvertTo-P20BacklogCard -Name $f.Name -Folder $name -Content (Read-CardText -Path $f.FullName) -TypeNames $typeNames -Pattern $pattern
            if ($card) { $cards += $card }
        }
    }
    $files = Read-P20ReleaseOrderFiles -SpaceDir $SpaceDir
    $rows = Get-P20BacklogRows -Cards $cards -MilestoneFiles $files -Today $Today -Milestone $Milestone -Tag $Tag -Type $Type
    if ($Parts) { return @{ Rows = $rows; Cards = $cards; Files = $files } }
    return , $rows
}
