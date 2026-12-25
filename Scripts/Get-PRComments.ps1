<#
.SYNOPSIS
    Fetches PR review comments from the Space's tracker -- Azure DevOps or GitHub -- and appends them to a prompt file.

.DESCRIPTION
    Pulls all threads from a given PR, filters to actionable comments (skips system/build noise),
    formats as markdown matching the ADO-Comments.template.md structure, and appends to the
    matching prompt file in current/ (auto-detected from linked work items).

    Workflow (Azure DevOps):
    1. Resolve PR ID from branch name (or accept PR ID directly)
    2. Fetch threads via ADO REST API (Bearer token from az cli)
    3. Filter: skip system threads (policy, auto-complete, publish), keep file-specific + human comments
    4. Parse each thread: extract file, line, author, category, severity, content, code suggestion
    5. Query linked work items and find matching prompt file in current/
    6. Append formatted comments to prompt file (or print to console)

    On a GitHub Space the same card is written through gh (every call through
    Invoke-P20TrackerRead, every query as -f / -F fields, never in the URL):
    1. The repository: the card whose PR URL: line names this pull request
       (no checkout needed), else -Repository, else this checkout's GitHub
       remote, else the one repository the Space names. Several and none
       named: refused, never guessed.
    2. The pull request (and, with no number, the one whose head is the branch).
    3. Inline review comments, the conversation tab and review summaries --
       Scripts/Read-GitHubPRThreads.ps1 says what is kept and why.
    4. The card: the one whose PR URL: line names it, else the head branch's,
       else the issue its body names ("Issue: #n", "Fixes #n").
    5. The same dedup, formatting and append as Azure DevOps, below.

.PARAMETER PullRequestId
    The PR number (positional). If not provided, auto-detects from current branch.

.PARAMETER BranchName
    Source branch name to look up the PR. Ignored if PullRequestId is provided.

.PARAMETER Repository
    ADO repository name. Default: from toolkit config. With -BranchName and no -Project, the
    branch is looked for only in projects whose repository has this name. On GitHub:
    <owner>/<name>, or <name> under the Space's owner.

.PARAMETER Project
    ADO project name. Default: the pull request's own project, else the Space's first
    project with a repository (never a boards-only one, hasRepo: false). On GitHub: the owner, when -Repository
    is a bare name.

.PARAMETER OutputFile
    Write to a specific file instead of auto-detecting from linked work items.

.PARAMETER Help
    Show usage information.

.EXAMPLE
    Get-P20PRComments -PullRequestId 140123
    Get-P20PRComments
    Get-P20PRComments 140123 -OutputFile .\my-bug.prompt.md

.NOTES
    Depends on: az cli (for access token), ADO REST API v7.1 -- or, on a GitHub Space, gh
    Config: reads org/project/repo from $global:P20Config
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [int]$PullRequestId,

    [Parameter()]
    [string]$BranchName,

    [Parameter()]
    [string]$Repository,

    [Parameter()]
    [string]$Project,

    [Parameter()]
    [string]$OutputFile,

    [Parameter()]
    [switch]$Help
)

. (Join-Path $PSScriptRoot 'Initialize-CliFallbacks.ps1')

# The workflow line this script appends to a card, and the standalone
# Resolve-P20PackageLink fallback it needs when this script runs with no module.
# The line is BUILT here and REFRESHED by the same file after a move, so it
# cannot be written one way and repaired another.
#
. (Join-Path $PSScriptRoot 'Repair-CardLinks.ps1')

# The two card literals this script WRITES and Get-PromptStatus/agent read back:
# the "PR URL:" line that gates Code Review, and the PR-comments heading. Both
# live in consts.json -- see AGENTS.md, "One place for magic strings".
. (Join-Path $PSScriptRoot 'Get-Consts.ps1')
$script:Consts = Get-P20Consts


# ── Help ─────────────────────────────────────────────────────────────────────
function Show-Help {
    Write-Host @"

Get-P20PRComments - Fetch PR review comments and append to prompt file

USAGE:
    $(Get-CliPrefix)GetPRComments <PullRequestId> [options]
    $(Get-CliPrefix)GetPRComments                             # auto-detect from current branch

PARAMETERS:
    -PullRequestId <int>   PR number (positional). Omit to detect from branch.
    -BranchName <string>   Source branch to look up PR. Ignored if PullRequestId given.
    -Repository <string>   ADO repo name. Default: from toolkit config. With -BranchName
                           and no -Project, only projects with this repository are searched.
                           On GitHub: <owner>/<name>, or <name> under the Space's owner.
    -Project <string>      ADO project name. Default: the PR's own project, else the
                           Space's first project with a repository (never boards-only).
    -OutputFile <path>     Write to specific file instead of auto-detecting prompt (no pr-comments/ side record).
    -Help                  Show this help message.

BEHAVIOR:
    1. Fetches all PR threads from the Space's tracker (ADO, or GitHub through gh)
    2. Filters out system noise (policy, auto-complete, build publish; on GitHub,
       bot comments on the conversation tab -- named on the card, not hidden)
    3. Formats actionable comments as markdown (ADO-Comments template)
    4. Queries PR for linked work items
    5. Finds matching prompt file in current/ by work item ID
    6. Appends formatted comments to that prompt file

    On GitHub the card whose pull request line names this PR answers first:
    it names the repository too, so no checkout is needed.

    If no matching prompt file is found, prints to console with a warning.

EXAMPLES:
    $(Get-CliPrefix)GetPRComments 140123                        # Fetch + append to matching prompt
    $(Get-CliPrefix)GetPRComments                               # Auto-detect PR from current branch
    $(Get-CliPrefix)GetPRComments 140123 -OutputFile .\x.md     # Write to specific file
    $(Get-CliPrefix)GetPRComments 140123 -Project "Acme Project" -Repository widget-api
    $(Get-CliPrefix)GetPRComments 12 -Repository acme/widgets     # GitHub, when no card names PR 12

"@ -ForegroundColor Cyan
    exit 0
}

