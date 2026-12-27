# Helpers for the fixture world scripts, dot-sourced after common.ps1: a vanilla dedicated
# server downloaded from Mojang (checked against the SHA-1 of the version manifest), a small
# RCON client and the headless join client from testmod/join-bot.
# Works on Windows PowerShell 5.1 and on PowerShell 7.

# Java, protocol and data pack format (its major number) of each version, from the version.json of
# Mojang's server JAR and the version manifest.
$fixtureVersions = @{
    '1.20' = @{ Java = 17; Protocol = 763; DataPack = 15 }
    '1.20.1' = @{ Java = 17; Protocol = 763; DataPack = 15 }
    '1.20.2' = @{ Java = 17; Protocol = 764; DataPack = 18 }
    '1.20.3' = @{ Java = 17; Protocol = 765; DataPack = 26 }
    '1.20.4' = @{ Java = 17; Protocol = 765; DataPack = 26 }
    '1.20.5' = @{ Java = 21; Protocol = 766; DataPack = 41 }
    '1.20.6' = @{ Java = 21; Protocol = 766; DataPack = 41 }
    '1.21' = @{ Java = 21; Protocol = 767; DataPack = 48 }
    '1.21.1' = @{ Java = 21; Protocol = 767; DataPack = 48 }
    '1.21.2' = @{ Java = 21; Protocol = 768; DataPack = 57 }
    '1.21.3' = @{ Java = 21; Protocol = 768; DataPack = 57 }
    '1.21.4' = @{ Java = 21; Protocol = 769; DataPack = 61 }
    '1.21.5' = @{ Java = 21; Protocol = 770; DataPack = 71 }
    '1.21.6' = @{ Java = 21; Protocol = 771; DataPack = 80 }
    '1.21.7' = @{ Java = 21; Protocol = 772; DataPack = 81 }
    '1.21.8' = @{ Java = 21; Protocol = 772; DataPack = 81 }
    '1.21.9' = @{ Java = 21; Protocol = 773; DataPack = 88 }
    '1.21.10' = @{ Java = 21; Protocol = 773; DataPack = 88 }
    '1.21.11' = @{ Java = 21; Protocol = 774; DataPack = 94 }
    '26.1' = @{ Java = 25; Protocol = 775; DataPack = 101 }
    '26.1.1' = @{ Java = 25; Protocol = 775; DataPack = 101 }
    '26.1.2' = @{ Java = 25; Protocol = 775; DataPack = 101 }
    '26.2' = @{ Java = 25; Protocol = 776; DataPack = 107 }
    '26.3' = @{ Java = 25; Protocol = 777; DataPack = 121 }
}

function Get-FixtureVersion {
    param([string]$Minecraft)
    if (-not $fixtureVersions.ContainsKey($Minecraft)) {
        throw "No fixture settings for Minecraft $Minecraft. Known versions: $($fixtureVersions.Keys -join ', ')."
    }
    return $fixtureVersions[$Minecraft]
}

function Get-FileSha1 {
    param([string]$Path)
    $sha1 = [System.Security.Cryptography.SHA1]::Create()
    $stream = [System.IO.File]::OpenRead($Path)
    try {
        return ([BitConverter]::ToString($sha1.ComputeHash($stream)) -replace '-', '').ToLowerInvariant()
    } finally {
        $stream.Dispose()
        $sha1.Dispose()
    }
}

function Install-VanillaServer {
    # Returns the path of the cached server JAR for one Minecraft version.
    param([string]$Minecraft, [string]$CacheRoot)
    $jar = Join-Path (Join-Path $CacheRoot $Minecraft) 'server.jar'
    $manifest = Invoke-RestMethod -Uri 'https://piston-meta.mojang.com/mc/game/version_manifest_v2.json' -TimeoutSec 120
    $entry = $manifest.versions | Where-Object { $_.id -eq $Minecraft } | Select-Object -First 1
    if (-not $entry) { throw "Minecraft $Minecraft is not in the Mojang version manifest." }
    $server = (Invoke-RestMethod -Uri $entry.url -TimeoutSec 120).downloads.server
    if ((Test-Path -LiteralPath $jar) -and ((Get-FileSha1 $jar) -eq $server.sha1)) { return $jar }
    New-Item -ItemType Directory -Path (Split-Path -Parent $jar) -Force | Out-Null
    Write-Host "  download $($server.url)"
    Invoke-WebRequest -Uri $server.url -OutFile "$jar.part" -UseBasicParsing -TimeoutSec 600
    $actual = Get-FileSha1 "$jar.part"
    if ($actual -ne $server.sha1) { throw "server.jar for $Minecraft has SHA-1 $actual, the manifest says $($server.sha1)." }
    Move-Item -LiteralPath "$jar.part" -Destination $jar -Force
    return $jar
}

