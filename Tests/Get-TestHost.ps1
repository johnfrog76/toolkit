<#
.SYNOPSIS
    The host a suite runs in, for the shells it starts. Dot-source it.

.DESCRIPTION
    Not a suite and not a command.

    A suite that typed `pwsh` for every child ran its verbs in PowerShell 7
    even when the suite itself ran under Windows PowerShell 5.1, so the 5.1
    job proved the suite's own code on 5.1 and every verb it drove on 7. A
    read that only 5.1 gets wrong passed there. A suite that starts its
    children through Invoke-P20TestHost runs them in the host it is running
    in: pwsh under pwsh, powershell.exe under powershell.exe.

        . (Join-Path $PSScriptRoot 'Get-TestHost.ps1')
        $out = Invoke-P20TestHost -Command $cmd -NonInteractive
        $out = Invoke-P20TestHost -File $script -Arguments @('-Sandbox', $box)

    -Command goes as -EncodedCommand: Windows PowerShell 5.1 drops a bare
    double quote from a native command's arguments, and a command holding one
    would reach the child altered. UTF-16 base64 also carries any character,
    so a non-ASCII test value arrives as itself. Output is stdout and stderr
    together, as `2>&1` gave it, and $LASTEXITCODE is the child's.

    Invoke-P20TestGit is the one way a suite calls git, to build a fixture
    repository or read one back. Under Windows PowerShell 5.1 a native
    command's redirected stderr, with 'Stop' in force, throws on its first
    line, and on Windows git warns on stderr about line endings. So a suite
    that wrote `git add -A 2>&1 | Out-Null` stopped there on 5.1 and passed
    on 7. The helper runs git with 'Continue' for the one call and returns
    what it said as text:

        $r = Invoke-P20TestGit -C $repo status --porcelain
        if ($r.Code -ne 0) { ... $r.Lines ... }
        $null = Invoke-P20TestGit -C $repo add -A

    It returns @{ Code; Lines; Out; Err }, the shape Invoke-P20TrackerRead
    gives a script: Lines is stdout and stderr in the order they came, Out
    stdout alone (what `2>$null` kept), Err stderr alone. $LASTEXITCODE is
    left at Code. There is no gate on the arguments: a fixture is not a
    user's input.

    Each argument reaches git as one value, with two things to know.

    PowerShell reads a function's arguments before the function sees them,
    so a bare word is not always one argument. Quote these, and each arrives
    as written:

        '--'            bare, the first one ends the parameters and is dropped
        '-c:x'          bare, it arrives as  -c:  and  x
        '-a.b'          bare, it arrives as  -a   and  .b
        '--format=%h,%s'  bare, the comma splits it in two
        'stash@{0}'     bare, it arrives as  stash@  and  0

        $null = Invoke-P20TestGit -C $repo checkout -q '--' $path

    Clause 23 of Test-Portability.ps1 reads every call under Tests/ and
    fails on one of these written bare.

    Windows PowerShell 5.1, and PowerShell 7 with
    $PSNativeCommandArgumentPassing set to Legacy, build a native command
    line by joining the arguments: an empty one vanishes and a double quote
    inside one is not escaped, and 5.1 wraps 'my dir\' in quotes without
    doubling the backslash at its end. The helper escapes for that host with
    the shipped rule, ConvertTo-P20NativeArgument
    (Scripts/ConvertTo-NativeArgument.ps1, dot-sourced below), which
    Invoke-P20TrackerRead applies too: there is one rule and no copy of it
    here. So '', 'say "hi"' and 'my dir\' arrive as themselves there too.

.NOTES
    PowerShell 5.1 compatible (ASCII only).
#>

# The one rule for a legacy host's arguments, shared with Invoke-P20TrackerRead.
. (Join-Path (Join-Path (Split-Path -Parent $PSScriptRoot) 'Scripts') 'ConvertTo-NativeArgument.ps1')

