<#
.SYNOPSIS
    A milestone's order: the one reader, and the line edits its one writer makes.
    Dot-source it.
.DESCRIPTION
    Not a command -- no alias, no menu row, no help entry of its own.

    A release's MEMBERSHIP is on each card, its release line (Get-P20CardReleaseLine:
    **Release:**, else the older **Milestone:**). Its ORDER is one small file per
    release, `<Space>/releases/<slug>.md` (consts.json folders.releases;
    docs/hub/milestones.md) -- or, in a hub written before the folder had that
    name, `<Space>/milestones/<slug>.md` (folders.milestones), read forever and never
    moved. Select-P20ReleaseOrderFile is the one rule for which file is a title's:
    releases/ first, then milestones/, and only a file whose heading names the
    title; agent/core/parsers.py release_order_file() is the same rule, and
    Tests/fixtures/parsers/card-release.json holds the two to one table.

        # M2 -- 1.2.0
        **Theme:** (not set)
        **Created:** YYYY-MM-DD

        ## Order

        - K7M2
        - 141 a note a person may keep after the id

    The line order IS the rank. Anything outside `## Order` is free text and is
    never rewritten.

    The reader, Get-P20MilestoneOrder, is a pure function over the file's text and
    the Space's open cards. The ranked list is the file's ids that a card carrying
    that release on its release line still answers, in file order; then the members the
    file does not list, by **Created:** oldest first (unranked, never dropped). An
    id with no card, or whose card names another milestone, is skipped and counted
    as stale -- a reader never deletes it. agent/core/parsers.py milestone_order()
    is the same rule, and Tests/fixtures/parsers/milestone-order.json holds the two
    to one table.

    Edit-P20MilestoneOrderText is the text edit Plan makes -- add an id, remove
    it, move it. Plan (Scripts/Plan-Card.ps1) is the only caller: it is the one
    writer of a milestone's order.

.NOTES
    PowerShell 5.1 compatible (ASCII dashes only).
#>

if (-not (Get-Command Get-P20Consts -ErrorAction SilentlyContinue)) {
    . (Join-Path $PSScriptRoot 'Get-Consts.ps1')
}
if (-not (Get-Command Get-P20CardMilestone -ErrorAction SilentlyContinue)) {
    . (Join-Path $PSScriptRoot 'Get-PromptFileStatus.ps1')
}
if (-not (Get-Command Get-P20CardId -ErrorAction SilentlyContinue)) {
    . (Join-Path $PSScriptRoot 'Resolve-CardName.ps1')
}
# The hub's link rule (Scripts/Resolve-HubLink.ps1): the open cards and the milestone files are
# listed as the board lists them, so one that is a link leading out of the hub is not read. Quiet --
# Triage and Standup (-AsJson) read this, and Backlog is the verb that names such a link.
if (-not (Test-Path Function:\Get-P20HubFiles)) { . (Join-Path $PSScriptRoot 'Resolve-HubLink.ps1') }

function ConvertTo-P20MilestoneSlug {
    # The title slugged the way a card's slug is: lowercased, every run of anything
    # but a-z and 0-9 one hyphen, trimmed, at most 60 characters. 'M2 -- 1.2.0' is
    # 'm2-1-2-0'. agent/core/parsers.py milestone_slug(); the same table.
    param([AllowEmptyString()][AllowNull()][string]$Title)
    $slug = ("$Title".ToLowerInvariant() -replace '[^a-z0-9]+', '-').Trim('-')
    if ($slug.Length -gt 60) { $slug = $slug.Substring(0, 60).TrimEnd('-') }
    return $slug
}

function Split-P20MilestoneOrderLines {
    # The file as lines (LF and CRLF both read), the index of its `## Order` heading
    # (-1 for none), the end of that section (exclusive), and its bullets in file
    # order: @{ Index; Id }. A bullet's id is its first word.
    param([AllowEmptyString()][AllowNull()][string]$Text)
    $lines = New-Object System.Collections.Generic.List[string]
    if ("$Text" -ne '') {
        foreach ($l in ("$Text" -replace "`r`n", "`n").Split("`n")) { [void]$lines.Add($l) }
    }
    $start = -1
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match '^##[ \t]+Order[ \t]*$') { $start = $i; break }
    }
    $end = $lines.Count
    $bullets = @()
    if ($start -ge 0) {
        for ($i = $start + 1; $i -lt $lines.Count; $i++) {
            if ($lines[$i] -match '^#{1,6}[ \t]') { $end = $i; break }
            $m = [regex]::Match($lines[$i], '^[ \t]*[-*+][ \t]+(\S+)')
            if ($m.Success) { $bullets += @{ Index = $i; Id = $m.Groups[1].Value } }
        }
    }
    return @{ Lines = $lines; Start = $start; End = $end; Bullets = $bullets }
}

