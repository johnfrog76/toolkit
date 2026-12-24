#
# The ONE reader of a design tree in this half -- the four folders, a file's
# identity, and the state a design is in (L2; docs/hub/design.md, "The file" and
# "State -- derived, never stored").
#
# NOT a runnable verb: this file is DOT-SOURCED -- by Set-DesignStamp.ps1 (the
# stamping pass reads a file's id through it), by Get-OptionalSurfaces.ps1 (the
# "Design lifecycle" row counts unstamped files through it), by MoveDesign when
# it is built (L3: the verb refuses by the same state rule), by NewDesign and
# Promote (NewItem -FromDesign), which place their lines around the lead section
# through it, and by Tests/Test-Design.ps1. The agent's agent/ado/design.py is the other
# implementation of the same rule, and Tests/fixtures/design/states.json holds
# the two to one table.
#
# THE RULE, in one sentence: a design is one id, a note and at most one spec,
# and its state is read from WHERE the files are -- never stored:
#
#   note in design/          spec none            Design
#   note in design/          spec in spec/        Spec
#   note in design/archive/  spec in spec/archive Complete
#   note in design/archive/  spec none            Archived
#   note in design/          spec in spec/archive Complete  (the spec's folder wins; mismatch)
#   note in design/archive/  spec in spec/        Spec      (the same, the other way round; mismatch)
#   note none                spec anywhere        Spec / Complete by the spec's folder
#
# Two stamps are facts and not states: `**Closed:**` on a file that entered an
# archive folder, and `**Outcome:** shipped|dropped` on a note archived WITHOUT
# a spec. Both are read from consts.json, never typed here.
#
# PowerShell 5.1 clean: no ternary, no null-coalescing, ASCII hyphens only.
#

if (-not (Get-Command Get-P20Consts -ErrorAction SilentlyContinue)) {
    . (Join-Path $PSScriptRoot 'Get-Consts.ps1')
}
# The hub's link rule (Scripts/Resolve-HubLink.ps1), for a tree in the hub:
# Read-P20DesignTree -HubRoot reads its folders as the agent's notes route does.
if (-not (Test-Path Function:\Get-P20HubFiles)) {
    . (Join-Path $PSScriptRoot 'Resolve-HubLink.ps1')
}

function Get-P20FrontEnd {
    <#
      The index of the closing --- of a frontmatter block that opens on line 0,
      or -1 when the file has no (closed) block. Lines are split on LF with any
      CR trimmed, so both endings read the same.
    #>
    param([string[]]$Lines)
    if ($Lines.Count -lt 2 -or $Lines[0].TrimEnd("`r").Trim() -ne '---') { return -1 }
    for ($i = 1; $i -lt $Lines.Count; $i++) {
        if ($Lines[$i].TrimEnd("`r").Trim() -eq '---') { return $i }
    }
    return -1
}

function Test-P20FrontAfterScalar {
    <# What may follow a quoted scalar on its line: nothing, or a # comment set
       off by a space or a tab (no other whitespace counts; the compare is ordinal). #>
    param([string]$After)
    $ws = [char[]]@(' ', "`t")
    if ($After.Trim($ws).Length -eq 0) { return $true }
    return (($After[0] -ceq ' ' -or $After[0] -ceq "`t") -and $After.TrimStart($ws).StartsWith('#', [System.StringComparison]::Ordinal))
}