function Write-VanillaServerConfig {
    # The servers run in offline mode: only this machine can join them or reach their RCON port.
    param([string]$ServerDir, [string[]]$Properties)
    Set-Content -LiteralPath (Join-Path $ServerDir 'eula.txt') -Value 'eula=true' -Encoding ascii
    Set-Content -LiteralPath (Join-Path $ServerDir 'server.properties') -Value (@('server-ip=127.0.0.1') + $Properties) -Encoding ascii
}

function Start-VanillaServer {
    param([string]$ServerDir, [string]$JavaExe, [string]$ServerJar)
    $startArgs = @{
        FilePath               = $JavaExe
        ArgumentList           = @('-Xmx2G', '-jar', $ServerJar, 'nogui')
        WorkingDirectory       = $ServerDir
        RedirectStandardOutput = (Join-Path $ServerDir 'server.stdout.log')
        RedirectStandardError  = (Join-Path $ServerDir 'server.stderr.log')
        PassThru               = $true
    }
    if ($OnWindows) { $startArgs.WindowStyle = 'Hidden' }
    $process = Start-Process @startArgs
    # Windows PowerShell 5.1 only keeps the exit code of a process whose handle was read.
    $null = $process.Handle
    return $process
}

function Wait-ServerStopped {
    # Waits for a server that was sent the stop command, and fails unless it saved its world and
    # exited with code 0. It logs "Stopping server" before it saves, so that line proves nothing.
    param([System.Diagnostics.Process]$Process, [string]$ServerDir, [int]$Seconds = 120)
    if (-not $Process.WaitForExit($Seconds * 1000)) { throw "The server did not stop within $Seconds s." }
    # Only the wait without a limit also waits for the last lines of a redirected output.
    $Process.WaitForExit()
    if ($Process.ExitCode -ne 0) { throw "The server exited with code $($Process.ExitCode) after the stop command." }
    $saveProblem = Get-SaveProblem (Get-ServerOutput $ServerDir)
    if ($saveProblem) { throw "The server $saveProblem" }
}

function Get-SaveFailure {
    # Returns the first line where the game says that it could not write a part of the world.
    param([string]$Log)
    $failure = [regex]::Match($Log, 'Failed to (save|store) (entity )?chunk.*|Failed to save (level|player data).*|Could not save data.*|Couldn''t save (stats|player advancements).*|Failed to synchronize chunks.*|Exception (stopping the server|closing the level).*')
    if ($failure.Success) { return $failure.Value.Trim() }
}

function Get-SaveProblem {
    # Returns what the log shows missing or failed in the save of a stopped server, nothing when it
    # is complete. From 26.3, the game logs each dimension but no longer "All dimensions are saved".
    param([string]$Log)
    # The whole boot counts: the game does not write a chunk again at the stop when its write failed.
    $failure = Get-SaveFailure $Log
    if ($failure) { return "failed to save the world: $failure" }
    $stop = $Log.LastIndexOf('Stopping server')
    if ($stop -lt 0) { return 'did not log that it was stopping.' }
    $end = $Log.Substring($stop)
    $missing = @('overworld', 'the_nether', 'the_end' | Where-Object { $end -notmatch "Saving chunks for level '.*'/minecraft:$_" })
    if ($missing.Count -gt 0) { return "did not save $($missing -join ', ') when it stopped." }
    if ($Log -notmatch 'Starting minecraft server version 26\.(?![12]\b)' -and $end -notmatch 'All dimensions are saved') {
        return 'did not finish saving the world when it stopped.'
    }
}

function Get-ServerOutput {
    # Everything the server printed since it started. logs/latest.log misses the lines before
    # midnight: the game archives it when the date changes.
    param([string]$ServerDir)
    # The cast makes an empty text of a file that is still empty.
    return [string](Get-Content -LiteralPath (Join-Path $ServerDir 'server.stdout.log') -Raw)
}

function Get-ServerLogText {
    param([string]$ServerDir)
    $latest = Join-Path $ServerDir 'logs/latest.log'
    if (-not (Test-Path -LiteralPath $latest)) { return '' }
    $text = Get-Content -LiteralPath $latest -Raw -ErrorAction SilentlyContinue
    if ($null -eq $text) { return '' }
    return $text
}

