#
# The byte contract for a CONFIG file this tool writes -- config.local.json and
# the hub's hub.json.
#
# NOT a runnable verb: this file is DOT-SOURCED, by the scripts that write a
# config or org file (and Sync, for the temp-file name) and by their suites.
#
# WHY IT IS NOT Write-CardText. Scripts/Write-CardText.ps1 is the contract for a
# CARD -- a document in the user's hub, written once and edited in place, whose
# rule is "created is LF, edited keeps what it had". A config file is not a
# document: it is parsed at every import by three halves, it is rewritten whole
# on every change rather than appended to, and a half-written one is a toolkit
# that will not load. So it needs two things a card does not:
#
#   1. ATOMIC REPLACEMENT. Write a sibling temp file, then rename over the
#      target. [System.IO.File]::WriteAllText truncates first and writes second;
#      a crash, a full disk or a Ctrl-C in between leaves an empty
#      config.local.json, and the next import warns "Failed to parse" and falls
#      back to defaults -- which on this tool means the wrong org and the wrong
#      hub. A rename is the one filesystem operation that cannot be half done.
#
#   2. DETERMINISTIC SERIALISATION. ConvertTo-Json is not one format: Windows
#      PowerShell 5.1 indents with four spaces and escapes every non-ASCII
#      character to \uXXXX, PowerShell 7 indents with two and does not. The same
#      -Set from the two hosts this package supports would produce two different
#      files, and on a hub with storeSync: git that is a whole-file diff per
#      machine -- the exact shape a closed stamp's bytes once had
#      on the card side. ConvertTo-P20ConfigJson below writes ONE format on both:
#      two-space indent, LF, the key order it was given.
#
# The BYTES themselves still come from one place. The temp file is written with
# Write-CardText -New -- UTF-8, no BOM, LF -- so "how this package puts text on
# disk" has exactly one implementation and this file only adds the rename.
#
# Two-space indent because that is what docs/CONFIGURATION.md's example shows and
# what the file a person hand-wrote already looks like; a formatter that
# reflowed it on first touch would make every subsequent diff unreadable.
#
# PowerShell 5.1 clean: no ternary, no null-coalescing, ASCII hyphens only.
#

if (-not (Test-Path Function:\Write-CardText)) {
    . (Join-Path $PSScriptRoot 'Write-CardText.ps1')
}

function ConvertTo-P20ConfigJson {
    <#
        One JSON text for a config object, the same on 5.1 and 7.

        Takes a PSCustomObject / hashtable / array / scalar tree and returns a
        string with no trailing newline -- the caller adds one. Key order is the
        order the object carries, which for a PSCustomObject read back from disk
        is the order it was written in, so a sparse patch keeps the shape its
        author gave it.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0)][AllowNull()]$Value,
        [int]$Depth = 0
    )

    $indent = '  '
    $pad = $indent * $Depth
    $padInner = $indent * ($Depth + 1)

    if ($null -eq $Value) { return 'null' }
    if ($Value -is [bool]) {
        if ($Value) { return 'true' }
        return 'false'
    }
    if ($Value -is [int] -or $Value -is [long] -or $Value -is [double] -or $Value -is [decimal]) {
        return ([string]$Value)
    }
    if ($Value -is [string]) { return (ConvertTo-P20JsonString $Value) }

    if ($Value -is [System.Collections.IDictionary]) {
        $keys = @($Value.Keys)
        if ($keys.Count -eq 0) { return '{}' }
        $lines = @()
        foreach ($k in $keys) {
            $lines += "$padInner$(ConvertTo-P20JsonString ([string]$k)): $(ConvertTo-P20ConfigJson $Value[$k] -Depth ($Depth + 1))"
        }
        return "{`n" + ($lines -join ",`n") + "`n$pad}"
    }

    if ($Value -is [System.Management.Automation.PSCustomObject]) {
        $props = @($Value.PSObject.Properties)
        if ($props.Count -eq 0) { return '{}' }
        $lines = @()
        foreach ($p in $props) {
            $lines += "$padInner$(ConvertTo-P20JsonString $p.Name): $(ConvertTo-P20ConfigJson $p.Value -Depth ($Depth + 1))"
        }
        return "{`n" + ($lines -join ",`n") + "`n$pad}"
    }

    if ($Value -is [System.Collections.IEnumerable]) {
        $items = @($Value)
        if ($items.Count -eq 0) { return '[]' }
        $lines = @()
        foreach ($item in $items) {
            $lines += "$padInner$(ConvertTo-P20ConfigJson $item -Depth ($Depth + 1))"
        }
        return "[`n" + ($lines -join ",`n") + "`n$pad]"
    }

    return (ConvertTo-P20JsonString ([string]$Value))
}

