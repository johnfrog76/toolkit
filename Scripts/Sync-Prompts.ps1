<#
.SYNOPSIS
    Quick cross-machine sync for the prompts repo: pull --rebase then push.
.DESCRIPTION
    Runs git pull --rebase then git push in the prompts repo root.
    If the rebase hits conflicts, it aborts and leaves the repo unchanged.

    Only runs when storeSync is 'git'. That switch lives in the hub's own
    hub.json -- whether the store is a git repository is a fact about the hub,
    so both machines read the same answer -- and config.local.json overrides it
    per machine, which is how a machine that must never push says so.
.EXAMPLE
    {cliPrefix}Sync
#>
[CmdletBinding()]
param()

# Its own preference, like every other script: left unset it is the caller's,
# and a caller holding 'Stop' would turn the first stderr line of a native
# call into a throw on Windows PowerShell 5.1.
$ErrorActionPreference = 'Stop'

# The tool maintains files in a directory and has no opinion about what keeps
# that directory safe. Sync exists only for stores that happen to be git; any
# other arrangement -- a synced folder, a share, a zip -- syncs itself or does
# not need to.
#
# storeSync resolves config.default.json -> the hub's hub.json -> this machine's
# config.local.json, so keeping one hub in sync across two machines needs no
# per-machine switch: the hub says it once.
#
# State derivation never reads git. REPORTING does: review generation walks
# git log, and cards written before created/closed stamps existed can only be
# dated from history. So 'none' costs nothing for the workflow and costs the
# past for reports over an existing corpus.
if ($global:P20Config.StoreSync -ne 'git') {
    Write-Host ""
    Write-Host "  Nothing to sync: storeSync is '$($global:P20Config.StoreSync)'." -ForegroundColor Gray
    Write-Host "  The prompt store is a directory; whatever keeps it safe is yours to choose." -ForegroundColor DarkGray
    Write-Host "  If the store is a git repo, set storeSync: git in the hub's hub.json," -ForegroundColor DarkGray
    Write-Host "  or override it per machine in config.local.json." -ForegroundColor DarkGray
    Write-Host ""
    exit 0
}

$promptsRoot = $global:P20Config.PromptsRoot
. (Join-Path $PSScriptRoot 'Initialize-CliFallbacks.ps1')

# Test-P20HubRoot and the one "hub not found" sentence live here, and this file
# is dot-sourced rather than reached through the module because this script also
# runs with no module in the session (a test sandbox, `pwsh -File`).
. (Join-Path $PSScriptRoot 'Resolve-HubConfig.ps1')

# Every git call here goes through this, except the pull and the push, which
# pass git's own output to the terminal as it arrives.
. (Join-Path $PSScriptRoot 'Invoke-TrackerRead.ps1')

# A writer that replaces a file leaves a temp beside it if it is killed between
# the write and the rename. Staging with -A would commit that temp and push it
# to every machine, so every staging call below carries this pathspec.
. (Join-Path $PSScriptRoot 'Write-ConfigJson.ps1')
$tempExclude = Get-P20ConfigTempPathspec
$tempSuffix = Get-P20ConfigTempSuffix

# Stage the hub. Tracked changes go first with no exclude, so a temp file git
# already tracks behaves like any tracked file (a deletion or an edit is
# committed, not left to block the pull); the excluded -A then only decides
# which UNTRACKED files come in.
$stageHub = {
    $tracked = Invoke-P20TrackerRead 'git' @('add', '-u', '--', '.')
    if ($tracked.Code -ne 0) { return $tracked }
    return (Invoke-P20TrackerRead 'git' @('add', '-A', '--', '.', $tempExclude))
}

