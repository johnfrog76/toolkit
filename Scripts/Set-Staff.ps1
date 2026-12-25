<#
.SYNOPSIS
    Staff -- the org file's one writer: start a tree from a preset, staff one seat, or choose the tree in use (the Team Agile add-on).

.DESCRIPTION
    Writes the hub's org file (consts.json org.file, at the hub root beside
    hub.json; docs/hub/org.md). Three forms:

      Staff -Preset S|M|L [-Tree <id>] [-Title <text>] [-Owner <name>]
            [-VpEngineering <model>] [-VpProduct <model>] [-WhatIf]
      Staff -Seat <position>[.<seat>] [-Tree <id>] [-Model <model>] [-Person <name>]
            [-Session <name>] [-Space <slug>] [-RoleName <file>] [-RoleTitle <text>]
            [-Portrait <id>] [-Merges] [-IfMatch <sha256>] [-WhatIf]
      Staff -Seat <position>[.<seat>] -Vacate [-Tree <id>] [-IfMatch <sha256>] [-WhatIf]
      Staff -Activate <tree-id> [-WhatIf]

    -Preset copies the preset of that size (the package's org presets,
    consts.json org.presetsFolder) into the file as a new tree -- creating the
    file when there is none -- with `preset` set to the preset's id and the
    default models filled in (docs/hub/org.md, "The one writer: Staff"; the
    table is $seatDefaults below), the VP of product's seat holding the merge.
    Each is stored as the model map's id
    (Config/models.json): a family resolves through its `current` block, an id
    passes through, nothing is parsed. The PM, the test runner and the merge
    stand-in stay vacant. -VpEngineering and -VpProduct put another model in
    those two seats; -Owner names the owner (the root's seat, a person, never a
    model; the preset's "You" otherwise); -Title names the tree.

    -Seat edits one seat of a saved tree, active or not: the tree in use, or
    the one -Tree names. -Model (a family or an id, stored as the id), -Person,
    -Session, -Space (a team lead's seat only; a Space the toolkit knows) and -Merges are the seat's own;
    -Merges moves the merge to the seat -- it is taken off every other seat of the
    tree that holds it, and the change line names those -- and -Merges:$false
    takes it off the seat. A write that leaves the tree without exactly one
    merging seat prints OrgChart's warning after its change line;
    -RoleName (the role file) and -RoleTitle belong to the POSITION, so they
    change every seat of it. -Portrait is the seat's picture on the Org page, one
    of consts.json org.portraits, on a seat consts.json org.portraitSeats names
    (today every seat), an id another seat reserves is refused naming that seat,
    and an id is refused on any seat the rule does not name; the empty value,
    which takes the key away, goes on any seat (docs/hub/org.md, "A seat's
    portrait"). The owner's seat (the root's) takes -Person and -Portrait only. An empty -Model, -Person, -Session, -Space, -RoleTitle or
    -Portrait takes that key away -- an empty -Portrait is the default picture. -Vacate takes the seat's model and its session away and nothing else:
    a person, the seat's Space, its own roleTitle, its merge and every other key
    stay. It goes alone -- with -Model, -Person or -Session it is a
    contradiction, and any other change is refused beside it -- and never on the
    owner's seat. The seat is <position>.<seat>, or the position's id alone
    where the position has exactly one seat. -IfMatch is the SHA-256 of the
    file's bytes as the caller read them (the agent serves it as the chart's
    etag): a file that has changed since is
    refused, and nothing is written. One line says what changed; a call that
    changes nothing writes nothing.

    The tree's id is -Tree, else the preset's id, then <id>-2 and <id>-3. An id
    that is already a tree is refused -- a tree is never overwritten -- and so
    is a fourth tree. A saved tree is a DRAFT: -Preset never changes the tree in
    use, and only -Activate <tree-id> does. Adding a second tree to a file that
    names no tree in use names the one that was in use, so the file stays
    valid; the first tree of a new file is the only one, and so the one in use.

    Every write reads the file, changes only what the command names, keeps every
    other tree, key and note in its order, checks the result with the reader's
    own checks (Scripts/Read-OrgChart.ps1), and writes it as two-space JSON,
    UTF-8 with no BOM, through Write-CardText: a created file is LF, an edited
    one keeps its own line ending. The bytes go to a temp file beside it and
    are renamed over it, so a write that fails leaves the file as it was. -WhatIf prints the file it would write and
    writes nothing. It never prompts.

.PARAMETER Tree
    The id of the tree: the new tree's with -Preset, the one to put in use with -Activate alone.
.PARAMETER Preset
    S, M or L: the preset to start the tree from.
.PARAMETER Title
    The new tree's title, in place of the preset's.
.PARAMETER Owner
    The owner's name, on the root's seat, in place of the preset's "You".
.PARAMETER VpEngineering
    The VP of engineering's model: a model id or a family; the default otherwise.
.PARAMETER VpProduct
    The VP of product's model: a model id or a family; the default otherwise.
.PARAMETER Seat
    The seat to edit, as <position>.<seat>: the position's id, a dot, the seat's id;
    or the position's id alone, where the position has exactly one seat.
.PARAMETER Model
    The seat's model: a family (opus) or a model id; stored as the id. Empty takes it away.
.PARAMETER Person
    The person in the seat; on the owner's seat, the owner's name.
.PARAMETER Session
    The seat's session name, the address readies and messages go to.
.PARAMETER Space
    The Space the seat serves, a team lead's: a slug the toolkit knows.
.PARAMETER RoleName
    The position's role file (its prompt), for every seat of the position.
.PARAMETER RoleTitle
    The position's title, for every seat of the position.
.PARAMETER Portrait
    The seat's portrait on the Org page: one of consts.json org.portraits. Empty is the default. On any seat org.portraitSeats names (today every seat); one no other seat reserves.
.PARAMETER Merges
    Give the seat the merge. An org has one seat that merges, so the flag MOVES:
    it is taken off every other seat of the tree that holds it, and the change
    line names where it came from. -Merges:$false takes it off this seat alone.
.PARAMETER Vacate
    Take the seat's model and its session away, and nothing else. Not on the owner's seat.
.PARAMETER IfMatch
    The SHA-256 of org.json's bytes as they were read; a file that has changed since is refused.
.PARAMETER Activate
    Make the tree -Tree names the one in use. Not with -Preset: a saved tree is a draft.
.PARAMETER WhatIf
    Print the file it would write, and write nothing.

.EXAMPLE
    {cliPrefix}Staff -Preset S -Owner Sam
.EXAMPLE
    {cliPrefix}Staff -Preset M -Tree branch -VpProduct opus -WhatIf
.EXAMPLE
    {cliPrefix}Staff -Seat vp-engineering.vp-engineering -Model opus -Session desk-one
.EXAMPLE
    {cliPrefix}Staff -Seat owner.owner -Person Sam
.EXAMPLE
    {cliPrefix}Staff -Seat owner -Portrait new-hire
.EXAMPLE
    {cliPrefix}Staff -Seat vp-product -Model fable
.EXAMPLE
    {cliPrefix}Staff -Seat merge-stand-in -Merges
.EXAMPLE
    {cliPrefix}Staff -Seat vp-engineering -Vacate
.EXAMPLE
    {cliPrefix}Staff -Activate branch

.NOTES
    PowerShell 5.1 compatible (ASCII dashes only).
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $false, Position = 0)]
    [string]$Tree,
    [Parameter(Mandatory = $false)]
    [string]$Preset,
    [Parameter(Mandatory = $false)]
    [string]$Title,
    [Parameter(Mandatory = $false)]
    [string]$Owner,
    [Parameter(Mandatory = $false)]
    [string]$VpEngineering,
    [Parameter(Mandatory = $false)]
    [string]$VpProduct,
    [Parameter(Mandatory = $false)]
    [string]$Seat,
    [Parameter(Mandatory = $false)]
    [string]$Model,
    [Parameter(Mandatory = $false)]
    [string]$Person,
    [Parameter(Mandatory = $false)]
    [string]$Session,
    [Parameter(Mandatory = $false)]
    [string]$Space,
    [Parameter(Mandatory = $false)]
    [string]$RoleName,
    [Parameter(Mandatory = $false)]
    [string]$RoleTitle,
    [Parameter(Mandatory = $false)]
    [string]$Portrait,
    [Parameter(Mandatory = $false)]
    [switch]$Merges,
    [Parameter(Mandatory = $false)]
    [switch]$Vacate,
    [Parameter(Mandatory = $false)]
    [string]$IfMatch,
    [Parameter(Mandatory = $false)]
    [switch]$Activate,
    [Parameter(Mandatory = $false)]
    [switch]$WhatIf,
    [Parameter(Mandatory = $false)]
    [switch]$Help
)