function ConvertTo-P20JsonString {
    <#
        One JSON string literal. The escape set is JSON's own minimum -- quote,
        backslash and the C0 controls -- and nothing else: a non-ASCII character
        is written as itself, in UTF-8, which 5.1's ConvertTo-Json would have
        turned into \uXXXX and 7's would not.
    #>
    param([Parameter(Mandatory = $true)][AllowEmptyString()][string]$Text)

    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append('"')
    foreach ($ch in $Text.ToCharArray()) {
        $code = [int]$ch
        if ($ch -eq '"') { [void]$sb.Append('\"') }
        elseif ($ch -eq '\') { [void]$sb.Append('\\') }
        elseif ($ch -eq "`n") { [void]$sb.Append('\n') }
        elseif ($ch -eq "`r") { [void]$sb.Append('\r') }
        elseif ($ch -eq "`t") { [void]$sb.Append('\t') }
        elseif ($code -eq 8) { [void]$sb.Append('\b') }
        elseif ($code -eq 12) { [void]$sb.Append('\f') }
        elseif ($code -lt 32) { [void]$sb.Append('\u' + $code.ToString('x4')) }
        else { [void]$sb.Append($ch) }
    }
    [void]$sb.Append('"')
    return $sb.ToString()
}

function Get-P20ConfigReplacePolicy {
    <#
        How hard a replacement tries before it gives up: the waits, in milliseconds, between
        attempts, so one more attempt than there are waits. A reader that has the target open for
        a moment (the agent reads the configuration on every request) makes Windows refuse the
        replacement for the length of that read; a few short, growing waits outlast it. A
        function and not a script variable: a script that dot-sources this file and a child
        script that calls the writer do not share script scope.
    #>
    return @{ WaitsMs = @(50, 100, 200, 400) }
}

function Get-P20WriteFailureSentence {
    <#
        The one sentence a writer says when it could not put its file down.
        Config's writer and Staff's both say it, so the wording lives here.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Reason,
        [bool]$Existed = $true
    )
    $was = 'there is still no file'
    if ($Existed) { $was = 'the file is as it was' }
    return "Could not write $Path ($Reason); $was."
}

function Get-P20WriteRefusalHint {
    <# The hint under a refused config write: what a person does next. One wording for every caller. #>
    return 'Close the program that has it open, or check that its folder can be written, then run the same command again.'
}

function Get-P20ConfigTempSuffix {
    <# The ending of every temp file a replacing writer leaves beside its target. One spelling, read by every writer and by Sync. #>
    return '.p20tmp'
}

function Get-P20ConfigTempPathspec {
    <# A git pathspec that matches those temp files at any depth, for a caller that stages with `-A` and must leave them out. #>
    return ':(exclude)*' + (Get-P20ConfigTempSuffix)
}

function New-P20ConfigTempPath {
    <# A temp name no other writer shares: beside the target (one volume), unique per call. #>
    param([Parameter(Mandatory = $true)][string]$Path)
    $suffix = [guid]::NewGuid().ToString('N').Substring(0, 8)
    return "$Path.$PID.$suffix$(Get-P20ConfigTempSuffix)"
}

function Get-P20InnermostException {
    <# The exception at the bottom of the chain: the operating system's reason, not a wrapper's. #>
    param([Parameter(Mandatory = $true)]$Exception)
    $inner = $Exception
    while ($inner.InnerException) { $inner = $inner.InnerException }
    return $inner
}

