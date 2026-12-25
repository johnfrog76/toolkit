<#
.SYNOPSIS
    Portability suite -- could a stranger clone this and use it?

.DESCRIPTION
    The README claims the tool is forkable and that your cards are yours. That is
    a promise, so it gets a test.

    Every clause here exists because the same defect kept recurring in a different
    costume: a prefix baked into a string, an address baked into a parameter
    default, one person's ADO org shipped as the committed default. Noticing them
    one at a time does not scale -- only the ones someone happens to look at get
    found. These clauses fail the build instead.

    Clause 3 is a RATCHET, not a zero. There was real existing debt and
    failing the whole suite on it would just get the suite ignored. It freezes the
    count so the debt cannot grow, and the number comes down as it is worked.
#>

[CmdletBinding()]
param([switch]$Help)

if ($Help) {
    Write-Host @"

  Test-Portability -- can someone else use this?

  Clause 1  No real email addresses in source
  Clause 2  config.default.json ships a template org, not a real one
  Clause 3  Hardcoded command prefix in runtime strings (ratchet; docs/CLI.md, "The prefix")
  Clause 10 No `$script: read inside a global function body, nor inside any function of a file
            utilities.psm1 dot-sources (ratchet 0; a short allow-list that only shrinks, with a reason each)
  Clause 4  No absolute machine paths in shipped scripts
  Clause 5  No credentials in committed files; .gitignore excludes .env
  Clause 6  Nothing vendor-shaped is committed; AGENTS.md is the source
  Clause 7  Relative links in shipped docs resolve inside the package
  Clause 8  The README's logo matches docs/logo.txt
  Clause 9  config.local.json's documented shape is the shape the merge implements
  Clause 11 Every suite's top-level try ends with a catch
  Clause 12 Every Assert- call in a suite resolves to a helper it defines or loads
  Clause 17 Every suite's last statement is its own exit (exit 0 after a failure exit, or exit <verdict>)
  Clause 13 No work-marker comment (the four words a seam must not hide behind) ships
  Clause 14 No comment carries a date, a name, an agent, a nickname for a host, a tracker
            number, an archive pointer, a private repository or a machine path
  Clause 15 No gh, az or git call with a redirected stderr outside Invoke-TrackerRead.ps1
  Clause 22 Every suite starts its children through Invoke-P20TestHost (ratchet: the
            allow-list only shrinks), and the TestToolkit wrapper starts the runner in
            the host it is typed in
  Clause 23 No file under Tests/ calls git with a redirected stderr outside Invoke-P20TestGit
            and no call of the helper writes an argument PowerShell splits or drops
            before the helper sees it; each argument reaches git as one value
  Clause 24 No define-once guard asks Get-Command, which searches every module path
            on a miss: it asks the function drive (ratchet: the allow-list only
            shrinks); a native-tool probe asks Find-P20NativeTool
  Clause 25 No direct folder listing in Scripts/, Config/ or the module that is not on a short
            allow-list of listings that are not of the hub or are deliberate: a hub folder is
            listed through Get-P20HubFiles (ratchet: the allow-list only shrinks)
  Clause 26 No command wrapper types a parameter as a number: a bad value fails at binding, where a function cannot
            state a refusal; the wrapper takes a [string] and Resolve-P20NumberArguments checks it
  Clause 16 No script in Scripts/ carries its own Get-CliPrefix or Write-CliError fallback;
            Scripts/Initialize-CliFallbacks.ps1 is the one copy
  Clause 18 Every Azure DevOps request takes its headers from Get-P20AdoHeaders -OrgUrl `$org
            and an address built on `$org: the token goes to the Space's organisation only;
            and every request -Body is UTF-8 bytes from ConvertTo-P20Utf8Body
  Clause 19 Every Get-Content in shipped PowerShell names its -Encoding: 5.1 reads a
            file with no BOM as ANSI, and every file the package reads is UTF-8
  Clause 20 Every path a cmdlet resolves in shipped PowerShell is handed over as
            -LiteralPath, unless it is a constant: -Path reads a folder named
            "Work [old]" as a wildcard pattern that matches nothing
  Clause 21 No script without a BOM holds a non-ASCII byte, Tests/ included, and no
            shipped script holds one at all but the four named: 5.1 reads a BOM-less
            script in the ANSI code page

  Scope: all three halves -- *.psm1 at the root, Scripts/, Prompt20Toolkit/,
  web/src, web/tests and agent/ -- plus root JSON and Markdown, and Tests/
  for clause 5. Clause 3 is wider again: it also reads Tests/, *.psd1,
  config.default.json, Config/, and the shipped Markdown (agentic/, templates/,
  docs/, the READMEs, VERIFY.md), and it does not exempt comments -- a
  namespace that must not be in the package is wrong in a comment too.
  Vendored and generated folders are excluded at any depth
  (Tests/ScanExclusions.ps1). Tests/fixtures/ is not scanned: a fixture is
  meant to look like real input and needs its own rule.

"@
    return
}

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$pkgRoot   = Split-Path $scriptDir -Parent

$script:passed = 0
$script:failed = 0
$script:errors = @()

# A bare file name stopped being enough when the scan grew to three halves:
# there is more than one __init__.py and more than one index.ts. Report the path
# a reader can open.
function Write-ClauseProgress {
    # A line before each clause, with the time, so a run that stops says where.
    param([string]$Label)
    Write-Host ("  .. {0}  {1}" -f $Label, (Get-Date).ToString('HH:mm:ss')) -ForegroundColor DarkGray
}

function Get-RelPath {
    param($File)
    $full = $File.FullName
    if ($full.StartsWith($pkgRoot)) { $full = $full.Substring($pkgRoot.Length).TrimStart('\', '/') }
    return ($full -replace '\\', '/')
}

function Assert-True {
    param([string]$Name, [bool]$Condition, [string]$Detail = '')
    if ($Condition) {
        $script:passed++
        Write-Host "  PASS  $Name" -ForegroundColor Green
    }
    else {
        $script:failed++
        Write-Host "  FAIL  $Name" -ForegroundColor Red
        if ($Detail) {
            Write-Host "        $Detail" -ForegroundColor DarkYellow
            $script:errors += "$Name -- $Detail"
        }
    }
}

# The vendored/generated folders no sweep descends into. Shared with
# Test-PS51Compat, which had the same omission from the other direction --
# see Tests/ScanExclusions.ps1.
. (Join-Path $scriptDir 'ScanExclusions.ps1')
. (Join-Path $PSScriptRoot 'Get-TestHost.ps1')

# Runtime source only. Tests may legitimately name things that shipped code may not.
#
# All THREE halves, not one. This set once stopped at the CLI, so the
# clauses that cost the most when they fail -- a committed address, a client's org
# URL, a token, a machine path -- ran over about a third of the shipped code while
# the newest code sat in web/ and agent/. The two halves were scrubbed by hand once
# when they were carved, which works exactly once.
#
# Tests/fixtures/ is deliberately NOT here. A fixture's whole job is to be a
# realistic input, so it needs its own rule rather than this one; clause 5 still
# sweeps Tests/ for secrets.
function Get-RuntimeFiles {
    $files = @()
    $root = Get-ChildItem (Join-Path $pkgRoot '*.psm1') -File -ErrorAction SilentlyContinue
    if ($root) { $files += $root }
    foreach ($d in @('Scripts', 'Prompt20Toolkit')) {
        $dir = Join-Path $pkgRoot $d
        if (Test-Path $dir) {
            $files += Get-ChildItem $dir -Include '*.ps1', '*.psm1' -Recurse -File -ErrorAction SilentlyContinue
        }
    }
    # The web shell and its browser smoke, and the whole agent package.
    foreach ($spec in @(
        @{ Dir = 'web/src';   Include = @('*.ts', '*.tsx') }
        @{ Dir = 'web/tests'; Include = @('*.ts', '*.tsx', '*.mjs') }
        @{ Dir = 'agent';     Include = @('*.py') }
    )) {
        $dir = Join-Path $pkgRoot $spec.Dir
        if (Test-Path $dir) {
            $files += Get-ChildItem $dir -Include $spec.Include -Recurse -File -ErrorAction SilentlyContinue
        }
    }
    return @($files | Select-ScannableFile)
}

# Clause 3's file set, which is wider than the runtime one on purpose.
#
# A prefix that belongs to another product is wrong wherever it is written: in a
# test that RUNS it, in the generated manifest that EXPORTS it, in the config
# that ships it, and in the docs and examples a reader copies from. Restricting
# the sweep to shipped runtime code is how ~70 occurrences in 18 files sat under
# a clause whose baseline was zero.
#
# Tests/fixtures/ stays out for the usual reason: a fixture is meant to look
# like real input.
function Get-PrefixScanFiles {
    $files = @()
    $root = Get-ChildItem (Join-Path $pkgRoot '*.psm1') -File -ErrorAction SilentlyContinue
    if ($root) { $files += $root }
    foreach ($name in @('README.md', 'AGENTS.md', 'VERIFY.md', 'config.default.json')) {
        $path = Join-Path $pkgRoot $name
        if (Test-Path $path) { $files += Get-Item $path }
    }
    foreach ($spec in @(
        @{ Dir = 'Scripts';          Include = @('*.ps1', '*.psm1') }
        @{ Dir = 'Prompt20Toolkit';  Include = @('*.ps1', '*.psm1', '*.psd1') }
        @{ Dir = 'Config';           Include = @('*.ps1', '*.psd1') }
        @{ Dir = 'Tests';            Include = @('*.ps1', '*.py') }
        @{ Dir = 'agent';            Include = @('*.py', '*.ps1', '*.md') }
        @{ Dir = 'web/src';          Include = @('*.ts', '*.tsx') }
        @{ Dir = 'web/tests';        Include = @('*.ts', '*.tsx', '*.mjs') }
        @{ Dir = 'agentic';          Include = @('*.md') }
        @{ Dir = 'templates';        Include = @('*.md') }
        @{ Dir = 'docs';             Include = @('*.md') }
    )) {
        $dir = Join-Path $pkgRoot $spec.Dir
        if (-not (Test-Path $dir)) { continue }
        $files += Get-ChildItem $dir -Include $spec.Include -Recurse -File -ErrorAction SilentlyContinue
    }
    $files = @($files | Where-Object { $_.FullName -notmatch '[\\/]Tests[\\/]fixtures[\\/]' })
    return @($files | Select-ScannableFile)
}

# A comment naming a prefix is documentation, not behaviour. Only lines that can
# reach a user count.
#
# Three languages now, so three comment syntaxes: PowerShell and Python share `#`,
# TypeScript adds `//` and a `/* ... */` block that spans lines. A block needs
# state the caller carries, which is what -BlockComment is for: pass a [ref] to a
# per-file boolean and reset it between files. Without it every explanatory comment
# in web/src became a candidate hit the moment that tree entered the scan.
function Test-IsCode {
    param([string]$Line, [ref]$BlockComment)

    $t = $Line.Trim()

    if ($null -ne $BlockComment -and $BlockComment.Value) {
        # Inside /* ... */. The closing marker ends it; the rest of that line is
        # conservatively still treated as comment.
        if ($t -match '\*/') { $BlockComment.Value = $false }
        return $false
    }

    if ($t -eq '') { return $false }
    if ($t.StartsWith('#')) { return $false }   # PowerShell and Python
    if ($t.StartsWith('.')) { return $false }   # comment-based help directives
    if ($t.StartsWith('//')) { return $false }  # TypeScript line comment
    if ($t.StartsWith('*')) { return $false }   # continuation line of a /* */ or JSDoc block
    if ($t.StartsWith('/*')) {
        if (($null -ne $BlockComment) -and ($t -notmatch '\*/')) { $BlockComment.Value = $true }
        return $false
    }

    # An exemption must be WRITTEN DOWN next to the line it excuses. A marker with
    # no reason after it is not an exemption -- the point is to make the author
    # justify it, not to provide a way to silence the check. It works the same in
    # a `#` comment, a `//` comment and a trailing one of either.
    if ($t -match 'portability-ok:\s*\S') { return $false }
    return $true
}

Write-Host ""
Write-Host "  Portability -- could someone else use this?" -ForegroundColor Cyan
Write-Host "  ─────────────────────────────────────────────" -ForegroundColor DarkGray
Write-Host ""

$runtimeFiles = Get-RuntimeFiles
Write-ClauseProgress 'Clauses 1 to 4 and 10'
Assert-True "Found runtime files to scan" ($runtimeFiles.Count -gt 0)

# ── Clause 1: no real email addresses ────────────────────────────────────────
# example.com / example.org / example.net are RFC 2606 reserved; contoso.com is
# Microsoft's documentation domain. Those are deliberately not real.
$reserved = @('example.com', 'example.org', 'example.net', 'contoso.com', 'localhost')
$emailPattern = '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}'
$emailHits = @()

foreach ($f in ($runtimeFiles + @(Get-ChildItem (Join-Path $pkgRoot '*.json') -File -ErrorAction SilentlyContinue))) {
    if ($f.Name -like 'config.local*') { continue }   # gitignored, personal by design
    $lineNo = 0
    $blk = $false
    foreach ($line in (Get-Content $f.FullName -ErrorAction SilentlyContinue)) {
        $lineNo++
        if (-not (Test-IsCode $line ([ref]$blk))) { continue }
        foreach ($m in [regex]::Matches($line, $emailPattern)) {
            $addr = $m.Value.ToLower()
            $isReserved = $false
            foreach ($r in $reserved) { if ($addr.EndsWith($r)) { $isReserved = $true } }
            if (-not $isReserved) { $emailHits += "$(Get-RelPath $f):$lineNo  $($m.Value)" }
        }
    }
}
Assert-True "Clause 1: no real email addresses in source" ($emailHits.Count -eq 0) ($emailHits -join '; ')

# ── Clause 2: the committed config ships a template, not someone's org ──────
$defaultCfgPath = Join-Path $pkgRoot 'config.default.json'
if (-not (Test-Path $defaultCfgPath)) {
    Assert-True "Clause 2: config.default.json exists" $false 'file not found'
}
else {
    $cfg = Get-Content $defaultCfgPath -Raw | ConvertFrom-Json
    $realOrgs = @()
    $realTenants = @()
    foreach ($o in @($cfg.spaces)) {
        if ($o.org -and ($o.org -notmatch 'YOUR-') -and ($o.org -notmatch 'example')) {
            $realOrgs += "$($o.slug) -> $($o.org)"
        }
        if ($o.tenant -and $o.tenant.Trim() -ne '') {
            $realTenants += "$($o.slug) -> $($o.tenant)"
        }
    }
    Assert-True "Clause 2a: no real ADO org URL in config.default.json" ($realOrgs.Count -eq 0) `
        (($realOrgs -join '; ') + ' -- put it in config.local.json under spaces.<slug>')
    Assert-True "Clause 2b: no tenant id in config.default.json" ($realTenants.Count -eq 0) `
        (($realTenants -join '; ') + ' -- a tenant guid identifies a specific organisation')
    Assert-True "Clause 2c: email is not committed" ([string]::IsNullOrWhiteSpace($cfg.email)) `
        'config.default.json carries an email; it belongs in config.local.json'
}

# ── Clause 3: hardcoded command prefix (RATCHET) ─────────────────
# The debt is paid: the baseline is zero and must stay there. Every user-facing
# string now resolves the prefix at runtime. If this fails, something hardcoded
# a prefix again -- use $(Get-CliPrefix) in a string, $MyInvocation.InvocationName
# in a wrapper, or {cliPrefix} in a comment.
$PrefixDebtBaseline = 0

# THREE shapes, and no longer only inside quotes.
#
# A prefix welded to a verb was caught from the start. The GLOB was not: it is
# how a message refers to the whole namespace ("after adding a <prefix>*
# command"), it is just as wrong in a repo whose prefix is `tk`, and a prefix
# followed by `*` is not a prefix followed by [A-Z]. The copy-mode hint in
# Install-ToolkitAutoload.ps1 carried one for the life of this repo and this
# clause read it as clean.
# The third is the BARE
# literal fallback -- the one that answers with another product's namespace
# whenever config cannot be read, and the one that wrote the wrong prefix into
# a user's card.
#
# The requirement for an opening quote on the same line is gone with them: it
# missed every here-string body, which is where a -Help block lives, and the
# runner's help named the legacy runner five times underneath a clean sweep.
#
# And the scan is wider than the runtime set. `Tests/`, `*.psd1`,
# `config.default.json` and the shipped Markdown were never read, so the suite
# that ran the legacy commands, the manifest that exported legacy nav aliases
# and the docs that named them were all invisible.
#
$prefixPattern = '\bgo(\*|[A-Z][A-Za-z0-9]*)|[''"]go[''"]'
$prefixCount = 0
$prefixWorst = @{}
foreach ($f in (Get-PrefixScanFiles)) {
    $n = 0
    foreach ($line in (Get-Content $f.FullName -ErrorAction SilentlyContinue)) {
        # A comment is NOT exempt here, unlike the other clauses. This clause is
        # about a namespace that must not appear in the package at all -- an
        # example in a comment is read and copied, and a `#` in front of it
        # changes nothing about that (the rule: "go should
        # not be in anywhere in toolkit").
        if ($line -match 'portability-ok:') { continue }
        # -cmatch, NOT -match: PowerShell matches case-insensitively by default, so
        # go[A-Z] happily matched "got", "Good" and "going" and this clause spent
        # its life counting ordinary English as hardcoded prefixes.
        if ($line -cmatch $prefixPattern) { $n++ }
    }
    if ($n -gt 0) { $prefixWorst[(Get-RelPath $f)] = $n }
    $prefixCount += $n
}

$detail = "found $prefixCount, baseline $PrefixDebtBaseline"
if ($prefixCount -gt $PrefixDebtBaseline) {
    $top = ($prefixWorst.GetEnumerator() | Sort-Object Value -Descending |
        Select-Object -First 3 | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ', '
    $detail = "$detail -- NEW hardcoded prefixes added. Worst: $top. Use `$MyInvocation.InvocationName or {cliPrefix}."
}
Assert-True "Clause 3: hardcoded prefix debt has not grown" ($prefixCount -le $PrefixDebtBaseline) $detail

# The clause's own regression cases: real lines that were in this package and
# swept clean. A pattern that stops matching one of these is the hole reopening,
# and it would reopen silently -- a sweep that finds nothing looks identical
# whether it is looking properly or not.
$knownPrefixLeaks = @(
    @{ Why = 'the glob in a message names the whole namespace, and is as wrong as a welded verb'
       Line = 'Write-Host "     after adding a go* command, or it won''t resolve in agent shells."' }  # portability-ok: a control has to BE the shape it proves is caught
    @{ Why = 'a here-string body has no opening quote on the line -- the runner''s -Help was five of these'
       Line = '    goTestToolkit -List               List available suites' }  # portability-ok: control
    @{ Why = 'a bare fallback answers with another product''s namespace when config cannot be read'
       Line = '$probePrefix = ''go''' }  # portability-ok: control
    @{ Why = 'a comment is read and copied like any other line'
       Line = '# Or:   goTestToolkit -Archive' }  # portability-ok: control
    @{ Why = 'a generated manifest exports the name it lists'
       Line = '        ''goHome'',' }  # portability-ok: control
)
foreach ($leak in $knownPrefixLeaks) {
    Assert-True "Clause 3: the sweep catches -- $($leak.Why)" ($leak.Line -cmatch $prefixPattern) $leak.Line
}

# ...and the shapes it must NOT match, or the clause is noise and gets ignored.
$prefixFalsePositives = @(
    'if ($goal -gt 0) { return $goal }'
    '# going forward, the good case is the one that got here'
    'const cargo = "Google"'
)
foreach ($ok in $prefixFalsePositives) {
    Assert-True "Clause 3: ordinary English is not a prefix -- $ok" (-not ($ok -cmatch $prefixPattern)) $ok
}

if ($prefixCount -lt $PrefixDebtBaseline) {
    Write-Host "  NOTE  prefix debt is down to $prefixCount (baseline $PrefixDebtBaseline) -- lower the baseline in this file" -ForegroundColor DarkCyan
}

# -- Clause 5: no secrets ------------------------------------------------------
Write-ClauseProgress 'Clause 5'
# The highest-severity thing that can reach a commit. Matches the shapes of real
# credentials rather than the word "key", because a variable NAMED apiKey is
# correct code -- a literal sk-ant-... next to it is not.
$secretPatterns = @(
    @{ Name = 'Anthropic API key';  Pattern = 'sk-ant-[A-Za-z0-9_\-]{10,}' }
    @{ Name = 'OpenAI API key';     Pattern = 'sk-[A-Za-z0-9]{32,}' }
    @{ Name = 'GitHub token';       Pattern = 'gh[pousr]_[A-Za-z0-9]{20,}' }
    @{ Name = 'Azure DevOps PAT';   Pattern = '(?i)(pat|token)\s*=\s*[''"][A-Za-z0-9]{40,}[''"]' }
    @{ Name = 'Bearer literal';     Pattern = '(?i)bearer\s+[A-Za-z0-9_\-\.]{30,}' }
    @{ Name = 'Private key block';  Pattern = 'BEGIN (RSA |OPENSSH |EC )?PRIVATE KEY' }
)
$secretHits = @()
$scanFiles = @($runtimeFiles)
$scanFiles += @(Get-ChildItem $pkgRoot -Include '*.json', '*.md' -File -ErrorAction SilentlyContinue)
$testDir = Join-Path $pkgRoot 'Tests'
if (Test-Path $testDir) {
    $scanFiles += @(Get-ChildItem $testDir -Include '*.ps1', '*.md' -Recurse -File -ErrorAction SilentlyContinue)
}
foreach ($f in $scanFiles) {
    if ($f.Name -like 'config.local*') { continue }   # gitignored
    if ($f.Name -eq 'Test-Portability.ps1') { continue }   # holds the patterns themselves
    $lineNo = 0
    foreach ($line in (Get-Content $f.FullName -ErrorAction SilentlyContinue)) {
        $lineNo++
        foreach ($sp in $secretPatterns) {
            if ($line -match $sp.Pattern) { $secretHits += "$($f.Name):$lineNo  $($sp.Name)" }
        }
    }
}
Assert-True "Clause 5: no credentials in committed files" ($secretHits.Count -eq 0) ($secretHits -join '; ')

# A .env must never become trackable, whatever else changes.
$gitignore = Join-Path $pkgRoot '.gitignore'
$ignoresEnv = $false
if (Test-Path $gitignore) {
    foreach ($l in (Get-Content $gitignore)) { if ($l.Trim() -eq '.env') { $ignoresEnv = $true } }
}
Assert-True "Clause 5b: .gitignore excludes .env" $ignoresEnv '.env is where the API key lives'

# ── Clause 4: no absolute machine paths in shipped scripts ──────────────────
# One documented exception: the autoload shim's last-resort WS_ROOT fallback,
# which warns and names the fix rather than failing silently.
$absPattern = '[''"][A-Za-z]:[\\/]|[''"]/Users/|[''"]/home/'  # export:example
$absHits = @()
foreach ($f in $runtimeFiles) {
    if ($f.Name -eq 'Prompt20Toolkit.psm1') { continue }
    $lineNo = 0
    $blk = $false
    foreach ($line in (Get-Content $f.FullName -ErrorAction SilentlyContinue)) {
        $lineNo++
        if (-not (Test-IsCode $line ([ref]$blk))) { continue }
        if ($line -match $absPattern) { $absHits += "$(Get-RelPath $f):$lineNo" }
    }
}
Assert-True "Clause 4: no absolute machine paths in shipped scripts" ($absHits.Count -eq 0) ($absHits -join '; ')

# -- Clause 6: nothing vendor-shaped is committed -------------------------------
Write-ClauseProgress 'Clause 6'
# The client picks the assistant, not us, so the repo must not favour one. The
# knowledge lives in AGENTS.md, which is neutral; each assistant's own discovery
# file is generated per machine and gitignored. A committed .claude/ or
# copilot-instructions.md would be a near-duplicate of AGENTS.md in one vendor's
# wrapping -- exactly the box this arrangement exists to stay out of.
$agentsPath = Join-Path $pkgRoot 'AGENTS.md'
Assert-True "Clause 6a: AGENTS.md exists as the neutral source" (Test-Path $agentsPath) `
    'agent guidance must have a vendor-neutral home'

$vendorPaths = @('.claude', '.cursor', '.cursorrules', '.windsurfrules', '.github/copilot-instructions.md')
$trackedVendor = @()
Push-Location $pkgRoot
try {
    $tracked = @((Invoke-P20TestGit ls-files).Out)
    foreach ($v in $vendorPaths) {
        $needle = $v
        foreach ($t in $tracked) {
            if ($t -eq $needle -or $t.StartsWith($needle + '/')) { $trackedVendor += $t }
        }
    }
}
catch {
    Assert-True 'the cases ran to the end without a terminating error' $false $_.Exception.Message
}
finally { Pop-Location }
Assert-True "Clause 6b: no vendor agent files are committed" ($trackedVendor.Count -eq 0) `
    (($trackedVendor | Select-Object -First 4) -join '; ')

$genScript = Join-Path $pkgRoot 'Scripts/Update-AgentDocs.ps1'
Assert-True "Clause 6c: the adapter generator ships" (Test-Path $genScript) `
    'Scripts/Update-AgentDocs.ps1 is what makes a vendor-neutral source usable'

# -- Clause 6d: every generated copy is checked on its own ---------------------
Write-ClauseProgress 'Clause 6d'
# The home copy of the Claude skill was written only when the CHECKOUT copy
# drifted, so the checkout read [ok] while the skill an assistant loads was weeks
# behind.
# Run over a scratch package and a scratch home, so no real copy is touched.
$adScratch = Join-Path ([System.IO.Path]::GetTempPath()) "p20-agentdocs-$([guid]::NewGuid())"
$adPkg = Join-Path $adScratch 'pkg'
$adHome = Join-Path $adScratch 'home'
New-Item -ItemType Directory -Path (Join-Path $adPkg 'Scripts'), $adHome -Force | Out-Null
Copy-Item $genScript (Join-Path $adPkg 'Scripts/Update-AgentDocs.ps1')
Copy-Item (Join-Path $pkgRoot 'Scripts/Write-CardText.ps1') (Join-Path $adPkg 'Scripts/Write-CardText.ps1')
Copy-Item (Join-Path $pkgRoot 'Scripts/Resolve-HubLink.ps1') (Join-Path $adPkg 'Scripts/Resolve-HubLink.ps1')
Copy-Item (Join-Path $pkgRoot 'Scripts/Initialize-CliFallbacks.ps1') (Join-Path $adPkg 'Scripts/Initialize-CliFallbacks.ps1')
Copy-Item (Join-Path $pkgRoot 'AGENTS.md') (Join-Path $adPkg 'AGENTS.md')
$adScript = Join-Path $adPkg 'Scripts/Update-AgentDocs.ps1'
$adHomeSkill = Join-Path $adHome '.claude/skills/toolkit-ado/SKILL.md'
try {
    $null = & pwsh -NoProfile -File $adScript -UserHome $adHome 2>&1
    Assert-True "Clause 6d: generating writes the home copy" (Test-Path $adHomeSkill)
    $adBytes = [System.IO.File]::ReadAllBytes($adHomeSkill)
    Assert-True "Clause 6d: and writes it without a BOM" (-not ($adBytes.Length -ge 3 -and $adBytes[0] -eq 0xEF -and $adBytes[1] -eq 0xBB -and $adBytes[2] -eq 0xBF))
    $null = & pwsh -NoProfile -File $adScript -Check -UserHome $adHome 2>&1
    Assert-True "Clause 6d: freshly generated, -Check is clean (exit $LASTEXITCODE)" ($LASTEXITCODE -eq 0)

    # The regression: the checkout copy current, the home copy stale.
    [System.IO.File]::WriteAllText($adHomeSkill, "stale`n")
    $adOut = & pwsh -NoProfile -File $adScript -Check -UserHome $adHome 2>&1 | Out-String
    Assert-True "Clause 6d: a stale HOME copy is drift, though the checkout's is current (exit $LASTEXITCODE)" ($LASTEXITCODE -eq 1) $adOut
    Assert-True "Clause 6d: and -Check names the home copy, not the checkout's" ($adOut -match '\(home\) has drifted' -and $adOut -notmatch '\(checkout\) has drifted') $adOut
    $null = & pwsh -NoProfile -File $adScript -UserHome $adHome 2>&1
    Assert-True "Clause 6d: regenerating repairs the home copy alone" (([System.IO.File]::ReadAllText($adHomeSkill)) -ne "stale`n")

    # A copy that was never generated is not behind.
    Remove-Item (Join-Path $adPkg '.github/copilot-instructions.md') -Force
    $null = & pwsh -NoProfile -File $adScript -Check -UserHome $adHome 2>&1
    Assert-True "Clause 6d: a missing copy is not drift (exit $LASTEXITCODE)" ($LASTEXITCODE -eq 0)
}
catch {
    Assert-True 'the cases ran to the end without a terminating error' $false $_.Exception.Message
}
finally { Remove-Item $adScratch -Recurse -Force -ErrorAction SilentlyContinue }

