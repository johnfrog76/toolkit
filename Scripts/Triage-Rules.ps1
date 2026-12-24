<#
.SYNOPSIS
    Team Agile's triage rule, in one file. Dot-source it.

.DESCRIPTION
    Not a command. Everything the CLI works OUT about a triage lives here, so the
    verb (Triage) and the suite (Tests/Test-Triage.ps1) read one answer, and
    neither touches the tracker -- the gh calls are the verb's thin layer:

      Get-P20TriageRow       Config/ceremonies.json's triage row: the three
                             question slots, the severity labels, the deep-water
                             label and the words of the text.
      Invoke-P20TriageFill   (labels, open issues, tracker) -> the response
                             GET /api/ritual/triage serves, text left empty.
      Format-P20TriageText   the filled object -> the text, LF-joined.

    The rule: the open issues grouped by milestone; the group with NO milestone
    first, because nobody has placed them; then the milestones by open count,
    most first, a tie by title (ordinal). Inside a group, by number. An issue's
    worker is its first worker label (the standup's rule, Get-P20StandupWorkers:
    a label whose description starts "Routed to"), and that label IS its size
    (D-TA3). Its severity is the first of its labels that ceremonies.json names a
    severity; deep-water is the label ceremonies.json names. Who has it (D-AR10)
    is its GitHub assignee -- consts.json rituals.assignMe ("me") when that is the
    signed-in gh user (the viewer), else "@<login>" -- else its size (the worker
    label), else "" (nobody). Each group's context line is "N open, M routed,
    K unrouted", routed meaning it has a who: a worker label or an assignee.

    The agent's agent/solitaire/triage.py implements the same rule over the same
    file; Tests/fixtures/rituals/triage.json and the golden triage-<name>.txt
    beside it hold the two to one table, byte for byte.

.NOTES
    PowerShell 5.1 compatible (ASCII dashes only).
#>

if (-not (Get-Command Get-P20StandupWorkers -ErrorAction SilentlyContinue)) {
    . (Join-Path $PSScriptRoot 'Standup-Rules.ps1')
}

function Get-P20TriageRow {
    <# The rituals contract and ceremonies.json's triage row, read from the package. #>
    param([string]$PackageRoot)
    if (-not $PackageRoot) { $PackageRoot = Split-Path -Parent $PSScriptRoot }
    $rituals = (Get-P20Consts).rituals
    $ceremonies = Get-Content -LiteralPath (Join-Path $PackageRoot $rituals.ceremoniesFile) -Raw -Encoding UTF8 | ConvertFrom-Json
    return @{
        Rituals = $rituals
        Row     = $ceremonies.triage
    }
}

function Get-P20TriageLabel {
    <# The first of an issue's labels that names one of Wanted, ignoring case
       (GitHub's label names are), answered as the configured name -- "P2" is
       "p2". Formerly is the triage row's own `formerly` (the configured name ->
       its earlier spelling, a hashtable or the parsed JSON object): a label in
       the earlier spelling is answered as the configured name too, "sev2" as
       "p2". '' for none. The agent's configured_label() is the same rule;
       Tests/fixtures/rituals/severity-names.json holds the two to one table. #>
    param([string[]]$Names, [string[]]$Wanted, $Formerly = $null)
    $map = [ordered]@{}
    foreach ($w in @($Wanted)) { $map[([string]$w).ToLowerInvariant()] = [string]$w }
    if ($null -ne $Formerly) {
        $pairs = @()
        if ($Formerly -is [System.Collections.IDictionary]) { $pairs = @($Formerly.Keys | ForEach-Object { @{ New = [string]$_; Old = [string]$Formerly[$_] } }) }
        else { $pairs = @($Formerly.PSObject.Properties | ForEach-Object { @{ New = [string]$_.Name; Old = [string]$_.Value } }) }
        foreach ($pair in $pairs) {
            # The map's names are compared ignoring case, and answered as the configured spelling.
            $configured = @($Wanted | Where-Object { ([string]$_) -ieq $pair.New }) | Select-Object -First 1
            $key = $pair.Old.ToLowerInvariant()
            if ($configured -and -not $map.Contains($key)) { $map[$key] = [string]$configured }
        }
    }
    foreach ($n in @($Names)) {
        $k = ([string]$n).ToLowerInvariant()
        if ($map.Contains($k)) { return [string]$map[$k] }
    }
    return ''
}

