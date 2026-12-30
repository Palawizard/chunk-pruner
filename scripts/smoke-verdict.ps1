# The end-of-boot checks of the production-JAR smoke test, dot-sourced by prod-smoke.ps1 after
# vanilla-server.ps1. Works on Windows PowerShell 5.1 and on PowerShell 7.

function Get-SmokeProblems {
    # Returns every problem of one boot, none when it passed. $ExitCode is null when the process is
    # still running after it was killed.
    param(
        [string]$Log,
        [string]$LoadedLine,
        [bool]$Started,
        [string]$ScenarioError,
        [string]$RconError,
        [bool]$Killed,
        [Nullable[int]]$ExitCode,
        # The end of the server's output, shown when it never started.
        [string]$OutputTail,
        # The loader build is known to hang once the world is saved.
        [bool]$HangAllowed
    )
    $stillRunning = 'its process is still running after being killed: stop it before the next run.'
    if (-not $Started) {
        $state = "it exited with code $ExitCode"
        if ($Killed) { $state = 'it was still starting at the timeout and was killed' }
        "it never reached 'Done! For help': $state.$([Environment]::NewLine)$OutputTail"
        if ($Killed -and $null -eq $ExitCode) { $stillRunning }
        return
    }
    if ($ScenarioError) { $ScenarioError }
    if (-not $Log.Contains($LoadedLine)) { "its log has no '$LoadedLine' line." }
    if ($RconError) { "it could not be stopped over RCON: $RconError" }
    elseif ($Killed) { if (-not $HangAllowed) { 'it did not exit in time after the stop command and was killed.' } }
    elseif ($ExitCode -ne 0) { "it exited with code $ExitCode after the stop command." }
    if ($null -eq $ExitCode) { $stillRunning }
    $saveProblem = Get-SaveProblem $Log
    if ($saveProblem) { "it $saveProblem" }
    # The mod's own messages, with its logger name (Forge, NeoForge) or without (Fabric), the loader's
    # about its resources (pack.mcmeta) or its JAR, Mixin's about its config or refmap, and the mod's
    # frames in a stack trace someone else logged.
    $aboutMod = '/(WARN|ERROR|FATAL)\].*(\[chunkpruner/|Chunk Pruner:|mod[:/]chunkpruner|chunkpruner\.(mixins|refmap)\.json|chunk-pruner-[0-9.]+-(forge|fabric|neoforge)-)|^\s+at .*\bfr\.palawi\.chunkpruner\.'
    $warnings = @($Log -split "`r?`n" | Where-Object { $_ -match $aboutMod } | ForEach-Object { $_.Trim() } | Select-Object -Unique)
    if ($warnings.Count -gt 0) { "it logged warnings or errors about the mod:$([Environment]::NewLine)$($warnings -join [Environment]::NewLine)" }
}