function Wait-ServerLog {
    # With a join client, its early end stops the wait and its own output gives the reason.
    param([string]$ServerDir, [System.Diagnostics.Process]$Process, [string]$Pattern, [int]$Seconds, [int]$Offset = 0,
        [System.Diagnostics.Process]$Client, [string]$ClientName, [string]$ClientDir = $ServerDir)
    $deadline = (Get-Date).AddSeconds($Seconds)
    while ((Get-Date) -lt $deadline) {
        $text = Get-ServerLogText $ServerDir
        if ($text.Length -gt $Offset -and $text.Substring($Offset) -match $Pattern) { return }
        if ($Process.HasExited) { throw "The server stopped while waiting for '$Pattern'." }
        if ($Client -and $Client.HasExited) {
            $clientErrors = Get-Content -LiteralPath (Join-Path $ClientDir "bot-$ClientName.err.log") -Raw -ErrorAction SilentlyContinue
            throw "The join client $ClientName ended before the server logged '$Pattern': $(Get-JoinBotLog $ClientDir $ClientName) $clientErrors"
        }
        Start-Sleep -Milliseconds 500
    }
    throw "The server log has no '$Pattern' after $Seconds s."
}

function Stop-ProcessTree {
    # Kills a process that is still running, with its children. It runs in finally blocks, so a
    # failure is printed and not thrown: it must not hide the error that led there.
    param([System.Diagnostics.Process]$Process)
    if ($Process.HasExited) { return }
    $killError = ''
    if ($PSVersionTable.PSEdition -eq 'Desktop') {
        # The .NET Framework has no Kill(bool).
        $killError = (Invoke-NativeCapture -FilePath 'taskkill.exe' -Arguments @('/PID', "$($Process.Id)", '/T', '/F')).Output
    } else {
        try { $Process.Kill($true) } catch { $killError = $_.Exception.Message }
    }
    if (-not $Process.WaitForExit(30000)) {
        Write-Host "  process $($Process.Id) is still running after being killed, stop it by hand: $killError" -ForegroundColor Red
    }
}

function Read-RconBytes {
    param([System.IO.Stream]$Stream, [int]$Count)
    $buffer = New-Object byte[] $Count
    $offset = 0
    while ($offset -lt $Count) {
        $read = $Stream.Read($buffer, $offset, $Count - $offset)
        if ($read -le 0) { throw 'RCON connection closed.' }
        $offset += $read
    }
    return , $buffer
}

function Send-RconRequest {
    param([System.IO.Stream]$Stream, [int]$RequestId, [int]$Type, [string]$Body)
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($Body)
    $length = 4 + 4 + $bytes.Length + 2
    $packet = New-Object byte[] (4 + $length)
    [Array]::Copy([BitConverter]::GetBytes([int]$length), 0, $packet, 0, 4)
    [Array]::Copy([BitConverter]::GetBytes($RequestId), 0, $packet, 4, 4)
    [Array]::Copy([BitConverter]::GetBytes($Type), 0, $packet, 8, 4)
    [Array]::Copy($bytes, 0, $packet, 12, $bytes.Length)
    $Stream.Write($packet, 0, $packet.Length)
    $Stream.Flush()
}

function Read-RconReply {
    param([System.IO.Stream]$Stream)
    $lengthBytes = Read-RconBytes -Stream $Stream -Count 4
    $payload = Read-RconBytes -Stream $Stream -Count ([BitConverter]::ToInt32($lengthBytes, 0))
    return @{
        Id   = [BitConverter]::ToInt32($payload, 0)
        Body = [System.Text.Encoding]::UTF8.GetString($payload, 8, $payload.Length - 10)
    }
}

