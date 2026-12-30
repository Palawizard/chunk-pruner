[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$BandId,
    [Parameter(Mandatory)]
    [ValidateSet('forge', 'fabric', 'neoforge')]
    [string]$Loader,
    # Another patch of the band, or another loader version, than the ones the band compiles against:
    # proves a patch before the band declares it (ADR-010), or the oldest loader the JAR accepts.
    [string]$Minecraft,
    [string]$LoaderVersion,
    # With -Loader forge on 1.20.1: NeoForge's own build of Forge 47.1, which loads the Forge JAR.
    [switch]$NeoForgeFork,
    # For a loader build that can hang after the stop command without the mod too (docs/TESTING.md):
    # the server is killed then, which is no failure as long as it saved its world.
    [switch]$AllowHang,
    [switch]$SkipBuild,
    [switch]$Fresh,
    [int]$ServerPort = 25566,
    [int]$RconPort = 25576,
    [int]$TimeoutMinutes = 10
)

# Production smoke test: install the loader's real dedicated server for one band, drop
# the packaged JAR into mods/, boot the server, check that the mod logged its loaded
# line, run the scenarios of scripts/smoke-scenarios.ps1 over several boots of the same
# world, stop the server over RCON and check that it shut down cleanly each time. This
# tests the file players install, not a dev run (gradlew runServer).

. (Join-Path $PSScriptRoot 'common.ps1')
. (Join-Path $PSScriptRoot 'vanilla-server.ps1')
. (Join-Path $PSScriptRoot 'smoke-scenarios.ps1')
. (Join-Path $PSScriptRoot 'smoke-verdict.ps1')

$band = (Get-VersionMatrix).bands | Where-Object { $_.id -eq $BandId } | Select-Object -First 1
if (-not $band) { throw "Unknown band '$BandId'." }
$loaderConfig = $band.loaders.$Loader
if (-not $loaderConfig) { throw "Loader '$Loader' is not defined for band '$BandId'." }

$modProps = Get-ModProperties
$bandProps = Get-BandProperties $loaderConfig
$modId = $modProps['mod_id']
$expectedLine = "[$modId] loaded on $Loader, band $BandId"
$rconPassword = "$modId-smoke"
$cacheRoot = Join-Path $ProjectRoot 'build/prod-smoke'
$loaderProperty = switch ($Loader) { 'fabric' { 'fabric_loader_version' } 'forge' { 'forge_version' } 'neoforge' { 'neo_version' } }
$serverName = "$BandId-$Loader"
if ($Minecraft -or $LoaderVersion) { $serverName += "-$Minecraft-$LoaderVersion" }
if ($NeoForgeFork) {
    if ($Loader -ne 'forge' -or $BandId -ne '1.20-1.20.1' -or -not $LoaderVersion) { throw '-NeoForgeFork needs -BandId 1.20-1.20.1 -Loader forge -LoaderVersion 47.1.x.' }
    $serverName += '-neoforge'
}
if (-not $Minecraft) { $Minecraft = $band.compileTarget }
if (-not $LoaderVersion) { $LoaderVersion = $bandProps[$loaderProperty] }
$serverDir = Join-Path $cacheRoot $serverName
$installedMarker = Join-Path $serverDir '.installed'

function Get-File {
    param([string]$Url, [string]$Destination)
    if (Test-Path -LiteralPath $Destination) { return }
    New-Item -ItemType Directory -Path (Split-Path -Parent $Destination) -Force | Out-Null
    Write-Host "  download $Url"
    $partial = "$Destination.part"
    Invoke-WebRequest -Uri $Url -OutFile $partial -UseBasicParsing -TimeoutSec 300
    Move-Item -LiteralPath $partial -Destination $Destination -Force
}

function Get-ModJar {
    $libs = Join-Path (Get-BandDirectory $loaderConfig) 'build/libs'
    $name = "$($loaderConfig.artifact)-$($modProps['mod_version']).jar"
    $jar = Join-Path $libs $name
    if (-not (Test-Path -LiteralPath $jar)) { throw "No release JAR $name in $libs. Build the band first." }
    return $jar
}

function Install-FabricServer {
    $installers = Invoke-RestMethod -Uri 'https://meta.fabricmc.net/v2/versions/installer' -TimeoutSec 120
    $installer = ($installers | Where-Object { $_.stable } | Select-Object -First 1).version
    $url = "https://meta.fabricmc.net/v2/versions/loader/$Minecraft/$LoaderVersion/$installer/server/jar"
    Get-File -Url $url -Destination (Join-Path $serverDir 'fabric-server-launch.jar')
}

