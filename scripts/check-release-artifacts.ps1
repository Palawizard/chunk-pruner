[CmdletBinding()]
param(
    [switch]$SkipBuild,
    [string[]]$OnlyBands,
    # Check already built JARs found (recursively) under this folder instead of each
    # band's build/libs. CI uses it on the downloaded build artifacts.
    [string]$ArtifactsRoot
)

# Checks that every band and loader produced exactly one release JAR with its loader
# metadata, the core classes and the loader entrypoint and no test file, that no metadata
# placeholder was left unexpanded, that `java -jar <jar> --help` prints the command-line help,
# and that `java -jar <jar>` runs a dry run and then a prune on a copy of the committed fixture
# world of the band's Minecraft version, leaving a backup and no journal.

. (Join-Path $PSScriptRoot 'common.ps1')
Assert-BandSelection -OnlyBands $OnlyBands
Add-Type -AssemblyName System.IO.Compression.FileSystem

$modProps = Get-ModProperties
$modId = $modProps['mod_id']
$modVersion = $modProps['mod_version']
$packagePath = ($modProps['mod_group'] -replace '\.', '/') + "/$modId"

if (-not $SkipBuild -and -not $ArtifactsRoot) {
    & (Join-Path $PSScriptRoot 'build-all-version-bands.ps1') -SkipSmoke -OnlyBands $OnlyBands
}

function Get-ReleaseJar {
    param([object]$LoaderConfig)
    $name = "$($LoaderConfig.artifact)-$modVersion.jar"
    $root = if ($ArtifactsRoot) { $ArtifactsRoot } else { Join-Path (Get-BandDirectory $LoaderConfig) 'build/libs' }
    $jars = @(Get-ChildItem -LiteralPath $root -Recurse -Filter $name -File -ErrorAction SilentlyContinue)
    if ($jars.Count -ne 1) { throw "Expected one $name under $root, found $($jars.Count)." }
    return $jars[0]
}

function Get-MetadataPath {
    param([string]$Loader, [string]$Minecraft)
    switch ($Loader) {
        'fabric' { 'fabric.mod.json' }
        # NeoForge reads neoforge.mods.toml from 20.5 on, mods.toml before.
        'neoforge' { if ([version]$Minecraft -lt [version]'1.20.5') { 'META-INF/mods.toml' } else { 'META-INF/neoforge.mods.toml' } }
        default { 'META-INF/mods.toml' }
    }
}

function Get-EntrypointClass {
    param([string]$Loader)
    $suffix = switch ($Loader) { 'fabric' { 'Fabric' } 'neoforge' { 'NeoForge' } default { 'Forge' } }
    $className = (($modProps['mod_name'] -replace '[^A-Za-z]', '')) + $suffix
    "$packagePath/$Loader/$className.class"
}

function Assert-FabricLoaderFloor {
    # Fabric Loader reads JAVA_21 mixins from 0.15.10: an older one stops the game at startup.
    param([string]$JarName, [string]$Metadata, [object]$MixinConfig)
    if ($MixinConfig.compatibilityLevel -eq 'JAVA_17') { return }
    if ($MixinConfig.compatibilityLevel -ne 'JAVA_21') {
        throw "$JarName has mixins of compatibility level '$($MixinConfig.compatibilityLevel)': no known Fabric Loader floor for it."
    }
    $range = ($Metadata | ConvertFrom-Json).depends.fabricloader
    if ($range -notmatch '^>=(\d+\.\d+\.\d+)$' -or [version]$Matches[1] -lt [version]'0.15.10') {
        throw "$JarName accepts Fabric Loader $range, but its JAVA_21 mixins need 0.15.10."
    }
}

function Assert-ForgeMixinLevel {
    # Forge reads JAVA_21 mixins from 51.0.23: an older one stops the server at startup.
    param([string]$JarName, [string]$Metadata, [object]$MixinConfig)
    if ($MixinConfig.compatibilityLevel -eq 'JAVA_17') { return }
    if ($Metadata -notmatch '(?m)^loaderVersion\s*=\s*"\[(\d+(\.\d+)*)[^"]*"') { throw "$JarName`: no lowest Forge version in loaderVersion." }
    $lowest = $Matches[1]
    if ([version]($lowest + '.0') -lt [version]'51.0.23') {
        throw "$JarName accepts Forge $lowest, which cannot read $($MixinConfig.compatibilityLevel) mixins."
    }
}

