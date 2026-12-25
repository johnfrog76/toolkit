<#
.SYNOPSIS
    The Organize add-on's reminder rules, in one file. Dot-source it.

.DESCRIPTION
    Not a command. Everything the CLI works OUT about a reminder lives here, so
    the two verbs (NewReminder, Reminders) and the suite read one answer:

      Get-P20ReminderBucket    overdue / today / upcoming, derived against the
                               local clock at read time and NEVER stored -- a
                               file that stored it would be wrong by morning.
                               The agent's GET /api/reminders implements the
                               same rule; Tests/fixtures/reminders/buckets.json
                               holds the two to one table.
      Get-P20SnoozeDue         what -Snooze 1h|tomorrow|nextweek means.
      ConvertTo-P20DueValue    what -Due accepts, normalised to the one stored shape.
      Read-P20Reminder         a reminder file's fields, read the way the agent reads them.

    A timed due is written as the writer's local wall clock plus the offset in
    force for that wall time (yyyy-MM-ddTHH:mm:ss-08:00), so it is one instant on
    every machine that reads the hub; a reader converts it to ITS local time and
    applies the bucket rule to that wall clock. A due with no offset (every
    reminder written before the offset existed, and a typed value the offset was
    never added to) is read as local, as it always was. A due DATE with no time is
    a floating local day, due at the end of that day, and is written without an
    offset. A wall time in the spring-forward gap, or in the fall-back overlap, is
    given the zone's STANDARD offset (what TimeZoneInfo.GetUtcOffset answers; the
    Python reader never writes, it only reads an offset it finds). The reader's zone is
    a seam, -ReaderOffset, so a fixture states one rather than the machine's.
    docs/hub/reminders.md, "Times, offsets and zones".

    Every contract literal -- the **Due:** stamp, its pattern, the bucket and
    snooze words -- comes from consts.json through Get-P20Consts.

.NOTES
    PowerShell 5.1 compatible (ASCII dashes only).
#>

if (-not (Get-Command Get-P20Consts -ErrorAction SilentlyContinue)) {
    . (Join-Path $PSScriptRoot 'Get-Consts.ps1')
}

function script:ConvertFrom-P20LocalStamp {
    # 'yyyy-MM-dd' or 'yyyy-MM-ddTHH:mm' -> [datetime], or $null.
    param([string]$Text)
    if (-not $Text) { return $null }
    $formats = [string[]]@('yyyy-MM-ddTHH:mm', 'yyyy-MM-dd')
    $parsed = [datetime]::MinValue
    if ([datetime]::TryParseExact($Text.Trim(), $formats, [System.Globalization.CultureInfo]::InvariantCulture,
            [System.Globalization.DateTimeStyles]::None, [ref]$parsed)) {
        return $parsed
    }
    return $null
}

function ConvertFrom-P20StoredDue {
    <#
        A stored due value -> @{ Wall = [datetime]; Offset = [timespan] or $null; Timed = [bool] },
        or $null when it is none of the stored shapes:
          yyyy-MM-dd
          yyyy-MM-ddTHH:mm                     local, no offset
          yyyy-MM-ddTHH:mm[:ss]Z               an instant
          yyyy-MM-ddTHH:mm[:ss]+HH:MM / -HH:MM an instant, in the writer's zone
        An offset past 14:00 or with minutes past 59 is no offset: $null, so the
        caller falls back to the local prefix. Parsed by hand and TryParseExact,
        InvariantCulture -- no 7-only API.
    #>
    param([AllowNull()][AllowEmptyString()][string]$Text)
    if (-not $Text) { return $null }
    $m = [regex]::Match($Text.Trim(), '^([0-9]{4}-[0-9]{2}-[0-9]{2})(?:T([0-9]{2}:[0-9]{2})(?::([0-9]{2}))?(Z|[+-][0-9]{2}:[0-9]{2})?)?$')
    if (-not $m.Success) { return $null }
    $inv = [System.Globalization.CultureInfo]::InvariantCulture
    $wall = [datetime]::MinValue
    if (-not $m.Groups[2].Success) {
        if (-not [datetime]::TryParseExact($m.Groups[1].Value, 'yyyy-MM-dd', $inv, [System.Globalization.DateTimeStyles]::None, [ref]$wall)) { return $null }
        return @{ Wall = $wall; Offset = $null; Timed = $false }
    }
    $sec = '00'
    if ($m.Groups[3].Success) { $sec = $m.Groups[3].Value }
    $stamp = $m.Groups[1].Value + 'T' + $m.Groups[2].Value + ':' + $sec
    if (-not [datetime]::TryParseExact($stamp, 'yyyy-MM-ddTHH:mm:ss', $inv, [System.Globalization.DateTimeStyles]::None, [ref]$wall)) { return $null }
    $offset = $null
    if ($m.Groups[4].Success) {
        $o = $m.Groups[4].Value
        if ($o -eq 'Z') { $offset = [timespan]::Zero }
        else {
            $h = [int]$o.Substring(1, 2)
            $min = [int]$o.Substring(4, 2)
            if ($min -gt 59 -or ($h * 60 + $min) -gt 840) { return $null }
            $offset = New-TimeSpan -Hours $h -Minutes $min
            if ($o[0] -eq '-') { $offset = $offset.Negate() }
        }
    }
    return @{ Wall = $wall; Offset = $offset; Timed = $true }
}