function Install-InstallerServer {
    param([string]$Url, [string]$JavaExe)
    $installer = Join-Path $cacheRoot "_installers/$(Split-Path -Leaf $Url)"
    Get-File -Url $Url -Destination $installer
    Write-Host "  installServer ($BandId/$Loader)"
    $log = Join-Path $serverDir 'install.log'
    # The installer writes its own log next to the current directory, so run it from the server folder.
    Push-Location -LiteralPath $serverDir
    try { $run = Invoke-NativeCapture -FilePath $JavaExe -Arguments @('-jar', $installer, '--installServer', $serverDir) } finally { Pop-Location }
    Set-Content -LiteralPath $log -Value $run.Output -Encoding utf8
    if ($run.Code -ne 0) { throw "installServer failed (exit code $($run.Code)), see $log." }
}

function Get-InstallerLaunchArgs {
    $libraries = Join-Path $serverDir 'libraries'
    $argsName = if ($OnWindows) { 'win_args.txt' } else { 'unix_args.txt' }
    $argsFile = Get-ChildItem -LiteralPath $libraries -Recurse -Filter $argsName -File -ErrorAction SilentlyContinue |
        Select-Object -First 1
    $launch = @()
    if (Test-Path -LiteralPath (Join-Path $serverDir 'user_jvm_args.txt')) { $launch += '@user_jvm_args.txt' }
    if ($argsFile) {
        $relative = $argsFile.FullName.Substring($serverDir.Length).TrimStart('\', '/')
        $launch += "@$relative"
    } else {
        $shim = Get-ChildItem -LiteralPath $serverDir -Filter '*-shim.jar' -File -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $shim) { throw "The installer produced neither $argsName nor a shim JAR in $serverDir." }
        $launch += @('-jar', $shim.Name)
    }
    return $launch + 'nogui'
}

function Write-ServerConfig {
    Write-VanillaServerConfig -ServerDir $serverDir -Properties (@(
        'online-mode=false'
        "server-port=$ServerPort"
        'enable-rcon=true'
        "rcon.port=$RconPort"
        "rcon.password=$rconPassword"
        'view-distance=4'
        'simulation-distance=4'
        'spawn-protection=0'
        'level-name=smokeworld'
        # 26.3 turns the whitelist on by default; the join client is not on it.
        'white-list=false'
        # The join client stands in the air after a teleport; without this the server kicks it.
        'allow-flight=true'
    ) + @(Get-SmokeServerProperties))
}

function Reset-ServerState {
    param([string]$ModJar)
    $mods = Join-Path $serverDir 'mods'
    if (Test-Path -LiteralPath $mods) { Remove-Item -LiteralPath $mods -Recurse -Force }
    New-Item -ItemType Directory -Path $mods -Force | Out-Null
    Copy-Item -LiteralPath $ModJar -Destination $mods
    foreach ($stale in 'smokeworld', 'logs', 'crash-reports', 'config/chunkpruner.json') {
        $path = Join-Path $serverDir $stale
        if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Recurse -Force }
    }
}

function Get-ServerLog {
    $latest = Join-Path $serverDir 'logs/latest.log'
    $stdout = Join-Path $serverDir 'smoke.stdout.log'
    $text = ''
    foreach ($path in $latest, $stdout) {
        if (Test-Path -LiteralPath $path) { $text += (Get-Content -LiteralPath $path -Raw -ErrorAction SilentlyContinue) }
    }
    return $text
}