function Get-P20TestHost {
    <# The running host's own executable: pwsh, or powershell.exe on 5.1. #>
    $exe = ''
    try { $exe = [string](Get-Process -Id $PID).Path } catch { $exe = '' }
    if ($exe -and (Test-Path -LiteralPath $exe)) { return $exe }
    if ($PSVersionTable.PSEdition -eq 'Desktop') { return (Join-Path $PSHOME 'powershell.exe') }
    $found = Get-Command pwsh -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($found) { return $found.Source }
    return 'pwsh'
}

# A child pwsh that dies inside the .NET runtime (SIGSEGV 139, SIGABRT 134)
# is an environment failure, not a verb that returned the wrong code. Under
# parallel load on macOS it happens at a low rate; run alone it does not. The
# row still fails -- nothing is retried or hidden -- but the line says what it
# was, so it is not read as a regression in the verb under test.
function Get-P20RuntimeCrashMessage {
    param([object]$ExitCode)
    $n = 0
    if ($null -eq $ExitCode -or -not [int]::TryParse([string]$ExitCode, [ref]$n)) { return '' }
    if ($n -ne 139 -and $n -ne 134) { return '' }
    return "runtime crash (exit 139/134): the child pwsh exited $n inside the .NET runtime; an environment failure, not the assertion under test"
}

function Write-P20RuntimeCrash {
    # Prints the crash line (not a FAIL line: it is not counted) for a classified code and returns the message,
    # or returns '' and prints nothing for any other code.
    param([object]$ExitCode)
    $msg = Get-P20RuntimeCrashMessage -ExitCode $ExitCode
    if ($msg) { Write-Host "  CRASH $msg" -ForegroundColor Red }
    return $msg
}

function Invoke-P20TestHost {
    param(
        [string]$Command,
        [string]$File,
        [string[]]$Arguments = @(),
        [switch]$NonInteractive,
        [switch]$TextOutput
    )
    # Continue for the one native call: under 5.1, a redirected stderr line with
    # 'Stop' in force throws before the exit code can be read.
    $ErrorActionPreference = 'Continue'
    $exe = Get-P20TestHost
    $hostArgs = @('-NoProfile')
    if ($NonInteractive) { $hostArgs += '-NonInteractive' }
    # With -EncodedCommand the child's warning stream can bypass a redirected stdout;
    # a text output format keeps it in the output the caller reads.
    if ($TextOutput) { $hostArgs += @('-OutputFormat', 'Text') }
    if ($File) {
        $hostArgs += @('-File', $File) + @($Arguments)
    }
    else {
        $encoded = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($Command))
        # Windows takes a command line of 32767 characters; past that the child
        # never starts, so say so rather than fail somewhere stranger.
        if ($encoded.Length -gt 30000) { throw "Invoke-P20TestHost: the command is $($Command.Length) characters, too long for -EncodedCommand; pass a -File." }
        $hostArgs += @('-EncodedCommand', $encoded)
    }
    & $exe @hostArgs 2>&1
    $null = Write-P20RuntimeCrash -ExitCode $LASTEXITCODE
}

function Get-P20TestChildTimeoutSeconds {
    <# How long Invoke-P20TestChild lets one child run before it kills the tree and reports a hang. #>
    return 300
}

function Get-P20TestChildDrainSeconds {
    <# How long Invoke-P20TestChild waits, after the child has exited, for its output to end. #>
    return 15
}

function Get-P20TestChildSettleSeconds {
    <# How long it waits for the reads to finish after it has killed something. #>
    return 5
}

function Stop-P20TestProcessTree {
    # Ends a process and everything it started. Never throws: it is called from a path that is already a failure.
    param([int]$ProcessId, [System.Diagnostics.Process]$Process)
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        if ([System.IO.Path]::DirectorySeparatorChar -eq '\') {
            $null = & taskkill /PID $ProcessId /T /F 2>&1
        }
        elseif ($Process) {
            try { $Process.Kill($true) } catch { $Process.Kill() }
        }
    }
    catch { $null = $_ }
    finally { $ErrorActionPreference = $previous }
    if ($Process) { try { $null = $Process.WaitForExit(5000) } catch { $null = $_ } }
}

