# Fixture world 1.21.11

Superflat 1.21.11 world with an explored strip, a flown-over area and a respawn point. 1.21.11 keeps the folders of 1.21.1 (the overworld at the world root, player data under `playerdata/`), with the `spawn` and `respawn` keys of 26.x.

## How it was made

Made on 2026-12-24 by `scripts/make-fixture-world.ps1 -Minecraft 1.21.11` on the vanilla dedicated server 1.21.11 from Mojang (`server.jar`, SHA-1 `64bb6d763bed0a9f1d632ec347938594144943ed`), with the join client from `testmod/join-bot/` as the only player (offline mode, name `Explorer`). Nothing in this folder was edited after the game wrote it. Tests copy it to a temporary folder before they run.

Server properties: online-mode=false, white-list=false, enable-rcon=true, level-seed=20261116, level-name=world, view-distance=5, simulation-distance=2, gamemode=creative, difficulty=peaceful, spawn-protection=0, level-type=minecraft\:flat (plus the RCON settings, with a random password).

Plan: strip, bot name Explorer, protocol 774, client view distance 5.

Timeline:

- server ready after 5 s
- joined at x=7 z=-4 (the world spawn area)
- stayed 5 s at the join position
- explored strip: stop 1 at x=407 z=-4, 15 s, then a 5 by 5 glass fill under the player, 2 s
- explored strip: stop 2 at x=423 z=-4, 15 s, then a 5 by 5 glass fill under the player, 2 s
- explored strip: stop 3 at x=439 z=-4, 15 s, then a 5 by 5 glass fill under the player, 2 s
- explored strip: stop 4 at x=455 z=-4, 15 s, then a 5 by 5 glass fill under the player, 2 s
- flown-over area: stop 1 at x=-89 z=396, 1 s
- flown-over area: stop 2 at x=-57 z=396, 1 s
- flown-over area: stop 3 at x=-25 z=396, 1 s
- flown-over area: stop 4 at x=7 z=396, 1 s
- flown-over area: stop 5 at x=39 z=396, 1 s
- flown-over area: stop 6 at x=71 z=396, 1 s
- flown-over area: stop 7 at x=103 z=396, 1 s
- respawn point set at x=7 z=396
- back in the strip at x=455 z=-4, 5 s
- left after 88 s online

RCON commands, in order (UTC time, command, answer):

```text
16:08:56  list  ->  There are 0 of a max of 20 players online:
16:09:05  tp Explorer 407 100 -4  ->  Teleported Explorer to 407.500000, 100.000000, -3.500000
16:09:20  fill 405 99 -6 409 99 -2 minecraft:glass  ->  Successfully filled 25 block(s)
16:09:22  tp Explorer 423 100 -4  ->  Teleported Explorer to 423.500000, 100.000000, -3.500000
16:09:37  fill 421 99 -6 425 99 -2 minecraft:glass  ->  Successfully filled 25 block(s)
16:09:39  tp Explorer 439 100 -4  ->  Teleported Explorer to 439.500000, 100.000000, -3.500000
16:09:54  fill 437 99 -6 441 99 -2 minecraft:glass  ->  Successfully filled 25 block(s)
16:09:56  tp Explorer 455 100 -4  ->  Teleported Explorer to 455.500000, 100.000000, -3.500000
16:10:11  fill 453 99 -6 457 99 -2 minecraft:glass  ->  Successfully filled 25 block(s)
16:10:13  tp Explorer -89 140 396  ->  Teleported Explorer to -88.500000, 140.000000, 396.500000
16:10:14  tp Explorer -57 140 396  ->  Teleported Explorer to -56.500000, 140.000000, 396.500000
16:10:15  tp Explorer -25 140 396  ->  Teleported Explorer to -24.500000, 140.000000, 396.500000
16:10:16  tp Explorer 7 140 396  ->  Teleported Explorer to 7.500000, 140.000000, 396.500000
16:10:17  tp Explorer 39 140 396  ->  Teleported Explorer to 39.500000, 140.000000, 396.500000
16:10:18  tp Explorer 71 140 396  ->  Teleported Explorer to 71.500000, 140.000000, 396.500000
16:10:19  tp Explorer 103 140 396  ->  Teleported Explorer to 103.500000, 140.000000, 396.500000
16:10:20  spawnpoint Explorer 7 100 396  ->  Set spawn point to 7, 100, 396 [0.0, 0.0] in minecraft:overworld for Explorer
16:10:20  tp Explorer 455 100 -4  ->  Teleported Explorer to 455.500000, 100.000000, -3.500000
16:10:26  save-all flush  ->  Saving the game (this may take a moment!)Saved the game
16:10:26  stop  ->  Stopping the server
```

## What the game wrote

Measured on the committed files with a Python script independent of the engine, kept outside the repository (it reads the region headers and the NBT). `ReferenceWorldTest` checks the chunk count and the `InhabitedTime` groups again with the Java test reader:

```text
region files 8, 0 empty, 3702 chunks, max sectors 2 compression {2: 3702} mcc 0
entities files 6, 4 empty, 10 chunks, max sectors 1 compression {2: 10} mcc 0
poi files 8, 8 empty, 0 chunks, max sectors 0 compression {} mcc 0
. status {'minecraft:structure_starts': 2064, 'minecraft:biomes': 270, 'minecraft:carvers': 246, 'minecraft:initialize_light': 222, 'minecraft:full': 900}
. InhabitedTime zero 3139 low(1-199) 523 high(>=200) 40 max 1326
```

`InhabitedTime` groups: zero is 0, low is 1 to 199 ticks (under 10 seconds), high is 200 ticks or more.

Size: 15320678 bytes on disk, 1275605 bytes as a zip archive (`zip -9`). The limit for a committed fixture world is 2 MB zipped (docs/TESTING.md). On disk every chunk takes at least one 4 KiB sector, so the size on disk mostly counts chunks, and the start region of a vanilla server alone writes more than 2,000 of them.

## Use

This world is the committed layer of the fixtures (docs/TESTING.md): it is small, superflat, and checked on every pull request by the core tests. The expected values of those tests come from the separate test reader in `core/src/test/java/fr/palawi/chunkpruner/core/fixture/`, never from the engine. The normal-terrain worlds of the second layer are made in CI with the same script and are never committed.
