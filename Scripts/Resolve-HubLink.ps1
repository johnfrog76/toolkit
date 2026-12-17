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

    Paths are compared as the agent compares them (`path_within`): as written
    first -- letter case exact, except on Windows, where case is ignored
    (Python's normcase) -- and, when that says no, again in the case the disk
    reports. Get-P20DiskCasePath spells each segment the way its folder's
    listing does, so a hub root typed `.../HUB` for a folder named `hub` still
    holds a link to a file inside it, written in the real case, on a disk that
    ignores case; where two entries differ only by case, the typed one stays.
    Before either comparison `.` and `..` are taken out of both paths, and a
    path is split on this platform's separators only, as Python's Path.parts
    splits it: on macOS and Linux `hub\x` is a folder beside the hub.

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

function Split-P20PathSegment {
    # The names along -Path, split on this platform's separators only, as
    # Python's Path.parts splits: on macOS and Linux a backslash is an ordinary
    # character in a name, so `hub\x` is one folder, not two.
    param([AllowEmptyString()][AllowNull()][string]$Path)
    if (-not $Path) { return @() }
    $seps = [char[]]@([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar)
    return @($Path.Split($seps) | Where-Object { $_ })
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
        foreach ($s in (Split-P20PathSegment -Path $Path.Substring($current.Length))) { $rest.Add($s) }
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
            $parts = @(Split-P20PathSegment -Path $target)
            for ($i = $parts.Count - 1; $i -ge 0; $i--) { $rest.Insert(0, $parts[$i]) }
        }
        if (-not ([System.IO.File]::Exists($current) -or [System.IO.Directory]::Exists($current))) { return $null }
        return $current
    }
    catch { return $null }
}

function Get-P20DiskCasePath {
    <#
        -Path with each folder and file along it spelled as its folder's
        listing spells it: the agent's `disk_case`. A segment keeps its own
        spelling when the listing holds it exactly, or when the listing holds
        no other entry -- or more than one -- that differs from it only by
        letter case: a disk that respects case may keep `hub` and `Hub` side by
        side, and then the one typed is the one meant. Once a segment is not
        there, it and every segment after it are kept as written. Nothing is
        asked of the disk beyond its listings. Never throws.
    #>
    param([AllowEmptyString()][AllowNull()][string]$Path)
    if (-not $Path) { return $Path }
    try {
        $current = [System.IO.Path]::GetPathRoot($Path)
        if (-not $current) { return $Path }
        $listing = $true
        foreach ($seg in (Split-P20PathSegment -Path $Path.Substring($current.Length))) {
            $name = $seg
            if ($listing) {
                $names = $null
                try { $names = @([System.IO.Directory]::GetFileSystemEntries($current) | ForEach-Object { [System.IO.Path]::GetFileName($_) }) }
                catch { $names = $null }
                if ($null -eq $names) { $listing = $false }
                else {
                    $exact = $false
                    $hits = @()
                    $key = $seg.Normalize()
                    foreach ($n in $names) {
                        if ([string]::Equals($n, $seg, [System.StringComparison]::Ordinal)) { $exact = $true; break }
                        if ([string]::Equals($n.Normalize(), $key, [System.StringComparison]::OrdinalIgnoreCase)) { $hits += $n }
                    }
                    if (-not $exact) {
                        if ($hits.Count -eq 1) { $name = $hits[0] } else { $listing = $false }
                    }
                }
            }
            $current = [System.IO.Path]::Combine($current, $name)
        }
        return $current
    }
    catch { return $Path }
}