function Get-P20ZoneOffset {
    <#
        The offset in force for a LOCAL WALL time on its date, in -Zone (default: this
        machine's). A wall time in the spring-forward gap, and one in the fall-back
        overlap, both get the zone's standard offset -- TimeZoneInfo.GetUtcOffset's own
        answer for an invalid or ambiguous time, which Tests/fixtures/reminders pins.
    #>
    param(
        [Parameter(Mandatory = $true)][datetime]$Wall,
        [System.TimeZoneInfo]$Zone = $null
    )
    if ($null -eq $Zone) { $Zone = [System.TimeZoneInfo]::Local }
    return $Zone.GetUtcOffset([datetime]::SpecifyKind($Wall, [System.DateTimeKind]::Unspecified))
}

function Format-P20StoredDue {
    # A wall clock and its offset -> 'yyyy-MM-ddTHH:mm:ss+HH:MM'. Never Z, never shifted.
    param(
        [Parameter(Mandatory = $true)][datetime]$Wall,
        [Parameter(Mandatory = $true)][timespan]$Offset
    )
    $sign = '+'
    if ($Offset -lt [timespan]::Zero) { $sign = '-'; $Offset = $Offset.Negate() }
    $text = $Wall.ToString('yyyy-MM-ddTHH:mm:ss', [System.Globalization.CultureInfo]::InvariantCulture)
    return ($text + $sign + ('{0:00}:{1:00}' -f [int][math]::Floor($Offset.TotalHours), $Offset.Minutes))
}

function ConvertTo-P20StoredDue {
    <#
        A local 'yyyy-MM-ddTHH:mm' (or a date) -> the stored shape: a moment gains
        the offset in force for that wall time; a date stays a floating day.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$Wall,
        [System.TimeZoneInfo]$Zone = $null
    )
    $at = ConvertFrom-P20LocalStamp $Wall
    if ($null -eq $at) { return $null }
    if ($Wall.Trim() -notmatch 'T') { return $Wall.Trim() }
    return (Format-P20StoredDue -Wall $at -Offset (Get-P20ZoneOffset -Wall $at -Zone $Zone))
}

function script:ConvertTo-P20ReaderWall {
    # The wall clock a parsed due shows on the READER's clock: an instant is converted,
    # anything else is already local. -ReaderOffset states the reader's zone; none is this machine's.
    param($Parsed, $ReaderOffset = $null)
    if ($null -eq $Parsed.Offset) { return $Parsed.Wall }
    $instant = New-Object System.DateTimeOffset -ArgumentList ([datetime]::SpecifyKind($Parsed.Wall, [System.DateTimeKind]::Unspecified)), $Parsed.Offset
    if ($null -ne $ReaderOffset) { return $instant.ToOffset([timespan]$ReaderOffset).DateTime }
    return [System.TimeZoneInfo]::ConvertTime($instant, [System.TimeZoneInfo]::Local).DateTime
}