function Get-P20MilestoneOrderIds {
    # The ids in a milestone file's `## Order`, in file order, each once.
    param([AllowEmptyString()][AllowNull()][string]$Text)
    $seen = @{}
    $ids = @()
    foreach ($b in (Split-P20MilestoneOrderLines $Text).Bullets) {
        if ($seen.ContainsKey($b.Id)) { continue }
        $seen[$b.Id] = $true
        $ids += $b.Id
    }
    return , $ids
}

function Get-P20MilestoneTitle {
    # The title a milestone file names: its first `# ` heading, trimmed; '' for none.
    param([AllowEmptyString()][AllowNull()][string]$Text)
    $m = [regex]::Match("$Text", '(?m)^#[ \t]+([^\r\n]*?)[ \t]*\r?$')
    if ($m.Success) { return $m.Groups[1].Value }
    return ''
}

function Test-P20OrderMember {
    <#
      Whether a card's release line makes it a member of a title's order: the same text,
      case and all, or -- for a release tag -- the same version (1.9.0 and v1.9.0 are one
      plan). Mirror: _order_member in agent/core/parsers.py. The version rule is
      Get-P20ReleaseVersion (Read-Releases.ps1), which every caller loads.
    #>
    param([AllowEmptyString()][string]$Line, [AllowEmptyString()][string]$Title)
    if ($Title -eq '') { return $false }
    if ($Line -ceq $Title) { return $true }
    if (-not (Test-Path Function:\Get-P20ReleaseVersion)) { return $false }
    $a = Get-P20ReleaseVersion $Line
    $b = Get-P20ReleaseVersion $Title
    return ($null -ne $a -and $null -ne $b -and $a -eq $b)
}

function Get-P20MilestoneOrder {
    <#
      The one reader. -Text is the milestone file ('' when there is none), -Title
      the milestone, -Cards the Space's open cards as @{ Id; Milestone; Created }.
      Returns @{ Ranked; Unranked; Stale }: the ranked ids in file order, the
      unranked members by Created (oldest first, a card with no date last, ties by
      id, ordinal), and how many of the file's ids answered no member.
    #>
    param(
        [AllowEmptyString()][AllowNull()][string]$Text,
        [AllowEmptyString()][string]$Title,
        [object[]]$Cards = @()
    )
    $members = @{}
    foreach ($card in @($Cards)) {
        if (-not $card) { continue }
        if (Test-P20OrderMember ([string]$card.Milestone) $Title) { $members[[string]$card.Id] = $card }
    }
    $ranked = @()
    $stale = 0
    $placed = @{}
    foreach ($id in (Get-P20MilestoneOrderIds $Text)) {
        if ($members.ContainsKey($id)) { $ranked += $id; $placed[$id] = $true }
        else { $stale++ }
    }
    $rest = New-Object System.Collections.Generic.List[object]
    foreach ($id in $members.Keys) {
        if (-not $placed.ContainsKey($id)) { [void]$rest.Add($members[$id]) }
    }
    $rest.Sort([System.Comparison[object]] {
            param($a, $b)
            $ca = [string]$a.Created; $cb = [string]$b.Created
            if (($ca -eq '') -ne ($cb -eq '')) { if ($ca -eq '') { return 1 } else { return -1 } }
            $byDate = [string]::CompareOrdinal($ca, $cb)
            if ($byDate -ne 0) { return $byDate }
            return [string]::CompareOrdinal([string]$a.Id, [string]$b.Id)
        })
    $unranked = @($rest | ForEach-Object { [string]$_.Id })
    return @{ Ranked = $ranked; Unranked = $unranked; Stale = $stale }
}

function Get-P20ReleaseFolderNames {
    # The folders a Space's release orders are read from, in the order a title's
    # file is looked for: releases/, then the older milestones/. agent/core/consts.py
    # release_folders().
    $c = Get-P20Consts
    return @([string]$c.folders.releases, [string]$c.folders.milestones)
}

