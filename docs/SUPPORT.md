# Supported versions

Chunk Pruner targets every Minecraft Java release from 1.20 to the latest stable release, on Forge, Fabric and NeoForge. Each Minecraft band and loader gets its own artifact, built and tested on its own. There is no cross-version binary.

Side: required on the server and in singleplayer; optional on the client, where it only adds the singleplayer screen; clients joining a server never need it.

## Policy

- A band compiles against one patch of its range, its `compileTarget` in `versions/version-matrix.json`.
- For every loader, the JARs together accept every patch from 1.20 to 26.3 that has a stable build of the loader, and no patch is accepted by two JARs. The patches left out are listed below. A band may leave out a loader that another band covers.
- A JAR only accepts the patches that passed the production-JAR smoke test on its loader (ADR-012).
- A band is split when the APIs the mod uses differ inside its range. Bands are defined in `versions/version-matrix.json`, which the build, smoke and release tooling all read.
- Snapshots, pre-releases and release candidates are never published. A new release is ported once its loaders have stable builds.

## Bands

| Band | Compiles against | Java | Forge | Fabric | NeoForge |
|---|---|---|---|---|---|
| 1.20 to 1.20.1 | 1.20.1 | 17 | 1.20 (46.x), 1.20.1 (47.x) | every patch | 1.20.1 with the Forge JAR (NeoForge's fork of Forge 47.1) |
| 1.20.2 | 1.20.2 | 17 | 48.x | yes | 20.2.x, from 20.2.63-beta (before it, a player without NeoForge cannot join the server) |
| 1.20.3 to 1.20.4 | 1.20.4 | 17 | 1.20.3 and 1.20.4 (49.x) | every patch | 1.20.4 (20.4.x, from 20.4.45-beta: before it, NeoForge warns about a mod without a `pack.mcmeta`) |
| 1.20.5 to 1.20.6 | 1.20.6 | 21 | 1.20.6 (50.x) | every patch | 1.20.6 (20.6.x, from 20.6.10-beta: before it, NeoForge reports the data pack of every mod as missing from the second start) |
| 1.21 to 1.21.4 | 1.21.1 | 21 | 1.21 (51.x, from 51.0.23), 1.21.1 (52.x), 1.21.3 (53.x), 1.21.4 (54.x) | every patch | 1.21 (21.0.x), 1.21.1 (21.1.x), 1.21.3 (21.3.x), 1.21.4 (21.4.x) |
| 1.21.5 to 1.21.8 | 1.21.8 | 21 | 1.21.5 (55.x), 1.21.6 (56.x), 1.21.7 (57.x), 1.21.8 (58.x) | every patch | 1.21.5 (21.5.x), 1.21.8 (21.8.x) |
| 1.21.9 to 1.21.10 | 1.21.10 | 21 | 1.21.9 (59.x), 1.21.10 (60.x, from 60.0.11: before it, the server never exits after `stop`) | every patch | 1.21.10 (21.10.x) |
| 1.21.11 | 1.21.11 | 21 | 61.x | yes | 21.11.x |
| 26.1 to 26.1.2 | 26.1.2 | 25 | 26.1 (62.x), 26.1.1 (63.x), 26.1.2 (64.x) | every patch | 26.1.2 (26.1.2.x) |
| 26.2 | 26.2 | 25 | 65.x | yes | 26.2.0.x |
| 26.3 | 26.3 | 25 | 66.x | yes | 26.3.0.x |
| 26.4 to 26.4.1 | 26.4.1 | 25 | one major version per patch: 26.4 (67.x) and 26.4.1 (68.x), no recommended build | yes | beta builds only |

The Fabric files ask for Fabric Loader 0.15.0 or later up to 1.20.4, 0.15.10 from 1.20.5 to 1.21.11, and 0.20.1 from 26.1.

On 1.21 and 1.21.9, a Forge server can stay running after `stop`, once its world is saved. It happens now and then, with or without this mod, and Forge has no fixed build for these two versions (`docs/TESTING.md`, Proven patches). Kill the process then.

Patches left out, because the loader never had a stable build for them:

| Loader | Patches | Builds that exist |
|---|---|---|
| Forge | 1.20.5, 1.21.2 | none |
| NeoForge | 1.20 | none |
| NeoForge | 1.20.3, 1.20.5, 1.21.2, 1.21.6, 1.21.7, 1.21.9, 26.1, 26.1.1 | beta only |

Loader versions were checked on 2026-10-31 against the Fabric meta API, the Forge Maven and the NeoForge Maven, and the 26.x rows again on 2026-12-18. Minecraft 26.4 and 26.4.1 are released, but their band waits for a stable NeoForge build. Re-check every row before each release.

1.20.2 is a band of its own because the singleplayer screen of the later bands does not run on it: `EditWorldScreen` still places its buttons as on 1.20.1, and `BackupConfirmScreen` still takes the parent screen (checked in the decompiled sources on 2026-12-24).

The 26.1 patches are a band of their own because the code of 26.2 does not compile on them: `setScreen` is still a method of `Minecraft` there (checked on 2026-12-17). The band is built, and tested in CI, on 26.1.2.

## Priority

Tier A must ship in the first release (`0.1.0`): Forge 1.20.1, Fabric 1.20.1, all three loaders on the 1.21 band, and all three loaders on the latest release. Tier B is everything else, ported from newest to oldest, and must ship before `1.0.0`.

## Toolchains

Each band pins its own Gradle wrapper and compiles through a Java toolchain (17, 21 or 25). The Java version Gradle itself runs on is set per project by `gradleJava` in `versions/version-matrix.json` (ADR-009):

| Projects | Gradle | Gradle runs on |
|---|---|---|
| ForgeGradle 6 bands (Forge 1.20.1, 1.20.2, 1.20.4 and 1.21.1) | 8.14 | Java 21 (Gradle 8.14 supports Java 24 at most) |
| Every other band | 9.x | Java 25 (required by Fabric Loom 1.18 and later, and by Fabric from Minecraft 26.1) |
| `core/` | 9.x | Java 21 |

The Fabric bands use Loom 1.19.

The NeoForge 1.20.2 band does not compile against NeoForge: ModDevGradle cannot set up NeoForge 20.2, whose builds have no Gradle module metadata. The mod calls Minecraft and the loader, never NeoForge itself, so the band compiles against Minecraft (`neoform_version`) and the loader of its NeoForge version (`fml_version`). Change `fml_version` with `neo_version`: the POM of the NeoForge version names it.

## Mappings

Every band uses Mojang official names, with Parchment allowed on obfuscated versions. Yarn is not used. From 26.1 the game is unobfuscated, and Fabric no longer needs a remapping step.

## Known API boundaries

This is a map of where code usually breaks between versions. It is not a guarantee. Every class and method is checked against the decompiled sources of the band before use.

| From | Change |
|---|---|
| 1.20.2 | Login gained a configuration phase, and player placement moved to the configuration listener. |
| 1.20.5 | Item stacks use data components. Java 21. LZ4 region compression option. NeoForge renamed its metadata file to `neoforge.mods.toml` (NeoForge 20.4 still reads `META-INF/mods.toml`). Forge 50 ships Mixin 0.8.5, which refuses the `JAVA_21` compatibility level, so its mixin config says `JAVA_17`. |
| 1.21 | `ResourceLocation` is built through factory methods. |
| 1.21.5 | NBT getters return `Optional` or take defaults. Forge 55 predates EventBus 7. |
| 1.21.6 | Entity persistence uses `ValueInput` and `ValueOutput`. Forge moves to EventBus 7. |
| 26.1 | Unobfuscated game, Java 25. |
| 26.2 | `Minecraft.setScreen` moves to `Minecraft.gui`. More renames, for example the in-game HUD class. Expect renames in every drop. |