function Get-P20FrontDoubleQuoted {
    <# A double-quoted YAML scalar's text, $null when unsure (no closing quote,
       an escape it does not know, anything after the quote). #>
    param([string]$Raw)
    # Ordinal keys: a PowerShell hashtable ignores case, and \N and \n are two escapes.
    $esc = New-Object System.Collections.Hashtable ([StringComparer]::Ordinal)
    $pairs = @(
        @('0', "`0"), @('a', "`a"), @('b', "`b"), @('t', "`t"), @("`t", "`t"), @('n', "`n"), @('v', "`v"),
        @('f', "`f"), @('r', "`r"), @('e', [string][char]27), @(' ', ' '), @('"', '"'), @('/', '/'), @('\', '\'),
        @('N', [string][char]0x85), @('_', [string][char]0xA0), @('L', [string][char]0x2028), @('P', [string][char]0x2029)
    )
    foreach ($p in $pairs) { $esc.Add($p[0], $p[1]) }
    $hex = New-Object System.Collections.Hashtable ([StringComparer]::Ordinal)
    $hex.Add('x', 2); $hex.Add('u', 4); $hex.Add('U', 8)
    $out = New-Object System.Text.StringBuilder
    $i = 1
    while ($i -lt $Raw.Length) {
        $ch = [string]$Raw[$i]
        if ($ch -ceq '"') {
            $after = $Raw.Substring($i + 1)
            if (Test-P20FrontAfterScalar $after) { return $out.ToString() }
            return $null
        }
        if ($ch -cne '\') { [void]$out.Append($ch); $i++; continue }
        $i++
        if ($i -ge $Raw.Length) { return $null }
        $e = [string]$Raw[$i]
        if ($hex.ContainsKey($e)) {
            $width = $hex[$e]
            if ($i + 1 + $width -gt $Raw.Length) { return $null }
            $digits = $Raw.Substring($i + 1, $width)
            if ($digits -notmatch '^[0-9A-Fa-f]+$') { return $null }
            $code = [Convert]::ToInt64($digits, 16)
            if ($code -gt 0x10FFFF -or ($code -ge 0xD800 -and $code -le 0xDFFF)) { return $null }
            [void]$out.Append([char]::ConvertFromUtf32([int]$code))
            $i += 1 + $width
        }
        elseif ($esc.ContainsKey($e)) { [void]$out.Append($esc[$e]); $i++ }
        else { return $null }
    }
    return $null
}

function Get-P20FrontSingleQuoted {
    <# A single-quoted YAML scalar's text ('' is one quote), $null when unsure. #>
    param([string]$Raw)
    $out = New-Object System.Text.StringBuilder
    $i = 1
    while ($i -lt $Raw.Length) {
        $ch = $Raw[$i]
        if ($ch -ne "'") { [void]$out.Append($ch); $i++ }
        elseif ($i + 1 -lt $Raw.Length -and $Raw[$i + 1] -eq "'") { [void]$out.Append("'"); $i += 2 }
        else {
            $after = $Raw.Substring($i + 1)
            if (Test-P20FrontAfterScalar $after) { return $out.ToString() }
            return $null
        }
    }
    return $null
}

function Get-P20FrontBlockScalar {
    <# A > or | block scalar's text from the lines under its key, by YAML's rules
       for folding, keeping and chomping. $null when unsure: an explicit
       indentation digit, a tab for indent, a line dedented inside the block, or
       a folded block with more-indented lines. #>
    param($Header, [string[]]$Rest)
    $style = $Header.Groups[1].Value
    $chomp = $Header.Groups[2].Value
    if (-not $chomp) { $chomp = $Header.Groups[4].Value }
    if ($Header.Groups[3].Value -or ($Header.Groups[2].Value -and $Header.Groups[4].Value)) { return $null }
    $body = New-Object System.Collections.Generic.List[string]
    foreach ($r in @($Rest)) { $body.Add([string]$r) }
    while ($body.Count -gt 0 -and [string]::IsNullOrWhiteSpace($body[$body.Count - 1])) { $body.RemoveAt($body.Count - 1) }
    $trailing = @($Rest).Count - $body.Count
    $first = $null
    foreach ($ln in $body) { if (-not [string]::IsNullOrWhiteSpace($ln)) { $first = $ln; break } }
    if ($null -eq $first) { if ($chomp -eq '+') { return ("`n" * $trailing) } else { return '' } }
    if ($first[0] -eq "`t") { return $null }
    $indent = $first.Length - $first.TrimStart(' ').Length
    # A blank line holding more than the block's indent has spaces of its own:
    # content in a literal block, a more-indented line in a folded one.
    foreach ($ln in @($Rest)) { if ([string]::IsNullOrWhiteSpace($ln) -and $ln.Length -gt $indent) { return $null } }
    $lines = New-Object System.Collections.Generic.List[string]
    foreach ($ln in $body) {
        if ([string]::IsNullOrWhiteSpace($ln)) { $lines.Add(''); continue }
        if (($ln.Length - $ln.TrimStart(' ').Length) -lt $indent -or $ln.Substring(0, $indent).Trim() -ne '') { return $null }
        $lines.Add($ln.Substring($indent))
    }
    if ($style -eq '|') { $text = ($lines -join "`n") }
    else {
        foreach ($ln in $lines) { if ($ln.Length -gt 0 -and ($ln[0] -eq ' ' -or $ln[0] -eq "`t")) { return $null } }
        $text = ''
        $pending = 0
        for ($n = 0; $n -lt $lines.Count; $n++) {
            if ($lines[$n].Length -eq 0) { $pending++; continue }
            if ($text.Length -eq 0) { $text += ("`n" * $pending) }
            elseif ($pending -gt 0) { $text += ("`n" * $pending) }
            else { $text += ' ' }
            $text += $lines[$n]
            $pending = 0
        }
    }
    if ($chomp -eq '-') { return $text }
    if ($chomp -eq '+') { return ($text + "`n" + ("`n" * $trailing)) }
    return ($text + "`n")
}

function Get-P20FrontScalar {
    <# One key's value from the text after its colon and the indented lines under
       it: a block scalar folded or kept, a quoted scalar unescaped by its style,
       a plain one without its trailing comment. '' when the value is empty or
       the reader cannot be sure of it -- no text rather than wrong text. The
       agent's _front (agent/ado/design.py) is the same rule; both are held to
       Tests/fixtures/front-matter/table.json. #>
    param([string]$Raw, [string[]]$Rest, [string]$Gap = ' ')
    $Raw = $Raw.TrimEnd()
    $header = [regex]::Match($Raw, '^([>|])([+-]?)([0-9]?)([+-]?)(?:[ \t]+#.*)?[ \t]*$')
    if ($header.Success) {
        $v = Get-P20FrontBlockScalar -Header $header -Rest $Rest
        if ($null -eq $v) { return '' }
        return $v
    }
    $continued = $false
    # An indented comment line is no continuation of the value above it.
    foreach ($ln in @($Rest)) {
        if (-not [string]::IsNullOrWhiteSpace($ln) -and -not $ln.TrimStart([char[]]@(' ', "`t")).StartsWith('#', [System.StringComparison]::Ordinal)) { $continued = $true; break }
    }
    # A # is a comment only after a space or a tab; straight after the colon it is text.
    if ($Raw.Length -gt 0 -and $Raw[0] -ceq '#' -and $Gap.IndexOfAny([char[]]@(' ', "`t")) -ge 0) { return '' }
    if ($Raw.Length -gt 0 -and ($Raw[0] -ceq '"' -or $Raw[0] -ceq "'")) {
        if ($Raw[0] -ceq '"') { $v = Get-P20FrontDoubleQuoted -Raw $Raw } else { $v = Get-P20FrontSingleQuoted -Raw $Raw }
        if ($null -eq $v -or $continued) { return '' }
        return $v
    }
    if ($continued -and $Raw) { return '' }
    $cut = [regex]::Match($Raw, '[ \t]#')
    if ($cut.Success) { return $Raw.Substring(0, $cut.Index).TrimEnd() }
    return $Raw
}

function Get-P20FrontValue {
    <#
      One frontmatter key's value -- $null when the file has no block or the
      block has no such line. The value is read by YAML's rules for the forms a
      hand-written file uses (see Get-P20FrontScalar), and is '' when the reader
      cannot be sure; the first of a repeated key wins. The agent's _front reads
      the same table, Tests/fixtures/front-matter/table.json.
    #>
    param([string]$Text, [string]$Key)
    $lines = $Text.TrimStart([char]0xFEFF) -split "`n"
    $end = Get-P20FrontEnd -Lines $lines
    if ($end -lt 0) { return $null }
    $block = @()
    for ($i = 1; $i -lt $end; $i++) { $block += , ([string]$lines[$i]).TrimEnd("`r") }
    $j = 0
    while ($j -lt $block.Count) {
        $m = [regex]::Match($block[$j], '^([A-Za-z_][A-Za-z0-9_-]*):(\s*)(.*)$')
        $j++
        $under = New-Object System.Collections.Generic.List[string]
        while ($j -lt $block.Count -and ([string]::IsNullOrWhiteSpace($block[$j]) -or $block[$j][0] -eq ' ' -or $block[$j][0] -eq "`t")) {
            $under.Add($block[$j]); $j++
        }
        if ($m.Success -and $m.Groups[1].Value -ceq $Key) {
            return (Get-P20FrontScalar -Raw $m.Groups[3].Value -Rest $under.ToArray() -Gap $m.Groups[2].Value)
        }
    }
    return $null
}

function Get-P20FileId {
    <#
      The id a file's frontmatter carries -- $null when it carries none. The
      key is the contract's (consts.json design.idKey).
    #>
    param([string]$Text)
    return (Get-P20FrontValue -Text $Text -Key ([string](Get-P20Consts).design.idKey))
}

function Get-P20DesignTitleIndex {
    <#
      The index of the line a note's or a spec's title is read from, or -1 when
      the rule reads none (the title is then the file's name) -- the ONE rule,
      pinned row for row by Tests/fixtures/design/titles.json (agent/ado/design.py
      doc_title is the agent's side):
        1. the FIRST heading after the frontmatter, when it is level one
           (`# Title`) -- a `# ` deeper in the body, after any other heading, is
           a sentence, not the title;
        2. else the first non-empty line after the first `## Title` heading,
           unless that line is itself a heading;
        3. else none.
      Lines may carry a trailing CR; both endings read the same.
    #>
    param([string[]]$Lines)
    $heading = '^(#{1,6})(?:[ \t]+(.*?))?[ \t]*$'
    $start = (Get-P20FrontEnd -Lines $Lines) + 1
    $first = $true
    for ($i = $start; $i -lt $Lines.Count; $i++) {
        $m = [regex]::Match($Lines[$i].TrimEnd("`r"), $heading)
        if (-not $m.Success) { continue }
        $hashes = $m.Groups[1].Value
        $words = $m.Groups[2].Value.Trim()
        if ($first -and $hashes -eq '#' -and $words) { return $i }
        $first = $false
        if ($hashes -ceq '##' -and $words -ceq 'Title') {
            for ($j = $i + 1; $j -lt $Lines.Count; $j++) {
                $next = $Lines[$j].TrimEnd("`r")
                if (-not $next.Trim()) { continue }
                if ([regex]::IsMatch($next, $heading)) { return -1 }
                return $j
            }
            return -1
        }
    }
    return -1
}

function Get-P20DesignTitle {
    <#
      A note's or a spec's title, read after the frontmatter by the one rule
      (Get-P20DesignTitleIndex): the leading `# ` heading's words, else the line
      under `## Title`, else the file's name.
    #>
    param([string]$Text, [string]$Name)
    $lines = $Text -split "`n"
    $at = Get-P20DesignTitleIndex -Lines $lines
    if ($at -lt 0) { return $Name }
    $line = $lines[$at].TrimEnd("`r")
    $m = [regex]::Match($line, '^#[ \t]+(.*?)[ \t]*$')
    if ($m.Success) { return $m.Groups[1].Value.Trim() }
    return $line.Trim()
}

function Get-P20DesignLeadHeading {
    <#
      The heading of the lead section a note or a spec opens with, under its
      title: what the design is and why it matters, its text the frontmatter
      description in full (docs/hub/design.md, "The file"). The templates carry
      it; nothing READS it -- the writers below only place lines around it.
    #>
    return '## What is it'
}

function Get-P20DesignLeadEnd {
    <#
      Where a line written under the title goes, given the index it would go
      after ($After: the title, or the frontmatter's close). When the first
      line after it that is not blank is the lead heading, the answer is the
      last line of the lead's first paragraph -- or the heading itself when the
      section is empty -- so a status, origin or provenance line lands below
      the lead and never between the title and it. Otherwise $After unchanged:
      a file with no lead reads and is written exactly as before.
    #>
    param([string[]]$Lines, [int]$After)
    $lead = Get-P20DesignLeadHeading
    $i = $After + 1
    while ($i -lt $Lines.Count -and -not $Lines[$i].TrimEnd("`r").Trim()) { $i++ }
    if ($i -ge $Lines.Count -or $Lines[$i].TrimEnd("`r").TrimEnd() -cne $lead) { return $After }
    $at = $i
    $j = $i + 1
    while ($j -lt $Lines.Count -and -not $Lines[$j].TrimEnd("`r").Trim()) { $j++ }
    while ($j -lt $Lines.Count) {
        $line = $Lines[$j].TrimEnd("`r")
        if (-not $line.Trim() -or $line -match '^#{1,6}([ \t]|$)') { break }
        $at = $j
        $j++
    }
    return $at
}

function Set-P20DesignLeadText {
    <#
      The text of a new note or spec with its lead section's first paragraph
      replaced by $Description -- the writers' half of "the section is never
      empty": NewDesign and MoveDesign -To Spec fill it from the description
      they write into the frontmatter. An empty description, or text with no
      lead heading, comes back unchanged, so the template's placeholder stays
      where there is nothing to say. LF in, LF out.
    #>
    param([string]$Text, [string]$Description)
    $words = ([string]$Description -replace "\r?\n", ' ').Trim()
    if (-not $words) { return $Text }
    $lines = [System.Collections.Generic.List[string]]::new()
    foreach ($l in ($Text -split "`n")) { $lines.Add($l) }
    $lead = Get-P20DesignLeadHeading
    $start = (Get-P20FrontEnd -Lines ([string[]]$lines)) + 1
    $at = -1
    for ($i = $start; $i -lt $lines.Count; $i++) {
        if ($lines[$i].TrimEnd() -ceq $lead) { $at = $i; break }
    }
    if ($at -lt 0) { return $Text }
    $first = $at + 1
    while ($first -lt $lines.Count -and -not $lines[$first].Trim()) { $first++ }
    $end = $first
    while ($end -lt $lines.Count -and $lines[$end].Trim() -and $lines[$end] -notmatch '^#{1,6}([ \t]|$)') { $end++ }
    if ($end -gt $first) { $lines.RemoveRange($first, $end - $first) }
    $insert = @($words)
    if ($first -eq $at + 1) { $insert = @('', $words) }
    if ($first -lt $lines.Count -and $lines[$first].Trim()) { $insert += '' }
    $lines.InsertRange($first, [string[]]$insert)
    return ($lines -join "`n")
}

function Add-P20DocsLineText {
    <#
      The text of a spec with its Docs line added -- the text half of
      MoveDesign -To Complete's writer, which reads the file and writes the
      answer back through Write-CardText. The line goes, with a blank line
      either side:
        1. under the title the title rule finds (Get-P20DesignTitleIndex): the
           leading `# ` heading, or the title line under `## Title`;
        2. else as the first line of the body, after the frontmatter;
        3. else, with neither, at the top.
      When the lead section (Get-P20DesignLeadHeading) opens the body there,
      the line goes under the lead's first paragraph instead
      (Get-P20DesignLeadEnd), so the lead stays the first thing after the title.
      Never above the frontmatter: a file that does not open with `---` has no
      id, and is no longer a design. Text that already carries a Docs line comes
      back unchanged. The answer is LF; the writer gives an edited file back
      the endings it had.
    #>
    param([string]$Text, [string]$DocsLine)
    $current = $Text -replace "`r`n", "`n"
    $stamp = [string](Get-P20Consts).design.docsLine
    if ($current -match ('(?m)^' + [regex]::Escape($stamp))) { return $current }
    return (Add-P20LineUnderTitleText -Text $current -Line $DocsLine)
}

function Add-P20LineUnderTitleText {
    <#
      The text with one line added where the title rule puts a line, a blank
      line either side: under the title Get-P20DesignTitleIndex finds, else as
      the first line of the body after the frontmatter, and under the lead's
      first paragraph when the lead section opens the body there
      (Get-P20DesignLeadEnd). The one placement rule the Docs line and the
      thread line share. The answer is LF.
    #>
    param([string]$Text, [string]$Line)
    $current = $Text -replace "`r`n", "`n"
    $lines = [System.Collections.Generic.List[string]]::new()
    foreach ($l in ($current -split "`n")) { $lines.Add($l) }
    $at = Get-P20DesignTitleIndex -Lines ([string[]]$lines)
    if ($at -lt 0) { $at = Get-P20FrontEnd -Lines ([string[]]$lines) }
    $at = Get-P20DesignLeadEnd -Lines ([string[]]$lines) -After $at
    $insert = @('', $Line)
    if ($at + 1 -lt $lines.Count -and $lines[$at + 1].Trim() -ne '') { $insert += '' }
    $lines.InsertRange($at + 1, [string[]]$insert)
    return ($lines -join "`n")
}

function Get-P20StampValue {
    # The text after a `**Stamp:**` on its own line, '' when the file has none or nothing follows it there.
    param([string]$Text, [string]$Stamp)
    $m = [regex]::Match($Text, '(?m)^' + [regex]::Escape($Stamp) + '[ \t]*([^\r\n]*?)[ \t]*\r?$')
    if ($m.Success) { return $m.Groups[1].Value.Trim() }
    return ''
}

function Get-P20DocsValue {
    # The path a spec's `> Docs:` line names, '' when it has none or the line is empty.
    param([string]$Text)
    $consts = Get-P20Consts
    $m = [regex]::Match($Text, [string]$consts.design.docsRegex)
    if ($m.Success) { return $m.Groups[1].Value }
    return ''
}

function Resolve-P20DesignState {
    <#
      The state rule over one design. -Note and -Spec say where each file is:
      'live' (design/ or spec/), 'archive' (the archive folder), or 'none'.
      -NoteText and -SpecText are the files' text, for the two stamps.

      Returns State, Outcome ('' unless an archived note without a spec says
      shipped or dropped), Mismatch (the two files disagree about where the
      design is -- the spec's folder wins), and Closed (the archived file's
      date: the spec's when the spec is archived, else the note's).
    #>
    param(
        [ValidateSet('live', 'archive', 'none')][string]$Note = 'none',
        [ValidateSet('live', 'archive', 'none')][string]$Spec = 'none',
        [string]$NoteText = '',
        [string]$SpecText = ''
    )
    $consts = Get-P20Consts
    $states = @($consts.design.states)     # Design, Spec, Complete, Archived
    $closedStamp = [string]$consts.stamps.closed
    $outcomeStamp = [string]$consts.stamps.outcome
    $outcomes = @($consts.design.outcomes)

    $state = $states[0]
    $mismatch = $false
    $specDropped = $false
    if ($Spec -eq 'archive') {
        $state = $states[2]
        if ($Note -eq 'live') { $mismatch = $true }
        # A spec archived with the dropped outcome was never built: Archived, not Complete.
        $specWord = (Get-P20StampValue -Text $SpecText -Stamp $outcomeStamp).ToLowerInvariant()
        if ($specWord -eq [string]$outcomes[1]) { $state = $states[3]; $specDropped = $true }
    }
    elseif ($Spec -eq 'live') {
        $state = $states[1]
        if ($Note -eq 'archive') { $mismatch = $true }
    }
    elseif ($Note -eq 'archive') {
        $state = $states[3]
    }

    $outcome = ''
    if ($specDropped) { $outcome = [string]$outcomes[1] }
    elseif ($state -eq $states[3]) {
        $word = (Get-P20StampValue -Text $NoteText -Stamp $outcomeStamp).ToLowerInvariant()
        if ($outcomes -contains $word) { $outcome = $word }
    }

    # Closed is a fact about a design that has REACHED an archive state: the
    # spec's date for Complete, the note's for Archived. A note archived before
    # its spec is still a Spec, and a Spec has no Closed date.
    $closed = ''
    if ($state -eq $states[2]) { $closed = Get-P20StampValue -Text $SpecText -Stamp $closedStamp }
    elseif ($state -eq $states[3]) {
        if ($specDropped) { $closed = Get-P20StampValue -Text $SpecText -Stamp $closedStamp }
        else { $closed = Get-P20StampValue -Text $NoteText -Stamp $closedStamp }
    }
    if ($closed) {
        $m = [regex]::Match($closed, '^\d{4}-\d{2}-\d{2}')
        if ($m.Success) { $closed = $m.Value } else { $closed = '' }
    }

    return [PSCustomObject]@{
        State    = $state
        Outcome  = $outcome
        Mismatch = $mismatch
        Closed   = $closed
    }
}

function Get-P20UnreadableReason {
    <#
      The short reason a file could not be read: the operating system's own
      words, with no path in them -- the agent's strerror. .NET wraps the OS's
      message (on macOS and Linux the innermost exception is "Permission
      denied"); where the only message names the file, as on Windows, the
      path is taken out of it.
    #>
    param([System.Exception]$Exception, [string]$Path = '')
    $e = $Exception
    while ($null -ne $e.InnerException) { $e = $e.InnerException }
    $msg = [string]$e.Message
    # The path as given, and as .NET spells it once it has normalised it
    # (relative made absolute, .. and doubled separators collapsed).
    $spellings = @()
    if ($Path) {
        $spellings += $Path
        try { $spellings += [System.IO.Path]::GetFullPath($Path) } catch { $null = $_ }
    }
    foreach ($p in $spellings) {
        if (-not $p) { continue }
        $msg = $msg.Replace("'$p'", '').Replace("`"$p`"", '').Replace($p, '')
    }
    # A last resort for a spelling not foreseen (a separator turned round, an
    # 8.3 name expanded): any quoted run holding a separator, and a bare
    # drive-letter path, are a path and come out.
    $msg = $msg -replace "\s*'[^']*[\\/][^']*'", ''
    $msg = $msg -replace '\s*"[^"]*[\\/][^"]*"', ''
    $msg = $msg -replace '\s*\b[A-Za-z]:[\\/]\S*', ''
    $msg = ($msg -replace '\s{2,}', ' ').Trim().TrimEnd('.').Trim()
    if (-not $msg) { $msg = $e.GetType().Name }
    return $msg
}

function Read-P20DesignFile {
    <#
      One design file's text, read as every design file is (UTF-8, a byte that
      is not UTF-8 replaced). Returns Text and Reason: Reason is '' when the
      file was read, else the short reason it could not be (Text is then $null).
      A file the disk will not hand over is the caller's to skip and name.
    #>
    param([string]$Path)
    try {
        return [PSCustomObject]@{ Text = [System.IO.File]::ReadAllText($Path); Reason = '' }
    }
    catch {
        return [PSCustomObject]@{ Text = $null; Reason = (Get-P20UnreadableReason -Exception $_.Exception -Path $Path) }
    }
}

function Format-P20SkippedLine {
    # The one line a design verb prints for a file it could not read and went on without.
    param([string]$Path, [string]$Reason)
    return "Note: $Path could not be read ($Reason); it was skipped."
}

function Write-P20SkippedNotes {
    # Each skipped file's line, once -- what a design verb says before it carries on.
    param([object[]]$Skipped = @())
    foreach ($s in @($Skipped)) {
        if ($null -eq $s) { continue }
        Write-Host (Format-P20SkippedLine -Path $s.Path -Reason $s.Reason) -ForegroundColor Yellow
    }
}

function Select-P20SkippedFile {
    <#
      The skipped file a person aimed at, or $null: one whose file name is
      what they typed, or -- in a live folder, never an archive -- whose stem
      is what they typed or the stem of a file of the design they picked.
    #>
    param([object[]]$Skipped = @(), [string]$Name = '', [object]$Design = $null)
    $stems = @()
    $wanted = "$Name".Trim()
    if ($wanted) { $stems += (Get-P20DesignStem -FileName $wanted).ToLowerInvariant() }
    if ($null -ne $Design) {
        foreach ($f in @($Design.Note, $Design.Spec)) {
            if ($null -ne $f) { $stems += (Get-P20DesignStem -FileName ([string]$f.Name)).ToLowerInvariant() }
        }
    }
    foreach ($s in @($Skipped)) {
        if ($null -eq $s) { continue }
        $leaf = (Split-Path -Leaf ([string]$s.Path))
        if ($wanted -and ($leaf -ieq $wanted)) { return $s }
        if ([string]$s.Where -eq 'archive') { continue }
        if ($stems -contains (Get-P20DesignStem -FileName $leaf).ToLowerInvariant()) { return $s }
    }
    return $null
}

function Select-P20UnpairedSkipped {
    <#
      The design is paired by id, and a skipped file's id cannot be read. So a
      design missing a half -- a note with no spec, or a spec with no note --
      cannot be told complete while the other half's folder (live or archive)
      holds a skipped file: it may be that half. Returns those files, or none.
    #>
    param([object[]]$Skipped = @(), [object]$Design = $null)
    if ($null -eq $Design) { return @() }
    $other = ''
    if ($null -ne $Design.Note -and $null -eq $Design.Spec) { $other = 'spec' }
    elseif ($null -eq $Design.Note -and $null -ne $Design.Spec) { $other = 'note' }
    if (-not $other) { return @() }
    return @(@($Skipped) | Where-Object { $null -ne $_ -and [string]$_.Kind -eq $other })
}

function Read-P20DesignTree {
    <#
      One tree -- a design/ and a spec/ side by side, each with its archive/ --
      read into designs grouped by id, the files that are NOT shown (no id, or
      an id two notes or two specs share), the files that could not be read at
      all, and which of the two folders exist.

      Returns Structure (@{ design; spec }), Designs (one object per id, in
      road order then by title), NotShown (@{ Path; Reason }) and Skipped
      (@{ Path; Reason; Kind; Where }: a file the disk would not hand over,
      with the operating system's short reason -- the agent's
      skipped: [{path, reason}] -- and which folder it was in).
      A skipped file is left out of everything else; the rest are read. A
      file's Path is relative to -Base, forward slashes, when -Base is given.

      -HubRoot is the hub, for a tree in it: each folder is listed by the
      hub's link rule (Get-P20HubFiles), as the agent's notes route lists it,
      so a note, or a whole folder, that is a link leading out of the hub is
      not read. OutOfHub names each one, as Format-P20OutOfHubLine writes it,
      for the verb to say. Without -HubRoot -- a repository, a Space's
      checkout -- the folders are read as the disk gives them.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'Base', Justification = 'Read inside the $rel scriptblock, which the rule does not follow.')]
    param(
        [Parameter(Mandatory = $true)][string]$DesignDir,
        [Parameter(Mandatory = $true)][string]$SpecDir,
        [string]$Base = '',
        [string]$HubRoot = ''
    )
    $consts = Get-P20Consts
    $archiveName = [string]$consts.folders.archive
    $states = @($consts.design.states)
    $threadRx = [regex]::new([string]$consts.studio.threadRegex)
    $docsRx = [regex]::new([string]$consts.design.docsRegex)

    $rel = {
        param([string]$Path)
        if (-not $Base) { return ($Path -replace '\\', '/') }
        $b = $Base.TrimEnd('\', '/')
        if ($Path.StartsWith($b, [System.StringComparison]::OrdinalIgnoreCase)) {
            return (($Path.Substring($b.Length).TrimStart('\', '/')) -replace '\\', '/')
        }
        return ($Path -replace '\\', '/')
    }

    $files = @()
    $skipped = @()
    $outOfHub = @()
    foreach ($spot in @(
            @{ Dir = $DesignDir; Kind = 'note'; Where = 'live' },
            @{ Dir = (Join-Path $DesignDir $archiveName); Kind = 'note'; Where = 'archive' },
            @{ Dir = $SpecDir; Kind = 'spec'; Where = 'live' },
            @{ Dir = (Join-Path $SpecDir $archiveName); Kind = 'spec'; Where = 'archive' })) {
        if (-not (Test-Path -LiteralPath $spot.Dir -PathType Container)) { continue }
        $listed = Get-P20DesignFolderFiles -Dir $spot.Dir -HubRoot $HubRoot
        $outOfHub += @($listed.Outside)
        foreach ($f in @($listed.Files | Sort-Object Name)) {
            if ($f.Name -ieq 'README.md') { continue }
            $read = Read-P20DesignFile -Path $f.FullName
            if ($read.Reason) {
                $skipped += [PSCustomObject]@{ Path = (& $rel $f.FullName); Reason = $read.Reason; Kind = $spot.Kind; Where = $spot.Where }
                continue
            }
            $text = $read.Text
            $files += [PSCustomObject]@{
                Path  = (& $rel $f.FullName)
                Full  = $f.FullName
                Name  = $f.Name
                Kind  = $spot.Kind
                Where = $spot.Where
                Text  = $text
                Id    = (Get-P20FileId -Text $text)
            }
        }
    }

    $notShown = @()
    $byId = [ordered]@{}
    foreach ($f in $files) {
        if (-not $f.Id) {
            $notShown += [PSCustomObject]@{ Path = $f.Path; Reason = 'no id' }
            continue
        }
        if (-not $byId.Contains($f.Id)) { $byId[$f.Id] = @() }
        $byId[$f.Id] += $f
    }

    $designs = @()
    foreach ($id in @($byId.Keys)) {
        $members = @($byId[$id])
        $notes = @($members | Where-Object { $_.Kind -eq 'note' })
        $specs = @($members | Where-Object { $_.Kind -eq 'spec' })
        $short = $id.Substring(0, [Math]::Min(8, $id.Length))
        $conflict = $false
        if ($notes.Count -gt 1) {
            $conflict = $true
            foreach ($n in $notes) { $notShown += [PSCustomObject]@{ Path = $n.Path; Reason = "$($notes.Count) notes carry the id $short" } }
        }
        if ($specs.Count -gt 1) {
            $conflict = $true
            foreach ($s in $specs) { $notShown += [PSCustomObject]@{ Path = $s.Path; Reason = "$($specs.Count) specs carry the id $short" } }
        }
        if ($conflict) { continue }

        $note = $null; $spec = $null
        if ($notes.Count -eq 1) { $note = $notes[0] }
        if ($specs.Count -eq 1) { $spec = $specs[0] }
        $noteWhere = 'none'; $specWhere = 'none'
        $noteText = ''; $specText = ''
        if ($note) { $noteWhere = $note.Where; $noteText = $note.Text }
        if ($spec) { $specWhere = $spec.Where; $specText = $spec.Text }
        $r = Resolve-P20DesignState -Note $noteWhere -Spec $specWhere -NoteText $noteText -SpecText $specText

        # The row's words come from the note when there is one (the design IS
        # the note; the spec is what it became), else from the spec.
        $lead = $note
        if (-not $lead) { $lead = $spec }
        $title = Get-P20DesignTitle -Text $lead.Text -Name $lead.Name
        $description = Get-P20FrontValue -Text $lead.Text -Key 'description'
        if ($null -eq $description) { $description = '' }
        $description = ([string]$description).Trim()
        $thread = ''
        foreach ($t in @($noteText, $specText)) {
            if ($thread) { break }
            $m = $threadRx.Match($t)
            if ($m.Success) { $thread = $m.Groups[1].Value }
        }
        $docs = ''
        if ($spec) {
            $m = $docsRx.Match($specText)
            if ($m.Success) { $docs = $m.Groups[1].Value }
        }

        $noteRow = $null; $specRow = $null
        if ($note) { $noteRow = [PSCustomObject]@{ Path = $note.Path; Name = $note.Name; Archived = ($note.Where -eq 'archive') } }
        if ($spec) { $specRow = [PSCustomObject]@{ Path = $spec.Path; Name = $spec.Name; Archived = ($spec.Where -eq 'archive') } }
        $designs += [PSCustomObject]@{
            Id          = $id
            Short       = $short
            State       = $r.State
            Outcome     = $r.Outcome
            Mismatch    = $r.Mismatch
            Closed      = $r.Closed
            Title       = $title
            Description = $description
            Thread      = $thread
            Docs        = $docs
            Note        = $noteRow
            Spec        = $specRow
        }
    }

    $order = @{}
    for ($i = 0; $i -lt $states.Count; $i++) { $order[[string]$states[$i]] = $i }
    $designs = @($designs | Sort-Object @{ Expression = { $order[[string]$_.State] } }, @{ Expression = { $_.Title.ToLowerInvariant() } })

    return [PSCustomObject]@{
        Structure = [PSCustomObject]@{
            design = [bool](Test-Path -LiteralPath $DesignDir -PathType Container)
            spec   = [bool](Test-Path -LiteralPath $SpecDir -PathType Container)
        }
        Designs  = $designs
        NotShown = @($notShown)
        Skipped  = @($skipped)
        OutOfHub = @($outOfHub)
    }
}

function Get-P20DesignFolderFiles {
    <#
      One design folder's *.md files: @{ Files = FileInfo[]; Outside = string[] }.
      With -HubRoot, by the hub's link rule (Get-P20HubFiles, said nothing --
      the verb names Outside itself); without, as the disk lists them.
    #>
    param([string]$Dir, [string]$HubRoot = '')
    if ($HubRoot) {
        $hub = Get-P20HubFiles -Folder $Dir -Root $HubRoot -Filter '*.md' -Quiet
        return @{ Files = @($hub.Files); Outside = @($hub.Outside) }
    }
    return @{ Files = @(Get-ChildItem -LiteralPath $Dir -Filter '*.md' -File); Outside = @() }
}

function Write-P20OutOfHubNotes {
    # Each design file or folder not read because it leads out of the hub,
    # once: a design/ that leads out is named, and not its archive/ again.
    param([string[]]$Paths = @())
    foreach ($p in @(Select-P20OutermostPath -Paths $Paths)) {
        Write-Host "Note: $(Format-P20OutOfHubLine -Path $p)" -ForegroundColor Yellow
    }
}

function Get-P20DesignStem {
    # A design file's stem: board-ideas.md and board-ideas.spec.md are both 'board-ideas'.
    param([string]$FileName)
    $s = $FileName
    if ($s.ToLowerInvariant().EndsWith('.md')) { $s = $s.Substring(0, $s.Length - 3) }
    if ($s.ToLowerInvariant().EndsWith('.spec')) { $s = $s.Substring(0, $s.Length - 5) }
    return $s
}

function Select-P20Design {
    <#
      The designs a person meant by what they typed -- the ONE rule MoveDesign
      and NewPrompt -Design both ask (an id is accepted
      as any unique prefix of four or more). Something shaped like an id (four
      or more hex digits and hyphens) is matched as an id prefix first; else, or
      when no id starts with it, it is matched against each design's note and
      spec by file name and by stem, ignoring case. Returns every match: none
      and several are the caller's to refuse.
    #>
    param([object[]]$Designs = @(), [string]$Name)
    $wanted = "$Name".Trim()
    $wantedLower = $wanted.ToLowerInvariant()
    $found = @()
    if ($wantedLower -match '^[0-9a-f-]{4,}$') {
        $found = @($Designs | Where-Object { $_ -and $_.Id.ToLowerInvariant().StartsWith($wantedLower) })
    }
    if ($found.Count -eq 0) {
        $wantedStem = (Get-P20DesignStem -FileName $wanted).ToLowerInvariant()
        $found = @($Designs | Where-Object {
                $names = @()
                if ($_.Note) { $names += $_.Note.Name.ToLowerInvariant(); $names += (Get-P20DesignStem -FileName $_.Note.Name).ToLowerInvariant() }
                if ($_.Spec) { $names += $_.Spec.Name.ToLowerInvariant(); $names += (Get-P20DesignStem -FileName $_.Spec.Name).ToLowerInvariant() }
                ($names -contains $wantedLower) -or ($names -contains $wantedStem)
            })
    }
    return $found
}

# -- The design a CARD names (C3) ----------------------------------------
# A card carries one header line under its `> Template:` line naming the design
# it was worked against: `> Design: [<title>](<link>) <id>`, which NewPrompt
# -Design writes; and the corpus has a hand-written `> Spec: [<title>](<link>)
# <words>` on 16 cards, which is read as written and never rewritten. The token
# is consts.json tokens.design, the pattern design.cardLineRegex. The agent's
# card_design (agent/core/parsers.py) is the other reader, and the two are held
# to one table, Tests/fixtures/parsers/design-lines.json.

function Get-P20CardDesign {
    <#
      The design a card's text names, or $null: Kind (design or spec), Title,
      Link, Id (the design's id when the first word after the link is one, else
      '') and Note (the rest of those words). A card names ONE design: its first
      Design line, else its first Spec line. An empty line names nothing.
    #>
    param([AllowEmptyString()][string]$Text)
    $consts = Get-P20Consts
    $lineRx = [regex]::new([string]$consts.design.cardLineRegex)
    $idRx = [regex]::new([string]$consts.design.idRegex)
    $split = [regex]::new('[ \t]+')
    $found = @{}
    foreach ($m in $lineRx.Matches("$Text")) {
        $kind = $m.Groups[1].Value.ToLowerInvariant()
        if ($found.ContainsKey($kind)) { continue }
        $hasLink = ($m.Groups[2].Success -or $m.Groups[3].Success)
        $title = $m.Groups[2].Value.Trim()
        $link = $m.Groups[3].Value.Trim()
        $words = $m.Groups[4].Value.Trim()
        $parts = $split.Split($words, 2)
        $id = ''
        $note = $words
        if ($parts[0] -and $idRx.IsMatch($parts[0])) {
            $id = $parts[0]
            $note = ''
            if ($parts.Count -gt 1) { $note = $parts[1].Trim() }
        }
        if (-not $hasLink -and -not $id) { $title = $words; $note = '' }
        if (-not ($title -or $link -or $id -or $note)) { continue }
        $found[$kind] = [PSCustomObject]@{ Kind = $kind; Title = $title; Link = $link; Id = $id; Note = $note }
    }
    if ($found.ContainsKey('design')) { return $found['design'] }
    if ($found.ContainsKey('spec')) { return $found['spec'] }
    return $null
}

function New-P20DesignLine {
    <#
      The `> Design:` line NewPrompt -Design writes. The title is the design's
      own (its first heading); a square bracket in it would end the link, so it
      is written as a round one. The id is the design's whole id.
    #>
    param([string]$Title, [string]$Link, [string]$Id)
    $safe = ("$Title" -replace '\[', '(' -replace '\]', ')').Trim()
    return "$((Get-P20Consts).tokens.design) [$safe]($Link) $Id"
}