function ConvertTo-P20LocalDue {
    <#
        A stored due as the reader sees it: 'yyyy-MM-dd', or 'yyyy-MM-ddTHH:mm' on the
        reader's own clock. What Reminders prints and the agent serves; never the stored text.
        A value that is not a stored shape comes back as it was.
    #>
    param([AllowNull()][AllowEmptyString()][string]$Due, $ReaderOffset = $null)
    $p = ConvertFrom-P20StoredDue $Due
    if ($null -eq $p) { return $Due }
    if (-not $p.Timed) { return $p.Wall.ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture) }
    return (ConvertTo-P20ReaderWall -Parsed $p -ReaderOffset $ReaderOffset).ToString('yyyy-MM-ddTHH:mm', [System.Globalization.CultureInfo]::InvariantCulture)
}

function Get-P20DueSortKey {
    <#
        What a list sorts by: the due's INSTANT, as UTC ticks. A due with no offset sorts as
        its local wall time (so one zone orders as the stored text always did); a date is the
        start of its day; no due, or none readable, sorts last. A wall time in a gap or an
        overlap takes the zone's standard offset, as the writer does.
    #>
    param([AllowNull()][AllowEmptyString()][string]$Due, $ReaderOffset = $null, [System.TimeZoneInfo]$Zone = $null)
    $p = ConvertFrom-P20StoredDue $Due
    if ($null -eq $p) { return [long]::MaxValue }
    $offset = $p.Offset
    if ($null -eq $offset) {
        if ($null -ne $ReaderOffset) { $offset = [timespan]$ReaderOffset }
        else { $offset = Get-P20ZoneOffset -Wall $p.Wall -Zone $Zone }
    }
    return ($p.Wall - $offset).Ticks
}

function Get-P20ReminderBucket {
    <#
        overdue | today | upcoming for a stored due value against -Now, the reader's
        local wall clock. No due -> upcoming. A date alone -> due at the end of that day.
        A time -> overdue only once the minute has passed; a due with an offset is
        converted to the reader's clock first (-ReaderOffset, else this machine's zone).
    #>
    param(
        [AllowNull()][AllowEmptyString()][string]$Due,
        [Parameter(Mandatory = $true)][datetime]$Now,
        $ReaderOffset = $null
    )
    $words = @((Get-P20Consts).reminders.buckets)   # overdue, today, upcoming
    if (-not $Due) { return $words[2] }
    $p = ConvertFrom-P20StoredDue $Due
    if ($null -eq $p) { return $words[2] }
    $today = $Now.Date
    if (-not $p.Timed) {
        if ($p.Wall.Date -lt $today) { return $words[0] }
        if ($p.Wall.Date -eq $today) { return $words[1] }
        return $words[2]
    }
    $at = ConvertTo-P20ReaderWall -Parsed $p -ReaderOffset $ReaderOffset
    $at = $at.Date.AddHours($at.Hour).AddMinutes($at.Minute)
    $nowMinute = $Now.Date.AddHours($Now.Hour).AddMinutes($Now.Minute)
    if ($at -lt $nowMinute) { return $words[0] }
    if ($at.Date -eq $today) { return $words[1] }
    return $words[2]
}

function Get-P20SnoozeDue {
    <#
        The new LOCAL wall time for a snooze word, as 'yyyy-MM-ddTHH:mm'.
          1h        an hour from NOW (not from the old due time)
          tomorrow  tomorrow at 09:00
          nextweek  the next Monday at 09:00 -- never today, even on a Monday
        Returns $null for a word the contract does not list. What is STORED is
        Get-P20SnoozeDueStored's, which adds the offset.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$Word,
        [Parameter(Mandatory = $true)][datetime]$Now
    )
    $words = @((Get-P20Consts).reminders.snooze)    # 1h, tomorrow, nextweek
    $w = $Word.Trim().ToLowerInvariant()
    if ($words -notcontains $w) { return $null }
    $minute = $Now.Date.AddHours($Now.Hour).AddMinutes($Now.Minute)
    $at = $null
    if ($w -eq $words[0]) { $at = $minute.AddHours(1) }
    elseif ($w -eq $words[1]) { $at = $Now.Date.AddDays(1).AddHours(9) }
    else {
        $ahead = (([int][DayOfWeek]::Monday - [int]$Now.DayOfWeek) + 7) % 7
        if ($ahead -eq 0) { $ahead = 7 }
        $at = $Now.Date.AddDays($ahead).AddHours(9)
    }
    return $at.ToString('yyyy-MM-ddTHH:mm', [System.Globalization.CultureInfo]::InvariantCulture)
}