# -- Clause 6e: the generator reads and writes UTF-8 whatever the host ----------
Write-ClauseProgress 'Clause 6e'
# Get-Content -Raw with no -Encoding read AGENTS.md as the ANSI code page under Windows
# PowerShell 5.1, so an em dash was written garbled and 5.1 and 7 disagreed about drift
# for good. A macOS machine has no 5.1, so the test holds what it can: a source with an
# em dash and an accented letter renders to the same text, without a BOM, and -Check on
# the result is clean; and the source read is the explicit UTF-8 one. The 5.1 half is a
# VERIFY.md Gate 12 row.
$u8Scratch = Join-Path ([System.IO.Path]::GetTempPath()) "p20-agentdocs-u8-$([guid]::NewGuid())"
$u8Pkg = Join-Path $u8Scratch 'pkg'
$u8Home = Join-Path $u8Scratch 'home'
New-Item -ItemType Directory -Path (Join-Path $u8Pkg 'Scripts'), $u8Home -Force | Out-Null
Copy-Item $genScript (Join-Path $u8Pkg 'Scripts/Update-AgentDocs.ps1')
Copy-Item (Join-Path $pkgRoot 'Scripts/Write-CardText.ps1') (Join-Path $u8Pkg 'Scripts/Write-CardText.ps1')
Copy-Item (Join-Path $pkgRoot 'Scripts/Resolve-HubLink.ps1') (Join-Path $u8Pkg 'Scripts/Resolve-HubLink.ps1')
Copy-Item (Join-Path $pkgRoot 'Scripts/Initialize-CliFallbacks.ps1') (Join-Path $u8Pkg 'Scripts/Initialize-CliFallbacks.ps1')
$u8Enc = New-Object System.Text.UTF8Encoding($false)
$u8Marker = "configurable $([char]0x2014) caf$([char]0x00E9)"
$u8Src = @('<!--', 'ONE LINE SUMMARY', "A summary $([char]0x2014) for the trigger.", '-->', '', '# Guide', '', $u8Marker) -join "`n"
[System.IO.File]::WriteAllText((Join-Path $u8Pkg 'AGENTS.md'), $u8Src + "`n", $u8Enc)
$u8Skill = Join-Path $u8Home '.claude/skills/toolkit-ado/SKILL.md'
try {
    $null = & pwsh -NoProfile -File (Join-Path $u8Pkg 'Scripts/Update-AgentDocs.ps1') -UserHome $u8Home 2>&1
    Assert-True "Clause 6e: a non-ASCII source generates the skill" (Test-Path $u8Skill)
    if (Test-Path $u8Skill) {
        $u8Bytes = [System.IO.File]::ReadAllBytes($u8Skill)
        $u8Text = $u8Enc.GetString($u8Bytes)
        Assert-True "Clause 6e: the bytes decode as UTF-8 to the source's text, em dash and accent intact" ($u8Text.Contains($u8Marker))
        Assert-True "Clause 6e: no mojibake, and the summary's em dash survives in the frontmatter" (-not $u8Text.Contains([string][char]0x00E2) -and $u8Text.Contains("description: A summary $([char]0x2014) for the trigger."))
        Assert-True "Clause 6e: written without a BOM and with LF only" (-not ($u8Bytes.Length -ge 3 -and $u8Bytes[0] -eq 0xEF) -and -not $u8Text.Contains("`r"))
    }
    $null = & pwsh -NoProfile -File (Join-Path $u8Pkg 'Scripts/Update-AgentDocs.ps1') -Check -UserHome $u8Home 2>&1
    Assert-True "Clause 6e: -Check on the result exits 0 (exit $LASTEXITCODE)" ($LASTEXITCODE -eq 0)
}
catch {
    Assert-True 'the cases ran to the end without a terminating error' $false $_.Exception.Message
}
finally { Remove-Item $u8Scratch -Recurse -Force -ErrorAction SilentlyContinue }
$genSrc = [System.IO.File]::ReadAllText($genScript)
Assert-True "Clause 6e: the generator reads its source with an explicit UTF-8 reader" `
    ($genSrc -match 'ReadAllText\(\$sourcePath, \[System\.Text\.Encoding\]::UTF8\)' -and $genSrc -notmatch 'Get-Content\s+\$sourcePath')

# -- Clause 8: the README's logo matches its source -----------------------------
Write-ClauseProgress 'Clause 8'
# The mark lives in docs/logo.txt and is inlined into the README as a fenced
# block. Two copies drift: the README carried an older version for a day after
# the art was redrawn, and nothing noticed.
$logoPath = Join-Path $pkgRoot 'docs/logo.txt'
$readmePath2 = Join-Path $pkgRoot 'README.md'
if ((Test-Path $logoPath) -and (Test-Path $readmePath2)) {
    $logo = (Get-Content $logoPath -Raw) -replace "`r`n", "`n"
    $readme = (Get-Content $readmePath2 -Raw) -replace "`r`n", "`n"
    Assert-True "Clause 8: README logo matches docs/logo.txt" ($readme.Contains($logo.TrimEnd("`n"))) `
        'the README has an older copy of the mark -- re-inline it from docs/logo.txt'
}

# -- Clause 7: shipped docs do not link outside the package ---------------------
Write-ClauseProgress 'Clause 7'
# A relative link that resolved in the repo something was carved from arrives
# broken. That is not hypothetical: GetPRComments writes a link to an agentic
# prompt into every card it touches, and for a while that folder had not come
# across. A link in a shipped document is a promise the package has to keep.
$mdFiles = @()
$mdFiles += @(Get-ChildItem $pkgRoot -Filter '*.md' -File -ErrorAction SilentlyContinue)
foreach ($d in @('agentic', 'templates', 'docs', '.claude')) {
    $dir = Join-Path $pkgRoot $d
    if (Test-Path $dir) {
        $mdFiles += @(Get-ChildItem $dir -Filter '*.md' -Recurse -File -ErrorAction SilentlyContinue | Select-ScannableFile)
    }
}

$brokenLinks = @()
foreach ($f in $mdFiles) {
    $text = Get-Content $f.FullName -Raw -ErrorAction SilentlyContinue
    if (-not $text) { continue }
    foreach ($m in [regex]::Matches($text, '\]\(([^)#:]+\.md[^)]*)\)')) {
        $target = $m.Groups[1].Value.Split('#')[0].Trim()
        if ($target -match '^(https?|mailto):') { continue }
        $resolved = Join-Path (Split-Path $f.FullName -Parent) $target
        if (-not (Test-Path $resolved)) {
            $brokenLinks += "$($f.Name) -> $target"
        }
    }
}
Assert-True "Clause 7: relative links in shipped docs resolve" ($brokenLinks.Count -eq 0) `
    (($brokenLinks | Select-Object -First 4) -join '; ')

# ── Clause 10: no `$script:` read inside a global function (RATCHET, baseline 0) ──
# AGENTS.md, "A `function global:` in utilities.psm1 cannot read module state
# through a `$script:` name": reached from a script the module launched, the
# name binds to THAT script's scope and the answer is $null -- a wrong answer,
# not an error. The audit moved every such read into the one
# container, $script:ModuleState, read through a closure (`$s.<Key>`). This
# clause is what keeps it there: an AST walk over every `function global:`
# body and every `Set-Item function:global:` closure, counting variable
# expressions in the script scope. A grep cannot do this -- it cannot tell a
# read in the module body (correct) from one inside a function (the trap).
# A line that is genuinely fine takes a `scope-ok:` comment.
$ScopeReadBaseline = 0
$moduleFile = Join-Path $pkgRoot 'utilities.psm1'
$scopeTokens = $null; $scopeErrors = $null
$scopeAst = [System.Management.Automation.Language.Parser]::ParseFile($moduleFile, [ref]$scopeTokens, [ref]$scopeErrors)
$moduleLines = Get-Content $moduleFile
$isScriptRead = { param($n) $n -is [System.Management.Automation.Language.VariableExpressionAst] -and $n.VariablePath.IsScript }
$scopeBodies = @()
$scopeBodies += $scopeAst.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -like 'global:*' }, $true) |
    ForEach-Object { @{ Name = $_.Name; Node = $_.Body } }
$scopeBodies += $scopeAst.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -eq 'Set-Item' -and $n.CommandElements.Count -gt 1 -and $n.CommandElements[1].Extent.Text -like 'function:global:*' }, $true) |
    ForEach-Object { @{ Name = $_.CommandElements[1].Extent.Text; Node = $_ } }
$scopeOkLines = @($scopeTokens | Where-Object { $_.Kind -eq [System.Management.Automation.Language.TokenKind]::Comment -and $_.Text -match 'scope-ok:' } | ForEach-Object { $_.Extent.StartLineNumber })
$scopeHits = @()
foreach ($b in $scopeBodies) {
    foreach ($v in $b.Node.FindAll($isScriptRead, $true)) {
        if ($scopeOkLines -contains $v.Extent.StartLineNumber) { continue }
        $scopeHits += "$($b.Name):$($v.Extent.StartLineNumber) $($v.Extent.Text)"
    }
}
$scopeDetail = "found $($scopeHits.Count) in $($scopeBodies.Count) global bodies, baseline $ScopeReadBaseline"
if ($scopeHits.Count -gt $ScopeReadBaseline) {
    $scopeDetail = "$scopeDetail -- a global function reads module state through `$script:, which is `$null when a launched script reaches it. Put the value in `$script:ModuleState and close over it (`$s.<Key>`): " + (($scopeHits | Select-Object -First 5) -join '; ')
}
Assert-True "Clause 10: no `$script: read inside a global function body" ($scopeHits.Count -le $ScopeReadBaseline) $scopeDetail
Assert-True "Clause 10: the scan saw the global functions it is guarding" ($scopeBodies.Count -ge 40) "saw $($scopeBodies.Count)"

# ── Clause 10, widened: the same read in a function the module loads ───────────
# A function a script file defines is reached the same way a global one is: from
# a wrapper, so from a script the module launched, and there its `$script:` name
# is that script's. The files are the ones the module actually loads, read at
# run time: the package is copied to a scratch folder with every module flag on,
# imported in a child, and every function's ScriptBlock.File is taken. A static
# read of utilities.psm1's dot-sources would miss what a loaded script loads in
# turn, and the module command files. Every function in those files is walked,
# a nested one included. A read that only costs a re-read goes in the allow-list,
# which only shrinks, with its reason; a line that is fine takes a `# scope-ok:`
# comment, and those are counted against a ceiling.
$scopeReadAllow = @{
    'Get-Consts.ps1'           = @{ 'P20ConstsCache' = 'a cache of the parsed contract: an empty read costs one re-read of consts.json, and the answer is the same' }
    'Get-SettingsWorkflows.ps1' = @{ 'P20SettingsWorkflowsCache' = 'a cache of the parsed settings table: an empty read costs one re-read of its file, and the answer is the same' }
}
$scopeReadAllowCeiling = 2
$scopeOkCeiling = 0
$rtDir = Join-Path ([System.IO.Path]::GetTempPath()) "p20-loaded-$([guid]::NewGuid().ToString('N').Substring(0, 8))"
$loadedFiles = @()
try {
    New-Item -ItemType Directory -Path (Join-Path $rtDir 'hub') -Force | Out-Null
    foreach ($item in @('Prompt20Toolkit', 'Scripts', 'Config', 'utilities.psm1', 'config.default.json', 'consts.json')) {
        Copy-Item -LiteralPath (Join-Path $pkgRoot $item) -Destination $rtDir -Recurse
    }
    # Two imports, their files united. Team Agile loads only where the active Space
    # answers `agents`, which a GitHub address allows, so the second pass has one such
    # Space in the scratch hub, made the active one; the first has no Space at all.
    $rtSpace = [ordered]@{ slug = 'loadcheck'; name = 'Load check'; status = 'local'; org = 'https://github.com/example/loadcheck'; promptsFolder = 'loadcheck'; howIWork = 'agents' }
    New-Item -ItemType Directory -Path (Join-Path $rtDir 'hub/loadcheck') -Force | Out-Null
    $rtOut = @()
    foreach ($withSpace in @($false, $true)) {
        $rtLocal = [ordered]@{ promptsRoot = (Join-Path $rtDir 'hub'); features = [ordered]@{ growth = $true; communication = $true; organize = $true; solitaireAgile = $true; deck = $true; lounge = $true } }
        $hubJsonPath = Join-Path $rtDir 'hub/hub.json'
        if ($withSpace) {
            $rtLocal.activeSpace = 'loadcheck'
            [System.IO.File]::WriteAllText($hubJsonPath, ([ordered]@{ hub = 1; spaces = @($rtSpace) } | ConvertTo-Json -Depth 5))
        }
        elseif (Test-Path -LiteralPath $hubJsonPath) { Remove-Item -LiteralPath $hubJsonPath -Force }
        [System.IO.File]::WriteAllText((Join-Path $rtDir 'config.local.json'), ($rtLocal | ConvertTo-Json -Depth 5))
        $rtCmd = "Remove-Item Env:PROMPTS_ROOT, Env:P20_ACTIVE_SPACE -ErrorAction SilentlyContinue; `$env:PSModulePath = '$rtDir'; Import-Module '$rtDir/Prompt20Toolkit/Prompt20Toolkit.psd1' -Force 3>`$null; `$m = Get-Module utilities; & `$m { Get-ChildItem Function:\ | ForEach-Object { `$_.ScriptBlock.File } | Where-Object { `$_ } | Sort-Object -Unique | ForEach-Object { 'LOADED ' + `$_ } }"
        $rtOut += @(Invoke-P20TestHost -Command $rtCmd -NonInteractive | ForEach-Object { [string]$_ })
    }
    $rtRoot = (Resolve-Path -LiteralPath $rtDir).Path
    foreach ($line in $rtOut) {
        if ($line -notlike 'LOADED *') { continue }
        $full = $line.Substring(7).Trim()
        if (-not $full.StartsWith($rtRoot)) { continue }
        $rel = $full.Substring($rtRoot.Length).TrimStart('/', '\') -replace '\\', '/'
        # utilities.psm1's own functions are Clause 10's first walk, above
        if ($rel -eq 'utilities.psm1') { continue }
        if ($loadedFiles -notcontains $rel) { $loadedFiles += $rel }
    }
}
catch { Assert-True 'Clause 10: the cases ran to the end without a terminating error' $false $_.Exception.Message }
finally { Remove-Item -LiteralPath $rtDir -Recurse -Force -ErrorAction SilentlyContinue }

# One file's walk: every function in it, each read of a script-scope name, minus
# a `scope-ok:` comment on the line and an allow-listed name. Returns the hits, the
# function count, the markers seen and the allow-list entries that matched.
$scanScriptReads = {
    param([string]$File, [string]$Shown, [switch]$IgnoreVarAllow)
    $ft = $null; $fe = $null
    $fa = [System.Management.Automation.Language.Parser]::ParseFile($File, [ref]$ft, [ref]$fe)
    $fnodes = @($fa.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true))
    $okLines = @($ft | Where-Object { $_.Kind -eq [System.Management.Automation.Language.TokenKind]::Comment -and $_.Text -match 'scope-ok:' } | ForEach-Object { $_.Extent.StartLineNumber })
    $found = @(); $allowed = @(); $marked = 0
    foreach ($fn in $fnodes) {
        foreach ($v in $fn.Body.FindAll($isScriptRead, $true)) {
            # a read counts once, under the innermost function that holds it
            $inner = $v.Parent
            while ($inner -and $inner -isnot [System.Management.Automation.Language.FunctionDefinitionAst]) { $inner = $inner.Parent }
            if ($inner -ne $fn) { continue }
            if ($okLines -contains $v.Extent.StartLineNumber) { $marked++; continue }
            $leaf = Split-Path $File -Leaf
            $vn = $v.VariablePath.UserPath -replace '^(?i)script:', ''
            if (-not $IgnoreVarAllow -and $scopeReadAllow.ContainsKey($leaf) -and $scopeReadAllow[$leaf].ContainsKey($vn)) { $allowed += "$leaf/$vn"; continue }
            $found += "${Shown}:$($v.Extent.StartLineNumber) $($v.Extent.Text) in $($fn.Name)"
        }
    }
    return @{ Hits = $found; Functions = $fnodes.Count; Marked = $marked; Allowed = $allowed }
}
$dotHits = @(); $dotFns = 0; $dotMarked = 0; $dotAllowed = @()
foreach ($rel in $loadedFiles) {
    $r = & $scanScriptReads (Join-Path $pkgRoot $rel) $rel
    $dotHits += $r.Hits; $dotFns += $r.Functions; $dotMarked += $r.Marked; $dotAllowed += $r.Allowed
}
# The shape that is the trap: a constant assigned at a script's top level and read
# by a function of it. Run over a synthetic file, the walk must name file and line.
$fixDir = Join-Path ([System.IO.Path]::GetTempPath()) "p20-scoperead-$([guid]::NewGuid().ToString('N').Substring(0, 8))"
New-Item -ItemType Directory -Path $fixDir -Force | Out-Null
try {
    $fixFile = Join-Path $fixDir 'Write-Fixture.ps1'
    [System.IO.File]::WriteAllText($fixFile, (@(
        '$script:FixtureAttempts = 3',
        '$script:FixtureWaitMs = 50',
        'function Write-Fixture {',
        '    for ($i = 0; $i -lt $script:FixtureAttempts; $i++) {',
        '        Start-Sleep -Milliseconds $script:FixtureWaitMs',
        '    }',
        '}',
        'function Write-FixtureOk {',
        '    return $script:FixtureAttempts  # scope-ok: fixture',
        '}',
        'function Write-FixtureText {',
        '    return "$script:FixtureWaitMs scope-ok: in a string is not a marker"',
        '}') -join "`n"))
    $fix = & $scanScriptReads $fixFile 'Write-Fixture.ps1'
    Assert-True "Clause 10: the walk flags a constant read inside a function of a loaded script, naming file and line" (($fix.Hits.Count -eq 3) -and ($fix.Hits[0] -like 'Write-Fixture.ps1:4 *FixtureAttempts*') -and ($fix.Hits[1] -like 'Write-Fixture.ps1:5 *FixtureWaitMs*')) ($fix.Hits -join '; ')
    Assert-True "Clause 10: scope-ok: suppresses a read only as a comment, not as text inside a string" (($fix.Marked -eq 1) -and ($fix.Hits[2] -like 'Write-Fixture.ps1:12 *')) ($fix.Hits -join '; ')
}
catch { Assert-True 'Clause 10: the cases ran to the end without a terminating error' $false $_.Exception.Message }
finally { Remove-Item -LiteralPath $fixDir -Recurse -Force -ErrorAction SilentlyContinue }
# The stronger rule, asserted: every function of every Scripts/*.ps1 and Config/*.ps1.
# A file may read a script-scope name in a function only when it is on this per-file
# allow-list, with its reason. The list only shrinks (ceiling below), and an entry
# whose file has no read is stale.
$cacheReason = 'an empty read recomputes the same value'
$localReason = 'launched only, never dot-sourced; reads its own script scope'
$dotReason = 'dot-sourced and called only from the dot-sourcing script''s own top level; a call from a child script reads $script: empty. Convert to literal-returning functions before adding such a caller.'
$scopeFileAllow = [ordered]@{
    'Get-Consts.ps1'            = $cacheReason
    'Get-SettingsWorkflows.ps1' = $cacheReason
    'Resolve-CardName.ps1'      = $cacheReason
    'New-PromptFromWorkItem.ps1' = $localReason
    'Start-Web.ps1'             = $localReason
    'Start-Agent.ps1'           = $localReason
    'Send-TeamsMessage.ps1'     = $localReason
    'Get-PRComments.ps1'        = $localReason
    'Move-Design.ps1'           = $localReason
    'Test-Prerequisites.ps1'    = $localReason
    'Generate-Review.ps1'       = $localReason
    'Repair-CardLinks.ps1'      = $dotReason
    'Get-WorkItemRecord.ps1'    = $dotReason
}
$scopeFileAllowCeiling = 13
$localOnlyFiles = @($scopeFileAllow.Keys | Where-Object { $scopeFileAllow[$_] -eq $localReason })
$allHits = @(); $allFns = 0; $allSeen = @{}
$allFiles = @(Get-ChildItem -LiteralPath (Join-Path $pkgRoot 'Scripts') -Filter '*.ps1' -File) + @(Get-ChildItem -LiteralPath (Join-Path $pkgRoot 'Config') -Filter '*.ps1' -File)
foreach ($f in $allFiles) {
    $r = & $scanScriptReads $f.FullName "$(Split-Path (Split-Path $f.FullName -Parent) -Leaf)/$($f.Name)" -IgnoreVarAllow
    $allFns += $r.Functions
    if ($r.Hits.Count -gt 0) { $allSeen[$f.Name] = $true }
    if (-not $scopeFileAllow.Contains($f.Name)) { $allHits += $r.Hits }
}
$allDetail = "found $($allHits.Count) unlisted reads in $allFns functions of $($allFiles.Count) files"
if ($allHits.Count -gt 0) { $allDetail = "$allDetail -- " + (($allHits | Select-Object -First 8) -join '; ') }
Assert-True "Clause 10: no `$script: read inside a function of any Scripts or Config file outside the per-file allow-list" ($allHits.Count -eq 0) $allDetail
Assert-True "Clause 10: the all-files walk saw the functions it is guarding" (($allFns -ge 900) -and ($allFiles.Count -ge 140)) "saw $allFns functions in $($allFiles.Count) files"
$staleFile = @($scopeFileAllow.Keys | Where-Object { -not $allSeen.ContainsKey($_) })
Assert-True "Clause 10: the per-file allow-list only shrinks (ceiling $scopeFileAllowCeiling) and has no stale entry" (($scopeFileAllow.Count -le $scopeFileAllowCeiling) -and ($staleFile.Count -eq 0)) ("entries $($scopeFileAllow.Count), stale: " + ($staleFile -join ', '))
Assert-True "Clause 10: every allow-list entry states a reason" (@($scopeFileAllow.Values | Where-Object { -not $_ }).Count -eq 0) 'an entry has no reason'