function Assert-LoaderFloor {
    # The first builds of some loaders have a fault that this mod meets (docs/TESTING.md, In-game
    # scenarios): the metadata must refuse them.
    param([string]$JarName, [string]$Loader, [string]$Minecraft, [string]$Metadata)
    # The first build with the fault, then the first one without it.
    $faulty = @{ 'neoforge 1.20.2' = '20.2', '20.2.63'; 'neoforge 1.20.4' = '20.4', '20.4.45'; 'neoforge 1.20.6' = '20.6', '20.6.10'; 'forge 1.21.10' = '60.0', '60.0.11' }["$Loader $Minecraft"]
    if (-not $faulty) { return }
    if ($Metadata -notmatch "(?m)^modId\s*=\s*`"$Loader`"[^\[]*?^versionRange\s*=\s*`"([^`"]+)`"") { throw "$JarName`: no $Loader version in its dependencies." }
    $range = $Matches[1]
    if ($range -notmatch '^\[[^,\[\]()]+,[^,\[\]()]*\)(,\[[^,\[\]()]+,[^,\[\]()]*\))*$') { throw "$JarName`: cannot read its $Loader range $range." }
    foreach ($part in [regex]::Matches($range, '\[([^,]+),([^)]*)\)')) {
        $bounds = foreach ($bound in $part.Groups[1].Value, $part.Groups[2].Value) {
            $numbers = $bound -replace '-beta$', ''
            if ($numbers -match '^\d+$') { $numbers = "$numbers.0" }
            if (-not $numbers) { $numbers = '9999.0' }
            [version]$numbers
        }
        if ($bounds[0] -lt [version]$faulty[1] -and $bounds[1] -gt [version]$faulty[0]) {
            throw "$JarName accepts $Loader $($part.Groups[1].Value), but the builds before $($faulty[1]) have a fault: see docs/TESTING.md."
        }
    }
}

function Assert-MinecraftRange {
    param([string]$JarName, [string]$Loader, [string[]]$Patches, [string]$Metadata)
    $expected = Get-DeclaredRange -Loader $Loader -Patches $Patches
    $declared = if ($Loader -eq 'fabric') {
        ($Metadata | ConvertFrom-Json).depends.minecraft
    } elseif ($Metadata -match '(?m)^modId\s*=\s*"minecraft"[^\[]*?^versionRange\s*=\s*"([^"]*)"') {
        $Matches[1]
    }
    if ($declared -ne $expected) { throw "$JarName declares Minecraft '$declared', the matrix says '$expected'." }
}

function Assert-DisplayTest {
    # Forge, NeoForge 20.2 and the first builds of NeoForge 20.4 compare the mods of the client with
    # those of the server in the multiplayer list. Without this line a server with the mod shows as
    # incompatible to a client without it, and the reverse.
    param([string]$JarName, [string]$Metadata)
    if ($Metadata -notmatch '(?m)^displayTest\s*=\s*"IGNORE_SERVER_VERSION"') {
        throw "$JarName`: mods.toml has no displayTest = `"IGNORE_SERVER_VERSION`"."
    }
}

function Assert-PackFormats {
    # A pack that starts at resource format 64 or lower needs the older fields next to min_format and
    # max_format: without them the game logs an error and drops the mod's pack. From 65 the client
    # refuses the older fields and up to data format 81 the server asks for them, so no file that
    # starts in between suits both.
    param([string]$JarName, [object]$Pack)
    if ($null -eq $Pack.min_format) {
        if ($Pack.pack_format -isnot [int] -and $Pack.pack_format -isnot [long]) { throw "$JarName`: pack.mcmeta gives no pack format." }
        if ($Pack.pack_format -gt 81) { throw "$JarName`: pack.mcmeta gives format $($Pack.pack_format) without min_format and max_format." }
        return
    }
    $min = @($Pack.min_format)[0]
    if ($null -eq $Pack.max_format -or @($Pack.max_format)[0] -lt $min) { throw "$JarName`: pack.mcmeta has no max_format at or above min_format $min." }
    if ($min -gt 81) { return }
    if ($min -gt 64) { throw "$JarName`: pack.mcmeta starts at format $min, which the client or the server refuses: start at 64 or lower." }
    if ($null -eq $Pack.pack_format -or $null -eq $Pack.supported_formats) {
        throw "$JarName`: pack.mcmeta starts at format $min without pack_format and supported_formats."
    }
    $supported = @($Pack.supported_formats)
    if ($supported[0] -ne $min -or $supported[-1] -ne @($Pack.max_format)[0] -or $Pack.pack_format -lt $min -or $Pack.pack_format -gt $supported[-1]) {
        throw "$JarName`: pack.mcmeta has a pack_format or supported_formats that does not match min_format and max_format."
    }
}