function Install-P20TempFile {
    <#
        Put a finished temp file over its target, or say why not. The one replacement step for
        every file this package writes whole: Write-ConfigJson and Staff both end here.

        The temp file is whole only when its writer returned AND it holds exactly -ExpectedBytes
        (-1 skips the length check): a write that failed part way leaves a part of the text there,
        and that is never put in place of anything. -WriteFailure is the exception the temp
        write threw, if it did. The replacement is File.Replace where the target exists, File.Move
        where it does not; one the OS refuses -- on Windows, the target open elsewhere -- is tried
        again after each wait of Get-P20ConfigReplacePolicy. On failure the temp file is removed, the
        target is untouched, and the throw carries Get-P20WriteFailureSentence with the innermost
        exception's message.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Inner helper; the calling verb owns the ShouldProcess decision.')]
    param(
        [Parameter(Mandatory = $true)][string]$Temp,
        [Parameter(Mandatory = $true)][string]$Path,
        [long]$ExpectedBytes = -1,
        $WriteFailure = $null
    )

    $waits = @((Get-P20ConfigReplacePolicy).WaitsMs)
    $failure = $null
    if ($WriteFailure) { $failure = Get-P20InnermostException $WriteFailure }
    $written = $false
    $tempReady = $false
    $replacing = $false
    if (-not $failure) {
        try {
            $tempReady = (Test-Path -LiteralPath $Temp -PathType Leaf)
            if ($tempReady -and $ExpectedBytes -ge 0) { $tempReady = ((Get-Item -LiteralPath $Temp -Force).Length -eq $ExpectedBytes) }
            if (-not $tempReady) { throw (New-Object System.IO.IOException 'the temp file does not hold the text that was written to it') }
            for ($attempt = 0; $attempt -le $waits.Count; $attempt++) {
                $failure = $null
                try {
                    # Asked again each time: another writer may have made the file in between.
                    $replacing = (Test-Path -LiteralPath $Path -PathType Leaf)
                    if ($replacing) {
                        [System.IO.File]::Replace($Temp, $Path, [NullString]::Value)
                    }
                    else {
                        [System.IO.File]::Move($Temp, $Path)
                    }
                    $written = $true
                    break
                }
                catch {
                    $failure = Get-P20InnermostException $_.Exception
                    $retryable = ($failure -is [System.IO.IOException]) -or ($failure -is [System.UnauthorizedAccessException])
                    if (-not $retryable -or $attempt -ge $waits.Count) { break }
                    Start-Sleep -Milliseconds $waits[$attempt]
                }
            }
        }
        catch { $failure = Get-P20InnermostException $_.Exception }
    }
    if ($written) { return }
    if (-not $failure) { $failure = New-Object System.InvalidOperationException 'the replacement did not run' }
    # A replacement that fails part way can leave the target gone and the new bytes in the
    # temp file: put them in place rather than delete the only copy. Only after a whole temp
    # file and a failed replacement of a file that was there.
    if ($tempReady -and $replacing -and -not (Test-Path -LiteralPath $Path -PathType Leaf) -and (Test-Path -LiteralPath $Temp -PathType Leaf)) {
        try { [System.IO.File]::Move($Temp, $Path); return }
        catch { throw (Get-P20WriteFailureSentence -Path $Path -Reason ("$($failure.Message); the new text is kept in $Temp") -Existed $false) }
    }
    Remove-Item -LiteralPath $Temp -Force -ErrorAction SilentlyContinue
    $stillThere = Test-Path -LiteralPath $Path -PathType Leaf
    throw (Get-P20WriteFailureSentence -Path $Path -Reason $failure.Message -Existed $stillThere)
}

function Write-ConfigJson {
    <#
        Replace a config file with the serialised object, atomically.

        Temp sibling (same directory, so the replacement never crosses a volume,
        and a name unique to this write), written through Write-CardText -New for
        the bytes, then put over the target: File.Replace where the target exists,
        File.Move where it does not. A replacement the OS refuses -- on Windows,
        the target open elsewhere -- is tried a few times with a short wait, then
        stated: the temp file is removed, the target is untouched, and the throw
        carries Get-P20WriteFailureSentence. The directory is created if it is not
        there, which is how a first config.local.json appears.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Inner helper; the calling verb owns the ShouldProcess decision.')]
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)]$Value
    )

    $dir = Split-Path -Parent $Path
    if ($dir -and -not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
    }
    # A Windows 8.3 short path that Test-Path accepts is refused by the move ("An object
    # at the specified path `C:\Users\<name>~1.<domain>` does not exist."), so the folder
    # is named in its long form first. The hub's path already is (Resolve-P20HubPath);
    # config.local.json sits under the package, whose path is wherever the module
    # was imported from. Resolve-HubConfig.ps1 defines the expansion; a
    # caller that dot-sourced only this file writes exactly as before.
    if ($dir -and (Get-Command ConvertTo-P20LongPath -ErrorAction SilentlyContinue)) {
        $longDir = ConvertTo-P20LongPath -Path $dir
        if ($longDir -ne $dir) { $Path = Join-Path $longDir (Split-Path -Leaf $Path) }
    }

    $text = (ConvertTo-P20ConfigJson $Value) + "`n"
    $temp = New-P20ConfigTempPath -Path $Path
    # The byte count the temp file must have, worked out as Write-CardText -New writes it:
    # UTF-8 with no BOM, line endings LF.
    $expectedBytes = (New-Object System.Text.UTF8Encoding $false).GetByteCount(($text -replace "`r`n", "`n"))
    $writeFailure = $null
    try { Write-CardText -Path $temp -Content $text -New }
    catch { $writeFailure = Get-P20InnermostException $_.Exception }
    Install-P20TempFile -Temp $temp -Path $Path -ExpectedBytes $expectedBytes -WriteFailure $writeFailure
}
