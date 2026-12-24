<#
.SYNOPSIS
    The one card-filename rule: the type table, and how an id is read out of a
    card's name. Dot-source it.

.DESCRIPTION
    Not a command -- no alias, no menu row, no help entry of its own.

    Two verbs need the same answer to "which card is id 139?", and once
    only one of them had it. NewPrompt scanned card names with an
    anchored pattern built from workItemTypes to pick the next free local id;
    Archive matched `*$arg*` over every name in current/, so `Archive 39`
    resolved to `Task139-...` and moved -- and committed -- a card nobody
    named.

    So the rule lives here and both read it:

      - an optional type prefix from workItemTypes.filePrefix (US-, Task,
        Feat-, or whatever a team configured),
      - the id,
      - the dash that starts the slug.

    Anchored at the start of the name, and a dated file (<date>-PR141415)
    is not a card at all -- with no prefix it is a bare id followed by a dash,
    which is the one shape that survives the anchor.

    Dot-sourced rather than reached through utilities.psm1 because both callers
    have to work as a plain script with no module imported: that is how their
    test suites drive them.

        . (Join-Path $PSScriptRoot 'Resolve-CardName.ps1')

.NOTES
    PowerShell 5.1 compatible (ASCII dashes only).
#>

# The hub's link rule: a card folder, or a card, that is a link leading out of
# the hub is not a candidate (Scripts/Resolve-HubLink.ps1).
. (Join-Path $PSScriptRoot 'Resolve-HubLink.ps1')

function Get-P20WorkItemTypes {
    <#
        Naming conventions per work-item type. These are HOUSE STYLE, not rules,
        so they come from config and another team can set their own without
        touching code. The values below are the fallback if config carries none
        -- they match the existing corpus (96 bare bugs, 38 Task, 25 US-, and
        story branches that use a third segment), so a card created today files
        alongside one from a year ago.
    #>
    param($Config)

    $types = @{
        'User Story' = @{ FilePrefix = 'US-';   Template = 'UserStory.template.md'; BranchSeparator = '/' }
        'Task'       = @{ FilePrefix = 'Task';  Template = 'Task.template.md';      BranchSeparator = '-' }
        'Feature'    = @{ FilePrefix = 'Feat-'; Template = 'Feature.template.md';   BranchSeparator = '-' }
        'Bug'        = @{ FilePrefix = '';      Template = 'Bug.template.md';       BranchSeparator = '-' }
        # Spike joined the shipped set later: work that ends in a finding.
        'Spike'      = @{ FilePrefix = 'Spike-'; Template = 'Spike.template.md';    BranchSeparator = '-' }
        # Meeting joined later: a meeting you attended, written after the fact.
        'Meeting'    = @{ FilePrefix = 'Meeting-'; Template = 'Meeting.template.md'; BranchSeparator = '-' }
    }

    if ($Config -and $Config.WorkItemTypes) {
        foreach ($prop in $Config.WorkItemTypes.PSObject.Properties) {
            if ($prop.Name -eq '_comment') { continue }
            $v = $prop.Value
            $types[$prop.Name] = @{
                FilePrefix      = [string]$v.filePrefix
                Template        = if ($v.template) { [string]$v.template } else { 'Bug.template.md' }
                BranchSeparator = if ($v.branchSeparator) { [string]$v.branchSeparator } else { '-' }
            }
        }
    }

    return $types
}