function Select-P20ReleaseOrderFile {
    <#
      Which order file is a release's -- the one rule, a pure function. -Files maps
      '<folder>/<name>' (a folder of Get-P20ReleaseFolderNames) to the file's text.
      The title's file is <slug>.md in releases/, else in milestones/, and only when
      its # heading names the title exactly, so a title with a file in both reads
      the one in releases/. Returns @{ Key; Text; Exists; Other; OtherKey }: with no
      file naming the title, Key is where a new one goes (releases/<slug>.md), and
      Other the heading of the first file at the slug that names another title
      (OtherKey its key; Other is empty when that file has no # heading at all), which Plan
      refuses to write beside. A title with no slug
      has no Key. agent/core/parsers.py release_order_file(); the same table.
    #>
    param([hashtable]$Files = @{}, [AllowEmptyString()][string]$Title)
    $slug = ConvertTo-P20MilestoneSlug $Title
    if (-not $slug) { return @{ Key = ''; Text = ''; Exists = $false; Other = ''; OtherKey = '' } }
    $names = Get-P20ReleaseFolderNames
    foreach ($folder in $names) {
        $key = "$folder/$slug.md"
        if ($Files.ContainsKey($key) -and (Get-P20MilestoneTitle ([string]$Files[$key])) -ceq $Title) {
            return @{ Key = $key; Text = [string]$Files[$key]; Exists = $true; Other = ''; OtherKey = '' }
        }
    }
    $other = ''
    $otherKey = ''
    foreach ($folder in $names) {
        $key = "$folder/$slug.md"
        if ($Files.ContainsKey($key)) { $other = Get-P20MilestoneTitle ([string]$Files[$key]); $otherKey = $key; break }
    }
    return @{ Key = "$($names[0])/$slug.md"; Text = ''; Exists = $false; Other = $other; OtherKey = $otherKey }
}

function Get-P20ReleaseFileKeys {
    <#
      The order files' keys in the one order any pick among them is made in: releases/
      before the older milestones/ (Get-P20ReleaseFolderNames), then by file name,
      ordinal -- an explicit sort, never Sort-Object, which is culture-aware.
      Mirror: release_file_keys in agent/core/parsers.py.
    #>
    param([hashtable]$Files = @{})
    $folders = @(Get-P20ReleaseFolderNames)
    $keys = New-Object System.Collections.Generic.List[string]
    foreach ($k in @($Files.Keys)) { [void]$keys.Add([string]$k) }
    $keys.Sort([System.Comparison[string]] {
            param($a, $b)
            $fa = [array]::IndexOf($folders, $a.Split('/')[0]); if ($fa -lt 0) { $fa = $folders.Count }
            $fb = [array]::IndexOf($folders, $b.Split('/')[0]); if ($fb -lt 0) { $fb = $folders.Count }
            if ($fa -ne $fb) { return $fa.CompareTo($fb) }
            $ia = $a.IndexOf('/'); $ib = $b.IndexOf('/')
            return [string]::CompareOrdinal($a.Substring($ia + 1), $b.Substring($ib + 1))
        })
    return $keys.ToArray()
}

function Read-P20ReleaseOrderFiles {
    <#
      A Space's order files from disk, for Select-P20ReleaseOrderFile: every *.md in
      releases/ and milestones/ the hub's link rule takes (Get-P20HubFiles), keyed
      '<folder>/<name>', read as UTF-8 (a BOM, if any, dropped). -Quiet
      names no link: the standup and triage read this through their -AsJson.
    #>
    param([Parameter(Mandatory = $true)][string]$SpaceDir, [switch]$Quiet)
    $files = @{}
    foreach ($name in (Get-P20ReleaseFolderNames)) {
        $folder = Join-Path $SpaceDir $name
        if (-not (Test-Path -LiteralPath $folder)) { continue }
        foreach ($f in @((Get-P20HubFiles -Folder $folder -Root (Get-P20HubLinkRoot) -Filter '*.md' -Quiet:$Quiet).Files | Sort-Object Name)) {
            $files["$name/$($f.Name)"] = [System.IO.File]::ReadAllText($f.FullName, [System.Text.Encoding]::UTF8)
        }
    }
    return $files
}

function Get-P20ReleaseOrderCandidates {
    <#
      The order files a title could have, read straight from their paths -- the
      title's <slug>.md in releases/ and in milestones/, each only if it is there --
      keyed as Select-P20ReleaseOrderFile wants them. Plan's own read: it writes the
      file it resolves to, so it reads exactly the two it could write.
    #>
    param([Parameter(Mandatory = $true)][string]$SpaceDir, [AllowEmptyString()][string]$Title)
    $files = @{}
    $slug = ConvertTo-P20MilestoneSlug $Title
    if (-not $slug) { return $files }
    foreach ($name in (Get-P20ReleaseFolderNames)) {
        $path = Join-Path (Join-Path $SpaceDir $name) "$slug.md"
        if (Test-Path -LiteralPath $path -PathType Leaf) { $files["$name/$slug.md"] = [System.IO.File]::ReadAllText($path) }
    }
    # A release tag is its version: the files of the same version in the other spelling too
    # (1.9.0 reads releases/v1-9-0.md), for Select-P20PlanOrderFile to pick among.
    if ((Test-Path Function:\Get-P20ReleaseVersion) -and $null -ne (Get-P20ReleaseVersion $Title)) {
        foreach ($name in (Get-P20ReleaseFolderNames)) {
            $dir = Join-Path $SpaceDir $name
            if (-not (Test-Path -LiteralPath $dir -PathType Container)) { continue }
            foreach ($f in @((Get-P20HubFiles -Folder $dir -Root (Get-P20HubLinkRoot) -Filter '*.md' -Quiet).Files)) {
                $heading = Get-P20MilestoneTitle ([System.IO.File]::ReadAllText($f.FullName))
                $hv = Get-P20ReleaseVersion $heading
                if ($null -ne $hv -and $hv -eq (Get-P20ReleaseVersion $Title)) { $files["$name/$($f.Name)"] = [System.IO.File]::ReadAllText($f.FullName) }
            }
        }
    }
    return $files
}

function Get-P20SpaceOpenCards {
    # The Space's open cards -- current/ and backlog/ -- as @{ Id; Milestone; Created; Name }.
    param(
        [Parameter(Mandatory = $true)][string]$SpaceDir,
        $WorkItemTypes = $null
    )
    $c = Get-P20Consts
    # The house prefixes (Task, US-, Feat-) from config, else the shipped ones.
    if ($null -eq $WorkItemTypes) { $WorkItemTypes = Get-P20WorkItemTypes -Config $global:P20Config }
    $pattern = Get-P20CardIdPattern -WorkItemTypes $WorkItemTypes
    $cards = @()
    foreach ($name in @([string]$c.folders.current, [string]$c.folders.backlog)) {
        $dir = Join-Path $SpaceDir $name
        if (-not (Test-Path -LiteralPath $dir)) { continue }
        foreach ($f in @((Get-P20HubFiles -Folder $dir -Root (Get-P20HubLinkRoot) -Quiet).Files)) {
            if (-not (Test-P20CardFileName -Name $f.Name -Pattern $pattern)) { continue }
            $id = Get-P20CardId -Name $f.Name -Pattern $pattern
            $text = [System.IO.File]::ReadAllText($f.FullName)
            $created = ''
            $cm = [regex]::Match((Get-P20CardLineValue -Content $text -Stamp ([string]$c.stamps.created)).Value, '^[0-9]{4}-[0-9]{2}-[0-9]{2}')
            if ($cm.Success) { $created = $cm.Value }
            $cards += @{ Id = [string]$id; Milestone = (Get-P20CardMilestone $text); Created = $created; Name = $f.Name }
        }
    }
    return $cards
}

function Get-P20SpaceMilestoneOrders {
    <#
      Every milestone in a Space, read from disk: the titles its open cards name and
      the titles its milestone files carry, each as @{ Title; Slug; Path; Exists;
      Ranked; Unranked; Stale }. -TrackerKind 'ado' answers nothing: on an Azure
      DevOps Space the order is the board's, and ToolKit keeps none.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$SpaceDir,
        $WorkItemTypes = $null,
        [string]$TrackerKind = '',
        [object[]]$Cards
    )
    if ($TrackerKind -eq 'ado') { return }
    if ($null -eq $Cards) { $Cards = @(Get-P20SpaceOpenCards -SpaceDir $SpaceDir -WorkItemTypes $WorkItemTypes) }
    $files = Read-P20ReleaseOrderFiles -SpaceDir $SpaceDir -Quiet
    $titles = New-Object System.Collections.Generic.List[string]
    foreach ($card in @($Cards)) {
        $t = [string]$card.Milestone
        if ($t -and -not $titles.Contains($t)) { [void]$titles.Add($t) }
    }
    # The files' own titles: releases/ first, then milestones/, each by name.
    foreach ($name in (Get-P20ReleaseFolderNames)) {
        foreach ($key in @($files.Keys | Where-Object { $_.StartsWith("$name/") } | Sort-Object)) {
            $t = Get-P20MilestoneTitle ([string]$files[$key])
            if ($t -and -not $titles.Contains($t)) { [void]$titles.Add($t) }
        }
    }
    $out = @()
    foreach ($t in $titles) {
        $slug = ConvertTo-P20MilestoneSlug $t
        # The file is this release's only when its heading names it (Select-P20ReleaseOrderFile).
        $found = Select-P20ReleaseOrderFile -Files $files -Title $t
        $path = ''
        if ($found.Key) { $path = Join-Path $SpaceDir $found.Key }
        $r = Get-P20MilestoneOrder -Text $found.Text -Title $t -Cards $Cards
        $out += @{ Title = $t; Slug = $slug; Path = $path; Exists = $found.Exists; Ranked = $r.Ranked; Unranked = $r.Unranked; Stale = $r.Stale }
    }
    return $out
}

