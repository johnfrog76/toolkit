<#
.SYNOPSIS
    One rule for a link in the hub: a link inside the hub is followed, and a
    link that leads out of the hub is not. Dot-source it.

.DESCRIPTION
    Not a command -- no alias, no menu row, no help entry of its own.

    The agent's routes read a hub file through `is_hub_file` and `hub_files`
    (agent/core/config.py): an entry is the hub's when its REAL path -- every
    link resolved, in the entry and in every folder above it -- is inside the
    real hub root. This file is the same rule for the terminal's verbs, so a
    Space's current/ or the hub's org.json kept as a link to a place outside
    the hub reads the same in Status as on the board, and in OrgChart as on
    the Org page. Tests/fixtures/hub-links/table.json holds both halves to one
    table of cases.

    "Leads out of the hub" means: the path is under the hub root as written,
    and its real path is not. A folder that is not under the hub as written --
    a test's own folder, a path a verb was handed -- is not the hub's, and this
    rule has nothing to say about it.

    The real path is worked out one segment at a time, following each link as
    it is met, the way realpath does: a link's target comes from
    `(Get-Item).Target`, which both Windows PowerShell 5.1 (a symbolic link or
    a junction) and PowerShell 7 answer; `LinkTarget`, `ResolveLinkTarget` and
    `GetRelativePath` are not there on 5.1. So `/var` -> `/private/var` on
    macOS is resolved on both sides, and a hub root reached through a link is
    still the hub.

    Paths are compared as the agent compares them: letter case exact, except on
    Windows, where case is ignored (Python's normcase). A real path keeps the
    case it was typed in, on both sides, so a link that names the hub in another
    letter case is not inside it -- in both halves alike.

        . (Join-Path $PSScriptRoot 'Resolve-HubLink.ps1')

.NOTES
    PowerShell 5.1 compatible (ASCII only).
#>

function Get-P20LinkTarget {
    # The text a link holds, or '' for an entry that is not a link (a reparse
    # point of another kind, on Windows, has no Target).
    param([string]$Path)
    try { $item = Get-Item -LiteralPath $Path -Force -ErrorAction Stop }
    catch { return '' }
    if (-not $item.PSObject.Properties['Target']) { return '' }
    foreach ($t in @($item.Target)) { if ($t) { return [string]$t } }
    return ''
}

function Resolve-P20RealPath {
    <#
        The real path of -Path: every link along it resolved, as realpath does,
        or $null when something along it is not there (a broken link, a missing
        folder) or the links go round in a circle. A relative path is taken
        from the current location. Never throws.
    #>
    param([AllowEmptyString()][AllowNull()][string]$Path)
    if (-not $Path) { return $null }
    try {
        if (-not [System.IO.Path]::IsPathRooted($Path)) {
            $here = (Get-Location -PSProvider FileSystem).ProviderPath
            $Path = [System.IO.Path]::Combine($here, $Path)
        }
        $current = [System.IO.Path]::GetPathRoot($Path)
        if (-not $current) { return $null }
        $rest = New-Object 'System.Collections.Generic.List[string]'
        foreach ($s in ($Path.Substring($current.Length) -split '[\\/]')) { if ($s) { $rest.Add($s) } }
        $hops = 0
        while ($rest.Count -gt 0) {
            $seg = $rest[0]
            $rest.RemoveAt(0)
            if ($seg -eq '.') { continue }
            if ($seg -eq '..') {
                $up = [System.IO.Path]::GetDirectoryName($current)
                if ($up) { $current = $up }
                continue
            }
            $next = [System.IO.Path]::Combine($current, $seg)
            # The entry itself, not what it points at: a link reports itself.
            $attrs = [System.IO.File]::GetAttributes($next)
            if (($attrs -band [System.IO.FileAttributes]::ReparsePoint) -eq 0) { $current = $next; continue }
            $target = Get-P20LinkTarget -Path $next
            if (-not $target) { $current = $next; continue }
            $hops++
            if ($hops -gt 40) { return $null }
            if ([System.IO.Path]::IsPathRooted($target)) {
                $current = [System.IO.Path]::GetPathRoot($target)
                $target = $target.Substring($current.Length)
            }
            $parts = @($target -split '[\\/]' | Where-Object { $_ })
            for ($i = $parts.Count - 1; $i -ge 0; $i--) { $rest.Insert(0, $parts[$i]) }
        }
        if (-not ([System.IO.File]::Exists($current) -or [System.IO.Directory]::Exists($current))) { return $null }
        return $current
    }
    catch { return $null }
}

function Test-P20PathWithin {
    <#
        Is -Path inside -Root, by whole segments? -OrSame counts the root itself.
        Both are taken as written: pass real paths to compare real paths.
    #>
    param([string]$Path, [string]$Root, [switch]$OrSame)
    if (-not $Path -or -not $Root) { return $false }
    $sep = [System.IO.Path]::DirectorySeparatorChar
    if ($sep -eq [char]92) { $Path = $Path.Replace('/', '\'); $Root = $Root.Replace('/', '\') }
    $p = $Path.TrimEnd($sep)
    $r = $Root.TrimEnd($sep)
    $cmp = [System.StringComparison]::Ordinal
    if ($sep -eq [char]92) { $cmp = [System.StringComparison]::OrdinalIgnoreCase }
    if ([string]::Equals($p, $r, $cmp)) { return [bool]$OrSame }
    return $p.StartsWith($r + $sep, $cmp)
}

function Get-P20HubLinkRoot {
    # The hub a verb measures against: the one resolver's answer when it is
    # loaded, else the module's resolved promptsRoot, else '' (no hub -- the
    # rule then says nothing).
    if (Get-Command Get-P20PromptsRoot -ErrorAction SilentlyContinue) { return [string](Get-P20PromptsRoot) }
    if ($global:P20Config -and $global:P20Config.PromptsRoot) { return [string]$global:P20Config.PromptsRoot }
    return ''
}

function Get-P20HubLinkState {
    <#
        Where -Path stands against the hub -Root:

          missing  nothing there (a broken link reads as nothing), or not a
                   file (a folder, with -Folder: not a folder);
          outside  under the hub as written, and its real path is not inside
                   the real hub (a folder may BE the hub root): a link that
                   leads out of the hub;
          ok       anything else.

        With no -Root, nothing is outside. Never throws.
    #>
    param([AllowEmptyString()][string]$Path, [AllowEmptyString()][string]$Root, [switch]$Folder)
    $real = Resolve-P20RealPath -Path $Path
    if (-not $real) { return 'missing' }
    if ($Folder) { if (-not [System.IO.Directory]::Exists($real)) { return 'missing' } }
    elseif (-not [System.IO.File]::Exists($real)) { return 'missing' }
    if (-not (Test-P20UnderHub -Path $Path -Root $Root -OrSame:$Folder)) { return 'ok' }
    $realRoot = Resolve-P20RealPath -Path $Root
    if ($realRoot -and (Test-P20PathWithin -Path $real -Root $realRoot -OrSame:$Folder)) { return 'ok' }
    return 'outside'
}

function Test-P20UnderHub {
    # Is -Path under the hub -Root as written (the root itself with -OrSame)?
    param([string]$Path, [string]$Root, [switch]$OrSame)
    if (-not $Path -or -not $Root) { return $false }
    try { return (Test-P20PathWithin -Path ([System.IO.Path]::GetFullPath($Path)) -Root ([System.IO.Path]::GetFullPath($Root)) -OrSame:$OrSame) }
    catch { return $false }
}

function Get-P20HubWriteState {
    <#
        Where a WRITE to -Path would land, against the hub -Root: `outside`
        when -Path is under the hub as written and the file the write would
        create or change is not inside the real hub, else `ok`. A link is
        followed to its end even when the end is not there yet -- a broken
        link's write creates its target -- and a link whose end cannot be
        worked out reads as outside. With no -Root, nothing is outside.
    #>
    param([AllowEmptyString()][string]$Path, [AllowEmptyString()][string]$Root)
    if (-not $Root -or -not (Test-P20UnderHub -Path $Path -Root $Root)) { return 'ok' }
    $realRoot = Resolve-P20RealPath -Path $Root
    if (-not $realRoot) { return 'outside' }
    try {
        $p = [System.IO.Path]::GetFullPath($Path)
        $hops = 0
        while ($true) {
            $attrs = $null
            try { $attrs = [System.IO.File]::GetAttributes($p) } catch { $attrs = $null }
            if ($null -eq $attrs -or ($attrs -band [System.IO.FileAttributes]::ReparsePoint) -eq 0) { break }
            $target = Get-P20LinkTarget -Path $p
            if (-not $target) { break }
            $hops++
            if ($hops -gt 40) { return 'outside' }
            if (-not [System.IO.Path]::IsPathRooted($target)) { $target = [System.IO.Path]::Combine([System.IO.Path]::GetDirectoryName($p), $target) }
            $p = $target
        }
        $real = Resolve-P20RealPath -Path $p
        if (-not $real) {
            $parent = Resolve-P20RealPath -Path ([System.IO.Path]::GetDirectoryName($p))
            if (-not $parent) { return 'outside' }
            $real = [System.IO.Path]::Combine($parent, [System.IO.Path]::GetFileName($p))
        }
        if (Test-P20PathWithin -Path $real -Root $realRoot) { return 'ok' }
        return 'outside'
    }
    catch { return 'outside' }
}

function Format-P20OutOfHubLine {
    # The one sentence a verb says about such a link, naming it.
    param([string]$Path)
    return "$Path is a link that leads out of the hub; not followed."
}

function Get-P20HubFiles {
    <#
        The files of -Folder's own listing that the hub rule takes, as the
        agent's `hub_files` does: a plain file when the folder itself is inside
        the hub, and a link when its real path is a file inside the hub. Returns
        @{ Files = FileInfo[]; Outside = string[] } -- Outside names the folder,
        when it leads out of the hub, and each link in it that does. -Filter is
        Get-ChildItem's. With no -Root, or a folder that is not under the hub
        as written, the listing as the disk gives it.
        Unless -Quiet, each name in Outside is said once as a warning.
    #>
    param(
        [AllowEmptyString()][string]$Folder,
        [AllowEmptyString()][string]$Root = '',
        [string]$Filter = '*',
        [switch]$Quiet
    )
    $out = @{ Files = @(); Outside = @() }
    if (-not $Folder -or -not (Test-Path -LiteralPath $Folder -PathType Container)) { return $out }
    $listed = @(Get-ChildItem -LiteralPath $Folder -Filter $Filter -File -ErrorAction SilentlyContinue)
    if (-not $Root -or -not (Test-P20UnderHub -Path $Folder -Root $Root -OrSame)) { $out.Files = $listed; return $out }
    $folderOk = ((Get-P20HubLinkState -Path $Folder -Root $Root -Folder) -ne 'outside')
    if (-not $folderOk) { $out.Outside += $Folder }
    $realRoot = Resolve-P20RealPath -Path $Root
    $files = @()
    foreach ($f in $listed) {
        if (($f.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -eq 0) {
            if ($folderOk) { $files += $f }
            continue
        }
        $real = Resolve-P20RealPath -Path $f.FullName
        if (-not $real -or -not [System.IO.File]::Exists($real)) { continue }
        if ($realRoot -and (Test-P20PathWithin -Path $real -Root $realRoot)) { $files += $f }
        else { $out.Outside += $f.FullName }
    }
    $out.Files = $files
    if (-not $Quiet) { foreach ($o in $out.Outside) { Write-Warning (Format-P20OutOfHubLine -Path $o) } }
    return $out
}
