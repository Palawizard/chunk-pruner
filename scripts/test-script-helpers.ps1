# Tests the helpers of the smoke and world scripts: those whose behaviour differs between Windows
# PowerShell 5.1 and PowerShell 7, and the rules a passing smoke run never exercises. CI runs it
# with both. It starts no Minecraft server and writes only in a temporary folder.

. (Join-Path $PSScriptRoot 'common.ps1')
. (Join-Path $PSScriptRoot 'vanilla-server.ps1')
. (Join-Path $PSScriptRoot 'smoke-verdict.ps1')

$failures = 0
function Assert-That {
    param([bool]$Condition, [string]$Name)
    if ($Condition) { Write-Host "ok   $Name" } else { Write-Host "FAIL $Name" -ForegroundColor Red; $script:failures++ }
}

function Get-ErrorMessage {
    param([scriptblock]$Script)
    try { $null = & $Script; return $null } catch { return $_.Exception.Message }
}

function Get-FunctionSource {
    # The source of one function of a script that cannot be dot-sourced because it runs a test.
    param([string]$Script, [string]$Name)
    $tokens = $null
    $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot $Script), [ref]$tokens, [ref]$errors)
    $isFunction = { param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $Name }.GetNewClosure()
    return $ast.Find($isFunction, $true).Extent.Text
}

function New-FakeJava {
    # A command that stands in for java: one line on stdout, one on stderr, then this exit code.
    param([string]$Folder, [int]$ExitCode)
    if ($OnWindows) {
        $path = Join-Path $Folder "java-$ExitCode.cmd"
        Set-Content -LiteralPath $path -Encoding ascii -Value '@echo off', 'echo to stdout', 'echo to stderr 1>&2', "exit /b $ExitCode"
    } else {
        $path = Join-Path $Folder "java-$ExitCode"
        Set-Content -LiteralPath $path -Encoding ascii -Value '#!/bin/sh', 'echo to stdout', 'echo to stderr >&2', "exit $ExitCode"
        & chmod +x $path
    }
    return $path
}

# A fake RCON server for a background runspace. It accepts the login, answers 'pong' to each
# command and counts both. 'stop' answers like a server told to stop, 'drop-first' closes the first connection before the login answer,
# 'drop-after-command' reads the command and closes without answering, 'refuse' refuses the password.
$fakeRconServer = {
    param($Listener, $Mode, $Stats)
    function Read-Exact($Stream, $Count) {
        $buffer = New-Object byte[] $Count
        $offset = 0
        while ($offset -lt $Count) {
            $read = $Stream.Read($buffer, $offset, $Count - $offset)
            if ($read -le 0) { return $null }
            $offset += $read
        }
        return , $buffer
    }
    function Read-PacketId($Stream) {
        $length = Read-Exact $Stream 4
        if ($null -eq $length) { return $null }
        $payload = Read-Exact $Stream ([BitConverter]::ToInt32($length, 0))
        if ($null -eq $payload) { return $null }
        return [BitConverter]::ToInt32($payload, 0)
    }
    function Write-Packet($Stream, $Id, $Body) {
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($Body)
        $packet = New-Object byte[] (14 + $bytes.Length)
        [Array]::Copy([BitConverter]::GetBytes([int](10 + $bytes.Length)), 0, $packet, 0, 4)
        [Array]::Copy([BitConverter]::GetBytes([int]$Id), 0, $packet, 4, 4)
        [Array]::Copy($bytes, 0, $packet, 12, $bytes.Length)
        $Stream.Write($packet, 0, $packet.Length)
    }
    while ($true) {
        try { $client = $Listener.AcceptTcpClient() } catch { return }
        $Stats.Connections++
        try {
            if ($Mode -eq 'drop-first' -and $Stats.Connections -eq 1) { continue }
            $stream = $client.GetStream()
            $loginId = Read-PacketId $stream
            if ($null -eq $loginId) { continue }
            if ($Mode -eq 'refuse') { $loginId = -1 }
            Write-Packet $stream $loginId ''
            $commandId = Read-PacketId $stream
            if ($null -eq $commandId) { continue }
            $Stats.Commands++
            if ($Mode -eq 'drop-after-command') { continue }
            if ($Mode -eq 'stop') { Write-Packet $stream $commandId 'Stopping the server' } else { Write-Packet $stream $commandId 'pong' }
        } finally { $client.Close() }
    }
}

function Invoke-FakeRcon {
    # Runs Invoke-Rcon, or the action given, against the fake server and returns its answer or
    # error, and the counters.
    param([string]$Mode, [hashtable]$RconArgs = @{}, [scriptblock]$Action)
    $listener = New-Object System.Net.Sockets.TcpListener -ArgumentList ([System.Net.IPAddress]::Loopback), 0
    $listener.Start()
    $stats = [hashtable]::Synchronized(@{ Connections = 0; Commands = 0 })
    $shell = [powershell]::Create()
    [void]$shell.AddScript($fakeRconServer).AddArgument($listener).AddArgument($Mode).AddArgument($stats)
    $handle = $shell.BeginInvoke()
    $result = @{ Answer = $null; Error = $null }
    try {
        try {
            if ($Action) { $result.Answer = & $Action $listener.LocalEndpoint.Port }
            else { $result.Answer = Invoke-Rcon -Port $listener.LocalEndpoint.Port -Password 'p' -Command 'ping' -Retries 2 @RconArgs }
        }
        catch { $result.Error = $_.Exception.Message }
    } finally {
        $listener.Stop()
        [void]$shell.EndInvoke($handle)
        $shell.Dispose()
    }
    $result.Connections = $stats.Connections
    $result.Commands = $stats.Commands
    return $result
}

# A fake 1.20.1 server for the join client, in a background runspace: it sends these bytes to the
# first connection and keeps it open until the client closes it.
$fakeGameServer = {
    param($Listener, [byte[]]$Bytes)
    try {
        $client = $Listener.AcceptTcpClient()
        $stream = $client.GetStream()
        $stream.Write($Bytes, 0, $Bytes.Length)
        $buffer = New-Object byte[] 4096
        while ($stream.Read($buffer, 0, $buffer.Length) -gt 0) { }
        $client.Close()
    } catch { return }
}