# A launched-only file is never dot-sourced: its functions read its own script scope,
# which is the caller's once dot-sourced. Walk every dot-source in the package.
$findLaunchedDotSources = {
    param([string]$Text, [string]$Shown, [string[]]$Leaves)
    $dt = $null; $de = $null
    $da = [System.Management.Automation.Language.Parser]::ParseInput($Text, [ref]$dt, [ref]$de)
    $assigns = @($da.FindAll({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] -and $n.Left -is [System.Management.Automation.Language.VariableExpressionAst] }, $true))
    $out = @()
    foreach ($c in $da.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.InvocationOperator -eq [System.Management.Automation.Language.TokenKind]::Dot }, $true)) {
        if ($c.CommandElements.Count -eq 0) { continue }
        $arg = $c.CommandElements[0]
        # a dot-sourced script block is skipped: its own dot-sources are visited on their own
        if ($arg -is [System.Management.Automation.Language.ScriptBlockExpressionAst]) { continue }
        $texts = @($arg.Extent.Text)
        if ($arg -is [System.Management.Automation.Language.VariableExpressionAst]) {
            # a path held in a variable: match the right-hand side of every assignment to that name
            $texts = @($assigns | Where-Object { $_.Left.VariablePath.UserPath -ieq $arg.VariablePath.UserPath } | ForEach-Object { $_.Right.Extent.Text })
        }
        foreach ($leaf in $Leaves) {
            foreach ($t in $texts) {
                if ($t -match ('(?<=[/\\''"])' + [regex]::Escape($leaf) + '(?=[''"]|$)')) { $out += "${Shown}:$($c.Extent.StartLineNumber) dot-sources $leaf"; break }
            }
        }
    }
    return $out
}
$dotSrcHits = @()
$dotSrcFiles = @($allFiles) + @(Get-ChildItem -LiteralPath $pkgRoot -File | Where-Object { $_.Name -eq 'utilities.psm1' }) + @(Get-ChildItem -LiteralPath (Join-Path $pkgRoot 'Prompt20Toolkit') -File | Where-Object { $_.Extension -in '.ps1', '.psm1' })
foreach ($f in $dotSrcFiles) {
    $rel = $f.FullName.Substring($pkgRoot.ToString().TrimEnd('/', '\').Length).TrimStart('/', '\') -replace '\\', '/'
    $dotSrcHits += @(& $findLaunchedDotSources ([System.IO.File]::ReadAllText($f.FullName)) $rel $localOnlyFiles)
}
Assert-True "Clause 10: no file dot-sources a launched-only script" ($dotSrcHits.Count -eq 0) ($dotSrcHits -join '; ')
$fakeDot = @(& $findLaunchedDotSources ("function X {`n  . (Join-Path `$PSScriptRoot 'Start-Agent.ps1')`n}`n. (Join-Path `$PSScriptRoot 'Resolve-CardName.ps1')") 'Fake.ps1' $localOnlyFiles)
Assert-True "Clause 10: the dot-source guard names file and line for a launched-only script" (($fakeDot.Count -eq 1) -and ($fakeDot[0] -eq 'Fake.ps1:2 dot-sources Start-Agent.ps1')) ($fakeDot -join '; ')
$dotFixtures = @(
    @{ Name = 'a path held in a variable'; Text = "`$p = Join-Path `$PSScriptRoot 'Start-Agent.ps1'`n. `$p"; Want = 'Fake.ps1:2 dot-sources Start-Agent.ps1' }
    @{ Name = 'the launcher that runs it with the call operator'; Text = "`$agentScript = Join-Path `$PSScriptRoot 'Start-Agent.ps1'`n& `$agentScript -Reuse"; Want = '' }
    @{ Name = 'the launcher changed to dot-source it'; Text = "`$agentScript = Join-Path `$PSScriptRoot 'Start-Agent.ps1'`n. `$agentScript"; Want = 'Fake.ps1:2 dot-sources Start-Agent.ps1' }
    @{ Name = 'a variable that holds another file'; Text = "`$constsScript = Join-Path `$PSScriptRoot 'Get-Consts.ps1'`n. `$constsScript"; Want = '' }
    @{ Name = 'a similar name (Restart-Agent.ps1)'; Text = ". (Join-Path `$PSScriptRoot 'Restart-Agent.ps1')"; Want = '' }
    @{ Name = 'a dot-sourced script block'; Text = ". { . (Join-Path `$PSScriptRoot 'Start-Agent.ps1') }"; Want = 'Fake.ps1:1 dot-sources Start-Agent.ps1' }
)
foreach ($fx in $dotFixtures) {
    $got = @(& $findLaunchedDotSources $fx.Text 'Fake.ps1' $localOnlyFiles)
    Assert-True "Clause 10: the dot-source guard on $($fx.Name)" ((($got -join '; ') -eq $fx.Want)) "wanted '$($fx.Want)', got '$($got -join '; ')'"
}
Write-Host "  (info) every Scripts and Config function: $allFns functions in $($allFiles.Count) files; the loaded files: $($loadedFiles.Count) files, $dotFns functions, $($dotHits.Count) reads" -ForegroundColor DarkGray
$dotDetail = "found $($dotHits.Count) in $dotFns functions of $($loadedFiles.Count) loaded files"
if ($dotHits.Count -gt 0) {
    $dotDetail = "$dotDetail -- a function reached from a launched script reads a `$script: name in that script's scope, which is `$null. Return a literal from the function body, or close over a container (AGENTS.md): " + (($dotHits | Select-Object -First 8) -join '; ')
}
Assert-True "Clause 10: no `$script: read inside a function of a file the module loads" ($dotHits.Count -eq 0) $dotDetail
Assert-True "Clause 10: the walk saw every Scripts file that defines a module function, and the module command files" (($loadedFiles.Count -ge 24) -and (@($loadedFiles | Where-Object { $_ -like 'Config/*.commands.ps1' }).Count -ge @(Get-ChildItem -LiteralPath (Join-Path $pkgRoot 'Config') -Filter '*.commands.ps1' -File).Count) -and ($dotFns -ge 100)) "saw $dotFns functions in $($loadedFiles.Count) files"
$staleAllow = @()
foreach ($leaf in $scopeReadAllow.Keys) { foreach ($vn in $scopeReadAllow[$leaf].Keys) { if ($dotAllowed -notcontains "$leaf/$vn") { $staleAllow += "$leaf/$vn" } } }
$allowCount = ($scopeReadAllow.Values | ForEach-Object { $_.Count } | Measure-Object -Sum).Sum
Assert-True "Clause 10: the allow-list only shrinks (ceiling $scopeReadAllowCeiling) and has no stale entry" (($allowCount -le $scopeReadAllowCeiling) -and ($staleAllow.Count -eq 0)) ("entries $allowCount, stale: " + ($staleAllow -join ', '))
Assert-True "Clause 10: the scope-ok: comments in the loaded files stay at or under the ceiling ($scopeOkCeiling)" ($dotMarked -le $scopeOkCeiling) "found $dotMarked"

# -- Clauses 11 and 12: a suite cannot under-count in silence -----------
Write-ClauseProgress 'Clauses 11 and 12'
# A suite's count is the proof, so a suite that can finish short without saying
# so is a proof with a hole in it. Two shapes did exactly that: a
# top-level `try { cases } finally { summary }` with no catch, where a
# terminating error ends the try, drops every case below it and the summary
# prints a smaller N/N in green; and a call to an Assert- helper the file never
# defines, which prints CommandNotFound and is never counted. Both are AST
# walks over every Tests/Test-*.ps1, for the reason Clause 10 is: a grep
# cannot tell a top-level try from a helper's, or a call from a string.
#
# Clause 11: a TryStatementAst whose parent is the script's own block has a
# catch -- the convention is a catch that records the error as a named FAIL
# (docs/TESTING.md, "A suite ends with a catch").
# Clause 12: every command named Assert-* resolves to a function the file
# defines, or one defined in a file it dot-sources or imports by a path the
# AST spells in literals ((Join-Path $pkgRoot 'Scripts/X.ps1'),
# (Join-Path $scriptDir 'X.ps1')), read recursively. A path held in a
# variable cannot be followed; a call that only such a file could answer is
# reported, and the fix is to spell the path or define the helper.
#
# The runner is not a suite: Test-Toolkit.ps1 counts no cases of its own, and
# its top-level try restores the shell's environment around the run.
$SuiteShapeExempt = @('Test-Toolkit.ps1')
$testsDir = Join-Path $pkgRoot 'Tests'
$suiteFiles = @(Get-ChildItem $testsDir -Filter 'Test-*.ps1' -File | Where-Object { $SuiteShapeExempt -notcontains $_.Name } | Sort-Object Name)
$isTopTry = {
    param($n)
    $n -is [System.Management.Automation.Language.TryStatementAst] -and
    $n.Parent -is [System.Management.Automation.Language.NamedBlockAst] -and
    $n.Parent.Parent -is [System.Management.Automation.Language.ScriptBlockAst] -and
    $null -eq $n.Parent.Parent.Parent
}
# Every function name a file defines, plus those of the files it dot-sources or
# imports by a literal path, followed recursively. $Seen stops a cycle.
$getHelperNames = $null
$getHelperNames = {
    param([string]$Path, [hashtable]$Seen)
    $names = @()
    if ($Seen.ContainsKey($Path)) { return $names }
    $Seen[$Path] = $true
    $tk = $null; $pe = $null
    $fileAst = [System.Management.Automation.Language.Parser]::ParseFile($Path, [ref]$tk, [ref]$pe)
    $names += @($fileAst.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true) |
        ForEach-Object { $_.Name -replace '^(global|script|local):', '' })
    $loads = @($fileAst.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and ($n.InvocationOperator -eq 'Dot' -or $n.GetCommandName() -eq 'Import-Module') }, $true))
    foreach ($load in $loads) {
        $elements = @($load.CommandElements)
        if ($load.InvocationOperator -ne 'Dot') { $elements = @($elements | Select-Object -Skip 1) }
        foreach ($el in $elements) {
            $parts = @($el.FindAll({ param($n) $n -is [System.Management.Automation.Language.StringConstantExpressionAst] -and $n.StringConstantType -ne 'BareWord' }, $true) | ForEach-Object { $_.Value })
            if ($parts.Count -eq 0) { continue }
            $rel = $parts -join '/'
            foreach ($base in @((Split-Path -Parent $Path), $pkgRoot)) {
                $candidate = Join-Path $base $rel
                if ((Test-Path $candidate -PathType Leaf) -and ($candidate -match '\.ps(m)?1$')) {
                    $names += & $getHelperNames ((Resolve-Path $candidate).Path) $Seen
                    break
                }
            }
        }
    }
    return $names
}
$catchlessTries = @()
$unresolvedAsserts = @()
foreach ($sf in $suiteFiles) {
    $tk = $null; $pe = $null
    $sAst = [System.Management.Automation.Language.Parser]::ParseFile($sf.FullName, [ref]$tk, [ref]$pe)
    foreach ($try in $sAst.FindAll($isTopTry, $false)) {
        if ($try.CatchClauses.Count -eq 0) { $catchlessTries += "Tests/$($sf.Name):$($try.Extent.StartLineNumber)" }
    }
    $defined = @(& $getHelperNames $sf.FullName @{})
    $calls = @($sAst.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and "$($n.GetCommandName())" -like 'Assert-*' }, $true))
    foreach ($call in $calls) {
        if ($defined -notcontains $call.GetCommandName()) {
            $unresolvedAsserts += "Tests/$($sf.Name):$($call.Extent.StartLineNumber) $($call.GetCommandName())"
        }
    }
}
$tryDetail = "read $($suiteFiles.Count) suites"
if ($catchlessTries.Count -gt 0) {
    $tryDetail = "$tryDetail -- a top-level try with no catch drops every case below a terminating error and the count shrinks in green. End it with catch { Assert-True 'the cases ran to the end without a terminating error' `$false `$_.Exception.Message }: " + (($catchlessTries | Select-Object -First 6) -join '; ')
}
Assert-True "Clause 11: every suite's top-level try ends with a catch" (($catchlessTries.Count -eq 0) -and ($suiteFiles.Count -ge 30)) $tryDetail
$assertDetail = "read $($suiteFiles.Count) suites"
if ($unresolvedAsserts.Count -gt 0) {
    $assertDetail = "$assertDetail -- an Assert- call the file neither defines nor loads by a literal path prints CommandNotFound and is never counted: " + (($unresolvedAsserts | Select-Object -First 6) -join '; ')
}
Assert-True "Clause 12: every Assert- call in a suite resolves to a helper it defines or loads" (($unresolvedAsserts.Count -eq 0) -and ($suiteFiles.Count -ge 30)) $assertDetail

# -- Clause 17: a suite ends with its own verdict -----------------------------
Write-ClauseProgress 'Clause 17'
# A suite's exit code is its verdict. One that ends without an `exit` hands its
# caller the code of the last child process it ran, so a green run can report 1
# (a pwsh -Command wrapper, the PowerShell tool) and a red one 0. The last
# top-level statement of every Tests/Test-*.ps1 (the runner aside) is an `exit`.
# Two shapes are correct: `exit 0`, which needs an earlier `exit` with a non-zero
# verdict somewhere in the file, and an `exit <expression>` that carries the
# verdict itself (`exit $script:failed`). Anything else is reported by file.
$noVerdict = @()
foreach ($sf in $suiteFiles) {
    $tk = $null; $pe = $null
    $vAst = [System.Management.Automation.Language.Parser]::ParseFile($sf.FullName, [ref]$tk, [ref]$pe)
    $vStatements = @($vAst.EndBlock.Statements)
    $vLast = if ($vStatements.Count -gt 0) { $vStatements[-1] } else { $null }
    $vOk = $false
    if ($null -ne $vLast -and $vLast.Extent.Text -match '^exit\b') {
        $vArg = ($vLast.Extent.Text -replace '^exit\b', '').Trim()
        if ($vArg -eq '0') {
            $vOk = @($vAst.FindAll({ param($n) $n.Extent.Text -match '^exit\s+[1-9]' }, $true)).Count -gt 0
        }
        else {
            $vOk = $vArg.Length -gt 0
        }
    }
    if (-not $vOk) { $noVerdict += "Tests/$($sf.Name)" }
}
$verdictDetail = "read $($suiteFiles.Count) suites"
if ($noVerdict.Count -gt 0) {
    $verdictDetail = "$verdictDetail -- a suite that does not end with an exit hands its caller the last child process's code. End it with ``if (`$script:failed -gt 0) { exit 1 }`` then ``exit 0``: " + ($noVerdict -join '; ')
}
Assert-True "Clause 17: every suite ends with its own exit verdict" (($noVerdict.Count -eq 0) -and ($suiteFiles.Count -ge 30)) $verdictDetail

# -- Clause 13: no work-marker comment ships ------------------------------
Write-ClauseProgress 'Clause 13'
# A seam the code leaves open is a roadmap row in docs/KNOWN-GAPS.md, not a
# comment in the source: a stranger reading the tree should find what is
# unfinished in one place, with what they see when they hit it. The four marker
# words are matched at a word boundary and case-sensitively, so a token that
# merely contains one (an XXXL spacing name, a \uXXXX escape) is not a hit and
# a lowercase prose "todo" is not either. The words are assembled from halves
# here so this file does not match its own sweep.
#
# The file set is every shipped source file of the three halves -- the CLI,
# web/src and web/tests, agent/ -- and Tests/ (fixtures excepted, for the usual
# reason: a fixture is meant to look like real input). It is wider than
# Get-RuntimeFiles on purpose: a marker in a suite is as visible to a reader as
# one in a script.
#
# What this clause does NOT hold is commented-out code. That was swept once by
# hand and no heuristic that reads a comment line can hold it: a line
# of prose ending in a semicolon, a usage example in a header comment and a
# `Verb -Param` sentence all parse as code, and the one sweep found ~30 such
# lines and no dead code. A check with a standing allow-list of those is noise;
# review holds that rule (docs/CONTRIBUTING.md).
$markerWords   = @(('TO' + 'DO'), ('FIX' + 'ME'), ('HA' + 'CK'), ('XX' + 'X'))
$markerPattern = '\b(' + ($markerWords -join '|') + ')\b'
$markerFiles = @()
$markerRoot = Get-ChildItem (Join-Path $pkgRoot '*.psm1') -File -ErrorAction SilentlyContinue
if ($markerRoot) { $markerFiles += $markerRoot }
foreach ($spec in @(
    @{ Dir = 'Scripts';         Include = @('*.ps1', '*.psm1', '*.psd1') }
    @{ Dir = 'Prompt20Toolkit'; Include = @('*.ps1', '*.psm1', '*.psd1') }
    @{ Dir = 'Tests';           Include = @('*.ps1', '*.psm1', '*.py', '*.mjs', '*.js') }
    @{ Dir = 'agent';           Include = @('*.py', '*.ps1') }
    @{ Dir = 'web/src';         Include = @('*.ts', '*.tsx', '*.mjs', '*.js') }
    @{ Dir = 'web/tests';       Include = @('*.ts', '*.tsx', '*.mjs', '*.js') }
)) {
    $dir = Join-Path $pkgRoot $spec.Dir
    if (Test-Path $dir) {
        $markerFiles += Get-ChildItem $dir -Include $spec.Include -Recurse -File -ErrorAction SilentlyContinue
    }
}
$markerFiles = @($markerFiles | Where-Object { $_.FullName -notmatch '[\\/]Tests[\\/]fixtures[\\/]' } | Select-ScannableFile)
$markerHits = @()
foreach ($f in $markerFiles) {
    $lineNo = 0
    foreach ($line in [System.IO.File]::ReadAllLines($f.FullName)) {
        $lineNo++
        $m = [regex]::Match($line, $markerPattern)
        if ($m.Success) { $markerHits += "$(Get-RelPath $f):$lineNo  $($m.Value)" }
    }
}
$markerDetail = "read $($markerFiles.Count) files"
if ($markerHits.Count -gt 0) {
    $markerDetail = "a seam is a row in docs/KNOWN-GAPS.md, not a comment: " + ($markerHits -join '; ')
}
Assert-True "Clause 13: no work-marker comment in shipped source" (($markerHits.Count -eq 0) -and ($markerFiles.Count -ge 400)) $markerDetail
Assert-True "Clause 13: the marker pattern matches a word, case-sensitively, and nothing it merely sits inside" (
    ([regex]::IsMatch(('// ' + $markerWords[0] + ': later'), $markerPattern)) -and
    (-not [regex]::IsMatch('tokens.spacingHorizontal' + $markerWords[3] + 'L', $markerPattern)) -and
    (-not [regex]::IsMatch('\u' + $markerWords[3] + 'X', $markerPattern)) -and
    (-not [regex]::IsMatch($markerWords[1].ToLower(), $markerPattern))) ''

# -- Clause 14: no comment carries what a public tree cannot ship -----------
Write-ClauseProgress 'Clause 14'
# A comment is read by whoever opens the file, so it is written for a stranger:
# no date, no person's name, no agent's name, no tracker number as the subject of
# a sentence, no pointer into a private archive, no private repository, no machine
# path, and no nickname for a host ("Windows" and "macOS" say what is meant,
# or the sentence goes). The rule is held on
# COMMENTS only: a string, a fixture and a test's data may name anything.
#
# What counts as a comment is per language, and exact where the language gives a
# parser: PowerShell comes from the parser's own tokens (a here-string is not a
# comment), Python docstrings are the strings that open a block, and the rest is
# read line by line with string literals blanked first. A trailing comment is a
# comment too.
#
# Two kinds of reference are allowed to stay where a rewrite drops them cleanly:
# on a comment that fills its whole line, a closed parenthetical made only of
# tracker numbers or archive citations may stay. Everything else is flat.
#
# The words are assembled from halves so this file does not match its own sweep.
# Scope: every shipped source file of the three halves plus the root files, minus
# the documents (docs/, spec/, design/), the data
# (samples/, templates/, any fixtures/ folder),
# and the vendored or generated folders of Tests/ScanExclusions.ps1.
$cpPatterns = @(
    @{ Name = 'date'; Rx = '(?<!\d)20\d\d-\d\d-\d\d(?!\d)' }
    @{ Name = 'tracker number'; Rx = '(?<![\w&#/=:"''-])#[1-9]\d{0,3}(?![\w-])'
       ItemRx = '^(?:(?:[Ii]ssues?|[Rr]efs|[Ss]ee|[Cc]loses)\s+)?#[1-9]\d{0,3}(?!\w)(?:\s*:\s*.*|\s+\S+(?:\s+\S+){0,2})?$|^(?:D-)?[A-Z][A-Za-z]*\d+[a-z]?\s+#[1-9]\d{0,3}$' }
    @{ Name = 'person';  Rx = ('\b[Jj]o' + 'hn\b|\bWeb' + 'ster\b|\bjo' + 'hndemo\b') }
    @{ Name = 'agent';   Rx = ('\b(?:Fa' + 'ble|Op' + 'us|Son' + 'net|Hai' + 'ku)\b') }
    @{ Name = 'host';    Rx = ('(?i:\b(?:the|this|that|our|windows))\s+(?:PC|Mac)\b|\b5\.1-only (?:PC|Mac)\b|\b(?:PC|Mac)''s\b|\bMac Fa' + 'ble\b|\bPC (?:team|crew|walk)\b') }
    @{ Name = 'archive pointer'; Rx = ('fixed-' + 'issues|\bissues?:\s+[a-z0-9]+(?:-[a-z0-9]+)+|\b(?:bug|improve|feature|enhancement)(?:-[a-z0-9]+){3,}')
       ItemRx = ('^issues?:\s+[a-z0-9][a-z0-9-]+(?:\.prompt\.md)?$') }
    @{ Name = 'private repository'; Rx = ('(?i)\bcss-was' + 'teland[\w-]*|\bdeck-' + 'qa\b|Repos/pro' + 'mpts\b|johnfr' + 'og76') }
    @{ Name = 'machine path'; Rx = '(?i)\b[a-z]:(?:\\\\|\\|/)+Users(?:\\\\|\\|/)+(?!runneradmin\b|RUNNER~1\b|<|\.\.\.|you\b|\*)[^\\/\s''"`]+|/Users/[a-z][^/\s''"`]*/|/home/[a-z][^/\s''"`]*/' }  # export:example
)
$cpParenRx = [regex]'\([^()]*\)'
$cpStringRx = [regex]'"(?:\\.|[^"\\])*"|''(?:\\.|[^''\\])*''|`(?:\\.|[^`\\])*`'
$cpBlankEval = [System.Text.RegularExpressions.MatchEvaluator] { param($m) 'x' * $m.Length }
$cpDataPath = '^(samples|templates|design|docs|spec)/|(^|/)(fixtures|__fixtures__)/|^\.claude/'
$cpSkipFiles = @()
$cpKinds = @{
    '.ps1' = 'ps'; '.psm1' = 'ps'; '.psd1' = 'ps'
    '.py' = 'py'
    '.ts' = 'c'; '.tsx' = 'c'; '.js' = 'c'; '.jsx' = 'c'; '.mjs' = 'c'; '.cjs' = 'c'; '.css' = 'c'; '.jsonc' = 'c'
    '.yml' = 'hash'; '.yaml' = 'hash'; '.toml' = 'hash'; '.sh' = 'hash'; '.txt' = 'hash'; '.template' = 'hash'; '.example' = 'hash'
    '.gitignore' = 'hash'; '.dockerignore' = 'hash'; '.prettierignore' = 'hash'; '.gitattributes' = 'hash'
    '.html' = 'xml'; '.svg' = 'xml'
    '.json' = 'json'
}

function New-CpComment {
    param([int]$Line, [string]$Text, [bool]$Whole)
    return [pscustomobject]@{ Line = $Line; Text = $Text; Whole = $Whole }
}

function Get-CpHashComments {
    # '#' comments of a YAML, TOML or shell file, ignoring a '#' inside quotes.
    param([string[]]$Lines)
    for ($i = 0; $i -lt $Lines.Count; $i++) {
        $l = $Lines[$i]
        if ($l.TrimStart().StartsWith('#')) { New-CpComment ($i + 1) $l $true; continue }
        $masked = $cpStringRx.Replace($l, $cpBlankEval)
        $m = [regex]::Match($masked, '\s#(\s|$)')
        if ($m.Success) { New-CpComment ($i + 1) $l.Substring($m.Index) $false }
    }
}

function Get-CpCComments {
    # '//' and '/* */' comments of a TypeScript, JavaScript or CSS file.
    param([string[]]$Lines)
    $block = $false
    for ($i = 0; $i -lt $Lines.Count; $i++) {
        $l = $Lines[$i]
        $t = $l.Trim()
        if ($block) {
            New-CpComment ($i + 1) $l $true
            if ($t.Contains('*/')) { $block = $false }
            continue
        }
        if ($t.StartsWith('//') -or $t.StartsWith('*')) { New-CpComment ($i + 1) $l $true; continue }
        if ($t.StartsWith('/*') -or $t.StartsWith('{/*')) {
            New-CpComment ($i + 1) $l $true
            if (-not $t.Contains('*/')) { $block = $true }
            continue
        }
        $masked = $cpStringRx.Replace($l, $cpBlankEval)
        $m = [regex]::Match($masked, '(?<![:\w/])//(?!/)|/\*')
        if ($m.Success) {
            New-CpComment ($i + 1) $l.Substring($m.Index) $false
            if ($m.Value -eq '/*' -and -not $masked.Substring($m.Index).Contains('*/')) { $block = $true }
        }
    }
}

function Get-CpXmlComments {
    # '<!-- ... -->' in an HTML or SVG file, one entry per line it covers.
    param([string[]]$Lines)
    $open = $false
    for ($i = 0; $i -lt $Lines.Count; $i++) {
        $l = $Lines[$i]
        if ($open -or $l.Contains('<!--')) {
            New-CpComment ($i + 1) $l $true
            $from = 0
            if (-not $open) { $from = $l.IndexOf('<!--') + 4 }
            $open = -not $l.Substring($from).Contains('-->')
        }
    }
}

function Get-CpPyComments {
    # '#' comments and docstrings (a triple-quoted string that opens a block or
    # the file). A triple-quoted string used as a value is data, not a comment.
    param([string[]]$Lines)
    $dq = '"' * 3
    $sq = "'" * 3
    $openRx = [regex]('^[rRuUbBfF]{0,2}(' + $dq + '|' + $sq + ')')
    $inString = ''
    $isDoc = $false
    $prev = ''
    for ($i = 0; $i -lt $Lines.Count; $i++) {
        $l = $Lines[$i]
        $t = $l.Trim()
        if ($inString) {
            if ($isDoc) { New-CpComment ($i + 1) $l $true }
            if ($l.Contains($inString)) { $inString = ''; $isDoc = $false; $prev = $t }
            continue
        }
        if ($t.StartsWith('#')) { New-CpComment ($i + 1) $l $true; continue }
        $open = $openRx.Match($t)
        if ($open.Success) {
            $q = $open.Groups[1].Value
            $doc = ($prev -eq '') -or $prev.EndsWith(':') -or $prev.StartsWith('#') -or $prev.EndsWith($q)
            $closed = $t.Substring($open.Length).Contains($q)
            if ($doc) { New-CpComment ($i + 1) $l $true }
            if (-not $closed) { $inString = $q; $isDoc = $doc }
            $prev = $t
            continue
        }
        # A line that opens a triple-quoted value: its text is data from the quotes on.
        $dqn = ([regex]::Matches($l, $dq)).Count
        $sqn = ([regex]::Matches($l, $sq)).Count
        if ($dqn -gt 0 -or $sqn -gt 0) {
            if ($dqn % 2 -eq 1) { $inString = $dq; $isDoc = $false }
            elseif ($sqn % 2 -eq 1) { $inString = $sq; $isDoc = $false }
            $prev = $t
            continue
        }
        $masked = $cpStringRx.Replace($l, $cpBlankEval)
        $m = [regex]::Match($masked, '\s#(\s|$)')
        if ($m.Success) { New-CpComment ($i + 1) $l.Substring($m.Index) $false }
        $prev = $t
    }
}

function Get-CpPsComments {
    # The parser's own comment tokens: exact, and a here-string is not one.
    param([string]$Path, [string[]]$Lines)
    $tokens = $null
    $errs = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($Path, [ref]$tokens, [ref]$errs)
    foreach ($tok in $tokens) {
        if ($tok.Kind -ne [System.Management.Automation.Language.TokenKind]::Comment) { continue }
        $startLine = $tok.Extent.StartLineNumber
        $col = $tok.Extent.StartColumnNumber
        $srcLine = $(if ($startLine -le $Lines.Count) { $Lines[$startLine - 1] } else { '' })
        $whole = ($col -le 1) -or ($srcLine.Substring(0, [Math]::Min($col - 1, $srcLine.Length)).Trim() -eq '')
        $n = 0
        foreach ($piece in ($tok.Extent.Text -split "\r?\n")) {
            New-CpComment ($startLine + $n) $piece ($whole -or $n -gt 0)
            $n++
        }
    }
}

function Get-CpJsonComments {
    # The '_' and '_comment' keys a JSON file uses to carry prose, at any depth.
    param([string]$Path)
    $raw = [System.IO.File]::ReadAllText($Path)
    if ($raw -notmatch '"_(comment)?"\s*:') { return }
    try { $doc = $raw | ConvertFrom-Json } catch { return }
    $stack = New-Object System.Collections.Stack
    $stack.Push(@{ Node = $doc; Path = '' })
    while ($stack.Count -gt 0) {
        $item = $stack.Pop()
        $node = $item.Node
        if ($node -is [System.Management.Automation.PSCustomObject]) {
            foreach ($p in $node.PSObject.Properties) {
                if (($p.Name -eq '_' -or $p.Name -eq '_comment') -and $p.Value -is [string]) {
                    New-CpComment 0 ("$($item.Path)$($p.Name): $($p.Value)") $false
                }
                elseif ($null -ne $p.Value -and -not ($p.Value -is [string])) {
                    $stack.Push(@{ Node = $p.Value; Path = "$($item.Path)$($p.Name)." })
                }
            }
        }
        elseif ($node -is [System.Array]) {
            foreach ($e in $node) { if ($null -ne $e -and -not ($e -is [string])) { $stack.Push(@{ Node = $e; Path = $item.Path }) } }
        }
    }
}

function Get-CpComments {
    param([string]$Path, [string]$Kind)
    $lines = [System.IO.File]::ReadAllLines($Path)
    switch ($Kind) {
        'ps'   { return @(Get-CpPsComments $Path $lines) }
        'py'   { return @(Get-CpPyComments $lines) }
        'c'    { return @(Get-CpCComments $lines) }
        'hash' { return @(Get-CpHashComments $lines) }
        'xml'  { return @(Get-CpXmlComments $lines) }
        'json' { return @(Get-CpJsonComments $Path) }
    }
    return @()
}

function Get-CpFindings {
    # The names of the patterns a comment line matches. On a comment that fills
    # its whole line, a parenthetical made only of tracker numbers or archive
    # citations is the export's to remove (its issue-ref and fixed-issue-citation
    # rules read the same shapes), so the group is set aside before matching.
    param([string]$Text, [bool]$Whole)
    $found = @()
    foreach ($p in $cpPatterns) {
        $t = $Text
        if ($Whole -and $p.ItemRx) {
            $rx = $p.Rx
            $itemRx = $p.ItemRx
            $t = $cpParenRx.Replace($t, [System.Text.RegularExpressions.MatchEvaluator] {
                    param($m)
                    foreach ($item in ($m.Value.Trim('(', ')') -split '[,;]')) {
                        $item = $item.Trim()
                        if (($item -cmatch $rx) -and ($item -cnotmatch $itemRx)) { return $m.Value }
                    }
                    return ''
                })
        }
        if ($t -cmatch $p.Rx) { $found += $p.Name }
    }
    return $found
}