# ── Thread filter ────────────────────────────────────────────────────────────
# Decide whether a PR thread is "actionable" (worth surfacing for triage).
#
# Note: the ADO REST API (v7.1, this org) does NOT return a `commentType`
# property on comment objects at all -- so detection of human vs. system
# comments must rely on author + content instead. System/policy threads are
# identified via the `properties.CodeReviewThreadType` marker ADO attaches
# to them, since they have no human-authored content.
#
# Defined before the -Help early-exit so test suites can dot-source this
# script with -Help (no network/config access) and call this function
# directly against synthetic fixtures.
function Test-IsActionableThread {
    param($Thread)

    $hasFileContext = [bool]($Thread.threadContext -and $Thread.threadContext.filePath)

    $humanComments = @($Thread.comments | Where-Object {
            $_.author.displayName -and
            $_.author.displayName -notmatch 'Build Service|Microsoft\.VisualStudio\.Services|Project Collection Build' -and
            -not [string]::IsNullOrWhiteSpace($_.content)
        })
    $hasHumanComment = $humanComments.Count -gt 0
    $hasBotReview = @($Thread.comments | Where-Object { $_.content -match 'PR Assistant|AI Code Review' }).Count -gt 0

    # System/activity threads carry a CodeReviewThreadType property: policy threads
    # (no human content), but ALSO vote / policy-status / PR-status events. ADO stamps the
    # latter with the *triggering* user's display name and a synthetic content line
    # ("X voted 5", "Policy status has been updated", "X updated the pull request status to
    # Completed"), so they look like human comments -- but they are activity-feed events, not
    # review feedback. Drop anything carrying CodeReviewThreadType regardless of author.
    # Verified against live PR payloads: real review comments never carry this property
    # (vote=VoteUpdate, policy=PolicyStatusUpdate, status=StatusUpdate; real comments=none).
    $isSystemThread = [bool]($Thread.properties -and $Thread.properties.CodeReviewThreadType) -and -not $hasBotReview
    $isBuildService = @($Thread.comments | Where-Object { $_.author.displayName -match 'Build Service' }).Count -gt 0

    return ($hasFileContext -or $hasHumanComment -or $hasBotReview) -and -not $isSystemThread -and -not $isBuildService
}

function Find-P20CardForWorkItem {
    # The cards in a folder that carry exactly this work item id, by the one
    # card-filename rule (Resolve-CardName.ps1) -- never by substring.
    param($PromptFiles, [string]$WorkItemId, $Config)
    $pattern = Get-P20CardIdPattern -WorkItemTypes (Get-P20WorkItemTypes -Config $Config)
    return @($PromptFiles | Where-Object { (Get-P20CardId -Name $_.Name -Pattern $pattern) -eq $WorkItemId })
}

function ConvertTo-P20PublishedDate {
    <#
        A comment's date as the card's Published: line carries it: ISO 8601 in UTC,
        ending in Z, the same bytes on every host and culture (docs/hub/cards.md,
        "Inside the file").

        The tracker sends an ISO string. pwsh 7 turns it into a [datetime] on the way
        in and Windows PowerShell 5.1 does not, and "$date" in a string formats a
        [datetime] as MM/dd/yyyy HH:mm:ss -- the shape older cards carry, which the
        agent still reads. Both arrive here and leave as one string. The fraction is
        written only where there is one. A string that is not a date is kept as it
        came, so the card still holds what the tracker said; the agent reads it as no
        date. A [datetime] with no zone -- pwsh 7's reading of ISO with no offset,
        which 5.1 keeps as that string -- is written as that string, with no Z: the
        zone is not known, and a Z would be a guess. Pure, so the suite lifts it out
        of this file.
    #>
    param($Value)
    if ($null -eq $Value) { return '' }
    $invariant = [Globalization.CultureInfo]::InvariantCulture
    $utc = $null
    if ($Value -is [datetime]) {
        if ($Value.Kind -eq [DateTimeKind]::Unspecified) {
            return $Value.ToString("yyyy-MM-dd'T'HH:mm:ss.FFFFFFF", $invariant)
        }
        $utc = $Value.ToUniversalTime()
    }
    elseif ($Value -is [DateTimeOffset]) {
        $utc = $Value.UtcDateTime
    }
    else {
        $text = "$Value".Trim()
        if (-not $text) { return '' }
        $parsed = [DateTimeOffset]::MinValue
        $styles = [Globalization.DateTimeStyles]::AssumeUniversal
        if ($text -match '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(\.[0-9]+)?(Z|[+-][0-9]{2}:[0-9]{2})$' -and
            [DateTimeOffset]::TryParse($text, $invariant, $styles, [ref]$parsed)) {
            $utc = $parsed.UtcDateTime
        }
        else {
            return $text
        }
    }
    return $utc.ToString("yyyy-MM-dd'T'HH:mm:ss.FFFFFFF'Z'", $invariant)
}

if ($Help) { Show-Help }

# The one card-filename rule: the type table and how an id is read from a name.
. (Join-Path $PSScriptRoot 'Resolve-CardName.ps1')
# The card is found by the hub's link rule (Scripts/Resolve-HubLink.ps1), as the board lists it:
# one that is a link leading out of the hub is named and is not the card.
if (-not (Test-Path Function:\Get-P20HubFiles)) { . (Join-Path $PSScriptRoot 'Resolve-HubLink.ps1') }

# The one byte contract for a card this script writes into.
. (Join-Path $PSScriptRoot 'Write-CardText.ps1')

# ── Config ───────────────────────────────────────────────────────────────────
$cfg = $global:P20Config
if (-not $cfg) {
    Write-CliError -Message "Toolkit config not loaded. Is utilities.psm1 imported?"
    exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
}

$org = $cfg.Org

# WHICH tracker answers follows the board's address (D-G4), as in NewPR. The
# GitHub path resolves its own repository below; the ADO defaults are ADO's.
. (Join-Path $PSScriptRoot 'Resolve-Tracker.ps1')
$trackerKind = Resolve-P20Tracker -OrgUrl $org
Write-P20TrackerHeader -Name $cfg.ActiveOrgName -OrgUrl $org