function Test-P20PathWithinAsWritten {
    # Test-P20PathWithin's first comparison: the two paths as they are spelled.
    param([string]$Path, [string]$Root, [switch]$OrSame)
    $sep = [System.IO.Path]::DirectorySeparatorChar
    if ($sep -eq [char]92) { $Path = $Path.Replace('/', '\'); $Root = $Root.Replace('/', '\') }
    $p = $Path.TrimEnd($sep)
    $r = $Root.TrimEnd($sep)
    $cmp = [System.StringComparison]::Ordinal
    if ($sep -eq [char]92) { $cmp = [System.StringComparison]::OrdinalIgnoreCase }
    if ([string]::Equals($p, $r, $cmp)) { return [bool]$OrSame }
    return $p.StartsWith($r + $sep, $cmp)
}

function Test-P20PathWithin {
    <#
        Is -Path inside -Root, by whole segments? -OrSame counts the root itself.
        Both are taken as given, `.` and `..` aside (removed from each by
        GetFullPath, as the agent's normpath does): pass real paths to compare
        real paths. A path is split on this platform's separators only
        (Split-P20PathSegment). Compared
        as written first, then -- when that says no -- in the case the disk
        reports (Get-P20DiskCasePath), as the agent's `path_within` does. Where
        case is already ignored (Windows) the second can only agree with the
        first.
    #>
    param([string]$Path, [string]$Root, [switch]$OrSame)
    if (-not $Path -or -not $Root) { return $false }
    # `.` and `..` taken out of both first, without asking the disk, as the
    # agent's os.path.normpath does: /x/HUB/../out/f is never inside /x/hub.
    try {
        $Path = [System.IO.Path]::GetFullPath($Path)
        $Root = [System.IO.Path]::GetFullPath($Root)
    }
    catch { return $false }
    if (Test-P20PathWithinAsWritten -Path $Path -Root $Root -OrSame:$OrSame) { return $true }
    return (Test-P20PathWithinAsWritten -Path (Get-P20DiskCasePath -Path $Path) -Root (Get-P20DiskCasePath -Path $Root) -OrSame:$OrSame)
}

function Get-P20HubLinkRoot {
    # The hub a verb measures against: the one resolver's answer when it is
    # loaded, else the module's resolved promptsRoot, else '' (no hub -- the
    # rule then says nothing).
    if (Test-Path Function:\Get-P20PromptsRoot) { return [string](Get-P20PromptsRoot) }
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

function Get-P20HubMoveState {
    <#
        Where a MOVE of -Source to -Destination (the file's new path) stands
        against the hub -Root, asked before anything is moved: a move is not a
        text write, so Write-CardText's check never sees it. Returns
        @{ State = 'ok' | 'outside'; Path }: outside, with Path the entry that
        leads out of the hub, when the source is such a link, when the nearest
        folder of the destination that is there already leads out (a folder
        the move would create is made inside it), or when the destination
        itself would be a write that leads out. The terminal's alone -- the
        agent moves nothing; it runs these verbs through the bridge. With no
        -Root, nothing is outside. Never throws.
    #>
    param([AllowEmptyString()][string]$Source, [AllowEmptyString()][string]$Destination, [AllowEmptyString()][string]$Root)
    $ok = @{ State = 'ok'; Path = '' }
    if (-not $Root) { return $ok }
    if ($Source -and (Get-P20HubLinkState -Path $Source -Root $Root) -eq 'outside') { return @{ State = 'outside'; Path = $Source } }
    if (-not $Destination) { return $ok }
    try {
        $dir = [System.IO.Path]::GetDirectoryName([System.IO.Path]::GetFullPath($Destination))
        while ($dir) {
            # Each folder up from the destination's own, asked for what the
            # entry itself is: a link whose end is not a folder -- a broken
            # one -- is not walked past, since the move would be made through
            # it. Windows reports a broken folder link as a folder that is
            # there, macOS and Linux as nothing, so the link is asked first.
            $attrs = $null
            try { $attrs = [System.IO.File]::GetAttributes($dir) } catch { $attrs = $null }
            if ($null -ne $attrs) {
                if (($attrs -band [System.IO.FileAttributes]::ReparsePoint) -ne 0 -and (Test-P20UnderHub -Path $dir -Root $Root)) {
                    $end = Resolve-P20RealPath -Path $dir
                    if (-not $end -or -not [System.IO.Directory]::Exists($end)) { return @{ State = 'outside'; Path = $dir } }
                }
                if ([System.IO.Directory]::Exists($dir)) { break }
            }
            $dir = [System.IO.Path]::GetDirectoryName($dir)
        }
    }
    catch { return @{ State = 'outside'; Path = $Destination } }
    if ($dir -and (Get-P20HubLinkState -Path $dir -Root $Root -Folder) -eq 'outside') { return @{ State = 'outside'; Path = $dir } }
    if ([System.IO.Directory]::Exists([System.IO.Path]::GetDirectoryName($Destination)) -and
        (Get-P20HubWriteState -Path $Destination -Root $Root) -eq 'outside') { return @{ State = 'outside'; Path = $Destination } }
    return $ok
}

function Select-P20OutermostPath {
    <#
        The paths of -Paths that no other one holds, each once, shortest first:
        a folder that leads out of the hub is named, and not each folder or
        file under it again.
    #>
    param([string[]]$Paths = @())
    $kept = @()
    foreach ($p in @(@($Paths) | Where-Object { $_ } | Sort-Object Length)) {
        $under = $false
        foreach ($k in $kept) { if ($p -eq $k -or (Test-P20PathWithin -Path $p -Root $k)) { $under = $true; break } }
        if (-not $under) { $kept += $p }
    }
    return $kept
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

function Get-P20RelativePath {
    <#
        -Target written relative to the folder -FromDir, both absolute and
        already real: `..` for each folder left, then what remains of the
        target. Done by segments because GetRelativePath is not on 5.1.
        $null when the two have no common root (another drive).
    #>
    param([string]$FromDir, [string]$Target)
    $from = [System.IO.Path]::GetFullPath($FromDir)
    $to = [System.IO.Path]::GetFullPath($Target)
    $sep = [System.IO.Path]::DirectorySeparatorChar
    $cmp = [System.StringComparison]::Ordinal
    if ($sep -eq [char]92) { $cmp = [System.StringComparison]::OrdinalIgnoreCase }
    if (-not [string]::Equals([System.IO.Path]::GetPathRoot($from), [System.IO.Path]::GetPathRoot($to), $cmp)) { return $null }
    $a = @(Split-P20PathSegment -Path $from.Substring([System.IO.Path]::GetPathRoot($from).Length))
    $b = @(Split-P20PathSegment -Path $to.Substring([System.IO.Path]::GetPathRoot($to).Length))
    $i = 0
    while ($i -lt $a.Count -and $i -lt $b.Count -and [string]::Equals($a[$i], $b[$i], $cmp)) { $i++ }
    $parts = @()
    for ($k = $i; $k -lt $a.Count; $k++) { $parts += '..' }
    for ($k = $i; $k -lt $b.Count; $k++) { $parts += $b[$k] }
    return ($parts -join [string]$sep)
}

function Get-P20RelinkTarget {
    <#
        What a hub file's link must say once it sits at -Destination, so it
        still reaches the file it reaches now. '' when nothing has to change:
        -Source is not a link, its target is absolute, or it leads out of the
        hub (those are the hub rule's to refuse or leave). Otherwise the target
        written relative to the destination folder's REAL path -- the archive
        folder may itself be a link -- so the hub stays portable. $null when
        that cannot be written (the two are on different drives). The
        destination's folder must be there. The file the link reaches is found
        as the system finds it: every link along the target followed before a
        `..` is taken, not the `..` collapsed as text. Never throws.
    #>
    param([string]$Source, [string]$Destination, [string]$Root)
    try {
        if (-not $Root) { return '' }
        $attrs = $null
        try { $attrs = [System.IO.File]::GetAttributes($Source) } catch { return '' }
        if (($attrs -band [System.IO.FileAttributes]::ReparsePoint) -eq 0) { return '' }
        $target = Get-P20LinkTarget -Path $Source
        if (-not $target -or [System.IO.Path]::IsPathRooted($target)) { return '' }
        $realRoot = Resolve-P20RealPath -Path $Root
        $srcDir = Resolve-P20RealPath -Path ([System.IO.Path]::GetDirectoryName([System.IO.Path]::GetFullPath($Source)))
        if (-not $realRoot -or -not $srcDir) { return '' }
        $sep = [string][System.IO.Path]::DirectorySeparatorChar
        $segs = @(Split-P20PathSegment -Path $target)
        $end = $null
        if ($segs.Count -gt 0) {
            $leaf = $segs[$segs.Count - 1]
            $upTo = @($segs | Select-Object -First ($segs.Count - 1))
            if ($leaf -ne '.' -and $leaf -ne '..') {
                $dirText = $srcDir
                if ($upTo.Count -gt 0) { $dirText = $srcDir.TrimEnd([char[]]@('/', '\')) + $sep + ($upTo -join $sep) }
                $dirReal = Resolve-P20RealPath -Path $dirText
                if ($dirReal) { $end = [System.IO.Path]::Combine($dirReal, $leaf) }
            }
        }
        # A broken or unusual target: the text answer.
        if (-not $end) { $end = [System.IO.Path]::GetFullPath([System.IO.Path]::Combine($srcDir, $target)) }
        if (-not (Test-P20PathWithin -Path $end -Root $realRoot)) { return '' }
        $destDir = Resolve-P20RealPath -Path ([System.IO.Path]::GetDirectoryName([System.IO.Path]::GetFullPath($Destination)))
        if (-not $destDir) { return $null }
        return (Get-P20RelativePath -FromDir $destDir -Target $end)
    }
    catch { return '' }
}

function New-P20HubLink {
    <#
        A symbolic link at -Path holding -Target exactly as written, so a
        relative target stays relative on every host. Throws when the host
        cannot make one (Windows without the symlink privilege). On .NET 6+
        (PowerShell 7) File.CreateSymbolicLink keeps the text. Windows
        PowerShell 5.1's `New-Item -ItemType SymbolicLink` turns a relative
        -Value into an absolute path, so there the Win32 call is made
        directly, with the flag that lets an unprivileged process make one
        under Developer Mode. Kept a function of its own so a test can shadow
        it. Files only.
    #>
    param([string]$Path, [string]$Target)
    if ([System.IO.File].GetMethod('CreateSymbolicLink', [Type[]]@([string], [string]))) {
        [void][System.IO.File]::CreateSymbolicLink($Path, $Target)
        return
    }
    if (-not ('P20.NativeLink' -as [type])) {
        Add-Type -Namespace P20 -Name NativeLink -MemberDefinition @'
[System.Runtime.InteropServices.DllImport("kernel32.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode, SetLastError = true)]
public static extern bool CreateSymbolicLinkW(string lpSymlinkFileName, string lpTargetFileName, uint dwFlags);
'@
    }
    # SYMBOLIC_LINK_FLAG_ALLOW_UNPRIVILEGED_CREATE (0x2); a file, so not the directory flag (0x1).
    if (-not [P20.NativeLink]::CreateSymbolicLinkW($Path, $Target, 2)) {
        $code = [System.Runtime.InteropServices.Marshal]::GetLastWin32Error()
        throw (New-Object System.ComponentModel.Win32Exception($code)).Message
    }
}

function Remove-P20HubLink {
    # The link itself, never what it points at.
    param([string]$Path)
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
    $item.Delete()
}

function Stop-P20RelinkRefusal {
    # One stated refusal for every way a relinked move cannot be made.
    param([string]$Source, [string]$Why)
    Write-CliError -Message "$Source is a relative link, and a link to it could not be made in its new folder: $Why" `
        -Hint "Nothing was moved. Move the file by hand, and point its link at the same file from there."
    exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
}

function New-P20RelativeLink {
    # A link at -Path holding the relative -Target; returns '' or why not. The
    # target is read back: one that came back rooted (a host that made it
    # absolute) is removed and refused, since an absolute target breaks the
    # hub on the next machine.
    param([string]$Path, [string]$Target)
    try { New-P20HubLink -Path $Path -Target $Target }
    catch { return [string]$_.Exception.Message }
    $back = Get-P20LinkTarget -Path $Path
    if (-not $back -or [System.IO.Path]::IsPathRooted($back)) {
        try { Remove-P20HubLink -Path $Path } catch { $null = $_ }
        return "the host made it with an absolute target ($back), which would not survive on another machine"
    }
    return ''
}

function Get-P20RelinkRefusal {
    <#
        Asked BEFORE any change of a move that would make a link again:
        '' when it can be made (or nothing has to be), else why not. It makes
        and removes a throwaway link in the destination's folder -- the
        nearest one there when it is not made yet -- aimed at a relative name,
        so what the host can do is found out before anything moves.
    #>
    param([string]$Source, [string]$Destination, [string]$Root)
    $dir = [System.IO.Path]::GetDirectoryName([System.IO.Path]::GetFullPath($Destination))
    $probeDir = $dir
    while ($probeDir -and -not [System.IO.Directory]::Exists($probeDir)) { $probeDir = [System.IO.Path]::GetDirectoryName($probeDir) }
    $rel = ''
    if ($probeDir -eq $dir) { $rel = Get-P20RelinkTarget -Source $Source -Destination $Destination -Root $Root }
    else {
        # The destination folder is not there yet: is the source a link that would be re-made?
        $attrs = $null
        try { $attrs = [System.IO.File]::GetAttributes($Source) } catch { return '' }
        if (($attrs -band [System.IO.FileAttributes]::ReparsePoint) -eq 0) { return '' }
        $t = Get-P20LinkTarget -Path $Source
        if (-not $t -or [System.IO.Path]::IsPathRooted($t)) { return '' }
        $rel = 'probe'
    }
    if ($null -ne $rel -and $rel -eq '') { return '' }
    if ($null -eq $rel) { return 'its target cannot be written relative to the archive folder' }
    if (-not $probeDir) { return '' }
    $probe = Join-Path $probeDir ('.p20-link-probe-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    $why = New-P20RelativeLink -Path $probe -Target 'p20-probe-target'
    if ($why) { return $why }
    try { Remove-P20HubLink -Path $probe } catch { return [string]$_.Exception.Message }
    return ''
}

function Assert-P20HubFileMovable {
    # Refuses (exit 2) when a move would make a link again and the host cannot,
    # so a verb that moves other things first asks before the first of them.
    param([string]$Source, [string]$Destination, [string]$Root)
    $why = Get-P20RelinkRefusal -Source $Source -Destination $Destination -Root $Root
    if ($why) { Stop-P20RelinkRefusal -Source $Source -Why $why }
}

function Move-P20HubFile {
    <#
        Moves -Source to -Destination, the one way a verb moves a hub file into
        an archive folder. An ordinary file, and a link with an absolute
        target, move as Move-Item moves them. A link with a RELATIVE target
        inside the hub is not moved: the link is made again at -Destination
        with its target re-expressed from the destination folder's real path,
        and the old one removed, so the file still resolves and can be stamped.
        The new link is made before the old one is touched, and is taken away
        again if the old one cannot be removed, so a host that cannot do it
        refuses with nothing moved: Write-CliError, then exit 2 (the refusal
        contract). The destination's folder must be there already.
    #>
    param([string]$Source, [string]$Destination, [string]$Root)
    $rel = Get-P20RelinkTarget -Source $Source -Destination $Destination -Root $Root
    if ($null -eq $rel) { Stop-P20RelinkRefusal -Source $Source -Why 'its target cannot be written relative to the archive folder' }
    if ($rel -ne '') {
        $why = New-P20RelativeLink -Path $Destination -Target $rel
        if ($why) { Stop-P20RelinkRefusal -Source $Source -Why $why }
        try { Remove-P20HubLink -Path $Source }
        catch {
            $reason = [string]$_.Exception.Message
            try { Remove-P20HubLink -Path $Destination } catch { $null = $_ }
            Stop-P20RelinkRefusal -Source $Source -Why "the old link could not be removed: $reason"
        }
        return
    }
    Move-Item -LiteralPath $Source -Destination $Destination -ErrorAction Stop
}