function Invoke-JoinBot {
    # Runs the join client against the fake server and returns its log once it ended.
    param([byte[]]$ServerBytes, [scriptblock]$WhileRunning)
    $listener = New-Object System.Net.Sockets.TcpListener -ArgumentList ([System.Net.IPAddress]::Loopback), 0
    $listener.Start()
    $shell = [powershell]::Create()
    [void]$shell.AddScript($fakeGameServer).AddArgument($listener).AddArgument($ServerBytes)
    $handle = $shell.BeginInvoke()
    $bot = Start-JoinBotProcess -JavaExe $botJava -ClassDir $botClasses -WorkDir $dir -Port $listener.LocalEndpoint.Port `
        -Protocol 763 -Name 'TestBot' -StaySeconds 60 -ViewDistance 4
    try {
        if ($WhileRunning) { & $WhileRunning $bot }
        if (-not $bot.WaitForExit(30000)) { throw "The join client did not end: $(Get-JoinBotLog $dir 'TestBot')" }
        # The overload without a timeout also waits for the redirected output to be written.
        $bot.WaitForExit()
    } finally {
        Stop-ProcessTree $bot
        $listener.Stop()
        [void]$shell.EndInvoke($handle)
        $shell.Dispose()
    }
    return Get-JoinBotLog $dir 'TestBot'
}

$dir = Join-Path ([IO.Path]::GetTempPath()) ([IO.Path]::GetRandomFileName())
New-Item -ItemType Directory -Path $dir | Out-Null
try {
    # The layout prod-smoke-all.ps1 writes to results.json.
    $results = Join-Path $dir 'results.json'
    Set-Content -LiteralPath $results -Encoding utf8 -Value '[{"Band":"b1","Loader":"forge","Status":"PASS","Detail":"d","SmokeKey":"k1"}]'
    $passed = Read-PassedSmokeRuns $results
    Assert-That (($passed.Count -eq 1) -and ($passed['b1/forge'] -eq 'k1')) 'Read-PassedSmokeRuns reads one entry'

    Set-Content -LiteralPath $results -Encoding utf8 -Value ('[{"Band":"b1","Loader":"forge","Status":"PASS","Detail":"d","SmokeKey":"k1"},' +
        '{"Band":"b2","Loader":"fabric","Status":"FAIL","Detail":"d","SmokeKey":null},' +
        '{"Band":"b3","Loader":"neoforge","Status":"PASS","Detail":"d","SmokeKey":"k3"}]')
    $passed = Read-PassedSmokeRuns $results
    Assert-That (($passed.Count -eq 2) -and ($passed['b1/forge'] -eq 'k1') -and ($passed['b3/neoforge'] -eq 'k3')) 'Read-PassedSmokeRuns keeps the PASS entries of several'

    # The smoke cache key: every file the smoke test of a band is made of, and any change to one.
    $loader = @((Get-VersionMatrix).bands)[0].loaders.forge
    $inputs = @(Get-SmokeInputs $loader | ForEach-Object { $_.Replace('\', '/') })
    $smokeScript = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'prod-smoke.ps1') -Raw
    $sourced = @([regex]::Matches($smokeScript, "(?m)^\. \(Join-Path \`$PSScriptRoot '([^']+)'\)") | ForEach-Object { $_.Groups[1].Value })
    $expected = @(@('prod-smoke.ps1') + $sourced | ForEach-Object { Join-Path $PSScriptRoot $_ }) +
        @('testmod/join-bot/JoinBot.java', 'testmod/join-bot/JoinBotProfile.java', 'versions/version-matrix.json', 'gradle.properties', "$($loader.path)/gradle.properties" | ForEach-Object { Join-Path $ProjectRoot $_ })
    $missing = @($expected | ForEach-Object { $_.Replace('\', '/') } | Where-Object { $inputs -notcontains $_ })
    Assert-That (($sourced.Count -ge 3) -and ($missing.Count -eq 0)) "Get-SmokeInputs lists every file of the smoke test (missing: $($missing -join ', '))"

    $first = Join-Path $dir 'first.txt'
    $second = Join-Path $dir 'second.txt'
    Set-Content -LiteralPath $first -Encoding ascii -Value 'one'
    Set-Content -LiteralPath $second -Encoding ascii -Value 'two'
    $before = Get-FilesKey $first, $second
    Assert-That ($before -eq (Get-FilesKey $first, $second)) 'Get-FilesKey is stable'
    Set-Content -LiteralPath $second -Encoding ascii -Value 'changed'
    Assert-That ($before -ne (Get-FilesKey $first, $second)) 'Get-FilesKey changes with any of the files'

    # prod-smoke-all.ps1 on a copy of what it reads, with a stand-in for the smoke test that counts
    # its runs, and edits a script during the run when edit-during-run.txt exists.
    $copy = Join-Path $dir 'cache'
    $bandId = @((Get-VersionMatrix).bands)[0].id
    $jarName = "$($loader.artifact)-$((Get-ModProperties)['mod_version']).jar"
    foreach ($folder in 'scripts', 'testmod/join-bot', 'versions', "$($loader.path)/build/libs") { New-Item -ItemType Directory -Path (Join-Path $copy $folder) -Force | Out-Null }
    foreach ($file in (Get-SmokeInputs $loader) + (Join-Path $PSScriptRoot 'prod-smoke-all.ps1')) {
        Copy-Item -LiteralPath $file -Destination (Join-Path $copy $file.Substring($ProjectRoot.Length + 1))
    }
    Set-Content -LiteralPath (Join-Path $copy 'scripts/prod-smoke.ps1') -Encoding ascii -Value @(
        'param([string]$BandId, [string]$Loader, [switch]$SkipBuild)'
        '$root = Split-Path -Parent $PSScriptRoot'
        'Add-Content -LiteralPath (Join-Path $root "runs.txt") -Value "$BandId/$Loader"'
        'if (Test-Path -LiteralPath (Join-Path $root "edit-during-run.txt")) { Add-Content -LiteralPath (Join-Path $PSScriptRoot "smoke-verdict.ps1") -Value "# edited during the run" }'
        '$mods = Join-Path $root "build/prod-smoke/$BandId-$Loader/mods"'
        'New-Item -ItemType Directory -Path $mods -Force | Out-Null'
        "Copy-Item -LiteralPath (Join-Path `$root '$($loader.path)/build/libs/$jarName') -Destination `$mods"
    )
    $jar = Join-Path $copy "$($loader.path)/build/libs/$jarName"
    Set-Content -LiteralPath $jar -Encoding ascii -Value 'jar'
    function Get-SmokeRunCount {
        & (Join-Path $copy 'scripts/prod-smoke-all.ps1') -SkipBuild -OnlyBands $bandId -OnlyLoaders 'forge' 6>$null
        return @(Get-Content -LiteralPath (Join-Path $copy 'runs.txt')).Count
    }
    Assert-That (((Get-SmokeRunCount) -eq 1) -and ((Get-SmokeRunCount) -eq 1)) 'prod-smoke-all.ps1 skips what already passed'
    Add-Content -LiteralPath (Join-Path $copy 'scripts/smoke-scenarios.ps1') -Value '# edited'
    Assert-That ((Get-SmokeRunCount) -eq 2) 'prod-smoke-all.ps1 tests again after a change to a smoke script'
    Add-Content -LiteralPath (Join-Path $copy "$($loader.path)/gradle.properties") -Value 'forge_version=0'
    Assert-That ((Get-SmokeRunCount) -eq 3) 'prod-smoke-all.ps1 tests again after a change to the loader version'
    Set-Content -LiteralPath (Join-Path $copy 'edit-during-run.txt') -Encoding ascii -Value ''
    Set-Content -LiteralPath $jar -Encoding ascii -Value 'other jar'
    Assert-That ((Get-SmokeRunCount) -eq 4) 'prod-smoke-all.ps1 tests again after a change to the JAR'
    Remove-Item -LiteralPath (Join-Path $copy 'edit-during-run.txt')
    Assert-That ((Get-SmokeRunCount) -eq 5) 'prod-smoke-all.ps1 tests again after a script was edited during the run'

    $bands = @((Get-VersionMatrix).bands)
    $noNeoForge = @($bands | Where-Object { @(Get-LoaderNames $_) -notcontains 'neoforge' })[0].id
    Assert-That ($null -eq (Get-ErrorMessage { Assert-BandSelection })) 'Assert-BandSelection accepts no filter'
    Assert-That ($null -eq (Get-ErrorMessage { Assert-BandSelection -OnlyBands $bands[0].id, $bands[1].id -OnlyLoaders 'forge' })) 'Assert-BandSelection accepts bands and a loader they have'
    Assert-That ((Get-ErrorMessage { Assert-BandSelection -OnlyBands $bands[0].id, 'nope' }) -like "Unknown band 'nope'*") 'Assert-BandSelection refuses an unknown band'
    Assert-That ((Get-ErrorMessage { Assert-BandSelection -OnlyBands $noNeoForge -OnlyLoaders 'neoforge' }) -like 'No band has the loader*') 'Assert-BandSelection refuses a filter that selects nothing'
    foreach ($entryPoint in 'prod-smoke-all.ps1', 'build-all-version-bands.ps1', 'check-release-artifacts.ps1') {
        $message = Get-ErrorMessage { & (Join-Path $PSScriptRoot $entryPoint) -OnlyBands 'nope' }
        Assert-That ($message -like "Unknown band 'nope'*") "$entryPoint refuses an unknown band"
    }

    # Windows PowerShell 5.1 turns a redirected stderr line into an error that stops the script.
    . ([scriptblock]::Create((Get-FunctionSource 'prod-smoke.ps1' 'Install-InstallerServer')))
    function Get-File { param([string]$Url, [string]$Destination) }
    $cacheRoot = $dir
    $serverDir = $dir
    $BandId = 'b1'
    $Loader = 'forge'
    $message = Get-ErrorMessage { Install-InstallerServer -Url 'https://example.invalid/installer.jar' -JavaExe (New-FakeJava $dir 0) }
    Assert-That ($null -eq $message) "Install-InstallerServer accepts an installer that writes to stderr (error: $message)"
    $log = Get-Content -LiteralPath (Join-Path $dir 'install.log') -Raw
    Assert-That (($log -match 'to stdout') -and ($log -match 'to stderr')) 'Install-InstallerServer logs stdout and stderr'
    $message = Get-ErrorMessage { Install-InstallerServer -Url 'https://example.invalid/installer.jar' -JavaExe (New-FakeJava $dir 3) }
    Assert-That ($message -like 'installServer failed (exit code 3)*') 'Install-InstallerServer fails on a non-zero exit code'

    # Every server of the scripts is written by Write-VanillaServerConfig, the smoke test's included.
    Write-VanillaServerConfig -ServerDir $dir -Properties 'server-port=1', 'online-mode=false'
    $written = @(Get-Content -LiteralPath (Join-Path $dir 'server.properties'))
    Assert-That (($written -contains 'server-ip=127.0.0.1') -and ($written -contains 'server-port=1')) 'Write-VanillaServerConfig binds the server to the loopback address'
    $others = @(Get-ChildItem -LiteralPath $PSScriptRoot -Filter '*.ps1' -File | Where-Object { $_.Name -notin 'vanilla-server.ps1', 'test-script-helpers.ps1' } |
            Select-String -SimpleMatch 'server.properties' | ForEach-Object { $_.Filename })
    Assert-That ($others.Count -eq 0) "no other script writes server.properties ($($others -join ', '))"

    $result = Invoke-FakeRcon -Mode 'answer'
    Assert-That (($result.Answer -eq 'pong') -and ($result.Connections -eq 1) -and ($result.Commands -eq 1)) 'Invoke-Rcon returns the answer'
    $result = Invoke-FakeRcon -Mode 'answer' -RconArgs @{ Pattern = '^pong$' }
    Assert-That ($result.Answer -eq 'pong') 'Invoke-Rcon returns an answer that matches the pattern'
    $result = Invoke-FakeRcon -Mode 'answer' -RconArgs @{ Pattern = 'Teleported' }
    Assert-That (($result.Error -eq "RCON 'ping' answered 'pong', expected /Teleported/.") -and ($result.Commands -eq 1)) 'Invoke-Rcon refuses an answer that does not match the pattern'
    # An answer that is thrown away must at least be checked.
    $unchecked = @(Get-ChildItem -LiteralPath $PSScriptRoot -Filter '*.ps1' -File | Where-Object { $_.Name -ne 'test-script-helpers.ps1' } |
            Select-String -Pattern '(Invoke-Rcon|Invoke-RconExpect|Invoke-SmokeRcon|Send-Rcon|Send-Quiet) .*\| Out-Null' |
            Where-Object { $_.Line -notmatch ' -Pattern ' } | ForEach-Object { "$($_.Filename):$($_.LineNumber)" })
    Assert-That ($unchecked.Count -eq 0) "every RCON answer thrown away is checked first ($($unchecked -join ', '))"
    $result = Invoke-FakeRcon -Mode 'drop-first'
    Assert-That (($result.Answer -eq 'pong') -and ($result.Connections -eq 2) -and ($result.Commands -eq 1)) 'Invoke-Rcon retries a login the server dropped'
    $result = Invoke-FakeRcon -Mode 'drop-after-command'
    Assert-That (($result.Error -like "RCON 'ping'*failed*") -and ($result.Connections -eq 1) -and ($result.Commands -eq 1)) 'Invoke-Rcon never sends a command twice'
    $result = Invoke-FakeRcon -Mode 'refuse'
    Assert-That (($result.Error -like '*refused the password*') -and ($result.Connections -eq 1) -and ($result.Commands -eq 0)) 'Invoke-Rcon stops at a refused password'

    # Lines of real boots of the smoke test, from the mod's loaded line to the end of the save:
    # NeoForge 1.21.1 (boot 3, 2026-12-16) and Fabric 26.3 (2026-11-26), which logs no "All
    # dimensions are saved". Each case below changes one thing.
    $bootLog = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'fixtures/neoforge-1.21.1-boot.log') -Raw
    $loadedLine = '[chunkpruner] loaded on neoforge, band 1.21-1.21.4'
    function Test-Boot {
        param([hashtable]$Change, [string[]]$Like, [string]$Name)
        $Like = @($Like | Where-Object { $_ })
        $boot = @{ Log = $bootLog; LoadedLine = $loadedLine; Started = $true; ScenarioError = $null; RconError = $null; Killed = $false; ExitCode = 0; OutputTail = '' }
        foreach ($key in $Change.Keys) { $boot[$key] = $Change[$key] }
        $problems = @(Get-SmokeProblems @boot)
        $matching = $problems.Count -eq $Like.Count
        for ($i = 0; $i -lt $Like.Count; $i++) { if ($problems[$i] -notlike $Like[$i]) { $matching = $false } }
        Assert-That $matching "Get-SmokeProblems $Name"
        if (-not $matching) { Write-Host "     problems: $($problems -join ' | ')" }
    }
    Test-Boot @{} @() 'passes a clean boot'
    Test-Boot @{ Log = $bootLog.Replace('loaded on neoforge', 'starting') } @("*no '*loaded on neoforge, band 1.21-1.21.4' line*") 'fails without the loaded line'
    $log263 = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'fixtures/fabric-26.3-boot.log') -Raw
    $boot263 = @{ Log = $log263; LoadedLine = '[chunkpruner] loaded on fabric, band 26.3' }
    Test-Boot $boot263 @() 'passes a clean boot of 26.3'
    $lastDimension = $log263.LastIndexOf('Saving chunks for level')
    $boot263.Log = $log263.Substring(0, $lastDimension)
    Test-Boot $boot263 @('*did not save the_nether when it stopped*') 'fails a 26.3 server that stopped during the save'
    # Until 26.2 the game logs "All dimensions are saved", so a log without it is an unfinished save.
    foreach ($version in '1.20.2', '1.20.4', '1.20.6', '1.21.8', '1.21.10', '1.21.11', '26.1.2', '26.2') {
        $older = @{ Log = $log263.Replace('26.3', $version); LoadedLine = "[chunkpruner] loaded on fabric, band $version" }
        Test-Boot $older @('*did not finish saving the world*') "fails a $version server that did not log the end of the save"
        $older.Log += "`n[08:48:18] [Server thread/INFO]: ThreadedAnvilChunkStorage: All dimensions are saved"
        Test-Boot $older @() "passes a clean boot of $version"
    }
    foreach ($failure in 'Failed to save chunk 1,2', 'Failed to store chunk [1, 2]', 'Failed to save level /server/smokeworld', 'Could not save data to /server/smokeworld/data/raids.dat', 'Failed to save player data for Explorer', "Couldn't save stats", "Couldn't save player advancements to /server/smokeworld/advancements/a.json", 'Failed to synchronize chunks', 'Exception stopping the server') {
        # Before the stop command, as after a `save-all flush`: the rest of the log looks normal.
        $failedLog = $bootLog.Replace('[16Dec2026 11:51:54.292]', "[12:00:00] [Server thread/ERROR]: $failure`n[16Dec2026 11:51:54.292]")
        Test-Boot @{ Log = $failedLog } @("*failed to save the world: $([System.Management.Automation.WildcardPattern]::Escape($failure))") "fails a server that logged: $failure"
    }
    Test-Boot @{ Killed = $true; ExitCode = 137 } @('*did not exit in time after the stop command*') 'fails a server killed after the stop command'
    Test-Boot @{ Killed = $true; ExitCode = $null } @('*did not exit in time*', '*still running after being killed*') 'reports a server that survived the kill'
    Test-Boot @{ Killed = $true; ExitCode = 137; HangAllowed = $true } @() 'passes a killed server whose loader is known to hang'
    Test-Boot @{ Killed = $true; ExitCode = 137; HangAllowed = $true; Log = $bootLog.Replace('All dimensions are saved', '') } @('*did not finish saving the world*') 'fails such a server when it did not save its world'
    Test-Boot @{ Killed = $true; ExitCode = $null; HangAllowed = $true } @('*still running after being killed*') 'reports such a server when it survived the kill'
    Test-Boot @{ ExitCode = 1; HangAllowed = $true } @('*exited with code 1 after the stop command*') 'fails such a server on a non-zero exit code'
    Test-Boot @{ ExitCode = 1 } @('*exited with code 1 after the stop command*') 'fails a non-zero exit code'
    Test-Boot @{ Log = $bootLog.Replace('All dimensions are saved', '') } @('*did not finish saving the world*') 'fails a server that did not save its world'
    Test-Boot @{ ScenarioError = 'scenario error'; RconError = 'refused'; Killed = $true; ExitCode = 137 } @('scenario error', '*could not be stopped over RCON: refused') 'keeps the scenario error when the server cannot be stopped'
    Test-Boot @{ Started = $false; ExitCode = 1; OutputTail = 'the crash' } @('*never reached*exited with code 1*the crash') 'shows the output of a server that never started'
    Test-Boot @{ Started = $false; Killed = $true; ExitCode = 137 } @('*never reached*still starting at the timeout*') 'fails a server still starting at the timeout'
    Test-Boot @{ Started = $false; Killed = $true; ExitCode = $null } @('*still starting at the timeout*', '*still running after being killed*') 'reports a starting server that survived the kill'

    $aboutMod = @(
        '[12:00:00] [Server thread/ERROR]: Chunk Pruner: nothing ran at this startup: the world is open in another program.'
        '[16Dec2026 12:00:00.000] [Server thread/WARN] [chunkpruner/]: the config file is not valid'
        '[16Dec2026 12:00:00.000] [main/WARN] [net.minecraft.server.packs.repository.Pack/]: Missing metadata in pack mod:chunkpruner'
        '[16Dec2026 12:00:00.000] [main/WARN] [net.minecraft.server.packs.repository.Pack/]: Error reading optional pack metadata for mod/chunkpruner, attempting fallback type'
        '    at TRANSFORMER/chunkpruner@0.1.0/fr.palawi.chunkpruner.mc.ChunkPrunerMod.onServerStarting(ChunkPrunerMod.java:1)'
        '[16Dec2026 12:00:00.000] [main/WARN] [net.minecraftforge.resource.ResourcePackLoader/CORE]: Could not find resource pack for mod file chunk-pruner-26.3-forge-0.1.0.jar'
        "[12:00:00] [main/WARN]: Reference map 'chunkpruner.refmap.json' for chunkpruner.mixins.json could not be read."
    )
    foreach ($line in $aboutMod) {
        Test-Boot @{ Log = "$bootLog$line" } @("*about the mod:*$([System.Management.Automation.WildcardPattern]::Escape($line.Trim()))") "fails on: $line"
    }

    # Invoke-Server on a stand-in for the server: it writes the real boot log, then exits with code 1
    # once quit.txt exists.
    . ([scriptblock]::Create((Get-FunctionSource 'prod-smoke.ps1' 'Invoke-Server')))
    . ([scriptblock]::Create((Get-FunctionSource 'prod-smoke.ps1' 'Get-ServerLog')))
    $expectedLine = $loadedLine
    $rconPassword = 'p'
    $TimeoutMinutes = 1
    $quitFile = Join-Path $dir 'quit.txt'
    $fakeServer = Join-Path $dir 'fake-server.ps1'
    Set-Content -LiteralPath $fakeServer -Encoding ascii -Value @(
        'param([string]$BootLog)'
        'New-Item -ItemType Directory -Path "logs" -Force | Out-Null'
        'Copy-Item -LiteralPath $BootLog -Destination "logs/latest.log"'
        'for ($i = 0; $i -lt 600 -and -not (Test-Path -LiteralPath "quit.txt"); $i++) { Start-Sleep -Milliseconds 100 }'
        'exit 1'
    )
    $serverArgs = @{
        JavaExe     = (Get-Process -Id $PID).Path
        LaunchArgs  = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$fakeServer`"", "`"$(Join-Path $PSScriptRoot 'fixtures/neoforge-1.21.1-boot.log')`"")
        Boot        = 'a boot'
        StopSeconds = 2
    }
    $result = Invoke-FakeRcon -Mode 'stop' -Action {
        param($Port)
        $RconPort = $Port
        Invoke-Server @serverArgs -WhileRunning { Set-Content -LiteralPath $quitFile -Value ''; throw 'scenario failed' }
    }
    Assert-That (($result.Error -like '*a boot*scenario failed*exited with code 1*') -and ($result.Commands -eq 1)) "Invoke-Server reports the scenario error and the exit code ($($result.Error))"
    Remove-Item -LiteralPath $quitFile
    $result = Invoke-FakeRcon -Mode 'refuse' -Action { param($Port) $RconPort = $Port; Invoke-Server @serverArgs -WhileRunning { throw 'scenario failed' } }
    Assert-That (($result.Error -like '*scenario failed*could not be stopped over RCON*') -and $script:serverProcess.HasExited) "Invoke-Server keeps the scenario error and kills a server it cannot stop ($($result.Error))"
    $result = Invoke-FakeRcon -Mode 'stop' -Action { param($Port) $RconPort = $Port; Invoke-Server @serverArgs }
    Assert-That (($result.Error -like '*did not exit in time*') -and $script:serverProcess.HasExited) "Invoke-Server kills and fails a server that ignores the stop command ($($result.Error))"

    $AllowHang = $true
    $result = Invoke-FakeRcon -Mode 'stop' -Action { param($Port) $RconPort = $Port; Invoke-Server @serverArgs }
    Assert-That (($null -eq $result.Error) -and $script:serverProcess.HasExited) "Invoke-Server kills and passes such a server with -AllowHang ($($result.Error))"

    # The boot that the mod refuses, on a stand-in that gives a reason or changes a file of the world,
    # then hangs or exits.
    foreach ($name in 'Get-SmokeWorld', 'Get-SmokeWorldHashes', 'Invoke-SmokeRefusedBoot') {
        . ([scriptblock]::Create((Get-FunctionSource 'smoke-scenarios.ps1' $name)))
    }
    $refusingServer = Join-Path $dir 'refusing-server.ps1'
    Set-Content -LiteralPath $refusingServer -Encoding ascii -Value @(
        'param([string]$Reason, [string]$Change, [int]$Seconds)'
        'New-Item -ItemType Directory -Path "logs" -Force | Out-Null'
        'if ($Change -eq "change") { Set-Content -LiteralPath "smokeworld/region/r.0.0.mca" -Value "changed" }'
        'Set-Content -LiteralPath "logs/latest.log" -Value $(if ($Reason -eq "reason") { "Chunk Pruner: the run could not be finished, so the world is not started: x" } else { "Stopping" })'
        'Start-Sleep -Seconds $Seconds'
    )
    New-Item -ItemType Directory -Path (Join-Path $dir 'smokeworld/region'), (Join-Path $dir 'smokeworld/chunkpruner') -Force | Out-Null
    foreach ($case in @($false, 'reason', 'keep', 60, 2, '*kept running with an unfinished run*'), @($true, 'reason', 'keep', 60, 20, ''), @($true, 'none', 'keep', 0, 30, '*without the Chunk Pruner reason*'), @($true, 'reason', 'change', 0, 30, '*changed world files*r.0.0.mca*')) {
        $AllowHang, $reason, $change, $seconds, $wait, $expected = $case
        Set-Content -LiteralPath (Join-Path $dir 'smokeworld/region/r.0.0.mca') -Value 'region' -Encoding ascii
        $refusedArgs = @{
            JavaExe     = (Get-Process -Id $PID).Path
            LaunchArgs  = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$refusingServer`"", $reason, $change, "$seconds")
            WaitSeconds = $wait
        }
        $message = Get-ErrorMessage { Invoke-SmokeRefusedBoot @refusedArgs }
        $matching = if ($expected) { $message -like $expected } else { $null -eq $message }
        Assert-That $matching "the refused boot, -AllowHang $AllowHang, $reason, $change, $seconds s: $(if ($expected) { 'fails' } else { 'passes' }) ($message)"
    }
    $AllowHang = $false

    # Wait-ServerStopped, used by the fixture scripts, on processes that exit at once.
    function Start-Exit([int]$Code) {
        $exitArgs = @{ FilePath = (Get-Process -Id $PID).Path; ArgumentList = @('-NoProfile', '-Command', "exit $Code"); PassThru = $true }
        if ($OnWindows) { $exitArgs.WindowStyle = 'Hidden' }
        $process = Start-Process @exitArgs
        $null = $process.Handle
        return $process
    }
    # The game archived logs/latest.log at midnight, in the middle of the stop.
    $latestLog = Join-Path $dir 'logs/latest.log'
    $serverOutput = Join-Path $dir 'server.stdout.log'
    Set-Content -LiteralPath $latestLog -Encoding ascii -Value '[00:00:00] [Server thread/INFO]: ThreadedAnvilChunkStorage: All dimensions are saved'
    Set-Content -LiteralPath $serverOutput -Encoding ascii -Value $bootLog
    Assert-That ($null -eq (Get-ErrorMessage { Wait-ServerStopped -Process (Start-Exit 0) -ServerDir $dir })) 'Wait-ServerStopped accepts a server that saved, around midnight too, and exited with code 0'
    Assert-That ((Get-ErrorMessage { Wait-ServerStopped -Process (Start-Exit 1) -ServerDir $dir }) -like '*exited with code 1*') 'Wait-ServerStopped fails on a non-zero exit code'
    Set-Content -LiteralPath $latestLog -Encoding ascii -Value $bootLog
    Set-Content -LiteralPath $serverOutput -Encoding ascii -Value "[23:59:00] [IO-Worker-1/ERROR]: Failed to store chunk [1, 2]`n$bootLog"
    Assert-That ((Get-ErrorMessage { Wait-ServerStopped -Process (Start-Exit 0) -ServerDir $dir }) -like '*Failed to store chunk*') 'Wait-ServerStopped fails on a chunk lost before midnight'
    Set-Content -LiteralPath $serverOutput -Encoding ascii -Value '[12:00:00] [Server thread/INFO]: Stopping server'
    Assert-That ((Get-ErrorMessage { Wait-ServerStopped -Process (Start-Exit 0) -ServerDir $dir }) -like '*did not save overworld*') 'Wait-ServerStopped fails without the end of the save'

    # Once the server has stopped, a check on latest.log would miss the errors before midnight.
    $partial = @(Get-ChildItem -LiteralPath $PSScriptRoot -Filter 'check-*-world.ps1' -File |
            Select-String -SimpleMatch '$log = Get-ServerLogText' | ForEach-Object { "$($_.Filename):$($_.LineNumber)" })
    Assert-That ($partial.Count -eq 0) "the world checks read the whole output of the stopped server ($($partial -join ', '))"

    # Save-Batch of the benchmark world, with the answers of a server that saved.
    . ([scriptblock]::Create((Get-FunctionSource 'make-benchmark-world.ps1' 'Save-Batch')))
    function Send-Quiet([string]$Command, [string]$Pattern) { }
    $serverDir = $dir
    $doneFile = Join-Path $dir 'done-regions.txt'
    Set-Content -LiteralPath $serverOutput -Encoding ascii -Value '[12:00:00] [Server thread/INFO]: Saved the game'
    Save-Batch @(@(0, -1), @(1, 2))
    Assert-That (((Get-Content -LiteralPath $doneFile) -join ',') -eq '0 -1,1 2') 'Save-Batch records the regions of a saved batch'
    Add-Content -LiteralPath $serverOutput -Encoding ascii -Value '[12:00:00] [IO-Worker-1/ERROR]: Failed to store chunk [1, 2]'
    $message = Get-ErrorMessage { Save-Batch @(, @(3, 4)) }
    Assert-That (($message -like '*Failed to store chunk*') -and (@(Get-Content -LiteralPath $doneFile).Count -eq 2)) "Save-Batch does not record a batch with a lost chunk ($message)"

    . ([scriptblock]::Create((Get-FunctionSource 'check-release-artifacts.ps1' 'Assert-FabricLoaderFloor')))
    . ([scriptblock]::Create((Get-FunctionSource 'check-release-artifacts.ps1' 'Assert-PackFormats')))
    $java21 = [pscustomobject]@{ compatibilityLevel = 'JAVA_21' }
    $java17 = [pscustomobject]@{ compatibilityLevel = 'JAVA_17' }
    $oldLoader = '{"depends": {"fabricloader": ">=0.15.0"}}'
    $message = Get-ErrorMessage { Assert-FabricLoaderFloor -JarName 'a.jar' -Metadata $oldLoader -MixinConfig $java21 }
    Assert-That ($message -like '*accepts Fabric Loader >=0.15.0*') "Assert-FabricLoaderFloor refuses a loader that cannot read JAVA_21 mixins ($message)"
    Assert-That ($null -eq (Get-ErrorMessage { Assert-FabricLoaderFloor -JarName 'a.jar' -Metadata $oldLoader -MixinConfig $java17 })) 'Assert-FabricLoaderFloor accepts that loader with JAVA_17 mixins'
    Assert-That ($null -eq (Get-ErrorMessage { Assert-FabricLoaderFloor -JarName 'a.jar' -Metadata ($oldLoader -replace '0\.15\.0', '0.15.10') -MixinConfig $java21 })) 'Assert-FabricLoaderFloor accepts 0.15.10'
    . ([scriptblock]::Create((Get-FunctionSource 'check-release-artifacts.ps1' 'Assert-ForgeMixinLevel')))
    $forge50 = "modLoader = `"javafml`"`nloaderVersion = `"[50,)`"`n"
    $message = Get-ErrorMessage { Assert-ForgeMixinLevel -JarName 'a.jar' -Metadata $forge50 -MixinConfig $java21 }
    Assert-That ($message -like '*accepts Forge 50*') "Assert-ForgeMixinLevel refuses JAVA_21 mixins on Forge 50 ($message)"
    Assert-That ($null -eq (Get-ErrorMessage { Assert-ForgeMixinLevel -JarName 'a.jar' -Metadata $forge50 -MixinConfig $java17 })) 'Assert-ForgeMixinLevel accepts JAVA_17 mixins there'
    Assert-That ($null -eq (Get-ErrorMessage { Assert-ForgeMixinLevel -JarName 'a.jar' -Metadata ($forge50 -replace '50', '52') -MixinConfig $java21 })) 'Assert-ForgeMixinLevel accepts JAVA_21 mixins from Forge 52'
    Assert-That ($null -ne (Get-ErrorMessage { Assert-ForgeMixinLevel -JarName 'a.jar' -Metadata ($forge50 -replace '50', '51.0.22') -MixinConfig $java21 })) 'Assert-ForgeMixinLevel refuses them on Forge 51.0.22'
    Assert-That ($null -eq (Get-ErrorMessage { Assert-ForgeMixinLevel -JarName 'a.jar' -Metadata ($forge50 -replace '50', '51.0.23') -MixinConfig $java21 })) 'Assert-ForgeMixinLevel accepts them on Forge 51.0.23'
    Assert-That ($null -ne (Get-ErrorMessage { Assert-ForgeMixinLevel -JarName 'a.jar' -Metadata 'modLoader = "javafml"' -MixinConfig $java21 })) 'Assert-ForgeMixinLevel refuses a metadata file without a lowest version'
    . ([scriptblock]::Create((Get-FunctionSource 'check-release-artifacts.ps1' 'Assert-LoaderFloor')))
    foreach ($case in @('neoforge', '1.20.2', '20.2.62-beta', '20.2.63-beta'), @('neoforge', '1.20.4', '20.4', '20.4.45-beta'), @('neoforge', '1.20.6', '20.6.9-beta', '20.6.10-beta'), @('forge', '1.21.10', '60', '60.0.11')) {
        $loader, $minecraft, $tooLow, $lowest = $case
        $dependencies = "[[dependencies.chunkpruner]]`nmodId = `"$loader`"`nversionRange = `"[RANGE,)`"`n[[dependencies.chunkpruner]]`nmodId = `"minecraft`"`nversionRange = `"[$minecraft]`"`n"
        $message = Get-ErrorMessage { Assert-LoaderFloor -JarName 'a.jar' -Loader $loader -Minecraft $minecraft -Metadata ($dependencies -creplace 'RANGE', $tooLow) }
        Assert-That ($message -like "*accepts $loader $tooLow, but*") "Assert-LoaderFloor refuses $loader $tooLow for $minecraft ($message)"
        Assert-That ($null -eq (Get-ErrorMessage { Assert-LoaderFloor -JarName 'a.jar' -Loader $loader -Minecraft $minecraft -Metadata ($dependencies -creplace 'RANGE', $lowest) })) "Assert-LoaderFloor accepts $loader $lowest"
        Assert-That ($null -ne (Get-ErrorMessage { Assert-LoaderFloor -JarName 'a.jar' -Loader $loader -Minecraft $minecraft -Metadata 'modLoader = "javafml"' })) "Assert-LoaderFloor refuses $loader metadata without a range"
    }
    foreach ($case in @('[59,60),[60.0.11,)', $true), @('[59,60.0.5),[60.0.11,)', $false), @('[59,)', $false), @('[59,60),[60.0.10,)', $false), @('[59,60),60.0.11', $false)) {
        $range, $accepted = $case
        $message = Get-ErrorMessage { Assert-LoaderFloor -JarName 'a.jar' -Loader forge -Minecraft 1.21.10 -Metadata "modId = `"forge`"`nversionRange = `"$range`"`n" }
        Assert-That (($null -eq $message) -eq $accepted) "Assert-LoaderFloor $(if ($accepted) { 'accepts' } else { 'refuses' }) forge $range for 1.21.10 ($message)"
    }
    Assert-That ($null -eq (Get-ErrorMessage { Assert-LoaderFloor -JarName 'a.jar' -Loader forge -Minecraft 1.21.8 -Metadata '' })) 'Assert-LoaderFloor leaves the other bands alone'
    . ([scriptblock]::Create((Get-FunctionSource 'check-release-artifacts.ps1' 'Get-MetadataPath')))
    Assert-That ((Get-MetadataPath -Loader neoforge -Minecraft 1.20.2) -eq 'META-INF/mods.toml') 'Get-MetadataPath gives mods.toml for NeoForge 20.2'
    Assert-That ((Get-MetadataPath -Loader neoforge -Minecraft 1.20.4) -eq 'META-INF/mods.toml') 'Get-MetadataPath gives mods.toml for NeoForge 20.4'
    Assert-That ((Get-MetadataPath -Loader neoforge -Minecraft 1.20.6) -eq 'META-INF/neoforge.mods.toml') 'Get-MetadataPath gives neoforge.mods.toml from NeoForge 20.6'

    Assert-That ((Get-DeclaredRange -Loader forge -Patches '1.21', '1.21.1', '1.21.3') -eq '[1.21],[1.21.1],[1.21.3]') 'Get-DeclaredRange lists each patch for Forge'
    Assert-That ((Get-DeclaredRange -Loader neoforge -Patches '1.20.2') -eq '[1.20.2]') 'Get-DeclaredRange gives a single patch for NeoForge'
    Assert-That ((Get-DeclaredRange -Loader fabric -Patches '1.20.2') -eq '1.20.2') 'Get-DeclaredRange gives a single patch for Fabric'
    Assert-That ((Get-DeclaredRange -Loader fabric -Patches '26.1', '26.1.1', '26.1.2') -eq '>=26.1 <=26.1.2') 'Get-DeclaredRange gives the first and last patch for Fabric'
    $message = Get-ErrorMessage { Get-DeclaredRange -Loader fabric -Patches '1.21.1', '1.21.3' }
    Assert-That ($message -like '*a patch is missing in between*') "Get-DeclaredRange refuses a hole for Fabric ($message)"
    $targets = @((Get-VersionMatrix).bands | ForEach-Object { $_.compileTarget })
    $worlds = Get-Content -LiteralPath (Join-Path $ProjectRoot '.github/workflows/ci.yml') | Where-Object { $_ -match "^\s+minecraft: \[('.+')\]$" } | Select-Object -First 1
    $worldVersions = @([regex]::Matches($worlds, "'([^']+)'") | ForEach-Object { $_.Groups[1].Value })
    Assert-That (($worldVersions -join ' ') -eq ($targets -join ' ')) "the fixture worlds job of CI covers every band ($($worldVersions -join ', '))"
    $fixtures = Join-Path $ProjectRoot 'core/src/test/fixtures/worlds'
    $worldLists = Get-Content -LiteralPath (Join-Path $ProjectRoot 'core/src/test/java/fr/palawi/chunkpruner/core/fixture/FixtureWorlds.java') -Raw
    $missing = @($targets | ForEach-Object { $_, "$_-keep" } | Where-Object { -not (Test-Path -LiteralPath (Join-Path $fixtures $_)) -or -not $worldLists.Contains("`"$_`"") })
    Assert-That ($missing.Count -eq 0) "every band has its two committed worlds, listed in FixtureWorlds ($($missing -join ', '))"
    foreach ($loader in 'forge', 'fabric', 'neoforge') {
        $lists = @((Get-VersionMatrix).bands | Where-Object { $_.loaders.$loader } | ForEach-Object { [pscustomobject]@{ Target = $_.compileTarget; Patches = @($_.loaders.$loader.minecraft) } })
        $all = @($lists | ForEach-Object { $_.Patches })
        $sorted = @($all | Sort-Object -Property { [version]$_ } -Unique)
        Assert-That (($all -join ' ') -eq ($sorted -join ' ')) "the matrix gives each $loader patch to one band, in order"
        $missing = @($lists | Where-Object { $_.Patches -notcontains $_.Target } | ForEach-Object { $_.Target })
        Assert-That ($missing.Count -eq 0) "each $loader band declares the version it compiles against ($($missing -join ', '))"
    }

    # The first loader version of each range is one for the first patch of the list.
    $forgeMajors = @{ '1.20' = 46; '1.20.2' = 48; '1.20.3' = 49; '1.20.6' = 50; '1.21' = 51; '1.21.5' = 55; '1.21.9' = 59; '1.21.11' = 61; '26.1' = 62; '26.2' = 65; '26.3' = 66 }
    foreach ($band in (Get-VersionMatrix).bands) {
        $null = $band.bandRange -match '^\[([^,\])]+)(?:,([^\])]+))?([\])])$'
        $low, $high, $end = $Matches[1], $Matches[2], $Matches[3]
        if (-not $high) { $high = $low }
        foreach ($loader in (Get-LoaderNames $band)) {
            $patches = @($band.loaders.$loader.minecraft)
            $outside = @($patches | Where-Object { [version]$_ -lt [version]$low -or [version]$_ -gt [version]$high -or ($end -eq ')' -and $_ -eq $high) })
            Assert-That ($outside.Count -eq 0) "$($band.id) $loader lists patches of its band only ($($outside -join ', '))"
            if ($loader -eq 'fabric') { continue }
            $floor = (Get-BandProperties $band.loaders.$loader)['loader_version_range'] -replace '^\[([^,]+),.*$', '$1'
            $branch = if ($loader -eq 'forge') { "$($forgeMajors[$patches[0]])" } elseif ($patches[0] -like '1.*') { "$([version]$patches[0] | ForEach-Object { "$($_.Minor).$([Math]::Max($_.Build, 0))" })" } else { $patches[0] }
            Assert-That ($branch -and "$floor." -like "$branch.*") "$($band.id) $loader accepts the loader of $($patches[0]), $branch.x, from $floor"
            $packFile = Join-Path (Get-BandDirectory $band.loaders.$loader) 'src/main/resources/pack.mcmeta'
            if (-not (Test-Path -LiteralPath $packFile)) { continue }
            $pack = (Get-Content -LiteralPath $packFile -Raw | ConvertFrom-Json).pack
            $highest = @(@($pack.max_format, @($pack.supported_formats)[-1], $pack.pack_format) | Where-Object { $_ })[0]
            $needed = (Get-FixtureVersion $patches[-1]).DataPack
            Assert-That (@($highest)[0] -ge $needed) "$($band.id) $loader has a pack.mcmeta up to the data format of $($patches[-1]) ($highest, $needed needed)"
        }
    }

    # The jq that lists the CurseForge files, on the matrix and on one with an empty list.
    if (Get-Command jq -ErrorAction SilentlyContinue) {
        $workflow = Get-Content -LiteralPath (Join-Path $ProjectRoot '.github/workflows/ci.yml') -Raw
        $null = $workflow -match "publish=\$\(jq -c '([^']+)' versions/version-matrix\.json\)"
        $filter = Join-Path $dir 'publish.jq'
        Set-Content -LiteralPath $filter -Value $Matches[1] -Encoding ascii
        $matrixFile = Join-Path $ProjectRoot 'versions/version-matrix.json'
        $listed = Invoke-NativeCapture -FilePath 'jq' -Arguments @('-c', '-f', $filter, $matrixFile)
        $files = @(($listed.Output | ConvertFrom-Json).include | ForEach-Object { "$($_.artifact) $($_.game)" })
        $wanted = @(foreach ($band in (Get-VersionMatrix).bands) { foreach ($loader in $band.loaders.PSObject.Properties) { "$($loader.Value.artifact) $($loader.Value.minecraft -join "`n")" } })
        Assert-That (($files -join '|') -ceq ($wanted -join '|')) "CI uploads each file for the patches of the matrix ($($files.Count) files)"
        $emptyMatrix = Join-Path $dir 'empty-matrix.json'
        Set-Content -LiteralPath $emptyMatrix -Encoding ascii -Value '{"bands": [{"id": "x", "compileTarget": "1", "loaders": {"forge": {"artifact": "a", "minecraft": []}}}]}'
        $listed = Invoke-NativeCapture -FilePath 'jq' -Arguments @('-c', '-f', $filter, $emptyMatrix)
        Assert-That ($listed.Code -ne 0 -and $listed.Output -like '*x forge lists no Minecraft patch*') "CI refuses a loader without patches ($($listed.Output))"
    } else {
        Write-Host 'skip the list of the CurseForge files: jq is not installed'
    }

    . ([scriptblock]::Create((Get-FunctionSource 'check-release-artifacts.ps1' 'Assert-MinecraftRange')))
    $toml = "[[dependencies.chunkpruner]]`nmodId = `"forge`"`nversionRange = `"[46,)`"`n[[dependencies.chunkpruner]]`nmodId = `"minecraft`"`nmandatory = true`nversionRange = `"[1.20],[1.20.1]`"`n"
    Assert-That ($null -eq (Get-ErrorMessage { Assert-MinecraftRange -JarName 'a.jar' -Loader forge -Patches '1.20', '1.20.1' -Metadata $toml })) 'Assert-MinecraftRange accepts the range of the matrix'
    $message = Get-ErrorMessage { Assert-MinecraftRange -JarName 'a.jar' -Loader forge -Patches '1.20.1' -Metadata $toml }
    Assert-That ($message -like "*declares Minecraft '?1.20?,?1.20.1?', the matrix says*") "Assert-MinecraftRange refuses another range ($message)"
    $fabric = '{"depends": {"fabricloader": ">=0.15.0", "minecraft": ">=1.20 <=1.20.1"}}'
    Assert-That ($null -eq (Get-ErrorMessage { Assert-MinecraftRange -JarName 'a.jar' -Loader fabric -Patches '1.20', '1.20.1' -Metadata $fabric })) 'Assert-MinecraftRange reads fabric.mod.json'
    Assert-That ($null -ne (Get-ErrorMessage { Assert-MinecraftRange -JarName 'a.jar' -Loader fabric -Patches '1.20.1' -Metadata $fabric })) 'Assert-MinecraftRange refuses another Fabric range'

    . ([scriptblock]::Create((Get-FunctionSource 'check-release-artifacts.ps1' 'Assert-DisplayTest')))
    $message = Get-ErrorMessage { Assert-DisplayTest -JarName 'a.jar' -Metadata "[[mods]]`nmodId = `"chunkpruner`"`n" }
    Assert-That ($message -like '*no displayTest*') "Assert-DisplayTest refuses metadata without displayTest ($message)"
    Assert-That ($null -ne (Get-ErrorMessage { Assert-DisplayTest -JarName 'a.jar' -Metadata "displayTest = `"MATCH_VERSION`"" })) 'Assert-DisplayTest refuses another value'
    Assert-That ($null -eq (Get-ErrorMessage { Assert-DisplayTest -JarName 'a.jar' -Metadata "[[mods]]`ndisplayTest = `"IGNORE_SERVER_VERSION`"`n" })) 'Assert-DisplayTest accepts IGNORE_SERVER_VERSION'

    $message = Get-ErrorMessage { Assert-PackFormats -JarName 'a.jar' -Pack ('{"min_format": 64, "max_format": 94}' | ConvertFrom-Json) }
    Assert-That ($message -like '*starts at format 64 without pack_format*') "Assert-PackFormats refuses an old format without the older fields ($message)"
    foreach ($pack in '{"min_format": 65, "max_format": 81}', '{"pack_format": 69, "supported_formats": [69, 88], "min_format": 69, "max_format": 88}') {
        $message = Get-ErrorMessage { Assert-PackFormats -JarName 'a.jar' -Pack ($pack | ConvertFrom-Json) }
        Assert-That ($message -like '*which the client or the server refuses*') "Assert-PackFormats refuses a start between 65 and 81 ($message)"
    }
    foreach ($pack in '{}', '{"pack_format": 94}', '{"min_format": 101}', '{"pack_format": 1, "supported_formats": [1, 2], "min_format": 64, "max_format": 94}') {
        Assert-That ($null -ne (Get-ErrorMessage { Assert-PackFormats -JarName 'a.jar' -Pack ($pack | ConvertFrom-Json) })) "Assert-PackFormats refuses $pack"
    }
    $message = Get-ErrorMessage { Assert-FabricLoaderFloor -JarName 'a.jar' -Metadata $oldLoader -MixinConfig ([pscustomobject]@{ compatibilityLevel = 'JAVA_99' }) }
    Assert-That ($message -like '*no known Fabric Loader floor*') 'Assert-FabricLoaderFloor refuses a level it does not know'
    foreach ($pack in '{"min_format": [101, 1], "max_format": 107}', '{"pack_format": 15}', '{"pack_format": 64, "supported_formats": [64, 94], "min_format": 64, "max_format": 94}') {
        Assert-That ($null -eq (Get-ErrorMessage { Assert-PackFormats -JarName 'a.jar' -Pack ($pack | ConvertFrom-Json) })) "Assert-PackFormats accepts $pack"
    }

    $shellExe = (Get-Process -Id $PID).Path
    $sleeperArgs = @{ FilePath = $shellExe; ArgumentList = @('-NoProfile', '-Command', "'started'; Start-Sleep -Seconds 120"); RedirectStandardOutput = $serverOutput; PassThru = $true }
    if ($OnWindows) { $sleeperArgs.WindowStyle = 'Hidden' }
    $sleeper = Start-Process @sleeperArgs
    for ($i = 0; $i -lt 100 -and (Get-ServerOutput $dir) -notmatch 'started'; $i++) { Start-Sleep -Milliseconds 200 }
    Assert-That (-not $sleeper.HasExited -and (Get-ServerOutput $dir) -match 'started') 'Get-ServerOutput reads the output of a running server'
    New-Item -ItemType Directory -Path (Join-Path $dir 'logs') -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $dir 'bot-EndedBot.err.log') -Encoding ascii -Value 'no profile for protocol 1'
    $endedArgs = @{ FilePath = $shellExe; ArgumentList = @('-NoProfile', '-Command', 'exit 1'); PassThru = $true }
    if ($OnWindows) { $endedArgs.WindowStyle = 'Hidden' }
    $ended = Start-Process @endedArgs
    $ended.WaitForExit()
    $message = Get-ErrorMessage { Wait-ServerLog -ServerDir $dir -Process $sleeper -Pattern 'logged in' -Seconds 30 -Client $ended -ClientName 'EndedBot' }
    Assert-That ($message -like '*EndedBot ended before*no profile for protocol 1*') "Wait-ServerLog reports a join client that ended ($message)"
    Stop-ProcessTree $sleeper
    Assert-That $sleeper.HasExited 'Stop-ProcessTree kills a running process'
    Assert-That ($null -eq (Get-ErrorMessage { Stop-ProcessTree $sleeper })) 'Stop-ProcessTree accepts a process that already ended'

    # Packets of protocol 763 (1.20.1): length, id, then the fields. Both truncated ones are shorter
    # than their fields: a keep-alive holds 8 bytes, and this text announces 50.
    $botJava = Get-JavaExe -Version 17
    $botClasses = Join-Path $dir 'join-bot'
    Install-JoinBotClasses -JavaExe $botJava -Destination $botClasses
    $loginSuccess = [byte[]](1, 2)
    $truncatedKeepAlive = [byte[]](4, 35, 0, 0, 0)
    $truncatedDisconnect = [byte[]](5, 0, 50, 34, 111, 107)
    $botLog = Invoke-JoinBot -ServerBytes ($loginSuccess + $truncatedKeepAlive)
    Assert-That ($botLog -match 'network error: .*truncated packet of 4 bytes in phase PLAY') "JoinBot reports a truncated packet ($botLog)"
    $botLog = Invoke-JoinBot -ServerBytes $truncatedDisconnect
    Assert-That ($botLog -match 'network error: .*truncated packet of 5 bytes in phase LOGIN') "JoinBot reports a truncated text ($botLog)"

    $playLogin = [byte[]](1, 40)
    $leave = { param($Process) Start-Sleep -Seconds 2; $script:stayed = -not $Process.HasExited; Stop-JoinBot -Process $Process -WorkDir $dir -Name 'TestBot' }
    New-Item -ItemType File -Path (Get-JoinBotLeaveFile $dir 'TestBot') | Out-Null
    $botLog = Invoke-JoinBot -ServerBytes ($loginSuccess + $playLogin) -WhileRunning $leave
    Assert-That ($script:stayed -and ($botLog -match 'left after staying')) 'JoinBot stays until Stop-JoinBot, whatever leave file an earlier run left'
    $message = Get-ErrorMessage { Invoke-JoinBot -ServerBytes $loginSuccess -WhileRunning { param($Process) Stop-ProcessTree $Process; Stop-JoinBot -Process $Process -WorkDir $dir -Name 'TestBot' } }
    Assert-That ($message -like '*did not stay until it was asked to leave*') 'Stop-JoinBot refuses a client that ended before it was asked to leave'
    # CI shells end with 'exit $LASTEXITCODE': the 3 above is not the result of these tests.
    $global:LASTEXITCODE = 0
} finally {
    Remove-Item -LiteralPath $dir -Recurse -Force
}

if ($failures -gt 0) { throw "$failures script helper test(s) failed." }
Write-Host 'The script helpers behave as expected.' -ForegroundColor Green
