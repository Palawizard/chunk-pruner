# Tests the helpers of the smoke and world scripts: those whose behaviour differs between Windows
# PowerShell 5.1 and PowerShell 7, and the rules a passing smoke run never exercises. CI runs it
# with both. It starts no Minecraft server and writes only in a temporary folder.

. (Join-Path $PSScriptRoot 'common.ps1')

$failures = 0
function Assert-That {
    param([bool]$Condition, [string]$Name)
    if ($Condition) { Write-Host "ok   $Name" } else { Write-Host "FAIL $Name" -ForegroundColor Red; $script:failures++ }
}

function Get-ErrorMessage {
    param([scriptblock]$Script)
    try { $null = & $Script; return $null } catch { return $_.Exception.Message }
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
        @('testmod/join-bot/JoinBot.java', 'versions/version-matrix.json', 'gradle.properties', "$($loader.path)/gradle.properties" | ForEach-Object { Join-Path $ProjectRoot $_ })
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
} finally {
    Remove-Item -LiteralPath $dir -Recurse -Force
}

if ($failures -gt 0) { throw "$failures script helper test(s) failed." }
Write-Host 'The script helpers behave as expected.' -ForegroundColor Green