function Get-P20CardIdShape {
    <#
        The shape of an id, WITHOUT anchors, from consts.json (regex.cardId): a
        work item number, or the four-character id of a card with no work item.
        It is a cross-half literal -- the agent reads the same string -- so it is
        not typed here. The fallback is for a script run from a tree with no
        consts.json beside it (a test's scratch folder), and is ASCII digits only:
        the shape every card had before ids could be strings.
    #>
    if ($script:P20CardIdShape) { return $script:P20CardIdShape }
    $shape = '[0-9]+'
    try {
        if (-not (Get-Command Get-P20Consts -ErrorAction SilentlyContinue)) {
            $constsScript = Join-Path $PSScriptRoot 'Get-Consts.ps1'
            if (Test-Path -LiteralPath $constsScript) { . $constsScript }
        }
        if (Get-Command Get-P20Consts -ErrorAction SilentlyContinue) {
            $fromFile = (Get-P20Consts).regex.cardId
            if ($fromFile) { $shape = [string]$fromFile }
        }
    }
    catch { $shape = '[0-9]+' }
    $script:P20CardIdShape = $shape
    return $shape
}

function ConvertTo-P20AsciiCaselessPattern {
    # A literal, with each ASCII letter as a two-case class: [Tt][Aa][Ss][Kk].
    # agent/core/parsers.py's card_id reaches the same rule with re.ASCII.
    param([Parameter(Mandatory = $true)][string]$Text)
    $out = New-Object System.Text.StringBuilder
    foreach ($ch in $Text.ToCharArray()) {
        # Code points, not -ge on characters: PowerShell compares characters
        # ignoring case, which is the folding this function exists to avoid.
        $c = [int]$ch
        if (($c -ge 0x61 -and $c -le 0x7A) -or ($c -ge 0x41 -and $c -le 0x5A)) {
            [void]$out.Append('[' + [char]::ToUpperInvariant($ch) + [char]::ToLowerInvariant($ch) + ']')
        }
        else { [void]$out.Append([regex]::Escape([string]$ch)) }
    }
    return $out.ToString()
}

function Get-P20CardIdPattern {
    <#
        The card-id pattern, built from the SAME table the filename writer uses,
        so the scanner and the writer cannot disagree.

        The prefixes are a closed alternation on purpose. An open one -- any run
        of letters -- readmits exactly what this is here to reject, because
        "goal-2027-improve-things.prompt.md" would then read as prefix "goal-",
        id 2027.

        The PREFIX matches ignoring the case of ASCII letters ONLY, and the ID
        case-sensitively. No inline (?i): a case-insensitive match folds more than
        ASCII (the Kelvin sign reads as k, a dotted capital I as i, and a host's
        culture may add its own), so each ASCII letter is written as a class. An id
        with letters in it is uppercase (K7M2) and a slug is lowercase kebab, so
        "task-list-x" can never read as the id "TASK" or "LIST". Match this
        pattern WITHOUT RegexOptions.IgnoreCase: it carries no inline flag at all.
    #>
    param([hashtable]$WorkItemTypes)

    $alts = @()
    if ($WorkItemTypes) {
        foreach ($shape in $WorkItemTypes.Values) {
            if ($shape.FilePrefix) { $alts += ConvertTo-P20AsciiCaselessPattern -Text ([string]$shape.FilePrefix) }
        }
    }
    $alts = @($alts | Sort-Object -Unique)
    $id = Get-P20CardIdShape
    if ($alts.Count -eq 0) { return "^($id)-" }
    return '^(?:' + ($alts -join '|') + ")?($id)-"
}

function Get-P20BackupSuffixes {
    <#
        The endings that mark a backup copy of a file, from consts.json
        (cardFiles.backupSuffixes): `~` and the extensions a merge tool or an
        editor leaves beside the original. A cross-half literal -- the agent
        reads the same list -- so it is not typed here. The fallback is for a
        script run from a tree with no consts.json beside it.
    #>
    if ($script:P20BackupSuffixes) { return $script:P20BackupSuffixes }
    $fallback = @('~', '.orig', '.bak', '.rej', '.swp', '.tmp')
    $suffixes = $fallback
    try {
        if (-not (Test-Path Function:\Get-P20Consts)) {
            $constsScript = Join-Path $PSScriptRoot 'Get-Consts.ps1'
            if (Test-Path -LiteralPath $constsScript) { . $constsScript }
        }
        if (Test-Path Function:\Get-P20Consts) {
            $fromFile = @((Get-P20Consts).cardFiles.backupSuffixes | ForEach-Object { [string]$_ } | Where-Object { $_ })
            if ($fromFile.Count -gt 0) { $suffixes = $fromFile }
        }
    }
    catch { $suffixes = $fallback }
    $script:P20BackupSuffixes = $suffixes
    return $suffixes
}

function Test-P20BackupFileName {
    <#
        Is this file name a backup copy of another file: it ends, ignoring case,
        in one of the backup suffixes? `141-x.md.orig` and `141-x.md~` carry the
        card's id and are not the card. Its agent twin is is_backup_file in
        agent/core/parsers.py.
    #>
    param([Parameter(Mandatory = $true)][AllowEmptyString()][string]$Name)
    foreach ($suffix in @(Get-P20BackupSuffixes)) {
        if ($Name.EndsWith($suffix, [System.StringComparison]::OrdinalIgnoreCase)) { return $true }
    }
    return $false
}

function Test-P20ImageFileName {
    <#
        Is this file name a picture: it ends, ignoring case, in `.` and one of
        consts.json assets.coverExtensions -- the image types a card's cover may be?
        `Task139-diagram.png` carries the card's id and is not the card. The one
        list of image types is Cover's; it is not typed again here. Its agent twin
        is is_image_file in agent/core/parsers.py.
    #>
    param([Parameter(Mandatory = $true)][AllowEmptyString()][string]$Name)
    if (-not (Test-Path Function:\Get-P20Consts)) {
        $constsScript = Join-Path $PSScriptRoot 'Get-Consts.ps1'
        if (Test-Path -LiteralPath $constsScript) { . $constsScript }
    }
    foreach ($ext in @((Get-P20Consts).assets.coverExtensions)) {
        if ($Name.EndsWith(".$ext", [System.StringComparison]::OrdinalIgnoreCase)) { return $true }
    }
    return $false
}

function Test-P20NotCardFileName {
    <#
        A file that carries a card's id and is still not a card: a backup copy
        (Test-P20BackupFileName) or a picture (Test-P20ImageFileName). The one
        question Status, the Backlog and the card-argument resolver ask before
        reading an id out of a name. Its agent twin is is_non_card_file.
    #>
    param([Parameter(Mandatory = $true)][AllowEmptyString()][string]$Name)
    return ((Test-P20BackupFileName -Name $Name) -or (Test-P20ImageFileName -Name $Name))
}

function Get-P20CardId {
    <#
        The id this filename carries, as a STRING, or $null if it carries none.
        "141" for a card with a work item, "K7M2" for one without.

        A dated file is skipped by name before the id is read: the PR-comment
        and review flows write "<date>-PR141415.prompt.md" into archive/,
        and with no type prefix that reads as a bare id followed by a dash.
        On the real hub it once read 2026 as the highest id and numbered the
        next offline card Task2027.

        It once returned [int]. A caller that does arithmetic on it
        must test Test-P20IsWorkItemId first: "99" -gt "100" is true for strings.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)][string]$Pattern
    )

    if ($Name -match '^[0-9]{4}-[0-9]{2}-[0-9]{2}-') { return $null }
    $m = [regex]::Match($Name, $Pattern)
    if (-not $m.Success) { return $null }
    $id = $m.Groups[1].Value
    # A number is normalised ("0141" and "141" are one work item); anything else
    # is returned as written.
    if ($id -match '^[0-9]+$') {
        $n = 0L
        if ([long]::TryParse($id, [ref]$n)) { return [string]$n }
        return $null
    }
    return $id
}