function Get-P20CarriedSeverities {
    <# The labels an issue carries that name a triage severity, in either spelling, as the
       issue spells them. -Only keeps those that name that one severity; -Except drops those
       that are that severity's own configured name (ignoring case). Pure. Route (the one it
       adds) and EditItem (the one it takes off) both ask it, so neither blind-removes a label. #>
    param([string[]]$Carried = @(), $Row, [string]$Only = '', [string]$Except = '')
    $severities = @($Row.severities | ForEach-Object { [string]$_ })
    $out = @()
    foreach ($name in @($Carried)) {
        $is = Get-P20TriageLabel -Names @($name) -Wanted $severities -Formerly $Row.formerly
        if (-not $is) { continue }
        if ($Only -and $is -ine $Only) { continue }
        if ($Except -and $name -ieq $Except) { continue }
        $out += $name
    }
    return @($out)
}

function Get-P20TriageLabelCreate {
    <# What it takes to put a triage label on an issue of Repo: $null when the repo has it,
       @{ Name; Args } -- the gh label create call, from the triage row's own colour and
       description -- when it lacks it, or @{ Refusal } when the row has no definition for it,
       since only the triage labels are ever created. Pure. #>
    param([string]$Name, [string[]]$RepoLabels = @(), $Row, [string]$Repo)
    if (@($RepoLabels | Where-Object { $_ -ieq $Name }).Count -gt 0) { return $null }
    $def = $null
    if ($null -ne $Row.labels -and $Row.labels.PSObject.Properties[$Name]) { $def = $Row.labels.$Name }
    if ($null -eq $def) {
        return @{
            Refusal = "The label '$Name' is not on $Repo, and only the triage labels are created, each from a definition."
            Hint    = "Nothing was written. Create '$Name' on $Repo, or add its colour and description under triage.labels in Config/ceremonies.json."
        }
    }
    return @{
        Name = $Name
        What = "label $Name created"
        Args = [string[]]@('label', 'create', $Name, '--repo', $Repo, '--color', [string]$def.color, '--description', [string]$def.description)
    }
}

function Read-P20IssueLabelNames {
    <# The labels an issue carries (gh issue view --json labels): @{ Ok; Names; Reason }. #>
    param([string]$Repo, [string]$Number)
    try { $read = Invoke-P20TrackerRead 'gh' @('issue', 'view', $Number, '--repo', $Repo, '--json', 'labels') }
    catch { return @{ Ok = $false; Names = @(); Reason = "gh did not answer ($($_.Exception.Message))" } }
    if ($read.Code -ne 0) {
        $why = 'gh returned an error'
        $err = @($read.Err | ForEach-Object { ([string]$_).Trim() } | Where-Object { $_ })
        if ($err.Count -gt 0) { $why = $err[0] }
        return @{ Ok = $false; Names = @(); Reason = $why }
    }
    try { $parsed = ConvertFrom-Json -InputObject ((@($read.Out) -join "`n")) }
    catch { return @{ Ok = $false; Names = @(); Reason = 'gh answered with something that is not JSON' } }
    $names = @()
    if ($null -ne $parsed -and $null -ne $parsed.labels) { $names = @($parsed.labels | ForEach-Object { [string]$_.name }) }
    return @{ Ok = $true; Names = @($names); Reason = '' }
}

function Read-P20RepoLabelNames {
    <# The labels a repository has (gh label list): @{ Ok; Names; Reason }. #>
    param([string]$Repo)
    try { $read = Invoke-P20TrackerRead 'gh' @('label', 'list', '--repo', $Repo, '--limit', ([string](Get-P20Consts).ghReads.labels), '--json', 'name') }
    catch { return @{ Ok = $false; Names = @(); Reason = "gh did not answer ($($_.Exception.Message))" } }
    if ($read.Code -ne 0) {
        $why = 'gh returned an error'
        $err = @($read.Err | ForEach-Object { ([string]$_).Trim() } | Where-Object { $_ })
        if ($err.Count -gt 0) { $why = $err[0] }
        return @{ Ok = $false; Names = @(); Reason = $why }
    }
    try { $parsed = ConvertFrom-Json -InputObject ((@($read.Out) -join "`n")) }
    catch { return @{ Ok = $false; Names = @(); Reason = 'gh answered with something that is not JSON' } }
    return @{ Ok = $true; Names = @(@($parsed) | Where-Object { $null -ne $_ } | ForEach-Object { [string]$_.name }); Reason = '' }
}

function Get-P20TriageMilestone {
    <# An issue's milestone title: gh gives an object with .title or null. #>
    param($Issue)
    $m = $Issue.milestone
    if ($null -eq $m) { return '' }
    if ($m -is [string]) { return $m }
    if ($m.PSObject.Properties['title']) { return [string]$m.title }
    if ($m -is [System.Collections.IDictionary] -and $m.Contains('title')) { return [string]$m['title'] }
    return ''
}