function Get-P20ReleaseThemeStamp {
    # The order file's one-line theme, written here and read by the Releases read
    # (Invoke-P20ReleasePlan). The CLI's alone: no other half reads it.
    return '**Theme:**'
}

function Get-P20ReleaseGitHubMilestoneStamp {
    # The order file's line that names a GitHub milestone the plan wraps, repeated
    # for more than one. Written by hand; read by the Releases read
    # (Invoke-P20ReleasePlan), which carries what it found in its -AsJson, and by
    # the Backlog's release rule (Get-P20BacklogIssues), which the agent's
    # backlog_issues mirrors -- so it is consts.json's stamps.githubMilestone.
    return [string](Get-P20Consts).stamps.githubMilestone
}

function Get-P20ReleaseMaintenanceStamp {
    # The plan file's line that marks it a maintenance plan, written by hand --
    # consts.json's stamps.maintenance. Read by Test-P20ReleaseMaintenance.
    return [string](Get-P20Consts).stamps.maintenance
}

function Test-P20ReleaseMaintenance {
    # Whether a plan file is marked a maintenance plan: a `**Maintenance:** yes`
    # line, the value compared ignoring case. Any other value, or no line, is an
    # ordinary plan. Mirror: release_maintenance in agent/core/parsers.py.
    param([AllowEmptyString()][AllowNull()][string]$Text)
    $stamp = Get-P20ReleaseMaintenanceStamp
    foreach ($m in [regex]::Matches("$Text", '(?m)^' + [regex]::Escape($stamp) + '[ \t]*([^\r\n]*?)[ \t]*\r?$')) {
        if ($m.Groups[1].Value -ieq 'yes') { return $true }
    }
    return $false
}