$repoRoot = Split-Path -Parent $PSScriptRoot

. (Join-Path $PSScriptRoot 'Initialize-CliFallbacks.ps1')

$p = Get-CliPrefix
$usage = "${p}Staff -Preset S|M|L [-Tree <id>] [-Title <text>] [-Owner <name>] [-VpEngineering <model>] [-VpProduct <model>] [-WhatIf]  |  ${p}Staff -Seat <position>[.<seat>] [-Tree <id>] [-Model <model>] [-Person <name>] [-Session <name>] [-Space <slug>] [-RoleName <file>] [-RoleTitle <text>] [-Portrait <id>] [-Merges] [-IfMatch <sha256>] [-WhatIf]  |  ${p}Staff -Seat <position>[.<seat>] -Vacate [-Tree <id>] [-IfMatch <sha256>] [-WhatIf]  |  ${p}Staff -Activate <tree-id> [-WhatIf]"

if ($Help) {
    Write-Host ""
    Write-Host "  ${p}Staff -- the org file's one writer" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "  Usage:" -ForegroundColor Yellow
    Write-Host "    ${p}Staff -Preset S|M|L [-Tree <id>] [-Title <text>] [-Owner <name>] [-VpEngineering <model>] [-VpProduct <model>] [-WhatIf]"
    Write-Host "    ${p}Staff -Seat <position>[.<seat>] [-Tree <id>] [-Model <model>] [-Person <name>] [-Session <name>] [-Space <slug>] [-RoleName <file>] [-RoleTitle <text>] [-Portrait <id>] [-Merges] [-IfMatch <sha256>] [-WhatIf]"
    Write-Host "    ${p}Staff -Seat <position>[.<seat>] -Vacate [-Tree <id>] [-IfMatch <sha256>] [-WhatIf]"
    Write-Host "    ${p}Staff -Activate <tree-id> [-WhatIf]"
    Write-Host ""
    Write-Host "  -Preset saves a tree from a preset, with the default models, as a draft; -Seat staffs one seat, and -Vacate empties it; -Activate chooses the tree in use."
    Write-Host "  A seat is <position>.<seat>, or the position alone where it has one seat."
    Write-Host "  A tree is never overwritten, and a file holds at most three. -WhatIf writes nothing."
    Write-Host "  An org has one seat that merges: -Merges moves the merge to the seat, off every other; -Merges:`$false takes it off."
    Write-Host ""
    return
}

. (Join-Path $PSScriptRoot 'Resolve-HubConfig.ps1')
. (Join-Path $PSScriptRoot 'Get-Consts.ps1')
. (Join-Path $PSScriptRoot 'Read-OrgChart.ps1')
. (Join-Path $PSScriptRoot 'Write-CardText.ps1')
. (Join-Path $PSScriptRoot 'Write-ConfigJson.ps1')
. (Join-Path $PSScriptRoot 'Get-PromptFileStatus.ps1')

$fileName = Get-P20OrgFileName
$cfg = $global:P20Config
$maxTrees = 3

# The default models (docs/hub/org.md, "The one writer: Staff"), keyed by the
# ROLE a position names -- its prompt, the role file -- not by its id, so a
# preset may call its offices what it likes (lead-team-1, lead-team-2) and each
# still starts staffed: the role -> the family its seats start with. Every pool
# (a position with no seats: the builders) has its default-model line set to
# the pool's family instead. Every other seat starts vacant.
# The Org tab's seat dialog fills a vacant seat with the same defaults, so both
# read them from consts.json: the two VPs' from org.steps (the "Use this org"
# steps' defaults), by the role files org.roles names, and every other role's
# from org.roleDefaults.
$orgConsts = (Get-P20Consts).org
$steps = $orgConsts.steps
$roleEngineering = [string]$orgConsts.roles.vpEngineering
$roleProduct = [string]$orgConsts.roles.vpProduct
$seatDefaults = [ordered]@{
    $roleEngineering = [string]$steps.vpEngineering
    $roleProduct     = [string]$steps.vpProduct
}
foreach ($prop in $orgConsts.roleDefaults.PSObject.Properties) { $seatDefaults[$prop.Name] = [string]$prop.Value }
$poolDefault = 'sonnet'
$mergesRole = $roleProduct

function Stop-Staff([string]$Message, [string]$Hint = '') {
    if (-not $Hint) { $Hint = "Usage: $usage" }
    Write-CliError -Message $Message -Hint $Hint
    exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
}

# -- What was asked ------------------------------------------------------------------

# A switch given as false (-Vacate:$false) is a switch not given: every check
# below asks $PSBoundParameters, so it is taken out of it once, here. -Merges is
# the one switch whose false is a change: -Merges:$false takes the flag off the
# seat, so it stays among the bound parameters and $Merges says which way.
foreach ($name in @('Vacate', 'Activate', 'WhatIf')) {
    if ($PSBoundParameters.ContainsKey($name) -and -not $PSBoundParameters[$name]) { [void]$PSBoundParameters.Remove($name) }
}