function Get-CpFiles {
    # Every source file under the package, not descending into a vendored,
    # generated or document folder, and not through a junction.
    param([string]$Dir, [string]$Rel)
    foreach ($entry in [System.IO.Directory]::EnumerateFileSystemEntries($Dir)) {
        $name = [System.IO.Path]::GetFileName($entry)
        $childRel = $(if ($Rel) { "$Rel/$name" } else { $name })
        if ([System.IO.Directory]::Exists($entry)) {
            if ($script:ScanExcludedSegments -contains $name) { continue }
            if (([System.IO.File]::GetAttributes($entry) -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { continue }
            if (("$childRel/") -match $cpDataPath) { continue }
            Get-CpFiles $entry $childRel
        }
        else {
            if ($childRel -match $cpDataPath -or $cpSkipFiles -contains $childRel) { continue }
            $ext = [System.IO.Path]::GetExtension($name).ToLowerInvariant()
            $kind = $null
            if ($cpKinds.ContainsKey($ext)) { $kind = $cpKinds[$ext] }
            elseif ($name -eq 'Dockerfile') { $kind = 'hash' }
            if ($kind) { [pscustomobject]@{ Path = $entry; Rel = $childRel; Kind = $kind } }
        }
    }
}

$cpHits = @()
$cpFiles = @(Get-CpFiles $pkgRoot '')
foreach ($cf in $cpFiles) {
    foreach ($c in (Get-CpComments $cf.Path $cf.Kind)) {
        $kindsHit = @(Get-CpFindings $c.Text $c.Whole)
        if ($kindsHit.Count -gt 0) {
            $shown = $c.Text.Trim()
            if ($shown.Length -gt 90) { $shown = $shown.Substring(0, 90) + '...' }
            $at = $(if ($c.Line -gt 0) { "$($cf.Rel):$($c.Line)" } else { $cf.Rel })
            $cpHits += "$at [$($kindsHit -join ', ')] $shown"
        }
    }
}
$cpDetail = "read $($cpFiles.Count) files"
if ($cpHits.Count -gt 0) {
    $cpDetail = "$($cpHits.Count) comment(s) name what a public tree cannot ship -- say the rule without the date, the name or the number: " + (($cpHits | Select-Object -First 12) -join ' | ')
}
Assert-True "Clause 14: no comment names a date, a person, an agent, a host by its nickname, a tracker number, an archive pointer, a private repository or a machine path" (($cpHits.Count -eq 0) -and ($cpFiles.Count -ge 400)) $cpDetail

# The sweep's own cases: one comment per language that must be found, and the
# look-alikes that must not. A scan that finds nothing looks the same whether it
# is looking properly or not, so each language reads a real file written here.
$cpScratch = Join-Path ([System.IO.Path]::GetTempPath()) "p20-comment-scan-$([guid]::NewGuid().ToString('N'))"
try {
    New-Item -ItemType Directory -Path $cpScratch -Force | Out-Null
    $cpWho = 'Jo' + 'hn'
    $cpDay = '2026' + '-09-' + '16'
    $cpCases = @(
        @{ File = 'a.ps1'; Kind = 'ps'; Hit = $true; Why = 'a PowerShell line comment with a name and a date'; Body = "`$x = 1`r`n# $cpWho, $cpDay`r`n" }
        @{ File = 'b.ps1'; Kind = 'ps'; Hit = $true; Why = 'a PowerShell trailing comment with a date'; Body = "`$x = 1 # since $cpDay`r`n" }
        @{ File = 'c.ps1'; Kind = 'ps'; Hit = $true; Why = 'a PowerShell help block'; Body = "<#`r`n.SYNOPSIS`r`n    until $cpDay it did less`r`n#>`r`n" }
        @{ File = 'd.ps1'; Kind = 'ps'; Hit = $false; Why = 'a here-string is data, not a comment'; Body = "`$x = @'`r`n# $cpWho, $cpDay`r`n'@`r`n" }
        @{ File = 'e.py'; Kind = 'py'; Hit = $true; Why = 'a Python docstring with a name'; Body = "def f():`n    `"`"`"$cpWho said so.`"`"`"`n    return 1`n" }
        @{ File = 'f.py'; Kind = 'py'; Hit = $false; Why = 'a Python string value is data'; Body = "x = `"`"`"`n$cpWho $cpDay`n`"`"`"`ny = `"# $cpDay`"`n" }
        @{ File = 'g.ts'; Kind = 'c'; Hit = $true; Why = 'a TypeScript trailing comment with a tracker number'; Body = "const a = 1; // see #123 for why`n" }
        @{ File = 'h.ts'; Kind = 'c'; Hit = $false; Why = 'a // inside a string is not a comment'; Body = "const u = `"https://example.com/#123`"; const d = '$cpDay';`n" }
        @{ File = 'i.ts'; Kind = 'c'; Hit = $false; Why = 'a number inside a parenthetical on a whole-line comment is the export rule''s'; Body = "// the rule (#123) holds`n" }
        @{ File = 'j.yml'; Kind = 'hash'; Hit = $true; Why = 'a YAML comment with a host nickname'; Body = "a: 1  # run on the Mac`n" }
        @{ File = 'k.html'; Kind = 'xml'; Hit = $true; Why = 'an HTML comment with a name'; Body = "<p>x</p>`n<!-- by $cpWho -->`n" }
        @{ File = 'l.json'; Kind = 'json'; Hit = $true; Why = 'a JSON _comment key with a date'; Body = "{ `"_comment`": `"changed $cpDay`", `"a`": 1 }" }
        @{ File = 'm.json'; Kind = 'json'; Hit = $false; Why = 'a JSON value that is data is not a comment'; Body = "{ `"title`": `"$cpWho $cpDay`" }" }
    )
    foreach ($case in $cpCases) {
        $cpPath = Join-Path $cpScratch $case.File
        [System.IO.File]::WriteAllText($cpPath, $case.Body)
        $caseHits = 0
        foreach ($c in (Get-CpComments $cpPath $case.Kind)) {
            if (@(Get-CpFindings $c.Text $c.Whole).Count -gt 0) { $caseHits++ }
        }
        Assert-True "Clause 14: the sweep $(if ($case.Hit) { 'finds' } else { 'leaves alone' }) $($case.Why)" (($caseHits -gt 0) -eq $case.Hit) "hits: $caseHits"
    }
}
catch {
    Assert-True 'Clause 14: the sweep cases ran to the end without a terminating error' $false $_.Exception.Message
}
finally {
    Remove-Item -Path $cpScratch -Recurse -Force -ErrorAction SilentlyContinue
}

# -- Clause 15: a script calls gh or az through Invoke-P20TrackerRead ----------
Write-ClauseProgress 'Clause 15'
# AGENTS.md, "Traps worth knowing": under Windows PowerShell 5.1 a native call
# whose stderr is redirected (2>&1, 2>$null, *> $null) while the preference is
# 'Stop' throws on the first stderr line, before the exit code can be read, so a
# verb's own refusal is never printed. pwsh 7 reads the same line as text, so a
# run there is green either way. Scripts/Invoke-TrackerRead.ps1 is the one place
# that redirection is written; every other gh or az call goes through it.
#
# Read with the PowerShell tokenizer, not a grep: a comment or a string that
# NAMES such a call (help text, a hint) is not a call. The file set is the CLI's
# runtime code -- the root *.psm1, Scripts/ and Config/.
#
# The sweep covers git as well (D3J7): New-PullRequest.ps1 called it raw, and a
# caller holding 'Stop' stopped it outside a repository before it could say so.
#
# The allow-list is files that keep their own copy of the split, each with its
# reason. It only shrinks. A value is one of two shapes: a reason string (the
# whole file is allowed), or a hashtable @{ Reason = '...'; Lines = @(...) }, an
# entry-level allowance: only a raw call whose matched text (the sweep's regex
# match, trimmed, as printed after the line number) is in Lines is allowed, and
# any other raw call in that file is a hit, so a new one cannot arrive quietly
# beside a deliberate one. The files once marked 'D3J7 follow-up' are converted.
# Get-Standup.ps1 and Get-Triage.ps1 shared their raw copy out into
# Scripts/Ritual-Common.ps1 (Task3WGP), which reads through Invoke-P20TrackerRead
# like every other script, so neither needs an entry here any more.
$rawTrackerAllowed = @{
    'Scripts/Invoke-TrackerRead.ps1' = 'the one place the redirection is written'
    # git, deliberate: the hub sync prints git's own pull/push output as it arrives and reads the exit code itself
    'Scripts/Sync-Prompts.ps1'       = @{
        Reason = 'the hub sync passes git output through to the terminal'
        Lines  = @('git -c merge.directoryRenames=false pull --rebase 2>', 'git push 2>')
    }
}
# A call may run on over backtick continuations (` at a line's end), and the
# redirection then sits lines below the tool's name: the run is read across them.
$rawTrackerPattern = '(?<![\w$-])(gh|az|git)\s(?:[^|\r\n`]|`[^\r\n]|`\r?\n)*(2>|\*>)'
function Get-RawTrackerCalls {
    # Every match of the pattern that starts outside a comment and a string --
    # except inside an expandable string's own $(...), which is code, not text.
    # A naive token-skip treats a whole "...$(git x 2>$null)..." as one STRING
    # token and never looks inside it; the AST's SubExpressionAst nodes are
    # exactly those $(...) spans, wherever they sit (bare in code or nested in
    # a string), so a match inside one is read even though it is also inside
    # the string token that contains it.
    param([string]$Text, [string]$Pattern = $rawTrackerPattern)
    $tokens = $null; $parseErrors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseInput($Text, [ref]$tokens, [ref]$parseErrors)
    $skip = @($tokens | Where-Object {
            $_.Kind -eq 'Comment' -or $_ -is [System.Management.Automation.Language.StringToken]
        })
    $execRanges = @()
    if ($ast) {
        $execRanges = @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.SubExpressionAst] }, $true) |
            ForEach-Object { $_.Extent })
    }
    $found = @()
    foreach ($m in [regex]::Matches($Text, $Pattern)) {
        $inside = $false
        foreach ($t in $skip) {
            if ($m.Index -ge $t.Extent.StartOffset -and $m.Index -lt $t.Extent.EndOffset) {
                $inside = $true
                foreach ($e in $execRanges) {
                    if ($m.Index -ge $e.StartOffset -and $m.Index -lt $e.EndOffset) { $inside = $false; break }
                }
                break
            }
        }
        if ($inside) { continue }
        $lineNo = ([regex]::Matches($Text.Substring(0, $m.Index), "`n")).Count + 1
        $found += "${lineNo}: $(($m.Value -replace '`\r?\n\s*', ' ').Trim())"
    }
    return $found
}
$rawTrackerFiles = @()
$rawTrackerRoot = Get-ChildItem (Join-Path $pkgRoot '*.psm1') -File -ErrorAction SilentlyContinue
if ($rawTrackerRoot) { $rawTrackerFiles += $rawTrackerRoot }
foreach ($d in @('Scripts', 'Config')) {
    $dir = Join-Path $pkgRoot $d
    if (Test-Path $dir) { $rawTrackerFiles += Get-ChildItem $dir -Filter '*.ps1' -File -ErrorAction SilentlyContinue }
}
function Get-UnlistedRawTrackerCalls {
    # The calls a file's allow-list value does not cover. A reason string allows
    # the whole file; a hashtable allows only the calls whose matched text is in
    # its Lines. $null (no entry) allows nothing.
    param([string]$Text, $Allowance)
    if ($Allowance -is [string]) { return @() }
    $listed = @()
    if ($Allowance -is [hashtable]) { $listed = @($Allowance.Lines) }
    return @(Get-RawTrackerCalls $Text | Where-Object { $listed -notcontains ($_ -replace '^\d+:\s*', '') })
}
$rawTrackerHits = @()
foreach ($f in $rawTrackerFiles) {
    $rel = Get-RelPath $f
    $allowance = $null
    if ($rawTrackerAllowed.ContainsKey($rel)) { $allowance = $rawTrackerAllowed[$rel] }
    foreach ($hit in (Get-UnlistedRawTrackerCalls ([System.IO.File]::ReadAllText($f.FullName)) $allowance)) {
        $rawTrackerHits += "${rel}:$hit"
    }
}
$rawTrackerDetail = "read $($rawTrackerFiles.Count) files"
if ($rawTrackerHits.Count -gt 0) {
    $rawTrackerDetail = "call it as Invoke-P20TrackerRead 'gh' (or 'git') @(...) and read .Code/.Out/.Err (Scripts/Invoke-TrackerRead.ps1): " + ($rawTrackerHits -join '; ')
}
Assert-True "Clause 15: no gh, az or git call with a redirected stderr outside Invoke-TrackerRead.ps1" (($rawTrackerHits.Count -eq 0) -and ($rawTrackerFiles.Count -ge 80)) $rawTrackerDetail

# The sweep's own cases: what it must find, and what only names a call.
$rawTrackerCases = @(
    @{ Hit = $true;  Why = 'a raw call that drops stderr';             Body = '$x = gh api user -q .login 2>$null' }
    @{ Hit = $true;  Why = 'a raw call that keeps stderr as records';  Body = '$out = & gh @Arguments 2>&1' }
    @{ Hit = $true;  Why = 'a raw az call that silences every stream'; Body = 'az boards work-item update --id 1 *> $null' }
    @{ Hit = $true;  Why = 'a raw git call that drops stderr';         Body = '$top = & git rev-parse --show-toplevel 2>$null' }
    @{ Hit = $false; Why = 'a git call through the one helper';        Body = '$r = Invoke-P20TrackerRead ''git'' @(''rev-parse'', ''--show-toplevel'')' }
    @{ Hit = $false; Why = 'a call through the one helper';            Body = '$r = Invoke-P20TrackerRead ''gh'' @(''api'', ''user'')' }
    @{ Hit = $false; Why = 'a comment that names the trap';            Body = '# gh x 2>&1 throws under Stop on 5.1' }
    @{ Hit = $false; Why = 'a hint string that names a call';          Body = 'Write-Host "run: gh auth status 2>&1"' }
    @{ Hit = $false; Why = 'a variable that only ends in the name';    Body = '$gh 2>$null' }
    @{ Hit = $true;  Why = 'a raw call inside an expandable string''s $(...)'; Body = 'Write-Host "$(git rev-parse HEAD 2>$null)"' }
    @{ Hit = $true;  Why = 'a raw call continued over backticks, its redirection lines below'; Body = "`$r = az boards query ```n    --org `$org ```n    --output json 2>`$null | ConvertFrom-Json" }
    @{ Hit = $false; Why = 'a helper call continued over a backtick';  Body = "`$r = Invoke-P20TrackerRead 'az' ```n    @('boards', 'query')" }
)
foreach ($case in $rawTrackerCases) {
    $caseHits = @(Get-RawTrackerCalls $case.Body).Count
    Assert-True "Clause 15: the sweep $(if ($case.Hit) { 'finds' } else { 'leaves alone' }) $($case.Why)" (($caseHits -gt 0) -eq $case.Hit) "hits: $caseHits"
}

# An entry-level allowance covers its listed calls and nothing else in the file.
$entryBody = "git push 2>&1 | ForEach-Object { Write-Host `$_ }`n`$x = git rev-parse HEAD 2>`$null"
$entryAllow = @{ Reason = 'test'; Lines = @('git push 2>') }
$entryHits = @(Get-UnlistedRawTrackerCalls $entryBody $entryAllow)
Assert-True "Clause 15: an entry-level file reports the raw call its Lines do not list" (($entryHits.Count -eq 1) -and ($entryHits[0] -match 'rev-parse')) "hits: $($entryHits -join '; ')"
Assert-True "Clause 15: an entry-level file lets its listed call through" (@(Get-UnlistedRawTrackerCalls "git push 2>&1 | Out-Null" $entryAllow).Count -eq 0) 'the listed call was reported'
Assert-True "Clause 15: a whole-file reason string allows every raw call in the file" (@(Get-UnlistedRawTrackerCalls $entryBody 'reason').Count -eq 0) 'a string entry reported a call'
Assert-True "Clause 15: no allow-list entry is left marked D3J7 follow-up" (-not (($rawTrackerAllowed.Values | ForEach-Object { if ($_ -is [hashtable]) { $_.Reason } else { $_ } }) -match 'D3J7 follow-up')) 'a follow-up entry remains'

# -- Clause 22: a suite starts its children through Invoke-P20TestHost --------
# AGENTS.md, "Traps worth knowing": a suite's children start through
# Invoke-P20TestHost (Tests/Get-TestHost.ps1), in the host the suite runs in.
# A suite that types `& pwsh ... 2>&1` instead does two things wrong on Windows
# PowerShell 5.1: under 'Stop' the child's first stderr line is a terminating
# NativeCommandError, so the suite stops there; and the verbs it types run on
# PowerShell 7, so the 5.1 job proves the suite's own code and not the verbs.
# Read with Clause 15's reader, so a comment or a string naming such a call is
# not one.
#
# The allow-list is the suites not yet moved, each with what it costs. It only
# shrinks: no name outside the first list may join it, a name moved off it goes
# in $childPwshMoved and may not come back, and a listed suite with no raw call
# left is a stale entry. docs/TESTING.md and docs/KNOWN-GAPS.md state how many
# suites start every child in their own host, and the count is held to this list.
$childPwshPattern = '(?<![\w$-])pwsh\s(?:[^|\r\n`]|`[^\r\n]|`\r?\n)*(2>|\*>)'
$childPwshReason = 'starts pwsh by name: under the 5.1 job its verbs run on 7'
$childPwshAllowed = @{
    'Tests/Test-Agent.ps1'                  = $childPwshReason
    'Tests/Test-Archive.ps1'                = $childPwshReason
    'Tests/Test-Autoload.ps1'               = $childPwshReason
    'Tests/Test-BackfillStamps.ps1'         = $childPwshReason
    'Tests/Test-Billable.ps1'               = $childPwshReason
    'Tests/Test-CloseWorkItem.ps1'          = $childPwshReason
    'Tests/Test-Config.ps1'                 = $childPwshReason
    'Tests/Test-Cover.ps1'                  = $childPwshReason
    'Tests/Test-DocCounts.ps1'              = $childPwshReason
    'Tests/Test-EditItem.ps1'               = $childPwshReason
    'Tests/Test-Environment.ps1'            = $childPwshReason
    'Tests/Test-ExitCodes.ps1'              = $childPwshReason
    'Tests/Test-GitRoot.ps1'                = $childPwshReason
    'Tests/Test-HubJson.ps1'                = $childPwshReason
    'Tests/Test-Menu.ps1'                   = $childPwshReason
    'Tests/Test-ModuleCommands.ps1'         = $childPwshReason
    'Tests/Test-Move.ps1'                   = $childPwshReason
    'Tests/Test-NewMeeting.ps1'             = $childPwshReason
    'Tests/Test-Plan.ps1'                   = $childPwshReason
    'Tests/Test-Portability.ps1'            = $childPwshReason
    'Tests/Test-PublishPR.ps1'              = $childPwshReason
    'Tests/Test-Reminders.ps1'              = $childPwshReason
    'Tests/Test-Rituals.ps1'                = $childPwshReason
    'Tests/Test-SendTeams.ps1'              = $childPwshReason
    'Tests/Test-Setup.ps1'                  = $childPwshReason
    'Tests/Test-StandupRemind.ps1'          = $childPwshReason
    'Tests/Test-Start.ps1'                  = $childPwshReason
    'Tests/Test-StartWork.ps1'              = $childPwshReason
    'Tests/Test-Status.ps1'                 = $childPwshReason
    'Tests/Test-Sync.ps1'                   = $childPwshReason
    'Tests/Test-Tag.ps1'                    = $childPwshReason
    'Tests/Test-TestAll.ps1'                = $childPwshReason
    'Tests/Test-ThreadHash.ps1'             = $childPwshReason
    'Tests/Test-Update.ps1'                 = $childPwshReason
    'Tests/Test-Web.ps1'                    = $childPwshReason
    'Tests/Test-WorkReview.ps1'             = $childPwshReason
}
$childPwshFirstList = @('Tests/Test-Agent.ps1', 'Tests/Test-Archive.ps1', 'Tests/Test-Autoload.ps1', 'Tests/Test-BackfillStamps.ps1', 'Tests/Test-Billable.ps1', 'Tests/Test-CloseWorkItem.ps1', 'Tests/Test-Config.ps1', 'Tests/Test-Cover.ps1', 'Tests/Test-DocCounts.ps1', 'Tests/Test-EditItem.ps1', 'Tests/Test-Environment.ps1', 'Tests/Test-ExitCodes.ps1', 'Tests/Test-GitRoot.ps1', 'Tests/Test-HubJson.ps1', 'Tests/Test-Menu.ps1', 'Tests/Test-ModuleCommands.ps1', 'Tests/Test-Move.ps1', 'Tests/Test-NewMeeting.ps1', 'Tests/Test-Plan.ps1', 'Tests/Test-Portability.ps1', 'Tests/Test-PublishPR.ps1', 'Tests/Test-Reminders.ps1', 'Tests/Test-Rituals.ps1', 'Tests/Test-SendTeams.ps1', 'Tests/Test-Setup.ps1', 'Tests/Test-StandupRemind.ps1', 'Tests/Test-Start.ps1', 'Tests/Test-StartWork.ps1', 'Tests/Test-Status.ps1', 'Tests/Test-Sync.ps1', 'Tests/Test-Tag.ps1', 'Tests/Test-TestAll.ps1', 'Tests/Test-ThreadHash.ps1', 'Tests/Test-Update.ps1', 'Tests/Test-Web.ps1', 'Tests/Test-WorkReview.ps1')
$childPwshMoved = @('Tests/Test-HowWeWork.ps1', 'Tests/Test-Land.ps1')
$childPwshSuites = @(Get-ChildItem (Join-Path $pkgRoot 'Tests') -Filter 'Test-*.ps1' -File | Where-Object { $_.Name -ne 'Test-Toolkit.ps1' })
$childPwshHits = @()
$childPwshStale = @()
foreach ($f in $childPwshSuites) {
    $rel = Get-RelPath $f
    $calls = @(Get-RawTrackerCalls ([System.IO.File]::ReadAllText($f.FullName)) $childPwshPattern)
    if ($childPwshAllowed.ContainsKey($rel)) {
        if ($calls.Count -eq 0) { $childPwshStale += $rel }
    }
    else {
        foreach ($hit in $calls) { $childPwshHits += "${rel}:$hit" }
    }
}
$childPwshDetail = "read $($childPwshSuites.Count) suites"
if ($childPwshHits.Count -gt 0) {
    $childPwshDetail = "start the child with Invoke-P20TestHost -File/-Command (Tests/Get-TestHost.ps1): " + ($childPwshHits -join '; ')
}
Assert-True "Clause 22: no suite off the allow-list starts pwsh by name with its stderr redirected" (($childPwshHits.Count -eq 0) -and ($childPwshSuites.Count -ge 50)) $childPwshDetail
Assert-True "Clause 22: every suite on the allow-list still starts pwsh by name (a moved one leaves the list)" ($childPwshStale.Count -eq 0) ("stale: " + ($childPwshStale -join ', '))
$childPwshNew = @($childPwshAllowed.Keys | Where-Object { $childPwshFirstList -notcontains $_ })
Assert-True "Clause 22: the allow-list only shrinks: no name outside its first list" ($childPwshNew.Count -eq 0) ("added: " + ($childPwshNew -join ', '))
$childPwshBack = @($childPwshMoved | Where-Object { $childPwshAllowed.ContainsKey($_) })
Assert-True "Clause 22: a suite moved off the allow-list does not come back" ($childPwshBack.Count -eq 0) ("back: " + ($childPwshBack -join ', '))
$childPwshMovedRaw = @($childPwshMoved | Where-Object { @(Get-RawTrackerCalls ([System.IO.File]::ReadAllText((Join-Path $pkgRoot $_))) $childPwshPattern).Count -gt 0 })
Assert-True "Clause 22: a moved suite starts no pwsh by name" ($childPwshMovedRaw.Count -eq 0) ("raw again: " + ($childPwshMovedRaw -join ', '))
Assert-True "Clause 22: every entry gives what it costs" (@($childPwshAllowed.Values | Where-Object { $_ -ne $childPwshReason }).Count -eq 0) 'an entry carries another reason'

# The count the documents state: suites that start every child in their own host.
$childPwshInHost = $childPwshSuites.Count - $childPwshAllowed.Count
$childPwshSentence = "$childPwshInHost of $($childPwshSuites.Count) CLI suites start every child in the host they run in"
foreach ($doc in @('docs/TESTING.md', 'docs/KNOWN-GAPS.md')) {
    $docText = [System.IO.File]::ReadAllText((Join-Path $pkgRoot $doc))
    Assert-True "Clause 22: $doc says $childPwshSentence" ($docText.Contains($childPwshSentence)) "write: $childPwshSentence"
}

# The sweep's own cases.
$childPwshCases = @(
    @{ Hit = $true;  Why = 'a child started by name, stderr kept';       Body = '$out = & pwsh -NoProfile -File $runner 2>&1' }
    @{ Hit = $true;  Why = 'a child started by name, stderr dropped';    Body = '$null = & pwsh -NoProfile -Command $cmd 2>$null' }
    @{ Hit = $false; Why = 'a child through the one helper';             Body = '$out = Invoke-P20TestHost -File $runner -NonInteractive' }
    @{ Hit = $false; Why = 'a comment that names the trap';              Body = '# & pwsh -File x 2>&1 throws under Stop on 5.1' }
    @{ Hit = $false; Why = 'a string that names a call';                 Body = 'Write-Host "run: pwsh -File x 2>&1"' }
)
foreach ($case in $childPwshCases) {
    $caseHits = @(Get-RawTrackerCalls $case.Body $childPwshPattern).Count
    Assert-True "Clause 22: the sweep $(if ($case.Hit) { 'finds' } else { 'leaves alone' }) $($case.Why)" (($caseHits -gt 0) -eq $case.Hit) "hits: $caseHits"
}

# The verb that starts the runner is held to the same rule. TestToolkit typed
# in Windows PowerShell 5.1 has to run the suites in 5.1, so its wrapper starts
# the runner with Get-P20TestHost's answer and never with a host named in the
# source. Read as syntax, so a comment or a string that names a host is not a
# call.
$runnerVerbAst = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $pkgRoot 'utilities.psm1'), [ref]$null, [ref]$null)
$runnerVerbFn = @($runnerVerbAst.FindAll({ param($n) ($n -is [System.Management.Automation.Language.FunctionDefinitionAst]) -and ($n.Name -match '^(global:)?Test-P20Toolkit$') }, $true))
$runnerVerbNamed = @()
$runnerVerbAsks = 0
if ($runnerVerbFn.Count -eq 1) {
    foreach ($cmd in @($runnerVerbFn[0].Body.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true))) {
        $cmdName = [string]$cmd.GetCommandName()
        if ($cmdName -match '^(pwsh|powershell)(\.exe)?$') { $runnerVerbNamed += "$($cmd.Extent.StartLineNumber): $($cmd.Extent.Text)" }
        if ($cmdName -eq 'Get-P20TestHost') { $runnerVerbAsks++ }
    }
}
Assert-True "Clause 22: the TestToolkit wrapper names no host for the runner" (($runnerVerbFn.Count -eq 1) -and ($runnerVerbNamed.Count -eq 0)) ("start the runner with Get-P20TestHost's answer: " + ($runnerVerbNamed -join '; '))
Assert-True "Clause 22: the TestToolkit wrapper asks Get-P20TestHost which host it runs in" ($runnerVerbAsks -eq 1) "calls of Get-P20TestHost in the wrapper: $runnerVerbAsks"

# And typed: with a decoy named pwsh first on the PATH, the verb still starts
# the real runner, in the host that typed it. A wrapper that names pwsh runs
# the decoy instead and lists no suite.
$runnerVerbBase = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-runner-host-" + [guid]::NewGuid().ToString('N'))
try {
    New-Item -ItemType Directory -Force -Path $runnerVerbBase | Out-Null
    $runnerVerbEnc = New-Object System.Text.UTF8Encoding($false)
    if ($env:OS -eq 'Windows_NT') {
        [System.IO.File]::WriteAllText((Join-Path $runnerVerbBase 'pwsh.cmd'), "@echo off`r`necho DECOY-PWSH-RAN`r`n", $runnerVerbEnc)
    }
    else {
        $runnerVerbDecoy = Join-Path $runnerVerbBase 'pwsh'
        [System.IO.File]::WriteAllText($runnerVerbDecoy, "#!/bin/sh`necho DECOY-PWSH-RAN`n", $runnerVerbEnc)
        & chmod +x $runnerVerbDecoy
    }
    # A file, not -Command: a child PowerShell 7 handed an encoded command
    # answers in CLIXML, and its host lines would be drawn here as well.
    $runnerVerbChild = Join-Path $runnerVerbBase 'child.ps1'
    $runnerVerbBody = @'
param([string]$Pkg, [string]$Bin)
$env:PSModulePath = $Pkg
$env:PATH = $Bin + [System.IO.Path]::PathSeparator + $env:PATH
Import-Module (Join-Path (Join-Path $Pkg 'Prompt20Toolkit') 'Prompt20Toolkit.psd1') -Force -DisableNameChecking
Test-P20Toolkit -List
Write-Host ('RUNNER-VERB-RETURNED=' + $PSVersionTable.PSEdition)
'@
    [System.IO.File]::WriteAllText($runnerVerbChild, $runnerVerbBody, $runnerVerbEnc)
    $runnerVerbOut = (Invoke-P20TestHost -File $runnerVerbChild -Arguments @('-Pkg', $pkgRoot, '-Bin', $runnerVerbBase) -NonInteractive | ForEach-Object { [string]$_ }) -join "`n"
    Assert-True "Clause 22: TestToolkit, typed with a decoy pwsh first on the PATH, does not start the decoy" (($runnerVerbOut -notmatch 'DECOY-PWSH-RAN') -and ($runnerVerbOut -match ('RUNNER-VERB-RETURNED=' + $PSVersionTable.PSEdition))) $runnerVerbOut
    Assert-True "Clause 22: and it reaches the real runner, which lists the suites" ($runnerVerbOut -match '(?m)^\s*-Portability\s+\[ok\]') $runnerVerbOut
} catch {
    Assert-True 'Clause 22: the typed case ran to the end without a terminating error' $false $_.Exception.Message
} finally {
    Remove-Item -LiteralPath $runnerVerbBase -Recurse -Force -ErrorAction SilentlyContinue
}