function Get-P20ReleaseGitHubMilestones {
    <#
      The GitHub milestones an order file names: the value of EVERY
      `**GitHub milestone:** <title>` line, in file order, each trimmed and each
      title once. Read by the same rule as a card's lines (Get-P20CardLineValue): a
      parenthesised placeholder, `(none)`, and an empty line name nothing.
    #>
    param([AllowEmptyString()][AllowNull()][string]$Text)
    $stamp = Get-P20ReleaseGitHubMilestoneStamp
    $titles = New-Object System.Collections.Generic.List[string]
    foreach ($m in [regex]::Matches("$Text", '(?m)^' + [regex]::Escape($stamp) + '[ \t]*([^\r\n]*?)[ \t]*\r?$')) {
        $value = $m.Groups[1].Value
        if (-not $value -or $value.StartsWith('(')) { continue }
        if (-not $titles.Contains($value)) { [void]$titles.Add($value) }
    }
    # Enumerated, as any list a function returns: the caller wraps it in @().
    return $titles.ToArray()
}

function New-P20MilestoneOrderText {
    # A new milestone file: the title, a Theme placeholder a person fills in, the
    # day it was made, and an Order holding the one id.
    param([Parameter(Mandatory = $true)][string]$Title, [Parameter(Mandatory = $true)][string]$Id, [string]$Date)
    $c = Get-P20Consts
    if (-not $Date) { $Date = (Get-Date).ToString('yyyy-MM-dd') }
    return "# $Title`n`n$(Get-P20ReleaseThemeStamp) (not set)`n$([string]$c.stamps.created) $Date`n`n## Order`n`n- $Id`n"
}