function Invoke-Server {
    # Boots the server, runs $WhileRunning once it is ready, stops it over RCON and returns the
    # log of this boot. Every problem, a failure in $WhileRunning included, is thrown in one report
    # after the server stopped.
    param([string]$JavaExe, [string[]]$LaunchArgs, [string]$Boot, [scriptblock]$WhileRunning, [int]$StopSeconds = 60)
    $stdout = Join-Path $serverDir 'smoke.stdout.log'
    $stderr = Join-Path $serverDir 'smoke.stderr.log'
    Remove-Item -LiteralPath $stdout, $stderr -Force -ErrorAction SilentlyContinue
    # The log of the previous boot would show its 'Done' line, and its checks, before this server starts.
    $previousLog = Join-Path $serverDir 'logs/latest.log'
    if (Test-Path -LiteralPath $previousLog) { Remove-Item -LiteralPath $previousLog -Force }

    Write-Host "Starting the $BandId/$Loader dedicated server with the release JAR ($Boot)"
    $startArgs = @{
        FilePath               = $JavaExe
        ArgumentList           = $LaunchArgs
        WorkingDirectory       = $serverDir
        RedirectStandardOutput = $stdout
        RedirectStandardError  = $stderr
        PassThru               = $true
    }
    if ($OnWindows) { $startArgs.WindowStyle = 'Hidden' }
    $process = Start-Process @startArgs
    # Windows PowerShell 5.1 only keeps the exit code of a process whose handle was read.
    $null = $process.Handle

    $deadline = (Get-Date).AddMinutes($TimeoutMinutes)
    $started = $false
    $scenarioError = $null
    $rconError = $null
    $killed = $false
    $script:serverProcess = $process
    try {
        while (-not $started -and (Get-Date) -lt $deadline -and -not $process.HasExited) {
            Start-Sleep -Seconds 1
            $started = (Get-ServerLog) -match 'Done \([^)]+\)! For help'
        }
        if ($started) {
            if ($WhileRunning) {
                try { & $WhileRunning } catch { $scenarioError = "$($_.Exception.Message) ($(@($_.ScriptStackTrace -split "`r?`n")[0]))" }
            }
            try {
                Invoke-Rcon -Port $RconPort -Password $rconPassword -Command 'stop' -Pattern 'Stopping the server' -Retries 30 | Out-Null
                $process.WaitForExit($StopSeconds * 1000) | Out-Null
            } catch { $rconError = $_.Exception.Message }
        }
    } finally {
        if (-not $process.HasExited) {
            $killed = $true
            Write-Host '  server still running, killing it'
            Stop-ProcessTree $process
        }
    }

    $log = Get-ServerLog
    $exitCode = $null
    if ($process.HasExited) { $exitCode = $process.ExitCode }
    $nl = [Environment]::NewLine
    $outputTail = @($stdout, $stderr | ForEach-Object { Get-Content -LiteralPath $_ -Tail 30 -ErrorAction SilentlyContinue }) -join $nl
    $problems = @(Get-SmokeProblems -Log $log -LoadedLine $expectedLine -Started $started -ScenarioError $scenarioError `
            -RconError $rconError -Killed $killed -ExitCode $exitCode -OutputTail $outputTail -HangAllowed ([bool]$AllowHang))
    if ($problems.Count -gt 0) { throw "$BandId/$Loader, $Boot`:$nl- $($problems -join "$nl- ")" }
    Write-Host "  log: $expectedLine"
    return $log
}

if (-not $SkipBuild) {
    Invoke-Gradle -ProjectDirectory (Get-BandDirectory $loaderConfig) -GradleJava $loaderConfig.gradleJava -Arguments @('build')
}

if ($Fresh -and (Test-Path -LiteralPath $serverDir)) { Remove-Item -LiteralPath $serverDir -Recurse -Force }
New-Item -ItemType Directory -Path $serverDir -Force | Out-Null

$javaExe = Get-JavaExe -Version $band.java
$modJar = Get-ModJar

$installKey = switch ($Loader) {
    'fabric' { "fabric $Minecraft $LoaderVersion" }
    'forge' { "$(if ($NeoForgeFork) { 'neoforge fork' } else { 'forge' }) $Minecraft-$LoaderVersion" }
    'neoforge' { "neoforge $LoaderVersion" }
}
$installed = if (Test-Path -LiteralPath $installedMarker) { (Get-Content -LiteralPath $installedMarker -Raw).Trim() } else { '' }
# Files without the marker are what an interrupted installation left.
if ($installed -ne $installKey -and (Get-ChildItem -LiteralPath $serverDir -Force)) {
    Write-Host "  cached server is '$installed', this run wants '$installKey': reinstalling"
    Remove-Item -LiteralPath $serverDir -Recurse -Force
    New-Item -ItemType Directory -Path $serverDir -Force | Out-Null
    $installed = ''
}
if (-not $installed) {
    switch ($Loader) {
        'fabric' { Install-FabricServer }
        'forge' {
            $version = "$Minecraft-$LoaderVersion"
            $maven = if ($NeoForgeFork) { 'https://maven.neoforged.net/releases/net/neoforged' } else { 'https://maven.minecraftforge.net/net/minecraftforge' }
            Install-InstallerServer -JavaExe $javaExe -Url "$maven/forge/$version/forge-$version-installer.jar"
        }
        'neoforge' {
            Install-InstallerServer -JavaExe $javaExe -Url "https://maven.neoforged.net/releases/net/neoforged/neoforge/$LoaderVersion/neoforge-$LoaderVersion-installer.jar"
        }
    }
    Set-Content -LiteralPath $installedMarker -Value $installKey -Encoding ascii
}

Write-ServerConfig
Reset-ServerState -ModJar $modJar
if ($Loader -eq 'fabric') {
    $launchArgs = @('-Xmx2G', '-jar', 'fabric-server-launch.jar', 'nogui')
} else {
    $launchArgs = Get-InstallerLaunchArgs
}
Invoke-SmokeScenarios -JavaExe $javaExe -LaunchArgs $launchArgs
Write-Host "$BandId/$Loader OK on Minecraft $Minecraft, $Loader $LoaderVersion`: the release JAR loaded on a real dedicated server, every scenario passed, and the server $(if ($AllowHang) { 'saved its world' } else { 'stopped cleanly' }) each time." -ForegroundColor Green