function Get-P20CardIssueNumber {
    <#
        The issue number a card's id names, or $null. The ONE rule a card joins
        its GitHub issue by: the id is a work item number -- ASCII digits only,
        written as the number is (no leading zero, which Get-P20CardId has
        already taken off a card's name) -- and the issue has that number. A short
        id (K7M2) names no issue. Billing is not asked here: see
        Select-P20BillableCards. card_issue_number in agent/core/parsers.py is the
        mirror, held to it by Tests/fixtures/rituals/card-issue-join.json.
    #>
    param([AllowNull()][AllowEmptyString()][string]$Id)
    if (-not $Id -or $Id -cnotmatch '^(?:0|[1-9][0-9]*)$') { return $null }
    # A [long], the range the card-id rule accepts. Every key of a join is a [long] too:
    # a hashtable does not find an [int] key by a [long] one.
    $n = 0L
    if ([long]::TryParse($Id, [System.Globalization.NumberStyles]::None, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$n)) { return $n }
    return $null
}

function Join-P20CardsToIssues {
    <#
        Cards joined to the issues of a read, by id, in the order given. -Numbers
        is the issue numbers the read holds. Returns @{ Joined; Alone }: Joined is
        issue number -> the cards that name it (an issue may have several rounds),
        Alone the cards that name none. Blind to billing -- a not-billable card
        joins like any other; a reader that must not count one calls
        Select-P20BillableCards first, or on what it takes from the join. join_cards_to_issues
        in agent/core/parsers.py is the mirror.
    #>
    param($Cards, [long[]]$Numbers = @())
    $known = @{}
    foreach ($n in @($Numbers)) { $known[[long]$n] = $true }
    $joined = @{}
    $alone = New-Object System.Collections.ArrayList
    foreach ($card in @($Cards)) {
        if ($null -eq $card) { continue }
        $id = ''
        if ($card -is [System.Collections.IDictionary]) { if ($card.Contains('id')) { $id = [string]$card['id'] } }
        elseif ($card.PSObject.Properties['id']) { $id = [string]$card.id }
        $number = Get-P20CardIssueNumber $id
        if ($null -ne $number -and $known.ContainsKey($number)) {
            if (-not $joined.ContainsKey($number)) { $joined[$number] = New-Object System.Collections.ArrayList }
            [void]$joined[$number].Add($card)
        }
        else { [void]$alone.Add($card) }
    }
    return @{ Joined = $joined; Alone = $alone }
}

function Test-P20CardFileName {
    <#
        Is this file name a card? Any name that does not start with a dot and
        carries a card id by Get-P20CardId. The extension does not decide: a
        card kept as .txt, or with none, is as much a card as an .md one. A
        backup copy or a picture (Test-P20NotCardFileName) is never a card. The one rule behind the cards Releases, the Backlog and the standup read;
        its agent twin is is_card_file in agent/core/parsers.py, held to it by
        Tests/fixtures/parsers/card-files.json.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)][string]$Pattern
    )
    if ($Name.StartsWith('.', [System.StringComparison]::Ordinal)) { return $false }
    if (Test-P20NotCardFileName -Name $Name) { return $false }
    return [bool](Get-P20CardId -Name $Name -Pattern $Pattern)
}