function Get-P20TestLeftoverProcess {
    # What a child that has already exited left running, found by the parent PID Windows keeps after the parent
    # is gone, and only those created at or after the child's own start so a reused PID is never taken. Recursive.
    # Windows only; elsewhere a process whose parent has exited is re-parented and there is no link to follow.
    param([int]$ChildId, [datetime]$Since)
    if ([System.IO.Path]::DirectorySeparatorChar -ne '\') { return @() }
    $found = @()
    $queue = New-Object System.Collections.Queue
    $queue.Enqueue($ChildId)
    $seen = @{}
    try {
        while ($queue.Count -gt 0) {
            $parent = [int]$queue.Dequeue()
            foreach ($row in @(Get-CimInstance -ClassName Win32_Process -Filter "ParentProcessId=$parent" -ErrorAction Stop)) {
                if ($seen.ContainsKey([int]$row.ProcessId)) { continue }
                if ($row.CreationDate -and ([datetime]$row.CreationDate) -lt $Since) { continue }
                $seen[[int]$row.ProcessId] = $true
                $found += [PSCustomObject]@{ Id = [int]$row.ProcessId; Name = [string]$row.Name }
                $queue.Enqueue([int]$row.ProcessId)
            }
        }
    }
    catch { $null = $_ }
    return @($found)
}

function ConvertFrom-P20Clixml {
    <#
      A Windows PowerShell 5.1 child whose stderr is redirected writes `#< CLIXML` and then <Objs> documents on it,
      which the native-command processor used to decode and a raw read does not. Rendered the way that path did:
      progress records dropped; string elements (error, warning, verbose, debug) as their text with the _xHHHH_
      escapes decoded, one line per element; any other object by its own ToString, else deserialized. Information
      records are dropped: they repeat what the child wrote to its host, which is already in stdout. Plain text between
      the documents stays, in order. A stderr with no CLIXML in it comes back as it is.
    #>
    param([AllowEmptyString()][string]$Text)
    # The marker is not always first (a nested host can write before it), can repeat, and can be missing
    # from a document that follows plain text: every marker and every line that opens an <Objs> document counts.
    if (-not $Text -or $Text -notmatch '(#< CLIXML|(?m)^\s*<Objs )') { return $Text }
    $decode = {
        param([string]$t)
        [regex]::Replace($t, '_x([0-9A-Fa-f]{4})_', { param($m) [string][char][Convert]::ToInt32($m.Groups[1].Value, 16) })
    }
    $out = New-Object System.Collections.Generic.List[string]
    $render = {
        param([string]$docText)
        $doc = $null
        try { $doc = New-Object System.Xml.XmlDocument; $doc.LoadXml($docText) }
        catch {
            # A control character a value escaped is still refused by the strict reader; a lax one takes it.
            try {
                $settings = New-Object System.Xml.XmlReaderSettings
                $settings.CheckCharacters = $false
                $reader = [System.Xml.XmlReader]::Create((New-Object System.IO.StringReader $docText), $settings)
                try { $doc = New-Object System.Xml.XmlDocument; $doc.Load($reader) } finally { $reader.Close() }
            }
            catch { $out.Add($docText); return }
        }
        foreach ($node in @($doc.DocumentElement.ChildNodes)) {
            if ($node.NodeType -ne 'Element') { continue }
            $stream = [string]$node.GetAttribute('S')
            if ($stream -eq 'progress' -or $stream -eq 'information') { continue }
            $text = ''
            if ($node.LocalName -eq 'S') { $text = & $decode $node.InnerText }
            else {
                foreach ($child in @($node.ChildNodes)) { if ($child.LocalName -eq 'ToString') { $text = & $decode $child.InnerText } }
                if (-not $text) {
                    try {
                        $wrapped = '<Objs Version="1.1.0.1" xmlns="http://schemas.microsoft.com/powershell/2004/04">' + $node.OuterXml + '</Objs>'
                        $text = [string][System.Management.Automation.PSSerializer]::Deserialize($wrapped)
                    }
                    catch { $text = '' }
                }
            }
            if ($text) { foreach ($l in ($text.TrimEnd("`r", "`n") -split "\r?\n")) { $out.Add($l) } }
        }
    }
    # Two writers can share one stderr (the child and a host it started), and a write can end mid-element, so a
    # document can be cut by another one that begins and ends inside it, and its second half follows on the next
    # line. Documents are therefore read with a stack: an <Objs opens one on top of whatever is open, </Objs>
    # closes the top one, line breaks inside a document are dropped (a real one has none; a newline in a value is
    # an escape), and text outside any document is kept as lines, in order. Unclosed documents at the end are
    # kept as text, outermost first.
    $rest = ($Text -replace '#< CLIXML', "`n")
    $stack = New-Object System.Collections.Generic.List[System.Text.StringBuilder]
    $at = 0
    while ($at -lt $rest.Length) {
        $open = $rest.IndexOf('<Objs ', $at, [StringComparison]::Ordinal)
        $close = $rest.IndexOf('</Objs>', $at, [StringComparison]::Ordinal)
        if ($stack.Count -eq 0) {
            $stop = if ($open -ge 0) { $open } else { $rest.Length }
            foreach ($plain in ($rest.Substring($at, $stop - $at) -split "\r?\n")) { if ($plain.Trim().Length -gt 0) { $out.Add($plain) } }
            if ($open -lt 0) { break }
            $stack.Add((New-Object System.Text.StringBuilder '<Objs '))
            $at = $open + 6
            continue
        }
        $top = $stack[$stack.Count - 1]
        if ($open -ge 0 -and ($close -lt 0 -or $open -lt $close)) {
            $null = $top.Append(($rest.Substring($at, $open - $at) -replace "[\r\n]", ''))
            $stack.Add((New-Object System.Text.StringBuilder '<Objs '))
            $at = $open + 6
        }
        elseif ($close -ge 0) {
            $null = $top.Append(($rest.Substring($at, $close + 7 - $at) -replace "[\r\n]", ''))
            $stack.RemoveAt($stack.Count - 1)
            $at = $close + 7
            & $render $top.ToString()
        }
        else {
            $null = $top.Append(($rest.Substring($at) -replace "[\r\n]", ''))
            $at = $rest.Length
        }
    }
    foreach ($left in $stack) { $out.Add($left.ToString()) }
    if ($out.Count -eq 0) { return '' }
    return (($out -join "`n") + "`n")
}

function Invoke-P20TestChild {
    <#
      Runs one child in the suite's own host and hands back what a suite reads:
        Output        what the child wrote to stdout, then what it wrote to stderr (a 5.1 child's CLIXML
                      decoded), as one string; after a hang, whatever had arrived
        ExitCode      the child's exit code, unchanged; -1 when it never exited
        Crashed       true when the code is a runtime crash (139 or 134)
        CrashMessage  the classifier's sentence for it, else ''
        Hung          true when the child did not finish, or finished and left a process holding its output
        HangMessage   the sentence for it, else ''; it names what was killed and carries the first 300
                      characters of the output
      The child can not wait for anyone: it is always -NonInteractive, its stdin is closed
      before it runs, it has -TimeoutSeconds (default Get-P20TestChildTimeoutSeconds) and the whole tree is
      killed when that passes. When it exits and its output still does not end, the leftover processes are
      found and killed (Windows; elsewhere the seam is documented) and named in the message. A hang is checked
      first, so the code of a killed child is never read as a crash. Nothing is retried. A hang prints a
      HANG line naming the command or file, so a stalled run says which row stalled.
      When $env:P20_TEST_HEARTBEAT names a file, a start line and an end line per child are appended to it.
    #>
    param(
        [string]$Command,
        [string]$File,
        [string[]]$Arguments = @(),
        [switch]$NonInteractive,
        [int]$TimeoutSeconds = (Get-P20TestChildTimeoutSeconds)
    )
    $hostArgs = @('-NoProfile', '-NonInteractive', '-OutputFormat', 'Text')
    if ($File) {
        $hostArgs += @('-File', $File) + @($Arguments)
    }
    else {
        $encoded = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($Command))
        if ($encoded.Length -gt 30000) { throw "Invoke-P20TestChild: the command is $($Command.Length) characters, too long for -EncodedCommand; pass a -File." }
        $hostArgs += @('-EncodedCommand', $encoded)
    }
    # Process.Arguments is one string on both hosts, so every argument is quoted here, by the shipped rule
    # (the edition's own: whitespace wrapped, trailing backslashes doubled when wrapped).
    $quoted = foreach ($a in $hostArgs) {
        $q = ConvertTo-P20NativeArgument ([string]$a) -Desktop $true
        if ($q -ne '""' -and $q -match '\s') { $q = '"' + $q + '"' }
        $q
    }
    $label = if ($File) { (@($File) + @($Arguments)) -join ' ' } else { $Command }
    if ($label.Length -gt 120) { $label = $label.Substring(0, 120) }
    $label = $label -replace '\s+', ' '

    $beat = $env:P20_TEST_HEARTBEAT
    $utf8 = New-Object System.Text.UTF8Encoding $false
    $started = [System.Diagnostics.Stopwatch]::StartNew()
    if ($beat) { try { [System.IO.File]::AppendAllText($beat, "start $([DateTime]::UtcNow.ToString('o')) $label`n", $utf8) } catch { $null = $_ } }

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = Get-P20TestHost
    $psi.Arguments = ($quoted -join ' ')
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    try { $psi.WorkingDirectory = (Get-Location).ProviderPath } catch { $null = $_ }
    $psi.RedirectStandardInput = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = [Console]::OutputEncoding
    $psi.StandardErrorEncoding = [Console]::OutputEncoding
    $hang = ''
    $code = -1
    $text = ''
    $p = [System.Diagnostics.Process]::Start($psi)
    try {
        # Closed before anything else is asked of the process, so the child can never wait on it.
        $p.StandardInput.Close()
        $childId = $p.Id
        $since = [datetime]::Now.AddSeconds(-2)
        try { $since = $p.StartTime } catch { $null = $_ }
        $o = $p.StandardOutput.ReadToEndAsync()
        $e = $p.StandardError.ReadToEndAsync()
        $both = [System.Threading.Tasks.Task[]]@($o, $e)
        $settle = [int]((Get-P20TestChildSettleSeconds) * 1000)
        $partial = $false
        if (-not $p.WaitForExit([int]($TimeoutSeconds * 1000))) {
            Stop-P20TestProcessTree -ProcessId $childId -Process $p
            $hang = "did not finish within $TimeoutSeconds s"
            $partial = $true
            $null = [System.Threading.Tasks.Task]::WaitAll($both, $settle)
        }
        elseif (-not [System.Threading.Tasks.Task]::WaitAll($both, [int]((Get-P20TestChildDrainSeconds) * 1000))) {
            $partial = $true
            $left = @(Get-P20TestLeftoverProcess -ChildId $childId -Since $since)
            if ($left.Count -gt 0) {
                foreach ($l in $left) { Stop-P20TestProcessTree -ProcessId $l.Id }
                $names = ($left | ForEach-Object { "$($_.Name) (pid $($_.Id))" }) -join ', '
                $hang = "the child exited but $names it started still held its output; killed"
            }
            elseif ([System.IO.Path]::DirectorySeparatorChar -eq '\') {
                $hang = 'the child exited but a process it started still held its output; none could be found to kill'
            }
            else {
                $hang = 'the child exited but a process it started still holds its output; it is not found or killed on this platform'
            }
            $null = [System.Threading.Tasks.Task]::WaitAll($both, $settle)
        }
        foreach ($t in @($o, $e)) {
            if ($t.Status -eq 'RanToCompletion') {
                $chunk = [string]$t.Result
                if ($t -eq $e) { $chunk = ConvertFrom-P20Clixml $chunk }
                $text += $chunk
            }
        }
        if ($hang) {
            $head = $text.Trim()
            if ($head.Length -gt 300) { $head = $head.Substring(0, 300) }
            if ($head) { $hang = "$hang; output so far: $head" }
        }
        try { if ($p.HasExited) { $code = $p.ExitCode } } catch { $code = -1 }
    }
    finally {
        $global:LASTEXITCODE = $code
        try { $p.Dispose() } catch { $null = $_ }
        if ($beat) { try { [System.IO.File]::AppendAllText($beat, "end $($started.ElapsedMilliseconds) exit $code$(if ($hang) { ' HUNG' })`n", $utf8) } catch { $null = $_ } }
    }

    $message = ''
    if ($hang) { Write-Host "  HANG ${hang}: $label" -ForegroundColor Red }
    else { $message = Write-P20RuntimeCrash -ExitCode $code }
    return [PSCustomObject]@{
        Output       = $text
        ExitCode     = $code
        Crashed      = [bool]$message
        CrashMessage = $message
        Hung         = [bool]$hang
        HangMessage  = $hang
    }
}