# -- Clause 23: a suite calls git through Invoke-P20TestGit --------------------
# A suite builds its fixture repositories with git, and on Windows git warns on
# stderr about line endings. Under Windows PowerShell 5.1, a native command
# whose stderr is redirected (2>&1, 2>$null, *>) while 'Stop' is in force
# throws on that first line, so a suite that wrote `git add -A 2>&1 | Out-Null`
# stopped part-way on 5.1 and passed on 7. Invoke-P20TestGit
# (Tests/Get-TestHost.ps1) runs git with 'Continue' for the one call and returns
# what it said as text. Every PowerShell file under Tests/ is read, the runner
# included, with Clause 15's reader and its pattern for git, which matches a
# call written with the call operator or without it. A comment or a string
# naming such a call is not one. Nothing is allowed but the helper's own call.
$suiteGitPattern = '(?<![\w$-])git\s(?:[^|\r\n`]|`[^\r\n]|`\r?\n)*(2>|\*>)'
$suiteGitHelper = 'Tests/Get-TestHost.ps1'
$suiteGitFiles = @(Get-ChildItem (Join-Path $pkgRoot 'Tests') -Filter '*.ps1' -File -Recurse | Where-Object {
        -not (Test-ScanExcluded -Path $_.DirectoryName -Root $pkgRoot)
    })
$suiteGitHits = @()
foreach ($f in $suiteGitFiles) {
    $rel = Get-RelPath $f
    if ($rel -eq $suiteGitHelper) { continue }
    foreach ($hit in @(Get-RawTrackerCalls ([System.IO.File]::ReadAllText($f.FullName)) $suiteGitPattern)) { $suiteGitHits += "${rel}:$hit" }
}
$suiteGitDetail = "read $($suiteGitFiles.Count) files under Tests/"
if ($suiteGitHits.Count -gt 0) {
    $suiteGitDetail = "call git through Invoke-P20TestGit (Tests/Get-TestHost.ps1): " + ($suiteGitHits -join '; ')
}
$suiteGitRunner = @($suiteGitFiles | Where-Object { (Get-RelPath $_) -eq 'Tests/Test-Toolkit.ps1' }).Count
Assert-True "Clause 23: no file under Tests/ calls git with its stderr redirected outside Invoke-P20TestGit" (($suiteGitHits.Count -eq 0) -and ($suiteGitFiles.Count -ge 50) -and ($suiteGitRunner -eq 1)) $suiteGitDetail
$suiteGitHelperText = [System.IO.File]::ReadAllText((Join-Path $pkgRoot $suiteGitHelper))
Assert-True "Clause 23: the helper sets Continue around its one git call" (($suiteGitHelperText -match 'function Invoke-P20TestGit') -and ($suiteGitHelperText -match "(?s)function Invoke-P20TestGit\s*\{.*?\`$ErrorActionPreference = 'Continue'.*?& git @gitArgs 2>&1")) 'Invoke-P20TestGit no longer sets Continue before its git call'

# The sweep's own cases.
$suiteGitCases = @(
    @{ Hit = $true;  Why = 'git with the call operator, stderr kept';   Body = '$null = & git -C $repo add -A 2>&1' }
    @{ Hit = $true;  Why = 'git with no call operator, piped away';     Body = 'git commit -q -m seed 2>&1 | Out-Null' }
    @{ Hit = $true;  Why = 'git with stderr dropped, stdout kept';      Body = '$files = @(git -C $root ls-files 2>$null)' }
    @{ Hit = $false; Why = 'git through the helper';                    Body = '$null = Invoke-P20TestGit -C $repo add -A' }
    @{ Hit = $false; Why = 'git with no redirect';                      Body = 'git -C $repo init -q' }
    @{ Hit = $false; Why = 'a comment that names the trap';             Body = '# git add -A 2>&1 throws under Stop on 5.1' }
    @{ Hit = $false; Why = 'a string that names a call';                Body = '$cmd = "git status 2>&1"' }
)
foreach ($case in $suiteGitCases) {
    $caseHits = @(Get-RawTrackerCalls $case.Body $suiteGitPattern).Count
    Assert-True "Clause 23: the sweep $(if ($case.Hit) { 'finds' } else { 'leaves alone' }) $($case.Why)" (($caseHits -gt 0) -eq $case.Hit) "hits: $caseHits"
}

# The arguments. The helper has no param block, so PowerShell reads its
# arguments as a function's before it runs, and a bare word is not always one
# argument: the first bare -- ends the parameters and is dropped, -c:x arrives
# as -c: and x, -a.b as -a and .b, a comma makes two, and stash@{0} arrives as
# stash@ and 0. Quoted, each arrives as written. So every call of the helper
# under Tests/ is read as syntax, and one that writes such a word bare is a
# hit: the call would run a different git command.
function Get-TestGitSplitArguments {
    param([string]$Text)
    $ast = [System.Management.Automation.Language.Parser]::ParseInput($Text, [ref]$null, [ref]$null)
    $calls = @($ast.FindAll({ param($n) ($n -is [System.Management.Automation.Language.CommandAst]) -and ($n.GetCommandName() -eq 'Invoke-P20TestGit') }, $true))
    $found = @()
    foreach ($call in $calls) {
        $els = @($call.CommandElements)
        for ($i = 1; $i -lt $els.Count; $i++) {
            $el = $els[$i]
            $why = ''
            if ($el -is [System.Management.Automation.Language.CommandParameterAst]) {
                if ($el.Extent.Text -eq '--') { $why = "a bare -- is dropped; write '--'" }
                elseif ($null -ne $el.Argument) { $why = "$($el.Extent.Text) is split at the colon; quote it" }
            }
            elseif ($el -is [System.Management.Automation.Language.ArrayLiteralAst]) { $why = "$($el.Extent.Text) is split at the comma; quote it" }
            elseif ($el.Extent.StartOffset -eq $els[$i - 1].Extent.EndOffset) { $why = "$($els[$i - 1].Extent.Text)$($el.Extent.Text) is split in two; quote it" }
            if ($why) { $found += "$($el.Extent.StartLineNumber): $why" }
        }
    }
    return $found
}
$suiteGitArgHits = @()
$suiteGitArgCalls = 0
foreach ($f in $suiteGitFiles) {
    $text = [System.IO.File]::ReadAllText($f.FullName)
    $suiteGitArgCalls += ([regex]::Matches($text, 'Invoke-P20TestGit\s')).Count
    foreach ($hit in @(Get-TestGitSplitArguments $text)) { $suiteGitArgHits += "$(Get-RelPath $f):$hit" }
}
$suiteGitArgDetail = "read $($suiteGitFiles.Count) files under Tests/"
if ($suiteGitArgHits.Count -gt 0) { $suiteGitArgDetail = $suiteGitArgHits -join '; ' }
Assert-True "Clause 23: no call of Invoke-P20TestGit writes an argument PowerShell splits or drops" (($suiteGitArgHits.Count -eq 0) -and ($suiteGitArgCalls -ge 100)) $suiteGitArgDetail

$suiteGitArgCases = @(
    @{ Hit = $true;  Why = 'a bare --';                              Body = '$null = Invoke-P20TestGit -C $repo checkout -q -- $path' }
    @{ Hit = $true;  Why = 'a bare -name:value';                     Body = '$r = Invoke-P20TestGit log -c:x' }
    @{ Hit = $true;  Why = 'a bare -name: with its value after';     Body = '$r = Invoke-P20TestGit log -c: x' }
    @{ Hit = $true;  Why = 'a bare dash-led word holding a dot';     Body = '$r = Invoke-P20TestGit log -a.b' }
    @{ Hit = $true;  Why = 'a bare word holding a comma';            Body = '$r = Invoke-P20TestGit log --format=%h,%s' }
    @{ Hit = $true;  Why = 'a bare list';                            Body = '$r = Invoke-P20TestGit add a.txt,b.txt' }
    @{ Hit = $true;  Why = 'a bare stash@{0}';                       Body = '$r = Invoke-P20TestGit stash show stash@{0}' }
    @{ Hit = $true;  Why = 'a bare -- inside a pipeline';            Body = '$n = @((Invoke-P20TestGit -C $repo log --oneline -- $path).Out | Where-Object { $_ }).Count' }
    @{ Hit = $false; Why = 'a quoted --';                            Body = "`$null = Invoke-P20TestGit -C `$repo checkout -q '--' `$path" }
    @{ Hit = $false; Why = 'a quoted -name:value';                   Body = "`$r = Invoke-P20TestGit log '-c:x'" }
    @{ Hit = $false; Why = 'a quoted word holding a comma';          Body = "`$r = Invoke-P20TestGit log '--format=%h,%s'" }
    @{ Hit = $false; Why = 'a double-dash option holding a colon';   Body = '$r = Invoke-P20TestGit log --pretty=format:%s' }
    @{ Hit = $false; Why = 'the options a fixture is built with';    Body = '$null = Invoke-P20TestGit -C $repo -c user.email=t@example.invalid -c commit.gpgsign=false commit --quiet -m "one two"' }
    @{ Hit = $false; Why = 'a revision and a variable';              Body = '$r = Invoke-P20TestGit -C $repo diff --stat HEAD~1 $head' }
    @{ Hit = $false; Why = 'a member read as an argument';           Body = '$r = Invoke-P20TestGit -C $box.Repo show $card.Hash' }
    @{ Hit = $false; Why = 'another command with a bare --';         Body = 'Set-Thing -Name a -- b' }
    @{ Hit = $false; Why = 'a comment that names the trap';          Body = '# Invoke-P20TestGit checkout -- file.txt drops the --' }
    @{ Hit = $false; Why = 'a string that names a call';             Body = '$cmd = "Invoke-P20TestGit checkout -- file.txt"' }
)
foreach ($case in $suiteGitArgCases) {
    $caseHits = @(Get-TestGitSplitArguments $case.Body).Count
    Assert-True "Clause 23: the argument sweep $(if ($case.Hit) { 'finds' } else { 'leaves alone' }) $($case.Why)" (($caseHits -gt 0) -eq $case.Hit) "hits: $caseHits"
}

