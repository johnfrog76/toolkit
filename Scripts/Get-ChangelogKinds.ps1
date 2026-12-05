<#
.SYNOPSIS
    The changelog.d/ kinds and the Keep a Changelog heading each folds under.
    Dot-source it.

.DESCRIPTION
    Not a command -- no alias, no menu row, no help entry of its own. One table,
    read by the fold (Scripts/Fold-Changelog.ps1), which writes the headings, and
    by the Releases read (Scripts/Read-Releases.ps1), which groups the entries
    waiting under the same headings in the same order. The order is Keep a
    Changelog's, restricted to the four headings this project uses
    (changelog.d/README.md).

.NOTES
    PowerShell 5.1 compatible (ASCII only).
#>

function Get-P20ChangelogKinds {
    # A changelog.d/ entry's kind -> its heading, in the order the fold writes them.
    return [ordered]@{ added = 'Added'; changed = 'Changed'; removed = 'Removed'; fixed = 'Fixed' }
}