$testSources = Join-Path $ProjectRoot 'core/src/test/java'
$testClassPrefixes = @(Get-ChildItem -LiteralPath $testSources -Recurse -Filter '*.java' -File | ForEach-Object {
        $relative = $_.FullName.Substring($testSources.Length + 1) -replace '\\', '/'
        $relative.Substring(0, $relative.Length - 5)
    })
if ($testClassPrefixes.Count -eq 0) { throw "No test sources found in $testSources." }

$failures = 0
foreach ($band in (Get-VersionMatrix).bands) {
    if ($OnlyBands -and ($band.id -notin $OnlyBands)) { continue }
    foreach ($loaderName in (Get-LoaderNames $band)) {
        $label = "$($band.id)/$loaderName"
        try {
            $jar = Get-ReleaseJar $band.loaders.$loaderName
            $metadataPath = Get-MetadataPath -Loader $loaderName -Minecraft $band.compileTarget
            # The singleplayer screen (E2) and its texts.
            $required = @($metadataPath, "$packagePath/core/ModInfo.class", (Get-EntrypointClass $loaderName),
                "$packagePath/mixin/EditWorldScreenMixin.class", "$packagePath/client/PrunerScreen.class",
                'assets/chunkpruner/lang/en_us.json')
            # Forge builds the mod's resource pack only from a pack.mcmeta, as NeoForge does before 20.4.45.
            $needsPack = $loaderName -eq 'forge' -or ($loaderName -eq 'neoforge' -and $band.compileTarget -eq '1.20.2')
            if ($needsPack) { $required += 'pack.mcmeta' }
            $zip = [System.IO.Compression.ZipFile]::OpenRead($jar.FullName)
            try {
                $entries = @($zip.Entries | ForEach-Object { $_.FullName })
                foreach ($entry in $required) {
                    if ($entries -notcontains $entry) { throw "$($jar.Name) is missing $entry." }
                }
                # Test code never ships: any class of core/src/test (the fixture tools, one of which
                # rewrites worlds), the join client, the screen driver and anything from testmod/.
                $testFiles = @($entries | Where-Object {
                        $entry = $_
                        $entry -like "$packagePath/core/fixture/*" -or $entry -like '*JoinBot*' -or $entry -like 'testmod/*' -or $entry -like "$packagePath/driver/*" -or
                        @($testClassPrefixes | Where-Object { $entry -eq "$_.class" -or $entry.StartsWith("$_`$") }).Count -gt 0
                    })
                if ($testFiles.Count -gt 0) { throw "$($jar.Name) contains test files: $($testFiles -join ', ')." }
                $reader = New-Object System.IO.StreamReader($zip.GetEntry($metadataPath).Open())
                try { $metadata = $reader.ReadToEnd() } finally { $reader.Dispose() }
                $reader = New-Object System.IO.StreamReader($zip.GetEntry('META-INF/MANIFEST.MF').Open())
                try { $manifest = $reader.ReadToEnd() } finally { $reader.Dispose() }
                # A band that runs with other names than the ones it is written in (Forge 1.20.1 to
                # 1.20.4, SRG) needs a refmap entry for each mixin that targets a method by name, or
                # the mixin finds no target in the game. CommandsMixin targets a constructor and has no entry.
                $reader = New-Object System.IO.StreamReader($zip.GetEntry('chunkpruner.mixins.json').Open())
                try { $mixinConfig = $reader.ReadToEnd() | ConvertFrom-Json } finally { $reader.Dispose() }
                if ($mixinConfig.refmap) {
                    $refmapEntry = $zip.GetEntry($mixinConfig.refmap)
                    if (-not $refmapEntry) { throw "$($jar.Name) is missing $($mixinConfig.refmap)." }
                    $reader = New-Object System.IO.StreamReader($refmapEntry.Open())
                    try { $refmap = $reader.ReadToEnd() | ConvertFrom-Json } finally { $reader.Dispose() }
                    $mapped = @($refmap.mappings.PSObject.Properties | ForEach-Object { $_.Name })
                    foreach ($mixin in 'MinecraftServerMixin', 'EditWorldScreenMixin') {
                        $class = "$packagePath/mixin/$mixin"
                        if ($mapped -notcontains $class) { throw "$($jar.Name): $($mixinConfig.refmap) has no entry for $class." }
                    }
                }
                Assert-MinecraftRange -JarName $jar.Name -Loader $loaderName -Patches $band.loaders.$loaderName.minecraft -Metadata $metadata
                if ($loaderName -eq 'fabric') { Assert-FabricLoaderFloor -JarName $jar.Name -Metadata $metadata -MixinConfig $mixinConfig }
                Assert-LoaderFloor -JarName $jar.Name -Loader $loaderName -Minecraft $band.compileTarget -Metadata $metadata
                if ($metadataPath -eq 'META-INF/mods.toml') { Assert-DisplayTest -JarName $jar.Name -Metadata $metadata }
                if ($loaderName -eq 'forge') {
                    Assert-ForgeMixinLevel -JarName $jar.Name -Metadata $metadata -MixinConfig $mixinConfig
                }
                if ($needsPack) {
                    $reader = New-Object System.IO.StreamReader($zip.GetEntry('pack.mcmeta').Open())
                    try { Assert-PackFormats -JarName $jar.Name -Pack ($reader.ReadToEnd() | ConvertFrom-Json).pack } finally { $reader.Dispose() }
                }
            } finally {
                $zip.Dispose()
            }
            if ($metadata -match '\$\{') { throw "$($jar.Name): $metadataPath still has unexpanded placeholders." }
            if (-not $metadata.Contains($modVersion)) { throw "$($jar.Name): $metadataPath does not declare version $modVersion." }
            if ($manifest -notmatch "(?m)^Main-Class: $([regex]::Escape($modProps['mod_main_class']))\s*$") {
                throw "$($jar.Name): the manifest has no Main-Class: $($modProps['mod_main_class'])."
            }
            if ($manifest -notmatch "(?m)^Loader-Name: $loaderName\s*$") { throw "$($jar.Name): the manifest has no Loader-Name: $loaderName." }
            $java = Get-JavaExe -Version $band.java
            $help = Invoke-NativeCapture -FilePath $java -Arguments @('-jar', $jar.FullName, '--help')
            if ($help.Code -ne 0 -or $help.Output -notmatch 'Usage: java -jar') {
                throw "$($jar.Name): java -jar --help exited with $($help.Code) and printed no usage."
            }
            if ($help.Output -notmatch 'chunkpruner/backups') { throw "$($jar.Name): the help does not mention the backups." }
            $fixture = Join-Path $ProjectRoot "core/src/test/fixtures/worlds/$($band.compileTarget)/world"
            $copy = Join-Path $ProjectRoot "build/artifact-check/$($jar.BaseName)/world"
            if (Test-Path -LiteralPath (Split-Path -Parent $copy)) { Remove-Item -LiteralPath (Split-Path -Parent $copy) -Recurse -Force }
            New-Item -ItemType Directory -Path (Split-Path -Parent $copy) -Force | Out-Null
            Copy-Item -LiteralPath $fixture -Destination $copy -Recurse
            $dry = Invoke-NativeCapture -FilePath $java -Arguments @('-jar', $jar.FullName, '--world', $copy, '--dry-run')
            if ($dry.Code -ne 0 -or $dry.Output -notmatch 'Would remove') {
                throw "$($jar.Name): the dry run exited with $($dry.Code): $($dry.Output)"
            }
            $prune = Invoke-NativeCapture -FilePath $java -Arguments @('-jar', $jar.FullName, '--world', $copy)
            if ($prune.Code -ne 0 -or $prune.Output -notmatch 'Removed [0-9,]+ unvisited chunks' -or $prune.Output -notmatch 'backed up to') {
                throw "$($jar.Name): the prune exited with $($prune.Code): $($prune.Output)"
            }
            if (-not (Test-Path -LiteralPath (Join-Path $copy 'chunkpruner/backups'))) { throw "$($jar.Name): the prune left no backup." }
            if (Test-Path -LiteralPath (Join-Path $copy 'chunkpruner/journal.json')) { throw "$($jar.Name): the prune left its journal." }
            Write-ResultLine -Status 'PASS' -Text "$label - $($jar.Name) ($($jar.Length) bytes)"
        } catch {
            $failures++
            Write-ResultLine -Status 'FAIL' -Text "$label - $($_.Exception.Message)"
        }
    }
}

if ($failures -gt 0) { throw "$failures release artifact check(s) failed." }
Write-Host 'All release artifacts verified.' -ForegroundColor Green
exit 0
