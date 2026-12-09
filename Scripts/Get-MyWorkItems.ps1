<#
.SYNOPSIS
    Lists the work items assigned to you, from the board's own tracker.
.DESCRIPTION
    The verb is the same on every board; WHICH tracker answers follows the
    board's address (D-G4): an Azure DevOps
    board runs a WIQL query through az, a GitHub board searches your assigned
    issues through gh. One table shape either way.
.PARAMETER State
    Filter by state. On an ADO board: a WIQL state ("Active", "New"), default
    all non-closed. On a GitHub board: open, closed or all, default open.
#>
[CmdletBinding()]
param(
    [string]$State
)

$cfg = $global:P20Config
$org = $cfg.Org
$esc = [char]27
$bel = [char]7

# -- The dispatch: the board's address names the tracker that answers --------
. (Join-Path $PSScriptRoot 'Resolve-Tracker.ps1')
. (Join-Path $PSScriptRoot 'Invoke-TrackerRead.ps1')
# Which space, which tracker.
Write-P20TrackerHeader -Name $cfg.ActiveOrgName -OrgUrl $org
if ((Resolve-P20Tracker -OrgUrl $org) -eq 'github') {
    $owner = Get-P20TrackerOwner -OrgUrl $org
    # An owner/repo-grained address scopes the search to that one repo; an
    # owner-grained one spans everything of theirs, the WIQL org-wide shape.
    $rest = ("$org".Trim() -replace '^[a-zA-Z][a-zA-Z0-9+.-]*://', '').Split('/')
    $repoGrain = if ($rest.Count -ge 3 -and $rest[2]) { "$owner/$($rest[2])" } else { $null }

    $ghState = switch -Regex ("$State") {
        '^(?i)closed$' { 'closed'; break }
        '^(?i)all$' { 'all'; break }
        default { 'open' }
    }
    $ghArgs = @('search', 'issues', '--assignee', '@me', '--state', $ghState,
        '--json', 'number,title,state,repository,updatedAt,url', '--limit', '50')
    if ($repoGrain) { $ghArgs += @('--repo', $repoGrain) } else { $ghArgs += @('--owner', $owner) }

    $searchRead = Invoke-P20TrackerRead 'gh' $ghArgs
    $issues = $null
    $searchJson = (@($searchRead.Out) -join "`n")
    if ($searchRead.Code -eq 0 -and $searchJson.Trim()) { $issues = $searchJson | ConvertFrom-Json }
    if ($searchRead.Code -ne 0) {
        $p = if (Get-Command Get-CliPrefix -ErrorAction SilentlyContinue) { Get-CliPrefix } else { '' }
        Write-Host "GitHub did not answer for $owner -- ${p}Env shows the tier." -ForegroundColor Yellow
        # Reported, not refused, as the Azure DevOps path ends: the read left
        # gh's own code behind (1, or 127 with no gh), which the verb did not state.
        $global:LASTEXITCODE = 0
        return
    }
    if (-not $issues -or @($issues).Count -eq 0) {
        Write-Host "No assigned issues found." -ForegroundColor Yellow
        return
    }

    Write-Host "`n  My Assigned Issues" -ForegroundColor Cyan
    Write-Host "  $('=' * 60)" -ForegroundColor DarkGray
    $sorted = @($issues) | Sort-Object -Property updatedAt -Descending
    $sorted | Format-Table @(
        @{ Label = "ID"; Expression = { $_.number }; Width = 8 }
        @{ Label = "State"; Expression = { $_.state.ToLowerInvariant() }; Width = 10 }
        @{ Label = "Repo"; Expression = { $_.repository.nameWithOwner }; Width = 30 }
        @{ Label = "Title"; Expression = {
                $t = $_.title
                if ($t.Length -gt 45) { $t.Substring(0, 42) + "..." } else { $t }
            }; Width = 47
        }
        @{ Label = "Updated"; Expression = { ([datetime]$_.updatedAt).ToString("yyyy-MM-dd") }; Width = 12 }
    ) -AutoSize -Wrap

    Write-Host "  Links (Ctrl+Click to open):" -ForegroundColor DarkGray
    foreach ($issue in $sorted) {
        $link = $esc + "]8;;" + $issue.url + $bel + $issue.url + $esc + "]8;;" + $bel
        Write-Host "  #$($issue.number): " -NoNewline -ForegroundColor Cyan
        Write-Host $link -ForegroundColor Blue
    }
    Write-Host ""
    return
}

$projects = @($cfg.Projects | ForEach-Object { $_.name })

$stateFilter = if ($State) {
    "AND [System.State] = '$State'"
}
else {
    "AND [System.State] NOT IN ('Closed', 'Done', 'Removed', 'Resolved')"
}

$allItems = @()
$seenIds = @{}

# WIQL with no [System.TeamProject] clause is ORG-WIDE, so this only needs one
# query -- looping the configured projects returned the same set every time and
# the dedupe below hid it. More importantly the project label was taken from the
# loop variable, so every item was stamped with whichever project happened to be
# first in config. On a cross-repo view that is the one field that has to be
# right, so it now comes from the item itself.
$wiql = "SELECT [System.Id], [System.Title], [System.State], [System.WorkItemType], [System.TeamProject], [System.IterationPath], [System.ChangedDate] FROM WorkItems WHERE [System.AssignedTo] = @Me $stateFilter ORDER BY [System.ChangedDate] DESC"

