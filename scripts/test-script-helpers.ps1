# Tests the helpers of the smoke and world scripts: those whose behaviour differs between Windows
# PowerShell 5.1 and PowerShell 7, and the rules a passing smoke run never exercises. CI runs it
# with both. It starts no Minecraft server and writes only in a temporary folder.

. (Join-Path $PSScriptRoot 'common.ps1')

$failures = 0
function Assert-That {
    param([bool]$Condition, [string]$Name)
    if ($Condition) { Write-Host "ok   $Name" } else { Write-Host "FAIL $Name" -ForegroundColor Red; $script:failures++ }
}

$dir = Join-Path ([IO.Path]::GetTempPath()) ([IO.Path]::GetRandomFileName())
New-Item -ItemType Directory -Path $dir | Out-Null
try {
    # The layout prod-smoke-all.ps1 writes to results.json.
    $results = Join-Path $dir 'results.json'
    Set-Content -LiteralPath $results -Encoding utf8 -Value '[{"Band":"b1","Loader":"forge","Status":"PASS","Detail":"d","JarHash":"h1"}]'
    $passed = Read-PassedSmokeRuns $results
    Assert-That (($passed.Count -eq 1) -and ($passed['b1/forge'] -eq 'h1')) 'Read-PassedSmokeRuns reads one entry'

    Set-Content -LiteralPath $results -Encoding utf8 -Value ('[{"Band":"b1","Loader":"forge","Status":"PASS","Detail":"d","JarHash":"h1"},' +
        '{"Band":"b2","Loader":"fabric","Status":"FAIL","Detail":"d","JarHash":null},' +
        '{"Band":"b3","Loader":"neoforge","Status":"PASS","Detail":"d","JarHash":"h3"}]')
    $passed = Read-PassedSmokeRuns $results
    Assert-That (($passed.Count -eq 2) -and ($passed['b1/forge'] -eq 'h1') -and ($passed['b3/neoforge'] -eq 'h3')) 'Read-PassedSmokeRuns keeps the PASS entries of several'
} finally {
    Remove-Item -LiteralPath $dir -Recurse -Force
}

if ($failures -gt 0) { throw "$failures script helper test(s) failed." }
Write-Host 'The script helpers behave as expected.' -ForegroundColor Green