function Invoke-P20TestGit {
    # No param block: a dash-led argument (-C, -c, --quiet) reaches git rather
    # than binding here. The header says which bare words PowerShell splits
    # before this function sees them.
    $ErrorActionPreference = 'Continue'
    $gitArgs = @($args | ForEach-Object { $_ } | ForEach-Object { [string]$_ })
    if (Test-P20LegacyNativeArguments) {
        $gitArgs = @($gitArgs | ForEach-Object { ConvertTo-P20NativeArgument $_ })
    }
    $global:LASTEXITCODE = 0
    $raw = @(& git @gitArgs 2>&1)
    $code = $LASTEXITCODE
    $out = @()
    $err = @()
    $lines = @()
    foreach ($item in $raw) {
        $text = [string]$item
        $lines += $text
        if ($item -is [System.Management.Automation.ErrorRecord]) { $err += $text } else { $out += $text }
    }
    $global:LASTEXITCODE = $code
    return [PSCustomObject]@{ Code = $code; Lines = $lines; Out = $out; Err = $err }
}

function New-P20TrackerStubs {
    # Puts a stub az and a stub gh first on PATH for every child the suite starts. Each appends
    # what it was asked to a log and exits 1, so a row that reaches past its own answer lands
    # on a failing tracker, never a signed-in one. A row that wants a tracker scripts one
    # itself (a function in the child, or a stand-in folder put ahead of these). Pair with
    # Remove-P20TrackerStubs in a finally, and read Get-P20TrackerStubCalls for the last
    # assertion. On Windows the .cmd stub writes its redirection FIRST, so a trailing digit
    # in the tool name is never read as a handle.
    param([string]$Prefix = 'p20-notracker-')
    $dir = Join-Path ([System.IO.Path]::GetTempPath()) ($Prefix + [System.Guid]::NewGuid().Guid.Substring(0, 8))
    $log = Join-Path $dir 'calls.log'
    $state = [pscustomobject]@{ Dir = $dir; Log = $log; SavedPath = $env:PATH }
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $utf8 = New-Object System.Text.UTF8Encoding $false
    foreach ($tool in @('az', 'gh')) {
        if ([System.IO.Path]::DirectorySeparatorChar -eq '\') {
            $stub = "@echo off`r`n>>`"$log`" echo $tool %*`r`nexit /b 1`r`n"
            [System.IO.File]::WriteAllText((Join-Path $dir "$tool.cmd"), $stub, $utf8)
        }
        else {
            $stub = "#!/bin/sh`necho `"$tool `$*`" >> '$($log -replace "'", "'\''")'`nexit 1`n"
            $stubPath = Join-Path $dir $tool
            [System.IO.File]::WriteAllText($stubPath, $stub, $utf8)
            $null = & chmod +x $stubPath
        }
    }
    $env:PATH = $dir + [System.IO.Path]::PathSeparator + $env:PATH
    return $state
}

function Get-P20TrackerStubCalls {
    param([Parameter(Mandatory)]$Stubs)
    if (-not (Test-Path -LiteralPath $Stubs.Log)) { return @() }
    return @(Get-Content -LiteralPath $Stubs.Log -Encoding UTF8 | Where-Object { $_ })
}

function Clear-P20TrackerStubCalls {
    param([Parameter(Mandatory)]$Stubs)
    Remove-Item -LiteralPath $Stubs.Log -ErrorAction SilentlyContinue
}

function Remove-P20TrackerStubs {
    param($Stubs)
    if (-not $Stubs) { return }
    $env:PATH = $Stubs.SavedPath
    Remove-Item -LiteralPath $Stubs.Dir -Recurse -Force -ErrorAction SilentlyContinue
}