# What git is handed, one row per shape. `git rev-parse --sq-quote` prints each
# argument it received in single quotes, so a row states exactly what arrived.
# Every row runs as the host passes arguments by default; where the host has
# $PSNativeCommandArgumentPassing (PowerShell 7.3 and later) it runs again with
# Legacy, the passing Windows PowerShell 5.1 has, which loses an empty argument
# and a double quote unless the helper escapes them.
$suiteGitShapes = @(
    @{ Why = 'plain words';                               Want = " 'log' '-q' '--oneline'";      Call = { Invoke-P20TestGit rev-parse --sq-quote log -q --oneline } }
    @{ Why = 'a quoted -- and the path after it';         Want = " 'checkout' '--' 'file.txt'";  Call = { Invoke-P20TestGit rev-parse --sq-quote checkout '--' file.txt } }
    @{ Why = 'a quoted -name:value';                      Want = " '-c:x'";                      Call = { Invoke-P20TestGit rev-parse --sq-quote '-c:x' } }
    @{ Why = 'a quoted dash-led word holding a dot';      Want = " '-a.b'";                      Call = { Invoke-P20TestGit rev-parse --sq-quote '-a.b' } }
    @{ Why = 'a quoted word holding a comma';             Want = " '--format=%h,%s'";            Call = { Invoke-P20TestGit rev-parse --sq-quote '--format=%h,%s' } }
    @{ Why = 'a quoted stash@{0}';                        Want = " 'stash@{0}'";                 Call = { Invoke-P20TestGit rev-parse --sq-quote 'stash@{0}' } }
    @{ Why = 'a double-dash option holding a colon';      Want = " '--pretty=format:%s'";        Call = { Invoke-P20TestGit rev-parse --sq-quote --pretty=format:%s } }
    @{ Why = 'an option and its value, a = between';      Want = " '-c' 'user.name=t'";          Call = { Invoke-P20TestGit rev-parse --sq-quote -c user.name=t } }
    @{ Why = 'a value holding spaces';                    Want = " '-m' 'one two  three'";       Call = { Invoke-P20TestGit rev-parse --sq-quote -m 'one two  three' } }
    @{ Why = 'an empty value, and the one after it';      Want = " '-m' '' 'after'";             Call = { Invoke-P20TestGit rev-parse --sq-quote -m '' after } }
    @{ Why = 'a double quote inside a word';              Want = " 'x`"y'";                      Call = { Invoke-P20TestGit rev-parse --sq-quote 'x"y' } }
    @{ Why = 'double quotes inside a value with spaces';  Want = " 'say `"hi there`" twice'";    Call = { Invoke-P20TestGit rev-parse --sq-quote 'say "hi there" twice' } }
    @{ Why = 'a lone double quote';                       Want = " '`"' 'after'";                Call = { Invoke-P20TestGit rev-parse --sq-quote '"' after } }
    @{ Why = 'a backslash before a double quote';         Want = " 'a\`"b'";                     Call = { Invoke-P20TestGit rev-parse --sq-quote 'a\"b' } }
    @{ Why = 'a trailing backslash';                      Want = " 'dir\' 'after'";              Call = { Invoke-P20TestGit rev-parse --sq-quote 'dir\' after } }
    @{ Why = 'a trailing backslash after a space';        Want = " 'my dir\' 'after'";           Call = { Invoke-P20TestGit rev-parse --sq-quote 'my dir\' after } }
    @{ Why = 'a checkout path with a space and a trailing backslash, and the arguments after it'; Want = " '-C' 'C:\My Repos\product\' 'rev-parse' '--show-toplevel'"; Call = { Invoke-P20TestGit rev-parse --sq-quote -C 'C:\My Repos\product\' rev-parse --show-toplevel } }
    @{ Why = 'a wildcard';                                Want = " '*.txt'";                     Call = { Invoke-P20TestGit rev-parse --sq-quote *.txt } }
    @{ Why = 'a variable holding spaces and a quote';     Want = " 'a `"b`" c' 'after'";         Call = { $v = 'a "b" c'; Invoke-P20TestGit rev-parse --sq-quote $v after } }
)
$suiteGitModes = @('')
if (Get-Variable -Name PSNativeCommandArgumentPassing -ErrorAction SilentlyContinue) { $suiteGitModes += 'Legacy' }
foreach ($mode in $suiteGitModes) {
    $label = if ($mode) { "with $mode passing" } else { 'as the host passes arguments' }
    foreach ($shape in $suiteGitShapes) {
        $got = & {
            if ($mode) { $PSNativeCommandArgumentPassing = $mode }
            (& $shape.Call).Out -join "`n"
        }
        Assert-True "Clause 23: git is handed $($shape.Why), $label" ($got -ceq $shape.Want) "wanted [$($shape.Want)], git got [$got]"
    }
}

# The same table, through the shipped reader. Invoke-P20TrackerRead takes
# its arguments as an array, so nothing is parsed on the way in: each row hands
# it the values the row says git should print, read out of Want, and git has to
# print them back. Both helpers call one rule, ConvertTo-P20NativeArgument
# (Scripts/ConvertTo-NativeArgument.ps1), behind one test of the host; a row that
# passed for one and failed for the other would be a second rule.
. (Join-Path $pkgRoot 'Scripts/Invoke-TrackerRead.ps1')
foreach ($mode in $suiteGitModes) {
    $label = if ($mode) { "with $mode passing" } else { 'as the host passes arguments' }
    foreach ($shape in $suiteGitShapes) {
        $values = @([regex]::Matches($shape.Want, "'([^']*)'") | ForEach-Object { $_.Groups[1].Value })
        $got = & {
            if ($mode) { $PSNativeCommandArgumentPassing = $mode }
            (Invoke-P20TrackerRead 'git' (@('rev-parse', '--sq-quote') + $values)).Out -join "`n"
        }
        Assert-True "Clause 23: the shipped reader hands git $($shape.Why), $label" ($got -ceq $shape.Want) "wanted [$($shape.Want)], git got [$got]"
    }
}

# The rule itself, one row per value it distinguishes, for each edition. This is
# how Windows PowerShell 5.1's half is read on a host that is not 5.1: only the
# Desktop edition doubles the backslashes at the end of a value it will wrap.
$nativeArgumentRows = @(
    @{ Why = 'an empty value';                              In = '';                        Desktop = '""';                      Core = '""' }
    @{ Why = 'a plain word';                                In = 'plain';                   Desktop = 'plain';                   Core = 'plain' }
    @{ Why = 'a value holding a space';                     In = 'my dir';                  Desktop = 'my dir';                  Core = 'my dir' }
    @{ Why = 'a double quote';                              In = 'x"y';                     Desktop = 'x\"y';                    Core = 'x\"y' }
    @{ Why = 'a backslash before a double quote';           In = 'a\"b';                    Desktop = 'a\\\"b';                  Core = 'a\\\"b' }
    @{ Why = 'a trailing backslash and no space';           In = 'dir\';                    Desktop = 'dir\';                    Core = 'dir\' }
    @{ Why = 'a trailing backslash after a space';          In = 'my dir\';                 Desktop = 'my dir\\';                Core = 'my dir\' }
    @{ Why = 'two trailing backslashes after a space';      In = 'my dir\\';                Desktop = 'my dir\\\\';              Core = 'my dir\\' }
    @{ Why = 'a checkout path with a space, ending in one'; In = 'C:\My Repos\product\';   Desktop = 'C:\My Repos\product\\';  Core = 'C:\My Repos\product\' }
    @{ Why = 'a checkout path with a space, ending in none'; In = 'C:\My Repos\product';   Desktop = 'C:\My Repos\product';    Core = 'C:\My Repos\product' }
    @{ Why = 'a drive root';                                In = 'C:\';                     Desktop = 'C:\';                     Core = 'C:\' }
)
foreach ($row in $nativeArgumentRows) {
    $asDesktop = ConvertTo-P20NativeArgument $row.In -Desktop $true
    $asCore = ConvertTo-P20NativeArgument $row.In -Desktop $false
    Assert-True "Clause 23: the rule gives Windows PowerShell 5.1 $($row.Why) as [$($row.Desktop)]" ($asDesktop -ceq $row.Desktop) "got [$asDesktop]"
    Assert-True "Clause 23: the rule gives PowerShell 7's Legacy passing $($row.Why) as [$($row.Core)]" ($asCore -ceq $row.Core) "got [$asCore]"
}

# One rule, in one file. The test helper and the shipped reader each call it
# behind the same test of the host, and neither defines an escape of its own.
$nativeRuleFile = 'Scripts/ConvertTo-NativeArgument.ps1'
$nativeRuleDefiners = @()
$nativeRuleRead = @(Get-ChildItem (Join-Path $pkgRoot 'Scripts'), (Join-Path $pkgRoot 'Tests'), (Join-Path $pkgRoot 'Config') -Include '*.ps1', '*.psm1' -File -Recurse) + @(Get-ChildItem $pkgRoot -Filter '*.psm1' -File)
foreach ($f in $nativeRuleRead) {
    $body = [System.IO.File]::ReadAllText($f.FullName)
    if ($body -match '(?m)^\s*function\s+(global:)?(ConvertTo-P20NativeArgument|Test-P20LegacyNativeArguments|ConvertTo-P20TestGitArgument|Test-P20TestLegacyNativeArguments)\b') { $nativeRuleDefiners += (Get-RelPath $f) }
}
Assert-True "Clause 23: the argument rule is defined in $nativeRuleFile and nowhere else" ((@($nativeRuleDefiners) -join ',') -eq $nativeRuleFile) "read $($nativeRuleRead.Count) files; defined in: $($nativeRuleDefiners -join ', ')"
$readerText = [System.IO.File]::ReadAllText((Join-Path $pkgRoot 'Scripts/Invoke-TrackerRead.ps1'))
$ruleCall = '(?s)if \(Test-P20LegacyNativeArguments\)\s*\{[^}]*ConvertTo-P20NativeArgument \$_'
Assert-True 'Clause 23: the test helper and the shipped reader both call the rule, behind the same test of the host' (($suiteGitHelperText -match $ruleCall) -and ($readerText -match $ruleCall)) 'one of them no longer calls ConvertTo-P20NativeArgument behind Test-P20LegacyNativeArguments'
# The .cmd rule reads an argument as written, before the conversion: converted
# first, an empty argument would arrive as "" and be refused for its quotes.
$cmdCheckAt = $readerText.IndexOf('if (Test-P20CmdArgument $argument)')
$convertAt = $readerText.IndexOf('ConvertTo-P20NativeArgument $_')
Assert-True 'Clause 23: the shipped reader checks an argument for cmd.exe as written, then converts it' (($cmdCheckAt -gt 0) -and ($convertAt -gt $cmdCheckAt) -and (Test-P20CmdArgument '') -and (-not (Test-P20CmdArgument (ConvertTo-P20NativeArgument '')))) "check at $cmdCheckAt, convert at $convertAt"

# And one that runs a different command without it: the file is named as the
# branch is, so `git checkout trunk` is a switch that restores nothing and
# `git checkout -- trunk` puts the file back.
$dashScratch = Join-Path ([System.IO.Path]::GetTempPath()) "p20-portability-dash-$([guid]::NewGuid().ToString('N'))"
try {
    $null = New-Item -ItemType Directory -Path $dashScratch -Force
    $null = Invoke-P20TestGit -C $dashScratch init --quiet
    $null = Invoke-P20TestGit -C $dashScratch symbolic-ref HEAD refs/heads/trunk
    $null = Invoke-P20TestGit -C $dashScratch config core.autocrlf false
    $dashFile = Join-Path $dashScratch 'trunk'
    [System.IO.File]::WriteAllText($dashFile, "committed`n")
    $null = Invoke-P20TestGit -C $dashScratch add trunk
    $dashCommit = Invoke-P20TestGit -C $dashScratch -c user.email=t@example.invalid -c user.name=t -c commit.gpgsign=false commit --quiet -m one
    [System.IO.File]::WriteAllText($dashFile, "edited`n")
    $dashBack = Invoke-P20TestGit -C $dashScratch checkout --quiet '--' trunk
    $dashNow = [System.IO.File]::ReadAllText($dashFile)
    Assert-True "Clause 23: a quoted -- and the path after it reach git (checkout -- <path> restores a file named as the branch is)" (($dashCommit.Code -eq 0) -and ($dashBack.Code -eq 0) -and ($dashNow -ceq "committed`n")) "commit $($dashCommit.Code), checkout $($dashBack.Code): $($dashBack.Lines -join ' ') -- the file reads [$($dashNow.Trim())]"
}
catch { Assert-True 'the cases ran to the end without a terminating error' $false $_.Exception.Message }
finally { Remove-Item -LiteralPath $dashScratch -Recurse -Force -ErrorAction SilentlyContinue }

# -- Clause 9: the documented config shape is the implemented one --------------
Write-ClauseProgress 'Clause 9'
# Two failures of the same kind, both found on a cold start: the no-config
# warning told a reader to copy the whole shipped table, and docs/CONFIGURATION.md
# told them to patch `orgs` as an ARRAY, which the merge ignores in silence. A
# forkable tool whose first instruction produces a working-but-wrong setup is
# not forkable; these run the module rather than reading it.

$cfgScratch = Join-Path ([System.IO.Path]::GetTempPath()) "p20-portability-cfg-$([guid]::NewGuid())"

function Invoke-WithLocalConfig {
    # Imports a throwaway copy of the package with the given config.local.json
    # and returns every stream as one string. -NoProfile so an autoload shim on
    # the machine cannot shadow the copy under test.
    param([string]$LocalJson, [string]$Snippet)
    $pkg = Join-Path $cfgScratch ([guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory -Path $pkg -Force | Out-Null
    Copy-Item (Join-Path $pkgRoot 'utilities.psm1')      $pkg -Force
    Copy-Item (Join-Path $pkgRoot 'config.default.json') $pkg -Force
    # consts.json travels with the module: utilities.psm1 dot-sources Scripts/Get-Consts.ps1
    # at import and the contract file has no default, so a package without it is not a package.
    Copy-Item (Join-Path $pkgRoot 'consts.json')         $pkg -Force
    Copy-Item (Join-Path $pkgRoot 'Scripts')             $pkg -Recurse -Force
    Copy-Item (Join-Path $pkgRoot 'Config')              $pkg -Recurse -Force
    # A [string] parameter turns $null into '', so this is the guard that means
    # "no local config at all" rather than "an empty one".
    if (-not [string]::IsNullOrWhiteSpace($LocalJson)) {
        Set-Content -Path (Join-Path $pkg 'config.local.json') -Value $LocalJson -Encoding UTF8
    }
    $modulePath = (Join-Path $pkg 'utilities.psm1') -replace "'", "''"
    # The snippet goes to the child in a file, not on its command line. A command line
    # is argv to a native exe, and the two hosts quote it differently: Windows
    # PowerShell 5.1 hands a bare " over as nothing (a snippet spelling "azure-demo"
    # arrived as azure-demo, a parse error), and pwsh 7 re-escapes a \" a caller
    # added to survive that. A file has no argv to get wrong on either.
    $runner = Join-Path $pkg 'run-snippet.ps1'
    Set-Content -Path $runner -Value "Import-Module '$modulePath' -Force -DisableNameChecking`n$Snippet" -Encoding UTF8
    $out = & pwsh -NoProfile -File $runner 2>&1
    return (($out | ForEach-Object { $_.ToString() }) -join "`n")
}

try {
    # 9a -- the no-config notice points at Start, and never at a copy. Earlier,
    # it was a WARNING teaching the sparse patch by hand, with a dev.azure.com
    # example, one command before Start writes the file itself.
    # An interactive shell has no TOOLKIT_QUIET_STARTUP, so the banner must still print there;
    # a marker inherited from the runner is cleared for this one import and put back.
    $prevQuiet9a = $env:TOOLKIT_QUIET_STARTUP
    Remove-Item Env:\TOOLKIT_QUIET_STARTUP -ErrorAction SilentlyContinue
    try { $noConfig = Invoke-WithLocalConfig -LocalJson $null -Snippet '$null' }
    finally { if ($null -ne $prevQuiet9a) { $env:TOOLKIT_QUIET_STARTUP = $prevQuiet9a } }
    # A non-interactive caller (the agent's bridge) sets TOOLKIT_QUIET_STARTUP and gets the
    # verb's own output with nothing before it.
    try {
        $env:TOOLKIT_QUIET_STARTUP = '1'
        $noConfigQuiet = Invoke-WithLocalConfig -LocalJson $null -Snippet '$null'
    }
    finally {
        if ($null -eq $prevQuiet9a) { Remove-Item Env:\TOOLKIT_QUIET_STARTUP -ErrorAction SilentlyContinue }
        else { $env:TOOLKIT_QUIET_STARTUP = $prevQuiet9a }
    }
    Assert-True "Clause 9a: TOOLKIT_QUIET_STARTUP keeps the not-set-up banner out of a non-interactive import" `
        ($noConfigQuiet -notmatch 'not set up yet') $noConfigQuiet
    Assert-True "Clause 9a: the no-config notice does not say to copy config.default.json" `
        ($noConfig -notmatch 'Copy config\.default\.json') $noConfig
    Assert-True "Clause 9a: it says the machine is not set up and names the Start verb" `
        ($noConfig -match 'not set up yet' -and $noConfig -match 'Start for a sample hub') $noConfig
    Assert-True "Clause 9a: it leaves the by-hand route to docs/CONFIGURATION.md" `
        ($noConfig -match 'docs/CONFIGURATION\.md') $noConfig
    Assert-True "Clause 9a: nothing is wrong yet, so it is not a WARNING" `
        ($noConfig -notmatch 'WARNING') $noConfig
    Assert-True "Clause 9a: and the first screen asks for no Azure DevOps" `
        ($noConfig -notmatch 'dev\.azure\.com') $noConfig

    # 9b -- the documentation's own config.local.json example parses and merges.
    # Taken from the file, so the two cannot drift: an example that stops working
    # is a failure. The example lives in docs/CONFIGURATION.md.
    $readmeText = Get-Content (Join-Path $pkgRoot 'docs/CONFIGURATION.md') -Raw
    # The example teaches the CURRENT spelling: "spaces" / "activeSpace". The old
    # "orgs" / "activeOrg" are still read (9c, 9d pin that) but a new reader copies this
    # block, so the docs must not teach them. [^`]*? keeps the match inside one fence.
    $exampleMatch = [regex]::Match($readmeText, '(?s)```json\s*(\{[^`]*?"spaces"[^`]*?\})\s*```')
    Assert-True "Clause 9b: docs/CONFIGURATION.md has a config.local.json example" $exampleMatch.Success
    if ($exampleMatch.Success) {
        $example = $exampleMatch.Groups[1].Value
        Assert-True "Clause 9b: the example spells the keys activeSpace / spaces, not the older activeOrg / orgs" `
            (($example -match '"activeSpace"') -and ($example -notmatch '"activeOrg"') -and ($example -notmatch '"orgs"')) $example
        $parsed = $null
        try { $parsed = $example | ConvertFrom-Json } catch { $parsed = $null }
        Assert-True "Clause 9b: the example is valid JSON" ($null -ne $parsed) $example

        $merged = Invoke-WithLocalConfig -LocalJson $example -Snippet '$global:P20Config.ActiveSpace'
        Assert-True "Clause 9b: the example's activeSpace is what the module resolves" `
            ($merged -match 'azure-demo') $merged
        # The README's example names a Windows hub, which does not exist on the
        # machine running this suite -- and since f9c2bfd the module says so,
        # once, deliberately. That is a fact about this host, not about the
        # example's SHAPE, which is what this clause is about. Every other
        # warning still fails it.
        $shapeWarnings = @($merged -split "`n" |
            Where-Object { $_ -match 'WARNING' -and $_ -notmatch 'Hub not found' })
        Assert-True "Clause 9b: the example produces no warning about its shape" `
            ($shapeWarnings.Count -eq 0) $merged
    }

    # 9c -- the object form, keyed by slug, is applied.
    $objectForm = '{ "quietStart": true, "activeOrg": "azure-demo", "orgs": { "azure-demo": { "name": "ObjectFormOrg" } } }'
    $objOut = Invoke-WithLocalConfig -LocalJson $objectForm -Snippet '($global:P20Config.Spaces | Where-Object { $_.slug -eq "azure-demo" }).name'
    Assert-True "Clause 9c: an orgs object keyed by slug patches the shipped entry" `
        ($objOut -match 'ObjectFormOrg') $objOut

    # 9d -- the array form is the natural wrong guess, because the SHIPPED file
    # is an array. It cannot be made to work (it is a different shape), so it
    # must at least be loud.
    $arrayForm = '{ "quietStart": true, "activeOrg": "azure-demo", "orgs": [ { "slug": "azure-demo", "name": "ArrayFormOrg" } ] }'
    $arrOut = Invoke-WithLocalConfig -LocalJson $arrayForm -Snippet '($global:P20Config.Spaces | Where-Object { $_.slug -eq "azure-demo" }).name'
    Assert-True "Clause 9d: an orgs ARRAY in config.local.json warns" `
        ($arrOut -match 'WARNING' -and $arrOut -match "'spaces' is an array") $arrOut
    Assert-True "Clause 9d: the warning names the shape it wanted" `
        ($arrOut -match 'keyed by slug') $arrOut
    Assert-True "Clause 9d: the array form still applies nothing" `
        ($arrOut -notmatch 'ArrayFormOrg') $arrOut
}
catch {
    Assert-True 'the cases ran to the end without a terminating error' $false $_.Exception.Message
}
finally {
    Remove-Item -Path $cfgScratch -Recurse -Force -ErrorAction SilentlyContinue
}

# -- Clause 16: one copy of the standalone fallbacks ---------------------------
Write-ClauseProgress 'Clause 16'
# A script run with no module loaded takes Get-CliPrefix and Write-CliError from
# Scripts/Initialize-CliFallbacks.ps1, which it dot-sources. Every script used to
# carry its own pair, and copies drift: some of them stopped recording the stated
# reason in $global:P20StatedError, so a refusal from those lost it. A definition
# of either name anywhere else in Scripts/ is a new copy waiting to drift.
$fbFile    = 'Initialize-CliFallbacks.ps1'
$fbPattern = '^\s*function\s+(global:)?(Get-CliPrefix|Write-CliError)\b'
$fbScripts = @(Get-ChildItem (Join-Path $pkgRoot 'Scripts') -Filter '*.ps1' -File -ErrorAction SilentlyContinue)
$fbHits = @()
foreach ($f in $fbScripts) {
    if ($f.Name -eq $fbFile) { continue }
    $lineNo = 0
    foreach ($line in [System.IO.File]::ReadAllLines($f.FullName)) {
        $lineNo++
        if ($line -match $fbPattern) { $fbHits += "Scripts/$($f.Name):$lineNo  $($Matches[2])" }
    }
}
$fbDetail = "read $($fbScripts.Count) scripts"
if ($fbHits.Count -gt 0) {
    $fbDetail = "dot-source Scripts/$fbFile instead of defining the helper: " + ($fbHits -join '; ')
}
Assert-True "Clause 16: no script in Scripts/ defines its own Get-CliPrefix or Write-CliError" (($fbHits.Count -eq 0) -and ($fbScripts.Count -ge 40)) $fbDetail
$fbPrelude = Join-Path (Join-Path $pkgRoot 'Scripts') $fbFile
$fbNames = @()
if (Test-Path $fbPrelude) {
    foreach ($line in [System.IO.File]::ReadAllLines($fbPrelude)) {
        if ($line -match $fbPattern) { $fbNames += $Matches[2] }
    }
}
Assert-True "Clause 16: Scripts/$fbFile defines both, once each" (
    (@($fbNames | Where-Object { $_ -eq 'Get-CliPrefix' }).Count -eq 1) -and
    (@($fbNames | Where-Object { $_ -eq 'Write-CliError' }).Count -eq 1)) "found: $($fbNames -join ', ')"
$fbDotSourced = @($fbScripts | Where-Object { $_.Name -ne $fbFile -and ([System.IO.File]::ReadAllText($_.FullName)).Contains("'$fbFile'") })
Assert-True "Clause 16: the scripts dot-source it ($($fbDotSourced.Count))" ($fbDotSourced.Count -ge 40) "dot-sourced by $($fbDotSourced.Count)"
Assert-True "Clause 16: the sweep finds an inline definition, indented or global, and not a call" (
    ('    function Write-CliError {' -match $fbPattern) -and
    ('function global:Get-CliPrefix {' -match $fbPattern) -and
    (-not ('    Write-CliError -Message "x"' -match $fbPattern)) -and
    (-not ('function Get-CliPrefixes {' -match $fbPattern))) ''

# -- Clause 18: an Azure DevOps token goes to the Space's organisation only -----
Write-ClauseProgress 'Clause 18'
# Two conditions keep the token at home, and this holds both at every request a
# script makes: the headers come from Get-P20AdoHeaders (which refuses an address
# the tracker rule does not read as Azure DevOps, or one that is not https), and
# the address is built on the Space's own $org, so nothing read from a card can
# choose the host. A call with no -Headers, or the model call with its own key,
# carries no Azure DevOps token and is not this clause's.

function Get-AdoRequestHits {
    param([string]$Text, [string]$Name = 'body')
    $tokens = $null; $errs = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseInput($Text, [ref]$tokens, [ref]$errs)
    $assigns = @{}
    foreach ($a in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] }, $true)) {
        if ($a.Left -is [System.Management.Automation.Language.VariableExpressionAst]) {
            $key = $a.Left.VariablePath.UserPath.ToLowerInvariant()
            if (-not $assigns.ContainsKey($key)) { $assigns[$key] = @() }
            $assigns[$key] += $a.Right.Extent.Text.Trim()
        }
    }
    $hits = @()
    foreach ($c in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and @('Invoke-RestMethod', 'Invoke-P20AdoRest') -contains $n.GetCommandName() }, $true)) {
        $uri = $null; $headers = $null
        $els = $c.CommandElements
        for ($i = 1; $i -lt $els.Count - 1; $i++) {
            if ($els[$i] -is [System.Management.Automation.Language.CommandParameterAst]) {
                if ($els[$i].ParameterName -eq 'Uri') { $uri = $els[$i + 1] }
                if ($els[$i].ParameterName -eq 'Headers') { $headers = $els[$i + 1] }
            }
        }
        if (-not $headers) { continue }
        $line = $c.Extent.StartLineNumber
        if ($uri -and $uri.Extent.Text -match '^["'']https://api\.anthropic\.com/') { continue }
        $hText = $headers.Extent.Text
        $hOk = $false
        if ($hText -match '^\(\s*Get-P20AdoHeaders\s.*-OrgUrl\s+\$org\b') { $hOk = $true }
        elseif ($headers -is [System.Management.Automation.Language.VariableExpressionAst]) {
            $vals = @($assigns[$headers.VariablePath.UserPath.ToLowerInvariant()])
            $hOk = ($vals.Count -gt 0) -and (@($vals | Where-Object { $_ -notmatch '^Get-P20AdoHeaders\s.*-OrgUrl\s+\$org\b' }).Count -eq 0)
        }
        if (-not $hOk) { $hits += "${Name}:$line headers not from Get-P20AdoHeaders -OrgUrl `$org ($hText)" }
        $uOk = $false
        if ($uri -is [System.Management.Automation.Language.VariableExpressionAst]) {
            $vals = @($assigns[$uri.VariablePath.UserPath.ToLowerInvariant()])
            $uOk = ($vals.Count -gt 0) -and (@($vals | Where-Object { $_ -notmatch '^(?:"\$org/|\$org \+ ''/'')' }).Count -eq 0)
        }
        if (-not $uOk) { $hits += "${Name}:$line address not built on `$org ($(if ($uri) { $uri.Extent.Text } else { 'no -Uri' }))" }
    }
    foreach ($t in $tokens) {
        if (($t.Kind -eq 'StringExpandable' -or $t.Kind -eq 'StringLiteral') -and $t.Text -match 'Bearer ') {
            $hits += "${Name}:$($t.Extent.StartLineNumber) a Bearer header built by hand"
        }
    }
    return $hits
}

# And every one of them goes through Invoke-P20AdoRest (Scripts/Get-AdoToken.ps1),
# the one place the sign-in rule is applied: a 401, the sign-in page or a
# TF400813 / AADSTS code is a stated refusal there, never an answer with nothing
# in it. A raw Invoke-RestMethod carrying headers is a call the rule never sees;
# the model call, with its own key, is not an Azure DevOps request.
function Get-RawAdoRestHits {
    param([string]$Text, [string]$Name = 'body')
    $ast = [System.Management.Automation.Language.Parser]::ParseInput($Text, [ref]$null, [ref]$null)
    $hits = @()
    foreach ($c in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and @('Invoke-RestMethod', 'Invoke-WebRequest', 'irm', 'iwr') -contains $n.GetCommandName() }, $true)) {
        $els = $c.CommandElements
        $hasHeaders = $false; $uriText = ''
        for ($i = 1; $i -lt $els.Count; $i++) {
            if ($els[$i] -is [System.Management.Automation.Language.CommandParameterAst]) {
                if ($els[$i].ParameterName -eq 'Headers') { $hasHeaders = $true }
                if ($els[$i].ParameterName -eq 'Uri' -and $i + 1 -lt $els.Count) { $uriText = $els[$i + 1].Extent.Text }
            }
        }
        if (-not $hasHeaders) { continue }
        if ($uriText -match '^["'']https://api\.anthropic\.com/') { continue }
        $hits += "${Name}:$($c.Extent.StartLineNumber) a REST call with headers not through Invoke-P20AdoRest"
    }
    return $hits
}

$adoHits = @()
$rawAdoHits = @()
$adoRequests = 0
foreach ($f in @(Get-ChildItem (Join-Path $pkgRoot 'Scripts') -Filter '*.ps1' -File)) {
    if ($f.Name -eq 'Get-AdoToken.ps1') { continue }
    $text = [System.IO.File]::ReadAllText($f.FullName)
    $adoRequests += ([regex]::Matches($text, '(?:Invoke-RestMethod|Invoke-P20AdoRest)[^\r\n]*-Headers')).Count
    $adoHits += @(Get-AdoRequestHits -Text $text -Name $f.Name)
    $rawAdoHits += @(Get-RawAdoRestHits -Text $text -Name $f.Name)
}
Assert-True "Clause 18: every Azure DevOps request in Scripts/ takes Get-P20AdoHeaders -OrgUrl `$org and an address built on `$org ($adoRequests)" (
    ($adoHits.Count -eq 0) -and ($adoRequests -ge 20)) ($adoHits -join '; ')
Assert-True "Clause 18: every Azure DevOps request in Scripts/ goes through Invoke-P20AdoRest, where the sign-in rule is" ($rawAdoHits.Count -eq 0) ($rawAdoHits -join '; ')
foreach ($case in @(
        @{ Hit = $true;  Why = 'a raw call with the Azure DevOps headers'; Body = '$h = Get-P20AdoHeaders -Token $t -OrgUrl $org; $u = "$org/_apis/x"; Invoke-RestMethod -Uri $u -Headers $h -Method Get' },
        @{ Hit = $true;  Why = 'a raw call by its alias'; Body = 'irm -Uri $u -Headers $h' },
        @{ Hit = $false; Why = 'the house shape'; Body = '$h = Get-P20AdoHeaders -Token $t -OrgUrl $org; $u = "$org/_apis/x"; Invoke-P20AdoRest -Uri $u -Headers $h -Method Get' },
        @{ Hit = $false; Why = 'the model call with its own key'; Body = 'Invoke-RestMethod -Uri "https://api.anthropic.com/v1/messages" -Headers @{ "x-api-key" = $k }' }
    )) {
    $caseHits = @(Get-RawAdoRestHits -Text $case.Body).Count
    Assert-True "Clause 18: the Invoke-P20AdoRest sweep $(if ($case.Hit) { 'finds' } else { 'leaves alone' }) $($case.Why)" (($caseHits -gt 0) -eq $case.Hit) "hits: $caseHits"
}
foreach ($case in @(
        @{ Hit = $true;  Why = 'a hand-built Bearer header'; Body = '$u = "$org/_apis/x"; Invoke-RestMethod -Uri $u -Headers @{ Authorization = "Bearer $t" }' },
        @{ Hit = $true;  Why = 'an address read from a card'; Body = '$h = Get-P20AdoHeaders -Token $t -OrgUrl $org; $u = $prUrl + "/x"; Invoke-RestMethod -Uri $u -Headers $h' },
        @{ Hit = $true;  Why = 'headers for another address'; Body = '$h = Get-P20AdoHeaders -Token $t -OrgUrl $cardOrg; $u = "$org/_apis/x"; Invoke-RestMethod -Uri $u -Headers $h' },
        @{ Hit = $false; Why = 'the house shape'; Body = '$h = Get-P20AdoHeaders -Token $t -OrgUrl $org; $u = "$org/_apis/x"; Invoke-RestMethod -Uri $u -Headers $h -Method Get' },
        @{ Hit = $false; Why = 'the model call with its own key'; Body = 'Invoke-RestMethod -Uri "https://api.anthropic.com/v1/messages" -Headers @{ "x-api-key" = $k }' }
    )) {
    $caseHits = @(Get-AdoRequestHits -Text $case.Body).Count
    Assert-True "Clause 18: the sweep $(if ($case.Hit) { 'finds' } else { 'leaves alone' }) $($case.Why)" (($caseHits -gt 0) -eq $case.Hit) "hits: $caseHits"
}

# And every request BODY a script sends is UTF-8 bytes from one helper,
# ConvertTo-P20Utf8Body: Windows PowerShell 5.1 does not send a string -Body as
# UTF-8, even with charset=utf-8 in the headers, so a title with an
# accent reached the organisation altered. The model call and the agent call are
# held to it too: they carry no token, but they carry the same text.
function Get-RestBodyHits {
    param([string]$Text, [string]$Name = 'body')
    $tokens = $null; $errs = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseInput($Text, [ref]$tokens, [ref]$errs)
    $assigns = @{}
    foreach ($a in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] }, $true)) {
        if ($a.Left -is [System.Management.Automation.Language.VariableExpressionAst]) {
            $key = $a.Left.VariablePath.UserPath.ToLowerInvariant()
            if (-not $assigns.ContainsKey($key)) { $assigns[$key] = @() }
            $assigns[$key] += $a.Right.Extent.Text.Trim()
        }
    }
    $hits = @()
    $bodies = 0
    foreach ($c in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and @('Invoke-RestMethod', 'Invoke-WebRequest', 'irm', 'iwr', 'Invoke-P20AdoRest') -contains $n.GetCommandName() }, $true)) {
        $els = $c.CommandElements
        for ($i = 1; $i -lt $els.Count; $i++) {
            if (-not ($els[$i] -is [System.Management.Automation.Language.CommandParameterAst] -and $els[$i].ParameterName -eq 'Body')) { continue }
            $bodies++
            $arg = $els[$i].Argument
            if (-not $arg -and $i + 1 -lt $els.Count) { $arg = $els[$i + 1] }
            $bText = if ($arg) { $arg.Extent.Text.Trim() } else { '' }
            $ok = $false
            if ($bText -match '^\(\s*ConvertTo-P20Utf8Body\s') { $ok = $true }
            elseif ($arg -is [System.Management.Automation.Language.VariableExpressionAst]) {
                $vals = @($assigns[$arg.VariablePath.UserPath.ToLowerInvariant()])
                $ok = ($vals.Count -gt 0) -and (@($vals | Where-Object { $_ -notmatch '^ConvertTo-P20Utf8Body\s' }).Count -eq 0)
            }
            if (-not $ok) { $hits += "${Name}:$($c.Extent.StartLineNumber) -Body is not ConvertTo-P20Utf8Body ($bText)" }
        }
    }
    return [PSCustomObject]@{ Hits = $hits; Bodies = $bodies }
}

$bodyHits = @()
$bodyCount = 0
foreach ($f in @(Get-ChildItem (Join-Path $pkgRoot 'Scripts') -Filter '*.ps1' -File)) {
    $read = Get-RestBodyHits -Text ([System.IO.File]::ReadAllText($f.FullName)) -Name $f.Name
    $bodyHits += @($read.Hits)
    $bodyCount += $read.Bodies
}
Assert-True "Clause 18: every request body in Scripts/ is UTF-8 bytes from ConvertTo-P20Utf8Body ($bodyCount)" (
    ($bodyHits.Count -eq 0) -and ($bodyCount -ge 14)) ($bodyHits -join '; ')
foreach ($case in @(
        @{ Hit = $true;  Why = 'a string body'; Body = '$b = @{ a = 1 } | ConvertTo-Json; Invoke-RestMethod -Uri $u -Headers $h -Method Post -Body $b' },
        @{ Hit = $true;  Why = 'a body built inline'; Body = 'Invoke-RestMethod -Uri $u -Method Post -Body (@{ a = 1 } | ConvertTo-Json)' },
        @{ Hit = $true;  Why = 'a body on a continued line of the model call'; Body = "Invoke-RestMethod ``n    -Uri 'https://api.anthropic.com/v1/messages' ``n    -Body `$requestBody" },
        @{ Hit = $true;  Why = 'one assignment of the body variable not through the helper'; Body = '$b = ConvertTo-P20Utf8Body $j; if ($x) { $b = $j }; Invoke-RestMethod -Uri $u -Body $b' },
        @{ Hit = $false; Why = 'the helper inline'; Body = 'Invoke-RestMethod -Uri $u -Headers $h -Method Post -Body (ConvertTo-P20Utf8Body $json)' },
        @{ Hit = $false; Why = 'a variable the helper filled'; Body = '$b = ConvertTo-P20Utf8Body $json; Invoke-WebRequest -Uri $u -Body $b' },
        @{ Hit = $false; Why = 'a GET with no body'; Body = 'Invoke-RestMethod -Uri $u -Headers $h -Method Get' }
    )) {
    $caseHits = @((Get-RestBodyHits -Text $case.Body).Hits).Count
    Assert-True "Clause 18: the body sweep $(if ($case.Hit) { 'finds' } else { 'leaves alone' }) $($case.Why)" (($caseHits -gt 0) -eq $case.Hit) "hits: $caseHits"
}

# -- Clause 19: every Get-Content names its encoding ---------------------------
Write-ClauseProgress 'Clause 19'
# Windows PowerShell 5.1 reads a file with no BOM in the system's ANSI code page
# when Get-Content is given no -Encoding; 7 reads it as UTF-8. Every file this
# package reads is UTF-8 -- the config Config writes, a card, a session -- so a
# bare Get-Content was the same file read two ways, and a non-ASCII hub path or a
# card's em dash came back altered on the floor alone. Walked by AST, so a
# Get-Content in a string or a comment is not a call; an alias is.
function Get-BareGetContentHits {
    param([string]$Text, [string]$Name = 'body')
    $ast = [System.Management.Automation.Language.Parser]::ParseInput($Text, [ref]$null, [ref]$null)
    $hits = @()
    foreach ($c in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -in @('Get-Content', 'gc', 'cat', 'type') }, $true)) {
        $named = @($c.CommandElements | Where-Object { $_ -is [System.Management.Automation.Language.CommandParameterAst] -and $_.ParameterName -like 'Enc*' })
        if ($named.Count -eq 0) { $hits += "${Name}:$($c.Extent.StartLineNumber) $(($c.Extent.Text -replace '\s+', ' '))" }
    }
    return $hits
}

$gcHits = @()
$gcFiles = @()
foreach ($dir in @('Scripts', 'Prompt20Toolkit', 'Config', 'agent')) {
    $full = Join-Path $pkgRoot $dir
    if (-not (Test-Path -LiteralPath $full)) { continue }
    $gcFiles += @(Get-ScanFile -Path $full -Extension '.ps1', '.psm1' -Recurse)
}
$gcFiles += @(Get-ChildItem -LiteralPath $pkgRoot -Filter '*.psm1' -File)
foreach ($f in $gcFiles) {
    $gcHits += @(Get-BareGetContentHits -Text ([System.IO.File]::ReadAllText($f.FullName)) -Name $f.Name)
}
Assert-True "Clause 19: every Get-Content in shipped PowerShell names its -Encoding ($($gcFiles.Count) files)" (
    ($gcHits.Count -eq 0) -and ($gcFiles.Count -ge 80)) ($gcHits -join '; ')
foreach ($case in @(
        @{ Hit = $true;  Why = 'a bare read of a JSON file'; Body = '$c = Get-Content $path -Raw | ConvertFrom-Json' },
        @{ Hit = $true;  Why = 'a bare read through an alias'; Body = '$lines = gc $card' },
        @{ Hit = $false; Why = 'a read that names UTF-8'; Body = '$c = Get-Content -LiteralPath $path -Raw -Encoding UTF8' },
        @{ Hit = $false; Why = 'the words in a string'; Body = '$hint = "Get-Content $path"' }
    )) {
    $caseHits = @(Get-BareGetContentHits -Text $case.Body).Count
    Assert-True "Clause 19: the sweep $(if ($case.Hit) { 'finds' } else { 'leaves alone' }) $($case.Why)" (($caseHits -gt 0) -eq $case.Hit) "hits: $caseHits"
}

# -- Clause 20: a path the package computes is read literally -----------------
Write-ClauseProgress 'Clause 20'
# -Path is a wildcard pattern. A hub, a package or a home folder whose name holds
# [ or ] -- "Work [old]" -- is then a pattern that matches nothing: Test-Path says
# false of a card that is there, Get-ChildItem lists no cards, Move-Item throws,
# and a writer that asked "is there a file?" first writes over it. Every path in
# Scripts/ is computed from configuration or a card, never a pattern a person
# typed, so every cmdlet that resolves one is handed it as -LiteralPath. The bind
# is PowerShell's own (StaticParameterBinder), so a positional path counts and an
# alias resolves; a constant path, and a provider path such as env:, cannot hold
# a stranger's bracket and are left alone. A real wildcard enumerates instead:
# Get-ChildItem -LiteralPath <folder> -Filter <pattern>.
$literalResolving = @('Test-Path', 'Get-Content', 'Get-ChildItem', 'Get-Item', 'Resolve-Path', 'Convert-Path',
    'Import-PowerShellDataFile', 'Set-Content', 'Add-Content', 'Clear-Content', 'Copy-Item', 'Move-Item', 'Rename-Item',
    'Remove-Item', 'Set-Location', 'Push-Location', 'Out-File', 'Get-FileHash', 'Select-String', 'Get-ItemProperty', 'Invoke-Item')
# Get-Command for a name that is not a command searches every folder on PATH,
# and Clause 20 asks it of every command name in every file, so each answer is
# kept: by the exact name (ordinal, so 'Del' and 'del' are asked separately, as
# Get-Command would be asked), a hit resolved through its alias, and a miss as
# $null, so a repeated unknown is not searched for again.
$sweepCommandCache = New-Object 'System.Collections.Generic.Dictionary[string,object]' ([System.StringComparer]::Ordinal)
function Resolve-SweepCommand {
    param([string]$Name)
    $found = $null
    if ($sweepCommandCache.TryGetValue($Name, [ref]$found)) { return $found }
    $found = Get-Command $Name -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($found -and $found.CommandType -eq 'Alias') { $found = $found.ResolvedCommand }
    $sweepCommandCache[$Name] = $found
    return $found
}
function Get-NonLiteralPathHits {
    param([string]$Text, [string]$Name = 'body')
    $ast = [System.Management.Automation.Language.Parser]::ParseInput($Text, [ref]$null, [ref]$null)
    $hits = @()
    foreach ($c in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true)) {
        $cn = $c.GetCommandName()
        if (-not $cn) { continue }
        $cmd = Resolve-SweepCommand $cn
        if (-not $cmd -or $literalResolving -notcontains $cmd.Name) { continue }
        $bound = [System.Management.Automation.Language.StaticParameterBinder]::BindCommand($c, $true).BoundParameters
        if ($bound.ContainsKey('LiteralPath')) { continue }
        $key = @('Path', 'FilePath') | Where-Object { $bound.ContainsKey($_) } | Select-Object -First 1
        if (-not $key) { continue }
        $value = $bound[$key].Value
        if ($value -is [System.Management.Automation.Language.StringConstantExpressionAst]) { continue }
        if ($value -is [System.Management.Automation.Language.ExpandableStringExpressionAst] -and
            $value.Value -match '^(?i:env|function|variable|alias):') { continue }
        $hits += "${Name}:$($c.Extent.StartLineNumber) $(($c.Extent.Text -replace '\s+', ' '))"
    }
    return $hits
}

$litHits = @()
foreach ($f in $gcFiles) {
    $litHits += @(Get-NonLiteralPathHits -Text ([System.IO.File]::ReadAllText($f.FullName)) -Name $f.Name)
}
Assert-True "Clause 20: every computed path in shipped PowerShell is handed over as -LiteralPath ($($gcFiles.Count) files)" (
    ($litHits.Count -eq 0) -and ($gcFiles.Count -ge 80)) ($litHits -join '; ')
foreach ($case in @(
        @{ Hit = $true;  Why = 'a positional variable path'; Body = 'if (Test-Path $card) { }' },
        @{ Hit = $true;  Why = 'a named -Path'; Body = '$c = Get-Content -Path $card -Raw -Encoding UTF8' },
        @{ Hit = $true;  Why = 'a path built by Join-Path'; Body = 'Get-ChildItem (Join-Path $hub ''current'') -Filter ''*.md''' },
        @{ Hit = $true;  Why = 'an expandable string holding a folder'; Body = 'Move-Item "$current/$name" $dest' },
        @{ Hit = $true;  Why = 'an alias'; Body = 'del $pidFile -Force' },
        @{ Hit = $true;  Why = 'Out-File''s -FilePath'; Body = '$x | Out-File $log' },
        @{ Hit = $true;  Why = 'a wildcard built on a computed folder'; Body = 'Copy-Item (Join-Path $Source ''*'') $Destination -Recurse' },
        @{ Hit = $false; Why = 'a -LiteralPath'; Body = 'if (Test-Path -LiteralPath $card) { }' },
        @{ Hit = $false; Why = 'the -LP alias of -LiteralPath'; Body = 'Remove-Item -LP $pidFile -Force' },
        @{ Hit = $false; Why = 'a constant path'; Body = 'Test-Path ''./config.local.json''' },
        @{ Hit = $false; Why = 'a provider path'; Body = 'if (Test-Path "env:$name") { }' },
        @{ Hit = $false; Why = 'the words in a string'; Body = '$hint = "Test-Path $card"' },
        @{ Hit = $false; Why = 'a path cmdlet that does not resolve one'; Body = '$p = Join-Path $hub ''current''; New-Item -ItemType Directory -Path $p -Force' }
    )) {
    $caseHits = @(Get-NonLiteralPathHits -Text $case.Body).Count
    Assert-True "Clause 20: the sweep $(if ($case.Hit) { 'finds' } else { 'leaves alone' }) $($case.Why)" (($caseHits -gt 0) -eq $case.Hit) "hits: $caseHits"
}
# The cache answers as Get-Command would: a body read twice reports the same
# hits, a name that is no command is kept as a miss, and a hit as the command.
$cacheBody = "if (Test-Path `$card) { }`nNo-SuchSweepCommand `$card`nif (Test-Path `$other) { }`nNo-SuchSweepCommand `$other"
$cacheFirst = @(Get-NonLiteralPathHits -Text $cacheBody)
$cacheSecond = @(Get-NonLiteralPathHits -Text $cacheBody)
Assert-True "Clause 20: a body read twice reports the same hits from the cache" (($cacheFirst.Count -eq 2) -and (($cacheFirst -join '|') -eq ($cacheSecond -join '|'))) "first: $($cacheFirst -join '; ') second: $($cacheSecond -join '; ')"
$cachedMiss = $null; $cachedHit = $null
$missKept = $sweepCommandCache.TryGetValue('No-SuchSweepCommand', [ref]$cachedMiss)
$hitKept = $sweepCommandCache.TryGetValue('Test-Path', [ref]$cachedHit)
Assert-True "Clause 20: the cache keeps a miss as a miss and a hit as the command" ($missKept -and ($null -eq $cachedMiss) -and $hitKept -and ($cachedHit.Name -eq 'Test-Path')) "miss kept: $missKept; hit: $($cachedHit.Name)"
Assert-True "Clause 20: the cache keys on the exact name, not a folded one" (-not $sweepCommandCache.ContainsKey('test-path')) 'a lowercase key was found without being asked'

# Each sweep's file set holds only its own kinds of file, on the host running it
# (Windows PowerShell 5.1 once let every file into the Clause 19 set).
$gcStray = @($gcFiles | Where-Object { @('.ps1', '.psm1') -notcontains $_.Extension.ToLowerInvariant() })
Assert-True "Clause 19 and 20: the file set holds only .ps1 and .psm1 files ($($gcFiles.Count))" ($gcStray.Count -eq 0) ("stray: " + (($gcStray | Select-Object -First 5 | ForEach-Object { $_.Name }) -join ', '))

# -- Clause 21: a script without a BOM is ASCII --------------------------------
Write-ClauseProgress 'Clause 21'
# Windows PowerShell 5.1 reads a .ps1, .psm1 or .psd1 that has no byte-order mark
# in the system's ANSI code page; 7 reads it as UTF-8. A non-ASCII character in
# such a file is two different scripts: a regex class written with raw symbols
# read, on a Western code page, as ranges in reverse order, and the pattern threw
# on every card. An escape -- a regex's backslash-u, a string's [char]0x2014 --
# reads the same on every host. Two rules. No script anywhere in the package,
# Tests/ included, holds a non-ASCII byte without a BOM. And no SHIPPED script
# holds one at all, except the files named below: each carries a BOM, and its
# non-ASCII is text it prints. The list only shrinks; an entry that has become
# ASCII fails until it is taken off.
$nonAsciiAllowed = @(
    'Scripts/Get-PRComments.ps1',
    'Scripts/Resolve-TierDecision.ps1',
    'Scripts/Send-PRReply.ps1',
    'Scripts/Test-Prerequisites.ps1'
)
$latin1 = [System.Text.Encoding]::GetEncoding(28591)
function Get-NonAsciiScriptState {
    # @{ Bom; Line } for a script's bytes: whether it opens with a UTF-8 BOM, and
    # the first line holding a non-ASCII byte after it (0 for none).
    param([byte[]]$Bytes)
    $bom = ($Bytes.Length -ge 3 -and $Bytes[0] -eq 0xEF -and $Bytes[1] -eq 0xBB -and $Bytes[2] -eq 0xBF)
    $start = 0
    if ($bom) { $start = 3 }
    $text = $latin1.GetString($Bytes, $start, $Bytes.Length - $start)
    $m = [regex]::Match($text, '[^\x00-\x7F]')
    $line = 0
    if ($m.Success) { $line = 1 + @([regex]::Matches($text.Substring(0, $m.Index), "`n")).Count }
    return @{ Bom = $bom; Line = $line }
}

$scriptFiles = @(Get-ScanFile -Path $pkgRoot -Extension '.ps1', '.psm1', '.psd1' -Recurse)
$noBomHits = @()
$shippedHits = @()
$allowedSeen = @{}
foreach ($f in $scriptFiles) {
    $rel = $f.FullName.Substring($pkgRoot.Length).TrimStart('\', '/') -replace '\\', '/'
    $state = Get-NonAsciiScriptState -Bytes ([System.IO.File]::ReadAllBytes($f.FullName))
    if ($state.Line -eq 0) { continue }
    if (-not $state.Bom) { $noBomHits += "${rel}:$($state.Line)" }
    $shipped = ($rel -notmatch '^(Tests|samples)/')
    if ($nonAsciiAllowed -contains $rel) { $allowedSeen[$rel] = $state.Bom; continue }
    if ($shipped) { $shippedHits += "${rel}:$($state.Line)" }
}
$scriptStray = @($scriptFiles | Where-Object { @('.ps1', '.psm1', '.psd1') -notcontains $_.Extension.ToLowerInvariant() })
$scriptExcluded = @($scriptFiles | Where-Object { Test-ScanExcluded -Path $_.FullName })
Assert-True "Clause 21: the file set holds only scripts, and nothing under an excluded folder ($($scriptFiles.Count))" (($scriptStray.Count -eq 0) -and ($scriptExcluded.Count -eq 0)) ("stray: " + ((@($scriptStray) + @($scriptExcluded) | Select-Object -First 5 | ForEach-Object { $_.FullName }) -join ', '))
Assert-True "Clause 21: no script in the package holds a non-ASCII byte without a BOM ($($scriptFiles.Count) files)" (
    ($noBomHits.Count -eq 0) -and ($scriptFiles.Count -ge 150)) ($noBomHits -join '; ')
Assert-True "Clause 21: no shipped script holds a non-ASCII byte, but the $($nonAsciiAllowed.Count) named" (
    $shippedHits.Count -eq 0) ($shippedHits -join '; ')
foreach ($rel in $nonAsciiAllowed) {
    Assert-True "Clause 21: $rel still holds non-ASCII, and carries a BOM" ($allowedSeen.ContainsKey($rel) -and $allowedSeen[$rel]) $(
        if ($allowedSeen.ContainsKey($rel)) { 'no BOM' } else { 'ASCII now, or gone: take it off the list' })
}
$e9 = [System.Text.Encoding]::UTF8.GetBytes("'" + [char]0xE9 + "'")
foreach ($case in @(
        @{ Hit = $false; Why = 'an ASCII script'; Bytes = [System.Text.Encoding]::ASCII.GetBytes("`$a = 1`n`$b = 2") },
        @{ Hit = $false; Why = 'an escape in place of the character'; Bytes = [System.Text.Encoding]::ASCII.GetBytes("'^[\u2600-\uD7FF]'") },
        @{ Hit = $true;  Why = 'a raw accented letter with no BOM'; Bytes = [byte[]](@(0x23, 0x0A) + $e9) },
        @{ Hit = $false; Why = 'the same letter after a BOM'; Bytes = [byte[]](@(0xEF, 0xBB, 0xBF) + $e9) }
    )) {
    $state = Get-NonAsciiScriptState -Bytes $case.Bytes
    $hit = ($state.Line -gt 0 -and -not $state.Bom)
    Assert-True "Clause 21: the sweep $(if ($case.Hit) { 'finds' } else { 'leaves alone' }) $($case.Why)" ($hit -eq $case.Hit) "line $($state.Line), BOM $($state.Bom)"
}
$rawCase = Get-NonAsciiScriptState -Bytes ([byte[]](@(0x23, 0x0A) + $e9))
Assert-True "Clause 21: the sweep names the line" ($rawCase.Line -eq 2) "line $($rawCase.Line)"

# -- Clause 24: a define-once guard asks the function drive ---------------------
# docs/TESTING.md, "Why an import-path guard asks the function drive". A guard
# written `if (-not (Get-Command X -ErrorAction SilentlyContinue)) { . file }`
# that misses sends X through every folder under every PSModulePath root,
# looking for a module that might export it -- web/node_modules included where
# the package root is on the path. `Test-Path Function:\X` gives the same answer
# for a function and searches nothing. Read as an AST: an `if` whose condition
# holds `-not (Get-Command ...)` and whose body defines a function or
# dot-sources a file. A native-tool probe is not a guard: it asks
# Find-P20NativeTool (Scripts/Invoke-TrackerRead.ps1) or names -CommandType
# Application, or its body defines nothing. Clause 24 reads guards, not probes.
#
# The allow-list is the guards that run only when a verb runs, never on the
# import or the bridge's path, each by file and name. It only shrinks: it may
# not grow past its first size, and an entry with no guard left is stale.
Write-ClauseProgress 'Clause 24'
function Get-P20OldGuards {
    param([string]$Text)
    $parsed = [System.Management.Automation.Language.Parser]::ParseInput($Text, [ref]$null, [ref]$null)
    $hits = @()
    foreach ($ifAst in $parsed.FindAll({ param($n) $n -is [System.Management.Automation.Language.IfStatementAst] }, $true)) {
        foreach ($clause in $ifAst.Clauses) {
            $nots = $clause.Item1.FindAll({ param($n)
                    $n -is [System.Management.Automation.Language.UnaryExpressionAst] -and
                    ($n.TokenKind -eq 'Not' -or $n.TokenKind -eq 'Exclaim') -and
                    $n.Child -is [System.Management.Automation.Language.ParenExpressionAst] }, $true)
            foreach ($not in $nots) {
                $asks = @($not.Child.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -eq 'Get-Command' }, $true))
                if ($asks.Count -eq 0) { continue }
                $ask = $asks[0]
                # -CommandType Application is a native-tool probe; any other type still
                # searches the module paths, so it is a guard like the bare form.
                $askText = $ask.Extent.Text
                if ($askText -match '(?i)-CommandType\s*:?\s*[''"]?Application[''"]?(?![\w,])') { continue }
                $name = ''
                for ($i = 1; $i -lt $ask.CommandElements.Count; $i++) {
                    $el = $ask.CommandElements[$i]
                    if ($el -is [System.Management.Automation.Language.CommandParameterAst]) {
                        if ($el.ParameterName -eq 'Name' -and -not $el.Argument -and ($i + 1) -lt $ask.CommandElements.Count) { $name = $ask.CommandElements[$i + 1].Extent.Text; break }
                        if (-not $el.Argument) { $i++ }
                        continue
                    }
                    $name = $el.Extent.Text
                    break
                }
                $defines = @($clause.Item2.FindAll({ param($n)
                            ($n -is [System.Management.Automation.Language.FunctionDefinitionAst]) -or
                            ($n -is [System.Management.Automation.Language.CommandAst] -and $n.InvocationOperator -eq 'Dot') -or
                            ($n -is [System.Management.Automation.Language.CommandAst] -and @('Set-Item', 'New-Item', 'si', 'ni') -contains $n.GetCommandName() -and $n.Extent.Text -match '(?i)\bfunction:') }, $true))
                if ($defines.Count -eq 0) { continue }
                $hits += [PSCustomObject]@{ Line = $ask.Extent.StartLineNumber; Name = $name.Trim("'", '"') }
            }
        }
    }
    return $hits
}
$guardOldReason = 'runs only when its verb runs, never on the import or the bridge path'
$guardOldFirstSize = 89
$guardOldAllowed = @{
    'Scripts/Add-CardImage.ps1|Invoke-P20TrackerRead'              = $guardOldReason
    'Scripts/Add-CardImage.ps1|Get-P20Consts'                      = $guardOldReason
    'Scripts/Add-CardImage.ps1|Get-P20CardIdPattern'               = $guardOldReason
    'Scripts/Add-CardImage.ps1|Set-P20CardLine'                    = $guardOldReason
    'Scripts/Add-SentLine.ps1|Get-P20Consts'                       = $guardOldReason
    'Scripts/Connect-Space.ps1|Get-P20Consts'                      = $guardOldReason
    'Scripts/Connect-Space.ps1|Read-P20LocalConfigJson'            = $guardOldReason
    'Scripts/Corner-Rules.ps1|Select-P20Suggestion'                = $guardOldReason
    'Scripts/Generate-Review.ps1|Read-P20LocalConfigJson'          = $guardOldReason
    'Scripts/Get-AgentPort.ps1|Get-P20Consts'                      = $guardOldReason
    'Scripts/Get-AgentPort.ps1|Write-P20ConfigParseWarning'        = $guardOldReason
    'Scripts/Get-ConfigSchema.ps1|Get-P20HowIWorkStored'           = $guardOldReason
    'Scripts/Get-MilestoneOrder.ps1|Get-P20Consts'                 = $guardOldReason
    'Scripts/Get-MilestoneOrder.ps1|Get-P20CardMilestone'          = $guardOldReason
    'Scripts/Get-MilestoneOrder.ps1|Get-P20CardId'                 = $guardOldReason
    'Scripts/Get-PromptFileStatus.ps1|Get-P20Consts'               = $guardOldReason
    'Scripts/Get-PromptFileStatus.ps1|Resolve-P20Tracker'          = $guardOldReason
    'Scripts/Get-RepoVisibility.ps1|Get-P20Consts'                 = $guardOldReason
    'Scripts/Get-RepoVisibility.ps1|Resolve-P20Tracker'            = $guardOldReason
    'Scripts/Get-RepoVisibility.ps1|Invoke-P20TrackerRead'         = $guardOldReason
    'Scripts/Get-SpaceLifecycle.ps1|Get-P20Consts'                 = $guardOldReason
    'Scripts/Get-SpaceLifecycle.ps1|Write-P20ConfigParseWarning'   = $guardOldReason
    'Scripts/Get-Standup.ps1|Get-P20Consts'                        = $guardOldReason
    'Scripts/Get-Standup.ps1|Resolve-P20HowIWork'                  = $guardOldReason
    'Scripts/Get-Standup.ps1|Test-P20StartWorkLaunch'              = $guardOldReason
    'Scripts/Get-ToolkitLog.ps1|ConvertTo-P20LongPath'             = $guardOldReason
    'Scripts/Get-ToolkitLog.ps1|Write-ConfigJson'                  = $guardOldReason
    'Scripts/Get-ToolkitLog.ps1|Write-P20ConfigParseWarning'       = $guardOldReason
    'Scripts/Get-Triage.ps1|Get-P20Consts'                         = $guardOldReason
    'Scripts/Move-CardFolder.ps1|Get-P20Consts'                    = $guardOldReason
    'Scripts/New-GrowthItem.ps1|Read-P20LocalConfigJson'           = $guardOldReason
    'Scripts/New-GrowthItem.ps1|Get-P20Consts'                     = $guardOldReason
    'Scripts/New-Meeting.ps1|Get-P20Consts'                        = $guardOldReason
    'Scripts/New-Space.ps1|Get-P20Consts'                          = $guardOldReason
    'Scripts/Publish-PullRequest.ps1|Write-ToolkitLog'             = $guardOldReason
    'Scripts/Read-Backlog.ps1|Get-P20Consts'                       = $guardOldReason
    'Scripts/Read-Backlog.ps1|Get-P20MilestoneOrder'               = $guardOldReason
    'Scripts/Read-Backlog.ps1|Read-CardText'                       = $guardOldReason
    'Scripts/Read-CommunicationConfig.ps1|ConvertTo-P20SpaceKeys'  = $guardOldReason
    'Scripts/Read-CommunicationConfig.ps1|Read-P20LocalConfigJson' = $guardOldReason
    'Scripts/Read-DesignTree.ps1|Get-P20Consts'                    = $guardOldReason
    'Scripts/Reminder-Rules.ps1|Get-P20Consts'                     = $guardOldReason
    'Scripts/Reminder-Rules.ps1|Write-CardText'                    = $guardOldReason
    'Scripts/Repair-CardLinks.ps1|Resolve-P20PackageLink'          = $guardOldReason
    'Scripts/Resolve-AgenticPrompt.ps1|Get-P20PromptsRoot'         = $guardOldReason
    'Scripts/Resolve-AgenticPrompt.ps1|Write-P20ConfigParseWarning' = $guardOldReason
    'Scripts/Resolve-BillingWindow.ps1|Get-P20Consts'              = $guardOldReason
    'Scripts/Resolve-CardName.ps1|Get-P20Consts'                   = $guardOldReason
    'Scripts/Resolve-HubConfig.ps1|Write-ConfigJson'               = $guardOldReason
    'Scripts/Resolve-SpaceCheckout.ps1|Get-P20Consts'              = $guardOldReason
    'Scripts/Resolve-SpaceCheckout.ps1|Remove-P20TrailingSeparator' = $guardOldReason
    'Scripts/Ritual-Common.ps1|Get-P20Consts'                      = $guardOldReason
    'Scripts/Ritual-Common.ps1|Invoke-P20TrackerRead'              = $guardOldReason
    'Scripts/Set-CardLine.ps1|Write-CardText'                      = $guardOldReason
    'Scripts/Set-CardLine.ps1|Get-P20Consts'                       = $guardOldReason
    'Scripts/Set-Route.ps1|Get-P20ModelForSize'                    = $guardOldReason
    'Scripts/Show-ConfigHelp.ps1|Write-P20ConfigParseWarning'      = $guardOldReason
    'Scripts/Standup-Remind.ps1|Get-P20Consts'                     = $guardOldReason
    'Scripts/Standup-Rules.ps1|Get-P20Consts'                      = $guardOldReason
    'Scripts/Standup-Rules.ps1|Resolve-P20Tracker'                 = $guardOldReason
    'Scripts/Standup-Rules.ps1|Get-P20CardId'                      = $guardOldReason
    'Scripts/Standup-Rules.ps1|Test-P20CardBillable'               = $guardOldReason
    'Scripts/Standup-Rules.ps1|Get-P20TeamSize'                    = $guardOldReason
    'Scripts/Start-Agent.ps1|Get-AgentPortListenerIds'             = $guardOldReason
    'Scripts/Start-Agent.ps1|Get-AgentProcessName'                 = $guardOldReason
    'Scripts/Start-Agent.ps1|Get-AgentHealthReport'                = $guardOldReason
    'Scripts/Start-Agent.ps1|Stop-AgentProcess'                    = $guardOldReason
    'Scripts/Start-Web.ps1|Test-BrowserAllowed'                    = $guardOldReason
    'Scripts/Start-Web.ps1|Open-WebBrowser'                        = $guardOldReason
    'Scripts/Start-Web.ps1|Get-WebPortListenerIds'                 = $guardOldReason
    'Scripts/Start-Web.ps1|Get-WebChildProcessIds'                 = $guardOldReason
    'Scripts/Start-Web.ps1|Get-WebProcessName'                     = $guardOldReason
    'Scripts/Start-Web.ps1|Test-WebListenerIsOurs'                 = $guardOldReason
    'Scripts/Start-Web.ps1|Stop-WebProcessTree'                    = $guardOldReason
    'Scripts/Start-Web.ps1|Test-DockerAvailable'                   = $guardOldReason
    'Scripts/Start-Web.ps1|Invoke-WebComposeDown'                  = $guardOldReason
    'Scripts/Suggest-Rules.ps1|Get-P20Consts'                      = $guardOldReason
    'Scripts/Suggest-Rules.ps1|Get-P20IssueLabelNames'             = $guardOldReason
    'Scripts/Suggest-Rules.ps1|Get-P20TriageWho'                   = $guardOldReason
    'Scripts/Switch-Mode.ps1|Write-P20ConfigParseWarning'          = $guardOldReason
    'Scripts/Test-Prerequisites.ps1|Get-P20Consts'                 = $guardOldReason
    'Scripts/Test-Prerequisites.ps1|Read-P20LocalConfigJson'       = $guardOldReason
    'Scripts/Test-TrackerSignIn.ps1|Get-P20Consts'                 = $guardOldReason
    'Scripts/TestAll-Isolated.ps1|Get-P20Consts'                   = $guardOldReason
    'Scripts/TestAll-Isolated.ps1|Get-P20TestVenvHomeName'         = $guardOldReason
    'Scripts/TestAll-Rules.ps1|Get-P20Consts'                      = $guardOldReason
    'Scripts/TestAll-Rules.ps1|Get-P20TestHistoryDir'              = $guardOldReason
    'Scripts/TestAll-Rules.ps1|Invoke-P20TrackerRead'              = $guardOldReason
    'Scripts/Triage-Rules.ps1|Get-P20StandupWorkers'               = $guardOldReason
}
$guardOldFiles = @(Get-ChildItem (Join-Path $pkgRoot 'Scripts') -Filter '*.ps1' -Recurse -File) +
    @(Get-Item -LiteralPath (Join-Path $pkgRoot 'utilities.psm1')) +
    @(Get-ChildItem (Join-Path $pkgRoot 'Config') -Filter '*.ps1' -File)
$guardOldHits = @()
$guardOldSeen = @{}
foreach ($f in $guardOldFiles) {
    $rel = Get-RelPath $f
    foreach ($g in @(Get-P20OldGuards ([System.IO.File]::ReadAllText($f.FullName)))) {
        $key = "$rel|$($g.Name)"
        if ($guardOldAllowed.ContainsKey($key)) { $guardOldSeen[$key] = $true; continue }
        $guardOldHits += "${rel}:$($g.Line) $($g.Name)"
    }
}
$guardOldDetail = "read $($guardOldFiles.Count) files"
if ($guardOldHits.Count -gt 0) {
    $guardOldDetail = "ask the function drive, if (-not (Test-Path Function:\<Name>)), or for a native tool Find-P20NativeTool: " + ($guardOldHits -join '; ')
}
Assert-True "Clause 24: no define-once guard off the allow-list asks Get-Command" (($guardOldHits.Count -eq 0) -and ($guardOldFiles.Count -ge 120)) $guardOldDetail
$guardOldStale = @($guardOldAllowed.Keys | Where-Object { -not $guardOldSeen.ContainsKey($_) } | Sort-Object)
Assert-True "Clause 24: every allow-list entry is still a guard of the old kind (a moved one leaves the list)" ($guardOldStale.Count -eq 0) ("stale: " + ($guardOldStale -join ', '))
Assert-True "Clause 24: the allow-list only shrinks: $($guardOldAllowed.Count) of its first $guardOldFirstSize" ($guardOldAllowed.Count -le $guardOldFirstSize) "lower the list, never raise the size"
Assert-True "Clause 24: every entry gives why it may stay" (@($guardOldAllowed.Values | Where-Object { $_ -ne $guardOldReason }).Count -eq 0) 'an entry carries another reason'

# The sweep's own cases.
$guardOldCases = @(
    @{ Hit = $true;  Why = 'a guard that dot-sources behind Get-Command'; Body = "if (-not (Get-Command Get-P20Consts -ErrorAction SilentlyContinue)) {`n    . (Join-Path `$PSScriptRoot 'Get-Consts.ps1')`n}" }
    @{ Hit = $true;  Why = 'a guard that defines a function behind Get-Command'; Body = "if (-not (Get-Command Stop-Thing -ErrorAction SilentlyContinue)) { function Stop-Thing { } }" }
    @{ Hit = $true;  Why = 'a guard that names -Name'; Body = "if (-not (Get-Command -Name Get-P20Consts -ErrorAction SilentlyContinue)) { . `$f }" }
    @{ Hit = $false; Why = 'the same guard asking the function drive'; Body = "if (-not (Test-Path Function:\Get-P20Consts)) { . (Join-Path `$PSScriptRoot 'Get-Consts.ps1') }" }
    @{ Hit = $false; Why = 'a native-tool probe through Find-P20NativeTool'; Body = "if (-not (Find-P20NativeTool gh)) { Write-CliError -Message 'no gh' -Hint 'install it'; exit 2 }" }
    @{ Hit = $true;  Why = 'a guard that names -CommandType Function, which still searches'; Body = "if (-not (Get-Command Get-P20Consts -CommandType Function -ErrorAction SilentlyContinue)) { . `$f }" }
    @{ Hit = $true;  Why = 'a guard that names -CommandType Application, Function'; Body = "if (-not (Get-Command Get-P20Consts -CommandType Application, Function -ErrorAction SilentlyContinue)) { . `$f }" }
    @{ Hit = $false; Why = 'a native-tool probe that names -CommandType Application'; Body = "if (-not (Get-Command npm -CommandType Application -ErrorAction SilentlyContinue)) { . `$f }" }
    @{ Hit = $false; Why = 'a probe whose body defines nothing'; Body = "if (-not (Get-Command gh -ErrorAction SilentlyContinue)) { Write-CliError -Message 'no gh' -Hint 'install it'; exit 2 }" }
    @{ Hit = $false; Why = 'a comment that names the old guard'; Body = "# if (-not (Get-Command X -ErrorAction SilentlyContinue)) { . `$f }" }
)
foreach ($case in $guardOldCases) {
    $caseHits = @(Get-P20OldGuards $case.Body).Count
    Assert-True "Clause 24: the sweep $(if ($case.Hit) { 'finds' } else { 'leaves alone' }) $($case.Why)" (($caseHits -gt 0) -eq $case.Hit) "hits: $caseHits"
}
$guardOldLine = @(Get-P20OldGuards "`$a = 1`n`$b = 2`nif (-not (Get-Command Get-P20Planted -ErrorAction SilentlyContinue)) { . `$f }")
Assert-True "Clause 24: the sweep names the line and the name" (($guardOldLine.Count -eq 1) -and ($guardOldLine[0].Line -eq 3) -and ($guardOldLine[0].Name -eq 'Get-P20Planted')) ("got: " + (($guardOldLine | ForEach-Object { "$($_.Line) $($_.Name)" }) -join ', '))

# Find-P20NativeTool turns module autoload off for its one lookup and puts the
# caller's state back exactly, in a fresh child: unset stays unset, a value
# stays that value, whether the tool is found or not.
$nativeReader = Join-Path (Join-Path $pkgRoot 'Scripts') 'Invoke-TrackerRead.ps1'
$nativeScratch = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-native-" + [guid]::NewGuid().ToString('N'))
try {
    $null = New-Item -ItemType Directory -Force -Path $nativeScratch
    $cmdTool = 'p20probe' + [guid]::NewGuid().ToString('N').Substring(0, 8)
    [System.IO.File]::WriteAllText((Join-Path $nativeScratch "$cmdTool.cmd"), "@echo off`r`necho ok`r`n")
    # A stand-in claude application in a folder of its own, and an empty folder:
    # the launch rule is read with each alone on the PATH.
    $claudeDir = Join-Path $nativeScratch 'with-claude'
    $emptyDir = Join-Path $nativeScratch 'empty'
    $null = New-Item -ItemType Directory -Force -Path $claudeDir
    $null = New-Item -ItemType Directory -Force -Path $emptyDir
    if ($IsWindows -or ($PSVersionTable.PSEdition -eq 'Desktop')) {
        [System.IO.File]::WriteAllText((Join-Path $claudeDir 'claude.cmd'), "@echo off`r`necho ok`r`n")
    }
    else {
        $claudeStub = Join-Path $claudeDir 'claude'
        [System.IO.File]::WriteAllText($claudeStub, "#!/bin/sh`necho ok`n")
        & chmod +x $claudeStub
    }
    $launchRule = Join-Path (Join-Path $pkgRoot 'Scripts') 'Test-StartWorkLaunch.ps1'
    $q = { param($s) $s -replace "'", "''" }
    $nativeCmd = @"
. '$(& $q $nativeReader)'
`$env:PATH = '$(& $q $nativeScratch)' + [System.IO.Path]::PathSeparator + `$env:PATH
foreach (`$state in @('unset', 'All', 'ModuleQualified')) {
    if (`$state -eq 'unset') { Remove-Item -LiteralPath 'Variable:\global:PSModuleAutoLoadingPreference' -Force -ErrorAction SilentlyContinue }
    else { `$global:PSModuleAutoLoadingPreference = `$state }
    foreach (`$tool in @('git', 'No-SuchP20NativeTool')) {
        `$got = Find-P20NativeTool `$tool
        `$now = 'unset'
        if (Test-Path -LiteralPath 'Variable:\global:PSModuleAutoLoadingPreference') { `$now = [string]`$global:PSModuleAutoLoadingPreference }
        `$kind = ''
        if (`$got) { `$kind = [string]`$got.CommandType }
        Write-Output ('NATIVE|' + `$state + '|' + `$tool + '|' + `$now + '|' + `$kind)
    }
}
Remove-Item -LiteralPath 'Variable:\global:PSModuleAutoLoadingPreference' -Force -ErrorAction SilentlyContinue
`$WhatIfPreference = `$true
`$null = Find-P20NativeTool 'No-SuchP20NativeTool'
`$WhatIfPreference = `$false
`$whatIfNow = 'unset'
if (Test-Path -LiteralPath 'Variable:\global:PSModuleAutoLoadingPreference') { `$whatIfNow = [string]`$global:PSModuleAutoLoadingPreference }
Write-Output ('WHATIF|' + `$whatIfNow)
`$cmd = Find-P20NativeTool '$cmdTool'
`$cmdKind = ''
if (`$cmd) { `$cmdKind = [string]`$cmd.CommandType + ':' + [System.IO.Path]::GetExtension(`$cmd.Source) }
Write-Output ('CMDTOOL|' + `$cmdKind)
. '$(& $q $launchRule)'
function global:claude { 'a profile wrapper' }
`$env:PATH = '$(& $q $claudeDir)'
Write-Output ('LAUNCH|function|' + (Test-P20StartWorkLaunch) + '|' + [string](Find-P20NativeTool claude).CommandType)
`$env:PATH = '$(& $q $emptyDir)'
Write-Output ('LAUNCH|function-alone|' + (Test-P20StartWorkLaunch))
Remove-Item -LiteralPath 'Function:\claude' -Force
Set-Alias -Name claude -Value Write-Output -Scope Global
`$env:PATH = '$(& $q $claudeDir)'
Write-Output ('LAUNCH|alias|' + (Test-P20StartWorkLaunch))
"@
    $nativeOut = @(Invoke-P20TestHost -Command $nativeCmd -NonInteractive | ForEach-Object { "$_" })
    foreach ($state in @('unset', 'All', 'ModuleQualified')) {
        foreach ($tool in @('git', 'No-SuchP20NativeTool')) {
            $row = @($nativeOut | Where-Object { $_ -like "NATIVE|$state|$tool|*" })
            $parts = @()
            if ($row.Count -eq 1) { $parts = $row[0].Split('|') }
            $wantKind = ''
            if ($tool -eq 'git') { $wantKind = 'Application' }
            Assert-True "Clause 24: Find-P20NativeTool for $(if ($tool -eq 'git') { 'a tool that is there' } else { 'a tool that is not' }) leaves the autoload preference $(if ($state -eq 'unset') { 'unset' } else { "at $state" })" (
                ($parts.Count -eq 5) -and ($parts[3] -ceq $state) -and ($parts[4] -eq $wantKind)) ("child said: " + ($nativeOut -join ' / '))
        }
    }
    Assert-True "Clause 24: Find-P20NativeTool under -WhatIf still removes the preference it set (a verb run with -WhatIf calls it)" (
        @($nativeOut | Where-Object { $_ -ceq 'WHATIF|unset' }).Count -eq 1) ("child said: " + ($nativeOut -join ' / '))
    Assert-True "Clause 24: StartWork's launch rule finds claude on the PATH when a profile defines a claude function too" (
        @($nativeOut | Where-Object { $_ -ceq 'LAUNCH|function|True|Function' }).Count -eq 1) ("child said: " + ($nativeOut -join ' / '))
    Assert-True "Clause 24: and a claude function with no claude on the PATH is not a launch" (
        @($nativeOut | Where-Object { $_ -ceq 'LAUNCH|function-alone|False' }).Count -eq 1) ("child said: " + ($nativeOut -join ' / '))
    Assert-True "Clause 24: StartWork's launch rule finds claude on the PATH when a profile defines a claude alias too" (
        @($nativeOut | Where-Object { $_ -ceq 'LAUNCH|alias|True' }).Count -eq 1) ("child said: " + ($nativeOut -join ' / '))
    if ($IsWindows -or ($PSVersionTable.PSEdition -eq 'Desktop')) {
        $cmdRow = @($nativeOut | Where-Object { $_ -like 'CMDTOOL|*' })
        Assert-True "Clause 24: Find-P20NativeTool finds a .cmd on the PATH as an application (az is one)" (
            ($cmdRow.Count -eq 1) -and ($cmdRow[0] -eq 'CMDTOOL|Application:.cmd')) ("child said: " + ($nativeOut -join ' / '))
    }
    else {
        Write-Host "  SKIP  Clause 24: a .cmd found as an application -- Windows only" -ForegroundColor DarkGray
    }
}
catch {
    Assert-True 'Clause 24: the native-tool case ran to the end without a terminating error' $false $_.Exception.Message
}
finally {
    Remove-Item -LiteralPath $nativeScratch -Recurse -Force -ErrorAction SilentlyContinue
}

# -- Clause 25: a hub folder is listed through Get-P20HubFiles -----------------
# docs/hub/README.md, "The hub's folders are read in place, by one rule in both
# halves". This clause covers folder listings only, not single-file reads.
# A listing of a folder the disk gives as it is, in a script, finds or counts a
# card the board does not show when the folder, or a card in it, is a link that
# leads out of the hub; Get-P20HubFiles (Scripts/Resolve-HubLink.ps1) is the one
# listing that applies the rule. Read as an AST: a command that is Get-ChildItem
# (or an alias of it) on a folder, and a call of a .NET listing member --
# GetFiles, GetDirectories, GetFileSystemEntries, GetFileSystemInfos and their
# Enumerate twins -- on anything. A drive that is not a folder (Env:, Function:,
# Variable:, Alias:) is not a listing.
#
# The allow-list is the listings that are not of the hub (the log files, the
# Claude session files, the sample hub and the new hub's folder, the installer, the
# package's own folders) and the deliberate ones, each by file with its count. It
# is a frozen list: the files and counts below are asserted equal to a literal, so
# a listing that moves from one file to another shows in the diff, a count is the
# exact number there now, and an entry with fewer listings left than its count is
# stale. It only shrinks.
Write-ClauseProgress 'Clause 25'
function Get-P20DirectListings {
    param([string]$Text)
    $parsed = [System.Management.Automation.Language.Parser]::ParseInput($Text, [ref]$null, [ref]$null)
    $hits = @()
    $listers = @('Get-ChildItem', 'gci', 'ls', 'dir')
    $members = @('GetFiles', 'GetDirectories', 'GetFileSystemEntries', 'GetFileSystemInfos', 'EnumerateFiles', 'EnumerateDirectories', 'EnumerateFileSystemEntries', 'EnumerateFileSystemInfos')
    foreach ($cmd in $parsed.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true)) {
        $name = $cmd.GetCommandName()
        if ($name -and $name.Contains('\')) { $name = $name.Substring($name.LastIndexOf('\') + 1) }
        if (-not $name -or $listers -notcontains $name) { continue }
        # The drive check reads the PATH argument only: -Path / -LiteralPath, else the first
        # positional. A -Filter 'Env:*' on a hub folder is a listing of that folder.
        $switches = @('File', 'Directory', 'Force', 'Recurse', 'Hidden', 'ReadOnly', 'System', 'Name', 'FollowSymlink', 'Attributes_')
        $pathArg = $null
        $named = $false
        for ($i = 1; $i -lt $cmd.CommandElements.Count; $i++) {
            $el = $cmd.CommandElements[$i]
            if ($el -is [System.Management.Automation.Language.CommandParameterAst]) {
                $pn = $el.ParameterName
                $isPath = ('Path', 'LiteralPath', 'PSPath', 'LP') -contains $pn
                if ($el.Argument) { if ($isPath) { $pathArg = $el.Argument.Extent.Text; $named = $true } }
                elseif ($isPath -and ($i + 1) -lt $cmd.CommandElements.Count) { $pathArg = $cmd.CommandElements[$i + 1].Extent.Text; $named = $true; $i++ }
                elseif ($switches -notcontains $pn) { $i++ }
                continue
            }
            if (-not $named -and $null -eq $pathArg) { $pathArg = $el.Extent.Text }
        }
        if ($pathArg -and $pathArg.Trim("'", '"') -match '(?i)^(Env|Function|Variable|Alias|HKLM|HKCU|Cert):') { continue }
        $hits += [PSCustomObject]@{ Line = $cmd.Extent.StartLineNumber; Name = $name }
    }
    foreach ($call in $parsed.FindAll({ param($n) $n -is [System.Management.Automation.Language.InvokeMemberExpressionAst] }, $true)) {
        $member = $call.Member.Extent.Text
        if ($members -notcontains $member) { continue }
        $hits += [PSCustomObject]@{ Line = $call.Extent.StartLineNumber; Name = $member }
    }
    return $hits
}
$listReasonNotHub = 'not a listing of the hub'
$listReasonDeliberate = 'a deliberate listing'
$listReasonMixed = 'Claude session files (not of the hub), and the no-hub fallback for the hub''s usage/ folder (deliberate)'
$listAllowed = @{
    'Scripts/Get-DailyDashboard.ps1'      = @{ Count = 1; Reason = $listReasonNotHub }
    'Scripts/Get-ToolkitLog.ps1'          = @{ Count = 1; Reason = $listReasonNotHub }
    'utilities.psm1'                      = @{ Count = 4; Reason = $listReasonNotHub }
    'Scripts/Read-ClaudeUsage.ps1'        = @{ Count = 5; Reason = $listReasonMixed }
    'Scripts/Start-Toolkit.ps1'           = @{ Count = 3; Reason = $listReasonNotHub }
    'Scripts/Get-SampleCoverGaps.ps1'     = @{ Count = 2; Reason = $listReasonNotHub }
    'Scripts/Install-ToolkitAutoload.ps1' = @{ Count = 2; Reason = $listReasonNotHub }
    'Scripts/Set-Staff.ps1'               = @{ Count = 1; Reason = $listReasonNotHub }
    'Scripts/Start-Work.ps1'              = @{ Count = 1; Reason = $listReasonNotHub }
    'Scripts/TestAll-Isolated.ps1'        = @{ Count = 1; Reason = $listReasonNotHub }
    'Scripts/Fold-Changelog.ps1'          = @{ Count = 1; Reason = $listReasonNotHub }
    'Scripts/Get-OptionalSurfaces.ps1'    = @{ Count = 1; Reason = $listReasonNotHub }
    'Scripts/Resolve-CardName.ps1'        = @{ Count = 1; Reason = $listReasonDeliberate }
    'Scripts/Add-CardImage.ps1'           = @{ Count = 1; Reason = $listReasonDeliberate }
    'Scripts/Read-DesignTree.ps1'         = @{ Count = 1; Reason = $listReasonDeliberate }
    'Scripts/Read-BurnReadings.ps1'       = @{ Count = 1; Reason = $listReasonDeliberate }
    'Scripts/Set-WorkReview.ps1'          = @{ Count = 2; Reason = $listReasonDeliberate }
    'Scripts/Resolve-HubLink.ps1'         = @{ Count = 2; Reason = $listReasonDeliberate }
    'Scripts/Backfill-CardStamps.ps1'     = @{ Count = 1; Reason = $listReasonDeliberate }
}
# The frozen list: file|count, exactly. Moving a listing to another file, or adding one, changes this literal.
$listFrozen = @(
    'Scripts/Add-CardImage.ps1|1', 'Scripts/Backfill-CardStamps.ps1|1', 'Scripts/Fold-Changelog.ps1|1',
    'Scripts/Get-DailyDashboard.ps1|1', 'Scripts/Get-OptionalSurfaces.ps1|1', 'Scripts/Get-SampleCoverGaps.ps1|2',
    'Scripts/Get-ToolkitLog.ps1|1', 'Scripts/Install-ToolkitAutoload.ps1|2', 'Scripts/Read-BurnReadings.ps1|1',
    'Scripts/Read-ClaudeUsage.ps1|5', 'Scripts/Read-DesignTree.ps1|1', 'Scripts/Resolve-CardName.ps1|1',
    'Scripts/Resolve-HubLink.ps1|2', 'Scripts/Set-Staff.ps1|1', 'Scripts/Set-WorkReview.ps1|2',
    'Scripts/Start-Toolkit.ps1|3', 'Scripts/Start-Work.ps1|1', 'Scripts/TestAll-Isolated.ps1|1', 'utilities.psm1|4'
)
$listFiles = @(Get-ChildItem (Join-Path $pkgRoot 'Scripts') -Filter '*.ps1' -Recurse -File) +
    @(Get-Item -LiteralPath (Join-Path $pkgRoot 'utilities.psm1')) +
    @(Get-ChildItem (Join-Path $pkgRoot 'Prompt20Toolkit') -Filter '*.psm1' -File) +
    @(Get-ChildItem (Join-Path $pkgRoot 'Config') -Filter '*.ps1' -File)
$listHits = @()
$listStale = @()
foreach ($f in $listFiles) {
    $rel = Get-RelPath $f
    $found = @(Get-P20DirectListings ([System.IO.File]::ReadAllText($f.FullName)))
    $allowed = 0
    if ($listAllowed.ContainsKey($rel)) { $allowed = [int]$listAllowed[$rel].Count }
    if ($found.Count -gt $allowed) {
        foreach ($h in ($found | Select-Object -Skip $allowed)) { $listHits += "${rel}:$($h.Line) $($h.Name)" }
    }
    elseif ($found.Count -lt $allowed) { $listStale += "$rel (lists $($found.Count), allowed $allowed)" }
}
foreach ($k in @($listAllowed.Keys)) { if (-not (Test-Path -LiteralPath (Join-Path $pkgRoot $k))) { $listStale += "$k (no such file)" } }
$listDetail = "read $($listFiles.Count) files"
if ($listHits.Count -gt 0) {
    $listDetail = "list a hub folder through Get-P20HubFiles (Scripts/Resolve-HubLink.ps1); a listing that is not of the hub, or is deliberate, goes on the allow-list with its reason: " + ($listHits -join '; ')
}
Assert-True "Clause 25: no direct folder listing off the allow-list in Scripts/, Config/ or the module" (($listHits.Count -eq 0) -and ($listFiles.Count -ge 120)) $listDetail
Assert-True "Clause 25: every allow-list entry still lists as many folders as it says (a moved one leaves the list)" ($listStale.Count -eq 0) ("stale: " + ($listStale -join ', '))
$listNow = @($listAllowed.Keys | Sort-Object | ForEach-Object { "$_|$($listAllowed[$_].Count)" })
$listWas = @($listFrozen | Sort-Object)
Assert-True "Clause 25: the allow-list is the frozen list, file by file and count by count ($($listAllowed.Count) files)" (($listNow -join ';') -ceq ($listWas -join ';')) ("now: " + ($listNow -join ', '))
Assert-True "Clause 25: every entry gives why it may stay" (@($listAllowed.Values | Where-Object { $_.Reason -ne $listReasonNotHub -and $_.Reason -ne $listReasonDeliberate -and $_.Reason -ne $listReasonMixed }).Count -eq 0) 'an entry carries another reason'

# The sweep's own cases.
$listCases = @(
    @{ Hit = $true;  Why = 'Get-ChildItem on a folder'; Body = "`$x = Get-ChildItem -LiteralPath `$dir -File" }
    @{ Hit = $true;  Why = 'an alias of Get-ChildItem'; Body = "`$x = gci `$dir" }
    @{ Hit = $true;  Why = 'a static GetFiles call'; Body = "`$x = [System.IO.Directory]::GetFiles(`$dir)" }
    @{ Hit = $true;  Why = 'a static GetFileSystemEntries call'; Body = "`$x = [System.IO.Directory]::GetFileSystemEntries(`$dir)" }
    @{ Hit = $true;  Why = 'an instance EnumerateFiles call'; Body = "`$x = (Get-Item `$dir).EnumerateFiles()" }
    @{ Hit = $false; Why = 'a listing of a drive that is not a folder'; Body = "`$x = Get-ChildItem Env:" }
    @{ Hit = $false; Why = 'a listing of a drive named with -Path'; Body = "`$x = Get-ChildItem -Path Env: -Force" }
    @{ Hit = $true;  Why = 'a module-qualified Get-ChildItem'; Body = "`$x = Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath `$dir" }
    @{ Hit = $true;  Why = 'a folder listed with a filter that looks like a drive'; Body = "`$x = Get-ChildItem -LiteralPath `$dir -Filter 'Env:*'" }
    @{ Hit = $false; Why = 'the hub listing'; Body = "`$x = (Get-P20HubFiles -Folder `$dir -Root `$root).Files" }
    @{ Hit = $false; Why = 'a comment that names Get-ChildItem'; Body = "# Get-ChildItem -LiteralPath `$dir`n`$x = 1" }
    @{ Hit = $false; Why = 'a string that names GetFiles'; Body = "`$x = 'call [System.IO.Directory]::GetFiles(dir)'" }
    @{ Hit = $false; Why = 'a single-file read'; Body = "`$x = [System.IO.File]::ReadAllText(`$path)" }
)
foreach ($case in $listCases) {
    $caseHits = @(Get-P20DirectListings $case.Body).Count
    Assert-True "Clause 25: the sweep $(if ($case.Hit) { 'finds' } else { 'leaves alone' }) $($case.Why)" (($caseHits -gt 0) -eq $case.Hit) "hits: $caseHits"
}
$listLine = @(Get-P20DirectListings "`$a = 1`n`$b = 2`n`$x = Get-ChildItem -LiteralPath `$planted")
Assert-True "Clause 25: the sweep names the line and the name" (($listLine.Count -eq 1) -and ($listLine[0].Line -eq 3) -and ($listLine[0].Name -eq 'Get-ChildItem')) ("got: " + (($listLine | ForEach-Object { "$($_.Line) $($_.Name)" }) -join ', '))

# -- Clause 26: a wrapper takes a number as a string ---------------------------
# AGENTS.md, "The refusal contract". A [int] or [long] parameter that is handed
# 'abc' fails at parameter binding, which a function cannot catch: the shell gets one
# raw red line, nothing is logged and $LASTEXITCODE stays 0. A wrapper a person
# types therefore declares the number a [string], and Resolve-P20NumberArguments
# (Scripts/Invoke-CommandScript.ps1) checks it, states the refusal and hands the
# script the typed value. Read as an AST: a wrapper is a `function global:` that is
# a command's target -- a value of the command table in utilities.psm1, or of a
# module's Config/*.commands.psd1 Commands table -- and any parameter of it typed
# int, long, int32, int64, a uint, double, decimal, single, short or byte fails,
# by file and line. A helper that is no command's target is exempt.
Write-ClauseProgress 'Clause 26'
function Test-P20NumberTypeName {
    # A number, an array of numbers, or a Nullable of one, in any spelling of the name.
    param($TypeName)
    $numeric = '^(system\.)?(int|long|int16|int32|int64|uint16|uint32|uint64|uint|ulong|ushort|short|byte|sbyte|double|single|float|decimal|bigint|numerics\.biginteger|intptr|uintptr|nint|nuint)$'
    if ($TypeName -is [System.Management.Automation.Language.ArrayTypeName]) { return (Test-P20NumberTypeName $TypeName.ElementType) }
    if ($TypeName -is [System.Management.Automation.Language.GenericTypeName]) {
        foreach ($arg in $TypeName.GenericArguments) { if (Test-P20NumberTypeName $arg) { return $true } }
        return $false
    }
    return ($TypeName.Name -match $numeric)
}
function Get-P20TypedNumberParameters {
    param([string]$Text, [string[]]$Targets)
    $parsed = [System.Management.Automation.Language.Parser]::ParseInput($Text, [ref]$null, [ref]$null)
    $hits = @()
    foreach ($fn in $parsed.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) {
        $fnName = $fn.Name -replace '^(global|script):', ''
        if ($Targets -notcontains $fnName) { continue }
        # Parameters come from a param() block or from the function's own line: function X([int]$n) { }
        $params = @()
        if ($fn.Body.ParamBlock) { $params += $fn.Body.ParamBlock.Parameters }
        if ($fn.Parameters) { $params += $fn.Parameters }
        foreach ($prm in $params) {
            foreach ($attr in $prm.Attributes) {
                if ($attr -is [System.Management.Automation.Language.TypeConstraintAst] -and (Test-P20NumberTypeName $attr.TypeName)) {
                    $hits += [PSCustomObject]@{ Line = $prm.Extent.StartLineNumber; Function = $fnName; Parameter = $prm.Name.VariablePath.UserPath; Type = $attr.TypeName.Extent.Text }
                }
            }
        }
    }
    return $hits
}
$numModuleText = [System.IO.File]::ReadAllText((Join-Path $pkgRoot 'utilities.psm1'))
$numTargets = @([regex]::Matches($numModuleText, "(?m)^\s*'[A-Za-z0-9]+'\s*=\s*'([A-Za-z]+-P20[A-Za-z]+)'") | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
$numModuleFiles = @(Get-ChildItem (Join-Path $pkgRoot 'Config') -Filter '*.commands.psd1' -File)
foreach ($psd in $numModuleFiles) {
    $data = Import-PowerShellDataFile -LiteralPath $psd.FullName
    foreach ($v in $data.Commands.Values) { $numTargets += [string]$v }
}
$numTargets = @($numTargets | Sort-Object -Unique)
$numFiles = @(Get-Item -LiteralPath (Join-Path $pkgRoot 'utilities.psm1')) + @(Get-ChildItem (Join-Path $pkgRoot 'Config') -Filter '*.commands.ps1' -File)
$numHits = @()
foreach ($f in $numFiles) {
    foreach ($h in @(Get-P20TypedNumberParameters ([System.IO.File]::ReadAllText($f.FullName)) $numTargets)) {
        $numHits += "$(Get-RelPath $f):$($h.Line) $($h.Function) -$($h.Parameter) is [$($h.Type)]"
    }
}
$numDetail = "read $($numFiles.Count) files, $($numTargets.Count) command targets"
if ($numHits.Count -gt 0) {
    $numDetail = "declare the parameter [string] and check it with Resolve-P20NumberArguments (Scripts/Invoke-CommandScript.ps1): " + ($numHits -join '; ')
}
Assert-True "Clause 26: no command wrapper types a parameter as a number" (($numHits.Count -eq 0) -and ($numTargets.Count -ge 60) -and ($numFiles.Count -ge 2)) $numDetail
$numCases = @(
    @{ Hit = $true;  Why = 'an [int] parameter on a target'; Body = "function global:Do-P20Thing {`n param([int]`$Days)`n}" }
    @{ Hit = $true;  Why = 'a [long] parameter on a target, positional'; Body = "function global:Do-P20Thing {`n param([Parameter(Position = 0)][long]`$Id)`n}" }
    @{ Hit = $true;  Why = 'a [double] parameter on a target'; Body = "function global:Do-P20Thing {`n param([double]`$Ratio = 1)`n}" }
    @{ Hit = $true;  Why = 'an [int[]] parameter on a target'; Body = "function global:Do-P20Thing {`n param([int[]]`$Days)`n}" }
    @{ Hit = $true;  Why = 'a [Nullable[int]] parameter on a target'; Body = "function global:Do-P20Thing {`n param([Nullable[int]]`$Days)`n}" }
    @{ Hit = $true;  Why = 'a [System.Int32] parameter on a target'; Body = "function global:Do-P20Thing {`n param([System.Int32]`$Days)`n}" }
    @{ Hit = $true;  Why = 'a [bigint] parameter on a target'; Body = "function global:Do-P20Thing {`n param([bigint]`$Days)`n}" }
    @{ Hit = $true;  Why = 'a [decimal] parameter on a target'; Body = "function global:Do-P20Thing {`n param([decimal]`$Days)`n}" }
    @{ Hit = $true;  Why = 'a number written on the function line'; Body = "function global:Do-P20Thing([int]`$Days) {`n}" }
    @{ Hit = $false; Why = 'a [string[]] parameter on a target'; Body = "function global:Do-P20Thing {`n param([string[]]`$Days)`n}" }
    @{ Hit = $false; Why = 'a string written on the function line'; Body = "function global:Do-P20Thing([string]`$Days) {`n}" }
    @{ Hit = $false; Why = 'a [string] parameter on a target'; Body = "function global:Do-P20Thing {`n param([string]`$Days)`n}" }
    @{ Hit = $false; Why = 'a [switch] parameter on a target'; Body = "function global:Do-P20Thing {`n param([switch]`$Help)`n}" }
    @{ Hit = $false; Why = 'an [int] parameter on a helper that is no command target'; Body = "function global:Get-P20Helper {`n param([int]`$Days)`n}" }
    @{ Hit = $false; Why = 'an [int] local that is no parameter'; Body = "function global:Do-P20Thing {`n param([string]`$Days)`n [int]`$n = 1`n}" }
)
foreach ($case in $numCases) {
    $caseHits = @(Get-P20TypedNumberParameters $case.Body @('Do-P20Thing')).Count
    Assert-True "Clause 26: the sweep $(if ($case.Hit) { 'finds' } else { 'leaves alone' }) $($case.Why)" (($caseHits -gt 0) -eq $case.Hit) "hits: $caseHits"
}
$numLine = @(Get-P20TypedNumberParameters "`$a = 1`nfunction global:Do-P20Thing {`n param(`n  [string]`$x,`n  [int]`$Days`n )`n}" @('Do-P20Thing'))
Assert-True "Clause 26: the sweep names the line and the parameter" (($numLine.Count -eq 1) -and ($numLine[0].Line -eq 5) -and ($numLine[0].Parameter -eq 'Days')) ("got: " + (($numLine | ForEach-Object { "$($_.Line) $($_.Parameter)" }) -join ', '))

# ── The scan exclusions are relative to the package root ─────────────────────
# A checkout whose own path runs through an excluded name (an agent worktree
# under .claude/worktrees/) must still be read; a decoy INSIDE the tree must not.
$pinBase = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-scan-" + [guid]::NewGuid().ToString('N'))
$pinRoot = Join-Path (Join-Path (Join-Path $pinBase '.dot') 'worktrees') 'pkg'
try {
    foreach ($rel in @('Scripts/a.ps1', 'Scripts/b.ps1', 'web/src/c.ts', 'web/node_modules/x.js')) {
        $pinPath = Join-Path $pinRoot $rel
        New-Item -ItemType Directory -Force -Path (Split-Path $pinPath -Parent) | Out-Null
        Set-Content -LiteralPath $pinPath -Value 'x'
    }
    $pinFiles = @(Get-ChildItem $pinRoot -Recurse -File)
    $pinKept = @($pinFiles | Select-ScannableFile -Root $pinRoot | ForEach-Object { $_.Name } | Sort-Object)
    Assert-True "Scan exclusions: a tree under a .dot/worktrees path is read, the node_modules decoy is not" (
        ($pinKept -join ',') -eq 'a.ps1,b.ps1,c.ts') "kept: $($pinKept -join ', ')"
} catch {
    Assert-True 'the cases ran to the end without a terminating error' $false $_.Exception.Message
} finally {
    Remove-Item -LiteralPath $pinBase -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host ""
Write-Host "  Results: $script:passed/$($script:passed + $script:failed) passed" -ForegroundColor $(if ($script:failed -eq 0) { 'Green' } else { 'Red' })
if ($script:failed -gt 0) {
    Write-Host ""
    foreach ($e in $script:errors) { Write-Host "  $e" -ForegroundColor Red }
}
Write-Host ""

if ($script:failed -gt 0) { exit 1 }
exit 0
