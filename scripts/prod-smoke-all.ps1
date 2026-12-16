[CmdletBinding()]
param(
    [string[]]$OnlyBands,
    [ValidateSet('forge', 'fabric', 'neoforge')]
    [string[]]$OnlyLoaders,
    [switch]$SkipBuild,
    [switch]$Fresh
)

# Runs the production-JAR smoke test for every band and loader in the version matrix.
# Server installs are cached under build/prod-smoke. Passing combinations are recorded
# in results.json with the hashes of the JAR and of every file that decides what the test
# checks (Get-SmokeInputs), so an interrupted run resumes instead of restarting, and a
# change to one of them is always tested again.

. (Join-Path $PSScriptRoot 'common.ps1')
Assert-BandSelection -OnlyBands $OnlyBands -OnlyLoaders $OnlyLoaders

$bandScript = Join-Path $PSScriptRoot 'prod-smoke.ps1'
$resultsPath = Join-Path $ProjectRoot 'build/prod-smoke/results.json'
$modVersion = (Get-ModProperties)['mod_version']

$prior = @{}
if ((Test-Path -LiteralPath $resultsPath) -and -not $Fresh) { $prior = Read-PassedSmokeRuns $resultsPath }

$results = New-Object System.Collections.Generic.List[object]
function Add-Result {
    param([string]$Band, [string]$Loader, [string]$Status, [string]$Detail, [string]$SmokeKey)
    $results.Add([pscustomobject]@{ Band = $Band; Loader = $Loader; Status = $Status; Detail = $Detail; SmokeKey = $SmokeKey })
    Write-ResultLine -Status $Status -Text "$Band / $Loader - $Detail"
    New-Item -ItemType Directory -Path (Split-Path -Parent $resultsPath) -Force | Out-Null
    ConvertTo-Json -InputObject $results.ToArray() | Set-Content -LiteralPath $resultsPath -Encoding utf8
}

foreach ($band in (Get-VersionMatrix).bands) {
    if ($OnlyBands -and ($band.id -notin $OnlyBands)) { continue }
    foreach ($loaderName in (Get-LoaderNames $band)) {
        if ($OnlyLoaders -and ($loaderName -notin $OnlyLoaders)) { continue }
        $loader = $band.loaders.$loaderName
        $key = "$($band.id)/$loaderName"
        $jarName = "$($loader.artifact)-$modVersion.jar"
        # Taken before the run: a file edited while the servers run must not count as tested.
        $inputsKey = Get-FilesKey (Get-SmokeInputs $loader)

        $builtJar = Join-Path (Get-BandDirectory $loader) "build/libs/$jarName"
        if ($SkipBuild -and -not $Fresh -and (Test-Path -LiteralPath $builtJar)) {
            $smokeKey = "$(Get-FilesKey $builtJar)-$inputsKey"
            if ($prior[$key] -eq $smokeKey) {
                Add-Result -Band $band.id -Loader $loaderName -Status 'PASS' -Detail 'same JAR and scripts passed in a previous run' -SmokeKey $smokeKey
                continue
            }
        }

        $smokeArgs = @{ BandId = $band.id; Loader = $loaderName }
        if ($SkipBuild) { $smokeArgs.SkipBuild = $true }
        if ($Fresh) { $smokeArgs.Fresh = $true }
        try {
            & $bandScript @smokeArgs
            # The copy the server loaded: a build can replace the one in build/libs during the run.
            $testedJar = Join-Path $ProjectRoot "build/prod-smoke/$($band.id)-$loaderName/mods/$jarName"
            Add-Result -Band $band.id -Loader $loaderName -Status 'PASS' -Detail 'real dedicated server' -SmokeKey "$(Get-FilesKey $testedJar)-$inputsKey"
        } catch {
            Add-Result -Band $band.id -Loader $loaderName -Status 'FAIL' -Detail $_.Exception.Message
        }
    }
}

Write-Host ''
$results | Select-Object Band, Loader, Status, Detail | Format-Table -AutoSize | Out-String -Width 200 | Write-Host
$failures = @($results | Where-Object Status -eq 'FAIL')
if ($failures.Count -gt 0) { throw "$($failures.Count) production smoke test(s) failed." }
Write-Host 'All production smoke tests passed.' -ForegroundColor Green
