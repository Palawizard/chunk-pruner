# Fixture world 1.21.10

Superflat 1.21.10 world with an explored strip, a flown-over area and a respawn point. 1.21.10 keeps the folders of 1.21.1 (the overworld at the world root, player data under `playerdata/`), with the `spawn` and `respawn` keys of 26.x.

## How it was made

Made on 2026-12-27 by `scripts/make-fixture-world.ps1 -Minecraft 1.21.10` on the vanilla dedicated server 1.21.10 from Mojang (`server.jar`, SHA-1 `95495a7f485eedd84ce928cef5e223b757d2f764`), with the join client from `testmod/join-bot/` as the only player (offline mode, name `Explorer`). Nothing in this folder was edited after the game wrote it. Tests copy it to a temporary folder before they run.

Server properties: online-mode=false, white-list=false, enable-rcon=true, level-seed=20261116, level-name=world, view-distance=5, simulation-distance=2, gamemode=creative, difficulty=peaceful, spawn-protection=0, level-type=minecraft\:flat (plus the RCON settings, with a random password).

Plan: strip, bot name Explorer, protocol 773, client view distance 5.

Timeline:

- server ready after 16 s
- joined at x=7 z=-5 (the world spawn area)
- stayed 5 s at the join position
- explored strip: stop 1 at x=407 z=-5, 15 s, then a 5 by 5 glass fill under the player, 2 s
- explored strip: stop 2 at x=423 z=-5, 15 s, then a 5 by 5 glass fill under the player, 2 s
- explored strip: stop 3 at x=439 z=-5, 15 s, then a 5 by 5 glass fill under the player, 2 s
- explored strip: stop 4 at x=455 z=-5, 15 s, then a 5 by 5 glass fill under the player, 2 s
- flown-over area: stop 1 at x=-89 z=395, 1 s
- flown-over area: stop 2 at x=-57 z=395, 1 s
- flown-over area: stop 3 at x=-25 z=395, 1 s
- flown-over area: stop 4 at x=7 z=395, 1 s
- flown-over area: stop 5 at x=39 z=395, 1 s
- flown-over area: stop 6 at x=71 z=395, 1 s
- flown-over area: stop 7 at x=103 z=395, 1 s
- respawn point set at x=7 z=395
- back in the strip at x=455 z=-5, 5 s
- left after 87 s online

RCON commands, in order (UTC time, command, answer):

```text
12:27:38  list  ->  There are 0 of a max of 20 players online:
12:27:51  tp Explorer 407 100 -5  ->  Teleported Explorer to 407.500000, 100.000000, -4.500000
12:28:06  fill 405 99 -7 409 99 -3 minecraft:glass  ->  Successfully filled 25 block(s)
12:28:08  tp Explorer 423 100 -5  ->  Teleported Explorer to 423.500000, 100.000000, -4.500000
12:28:23  fill 421 99 -7 425 99 -3 minecraft:glass  ->  Successfully filled 25 block(s)
12:28:25  tp Explorer 439 100 -5  ->  Teleported Explorer to 439.500000, 100.000000, -4.500000
12:28:40  fill 437 99 -7 441 99 -3 minecraft:glass  ->  Successfully filled 25 block(s)
12:28:42  tp Explorer 455 100 -5  ->  Teleported Explorer to 455.500000, 100.000000, -4.500000
12:28:57  fill 453 99 -7 457 99 -3 minecraft:glass  ->  Successfully filled 25 block(s)
12:28:59  tp Explorer -89 140 395  ->  Teleported Explorer to -88.500000, 140.000000, 395.500000
12:29:00  tp Explorer -57 140 395  ->  Teleported Explorer to -56.500000, 140.000000, 395.500000
12:29:01  tp Explorer -25 140 395  ->  Teleported Explorer to -24.500000, 140.000000, 395.500000
12:29:02  tp Explorer 7 140 395  ->  Teleported Explorer to 7.500000, 140.000000, 395.500000
12:29:03  tp Explorer 39 140 395  ->  Teleported Explorer to 39.500000, 140.000000, 395.500000
12:29:04  tp Explorer 71 140 395  ->  Teleported Explorer to 71.500000, 140.000000, 395.500000
12:29:05  tp Explorer 103 140 395  ->  Teleported Explorer to 103.500000, 140.000000, 395.500000
12:29:06  spawnpoint Explorer 7 100 395  ->  Set spawn point to 7, 100, 395 [0.0, 0.0] in minecraft:overworld for Explorer
12:29:06  tp Explorer 455 100 -5  ->  Teleported Explorer to 455.500000, 100.000000, -4.500000
12:29:12  save-all flush  ->  Saving the game (this may take a moment!)Saved the game
12:29:12  stop  ->  Stopping the server
```

## What the game wrote

Measured on the committed files with a Python script independent of the engine, kept outside the repository (it reads the region headers and the NBT). `ReferenceWorldTest` checks the chunk count and the `InhabitedTime` groups again with the Java test reader:

```text
region files 8, 0 empty, 3702 chunks, max sectors 2 compression {2: 3702} mcc 0
entities files 6, 4 empty, 6 chunks, max sectors 1 compression {2: 6} mcc 0
poi files 8, 8 empty, 0 chunks, max sectors 0 compression {} mcc 0
. status {'minecraft:structure_starts': 2064, 'minecraft:biomes': 270, 'minecraft:carvers': 248, 'minecraft:initialize_light': 224, 'minecraft:full': 896}
. InhabitedTime zero 3117 low(1-199) 545 high(>=200) 40 max 1365
```

`InhabitedTime` groups: zero is 0, low is 1 to 199 ticks (under 10 seconds), high is 200 ticks or more.

Size: 15308245 bytes on disk, 1227629 bytes as a zip archive (`zip -9`). The limit for a committed fixture world is 2 MB zipped (docs/TESTING.md). On disk every chunk takes at least one 4 KiB sector, so the size on disk mostly counts chunks, and the start region of a vanilla server alone writes more than 2,000 of them.

## Use

This world is the committed layer of the fixtures (docs/TESTING.md): it is small, superflat, and checked on every pull request by the core tests. The expected values of those tests come from the separate test reader in `core/src/test/java/fr/palawi/chunkpruner/core/fixture/`, never from the engine. The normal-terrain worlds of the second layer are made in CI with the same script and are never committed.