function Invoke-Rcon {
    # Sends one command and returns the server's answer. The listener opens a little after the
    # "Done" line, so the connection and the login are retried. The command is sent only once:
    # after a lost answer the server may have run it. With a pattern, an answer that does not match
    # it is an error: RCON itself reports a refused command like any other. Each command is also
    # appended to $script:rconLog so the fixture note can list them.
    param([int]$Port, [string]$Password, [string]$Command, [string]$Pattern, [int]$Retries = 0)
    $attempt = 0
    while ($true) {
        $client = New-Object System.Net.Sockets.TcpClient
        try {
            $client.Connect('127.0.0.1', $Port)
            $stream = $client.GetStream()
            $stream.ReadTimeout = 15000
            Send-RconRequest -Stream $stream -RequestId 1 -Type 3 -Body $Password
            $loginId = (Read-RconReply -Stream $stream).Id
            break
        } catch {
            $client.Dispose()
            $attempt++
            if ($attempt -gt $Retries) { throw "RCON on port ${Port}: no login after $attempt attempt(s): $($_.Exception.Message)" }
            Start-Sleep -Seconds 1
        }
    }
    try {
        if ($loginId -ne 1) { throw 'the server refused the password.' }
        # The server thread can be busy generating terrain for a while before it answers.
        $stream.ReadTimeout = 60000
        Send-RconRequest -Stream $stream -RequestId 2 -Type 2 -Body $Command
        $answer = (Read-RconReply -Stream $stream).Body.Trim()
    } catch {
        throw "RCON '$Command' on port $Port failed: $($_.Exception.Message)"
    } finally {
        $client.Dispose()
    }
    $script:rconLog += , @{ Time = (Get-Date).ToUniversalTime().ToString('HH:mm:ss'); Command = $Command; Answer = $answer }
    Write-Host "  rcon> $Command -> $answer"
    if ($Pattern -and $answer -notmatch $Pattern) { throw "RCON '$Command' answered '$answer', expected /$Pattern/." }
    return $answer
}

function Install-JoinBotClasses {
    param([string]$JavaExe, [string]$Destination)
    if (Test-Path -LiteralPath $Destination) { Remove-Item -LiteralPath $Destination -Recurse -Force }
    $javacName = 'javac'
    if ($OnWindows) { $javacName = 'javac.exe' }
    $javac = Join-Path (Split-Path -Parent $JavaExe) $javacName
    & $javac -d $Destination @(Get-JoinBotSources)
    if ($LASTEXITCODE -ne 0) { throw "javac failed on the join bot (exit code $LASTEXITCODE)." }
}

function Start-JoinBotProcess {
    param([string]$JavaExe, [string]$ClassDir, [string]$WorkDir, [int]$Port, [int]$Protocol, [string]$Name,
        [int]$StaySeconds, [int]$ViewDistance)
    # Stop-JoinBot creates this file; one left by an earlier run would make the client leave at once.
    $leaveFile = Get-JoinBotLeaveFile $WorkDir $Name
    if (Test-Path -LiteralPath $leaveFile) { Remove-Item -LiteralPath $leaveFile }
    $botArgs = @('-cp', $ClassDir, 'JoinBot', '--port', "$Port", '--protocol', "$Protocol", '--name', $Name,
        '--stay-seconds', "$StaySeconds", '--timeout-seconds', '120', '--view-distance', "$ViewDistance", '--leave-file', (Split-Path -Leaf $leaveFile))
    $startArgs = @{
        FilePath               = $JavaExe
        ArgumentList           = $botArgs
        WorkingDirectory       = $WorkDir
        RedirectStandardOutput = (Join-Path $WorkDir "bot-$Name.log")
        RedirectStandardError  = (Join-Path $WorkDir "bot-$Name.err.log")
        PassThru               = $true
    }
    if ($OnWindows) { $startArgs.WindowStyle = 'Hidden' }
    return Start-Process @startArgs
}

function Get-JoinBotLeaveFile {
    param([string]$WorkDir, [string]$Name)
    return Join-Path $WorkDir "bot-$Name.leave"
}

function Stop-JoinBot {
    # Asks the client to leave by itself, as a player does. A kick is not used to end the join: when
    # the server closes a connection that still has unread packets of the client, Windows can drop
    # the disconnect packet before the client reads it.
    param([System.Diagnostics.Process]$Process, [string]$WorkDir, [string]$Name)
    if ($Process.HasExited) { throw "The join client $Name did not stay until it was asked to leave: $(Get-JoinBotLog $WorkDir $Name)" }
    New-Item -ItemType File -Path (Get-JoinBotLeaveFile $WorkDir $Name) -Force | Out-Null
    if (-not $Process.WaitForExit(30000)) { throw "The join client $Name did not leave within 30 s." }
    # The overload without a timeout also waits for the redirected output to be written.
    $Process.WaitForExit()
    $text = Get-JoinBotLog $WorkDir $Name
    if ($text -notmatch 'joined the world' -or $text -notmatch 'left after staying') {
        throw "The join client $Name did not join, or did not leave by itself: $text"
    }
}

function Get-JoinBotLog {
    param([string]$WorkDir, [string]$Name)
    $path = Join-Path $WorkDir "bot-$Name.log"
    if (-not (Test-Path -LiteralPath $path)) { return '' }
    $text = Get-Content -LiteralPath $path -Raw -ErrorAction SilentlyContinue
    if ($null -eq $text) { return '' }
    return $text
}