function Select-P20CardFiles {
    <#
        The files among -Files that are cards, by the one rule (Test-P20CardFileName):
        no extension filter anywhere. Every verb that reads a folder of cards, and
        used to ask for `*.prompt.md` or `*.md`, asks this instead, so a card kept
        as .txt, or with no extension, is as much a card to Archive, NewPR, Land,
        CloseItem, Cover and the rest as it is to the Backlog.

        One id can name several files in a folder: a card and the text log of a test
        run named for it. The tool's own cards are `.prompt.md`, so where an id is
        carried by a `.prompt.md` file, only the `.prompt.md` files carry it; an id
        no `.prompt.md` file carries keeps every file the rule accepts. Narrowed per
        id, so a card in another format beside it is untouched. A folder that holds
        `.prompt.md` cards reads exactly as it did.

        -Exact is for a file the person named by its path: it is that file, so only
        a backup copy or a picture is dropped, and nothing is narrowed.
        -All keeps every file the rule accepts, narrowing nothing: a count.
    #>
    param(
        [AllowNull()][AllowEmptyCollection()]$Files,
        [hashtable]$WorkItemTypes,
        [switch]$Exact,
        [switch]$All
    )
    $list = @(@($Files) | Where-Object { $_ })
    if ($Exact) { return @($list | Where-Object { -not (Test-P20NotCardFileName -Name $_.Name) }) }
    $pattern = Get-P20CardIdPattern -WorkItemTypes $WorkItemTypes
    $cards = @($list | Where-Object { Test-P20CardFileName -Name $_.Name -Pattern $pattern })
    if ($All) { return $cards }
    $ownIds = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($c in $cards) {
        if ($c.Name.EndsWith('.prompt.md', [System.StringComparison]::OrdinalIgnoreCase)) {
            [void]$ownIds.Add([string](Get-P20CardId -Name $c.Name -Pattern $pattern))
        }
    }
    return @($cards | Where-Object {
            $_.Name.EndsWith('.prompt.md', [System.StringComparison]::OrdinalIgnoreCase) -or
            -not $ownIds.Contains([string](Get-P20CardId -Name $_.Name -Pattern $pattern))
        })
}

function Test-P20IsWorkItemId {
    # ASCII digits within the signed 64-bit range: the id of a card that has a
    # work item behind it, and a value every caller can cast to [long].
    param([AllowNull()][AllowEmptyString()][string]$Id)
    if (-not $Id -or $Id -notmatch '^[0-9]+$') { return $false }
    $n = 0L
    return [long]::TryParse($Id, [System.Globalization.NumberStyles]::None, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$n)
}

function Test-P20IsCardId {
    <#
        Is this ARGUMENT an id, as opposed to a name or part of one? "141" is.
        "k7m2" is, in any case -- a person types it lowercase. "upload" is not.
        An argument that is an id is matched as an id and NEVER falls through to
        matching by partial name: that fallback once moved and committed
        Task139-... for `Archive 39`.
    #>
    param([AllowNull()][AllowEmptyString()][string]$Argument)
    if (-not $Argument) { return $false }
    return [bool]([regex]::IsMatch($Argument.Trim().ToUpperInvariant(), '^(?:' + (Get-P20CardIdShape) + ')$'))
}

function Test-P20PathInside {
    <#
        Is -Path strictly inside -Root? Whole path segments, not a string
        prefix: ~/Repos/toolkit-hub is not inside ~/Repos/toolkit, one character
        short of a separator (the trap Start-Toolkit.ps1 names). Both sides are
        made absolute first, so a relative or a `..` spelling cannot step out.
        Compared by the hub's one rule, Test-P20PathWithin
        (Scripts/Resolve-HubLink.ps1): case ignored on Windows, and elsewhere
        compared again in the case the disk reports, so a hub root typed in
        another letter case still holds the cards inside it. An empty root
        contains nothing.
    #>
    param([AllowEmptyString()][string]$Path, [AllowEmptyString()][string]$Root)
    if (-not $Path -or -not $Root) { return $false }
    try {
        $full = [System.IO.Path]::GetFullPath($Path)
        $base = [System.IO.Path]::GetFullPath($Root)
    }
    catch { return $false }
    return (Test-P20PathWithin -Path $full -Root $base)
}

# The tracker rule and the card reader, loaded by the repository helpers below. Guards
# ask the function drive, which searches no module path.
if (-not (Test-Path Function:\Resolve-P20Tracker)) { . (Join-Path $PSScriptRoot 'Resolve-Tracker.ps1') }
if (-not (Test-Path Function:\Read-CardText)) { . (Join-Path $PSScriptRoot 'Write-CardText.ps1') }

