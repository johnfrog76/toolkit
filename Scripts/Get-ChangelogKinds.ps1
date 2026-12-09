<#
.SYNOPSIS
    The changelog.d/ kinds, the Keep a Changelog heading each folds under, and
    the rule that reads a file name in that folder. Dot-source it.

.DESCRIPTION
    Not a command -- no alias, no menu row, no help entry of its own. One table
    and one file-name rule, read by the fold (Scripts/Fold-Changelog.ps1), which
    writes the headings, and by the Releases read (Scripts/Read-Releases.ps1),
    which groups the entries waiting under the same headings in the same order
    and counts them toward the suggested version. A file the fold puts under a
    heading is the file the read lists under it: both ask
    Get-P20ChangelogFileName, so the case of a kind or of README.md cannot read
    one way in one and another way in the other. The order is Keep a
    Changelog's, restricted to the four headings this project uses
    (changelog.d/README.md). Tests/fixtures/changelog/file-names.json is the
    table both suites assert.

.NOTES
    PowerShell 5.1 compatible (ASCII only).
#>

function Get-P20ChangelogKinds {
    # A changelog.d/ entry's kind -> its heading, in the order the fold writes them.
    return [ordered]@{ added = 'Added'; changed = 'Changed'; removed = 'Removed'; fixed = 'Fixed' }
}

function Get-P20ChangelogFileName {
    <#
      PURE. What one file name in changelog.d/ is, by the fold's rule:

        Skip     README.md in any case (the folder's own page), or a name that
                 starts with '.' (a file the system made): never an entry, and
                 nothing to refuse.
        Named    the name is <id>.<kind>.md -- <id> letters, digits, '-' and
                 '_', starting with a letter or a digit; <kind> letters, in any
                 case; '.md' lowercase.
        Kind     the kind, lowercased ('' when not Named); RawKind as written.
        Known    Named, and Kind is one Get-P20ChangelogKinds names: the file
                 folds, and Heading is the heading it folds under ('' if not).

      A file that is not Skip and not Known is one the fold refuses.
    #>
    param([string]$Name)
    $row = [ordered]@{ Name = "$Name"; Skip = $false; Named = $false; Kind = ''; RawKind = ''; Known = $false; Heading = '' }
    if ("$Name" -ieq 'README.md' -or "$Name".StartsWith('.')) { $row.Skip = $true; return $row }
    $m = [regex]::Match("$Name", '^([A-Za-z0-9][A-Za-z0-9_-]*)\.([A-Za-z]+)\.md$')
    if (-not $m.Success) { return $row }
    $row.Named = $true
    $row.RawKind = $m.Groups[2].Value
    $row.Kind = $row.RawKind.ToLowerInvariant()
    $kinds = Get-P20ChangelogKinds
    if ($kinds.Contains($row.Kind)) { $row.Known = $true; $row.Heading = [string]$kinds[$row.Kind] }
    return $row
}