# az boards query needs *a* project for the call even though the WIQL spans the
# org. Prefer one that actually has a repo: config carries placeholder projects
# with hasRepo=false, and the first of those was being used, which is both
# fragile and misleading in any error message the call produces. The rule is
# Get-P20RepoProjects (Resolve-Tracker.ps1), which GetPRComments reads too.
$realProjects = @(Get-P20RepoProjects -Projects $cfg.Projects | ForEach-Object { $_.name })
$queryProject = if ($realProjects.Count -gt 0) { $realProjects[0] }
                elseif ($projects.Count -gt 0) { $projects[0] }
                else { $null }
$query = Invoke-P20TrackerRead 'az' @('boards', 'query', '--org', $org, '--project', $queryProject, '--wiql', $wiql, '--output', 'json')
# An empty answer is `[]`. Exit 0 with nothing on stdout is a read that did not
# happen, and output that is not JSON is not an answer either, nor is JSON that
# is not a list (an error object): each is said as a non-zero exit is, never read
# as "no work items". The agent's /work-items reads the same four the same way
# (Tests/fixtures/ado-read/table.json holds both).
$queryText = (@($query.Out) -join "`n").Trim()
$result = $null
$answered = ($query.Code -eq 0 -and $queryText)
if ($answered) {
    try { $result = $queryText | ConvertFrom-Json } catch { $answered = $false }
}
# A list is the only answer: read from the text, because ConvertFrom-Json hands
# an array back enumerated on 7 and whole on 5.1.
$notList = ($answered -and -not $queryText.StartsWith('[', [System.StringComparison]::Ordinal))
if ($notList) { $answered = $false }
if (-not $answered) {
    # Said as the GitHub path says it, not read as "no work items".
    $p = if (Get-Command Get-CliPrefix -ErrorAction SilentlyContinue) { Get-CliPrefix } else { '' }
    # A refused sign-in is not a read that did not happen: it is stated, with
    # the code and the next step, by the rule Env's tracker row reads by.
    . (Join-Path $PSScriptRoot 'Get-AdoToken.ps1')
    $refusal = Get-P20AzReadRefusal -Lines @($query.Lines) -What "the work item query in $org" -Org $org
    if ($refusal) {
        Write-CliError -Message $refusal.Message -Hint $refusal.Hint
        exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
    }
    # What az said, where it said anything: its stderr on a non-zero exit, or
    # the first line of an answer that was not JSON ("Please run 'az login'...").
    # JSON that is not a list says nothing a line can quote -- its first line of a
    # pretty-printed object is a lone brace -- so it is said as no output is.
    # The terminal may show a tool's own words; the web's panel never does.
    $said = if ($notList) { $null } elseif ($query.Code -ne 0) { @($query.Lines | Where-Object { "$_".Trim() })[0] } else { @($query.Out | Where-Object { "$_".Trim() })[0] }
    Write-Host "Azure DevOps did not answer the work item query in $org$(if ($said) { ": $said" } else { '.' }) ${p}Env shows the tier." -ForegroundColor Yellow
    # Reported, not refused: the read left az's own code behind (1, or 127 with
    # no az), and a caller reading it would see a failure the verb did not state.
    $global:LASTEXITCODE = 0
    return
}

$noId = 0
if ($result) {
    $result | ForEach-Object {
        # A row with no id is skipped, and counted for the log below.
        if ($null -eq $_ -or $null -eq $_.id) { $noId++; return }
        if (-not $seenIds.ContainsKey($_.id)) {
            $seenIds[$_.id] = $true
            $itemProject = $_.fields.'System.TeamProject'
            if (-not $itemProject) { $itemProject = '(unknown)' }
            $_ | Add-Member -NotePropertyName "Project" -NotePropertyValue $itemProject -Force
            $allItems += $_
        }
    }
}
if ($noId -gt 0 -and (Test-Path Function:\Write-ToolkitLog)) {
    $src = if (Get-Command Get-CliPrefix -ErrorAction SilentlyContinue) { "$(Get-CliPrefix)MyWork" } else { 'MyWork' }
    Write-ToolkitLog -Type WARN -Source $src -Detail "az boards query answered $noId row(s) with no id in $org; skipped"
}

if ($allItems.Count -eq 0) {
    Write-Host "No assigned work items found." -ForegroundColor Yellow
    return
}

Write-Host "`n  My Assigned Work Items" -ForegroundColor Cyan
Write-Host "  $('=' * 60)" -ForegroundColor DarkGray

$sorted = $allItems | Sort-Object -Property { $_.fields.'System.ChangedDate' } -Descending

$sorted | Format-Table @(
    @{ Label = "ID"; Expression = { $_.id }; Width = 8 }
    @{ Label = "Type"; Expression = { $_.fields.'System.WorkItemType' }; Width = 14 }
    @{ Label = "State"; Expression = { $_.fields.'System.State' }; Width = 10 }
    @{ Label = "Project"; Expression = { $_.Project }; Width = 30 }
    @{ Label = "Title"; Expression = {
            $t = $_.fields.'System.Title'
            if ($t.Length -gt 45) { $t.Substring(0, 42) + "..." } else { $t }
        }; Width = 47
    }
    @{ Label = "Updated"; Expression = { ([datetime]$_.fields.'System.ChangedDate').ToString("yyyy-MM-dd") }; Width = 12 }
) -AutoSize -Wrap

Write-Host "  Links (Ctrl+Click to open):" -ForegroundColor DarkGray
foreach ($wi in $sorted) {
    $projEncoded = [Uri]::EscapeDataString($wi.Project)
    $url = "$org/$projEncoded/_workitems/edit/$($wi.id)"
    $link = $esc + "]8;;" + $url + $bel + $url + $esc + "]8;;" + $bel
    Write-Host "  #$($wi.id): " -NoNewline -ForegroundColor Cyan
    Write-Host $link -ForegroundColor Blue
}
Write-Host ""