$Tree = ([string]$Tree).Trim()
$Preset = ([string]$Preset).Trim()
$Seat = ([string]$Seat).Trim()
$creating = [bool]$Preset
$seating = $PSBoundParameters.ContainsKey('Seat')
$presetOnly = @('Title', 'Owner', 'VpEngineering', 'VpProduct')
$seatOnly = @('Model', 'Person', 'Session', 'Space', 'RoleName', 'RoleTitle', 'Portrait', 'Merges', 'Vacate', 'IfMatch')
if ($creating -and $Activate) {
    Stop-Staff '-Activate does not go with -Preset: a saved tree is a draft, and the tree in use stays as it was.' `
        "Save it first, then put it in use with '${p}Staff -Activate <tree-id>'."
}
if ($seating -and ($creating -or $Activate)) {
    $other = '-Preset'
    if ($Activate) { $other = '-Activate' }
    Stop-Staff "-Seat does not go with ${other}: it edits one seat of a tree that is already saved." `
        "Run them one at a time: '${p}Staff -Seat <position>.<seat> ...' edits a seat."
}
if (-not $creating -and -not $Activate -and -not $seating) {
    Stop-Staff 'Nothing to do: give -Preset S|M|L to add a tree, -Seat <position>.<seat> to staff a seat, or -Activate <tree-id> to choose the tree in use.'
}
if (-not $seating) {
    foreach ($name in $seatOnly) {
        if ($PSBoundParameters.ContainsKey($name)) { Stop-Staff "-$name goes with -Seat: it changes the seat -Seat names." }
    }
}
if (-not $creating) {
    foreach ($name in $presetOnly) {
        if ($PSBoundParameters.ContainsKey($name)) { Stop-Staff "-$name goes with -Preset: it fills the tree -Preset adds." }
    }
}
if ($Activate -and -not $Tree) { Stop-Staff '-Activate needs the id of the tree to put in use.' }
if ($seating) {
    if (-not $Seat) { Stop-Staff '-Seat needs the seat to edit, as <position>.<seat>.' }
    $asked = @($seatOnly | Where-Object { $_ -ne 'IfMatch' -and $PSBoundParameters.ContainsKey($_) })
    if ($asked.Count -eq 0) {
        Stop-Staff "Nothing to change in '$Seat': give -Model, -Person, -Session, -Space, -RoleName, -RoleTitle, -Merges, -Portrait or -Vacate."
    }
    # -Vacate takes the model and the session away and changes nothing else, so it goes alone.
    if ($Vacate) {
        foreach ($name in @('Model', 'Person', 'Session')) {
            if ($PSBoundParameters.ContainsKey($name)) {
                # A person is neither a model nor a session: -Vacate keeps it, so -Person is said apart.
                $why = "-Vacate takes the seat's model and session away, and -$name sets one."
                if ($name -eq 'Person') { $why = "-Vacate keeps the seat's person, and -Person changes it." }
                Stop-Staff "-Vacate and -$name contradict each other: $why" `
                    "Run '${p}Staff -Seat $Seat -Vacate' on its own, or give -$name without -Vacate."
            }
        }
        foreach ($name in @('Space', 'RoleName', 'RoleTitle', 'Merges', 'Portrait')) {
            if ($PSBoundParameters.ContainsKey($name)) {
                Stop-Staff "-Vacate takes away the model and the session and changes nothing else, so -$name does not go with it." `
                    "Run them one at a time: '${p}Staff -Seat $Seat -Vacate', then the other change."
            }
        }
    }
    # A typed value is one line of text: a newline, a tab or any other control
    # character is refused, never stored.
    foreach ($name in @('Person', 'Session', 'RoleTitle', 'Space', 'Model', 'RoleName', 'Portrait')) {
        if ($PSBoundParameters.ContainsKey($name) -and ([string]$PSBoundParameters[$name]) -match '[\x00-\x1F\x7F]') {
            Stop-Staff "-$name holds a control character (a newline, a tab or another): it is one line of text, so nothing was written." `
                "Give -$name as one line, with no tab."
        }
    }
    # A portrait is one the tool draws (consts.json org.portraits), matched exactly
    # after a trim; an empty one is the default, which takes the key away.
    if ($PSBoundParameters.ContainsKey('Portrait') -and ([string]$Portrait).Trim() -and -not (Test-P20OrgPortrait $Portrait)) {
        Stop-Staff "-Portrait '$(([string]$Portrait).Trim())' is not a portrait this tool draws. Portraits: $((Get-P20OrgPortraits) -join ', ')." `
            "Give one of those, or -Portrait '' for the seat's own default (docs/hub/org.md, `"A seat's portrait`")."
    }
    if ($PSBoundParameters.ContainsKey('IfMatch') -and ([string]$IfMatch).Trim() -notmatch '^[0-9A-Fa-f]{64}$') {
        Stop-Staff "-IfMatch '$IfMatch' is not a SHA-256: 64 hex digits, the hash of $fileName's bytes as you read them." `
            'The Org page sends the etag GET /api/ritual/org served; typed by hand, leave it out.'
    }
}

# "The hub resolved" is not "a hub was configured" (OrgChart's own rule).
$hubRoot = ''
if ($cfg) { $hubRoot = [string]$cfg.PromptsRoot }
if (-not (Get-P20ConfiguredHub -PackageRoot $repoRoot)) {
    Stop-Staff "No hub is configured, so there is no $fileName to write." `
        "Point the toolkit at your hub with '${p}Config -Set promptsRoot=<folder>'; the chart is $fileName at its root (docs/hub/org.md)."
}
if (-not (Test-P20HubRoot $hubRoot)) { Stop-Staff (Get-P20HubMissingMessage $hubRoot) ' ' }
$orgPath = Join-Path $hubRoot $fileName

# -- Reading what is there -------------------------------------------------------------

function ConvertFrom-StaffJson([string]$Text) {
    # PowerShell 7 turns an ISO-looking string into a date unless told not to
    # (-DateKind String, 7.3+); 5.1 never does. A note that held a timestamp must
    # come back as the text it was.
    $cmd = Get-Command ConvertFrom-Json
    if ($cmd.Parameters.ContainsKey('DateKind')) { return ($Text | ConvertFrom-Json -DateKind String -ErrorAction Stop) }
    return ($Text | ConvertFrom-Json -ErrorAction Stop)
}

function Set-StaffField($Object, [string]$Name, $Value) {
    # Set a key in place when it is there (its position kept), else add it at the end.
    foreach ($prop in $Object.PSObject.Properties) {
        if ($prop.Name -ceq $Name) { $prop.Value = $Value; return }
    }
    $Object | Add-Member -NotePropertyName $Name -NotePropertyValue $Value
}

function Get-StaffHash([byte[]]$Bytes) {
    # The SHA-256 of a file's bytes, lowercase hex: the etag the agent serves
    # (agent/solitaire/org.py), so the page's -IfMatch is compared byte for byte.
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try { $hash = $sha.ComputeHash($Bytes) } finally { $sha.Dispose() }
    return (-join ($hash | ForEach-Object { $_.ToString('x2') }))
}
function Get-StaffBytes {
    if (-not (Test-Path -LiteralPath $orgPath -PathType Leaf)) { return $null }
    return , [System.IO.File]::ReadAllBytes($orgPath)
}
# The words are consts.json org.changedSince: the seat dialog finds them in the answer.
$conflict = "$fileName $([string](Get-P20Consts).org.changedSince); reload and try again."
$conflictHint = "Nothing was written. Read it again (${p}OrgChart, or reload the Org page), then make the change."

$exists = Test-Path -LiteralPath $orgPath -PathType Leaf
$data = $null
$trees = @()
$readHash = ''
if ($exists) { $readHash = Get-StaffHash (Get-StaffBytes) }
# A file that is not there is said as that, below, not as a change.
if ($exists -and $seating -and $PSBoundParameters.ContainsKey('IfMatch') -and $readHash -ne ([string]$IfMatch).Trim().ToLowerInvariant()) {
    Stop-Staff $conflict $conflictHint
}
if ($exists) {
    $before = Read-P20OrgChart -PromptsRoot $hubRoot -PackageRoot $repoRoot
    if ($before.Status -ne 'ok') {
        Stop-Staff "$orgPath is not valid now, so nothing was written: $($before.Message)" `
            "Fix the file first; ${p}OrgChart says what is wrong, and docs/hub/org.md lists what is checked."
    }
    # One snapshot of the file serves every read below: its tree, and what its
    # seats reserve before this write (the uniqueness check at the end).
    $origText = Read-CardText -Path $orgPath
    $data = ConvertFrom-StaffJson $origText
    $trees = (Get-P20OrgItems (Get-P20OrgField $data 'trees'))
}
elseif ($seating) {
    Stop-Staff "There is no $fileName in the hub, so there is no seat to staff." `
        "Start one with '${p}Staff -Preset S|M|L'; docs/hub/org.md has the shape."
}
elseif (-not $creating) {
    Stop-Staff "There is no $fileName in the hub, so there is no tree to put in use." `
        "Start one with '${p}Staff -Preset S|M|L'; docs/hub/org.md has the shape."
}
$treeIds = @($trees | ForEach-Object { Get-P20OrgText (Get-P20OrgField $_ 'id') })
$activeBefore = ''
if ($data) { $activeBefore = Get-P20OrgText (Get-P20OrgField $data 'activeTree') }
# The tree in use as the reader sees it: the file's activeTree, or its one tree.
$inUseBefore = ''
if ($exists) { $inUseBefore = [string]$before.ActiveTree }

# A model, as a seat stores it: an id the model map has a row for passes
# through, a family resolves through its current block -- looked up, never
# parsed -- and anything else is refused, naming the families.
$models = Get-P20ModelMap -PackageRoot $repoRoot
$resolve = {
    param([string]$Text, [string]$Switch)
    $want = ([string]$Text).Trim()
    if ($models.Contains($want)) { return $want }
    $id = Get-P20ModelForSize -Size $want -PackageRoot $repoRoot
    if ($id) { return $id }
    $families = @((ConvertFrom-StaffJson (Read-CardText -Path (Join-Path $repoRoot ([string](Get-P20Consts).models.file)))).current.PSObject.Properties.Name)
    Stop-Staff "$Switch '$want' is not a model id or a family in $([string](Get-P20Consts).models.file). Families: $($families -join ', ')." `
        'Give a family (opus) or a model id the map has a row for (claude-opus-5-5).'
}

# -- The tree -Preset adds ---------------------------------------------------------------

$newTree = $null
$presetId = ''
if ($creating) {
    $presetDir = Join-Path $repoRoot ([string](Get-P20Consts).org.presetsFolder)
    $presetFile = $null
    $sizes = New-Object System.Collections.Generic.List[string]
    foreach ($file in @(Get-ChildItem -LiteralPath $presetDir -Filter '*.json' -File -ErrorAction SilentlyContinue | Sort-Object Name)) {
        try { $candidate = ConvertFrom-StaffJson (Read-CardText -Path $file.FullName) } catch { continue }
        $size = Get-P20OrgText (Get-P20OrgField $candidate 'size')
        if ($size) { $sizes.Add($size) }
        if ($size -and $size -eq $Preset) { $presetFile = $candidate }
    }
    if (-not $presetFile) {
        Stop-Staff "-Preset '$Preset' is not a preset size. The presets are: $((@($sizes | Sort-Object { @('S', 'M', 'L').IndexOf($_) }) -join ', '))." `
            "docs/hub/org.md, `"Org presets`", lists them."
    }
    $presetId = Get-P20OrgText (Get-P20OrgField $presetFile 'id')

    # The models: what was passed, else the defaults; each looked up in the model map.
    # A given model is resolved on its own: a default is looked up only where none was given.
    if ($PSBoundParameters.ContainsKey('VpEngineering')) { $vpEngModel = & $resolve $VpEngineering '-VpEngineering' }
    else { $vpEngModel = & $resolve $seatDefaults[$roleEngineering] 'the default' }
    if ($PSBoundParameters.ContainsKey('VpProduct')) { $vpProdModel = & $resolve $VpProduct '-VpProduct' }
    else { $vpProdModel = & $resolve $seatDefaults[$roleProduct] 'the default' }
    if ($PSBoundParameters.ContainsKey('Owner') -and -not ([string]$Owner).Trim()) { Stop-Staff '-Owner needs a name: the owner is a person, in your own words.' }
    if ($PSBoundParameters.ContainsKey('Title') -and -not ([string]$Title).Trim()) { Stop-Staff '-Title needs the words to call the tree.' }

    # The tree's id, and the room for it.
    if ($trees.Count -ge $maxTrees) {
        Stop-Staff "$fileName already holds $($trees.Count) trees ($($treeIds -join ', ')): a file holds at most $maxTrees, so nothing was written." `
            "Remove a tree by hand first, or choose one of these with '${p}Staff -Activate <tree-id>'."
    }
    $newId = $Tree
    if ($newId) {
        # A plain word, so the 'Staff -Activate <id>' this prints always types as it reads.
        if ($newId -cnotmatch '^[A-Za-z0-9_-]+$') {
            Stop-Staff "-Tree '$newId' is not a plain word: a tree id is letters, digits, - and _." `
                'Give an id such as branch or our-org-2.'
        }
        if ($treeIds -ccontains $newId) {
            Stop-Staff "'$newId' is already a tree in $fileName, and a tree is never overwritten. Trees: $($treeIds -join ', ')." `
                "Give another id with -Tree, or choose that tree with '${p}Staff -Activate $newId'."
        }
    }
    else {
        foreach ($try in @($presetId, "$presetId-2", "$presetId-3")) {
            if ($treeIds -cnotcontains $try) { $newId = $try; break }
        }
        if (-not $newId) {
            Stop-Staff "The ids $presetId, $presetId-2 and $presetId-3 are all trees in $fileName already." 'Give the new tree an id of its own with -Tree.'
        }
    }

    # The tree: the preset's own keys in its order, under the new id, with the
    # preset named. The preset file's own notes (its _ keys) describe the preset,
    # not the tree, so they stay in the package.
    $newTree = [pscustomobject][ordered]@{ id = $newId; preset = $presetId }
    foreach ($prop in $presetFile.PSObject.Properties) {
        if ($prop.Name.StartsWith('_') -or $prop.Name -ceq 'id' -or $prop.Name -ceq 'preset') { continue }
        $newTree | Add-Member -NotePropertyName $prop.Name -NotePropertyValue $prop.Value
    }
    if ($PSBoundParameters.ContainsKey('Title')) { Set-StaffField $newTree 'title' $Title.Trim() }
    foreach ($position in (Get-P20OrgItems (Get-P20OrgField $newTree 'positions'))) {
        $role = Get-P20OrgText (Get-P20OrgField $position 'prompt')
        $seats = (Get-P20OrgItems (Get-P20OrgField $position 'seats'))
        $isRoot = -not (Get-P20OrgText (Get-P20OrgField $position 'reportsTo'))
        if ($isRoot) {
            if ($PSBoundParameters.ContainsKey('Owner')) {
                foreach ($oneSeat in $seats) { Set-StaffField $oneSeat 'person' $Owner.Trim() }
            }
            continue
        }
        if ($seats.Count -eq 0) {
            Set-StaffField $position 'defaultModel' (& $resolve $poolDefault 'the default')
            continue
        }
        $presetModel = ''
        if ($role -ceq $roleEngineering) { $presetModel = $vpEngModel }
        elseif ($role -ceq $roleProduct) { $presetModel = $vpProdModel }
        elseif ($role -and $seatDefaults.Contains($role)) { $presetModel = & $resolve $seatDefaults[$role] 'the default' }
        if (-not $presetModel) { continue }
        foreach ($oneSeat in $seats) {
            Set-StaffField $oneSeat 'model' $presetModel
            if ($role -ceq $mergesRole) { Set-StaffField $oneSeat 'merges' $true }
        }
    }
}
elseif ($Activate) {
    if ($treeIds -cnotcontains $Tree) {
        Stop-Staff "-Activate names '$Tree', which is not a tree in $fileName. Trees: $($treeIds -join ', ')." `
            "${p}OrgChart -Tree <id> prints one; '${p}Staff -Preset S|M|L' adds one."
    }
}
else {
    # -- The seat -Seat edits -----------------------------------------------------------
    # One seat of a saved tree, active or not: the tree -Tree names, else the one
    # in use. The role name (the position's prompt) and the role title (its
    # title) are the POSITION's, so they change for every seat of it (docs/hub/org.md,
    # "The one writer: Staff"); everything else is the seat's own.
    $seatTreeId = $Tree
    if (-not $seatTreeId) { $seatTreeId = $inUseBefore }
    if ($treeIds -cnotcontains $seatTreeId) {
        Stop-Staff "-Tree names '$seatTreeId', which is not a tree in $fileName. Trees: $($treeIds -join ', ')." `
            "${p}OrgChart -Tree <id> prints one."
    }
    $seatTree = $trees | Where-Object { (Get-P20OrgText (Get-P20OrgField $_ 'id')) -ceq $seatTreeId } | Select-Object -First 1
    $seatPositions = Get-P20OrgItems (Get-P20OrgField $seatTree 'positions')
    # <position>.<seat>, every dot tried (an id may hold one), else the position's
    # id alone where it has exactly one seat: one rule, Resolve-P20OrgSeatAddress.
    $found = Resolve-P20OrgSeatAddress -Positions $seatPositions -Address $Seat
    if ($found.Kind -eq 'several-seats') {
        Stop-Staff "'$Seat' is a position of $(@($found.Seats).Count) seats in the tree '$seatTreeId', so it does not say which. Its seats: $(@($found.Seats) -join ', ')." `
            "Name one as <position>.<seat>: '${p}Staff -Seat $(@($found.Seats)[0]) ...'."
    }
    if ($found.Kind -eq 'pool') {
        Stop-Staff "'$Seat' is a pool in the tree '$seatTreeId': a position with no seats, so there is no seat to staff." `
            "A pool's line is its default model (docs/hub/org.md); ${p}OrgChart -Tree $seatTreeId prints the tree."
    }
    if ($found.Kind -ne 'ok') {
        $names = New-Object System.Collections.Generic.List[string]
        foreach ($position in $seatPositions) {
            foreach ($candidate in (Get-P20OrgItems (Get-P20OrgField $position 'seats'))) {
                $names.Add("$(Get-P20OrgText (Get-P20OrgField $position 'id')).$(Get-P20OrgText (Get-P20OrgField $candidate 'id'))")
            }
        }
        $shape = ''
        if ($Seat.IndexOf('.') -lt 0) { $shape = ' A seat is named <position>.<seat>, or <position> where the position has one seat.' }
        Stop-Staff "'$Seat' is not a seat of the tree '$seatTreeId'.$shape Seats: $($names -join ', ')." `
            "${p}OrgChart -Tree $seatTreeId prints the tree; a position with no seats is a pool, and has none to staff."
    }
    $editPosition = $found.Position
    $editSeat = $found.Seat
    # The change line names the seat by its whole address, however it was typed:
    # <position>.<seat>, or, where either id holds a dot and the plain form could
    # be read two ways, each id quoted -- 'x.y'.'z' -- as the writer resolved it.
    $editPositionId = Get-P20OrgText (Get-P20OrgField $editPosition 'id')
    $editSeatId = Get-P20OrgText (Get-P20OrgField $editSeat 'id')
    $seatAddress = Format-P20OrgSeatAddress $editPositionId $editSeatId

    # The owner's seat -- the root's -- is a person in the user's own words, never a model.
    $isRoot = -not (Get-P20OrgText (Get-P20OrgField $editPosition 'reportsTo'))
    if ($isRoot -and $Vacate) {
        Stop-Staff "The owner's seat cannot be vacated: the owner is a person, and the seat always has one." `
            "Name another owner with '${p}Staff -Seat $seatAddress -Person <name>'."
    }
    # A portrait goes on a seat the one rule names (consts.json org.portraitSeats,
    # Test-P20OrgTakesPortrait): an id is refused on any other seat, naming the
    # seats of this tree that take one.
    $takes = { param($Position) Test-P20OrgTakesPortrait -IsRoot (-not (Get-P20OrgText (Get-P20OrgField $Position 'reportsTo'))) -Prompt (Get-P20OrgText (Get-P20OrgField $Position 'prompt')) }
    # The empty value goes on ANY seat: it takes a hand-written portrait away, or writes nothing.
    if ($PSBoundParameters.ContainsKey('Portrait') -and ([string]$Portrait).Trim() -and -not (& $takes $editPosition)) {
        $editTitle = Get-P20OrgText (Get-P20OrgField $editPosition 'title')
        if (-not $editTitle) { $editTitle = $editPositionId }
        $taking = New-Object System.Collections.Generic.List[string]
        foreach ($position in $seatPositions) {
            if (-not (& $takes $position)) { continue }
            foreach ($candidate in (Get-P20OrgItems (Get-P20OrgField $position 'seats'))) {
                $taking.Add("$(Get-P20OrgText (Get-P20OrgField $position 'id')).$(Get-P20OrgText (Get-P20OrgField $candidate 'id'))")
            }
        }
        $which = 'none of its seats takes one'
        if ($taking.Count -gt 0) { $which = "the seats that take one: $($taking -join ', ')" }
        Stop-Staff "-Portrait does not go on '$seatAddress', a $editTitle's seat: in the tree '$seatTreeId', $which." `
            "Choose a portrait on one of those seats: '${p}Staff -Seat <position>.<seat> -Portrait <id>' (docs/hub/org.md, `"A seat's portrait`")."
    }
    # A chosen portrait is unique across the tree: an id another seat of it
    # reserves -- staffed or vacant, its own portrait, or an executive's face
    # (consts.json org.executivePortraits) when it holds none -- is taken. Read
    # from the reader's own chart (reserves). The id the seat already stores is never taken from it:
    # the same again is a re-choice, and writes nothing.
    $wantPortrait = ([string]$Portrait).Trim()
    $storedPortrait = Get-P20OrgText (Get-P20OrgField $editSeat 'portrait')
    if ($wantPortrait -and (Test-P20OrgPortrait $wantPortrait)) {
        $treeRead = Read-P20OrgChart -PromptsRoot $hubRoot -PackageRoot $repoRoot -TreeId $seatTreeId
        $holder = $null
        if ($treeRead.Status -eq 'ok') { $holder = Find-P20OrgPortraitHolder -Chart $treeRead.Chart -Portrait $wantPortrait -Except "$editPositionId.$editSeatId" -Stored $storedPortrait }
        if ($holder) {
            Stop-Staff "-Portrait '$wantPortrait' is taken: $($holder.Address), the $($holder.Title)'s seat, reserves it, and a portrait is one seat's own." `
                "Choose one no other seat reserves; ${p}OrgChart -AsJson gives each seat's under reserves."
        }
    }
    if ($isRoot) {
        # -Portrait goes on the owner's seat where the rule names it, checked above.
        $ownerTakes = '-Person only'
        if (& $takes $editPosition) { $ownerTakes = '-Person and -Portrait only' }
        $notOwner = @($seatOnly | Where-Object { $_ -ne 'IfMatch' -and $_ -ne 'Person' -and $_ -ne 'Portrait' -and $PSBoundParameters.ContainsKey($_) })
        if ($notOwner -contains 'Model') {
            Stop-Staff "The owner's seat takes ${ownerTakes}: -Model does not go on it, because the owner is a person, never a model." `
                "Name the owner with '${p}Staff -Seat $Seat -Person <name>'."
        }
        if ($notOwner.Count -gt 0) {
            Stop-Staff "The owner's seat takes ${ownerTakes}: $((@($notOwner | ForEach-Object { "-$_" })) -join ', ') does not go on it." `
                "Name the owner with '${p}Staff -Seat $Seat -Person <name>'."
        }
        if ($PSBoundParameters.ContainsKey('Person') -and -not ([string]$Person).Trim()) {
            Stop-Staff "-Person needs a name: the owner's seat always has a person, in your own words." `
                "Name the owner with '${p}Staff -Seat $Seat -Person <name>'."
        }
    }
    # A Space is a team lead's (consts.json org.roles.teamLead): the team's Space is
    # its lead seat's. An empty -Space takes the key away on any seat.
    if ($PSBoundParameters.ContainsKey('Space') -and ([string]$Space).Trim()) {
        $leadRole = [string]$orgConsts.roles.teamLead
        $editRole = Get-P20OrgText (Get-P20OrgField $editPosition 'prompt')
        if ($editRole -cne $leadRole) {
            $editTitle = Get-P20OrgText (Get-P20OrgField $editPosition 'title')
            if (-not $editTitle) { $editTitle = Get-P20OrgText (Get-P20OrgField $editPosition 'id') }
            Stop-Staff "-Space is for a team lead's seat, and '$Seat' is a $editTitle's: its position's role is not $leadRole." `
                "Give -Space on a team lead's seat (a position whose role is $leadRole)."
        }
    }
    if ($PSBoundParameters.ContainsKey('Space') -and ([string]$Space).Trim()) {
        $slugs = @(@($cfg.Spaces) | ForEach-Object { [string]$_.slug } | Where-Object { $_ })
        if ($slugs -cnotcontains $Space.Trim()) {
            Stop-Staff "-Space '$($Space.Trim())' is not a Space the hub declares. Spaces: $($slugs -join ', ')." `
                "${p}Env lists the Spaces; give one of those."
        }
    }
    $seatModel = $null
    if ($PSBoundParameters.ContainsKey('Model') -and ([string]$Model).Trim()) { $seatModel = & $resolve $Model '-Model' }

    function Get-StaffSeatLine($Position, $SeatObj, [bool]$WithRole) {
        # The seat as OrgChart prints it -- its label, who sits there, [space],
        # (session), and merges -- and the role file where the role was asked about.
        # Every field -Seat can set is in it, so a change always shows: a seat's own
        # roleTitle with the position's title after it, and a model and a person both.
        $dot = [string][char]0x00B7
        $label = Get-P20OrgText (Get-P20OrgField $Position 'title')
        if (-not $label) { $label = Get-P20OrgText (Get-P20OrgField $Position 'id') }
        $own = Get-P20OrgText (Get-P20OrgField $SeatObj 'roleTitle')
        if ($own) { $label = "$own ($label)" }
        $who = @(@((Get-P20OrgText (Get-P20OrgField $SeatObj 'model')), (Get-P20OrgText (Get-P20OrgField $SeatObj 'person'))) | Where-Object { $_ }) -join ', '
        if (-not $who) { $who = 'vacant' }
        $line = "$label $dot $who"
        $where = Get-P20OrgText (Get-P20OrgField $SeatObj 'space')
        if ($where) { $line += " [$where]" }
        $named = Get-P20OrgText (Get-P20OrgField $SeatObj 'session')
        if ($named) { $line += " ($named)" }
        if ((Get-P20OrgFlag (Get-P20OrgField $SeatObj 'merges')) -eq $true) { $line += " $dot merges" }
        # A portrait only where the reader draws it: the seat the rule names, an id it knows.
        $portrait = Get-P20OrgText (Get-P20OrgField $SeatObj 'portrait')
        $drawn = (Test-P20OrgPortrait $portrait) -and (Test-P20OrgTakesPortrait -IsRoot (-not (Get-P20OrgText (Get-P20OrgField $Position 'reportsTo'))) -Prompt (Get-P20OrgText (Get-P20OrgField $Position 'prompt')))
        if ($drawn) { $line += " $dot portrait: $portrait" }
        if ($WithRole) {
            $role = Get-P20OrgText (Get-P20OrgField $Position 'prompt')
            if (-not $role) { $role = 'no role' }
            $line += " {$role}"
        }
        return $line
    }
    function Set-StaffText($Object, [string]$Name, [string]$Value) {
        # A text key set to its trimmed value, or taken away when the value is empty.
        $v = ([string]$Value).Trim()
        if ($v) { Set-StaffField $Object $Name $v; return }
        foreach ($prop in @($Object.PSObject.Properties)) {
            if ($prop.Name -ceq $Name) { $Object.PSObject.Properties.Remove($prop.Name); return }
        }
    }

    $withRole = $PSBoundParameters.ContainsKey('RoleName')
    $seatBefore = Get-StaffSeatLine $editPosition $editSeat $withRole
    $positionBefore = ConvertTo-P20ConfigJson $editPosition
    if ($PSBoundParameters.ContainsKey('Model')) {
        if ($seatModel) { Set-StaffField $editSeat 'model' $seatModel } else { Set-StaffText $editSeat 'model' '' }
    }
    if ($PSBoundParameters.ContainsKey('Person')) { Set-StaffText $editSeat 'person' $Person }
    if ($PSBoundParameters.ContainsKey('Session')) { Set-StaffText $editSeat 'session' $Session }
    if ($Vacate) {
        Set-StaffText $editSeat 'model' ''
        Set-StaffText $editSeat 'session' ''
    }
    if ($PSBoundParameters.ContainsKey('Space')) { Set-StaffText $editSeat 'space' $Space }
    # An org has exactly one seat that merges (docs/hub/org.md, "The merge: one
    # seat"). -Merges MOVES the flag: it is set on this seat and taken off every
    # other seat of the same tree that holds it, so one call brings a tree from
    # none or two to exactly one. -Merges:$false takes it off this seat alone.
    $mergesFrom = New-Object System.Collections.Generic.List[string]
    if ($PSBoundParameters.ContainsKey('Merges')) {
        if ($Merges) {
            Set-StaffField $editSeat 'merges' $true
            foreach ($position in $seatPositions) {
                foreach ($other in (Get-P20OrgItems (Get-P20OrgField $position 'seats'))) {
                    if ([object]::ReferenceEquals($other, $editSeat)) { continue }
                    if ((Get-P20OrgFlag (Get-P20OrgField $other 'merges')) -ne $true) { continue }
                    $other.PSObject.Properties.Remove('merges')
                    $mergesFrom.Add((Format-P20OrgSeatAddress (Get-P20OrgText (Get-P20OrgField $position 'id')) (Get-P20OrgText (Get-P20OrgField $other 'id'))))
                }
            }
        }
        elseif ((Get-P20OrgFlag (Get-P20OrgField $editSeat 'merges')) -eq $true) {
            $editSeat.PSObject.Properties.Remove('merges')
        }
    }
    if ($PSBoundParameters.ContainsKey('RoleName')) { Set-StaffText $editPosition 'prompt' $RoleName }
    if ($PSBoundParameters.ContainsKey('RoleTitle')) { Set-StaffText $editPosition 'title' $RoleTitle }
    if ($PSBoundParameters.ContainsKey('Portrait')) { Set-StaffText $editSeat 'portrait' $Portrait }
    $seatAfter = Get-StaffSeatLine $editPosition $editSeat $withRole
    if ($mergesFrom.Count -eq 0 -and (ConvertTo-P20ConfigJson $editPosition) -ceq $positionBefore) {
        Write-Output "${seatAddress}: $seatBefore -- nothing changed, so nothing was written."
        return
    }
}

# -- The document to write ----------------------------------------------------------------

$active = $activeBefore
$targetId = $Tree
if ($creating) { $targetId = $newId }
if ($seating) { $targetId = $seatTreeId }
if ($Activate) { $active = $targetId }
$allTrees = @($trees)
if ($creating) { $allTrees = @($trees) + @($newTree) }
# A saved tree is a draft. A file with more than one tree must name the one in
# use, so adding a second to a file that named none (its lone tree was the one
# in use, by the reader's rule) names that tree -- never the draft.
if (-not $active -and $allTrees.Count -gt 1) { $active = $treeIds[0] }

if ($Activate -and $Tree -ceq $inUseBefore) {
    Write-Output "'$Tree' is already the tree in use in $orgPath; nothing was written."
    return
}

# activatedAt (docs/hub/org.md, "An org's state"): the day a tree BECOMES the org
# in use, the one stored fact that tells an inactive org from a draft. -Activate
# stamps the tree it puts in use; a new file's first tree is in use from the
# moment it is saved, so it is stamped then; and a tree added beside an older
# tree in use that has no stamp stamps that tree too, so it reads inactive, not
# draft, once another is put in use.
$today = (Get-Date).ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture)
$treeById = @{}
foreach ($t in $allTrees) { $treeById[(Get-P20OrgText (Get-P20OrgField $t 'id'))] = $t }
# The same holds for the tree -Activate takes out of use: an older file's tree in
# use with no stamp is stamped as it leaves, so it reads inactive, never draft.
# A seat's edit is no change of the tree in use, so it stamps nothing.
if ($creating -and $allTrees.Count -eq 1) { Set-StaffField $newTree 'activatedAt' $today }
elseif (-not $seating -and $inUseBefore -and $treeById.ContainsKey($inUseBefore)) {
    $inUse = $treeById[$inUseBefore]
    if (-not (Get-P20OrgText (Get-P20OrgField $inUse 'activatedAt'))) { Set-StaffField $inUse 'activatedAt' $today }
}
if ($Activate) { Set-StaffField $treeById[$targetId] 'activatedAt' $today }

$doc = [ordered]@{}
if ($active -and -not (Get-P20OrgField $data 'activeTree')) { $doc['activeTree'] = $active }
if ($data) {
    foreach ($prop in $data.PSObject.Properties) {
        if ($prop.Name -ceq 'activeTree') { $doc['activeTree'] = $active; continue }
        if ($prop.Name -ceq 'trees') { $doc['trees'] = $allTrees; continue }
        $doc[$prop.Name] = $prop.Value
    }
}
if (-not $doc.Contains('trees')) { $doc['trees'] = $allTrees }
$text = (ConvertTo-P20ConfigJson $doc) + "`n"

# The result passes the reader's own checks, or nothing is written.
$after = Read-P20OrgText -Text $text -PromptsRoot $hubRoot -PackageRoot $repoRoot -TreeId $targetId -Path $orgPath
if ($after.Status -ne 'ok') {
    Stop-Staff "The $fileName Staff would write does not pass its checks, so nothing was written: $($after.Message)" `
        'docs/hub/org.md lists what is checked.'
}

# Portraits stay unique (docs/hub/org.md, "A seat's portrait"): what
# the tree's seats reserve after this write, read by the reader from the text
# about to be written, against the same tree as the file holds it now. The rule:
# no portrait may end with two or more seats reserving it AND more seats than
# reserved it before -- so a write can neither make a duplicate nor add to one,
# whatever switch it is (-Portrait, -RoleName, -Model on a vacant seat, -Preset),
# while a duplicate a hand edit left behind does not stop an unrelated write.
$heldBefore = Get-P20OrgReservedHolders -Chart $null
if ($exists) {
    # From the text already read and checked above, not a second read of the disk.
    $treeBefore = Read-P20OrgText -Text $origText -PromptsRoot $hubRoot -PackageRoot $repoRoot -TreeId $targetId -Path $orgPath
    if ($treeBefore.Status -eq 'ok') { $heldBefore = Get-P20OrgReservedHolders -Chart $treeBefore.Chart }
}
$heldAfter = Get-P20OrgReservedHolders -Chart $after.Chart
foreach ($face in @($heldAfter.Faces)) {
    $now = @($heldAfter.Seats[$face])
    $was = 0
    $had = @()
    if ($heldBefore.Seats.ContainsKey($face)) { $had = @($heldBefore.Seats[$face]); $was = $had.Count }
    if ($now.Count -lt 2 -or $now.Count -le $was) { continue }
    # The seats, with commas and one "and": a, b and c.
    $named = @($now | ForEach-Object { "$($_.Address) ($($_.Title))" })
    $seats = $named[-1]
    if ($named.Count -gt 1) { $seats = (($named[0..($named.Count - 2)]) -join ', ') + " and $($named[-1])" }
    # What to change first: the seat that stores the face as its portrait, where
    # one does; else the face comes with a role file, so name the position that
    # already holds it and the position that would take it on.
    $stored = @($after.Chart.tree.positions | ForEach-Object { $pos = $_; @($_.seats) | Where-Object { $_.Contains('portrait') -and [string]$_['portrait'] -ceq $face } | ForEach-Object { Format-P20OrgSeatAddress ([string]$pos.id) ([string]$_.id) } }) | Select-Object -First 1
    $hadAddresses = @($had | ForEach-Object { $_.Address })
    $newcomers = @($now | Where-Object { $hadAddresses -cnotcontains $_.Address })
    $takingOn = ''
    if ($newcomers.Count -gt 0) { $takingOn = [string]$newcomers[0].Position }
    if ($stored) {
        $first = "Give $stored another portrait first ('${p}Staff -Seat $stored -Portrait <id>', or -Portrait '' for its own default), then run this again."
    }
    elseif ($had.Count -gt 0) {
        $holder = $had[0]
        $first = "Give the position $($holder.Position) another role first ('${p}Staff -Seat $($holder.Address) -RoleName <file>'), then run this again -- or do not give the position $takingOn the role that reserves '$face'."
    }
    else {
        $first = "Do not give the position $takingOn the role that reserves '$face': each of its seats would reserve it."
    }
    Stop-Staff "This would leave $($now.Count) seats of the tree '$targetId' reserving the portrait '$face': $seats, and a portrait is one seat's own; nothing was written." `
        $first
}

$seatCount = 0
$staffed = 0
foreach ($position in $after.Chart.tree.positions) {
    # Not $seat: PowerShell names are case-blind, and $Seat is -Seat's.
    foreach ($oneSeat in @($position.seats)) {
        $seatCount++
        if ($oneSeat.state -eq 'staffed') { $staffed++ }
    }
}
$what = "'$targetId' is now the tree in use."
if ($creating) {
    $saved = "Saved '$targetId' ($($after.Chart.tree.title), from the preset '$presetId': $seatCount seats, $staffed staffed)"
    if ($allTrees.Count -eq 1) { $what = "$saved; it is the only org, so it is the one in use." }
    else { $what = "$saved as a draft; '$($after.ActiveTree)' stays active. '${p}Staff -Activate $targetId' puts it in use." }
}
if ($seating) {
    $what = "${seatAddress}: $seatBefore -> $seatAfter"
    # The move, named: the seat or seats the merge came from.
    if ($mergesFrom.Count -gt 0) { $what += " (the merge moved from $(Join-P20OrgNames @($mergesFrom.ToArray())))" }
}
# Any write that leaves the tree without exactly one merging seat says so at once,
# in the sentence OrgChart prints (Format-P20OrgMergeLine).
$mergeLine = Format-P20OrgMergeLine -Chart $after.Chart

if ($WhatIf) {
    Write-Output "What if: Staff would write $orgPath. $what"
    if ($mergeLine) { Write-Output $mergeLine }
    Write-Output ''
    Write-Output $text.TrimEnd("`n")
    return
}

# Crash-safe: the new bytes go to a sibling temp file, through Write-CardText,
# and are put over org.json by Install-P20TempFile, the step Write-ConfigJson
# ends in too: a temp name unique to this write, the replacement retried while
# another process has org.json open, and a failure that removes the temp and
# leaves org.json as it was. An edit starts the temp as a copy of the file, so
# Write-CardText reads the file's own line ending there; a create is -New (LF).
$temp = New-P20ConfigTempPath -Path $orgPath
$raced = $false
$writeFailure = $null
$expectedBytes = -1
try {
    if ($exists) {
        # Its bytes only: a copy would carry the file's flags (read-only, immutable) to the temp.
        $seed = [System.IO.File]::ReadAllBytes($orgPath)
        [System.IO.File]::WriteAllBytes($temp, $seed)
        Write-CardText -Path $temp -Content $text
        # The length the temp must have: the text in UTF-8 with no BOM, in the line ending of the
        # bytes it was seeded with (the same ones Write-CardText read).
        $ending = $text -replace "`r`n", "`n"
        if ([System.Text.Encoding]::UTF8.GetString($seed).Contains("`r`n")) { $ending = $ending -replace "`n", "`r`n" }
        $expectedBytes = (New-Object System.Text.UTF8Encoding $false).GetByteCount($ending)
    }
    else {
        Write-CardText -Path $temp -Content $text -New
        $expectedBytes = (New-Object System.Text.UTF8Encoding $false).GetByteCount(($text -replace "`r`n", "`n"))
    }
}
catch { $writeFailure = Get-P20InnermostException $_.Exception }
# -IfMatch holds to the last moment: a file changed, or gone, while this ran is not overwritten.
if (-not $writeFailure -and $seating -and $PSBoundParameters.ContainsKey('IfMatch')) {
    try {
        $nowBytes = Get-StaffBytes
        if ($null -eq $nowBytes -or (Get-StaffHash $nowBytes) -ne $readHash) { $raced = $true }
    }
    catch { $writeFailure = Get-P20InnermostException $_.Exception }
}
if ($raced) { Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue }
else {
    try { Install-P20TempFile -Temp $temp -Path $orgPath -ExpectedBytes $expectedBytes -WriteFailure $writeFailure }
    catch {
        Stop-Staff ([string]$_.Exception.Message) "$(Get-P20WriteRefusalHint)"
    }
}
if ($raced) { Stop-Staff $conflict $conflictHint }
Write-Output $what
if ($mergeLine) { Write-Output $mergeLine }
if ($seating) { Write-Output "Wrote $orgPath." }
else { Write-Output "Wrote $orgPath. ${p}OrgChart prints the tree in use; ${p}OrgChart -Tree $targetId prints this one." }