function Get-P20SpaceRepositories {
    <#
        Which repositories the active Space reads, as @{ Github = <bool>; Repos =
        'owner/repo'[] }. Github is false on Azure DevOps and on a local Space, and
        then the <repo>#<n> form is not an id at all. A repo-grained address names one
        repository; otherwise the Space's projects[] entries each name one under the
        address's owner -- Get-P20TrackerRepos, the rule Resolve-P20TrackerRepo
        reads, so there is no second answer. -Config is a seam.
    #>
    param($Config)
    if (-not $Config) { $Config = $global:P20Config }
    $none = @{ Github = $false; Repos = @() }
    if (-not $Config) { return $none }
    $org = [string]$Config.Org
    if ((Resolve-P20Tracker -OrgUrl $org) -ne 'github') { return $none }
    return @{ Github = $true; Repos = @(Get-P20TrackerRepos -OrgUrl $org -Projects $Config.Projects) }
}

function Get-P20CardRepository {
    <#
        The 'owner/repo' a card was made for: the GitHub issue URL on its
        **ADO Link:** line, lower-cased (the same reading the web's My Work match
        makes). A card with no such link has no repository: ''.
    #>
    param([Parameter(Mandatory = $true)][string]$Path)
    try { $lines = Read-CardText -Path $Path -Lines } catch { return '' }
    foreach ($line in $lines) {
        if ($line -notmatch '^\s*\*{0,2}ADO Link:\*{0,2}') { continue }
        $m = [regex]::Match($line, '(?i)github\.com/([^/\s]+)/([^/\s]+)/issues/[0-9]+')
        if ($m.Success) { return ($m.Groups[1].Value + '/' + $m.Groups[2].Value).ToLowerInvariant() }
        return ''
    }
    return ''
}

function Format-P20CardMatchList {
    <#
        The cards a refusal names, from Resolve-P20CardArgument's result: each as
        `<file> (<owner/repo>)` or `<file> (no repository)` on a GitHub Space, and
        the bare file name elsewhere (a card there carries no repository to name).
    #>
    param(
        [Parameter(Mandatory = $true)]$Result,
        $Match   # the cards the caller kept (it may have dropped non-cards); default the result's own
    )
    if ($null -eq $Match) { $Match = $Result.Match }
    $github = $Result.Space -and $Result.Space.Github
    $parts = @(@($Match) | ForEach-Object {
            if (-not $github) { $_.Name; return }
            $repo = Get-P20CardRepository -Path $_.FullName
            if (-not $repo) { $repo = 'no repository' }
            "$($_.Name) ($repo)"
        })
    return ($parts -join ', ')
}

function Get-P20RepositoryHint {
    <#
        The hint for an id that more than one card (or more than one repository's
        issue) answers to: how to name the repository, and which ones this Space
        reads. -Default is returned where the form does not apply.
    #>
    param(
        [Parameter(Mandatory = $true)]$Result,
        [Parameter(Mandatory = $true)][string]$Command,
        [string]$Default = ''
    )
    $space = $Result.Space
    if (-not ($Result.IsId -and $space -and $space.Github -and @($space.Repos).Count -gt 0)) { return $Default }
    $p = ''
    if (Test-Path Function:\Get-CliPrefix) { $p = Get-CliPrefix }
    $names = @(@($space.Repos) | ForEach-Object { ($_ -split '/')[-1] })
    return "Name the repository: $p$Command <repo>#<n>, where <repo> is one of: $($names -join ', ')."
}

