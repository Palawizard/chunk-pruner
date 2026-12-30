# Changelog

All notable changes to Chunk Pruner are listed here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and versions follow [Semantic Versioning](https://semver.org/).

## [Unreleased]

## [1.0.0] - 2026-12-31

First stable release. No default or config key changed since 0.1.1.

### Added

- Every Minecraft version from 1.20 to 26.3, on Forge, Fabric and NeoForge. Only the versions that never had a stable build of a loader are left out: 1.20.5 and 1.21.2 on Forge; 1.20, 1.20.3, 1.20.5, 1.21.2, 1.21.6, 1.21.7, 1.21.9, 26.1 and 26.1.1 on NeoForge. A file covers several versions where the same code runs on them: the one for 1.21.1 installs on 1.21 to 1.21.4, for example.
- NeoForge for 1.20.1 (47.1), with the Forge file for 1.20.1.

### Fixed

- A forced chunks file whose entries have a shape the mod does not read makes every chunk of the dimension count as force-loaded, as an unreadable file already did. Such entries were skipped before, so the chunks they force could be pruned.
- A forced chunks file, player data folder or entities file that is there but cannot be opened, for example for lack of access rights, is no longer taken for a missing one. The chunks it would protect are kept, and an unreadable player data folder stops the run.
- The Fabric JAR for 1.21.1 asks for Fabric Loader 0.15.10. It accepted 0.15.0 to 0.15.9, on which the game stopped at startup because they cannot load its mixins.

## [0.1.1] - 2026-12-16

Same mod as 0.1.0: no code, default or config key changed, so updating is optional.

### Added

- The GitHub release has a `SHA256SUMS.txt` file to check the downloaded JARs.

### Changed

- New versions are published on GitHub and CurseForge only, no longer on Modrinth.
- The smoke tests of the release JARs also check that the server saved its world and exited cleanly, and catch more warnings and errors about the mod.
- The build checks the checksum of the Gradle version it downloads.

## [0.1.0] - 2026-12-07

First release, for Minecraft 1.20.1 (Forge, Fabric), 1.21.1 and 26.3 (Forge, Fabric, NeoForge).

### Added

- Pruning of unused chunks: a chunk is removed from `region/`, `entities/` and `poi/` when no keep rule keeps it, and the game generates it again from the seed when someone goes there.
- Keep rules: `InhabitedTime` above a threshold and the chunks right next to those, the area around the world spawn and the players' last and respawn positions, force-loaded chunks, structure starts referenced by kept chunks, chunks with entities a player cares about or may have placed, protected areas from the config, and chunks that cannot be read.
- Dry runs that only write a report, and a prune at the next server startup that needs a dry run from the last 7 days.
- A backup of every file a prune changes, with a `restore.txt` that says how to undo the run, and backup retention.
- A journal that lets the next run finish an interrupted prune, and a free disk space check before any change.
- `/chunkpruner schedule`, `cancel`, `status` and `report` on servers, optional automatic runs at startup (dry run unless set to prune), the "Prune unvisited chunks" button on the singleplayer Edit World screen, and a command-line tool for closed worlds, which refuses a world whose `session.lock` is held.
- Parallel reading of region files during the scan.
- `config/chunkpruner.json` for the thresholds and radii, the switches of the force-loaded, structure and entity rules, protected areas, dimensions, backups and automatic runs.

### Known limitations

- Only Anvil region files are read. A dimension stored in another format is skipped with a warning and left untouched.
- The command-line tool (`java -jar`) keeps LZ4-compressed chunks, and the report warns about them.
- No NeoForge build for 1.20.1.

[Unreleased]: https://github.com/Palawizard/chunk-pruner/compare/v1.0.0...HEAD
[1.0.0]: https://github.com/Palawizard/chunk-pruner/compare/v0.1.1...v1.0.0
[0.1.1]: https://github.com/Palawizard/chunk-pruner/compare/v0.1.0...v0.1.1
[0.1.0]: https://github.com/Palawizard/chunk-pruner/releases/tag/v0.1.0