function Edit-P20MilestoneOrderText {
    <#
      The edit Plan makes to a milestone file's `## Order`, as text in, text out --
      the caller writes it, and an unchanged result is not written.

        -Action Add     the id's bullet at the bottom of the order, if it is not there
        -Action Remove  every bullet naming the id
        -Action Move    the id (added first if missing) to -To: top, up, down or a
                        1-based position, counted among -Live -- the ids a member
                        still answers -- so a stale line is never a step

      A bullet moves whole, its note with it. Lines outside `## Order` and the
      lines between bullets are never touched. The file keeps its own terminator.
    #>
    param(
        [AllowEmptyString()][string]$Text,
        [Parameter(Mandatory = $true)][string]$Id,
        [Parameter(Mandatory = $true)][ValidateSet('Add', 'Remove', 'Move')][string]$Action,
        [string]$To = '',
        [string[]]$Live = @()
    )
    $eol = "`n"
    if ($Text.Contains("`r`n")) { $eol = "`r`n" }
    # A file that ends with a terminator keeps ending with one (and a new one does).
    $trail = ($Text -eq '') -or $Text.EndsWith("`n")
    $body = $Text -replace "`r`n", "`n"
    if ($body.EndsWith("`n")) { $body = $body.Substring(0, $body.Length - 1) }
    $s = Split-P20MilestoneOrderLines $body
    $lines = $s.Lines
    $changed = $false

    if ($Action -eq 'Remove') {
        $drop = @($s.Bullets | Where-Object { $_.Id -ceq $Id } | ForEach-Object { $_.Index } | Sort-Object -Descending)
        foreach ($i in $drop) { $lines.RemoveAt($i); $changed = $true }
    }
    else {
        if (@($s.Bullets | Where-Object { $_.Id -ceq $Id }).Count -eq 0) {
            if ($s.Start -lt 0) {
                if ($lines.Count -gt 0 -and $lines[$lines.Count - 1] -ne '') { $lines.Add('') }
                $lines.Add('## Order'); $lines.Add(''); $lines.Add("- $Id")
            }
            else {
                $at = $s.Start + 1
                if ($s.Bullets.Count -gt 0) { $at = $s.Bullets[$s.Bullets.Count - 1].Index + 1 }
                elseif ($at -lt $lines.Count -and $lines[$at] -eq '') { $at++ }
                $lines.Insert($at, "- $Id")
            }
            $changed = $true
            # Re-read: the bullets' indexes moved.
            $s = Split-P20MilestoneOrderLines ($lines -join "`n")
            $lines = $s.Lines
        }
        if ($Action -eq 'Move') {
            # Positions are counted among the live ids, the id itself always one of them.
            $liveSet = @{}
            foreach ($l in @($Live)) { $liveSet[[string]$l] = $true }
            $liveSet[$Id] = $true
            $seen = @{}
            $order = @()
            foreach ($b in $s.Bullets) {
                if ($liveSet.ContainsKey($b.Id) -and -not $seen.ContainsKey($b.Id)) { $seen[$b.Id] = $true; $order += $b }
            }
            $k = 0
            for ($i = 0; $i -lt $order.Count; $i++) { if ($order[$i].Id -ceq $Id) { $k = $i; break } }
            $n = $order.Count
            $t = $k
            $want = "$To".Trim().ToLowerInvariant()
            if ($want -eq 'top') { $t = 0 }
            elseif ($want -eq 'up') { $t = [Math]::Max(0, $k - 1) }
            elseif ($want -eq 'down') { $t = [Math]::Min($n - 1, $k + 1) }
            elseif ($want -match '^[0-9]+$') { $t = [Math]::Min($n, [Math]::Max(1, [int]$want)) - 1 }
            if ($t -ne $k) {
                $from = $order[$k].Index
                $moving = $lines[$from]
                $anchorIndex = $order[$t].Index
                $lines.RemoveAt($from)
                if ($anchorIndex -gt $from) { $anchorIndex-- }
                # Up the list: before the anchor. Down the list: after it.
                if ($t -lt $k) { $lines.Insert($anchorIndex, $moving) } else { $lines.Insert($anchorIndex + 1, $moving) }
                $changed = $true
            }
        }
    }
    if (-not $changed) { return $Text }
    $out = ($lines -join $eol)
    if ($trail) { $out += $eol }
    return $out
}