function Write-P20UnknownRepositoryRefusal {
    <#
        The one refusal for <repo>#<n> naming a repository the Space does not read, said
        by every verb that takes an id when Resolve-P20CardArgument's result has
        UnknownRepo set. It writes the Error and Hint; the caller exits 2.
    #>
    param(
        [Parameter(Mandatory = $true)]$Result,
        [Parameter(Mandatory = $true)][string]$Argument,
        [Parameter(Mandatory = $true)][string]$Command
    )
    Write-CliError -Message "'$Argument' names a repository this Space does not read." `
        -Hint (Get-P20RepositoryHint -Result $Result -Command $Command -Default "Run 'Status' to see the cards.")
}

function Resolve-P20CardArgument {
    <#
        The one way a verb turns what a person typed into a card.

          an id    -> the card(s) carrying exactly that id. Never fuzzy.
          a name   -> the file with exactly that name, else every file whose
                      name contains it (Fuzzy = $true; the caller decides
                      whether a fuzzy match may be acted on).

        Returns @{ Match = <FileInfo[]>; IsId = <bool>; Fuzzy = <bool> }. An id
        is compared ignoring case: macOS and Windows file systems do, and the
        person at the keyboard does.

        -Folder takes ONE folder or SEVERAL, searched together, in the order
        given. A verb names the folders it means on purpose: the ones that act
        on a card in play or planned pass current/ AND backlog/ (a card is in
        exactly one of them), so `Move K7M2 -To Active` finds a backlog card by
        the same rule `Move K7M2 -To InProgress` finds a current one. A match in
        more than one folder is returned as more than one match -- the caller's
        "matches N cards" refusal, never a guess.

        On a GitHub Space an argument may also be <repo>#<n> or <owner>/<repo>#<n>
        -- the one place that form is read. It is an id: the cards carrying n whose
        **ADO Link:** names that repository (ignoring case), and never a partial
        name. The result then carries RepoForm, Repo (owner/repo), Number and, for
        a repository the Space does not read, UnknownRepo. On Azure DevOps or a
        local Space such an argument is not an id and reads as it always did.
        -Space is a seam for the Space's repositories (Get-P20SpaceRepositories).

        -AllowPath adds a third reading, for the verbs whose usage says
        <id|file>:

          a path   -> an argument that is NOT an id, carries a directory
                      separator, names a file that exists (resolved against
                      the current location), and sits in a folder of the same
                      KIND as one the verb named -- its folder's leaf is the
                      leaf of one of -Folder (current/, backlog/, archive/).
                      That file, exactly (IsPath = $true). The path already
                      says which Space the card is in, so the active Space's
                      folders are not searched: a full path into another
                      Space works whichever one is active.

        It loosens nothing. An id is decided first and never reaches it. A
        filename has no separator in it, so before this reading existed an
        argument with one could match nothing at all -- no exact name, no
        partial name -- and an argument without one is read exactly as it
        always was. And the folder KIND is kept: a verb that asked for
        current/ and backlog/ is not handed a card in archive/ by its path.
        Off by default, because some callers read a folder of their own
        whose leaf is also current/ (Reminders) or act on the active
        Space's tracker (Route, StartWork, Land): for them a path into another
        Space would be the wrong card or the wrong Space.

        And the path must be INSIDE the hub (-PromptsRoot, the verb's resolved
        promptsRoot; Get-P20PromptsRoot when the caller passes none). A folder's
        leaf name alone is not a hub: some unrelated ~/notes/current/ would
        otherwise pass, and Archive would then stage a file this tool does not
        own. Outside the hub, or with no hub to measure against, a path matches
        nothing -- the same answer as a path in no card folder.

        The hub's link rule holds for every reading (Scripts/Resolve-HubLink.ps1):
        a folder of -Folder, or a card in one, that is a link leading out of the
        hub is not searched, and is named once in a warning; so is a path whose
        real place is out of the hub. The verb then answers as it does for a card
        that is not there.
    #>
    param(
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$Argument,
        [Parameter(Mandatory = $true)][AllowEmptyString()][AllowEmptyCollection()][AllowNull()][string[]]$Folder,
        [hashtable]$WorkItemTypes,
        [switch]$AllowPath,
        [string]$PromptsRoot = '',
        [hashtable]$Space
    )

    if (-not $Space) { $Space = Get-P20SpaceRepositories }
    $result = @{ Match = @(); IsId = $false; Fuzzy = $false; IsPath = $false; Space = $Space
                 RepoForm = $false; Repo = ''; Number = ''; UnknownRepo = $false }
    $hub = $PromptsRoot
    if (-not $hub) { $hub = Get-P20HubLinkRoot }
    $candidates = @()
    foreach ($one in @($Folder)) {
        if ($one -and (Test-Path -LiteralPath $one)) {
            # A backup copy or a picture of a card is not a candidate: it carries the card's id.
            $candidates += @((Get-P20HubFiles -Folder $one -Root $hub).Files | Where-Object { -not (Test-P20NotCardFileName -Name $_.Name) })
        }
    }
    $repoForm = $null
    if ($Space.Github) {
        $repoForm = [regex]::Match("$Argument".Trim(), '^(?:([A-Za-z0-9_.-]+)/)?([A-Za-z0-9_.-]+)#([0-9]+)$')
    }
    if ($repoForm -and $repoForm.Success) {
        $result.IsId = $true
        $result.RepoForm = $true
        $n = 0L
        if (-not [long]::TryParse($repoForm.Groups[3].Value, [ref]$n) -or $n -lt 1) { $result.UnknownRepo = $false; return $result }
        $result.Number = [string]$n
        $typedOwner = $repoForm.Groups[1].Value
        $typedName = $repoForm.Groups[2].Value
        $named = @(@($Space.Repos) | Where-Object {
                $o, $r = $_ -split '/', 2
                [string]::Equals($r, $typedName, [System.StringComparison]::OrdinalIgnoreCase) -and
                (-not $typedOwner -or [string]::Equals($o, $typedOwner, [System.StringComparison]::OrdinalIgnoreCase))
            })
        if ($named.Count -eq 0) { $result.UnknownRepo = $true; return $result }
        $result.Repo = $named[0]
        $pattern = Get-P20CardIdPattern -WorkItemTypes $WorkItemTypes
        $result.Match = @($candidates | Where-Object {
                $cardId = Get-P20CardId -Name $_.Name -Pattern $pattern
                if (($null -eq $cardId) -or -not [string]::Equals($cardId, $result.Number, [System.StringComparison]::OrdinalIgnoreCase)) { return $false }
                $cardRepo = Get-P20CardRepository -Path $_.FullName
                $cardRepo -and (@($named | Where-Object { [string]::Equals($_, $cardRepo, [System.StringComparison]::OrdinalIgnoreCase) }).Count -gt 0)
            })
        return $result
    }
    if (Test-P20IsCardId $Argument) {
        $result.IsId = $true
        $wanted = $Argument.Trim()
        if (Test-P20IsWorkItemId $wanted) { $wanted = [string]([long]$wanted) }
        $pattern = Get-P20CardIdPattern -WorkItemTypes $WorkItemTypes
        $result.Match = @($candidates | Where-Object {
                $cardId = Get-P20CardId -Name $_.Name -Pattern $pattern
                ($null -ne $cardId) -and [string]::Equals($cardId, $wanted, [System.StringComparison]::OrdinalIgnoreCase)
            })
        return $result
    }
    if ($AllowPath -and $Argument -match '[\\/]' -and (Test-Path -LiteralPath $Argument -PathType Leaf)) {
        $item = Get-Item -LiteralPath $Argument -ErrorAction SilentlyContinue
        if ($item) {
            $kinds = @(@($Folder) | Where-Object { $_ } | ForEach-Object { Split-Path ($_.TrimEnd('/', '\')) -Leaf })
            $leaf = Split-Path $item.DirectoryName -Leaf
            $sameKind = @($kinds | Where-Object { [string]::Equals($_, $leaf, [System.StringComparison]::OrdinalIgnoreCase) })
            if ($sameKind.Count -gt 0 -and (Get-P20HubLinkState -Path $item.FullName -Root $hub) -eq 'outside') {
                Write-Warning (Format-P20OutOfHubLine -Path $item.FullName)
            }
            elseif ($sameKind.Count -gt 0 -and (Test-P20PathInside -Path $item.FullName -Root $hub)) {
                $result.Match = @($item)
                $result.IsPath = $true
            }
        }
        # A path that exists but sits in no folder the verb named matches
        # nothing: it does not fall to a partial name.
        return $result
    }
    $exact = @($candidates | Where-Object { $_.Name -eq $Argument })
    if ($exact.Count -gt 0) { $result.Match = $exact; return $result }
    if ($Argument) {
        $partial = @($candidates | Where-Object { $_.Name -like "*$Argument*" })
        if ($partial.Count -gt 0) { $result.Match = $partial; $result.Fuzzy = $true }
    }
    return $result
}

function Resolve-P20CardInFolders {
    <#
        Resolve-P20CardArgument over folders searched IN TURN -- current/ before
        backlog/ before archive/ -- for the verbs that take the first folder
        holding the card: a card in play outranks an archived round of itself.

        Returns @{ Resolved = <the resolver's result for the folder that answered,
        else the first folder's>; Found = <FileInfo[]>; Folder = <that folder, or ''> }.

        One exception to "the first folder wins". A bare number, on a GitHub Space
        reading more than one repository, may name cards of different repositories,
        and those may sit in different folders. A later folder's card whose
        repository is not among the first folder's is a SECOND card, not a later
        round of the first, so it is added to Found and the caller's "matches N
        cards" refusal names them all.

        The files a verb treats as cards are the ones the card-file rule accepts
        (Select-P20CardFiles), whatever their extension. -Filter, when given, is a
        plain name filter instead and the rule is not applied: NewPrompt's exists
        check, which keeps any file carrying the id.
    #>
    param(
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$Argument,
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][AllowNull()][string[]]$Folders,
        [hashtable]$WorkItemTypes,
        [switch]$AllowPath,
        [string]$PromptsRoot = '',
        [string]$Filter = '',
        [hashtable]$Space
    )
    $answer = @{ Resolved = $null; Found = @(); Folder = '' }
    $repos = @()
    $bareOnMany = $false
    foreach ($one in @(@($Folders) | Where-Object { $_ })) {
        $r = Resolve-P20CardArgument -Argument $Argument -Folder @($one) -WorkItemTypes $WorkItemTypes -AllowPath:$AllowPath -PromptsRoot $PromptsRoot -Space $Space
        if (-not $Space) { $Space = $r.Space }
        if ($Filter) { $hits = @(@($r.Match) | Where-Object { $_.Name -like $Filter }) }
        else { $hits = @(Select-P20CardFiles -Files $r.Match -WorkItemTypes $WorkItemTypes -Exact:$r.IsPath) }
        if (-not $answer.Folder) {
            if (-not $answer.Resolved -or $hits.Count -gt 0) { $answer.Resolved = $r }
            if ($hits.Count -eq 0) { continue }
            $answer.Found = $hits
            $answer.Folder = $one
            $bareOnMany = $r.IsId -and -not $r.RepoForm -and $r.Space.Github -and @($r.Space.Repos).Count -gt 1
            if (-not $bareOnMany) { break }
            $repos = @($hits | ForEach-Object { Get-P20CardRepository -Path $_.FullName })
            continue
        }
        $others = @($hits | Where-Object { $repos -notcontains (Get-P20CardRepository -Path $_.FullName) })
        if ($others.Count -gt 0) {
            $answer.Found = @($answer.Found) + $others
            $repos += @($others | ForEach-Object { Get-P20CardRepository -Path $_.FullName })
        }
    }
    if (-not $answer.Resolved) {
        $answer.Resolved = Resolve-P20CardArgument -Argument $Argument -Folder @() -WorkItemTypes $WorkItemTypes -AllowPath:$AllowPath -PromptsRoot $PromptsRoot -Space $Space
    }
    return $answer
}

# The alphabet a generated id is drawn from. No 0 O 1 I L B 8 S 5 Z: every one of
# them has a twin when read aloud, written on a whiteboard, or typed from memory.
# Only this half ever GENERATES an id, so the alphabet lives here; the SHAPE it
# must satisfy is the contract, consts.json regex.cardId, and tkTestToolkit
# -Consts holds the two together (500 generated ids, every one must match).

function Get-P20FolderEntryNames {
    <#
        Every name in -Folder, as the disk gives them: a file, a folder, a link
        (a broken one too) and a hidden one. For a caller that must not pick a
        name something already holds -- a new id, an archived round's file name
        -- whatever the hub's link rule says of what holds it. The one listing
        of a folder's names; what is READ from a folder goes through Get-P20HubFiles.
    #>
    param([AllowEmptyString()][string]$Folder)
    if (-not $Folder -or -not (Test-Path -LiteralPath $Folder)) { return @() }
    return @(Get-ChildItem -LiteralPath $Folder -Force -ErrorAction SilentlyContinue | ForEach-Object { $_.Name })
}

function New-P20CardId {
    <#
        A fresh id for a card with no work item: four characters, at least one
        letter and at least one digit, unique in the folders given.

        Random, not a counter. "Highest plus one" is an integer -- it collides
        with a real work item number sooner or later -- and two machines that
        each make a card before a sync make the same one. Four characters from
        26 is ~450,000 ids; a hub holds a few hundred cards.

        RandomNumberGenerator with rejection sampling: PowerShell 5.1 has
        neither RandomNumberGenerator.GetInt32 nor Get-SecureRandom, and
        `byte % 26` favours the first 22 letters.

        Returns $null after -MaxTries collisions. The caller states the refusal.
    #>
    param(
        [string[]]$Folders = @(),
        [hashtable]$WorkItemTypes,
        [int]$MaxTries = 50,
        [scriptblock]$Generator   # a test seam: returns a candidate id
    )

    $taken = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    $pattern = Get-P20CardIdPattern -WorkItemTypes $WorkItemTypes
    foreach ($folder in @($Folders | Where-Object { $_ } | Select-Object -Unique)) {
        foreach ($name in (Get-P20FolderEntryNames -Folder $folder)) {
            $existing = Get-P20CardId -Name $name -Pattern $pattern
            if ($existing) { [void]$taken.Add($existing) }
        }
    }

    # A literal, not $script:...: this file is dot-sourced, and a script-scope
    # read from inside a function resolves to whoever dot-sourced it.
    $alphabet = 'ACDEFGHJKMNPQRTUVWXY234679'
    $whole = '^(?:' + (Get-P20CardIdShape) + ')$'
    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    try {
        for ($try = 0; $try -lt $MaxTries; $try++) {
            if ($Generator) { $candidate = [string](& $Generator) }
            else {
                $chars = New-Object char[] 4
                $one = New-Object byte[] 1
                $limit = 256 - (256 % $alphabet.Length)   # reject the biased tail
                for ($i = 0; $i -lt 4; $i++) {
                    do { $rng.GetBytes($one) } while ($one[0] -ge $limit)
                    $chars[$i] = $alphabet[$one[0] % $alphabet.Length]
                }
                $candidate = -join $chars
            }
            # The shape decides, not this function: all letters, or all digits,
            # is not an id and is simply drawn again.
            if ($candidate -cnotmatch $whole -or $candidate -match '^[0-9]+$') { continue }
            if ($taken.Contains($candidate)) { continue }
            return $candidate
        }
    }
    finally { $rng.Dispose() }
    return $null
}
