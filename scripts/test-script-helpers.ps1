# Tests the helpers of the smoke and world scripts: those whose behaviour differs between Windows
# PowerShell 5.1 and PowerShell 7, and the rules a passing smoke run never exercises. CI runs it
# with both. It starts no Minecraft server and writes only in a temporary folder.

. (Join-Path $PSScriptRoot 'common.ps1')
. (Join-Path $PSScriptRoot 'vanilla-server.ps1')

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
    # CI shells end with 'exit $LASTEXITCODE': the 3 above is not the result of these tests.
    $global:LASTEXITCODE = 0
} finally {
    Remove-Item -LiteralPath $dir -Recurse -Force
}

if ($failures -gt 0) { throw "$failures script helper test(s) failed." }
Write-Host 'The script helpers behave as expected.' -ForegroundColor Green
