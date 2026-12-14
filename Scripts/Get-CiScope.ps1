<#
.SYNOPSIS
    Which of CI's Ubuntu jobs a run needs, and whether a pull request needs the
    windows job, from the files it changed. Not a verb.

.DESCRIPTION
    .github/workflows/verify.yml's `changes` job lists the files a pull request
    changed and calls this with the list:

        git diff --name-only --no-renames "$BASE...HEAD" > changed.txt
        pwsh -NoProfile -File Scripts/Get-CiScope.ps1 -Event pull_request -PathsFile changed.txt

    The rule is Get-P20CiScope (Scripts/TestAll-Rules.ps1): every event but a
    pull request runs the three halves; a pull request runs the half each path
    can affect -- web/ the web job; changelog.d/, CHANGELOG.md,
    docs/modules/*.md, docs/SCENARIOS.md and docs/KNOWN-GAPS.md no half, only
    the contract job; a shared path or one the rule does not know all three --
    and the contract job wherever a half is left out.

    `browser`, the Ubuntu job that runs smoke:matrix and smoke:a11y, is
    answered from the web scope: it runs wherever the web job runs.

    It also answers `smoke`: whether a pull request reaches the browser smoke --
    web/tests/smoke*.mjs, web/package.json or web/package-lock.json -- so the
    windows job runs on it without the `ci` label (Test-P20CiSmokePath).

    It prints one line per job and one per path with its class. Under GitHub
    Actions it writes `cli`, `agent`, `web`, `browser`, `contract` and `smoke`
    (true or false) to GITHUB_OUTPUT, and the same lines to the job's step summary.

    Exit 0 with the answer; 2, after an Error: line, when -PathsFile names no
    file.

.NOTES
    PowerShell 5.1 compatible: ASCII only, no ternary, no null-coalescing.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Event,
    [string]$PathsFile,
    [string[]]$Paths = @()
)

. (Join-Path $PSScriptRoot 'TestAll-Rules.ps1')

$all = @($Paths)
if ($PathsFile) {
    if (-not (Test-Path -LiteralPath $PathsFile -PathType Leaf)) {
        Write-Host "Error: no list of changed files at $PathsFile."
        Write-Host "Hint:  the step writes it with git diff --name-only before calling this (docs/TESTING.md, `"In CI`")."
        exit 2
    }
    $all += @([System.IO.File]::ReadAllLines((Resolve-Path -LiteralPath $PathsFile).Path))
}

$scope = Get-P20CiScope -Event $Event -Paths $all
$jobs = @('cli', 'agent', 'web', 'browser', 'contract')

$report = @()
foreach ($j in $jobs) {
    $word = 'skip'
    if ($scope[$j]) { $word = 'run' }
    $report += "$j`: $word"
}
if ($Event -ne 'pull_request') { $report += 'windows: the schedule and the button run it; nothing else does' }
elseif ($scope.smoke) { $report += 'windows: run, the change reaches the browser smoke' }
else { $report += 'windows: only with the ci label' }
$pathRows = @($scope.Paths)
if ($Event -ne 'pull_request') { $report += "a $Event runs every half" }
elseif ($pathRows.Count -eq 0) { $report += 'no changed file was listed, so every half runs' }
else {
    $shown = 0
    foreach ($r in $pathRows) {
        if ($shown -ge 200) { $report += "... and $($pathRows.Count - $shown) more"; break }
        $report += "  $($r[1]): $($r[0])"
        $shown++
    }
}

Write-Host ''
Write-Host "  CI scope, a $Event"
foreach ($l in $report) { Write-Host "    $l" }

if ($env:GITHUB_ACTIONS -eq 'true') {
    $utf8 = New-Object System.Text.UTF8Encoding($false)
    if ($env:GITHUB_OUTPUT) {
        $lines = @()
        foreach ($j in ($jobs + 'smoke')) { $lines += "$j=$(([string]$scope[$j]).ToLowerInvariant())" }
        [System.IO.File]::AppendAllText($env:GITHUB_OUTPUT, (($lines -join "`n") + "`n"), $utf8)
    }
    if ($env:GITHUB_STEP_SUMMARY) {
        $md = @('**Which jobs this run needs**', '')
        foreach ($l in $report) { $md += "- ``$($l.Trim())``" }
        try { [System.IO.File]::AppendAllText($env:GITHUB_STEP_SUMMARY, (($md -join "`n") + "`n"), $utf8) }
        catch { Write-Warning "Could not write the step summary: $_" }
    }
}
exit 0