function Get-P20IssueAssignees {
    <# An issue's assignee logins: gh gives objects with .login, the fixture gives strings. #>
    param($Issue)
    $logins = New-Object System.Collections.ArrayList
    if ($null -eq $Issue) { return $logins.ToArray() }
    $raw = $null
    if ($Issue -is [System.Collections.IDictionary]) { if ($Issue.Contains('assignees')) { $raw = $Issue['assignees'] } }
    elseif ($Issue.PSObject.Properties['assignees']) { $raw = $Issue.assignees }
    foreach ($a in @($raw)) {
        if ($null -eq $a) { continue }
        if ($a -is [string]) { if ($a) { [void]$logins.Add($a) }; continue }
        if ($a -is [System.Collections.IDictionary]) { if ($a.Contains('login') -and $a['login']) { [void]$logins.Add([string]$a['login']) }; continue }
        if ($a.PSObject.Properties['login'] -and $a.login) { [void]$logins.Add([string]$a.login) }
    }
    return $logins.ToArray()
}

function Get-P20TriageWho {
    <#
      Who has an item (D-AR10), one rule: the first assignee -- "me" when it is
      the viewer (compared ignoring case, as GitHub's logins are), "@<login>"
      otherwise -- else the size, else "" (nobody). agent/solitaire/triage.py's
      who() is the same rule over the same table.
    #>
    param([string]$Assignee, [string]$Size, [string]$Viewer)
    if ($Assignee) {
        if ($Viewer -and $Assignee -ieq $Viewer) { return [string](Get-P20Consts).rituals.assignMe }
        return '@' + $Assignee
    }
    return [string]$Size
}

function Invoke-P20TriageFill {
    <#
      The fill. Pure over its inputs: no gh, no clock, no file but ceremonies.json.
      Returns the response of GET /api/ritual/triage as an ordered dictionary,
      with text '' -- Format-P20TriageText renders it. With tracker.ok false the
      labels and issues are not read: the ceremony is its title and the reason.
    #>
    param(
        $Labels,
        $Issues,
        $Tracker,
        [string]$Space = '',
        # The signed-in gh user's login, '' when unknown: an assignee who is the
        # viewer reads as "me".
        [string]$Viewer = '',
        [string]$PackageRoot
    )
    $data = Get-P20TriageRow -PackageRoot $PackageRoot
    $row = $data.Row
    $severities = @($row.severities | ForEach-Object { [string]$_ })
    $deep = [string]$row.deepWaterLabel

    $ok = $true
    $reason = ''
    if ($null -ne $Tracker) {
        $ok = [bool]$Tracker.ok
        $reason = [string]$Tracker.reason
    }

    $sizes = New-Object System.Collections.ArrayList
    $groupsOut = New-Object System.Collections.ArrayList

    if ($ok) {
        $defs = @(Get-P20StandupWorkers -Labels $Labels -Prefix ([string]$data.Rituals.workerLabelPrefix))
        $byLabel = @{}
        foreach ($def in $defs) {
            $byLabel[[string]$def.label] = $def
            [void]$sizes.Add([ordered]@{ label = [string]$def.label; name = [string]$def.name })
        }

        $groups = @{}
        $sorted = @(@($Issues) | Where-Object { $null -ne $_ } | Sort-Object { [int]$_.number })
        foreach ($issue in $sorted) {
            $state = 'OPEN'
            if ($issue.PSObject.Properties['state'] -and $issue.state) { $state = ([string]$issue.state).ToUpperInvariant() }
            if ($state -ne 'OPEN') { continue }
            $names = @(Get-P20IssueLabelNames $issue)
            $size = Get-P20TriageLabel -Names $names -Wanted @($byLabel.Keys)
            $severity = Get-P20TriageLabel -Names $names -Wanted $severities -Formerly $row.formerly
            $worker = ''
            if ($size) { $worker = [string]$byLabel[$size].name }
            $assignee = [string](@(Get-P20IssueAssignees $issue) | Select-Object -First 1)
            $item = [ordered]@{
                number    = [int]$issue.number
                title     = [string]$issue.title
                url       = [string]$issue.url
                worker    = $worker
                size      = $size
                assignee  = $assignee
                who       = (Get-P20TriageWho -Assignee $assignee -Size $size -Viewer $Viewer)
                severity  = $severity
                deepWater = [bool](Get-P20TriageLabel -Names $names -Wanted @($deep))
            }
            $title = Get-P20TriageMilestone $issue
            if (-not $groups.ContainsKey($title)) { $groups[$title] = New-Object System.Collections.ArrayList }
            [void]$groups[$title].Add($item)
        }

        # No milestone first; then most open first; a tie by title, ordinal --
        # Sort-Object compares strings by culture, which is not what the agent does.
        $titles = New-Object 'System.Collections.Generic.List[string]'
        foreach ($k in $groups.Keys) { if ($k -ne '') { $titles.Add([string]$k) } }
        $counts = @{}
        foreach ($k in $groups.Keys) { $counts[[string]$k] = $groups[$k].Count }
        $titles.Sort([System.Comparison[string]] {
                param($a, $b)
                $c = $counts[$b].CompareTo($counts[$a])
                if ($c -ne 0) { return $c }
                return [string]::CompareOrdinal($a, $b)
            })
        $order = New-Object System.Collections.ArrayList
        if ($groups.ContainsKey('')) { [void]$order.Add('') }
        foreach ($t in $titles) { [void]$order.Add($t) }

        foreach ($t in $order) {
            $members = [object[]]$groups[$t].ToArray()
            # Routed: someone has it -- a worker label or an assignee (D-AR10).
            $routed = @($members | Where-Object { $_.who }).Count
            $open = $members.Count
            $context = ([string]$row.text.context).Replace('{open}', [string]$open).Replace('{routed}', [string]$routed).Replace('{unrouted}', [string]($open - $routed))
            [void]$groupsOut.Add([ordered]@{
                    milestone = [string]$t
                    open      = $open
                    routed    = $routed
                    unrouted  = $open - $routed
                    context   = $context
                    issues    = $members
                })
        }
    }

    return [ordered]@{
        ceremony       = 'triage'
        space          = $Space
        tracker        = [ordered]@{ ok = $ok; reason = $reason }
        slots          = [object[]]@($row.slots | ForEach-Object { [string]$_ })
        severities     = [object[]]$severities
        deepWaterLabel = $deep
        sizes          = [object[]]$sizes.ToArray()
        groups         = [object[]]$groupsOut.ToArray()
        text           = ''
    }
}

function Format-P20TriageText {
    <#
      The filled object -> the triage's text: LF-joined, ending in one LF, every
      fixed word from ceremonies.json's triage.text (the Tracker label and its
      width are the standup's, consts.json rituals). Takes the fill's dictionary
      or the same shape read back from JSON.
    #>
    param([Parameter(Mandatory)]$Triage, [string]$PackageRoot)
    $data = Get-P20TriageRow -PackageRoot $PackageRoot
    $t = $data.Row.text
    $lines = New-Object System.Collections.ArrayList
    [void]$lines.Add(([string]$t.title).Replace('{space}', [string]$Triage.space))
    [void]$lines.Add('')
    $groups = @($Triage.groups | Where-Object { $null -ne $_ })
    if (-not [bool]$Triage.tracker.ok) {
        $label = ([string]$data.Rituals.text.tracker).PadRight([int]$data.Rituals.labelWidth)
        [void]$lines.Add("  $label  $([string]$Triage.tracker.reason)")
    }
    elseif ($groups.Count -eq 0) {
        [void]$lines.Add([string]$t.nothingOpen)
    }
    else {
        $first = $true
        foreach ($g in $groups) {
            if (-not $first) { [void]$lines.Add('') }
            $first = $false
            $heading = [string]$g.milestone
            if (-not $heading) { $heading = [string]$t.noMilestone }
            [void]$lines.Add(([string]$t.group).Replace('{milestone}', $heading).Replace('{context}', [string]$g.context))
            foreach ($i in @($g.issues | Where-Object { $null -ne $_ })) {
                # Who: "me", "@<login>", the size's worker name, or nobody.
                $who = [string]$i.who
                if ($i.size -and $who -ceq [string]$i.size) { $who = [string]$i.worker }
                if (-not $who) { $who = [string]$t.nobody }
                $sev = [string]$i.severity
                if (-not $sev) { $sev = [string]$t.none }
                $tags = @($who, $sev)
                if ([bool]$i.deepWater) { $tags += [string]$Triage.deepWaterLabel }
                [void]$lines.Add(([string]$t.issue).Replace('{number}', [string]$i.number).Replace('{title}', [string]$i.title).Replace('{tags}', ($tags -join ', ')))
            }
        }
    }
    return (($lines.ToArray()) -join "`n") + "`n"
}