# Resolve project/repo from config if not provided. Only a project that holds a
# repository is a default: a boards-only one (hasRepo: false) has no pull
# requests to read, so asking it found nothing and said nothing. The rule is
# My Work's, Get-P20RepoProjects (Resolve-Tracker.ps1). With a pull request
# number and no -Project the org-wide lookup below names the PR's own project
# and repository, so a Space with no repository project is not refused here.
function Stop-P20NoRepoTarget {
    param([string]$Why)
    $p = Get-CliPrefix
    Write-CliError -Message "Could not tell which project and repository to read the pull request from: $Why." `
        -Hint "Name them: ${p}GetPRComments <PullRequestId> -Project <project> -Repository <repository>."
    exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
}
$repoProjects = @()
if ($trackerKind -ne 'github') {
    $repoProjects = @(Get-P20RepoProjects -Projects $cfg.Projects | Where-Object { $_.name -and $_.repo })
}
if ($trackerKind -ne 'github' -and (-not $Project -or -not $Repository)) {
    $spaceName = if ($cfg.ActiveOrgName) { $cfg.ActiveOrgName } else { 'the active Space' }
    if (@($cfg.Projects | Where-Object { $_ }).Count -eq 0 -and -not $Project) {
        Write-CliError -Message "No projects configured for the active Space." -Hint "Pass -Project and -Repository, or add projects to the Space in hub.json."
        exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
    }
    if ($Project) {
        if (-not $Repository) {
            $match = @($repoProjects | Where-Object { $_.name -eq $Project })
            if ($match.Count -gt 0) { $Repository = $match[0].repo }
            else { Stop-P20NoRepoTarget "$spaceName names no repository for the project '$Project'" }
        }
    }
    elseif ($repoProjects.Count -gt 0) {
        $Project = $repoProjects[0].name
        if (-not $Repository) { $Repository = $repoProjects[0].repo }
    }
    elseif (-not $PullRequestId) {
        Stop-P20NoRepoTarget "$spaceName has no project with a repository, so there is nowhere to look for a branch's pull request"
    }
}

$ErrorActionPreference = 'Stop'

# ── Auth ─────────────────────────────────────────────────────────────────────
# -- A thread is a conversation, not its opening remark -------------------------
# This script used to keep comments[0] of a thread and nothing else, and
# deduplicated on THREAD id -- so a reviewer's follow-up inside a thread the card
# already had ("that fix is not enough, see line 40") was skipped as a duplicate
# on every later run, for ever. The card is meant to be the whole record of the
# review, and it silently stopped matching the PR
# (docs/CLI.md, GetPRComments).
#
# The three functions below are pure -- no ADO, no file system -- so the suite
# loads them out of this file and runs them against fixture threads.

function Get-P20ThreadTextComments {
    <#
        The comments of a thread that are CONVERSATION, in thread order: written
        text, not deleted, not one of ADO's system entries.
    #>
    param($Thread)
    return @($Thread.comments | Where-Object {
            -not $_.isDeleted -and
            ("$($_.commentType)" -ne 'system') -and
            -not [string]::IsNullOrWhiteSpace($_.content)
        })
}

function Get-P20RecordedComments {
    <#
        What the card already holds: thread id -> the ids of the FOLLOW-UP
        comments recorded for it. A thread that is present at all has its opening
        comment recorded -- that is what every version of this script has written
        -- so the opener needs no token, and a card written before follow-ups
        existed reads correctly with no migration: present, no follow-ups.

        Threads are recognised in ANY form, prose included ("thread 874",
        "thread **874**"): a thread can reach the file as a hand-written summary
        first, and it must not come back as a fake new comment.
    #>
    param([string]$FileContent)
    $recorded = @{}
    if (-not $FileContent) { return $recorded }
    # Ids are [long]: a GitHub thread or comment id is past the 32-bit range.
    # Every key is a [long], so a caller looks one up as a [long].
    foreach ($m in [regex]::Matches($FileContent, '(?i)threads?\s*\**\s*([0-9]+)')) {
        $threadId = [long]$m.Groups[1].Value
        if (-not $recorded.ContainsKey($threadId)) { $recorded[$threadId] = @() }
    }
    foreach ($m in [regex]::Matches($FileContent, '\(Thread ([0-9]+) / Comment ([0-9]+)\)')) {
        $threadId = [long]$m.Groups[1].Value
        $recorded[$threadId] = @($recorded[$threadId]) + [long]$m.Groups[2].Value
    }
    return $recorded
}

function Get-P20ThreadDelta {
    <#
        What this thread adds to the card. Returns @{ Kind; Opener; FollowUps }:
          new        the card has never seen the thread: its opener, and every
                     later comment as a follow-up
          follow-up  the card has the thread, and the thread has comments the
                     card does not
          known      nothing to add
        A comment's id is ADO's, which counts WITHIN the thread (1, 2, 3...); a
        payload without ids falls back to position.

        A GitHub reply read back into the thread it answers (foldedReply) is not
        written again when the card already holds it as a thread of its own --
        what every run before the fold wrote -- so a re-run adds nothing.
    #>
    param($Thread, [hashtable]$Recorded)
    $comments = @(Get-P20ThreadTextComments $Thread)
    $threadId = [long]$Thread.id
    $numbered = @()
    for ($i = 0; $i -lt $comments.Count; $i++) {
        $commentId = [long]($i + 1)
        if ($comments[$i].PSObject.Properties['id'] -and $comments[$i].id) { $commentId = [long]$comments[$i].id }
        $numbered += [PSCustomObject]@{ Id = $commentId; Comment = $comments[$i] }
    }
    $later = @($numbered | Select-Object -Skip 1 | Where-Object {
            -not ($_.Comment.PSObject.Properties['foldedReply'] -and $_.Comment.foldedReply -and $Recorded.ContainsKey([long]$_.Id))
        })
    if (-not $Recorded.ContainsKey($threadId)) {
        $opener = $null
        if ($numbered.Count -gt 0) { $opener = $numbered[0] }
        return @{ Kind = 'new'; Opener = $opener; FollowUps = $later }
    }
    $known = @($Recorded[$threadId])
    $unseen = @($later | Where-Object { $_.Id -notin $known })
    if ($unseen.Count -eq 0) { return @{ Kind = 'known'; Opener = $null; FollowUps = @() } }
    return @{ Kind = 'follow-up'; Opener = $null; FollowUps = $unseen }
}

function Read-P20TargetCard {
    # The card this run adds to, read once per use through the one reader. No file is
    # an empty card (the first fetch into an -OutputFile that does not exist yet). A
    # file that is there and cannot be read -- a folder, a lock, no permission -- is a
    # stated refusal BEFORE anything is written: an append onto a read that failed
    # would replace the card with the new comments alone.
    param([Parameter(Mandatory = $true)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return '' }
    $why = $null
    if (Test-Path -LiteralPath $Path -PathType Container) { $why = 'it is a folder, not a file' }
    else {
        try { return (Read-CardText -Path $Path) }
        catch { $why = $_.Exception.Message }
    }
    Write-CliError -Message "the card could not be read, so nothing was written to it: $Path ($why)" -Hint 'check the file is readable and not open elsewhere, then run the verb again.'
    exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
}

function Write-P20PRCommentsRecord {
    # The side record: one small file per PR and repository per day under
    # <promptsFolder>/pr-comments/. Best effort -- a failure warns and never stops the run.
    # The repository is in the name because a PR number is per repository: two
    # repositories' PR 7 on one day are two records. Nothing overwrites one: a second
    # fetch the same day ADDS its Fetched and Comments lines to the record that is there.
    param($PullRequestId, [string]$Title, [string]$Url, [string]$Repository, $Count)
    try {
        $cfg = $global:P20Config
        if ($cfg -and $cfg.PromptsRoot) {
            $prRoot = $cfg.PromptsRoot
            $prFolder = if ($cfg.PromptsFolder) { $cfg.PromptsFolder } else { '' }
            $prCommentsDir = if ($prFolder) { Join-Path $prRoot "$prFolder/pr-comments" } else { Join-Path $prRoot 'pr-comments' }
            New-Item -ItemType Directory -Force -Path $prCommentsDir | Out-Null
            $fetchDate = (Get-Date).ToString('yyyy-MM-dd')
            $fetched = "Fetched: $(Get-Date -Format 'yyyy-MM-dd HH:mm')"
            $repoPart = ($Repository -replace '[^A-Za-z0-9._-]+', '-').Trim('-', '.')
            $recordName = if ($repoPart) { "$fetchDate-$repoPart-PR$PullRequestId.md" } else { "$fetchDate-PR$PullRequestId.md" }
            $recordFile = Join-Path $prCommentsDir $recordName
            if (Test-Path -LiteralPath $recordFile -PathType Leaf) {
                $text = [System.IO.File]::ReadAllText($recordFile)
                if ($text.Length -gt 0 -and -not $text.EndsWith("`n")) { $text += "`n" }
                $text += "$fetched`nComments: $Count`n"
                # An edit, not a create: no -New, so the record keeps the line ending it has.
                Write-CardText -Path $recordFile -Content $text
                Write-Host "Record added to: pr-comments/$recordName" -ForegroundColor DarkGray
                return
            }
            $recordLines = @(
                "# PR $PullRequestId$(if ($Title) { " - $Title" })"
                ""
                "$($script:Consts.tokens.prUrl) $Url"
                $fetched
                "Repository: $Repository"
                "Comments: $Count"
            )
            Write-CardText -Path $recordFile -Content (($recordLines -join "`n") + "`n") -New
            Write-Host "Record written to pr-comments/$recordName" -ForegroundColor DarkGray
        }
    }
    catch {
        Write-Host "Warning: Could not write pr-comments record: $($_.Exception.Message)" -ForegroundColor DarkGray
    }
}

# The token, the headers and the 401/403 advice: one helper for every ADO script.
. (Join-Path $PSScriptRoot 'Get-AdoToken.ps1')
. (Join-Path $PSScriptRoot 'Invoke-TrackerRead.ps1')

# ── Main ─────────────────────────────────────────────────────────────────────
try {
    # --- Resolve PR ID ---
    if (-not $PullRequestId -and -not $BranchName) {
        # The cwd's branch is the card's only when the cwd is the card's code
        # checkout. The Toolkit's own checkout never is -- the bridge runs every
        # verb there -- and its branch looked up in the card's project can write
        # a wrong PR URL: into a card, which is the Code Review token.
        #
        # Asked of git, not by comparing paths.
        $cwdGitDir = "$((Invoke-P20TrackerRead 'git' @('rev-parse', '--absolute-git-dir')).Out)".Trim()
        $toolkitGitDir = "$((Invoke-P20TrackerRead 'git' @('-C', (Split-Path -Parent $PSScriptRoot), 'rev-parse', '--absolute-git-dir')).Out)".Trim()
        if ($cwdGitDir -and $toolkitGitDir -and $cwdGitDir -eq $toolkitGitDir) {
            Write-CliError -Message "No PullRequestId or BranchName provided, and this is the Toolkit's own checkout, not a card's code repository." -Hint "Pass the pull request: $(Get-CliPrefix)GetPRComments <PullRequestId>, or -BranchName <branch>."
            exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
        }
        $BranchName = (Invoke-P20TrackerRead 'git' @('rev-parse', '--abbrev-ref', 'HEAD')).Out
        if (-not $BranchName -or $BranchName -eq 'HEAD') {
            Write-CliError -Message "No PullRequestId or BranchName provided, and could not detect current branch." -Hint "Usage: $(Get-CliPrefix)GetPRComments <PullRequestId>  or  $(Get-CliPrefix)GetPRComments -Help"
            exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
        }
        Write-Host "Detected branch: $BranchName" -ForegroundColor DarkGray
    }

    # What the shared tail below reads, whichever tracker answered: the pull
    # request's address, the threads, the non-actionable ids and the card.
    $prUrl = ''
    $prTitle = ''
    $targetFile = $null
    $nonActionableNote = 'votes / policy / status'

    # -- A GitHub Space: gh answers, then the SHARED tail (dedup, format, write).
    # The ADO body sits in the else below, unindented on purpose, as NewPR's does.
    if ($trackerKind -eq 'github') {
        . (Join-Path $PSScriptRoot 'Read-GitHubPRThreads.ps1')
        $folders = Get-PromptFolders
        $currentDir = $folders.Current

        # Which repository: the card that names the pull request, -Repository,
        # this checkout's GitHub remote, the board's one repo -- in that order,
        # one function for every pull-request verb (Read-GitHubPRThreads.ps1).
        $where = Resolve-P20GitHubPRRepo -PullRequestId $PullRequestId -Repository $Repository -Project $Project `
            -OrgUrl $org -Projects $cfg.Projects -CurrentDir $currentDir -Token $script:Consts.tokens.prUrl `
            -ToolkitRoot (Split-Path -Parent $PSScriptRoot) -Verb 'GetPRComments'
        if ($where.Error) {
            # A read, but it WRITES a card: comments from the wrong repository's
            # PR of the same number would land in it. So nothing is guessed.
            Write-CliError -Message $where.Error -Hint $where.Hint
            exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
        }
        $ghRepoFull = $where.Repo
        $cardByUrl = $where.Card
        $Repository = $ghRepoFull

        # The pull request: by number, or the newest whose head is the branch.
        # A query travels as -f fields, never in the URL (AGENTS.md, Traps: a
        # '&' in a URL is cmd's on Windows).
        if (-not $PullRequestId) {
            Write-Host "Looking up PR for branch: $BranchName..." -ForegroundColor DarkGray
            $listRead = Invoke-P20TrackerRead 'gh' @('api', '--method', 'GET', "repos/$ghRepoFull/pulls",
                '-f', "head=$($ghRepoFull.Split('/')[0]):$BranchName", '-f', 'state=all', '-F', 'per_page=10')
            if ($listRead.Code -ne 0) {
                Write-CliError -Message "Could not list pull requests on $ghRepoFull -- $((@($listRead.Lines) -join ' ').Trim())" -Hint "Check gh auth status, or $(Get-CliPrefix)Log -Errors."
                exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
            }
            $listed = @((@($listRead.Out) -join "`n") | ConvertFrom-Json)
            $listed = @($listed | ForEach-Object { $_ } | Where-Object { $_ })
            if ($listed.Count -eq 0) {
                Write-CliError -Message "No PR found for branch '$BranchName' on $ghRepoFull." -Hint "Push your branch and create a PR first, or pass the PR number directly."
                exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
            }
            $PullRequestId = [int]$listed[0].number
        }

        $prRead = Invoke-P20TrackerRead 'gh' @('api', "repos/$ghRepoFull/pulls/$PullRequestId")
        if ($prRead.Code -ne 0) {
            $said = (@($prRead.Lines) -join ' ').Trim()
            if ($said -match '404|Not Found') {
                Write-CliError -Message "PR #$PullRequestId not found on $ghRepoFull." -Hint "Check the PR number, or name the repository: -Repository <owner>/<name>."
            }
            else {
                Write-CliError -Message "Could not read PR #$PullRequestId on $ghRepoFull -- $said" -Hint "Check gh auth status, or $(Get-CliPrefix)Log -Errors."
            }
            exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
        }
        $pr = (@($prRead.Out) -join "`n") | ConvertFrom-Json
        $prTitle = [string]$pr.title
        $prUrl = [string]$pr.html_url
        if (-not $prUrl) { $prUrl = "https://github.com/$ghRepoFull/pull/$PullRequestId" }
        if (-not $BranchName -and $pr.head) { $BranchName = [string]$pr.head.ref }
        Write-Host "PR #$($PullRequestId): $prTitle ($ghRepoFull)" -ForegroundColor Green

        # Every comment of every thread, from all three of GitHub's places.
        # Paginated, each element one line of JSON (tojson makes it a string,
        # and a string is printed raw), so a page boundary cannot split a parse.
        $payloads = @{}
        foreach ($part in @(
                @{ Key = 'review'; Path = "repos/$ghRepoFull/pulls/$PullRequestId/comments"; What = 'inline review comments' },
                @{ Key = 'issue'; Path = "repos/$ghRepoFull/issues/$PullRequestId/comments"; What = 'conversation comments' },
                @{ Key = 'reviews'; Path = "repos/$ghRepoFull/pulls/$PullRequestId/reviews"; What = 'reviews' })) {
            Write-Host "Fetching $($part.What) for PR #$($PullRequestId)..." -ForegroundColor DarkGray
            $read = Invoke-P20TrackerRead 'gh' @('api', '--paginate', '--method', 'GET', $part.Path, '-F', 'per_page=100', '--jq', 'map(tojson)[]')
            if ($read.Code -ne 0) {
                # Never half a review: a card missing one channel looks complete.
                Write-CliError -Message "Could not read the $($part.What) of PR #$PullRequestId on $ghRepoFull -- $((@($read.Lines) -join ' ').Trim())" -Hint "Nothing was written. Check gh auth status, or $(Get-CliPrefix)Log -Errors."
                exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
            }
            $payloads[$part.Key] = @(@($read.Out) | Where-Object { "$_".Trim() } | ForEach-Object { "$_" | ConvertFrom-Json })
        }
        $gh = ConvertTo-P20GitHubThreads -ReviewComments $payloads['review'] -IssueComments $payloads['issue'] -Reviews $payloads['reviews']
        $actionableThreads = @($gh.Threads)
        $systemThreadIds = @($gh.NonActionable)
        $nonActionableNote = 'bot comments on the conversation tab'
        Write-Host "Found $($actionableThreads.Count) actionable thread(s) out of $($gh.Total) total." -ForegroundColor Cyan
        if ($systemThreadIds.Count -gt 0) {
            Write-Host "Not for triage: $($systemThreadIds.Count) bot comment(s) on the conversation tab -- named on the card's Non-actionable line." -ForegroundColor DarkGray
        }

        # The card: the one that names the PR, else the head branch's, else the
        # issue the body names.
        if ($OutputFile) { $targetFile = $OutputFile }
        elseif ($cardByUrl) { $targetFile = $cardByUrl; Write-Host "Matched prompt file: $(Split-Path $cardByUrl -Leaf)" -ForegroundColor Green }
        elseif ($currentDir -and (Test-Path -LiteralPath $currentDir)) {
            if ($BranchName) {
                . (Join-Path $PSScriptRoot 'Resolve-CardForBranch.ps1')
                $byBranch = Resolve-P20CardForBranch -Branch $BranchName -CurrentDir $currentDir
                if ($byBranch) { $targetFile = $byBranch; Write-Host "Matched prompt file by branch: $(Split-Path $byBranch -Leaf)" -ForegroundColor Green }
            }
            if (-not $targetFile) {
                $issueIds = @(Get-P20GitHubLinkedIssues -Body ([string]$pr.body))
                if ($issueIds.Count -gt 0) {
                    Write-Host "Linked issue(s): $($issueIds -join ', ')" -ForegroundColor DarkGray
                    $promptFiles = @((Get-P20HubFiles -Folder $currentDir -Root (Get-P20HubLinkRoot) -Filter '*.prompt.md').Files)
                    foreach ($issueId in $issueIds) {
                        $match = Find-P20CardForWorkItem -PromptFiles $promptFiles -WorkItemId ([string]$issueId) -Config $cfg
                        if ($match) {
                            $targetFile = $match[0].FullName
                            Write-Host "Matched prompt file: $($match[0].Name)" -ForegroundColor Green
                            break
                        }
                    }
                }
            }
        }
    }
    else {

    $tokenRead = Get-P20AdoToken -Tenant $global:P20Config.Tenant
    if (-not $tokenRead.Ok) {
        Write-CliError -Message $tokenRead.Message -Hint $tokenRead.Hint
        exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
    }
    $headers = Get-P20AdoHeaders -Token $tokenRead.Token -OrgUrl $org
    $encodedProject = [Uri]::EscapeDataString("$Project")
    $userSpecifiedProject = $PSBoundParameters.ContainsKey('Project')

    $prTitle = ""

    if (-not $PullRequestId) {
        Write-Host "Looking up PR for branch: $BranchName..." -ForegroundColor DarkGray

        if ($userSpecifiedProject) {
            # User specified project -- search only that one
            $prListUri = "$org/$encodedProject/_apis/git/repositories/$Repository/pullRequests?searchCriteria.sourceRefName=refs/heads/$BranchName&api-version=7.1"
            try {
                $prList = Invoke-P20AdoRest -Uri $prListUri -Headers $headers -Method Get -Org $org -What "the PR search in '$Project'"
            }
            catch {
                Write-CliError -Message "Failed to query PRs for branch '$BranchName' in $Project/$Repository." -Hint $_.Exception.Message
                [void](Show-P20AdoForbiddenHint $_ -Org $org)
                exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
            }
            if ($prList.count -eq 0) {
                Write-CliError -Message "No PR found for branch '$BranchName' in $Project/$Repository." -Hint "Push your branch and create a PR first, or pass -PullRequestId directly."
                exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
            }
            $PullRequestId = $prList.value[0].pullRequestId
            $prTitle = $prList.value[0].title
        }
        else {
            # Search every project that holds a repository for this branch --
            # never a boards-only one (Get-P20RepoProjects, resolved above).
            # A -Repository keeps the search to the projects whose repository
            # has that name: reading another repository's pull request for the
            # same branch name would be the wrong record.
            $searchProjects = @($repoProjects)
            if ($PSBoundParameters.ContainsKey('Repository') -and $Repository) {
                $searchProjects = @($repoProjects | Where-Object { $_.repo -eq $Repository })
                if ($searchProjects.Count -eq 0) {
                    $spaceName = if ($cfg.ActiveOrgName) { $cfg.ActiveOrgName } else { 'the active Space' }
                    Stop-P20NoRepoTarget "$spaceName has no project whose repository is '$Repository'"
                }
            }
            $allProjects = @($searchProjects | ForEach-Object { @{ Name = $_.name; Repo = $_.repo } })
            $foundPR = $false
            $lastForbidden = $null
            foreach ($proj in $allProjects) {
                $tryEncoded = [Uri]::EscapeDataString($proj.Name)
                $tryUri = "$org/$tryEncoded/_apis/git/repositories/$($proj.Repo)/pullRequests?searchCriteria.sourceRefName=refs/heads/$BranchName&api-version=7.1"
                try {
                    $prList = Invoke-P20AdoRest -Uri $tryUri -Headers $headers -Method Get -Org $org -What "the PR search in '$($proj.Name)'"
                    if ($prList.count -gt 0) {
                        $PullRequestId = $prList.value[0].pullRequestId
                        $prTitle = $prList.value[0].title
                        $Project = $proj.Name
                        $Repository = $proj.Repo
                        $encodedProject = $tryEncoded
                        $foundPR = $true
                        break
                    }
                }
                catch {
                    # Remember a 401 or 403 so we can distinguish "no access" from "no PR".
                    $status = Get-P20AdoHttpStatus $_
                    if ($status -eq 401 -or $status -eq 403) { $lastForbidden = $_ }
                    # Skip this project, try next
                }
            }
            if (-not $foundPR) {
                if ($lastForbidden) {
                    $denied = Get-P20AdoForbiddenRefusal $lastForbidden -Org $org
                    Write-CliError -Message "Could not query PRs - access denied for branch '$BranchName'.`n$($denied.Cause)" -Hint $denied.Hint
                    exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
                }
                $projNames = ($allProjects | ForEach-Object { $_.Name }) -join ', '
                Write-CliError -Message "No PR found for branch '$BranchName' in any configured project ($projNames)." -Hint "Push your branch and create a PR first, or pass -PullRequestId directly."
                exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
            }
        }
        Write-Host "Found PR #$($PullRequestId): $prTitle ($Project / $Repository)" -ForegroundColor Green
    }

    # --- Resolve PR project/repo via org-level endpoint ---
    if (-not $PSBoundParameters.ContainsKey('Project')) {
        try {
            $prLookupUri = "$org/_apis/git/pullrequests/$($PullRequestId)?api-version=7.1"
            $prInfo = Invoke-P20AdoRest -Uri $prLookupUri -Headers $headers -Method Get -Org $org -What "PR #$PullRequestId"
            $Repository = $prInfo.repository.name
            $prRepoProjectName = $prInfo.repository.project.name
            if ($prRepoProjectName) { $Project = $prRepoProjectName }
            $encodedProject = [Uri]::EscapeDataString("$Project")
            if (-not $prTitle) { $prTitle = $prInfo.title }
            if (-not $BranchName -and $prInfo.sourceRefName) {
                $BranchName = $prInfo.sourceRefName -replace '^refs/heads/', ''
            }
            Write-Host "PR #$($PullRequestId): $prTitle ($Project / $Repository)" -ForegroundColor Green
        }
        catch {
            if ((Get-P20AdoHttpStatus $_) -eq 404) {
                Write-CliError -Message "PR #$PullRequestId not found in $org." `
                    -Hint "Check the PR number, or name where it lives: $(Get-CliPrefix)GetPRComments $PullRequestId -Project <project> -Repository <repository>."
            }
            else {
                Write-CliError -Message "Failed to look up PR #$($PullRequestId)." -Hint $_.Exception.Message
                [void](Show-P20AdoForbiddenHint $_ -Org $org)
            }
            exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
        }
        # The lookup is the PR's own word for where it lives. An answer that names
        # no repository leaves nothing to read the threads from.
        if (-not $Project -or -not $Repository) {
            Stop-P20NoRepoTarget "Azure DevOps did not name the repository of PR #$PullRequestId"
        }
    }
    elseif (-not $prTitle) {
        # A named project and repository (the web's row sends both) skip the
        # lookup above, so the title and the branch -- the card's PR: line and its
        # branch match -- are read from the pull request in that repository. Best
        # effort: the threads call below states any failure, once.
        try {
            $prReadUri = "$org/$encodedProject/_apis/git/repositories/$Repository/pullrequests/$($PullRequestId)?api-version=7.1"
            $prInfo = Invoke-P20AdoRest -Uri $prReadUri -Headers $headers -Method Get -Org $org -What "PR #$PullRequestId" -NoExit
            if ($prInfo -and $prInfo.title) { $prTitle = $prInfo.title }
            if (-not $BranchName -and $prInfo -and $prInfo.sourceRefName) {
                $BranchName = $prInfo.sourceRefName -replace '^refs/heads/', ''
            }
        }
        catch {
            $prTitle = ''  # left unnamed; the threads call says what went wrong
        }
    }

    # --- Fetch Threads ---
    Write-Host "Fetching threads for PR #$($PullRequestId)..." -ForegroundColor DarkGray
    $threadsUri = "$org/$encodedProject/_apis/git/repositories/$Repository/pullRequests/$PullRequestId/threads?api-version=7.1"
    try {
        $response = Invoke-P20AdoRest -Uri $threadsUri -Headers $headers -Method Get -Org $org -What "the threads of PR #$PullRequestId"
    }
    catch {
        if ((Get-P20AdoHttpStatus $_) -eq 404) {
            Write-CliError -Message "PR #$PullRequestId not found in $Project/$Repository." `
                -Hint "Check the PR number, or name where it lives: $(Get-CliPrefix)GetPRComments $PullRequestId -Project <project> -Repository <repository>."
        }
        else {
            Write-CliError -Message "Failed to fetch threads for PR #$($PullRequestId)." -Hint $_.Exception.Message
            [void](Show-P20AdoForbiddenHint $_ -Org $org)
        }
        exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
    }
    $allThreads = $response.value

    # --- Filter & Parse ---
    $actionableThreads = @($allThreads | Where-Object { Test-IsActionableThread $_ })

    # Non-actionable activity threads (votes / policy-status / PR-status events) carry a
    # CodeReviewThreadType. They never enter the triage list, but we record their IDs in the
    # file so re-running {cliPrefix}GetPRComments dedups them instead of re-surfacing them every time.
    $systemThreadIds = @($allThreads |
            Where-Object { $_.properties -and $_.properties.CodeReviewThreadType } |
            ForEach-Object { [int]$_.id } | Sort-Object -Unique)

    Write-Host "Found $($actionableThreads.Count) actionable thread(s) out of $($allThreads.Count) total." -ForegroundColor Cyan

    # --- Resolve output target (before early exit, so we can write PR URL) ---
    $targetFile = $null

    if ($OutputFile) {
        $targetFile = $OutputFile
    }
    else {
        $folders = Get-PromptFolders
        $currentDir = $folders.Current

        if ($currentDir -and (Test-Path -LiteralPath $currentDir)) {
            $workItemIds = @()
            try {
                $wiUri = "$org/$encodedProject/_apis/git/repositories/$Repository/pullRequests/$PullRequestId/workitems?api-version=7.1"
                $wiResponse = Invoke-P20AdoRest -Uri $wiUri -Headers $headers -Method Get -Org $org -What "the work items linked to PR #$PullRequestId"
                $workItemIds = @($wiResponse.value | ForEach-Object { $_.id })
            }
            catch {
                Write-Host "Warning: Could not fetch linked work items. $($_.Exception.Message)" -ForegroundColor Yellow
            }

            if ($BranchName -match '/([0-9]{4,})[-/]') {
                $branchWiId = $Matches[1]
                if ($branchWiId -notin $workItemIds) { $workItemIds += $branchWiId }
            }

            if ($workItemIds.Count -gt 0) {
                Write-Host "Linked work item(s): $($workItemIds -join ', ')" -ForegroundColor DarkGray
                $promptFiles = @((Get-P20HubFiles -Folder $currentDir -Root (Get-P20HubLinkRoot) -Filter '*.prompt.md').Files)
                foreach ($wiId in $workItemIds) {
                    $match = Find-P20CardForWorkItem -PromptFiles $promptFiles -WorkItemId ([string]$wiId) -Config $cfg
                    if ($match) {
                        $targetFile = $match[0].FullName
                        Write-Host "Matched prompt file: $($match[0].Name)" -ForegroundColor Green
                        break
                    }
                }
            }
        }
    }

    $prUrl = "$org/$encodedProject/_git/$Repository/pullrequest/$PullRequestId"

    }
    # -- end of the ADO else; both trackers land here with $actionableThreads,
    # $systemThreadIds, $prUrl, $prTitle and $targetFile set --

    if ($actionableThreads.Count -eq 0) {
        # Design: writing "PR URL:" to the prompt file is what causes {cliPrefix}Status to flip the card
        # from In Progress → Code Review. Clicking fetch after creating a PR is the intentional
        # trigger for that transition — even with no comments yet. The PR URL is the state gate.
        if ($targetFile -and (Test-Path -LiteralPath $targetFile)) {
            $fileContent = Read-P20TargetCard -Path $targetFile
            if ($fileContent -notmatch [regex]::Escape($script:Consts.tokens.prUrl)) {
                # Through the one card writer: it keeps the file's line endings.
                Write-CardText -Path $targetFile -Content ($fileContent.TrimEnd("`r", "`n") + "`n`n$($script:Consts.tokens.prUrl) $prUrl`n")
                Write-Host "Wrote PR URL to $($targetFile | Split-Path -Leaf)" -ForegroundColor Green
            }
        }
        Write-Host "No actionable comments to process." -ForegroundColor Yellow
        exit 0
    }

    # --- Dedup: by COMMENT, not by thread ---
    # Re-running {cliPrefix}GetPRComments must be idempotent -- a comment the card already holds is
    # never written again -- and it must also be COMPLETE: a comment the card does not hold is
    # written, even when its thread is an old one. Get-P20RecordedComments reads what the card
    # has; Get-P20ThreadDelta says what each thread adds.
    $fileContent = ""
    if ($targetFile) { $fileContent = Read-P20TargetCard -Path $targetFile }
    $recordedComments = Get-P20RecordedComments -FileContent $fileContent
    $existingThreadIds = @($recordedComments.Keys | ForEach-Object { [long]$_ } | Sort-Object -Unique)
    if ($existingThreadIds.Count -gt 0) {
        Write-Host "Found $($existingThreadIds.Count) existing thread(s) in file." -ForegroundColor DarkGray
    }

    # One entry per thread that has something to add. $newThreads keeps its name and its
    # meaning for the summary lines below: threads with at least one comment to write.
    $deltas = @()
    foreach ($thread in $actionableThreads) {
        $delta = Get-P20ThreadDelta -Thread $thread -Recorded $recordedComments
        if ($delta.Kind -eq 'known') { continue }
        $deltas += [PSCustomObject]@{ Thread = $thread; Delta = $delta }
    }
    $newThreads = @($deltas | Where-Object { $_.Delta.Kind -eq 'new' })
    $followUpThreads = @($deltas | Where-Object { $_.Delta.Kind -eq 'follow-up' })
    $skippedCount = $actionableThreads.Count - $deltas.Count

    if ($deltas.Count -eq 0) {
        Write-Host "No new comments -- all $($actionableThreads.Count) thread(s), and every reply in them, already in file." -ForegroundColor Yellow
        exit 0
    }

    if ($skippedCount -gt 0 -or $followUpThreads.Count -gt 0) {
        Write-Host "New threads: $($newThreads.Count); threads with new replies: $($followUpThreads.Count) (skipped $skippedCount with nothing new)" -ForegroundColor Cyan
    }

    # --- Determine round number and starting comment number from existing file ---
    $isFirstRun = $existingThreadIds.Count -eq 0
    $roundNum = 1
    $commentNum = 0
    if (-not $isFirstRun -and $fileContent) {
        # Find highest round number and increment
        $roundMatches = [regex]::Matches($fileContent, 'Round:\s*([0-9]+)')
        if ($roundMatches.Count -gt 0) {
            $roundNum = [int]$roundMatches[$roundMatches.Count - 1].Groups[1].Value + 1
        }
        # Find highest comment number and continue from there
        $commentMatches = [regex]::Matches($fileContent, '### Comment ([0-9]+)')
        if ($commentMatches.Count -gt 0) {
            $commentNum = [int]$commentMatches[$commentMatches.Count - 1].Groups[1].Value
        }
    }

    # --- Format Markdown ---
    $md = @()
    $md += ""

    $heading = $script:Consts.tokens.prReviewHeading
    if ($isFirstRun) {
        $md += "$heading (PR $PullRequestId)"
    }
    else {
        $md += "$heading -- Round $roundNum (PR $PullRequestId)"
    }
    if ($prTitle) { $md += "PR: $prTitle" }
    $md += "$($script:Consts.tokens.prUrl) $prUrl"
    $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm'
    $md += "Fetched: $timestamp"
    if ($isFirstRun) {
        $md += "Context: (fill in one-liner)"
    }
    $md += "Round: $roundNum"
    if (-not $isFirstRun) {
        $md += "New threads: $($newThreads.Count); threads with new replies: $($followUpThreads.Count) (skipped $skippedCount with nothing new)"
    }
    # Record non-actionable activity-thread IDs not already in the file, in (Thread N) form so
    # the dedup regex catches them next run. Keeps votes/policy/status out of triage for good.
    $newSystemIds = @($systemThreadIds | Where-Object { $_ -notin $existingThreadIds })
    if ($newSystemIds.Count -gt 0) {
        $md += "Non-actionable threads ($nonActionableNote -- recorded for dedup, not for triage): " +
            (($newSystemIds | ForEach-Object { "(Thread $_)" }) -join ' ')
    }
    $md += ""
    # Inject workflow reference if not already present -- the agent loads it as context
    # when the prompt runs. The hop is computed, not hardcoded: the card lives in the
    # hub and the workflow ships with the package, so "../../agentic/..." was only ever
    # right while both sat in one repo -- and computing it ONCE, at write time, was
    # only ever right until the hub or the package moved.
    if ($fileContent -notmatch 'ado-comments') {
        $cardDir = if ($targetFile) { Split-Path $targetFile -Parent } else { $null }
        $md += (New-P20WorkflowLine -CardDirectory $cardDir)
        $md += ""
    }

    # One block per COMMENT, in the heading shape every reader already parses
    # ("### Comment N (Thread T)" -- the agent splits on it, the web UI lists by it). A
    # follow-up is a triage item in its own right: it gets its own Decision and its own
    # Reply slot, because "that fix is not enough" needs an answer of its own.
    $blocksWritten = 0
    foreach ($entry in $deltas) {
        $thread = $entry.Thread
        $file = if ($thread.threadContext -and $thread.threadContext.filePath) { $thread.threadContext.filePath } else { "(no file)" }
        $line = if ($thread.threadContext -and $thread.threadContext.rightFileStart) { $thread.threadContext.rightFileStart.line } else { "-" }
        $status = $thread.status
        $threadId = $thread.id

        $toWrite = @()
        if ($entry.Delta.Opener) { $toWrite += [PSCustomObject]@{ Item = $entry.Delta.Opener; FollowUp = $false } }
        foreach ($f in @($entry.Delta.FollowUps)) { $toWrite += [PSCustomObject]@{ Item = $f; FollowUp = $true } }

        foreach ($w in $toWrite) {
            $commentNum++
            $blocksWritten++
            $thisComment = $w.Item.Comment
            $author = $thisComment.author.displayName
            $content = $thisComment.content
            $publishedDate = ConvertTo-P20PublishedDate $thisComment.publishedDate

            # Detect PR Assistant bot
            $isBot = $content -match 'PR Assistant|AI Code Review'

            # Extract category and severity from PR Assistant HTML badges
            $category = ""
            $severity = ""
            if ($isBot) {
                $author = "PR Assistant (AI Code Review)"
                if ($content -match 'Reliability:\s*([^<]+)<') { $category = $Matches[1].Trim() }
                if ($content -match 'Severity</span><[^>]+>([^<]+)<') { $severity = $Matches[1].Trim() }
            }

            # Extract the actual comment text (strip HTML for bot comments)
            $commentText = $content
            if ($isBot) {
                if ($content -match '(?s)</small>\s*\n\s*\n(.+?)(?:\nHere is the suggested code:|<small class="secondary-text">)') {
                    $commentText = $Matches[1].Trim()
                }
            }
            # Collapse to single line for display
            $commentText = ($commentText -replace "`r`n|`n", " ").Trim()

            # Extract code suggestion -- a plain fence, or GitHub's ```suggestion block
            $codeSuggestion = ""
            if ($content -match '(?s)```(?:suggestion)?\s*\n(.+?)\n```') {
                $codeSuggestion = $Matches[1].Trim()
            }

            $md += "### Comment $commentNum (Thread $threadId)"
            if ($w.FollowUp) {
                # The token is what Get-P20RecordedComments reads next run. It is the
                # ONLY thing that makes a follow-up idempotent, so it is written in one
                # exact shape and nowhere else.
                $md += "Follow-up: (Thread $threadId / Comment $($w.Item.Id)) -- a later comment in this thread"
            }
            $reviewerLine = $author
            if ($severity) { $reviewerLine += " -- Severity: $severity" }
            if ($category) { $reviewerLine += " -- Category: $category" }
            $md += "Line: ``$file`` L$line"
            $md += "Reviewer/Bot: $reviewerLine"
            if ($publishedDate) { $md += "$($script:Consts.tokens.publishedLabel) $publishedDate" }
            $md += "Status: $status"
            $md += "Comment: $commentText"
            if ($codeSuggestion) {
                $md += "Code suggestion:"
                $md += '```'
                $md += $codeSuggestion
                $md += '```'
            }
            else {
                $md += "Code suggestion: (none)"
            }
            $md += "Decision: take / reject / modify"
            $md += "Reply: "
            $md += "$($script:Consts.tokens.posted) "
            $md += ""
            $md += "---"
            $md += ""
        }
    }

    if ($isFirstRun) {
        $md += "## Carry forward"
        $md += "- [ ] (pending review decisions)"
    }

    $output = $md -join "`n"
    $newCount = $blocksWritten

    # --- Write or print ---
    if ($targetFile) {
        # Appended through the one card writer -- Add-Content wrote a bare-LF
        # tail onto a CRLF card.
        $existingText = ''
        # Literal: a '[' in the path read as a pattern says "no file", and the card
        # would be replaced by the new comments alone.
        $existingText = Read-P20TargetCard -Path $targetFile
        if ($existingText -and -not $existingText.EndsWith("`n")) { $existingText += "`n" }
        Write-CardText -Path $targetFile -Content ($existingText + $output + "`n")
        Write-Host ""
        Write-Host "Appended $newCount new comment(s) to $targetFile" -ForegroundColor Green
    }
    else {
        if (-not $OutputFile) {
            Write-Host ""
            Write-Host "Warning: No matching prompt file found in current/. Printing to console." -ForegroundColor Yellow
            Write-Host "  Use -OutputFile <path> to write to a specific file." -ForegroundColor Yellow
        }
        Write-Host ""
        Write-Host $output
        Write-Host ""
    }

    # --- Write canonical pr-comments record ---
    # One file per PR, repository and day in <org>/pr-comments/ (Write-P20PRCommentsRecord).
    # -OutputFile names the only file a redirected run writes, so it writes no side record.
    if ($OutputFile) {
        Write-Host "Side record skipped: -OutputFile names the only file this run writes." -ForegroundColor DarkGray
    }
    else {
        Write-P20PRCommentsRecord -PullRequestId $PullRequestId -Title $prTitle -Url $prUrl -Repository $Repository -Count $newCount
    }

}
catch {
    Write-CliError -Message $_.Exception.Message -Hint "Use '$(Get-CliPrefix)GetPRComments -Help' for usage information."
    exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
}