function Get-P20SnoozeDueStored {
    <#
        What a snooze word writes. tomorrow and nextweek are a wall 09:00 with THAT day's
        offset; 1h is an hour on the INSTANT, so it stays an hour across a clock change,
        including the repeated hour of a fall-back. -Now is the real moment when its Kind is
        Local or Utc (a clock read); an Unspecified one is a wall time in -Zone, read with
        the zone's offset for it. $null for a word the contract does not list.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$Word,
        [Parameter(Mandatory = $true)][datetime]$Now,
        [System.TimeZoneInfo]$Zone = $null
    )
    if ($null -eq $Zone) { $Zone = [System.TimeZoneInfo]::Local }
    if ($Now.Kind -eq [System.DateTimeKind]::Unspecified) {
        $wallNow = $Now
        $instant = New-Object System.DateTimeOffset -ArgumentList $Now, (Get-P20ZoneOffset -Wall $Now -Zone $Zone)
    }
    else {
        $instant = New-Object System.DateTimeOffset -ArgumentList $Now.ToUniversalTime()
        $wallNow = [System.TimeZoneInfo]::ConvertTime($instant, $Zone).DateTime
    }
    $wall = Get-P20SnoozeDue -Word $Word -Now $wallNow
    if (-not $wall) { return $null }
    if ($Word.Trim().ToLowerInvariant() -ne @((Get-P20Consts).reminders.snooze)[0]) {
        return (ConvertTo-P20StoredDue -Wall $wall -Zone $Zone)
    }
    $minute = $instant.AddTicks(-($instant.Ticks % [timespan]::TicksPerMinute))
    $later = [System.TimeZoneInfo]::ConvertTime($minute.AddHours(1), $Zone)
    return (Format-P20StoredDue -Wall $later.DateTime -Offset $later.Offset)
}

function Test-P20SameDue {
    <#
        True when two stored dues are the same moment: both a day and the same day, or both a
        time and the same instant (a due with no offset read as local). A day is not midnight.
    #>
    param([AllowNull()][AllowEmptyString()][string]$A, [AllowNull()][AllowEmptyString()][string]$B, [System.TimeZoneInfo]$Zone = $null)
    $pa = ConvertFrom-P20StoredDue $A
    $pb = ConvertFrom-P20StoredDue $B
    if ($null -eq $pa -or $null -eq $pb -or $pa.Timed -ne $pb.Timed) { return $false }
    if (-not $pa.Timed) { return ($pa.Wall.Date -eq $pb.Wall.Date) }
    return ((Get-P20DueSortKey -Due $A -Zone $Zone) -eq (Get-P20DueSortKey -Due $B -Zone $Zone))
}

function ConvertTo-P20DueValue {
    <#
        What -Due accepts, as the one stored shape, or $null if it is none of them:
          yyyy-MM-dd               a day, stored as it is
          yyyy-MM-ddTHH:mm         a moment on THIS machine's clock (a space instead of the T is
                                   accepted), stored as yyyy-MM-ddTHH:mm:ss+HH:MM with the offset
                                   in force for that wall time
          yyyy-MM-ddTHH:mm[:ss]+HH:MM, or Z  a moment with its offset, stored canonically
                                   (seconds added, Z written as +00:00)
          1h | tomorrow | nextweek the snooze words, from -Now, stored with an offset
    #>
    param(
        [Parameter(Mandatory = $true)][string]$Text,
        [Parameter(Mandatory = $true)][datetime]$Now,
        [System.TimeZoneInfo]$Zone = $null
    )
    $t = $Text.Trim()
    $snoozed = Get-P20SnoozeDueStored -Word $t -Now $Now -Zone $Zone
    if ($snoozed) { return $snoozed }
    $t = $t -replace '^([0-9]{4}-[0-9]{2}-[0-9]{2}) ([0-9]{2}:[0-9]{2})$', '$1T$2'
    if ($t -match '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}(:[0-9]{2})?(Z|[+-][0-9]{2}:[0-9]{2})$') {
        $typed = ConvertFrom-P20StoredDue $t
        if ($null -eq $typed) { return $null }
        return (Format-P20StoredDue -Wall $typed.Wall -Offset $typed.Offset)
    }
    if ($t -notmatch '^[0-9]{4}-[0-9]{2}-[0-9]{2}(T[0-9]{2}:[0-9]{2})?$') { return $null }
    return (ConvertTo-P20StoredDue -Wall $t -Zone $Zone)
}