# Whether the hub has anything to commit: plain status, less the untracked
# temp files Sync will not stage.
$hubDirtyLines = {
    param($Status)
    $ending = [regex]::Escape($tempSuffix)
    return @(@($Status.Out) | Where-Object { "$_" -notmatch "^\?\? `"?.*$ending`"?\s*$" })
}

# A card's links back into the package are relative paths, and a hub pulled onto
# a second machine is a hub whose clone sits somewhere else -- so the pull is
# exactly the moment those paths stop being right. Refreshing here is what makes
# a hub fix itself on the machine that pulled it, instead of leaving the
# engineer to count `../` by hand in every card written before the move.
#
. (Join-Path $PSScriptRoot 'Repair-CardLinks.ps1')

if (-not (Test-P20HubRoot $promptsRoot)) {
    Write-CliError -Message (Get-P20HubMissingMessage $promptsRoot)
    exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
}

# BEFORE anything is written. This verb runs `git add -A`, commits, rebases and
# PUSHES from the hub -- and `git add -A` from a subdirectory stages the whole
# repository, so a hub sitting under an unrelated repository would commit and
# push everything in it. `--is-inside-work-tree` said yes to exactly that,
# because git searches upward; the check is whether the hub IS the root.
#
#
# storeSync has already said 'git' by here, and that is exactly the case this
# guards: saying "my hub is a git repo" must not be taken as permission to
# write to whatever repository happens to enclose the folder.
. (Join-Path $PSScriptRoot 'Test-GitRoot.ps1')

# A test run never syncs the package's own checkout. The runner gives every
# suite a scratch hub, and this is the net under that: a suite that reached Sync
# with the checkout as its hub would commit a developer's pending work and
# push it. Asked of git, before any write, and only while the run marker is set.
if (-not (Test-Path Function:\Get-P20Consts)) { . (Join-Path $PSScriptRoot 'Get-Consts.ps1') }
if ([System.Environment]::GetEnvironmentVariable([string](Get-P20Consts).env.testRunMarker)) {
    $packageTop = Get-P20GitToplevel -Path (Split-Path -Parent $PSScriptRoot)
    $hubTop = Get-P20GitToplevel -Path $promptsRoot
    # A checkout is recognised by the module manifest at its root, so a scratch
    # copy of the package (which has no git root of its own) is still stopped
    # from syncing a developer's checkout named as the hub.
    $hubIsCheckout = $hubTop -and (Test-Path -LiteralPath (Join-Path $hubTop 'Prompt20Toolkit/Prompt20Toolkit.psd1'))
    # An empty answer (git has no work tree here, as when the hub is a .git
    # folder) is refused too: every legitimate test hub that reaches this point
    # is the root of a work tree.
    if (-not $hubTop -or $hubIsCheckout -or ($packageTop -and ($packageTop -eq $hubTop))) {
        Write-CliError -Message "Sync will not run on the Toolkit's own checkout during a test run: '$promptsRoot'." `
            -Hint "Set PROMPTS_ROOT to a scratch hub before importing the module."
        exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
    }
}

if (-not (Test-P20GitRoot -Path $promptsRoot)) {
    $enclosing = Get-P20EnclosingRepoHint -Path $promptsRoot -Subject 'hub'
    Write-CliError -Message "The hub at '$promptsRoot' is not the root of a git repository, so nothing was synced." `
        -Hint $(if ($enclosing) { "$enclosing Nothing was committed, rebased or pushed." } else { "Run: git -C `"$promptsRoot`" init, or set storeSync to none." })
    exit 2  # stated refusal
}

# -ErrorAction Stop: a hub that cannot be entered (a short Windows path, an
# unmapped drive) is a failure, not a sync of the current directory.
Push-Location -LiteralPath $promptsRoot -ErrorAction Stop
try {
    Write-Host "Syncing prompts repo ($promptsRoot)..." -ForegroundColor Cyan

    # A hub in the middle of a rebase, a merge or a cherry-pick is a person's
    # work in progress. `add -A` would mark every conflict resolved, markers and
    # all, and the commit and the push would publish them; so nothing is staged,
    # and the person finishes or abandons it first. git names the state's files
    # (`rev-parse --git-path`), wherever the repository keeps them.
    $inProgress = {
        foreach ($state in @(
                @{ Path = 'rebase-merge'; Word = 'a rebase' },
                @{ Path = 'rebase-apply'; Word = 'a rebase' },
                @{ Path = 'MERGE_HEAD'; Word = 'a merge' },
                @{ Path = 'CHERRY_PICK_HEAD'; Word = 'a cherry-pick' },
                @{ Path = 'REVERT_HEAD'; Word = 'a revert' })) {
            $where = Invoke-P20TrackerRead 'git' @('rev-parse', '--git-path', $state.Path)
            $at = "$(@($where.Out)[0])".Trim()
            if ($where.Code -eq 0 -and $at -and (Test-Path -LiteralPath $at)) { return $state.Word }
        }
        return ''
    }
    $before = & $inProgress
    if ($before) {
        Write-CliError -Message "The hub is in the middle of $before, so nothing was synced." `
            -Hint "Finish it or abort it in a terminal (git status says which), then run Sync again. Nothing was staged, committed or pushed."
        exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
    }

    # Auto-commit usage.log (and any other tracked changes) before rebase.
    # Without this, Write-ToolkitLog entries from previous commands leave the
    # working tree dirty, which causes git pull --rebase to fail (exit 128).
    # Runs through the normal pre-commit hook (no --no-verify) so a runaway
    # dirty tree (missing .gitignore, or a corrupted-file blowup past the
    # staged-file guard) stops sync here instead of auto-committing silently.
    $status = Invoke-P20TrackerRead 'git' @('status', '--porcelain')
    if ($status.Code -ne 0) {
        Write-CliError -Message "git status failed in '$promptsRoot', so nothing was synced." -Hint "git said: $(@($status.Lines)[0])"
        exit 2  # stated refusal
    }
    if (@(& $hubDirtyLines $status).Count -gt 0) {
        # Remember anything already staged before we widen with -A. On a hook
        # failure the recovery reset unstages everything, which would silently
        # flatten a deliberate partial-staging setup -- exactly the state the
        # user most wants preserved when a runaway tree trips the guard.
        $preStaged = @((Invoke-P20TrackerRead 'git' @('diff', '--cached', '--name-only')).Out)

        $add = & $stageHub
        $commit = $null
        if ($add.Code -eq 0) { $commit = Invoke-P20TrackerRead 'git' @('commit', '-m', 'auto-commit before sync') }
        if ($add.Code -ne 0 -or $commit.Code -ne 0) {
            $failed = if ($add.Code -ne 0) { $add } else { $commit }
            $step = if ($add.Code -ne 0) { 'git add' } else { 'git commit' }
            $null = Invoke-P20TrackerRead 'git' @('reset')
            if ($preStaged.Count -gt 0) {
                # Re-stage exactly what was staged before, nothing more. -- ends
                # the option list so paths that look like flags still resolve.
                $null = Invoke-P20TrackerRead 'git' (@('add', '--') + $preStaged)
                Write-Host "  Restored $($preStaged.Count) previously staged file(s)." -ForegroundColor DarkGray
            }
            $failed.Lines | ForEach-Object { Write-Host $_ }
            # A failure to commit is a failure, said as one: the browser and a script
            # read the exit code, and 0 would tell them the hub was synced. A hook is
            # named only when git named one -- an unset user.email or a lock file is
            # not a hook.
            $said = @($failed.Lines | Where-Object { "$_".Trim() })[0]
            $why = if (($failed.Lines -join ' ') -match '(?i)hook') { "A hook refused the auto-commit" } else { "$step failed" }
            Write-CliError -Message "$why, so nothing was synced$(if ($said) { ": $said" } else { '.' })" `
                -Hint "The hub is as it was. Fix what git said, then run Sync again."
            exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
        }
        Write-Host "  Committed pending changes before pull." -ForegroundColor DarkGray
    }

    # The pull and the push are the two raw calls: git prints its progress on
    # stderr as it goes and the person watching wants it as it arrives. 'Stop'
    # would make the first line a throw on 5.1, so each runs under 'Continue'
    # and the exit code is read right after.
    # Pull with rebase, and with directory-rename detection off for that rebase
    # only. Left on, git sees another machine's Archive empty current/ into
    # archive/, reads it as the folder renamed, and takes a card created here in
    # current/ for one that should have followed it -- a conflict between files
    # that never touch, and the rebase aborts with nothing synced. File-rename
    # detection stays on, on purpose: it is what carries an edit made here to a
    # card the other machine archived into archive/, instead of a modify/delete
    # conflict. The push is unchanged.
    $ErrorActionPreference = 'Continue'
    git -c merge.directoryRenames=false pull --rebase 2>&1 | ForEach-Object { Write-Host $_ }
    $pullCode = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    if ($pullCode -ne 0) {
        # Abort only the rebase this pull started: none was running before it (the
        # check above), so one running now is this pull's.
        $after = & $inProgress
        if ($after -eq 'a rebase') {
            $null = Invoke-P20TrackerRead 'git' @('rebase', '--abort')
            Write-CliError -Message "git pull --rebase failed in '$promptsRoot'; the rebase was aborted and nothing was synced." `
                -Hint "Resolve the conflict in a terminal, or check the remote, then run Sync again."
        }
        else {
            Write-CliError -Message "git pull --rebase failed in '$promptsRoot', and nothing was synced." `
                -Hint "git's own words are above. Check the remote, then run Sync again."
        }
        exit 2  # stated refusal
    }

    # The hub's manifest in the product's spelling (stage 2): a hub.json
    # that still says `orgs` is rewritten to `spaces` once, here, on the
    # machine that pulled it, and committed -- so the other machine pulls the
    # new spelling with a toolkit that already reads it (step 1 shipped first).
    $manifestPath = Join-Path $promptsRoot (Get-P20HubManifestName)
    # The settings writer refuses, in words, when it cannot replace a file (on Windows,
    # while another program holds it open). That is not a reason to stop half way: the
    # file is as it was, the pull is done, and the link repair and the push do not
    # depend on it. The refusal is kept and said LAST, after the push, with exit 2.
    $notUpdated = @()
    $spaceKeysChanged = $false
    try { $spaceKeysChanged = Update-P20SpaceKeysInFile -Path $manifestPath }
    catch {
        # Only the writer's marked refusal; anything else is not ours to swallow.
        if (-not $_.Exception.Data['P20WriteRefusal']) { throw }
        $notUpdated += [pscustomobject]@{ Path = $manifestPath; Sentence = $_.Exception.Message }
        # The writer's "there is still no file" case: never stage and push a deleted hub.json.
        if (-not (Test-Path -LiteralPath $manifestPath)) {
            Write-CliError -Message "$($_.Exception.Message) Sync stopped before committing or pushing, so your other machines still have hub.json." `
                -Hint "Run git checkout -- hub.json in the hub, then run Sync again."
            exit 2  # stated refusal
        }
    }
    if ($spaceKeysChanged) {
        Write-Host "  hub.json now says spaces -- the Space rename." -ForegroundColor DarkGray
        $null = Invoke-P20TrackerRead 'git' @('add', '--', (Get-P20HubManifestName))
        $spell = Invoke-P20TrackerRead 'git' @('commit', '-m', 'sync: hub.json says spaces')
        $spellOut = ($spell.Lines -join "`n")
        if ($spell.Code -ne 0 -and $spellOut -notmatch 'nothing to commit|nothing added to commit|no changes added') {
            Write-Warning "Could not commit hub.json's new spelling; it is still on disk. git said: $($spellOut.Trim())"
        }
    }

    # Refresh every card's package links from where the hub and the package are
    # NOW -- before the push, so the machine that pulled the move is the machine
    # that publishes the repair. Idempotent and byte-preserving: a hub whose
    # links are already right produces no diff and nothing to commit.
    # EVERY org's folders, not only the active one's: an org nobody switches to
    # would otherwise keep stale links forever.
    $folders = Get-PromptFolders
    # backlog/ is a card folder like the other two: its cards carry the same links.
    $syncBacklog = $folders.Backlog
    if (-not $syncBacklog) { $syncBacklog = Join-Path (Split-Path $folders.Current -Parent) (Get-P20Consts).folders.backlog }
    $relinked = 0
    $cardFolders = Get-P20CardFolders -Root $promptsRoot -Spaces $global:P20Config.Spaces `
        -CurrentName (Split-Path $folders.Current -Leaf) -ArchiveName (Split-Path $folders.Archive -Leaf) `
        -BacklogName (Split-Path $syncBacklog -Leaf) -Also @($folders.Current, $folders.Archive, $syncBacklog)
    foreach ($folder in $cardFolders) {
        $relinked += Repair-P20FolderLinks -Folder $folder
    }
    if ($relinked -gt 0) {
        Write-Host "  Refreshed package links in $relinked card(s)." -ForegroundColor DarkGray
        $null = & $stageHub
        $linkCommit = Invoke-P20TrackerRead 'git' @('commit', '-m', 'sync: refresh package links after a move')
        $commitOut = ($linkCommit.Lines -join "`n")
        # "nothing to commit" exits non-zero too: on a Windows hub with
        # core.autocrlf, git ignores a line-ending-only change, and a refresh
        # that changed no bytes git cares about is not a failed commit.
        if ($linkCommit.Code -ne 0 -and $commitOut -notmatch 'nothing to commit|nothing added to commit|no changes added') {
            Write-Warning "Could not commit the refreshed links; they are still on disk. git said: $($commitOut.Trim())"
        }
    }

    # Push
    $ErrorActionPreference = 'Continue'
    git push 2>&1 | ForEach-Object { Write-Host $_ }
    $pushCode = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    if ($pushCode -ne 0) {
        Write-CliError -Message "git push failed in '$promptsRoot'; the pull above went through but nothing was pushed." `
            -Hint "Check the remote and your network, then run Sync again."
        exit 2  # stated refusal
    }

    # Ensure current/ directory exists (Git drops empty directories)
    $currentDir = $folders.Current
    if (-not (Test-Path -LiteralPath $currentDir)) {
        New-Item -Path $currentDir -ItemType Directory -Force | Out-Null
        Write-Host "Recreated empty current/ directory." -ForegroundColor Yellow
    }

    if ($notUpdated.Count -gt 0) {
        # One Error line per file, the Hint once, on the last.
        for ($i = 0; $i -lt $notUpdated.Count; $i++) {
            $one = $notUpdated[$i]
            $message = "The hub is synced, but $($one.Path) was not updated; the next Sync tries again. $($one.Sentence)"
            if ($i -lt $notUpdated.Count - 1) { Write-CliError -Message $message }
            else { Write-CliError -Message $message -Hint (Get-P20WriteRefusalHint) }
        }
        exit 2  # stated refusal, after the push
    }

    Write-Host "Sync complete." -ForegroundColor Green
}
finally {
    Pop-Location
}
