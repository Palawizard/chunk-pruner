# Fixture world 1.20.4

Superflat 1.20.4 world with an explored strip, a flown-over area and a respawn point.

## How it was made

Made on 2026-12-27 by `scripts/make-fixture-world.ps1 -Minecraft 1.20.4` on the vanilla dedicated server 1.20.4 from Mojang (`server.jar`, SHA-1 `8dd1a28015f51b1803213892b50b7b4fc76e594d`), with the join client from `testmod/join-bot/` as the only player (offline mode, name `Explorer`). Nothing in this folder was edited after the game wrote it. Tests copy it to a temporary folder before they run.

Server properties: online-mode=false, white-list=false, enable-rcon=true, level-seed=20261116, level-name=world, view-distance=5, simulation-distance=2, gamemode=creative, difficulty=peaceful, spawn-protection=0, level-type=minecraft\:flat (plus the RCON settings, with a random password).

Plan: strip, bot name Explorer, protocol 765, client view distance 5.

Timeline:

- server ready after 13 s
- joined at x=-7 z=-5 (the world spawn area)
- stayed 5 s at the join position
- explored strip: stop 1 at x=393 z=-5, 15 s, then a 5 by 5 glass fill under the player, 2 s
- explored strip: stop 2 at x=409 z=-5, 15 s, then a 5 by 5 glass fill under the player, 2 s
- explored strip: stop 3 at x=425 z=-5, 15 s, then a 5 by 5 glass fill under the player, 2 s
- explored strip: stop 4 at x=441 z=-5, 15 s, then a 5 by 5 glass fill under the player, 2 s
- flown-over area: stop 1 at x=-103 z=395, 1 s
- flown-over area: stop 2 at x=-71 z=395, 1 s
- flown-over area: stop 3 at x=-39 z=395, 1 s
- flown-over area: stop 4 at x=-7 z=395, 1 s
- flown-over area: stop 5 at x=25 z=395, 1 s
- flown-over area: stop 6 at x=57 z=395, 1 s
- flown-over area: stop 7 at x=89 z=395, 1 s
- respawn point set at x=-7 z=395
- back in the strip at x=441 z=-5, 5 s
- left after 88 s online

RCON commands, in order (UTC time, command, answer):

```text
12:33:18  list  ->  There are 0 of a max of 20 players online:
12:33:28  tp Explorer 393 100 -5  ->  Teleported Explorer to 393.500000, 100.000000, -4.500000
12:33:43  fill 391 99 -7 395 99 -3 minecraft:glass  ->  Successfully filled 25 block(s)
12:33:45  tp Explorer 409 100 -5  ->  Teleported Explorer to 409.500000, 100.000000, -4.500000
12:34:00  fill 407 99 -7 411 99 -3 minecraft:glass  ->  Successfully filled 25 block(s)
12:34:02  tp Explorer 425 100 -5  ->  Teleported Explorer to 425.500000, 100.000000, -4.500000
12:34:17  fill 423 99 -7 427 99 -3 minecraft:glass  ->  Successfully filled 25 block(s)
12:34:19  tp Explorer 441 100 -5  ->  Teleported Explorer to 441.500000, 100.000000, -4.500000
12:34:34  fill 439 99 -7 443 99 -3 minecraft:glass  ->  Successfully filled 25 block(s)
12:34:36  tp Explorer -103 140 395  ->  Teleported Explorer to -102.500000, 140.000000, 395.500000
12:34:37  tp Explorer -71 140 395  ->  Teleported Explorer to -70.500000, 140.000000, 395.500000
12:34:38  tp Explorer -39 140 395  ->  Teleported Explorer to -38.500000, 140.000000, 395.500000
12:34:39  tp Explorer -7 140 395  ->  Teleported Explorer to -6.500000, 140.000000, 395.500000
12:34:40  tp Explorer 25 140 395  ->  Teleported Explorer to 25.500000, 140.000000, 395.500000
12:34:41  tp Explorer 57 140 395  ->  Teleported Explorer to 57.500000, 140.000000, 395.500000
12:34:42  tp Explorer 89 140 395  ->  Teleported Explorer to 89.500000, 140.000000, 395.500000
12:34:43  spawnpoint Explorer -7 100 395  ->  Set spawn point to -7, 100, 395 [0.0] in minecraft:overworld for Explorer
12:34:43  tp Explorer 441 100 -5  ->  Teleported Explorer to 441.500000, 100.000000, -4.500000
12:34:49  save-all flush  ->  Saving the game (this may take a moment!)Saved the game
12:34:49  stop  ->  Stopping the server
```

## What the game wrote

Measured on the committed files with a Python script independent of the engine, kept outside the repository (it reads the region headers and the NBT). `ReferenceWorldTest` checks the chunk count and the `InhabitedTime` groups again with the Java test reader:

```text
region files 8, 0 empty, 3912 chunks, max sectors 2 compression {2: 3912} mcc 0
entities files 6, 3 empty, 11 chunks, max sectors 1 compression {2: 11} mcc 0
poi files 4, 4 empty, 0 chunks, max sectors 0 compression {} mcc 0
. status {'minecraft:structure_starts': 1924, 'minecraft:biomes': 252, 'minecraft:carvers': 278, 'minecraft:initialize_light': 254, 'minecraft:full': 1204}
. InhabitedTime zero 3678 low(1-199) 194 high(>=200) 40 max 1354
```

`InhabitedTime` groups: zero is 0, low is 1 to 199 ticks (under 10 seconds), high is 200 ticks or more.

Size: 16188116 bytes on disk, 1235652 bytes as a zip archive (`zip -9`). The limit for a committed fixture world is 2 MB zipped (docs/TESTING.md). On disk every chunk takes at least one 4 KiB sector, so the size on disk mostly counts chunks, and the start region of a vanilla server alone writes more than 2,000 of them.

## Use

This world is the committed layer of the fixtures (docs/TESTING.md): it is small, superflat, and checked on every pull request by the core tests. The expected values of those tests come from the separate test reader in `core/src/test/java/fr/palawi/chunkpruner/core/fixture/`, never from the engine. The normal-terrain worlds of the second layer are made in CI with the same script and are never committed.
