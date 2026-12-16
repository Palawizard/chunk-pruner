# The end-of-boot checks of the production-JAR smoke test, dot-sourced by prod-smoke.ps1. Works on
# Windows PowerShell 5.1 and on PowerShell 7.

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
        [string]$OutputTail
    )
    if (-not $Started) {
        $state = "it exited with code $ExitCode"
        if ($Killed) { $state = 'it was still starting at the timeout and was killed' }
        return "it never reached 'Done! For help': $state.$([Environment]::NewLine)$OutputTail"
    }
    if ($ScenarioError) { $ScenarioError }
    if (-not $Log.Contains($LoadedLine)) { "its log has no '$LoadedLine' line." }
    if ($RconError) { "it could not be stopped over RCON: $RconError" }
    elseif ($Killed) { 'it did not exit within 60 s of the stop command and was killed.' }
    elseif ($ExitCode -ne 0) { "it exited with code $ExitCode after the stop command." }
    if ($null -eq $ExitCode) { 'its process is still running after being killed: stop it before the next run.' }
    if ($Log -notmatch 'All dimensions are saved') { 'it did not finish saving the world when it stopped.' }
    # Forge reads the mod's pack.mcmeta for the mod's resources and warns when it is missing or not valid.
    $packProblem = @($Log -split "`r?`n" | Where-Object { $_ -match '/(WARN|ERROR)\].*mod:chunkpruner' }) | Select-Object -First 1
    if ($packProblem) { "it warned about the mod's resources: $($packProblem.Trim())" }
}