function Read-P20Reminder {
    <#
        @{ Id; File; Path; Title; Due (as stored); DueLocal (the reader's clock); Source; Ref; Created; Closed } from one
        reminder file. The id is the filename's, read by the ONE id rule.
    #>
    param(
        [Parameter(Mandatory = $true)][System.IO.FileInfo]$File,
        $ReaderOffset = $null
    )
    $c = Get-P20Consts
    $text = [System.IO.File]::ReadAllText($File.FullName) -replace "`r`n", "`n"
    $title = $File.BaseName
    $h1 = [regex]::Match($text, '(?m)^#\s+(.+)$')
    if ($h1.Success) { $title = $h1.Groups[1].Value.Trim() }
    $read = {
        param($stamp)
        $m = [regex]::Match($text, '(?m)^' + [regex]::Escape($stamp) + '[ \t]*(.*)$')
        if ($m.Success) { return $m.Groups[1].Value.Trim() }
        return ''
    }
    $due = ''
    $dm = [regex]::Match($text, $c.regex.dueLine)
    if ($dm.Success) {
        $due = $dm.Groups[1].Value
        if ($dm.Groups[2].Success -and $dm.Groups[2].Value) {
            # The stored value keeps the offset when it is a valid one; a malformed offset
            # (or seconds) reads as the legacy local prefix, never refused and never hidden.
            $due = "$due" + 'T' + $dm.Groups[2].Value
            if ($dm.Groups[4].Success -and $dm.Groups[4].Value) {
                $sec = '00'
                if ($dm.Groups[3].Success) { $sec = $dm.Groups[3].Value }
                $full = $dm.Groups[1].Value + 'T' + $dm.Groups[2].Value + ':' + $sec + $dm.Groups[4].Value
                if ($null -ne (ConvertFrom-P20StoredDue $full)) { $due = $full }
            }
        }
    }
    $id = $null
    if (Get-Command Get-P20CardId -ErrorAction SilentlyContinue) {
        $id = Get-P20CardId -Name $File.Name -Pattern (Get-P20CardIdPattern -WorkItemTypes @{})
    }
    return @{
        Id      = $id
        File    = $File.Name
        Path    = $File.FullName
        Title   = $title
        Due     = $due
        DueLocal = (ConvertTo-P20LocalDue -Due $due -ReaderOffset $ReaderOffset)
        Source  = (& $read $c.stamps.source)
        Ref     = (& $read $c.stamps.ref)
        Created = (& $read $c.stamps.created)
        Closed  = (& $read $c.stamps.closed)
    }
}

function Set-P20ReminderTitle {
    <#
        Rewrites a reminder's title -- its first `# ` heading -- and nothing
        else. The filename's slug is NOT renamed: the id is the identity, and the
        slug is a label written once. Keeps the file's line terminator and goes
        through Write-CardText. Returns $false, writing nothing, when the title
        is already that.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Title
    )
    if (-not (Get-Command Write-CardText -ErrorAction SilentlyContinue)) {
        . (Join-Path $PSScriptRoot 'Write-CardText.ps1')
    }
    $raw = [System.IO.File]::ReadAllText($Path)
    $eol = "`n"
    if ($raw.Contains("`r`n")) { $eol = "`r`n" }
    $lines = @(($raw -replace "`r`n", "`n").Split("`n"))
    $wanted = "# $Title"
    $at = -1
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match '^#\s+') { $at = $i; break }
    }
    if ($at -ge 0) {
        if ($lines[$at] -ceq $wanted) { return $false }
        $lines[$at] = $wanted
    }
    else {
        # A file with no heading read its title from the filename; give it one.
        $lines = @($wanted, '') + $lines
    }
    Write-CardText -Path $Path -Content ($lines -join $eol)
    return $true
}

function ConvertTo-P20ReminderSlug {
    # The filename's words: lowercase kebab, ASCII, at most 50 characters.
    param([Parameter(Mandatory = $true)][string]$Title)
    $s = $Title.ToLowerInvariant() -replace '[^a-z0-9]+', '-'
    $s = $s.Trim('-')
    if ($s.Length -gt 50) { $s = $s.Substring(0, 50).TrimEnd('-') }
    if (-not $s) { $s = 'reminder' }
    return $s
}
