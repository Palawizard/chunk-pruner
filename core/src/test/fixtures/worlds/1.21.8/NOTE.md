# Fixture world 1.21.8

Superflat 1.21.8 world with an explored strip, a flown-over area and a respawn point. 1.21.8 keeps the folders of 1.21.1 (the overworld at the world root, player data under `playerdata/`), the `SpawnX` key of 1.21.1 in `level.dat` and the `respawn` key of later versions for the player, without its `dimension` when that is the overworld.

## How it was made

Made on 2026-12-27 by `scripts/make-fixture-world.ps1 -Minecraft 1.21.8` on the vanilla dedicated server 1.21.8 from Mojang (`server.jar`, SHA-1 `6bce4ef400e4efaa63a13d5e6f6b500be969ef81`), with the join client from `testmod/join-bot/` as the only player (offline mode, name `Explorer`). Nothing in this folder was edited after the game wrote it. Tests copy it to a temporary folder before they run.

Server properties: online-mode=false, white-list=false, enable-rcon=true, level-seed=20261116, level-name=world, view-distance=5, simulation-distance=2, gamemode=creative, difficulty=peaceful, spawn-protection=0, level-type=minecraft\:flat (plus the RCON settings, with a random password).

Plan: strip, bot name Explorer, protocol 772, client view distance 5.

Timeline:

- server ready after 24 s
- joined at x=-10 z=2 (the world spawn area)
- stayed 5 s at the join position
- explored strip: stop 1 at x=390 z=2, 15 s, then a 5 by 5 glass fill under the player, 2 s
- explored strip: stop 2 at x=406 z=2, 15 s, then a 5 by 5 glass fill under the player, 2 s
- explored strip: stop 3 at x=422 z=2, 15 s, then a 5 by 5 glass fill under the player, 2 s
- explored strip: stop 4 at x=438 z=2, 15 s, then a 5 by 5 glass fill under the player, 2 s
- flown-over area: stop 1 at x=-106 z=402, 1 s
- flown-over area: stop 2 at x=-74 z=402, 1 s
- flown-over area: stop 3 at x=-42 z=402, 1 s
- flown-over area: stop 4 at x=-10 z=402, 1 s
- flown-over area: stop 5 at x=22 z=402, 1 s
- flown-over area: stop 6 at x=54 z=402, 1 s
- flown-over area: stop 7 at x=86 z=402, 1 s
- respawn point set at x=-10 z=402
- back in the strip at x=438 z=2, 5 s
- left after 88 s online

RCON commands, in order (UTC time, command, answer):

```text
12:29:42  list  ->  There are 0 of a max of 20 players online:
12:29:55  tp Explorer 390 100 2  ->  Teleported Explorer to 390.500000, 100.000000, 2.500000
12:30:10  fill 388 99 0 392 99 4 minecraft:glass  ->  Successfully filled 25 block(s)
12:30:12  tp Explorer 406 100 2  ->  Teleported Explorer to 406.500000, 100.000000, 2.500000
12:30:27  fill 404 99 0 408 99 4 minecraft:glass  ->  Successfully filled 25 block(s)
12:30:29  tp Explorer 422 100 2  ->  Teleported Explorer to 422.500000, 100.000000, 2.500000
12:30:44  fill 420 99 0 424 99 4 minecraft:glass  ->  Successfully filled 25 block(s)
12:30:46  tp Explorer 438 100 2  ->  Teleported Explorer to 438.500000, 100.000000, 2.500000
12:31:01  fill 436 99 0 440 99 4 minecraft:glass  ->  Successfully filled 25 block(s)
12:31:03  tp Explorer -106 140 402  ->  Teleported Explorer to -105.500000, 140.000000, 402.500000
12:31:04  tp Explorer -74 140 402  ->  Teleported Explorer to -73.500000, 140.000000, 402.500000
12:31:05  tp Explorer -42 140 402  ->  Teleported Explorer to -41.500000, 140.000000, 402.500000
12:31:06  tp Explorer -10 140 402  ->  Teleported Explorer to -9.500000, 140.000000, 402.500000
12:31:07  tp Explorer 22 140 402  ->  Teleported Explorer to 22.500000, 140.000000, 402.500000
12:31:08  tp Explorer 54 140 402  ->  Teleported Explorer to 54.500000, 140.000000, 402.500000
12:31:09  tp Explorer 86 140 402  ->  Teleported Explorer to 86.500000, 140.000000, 402.500000
12:31:10  spawnpoint Explorer -10 100 402  ->  Set spawn point to -10, 100, 402 [0.0] in minecraft:overworld for Explorer
12:31:10  tp Explorer 438 100 2  ->  Teleported Explorer to 438.500000, 100.000000, 2.500000
12:31:16  save-all flush  ->  Saving the game (this may take a moment!)Saved the game
12:31:16  stop  ->  Stopping the server
```

## What the game wrote

Measured on the committed files with a Python script independent of the engine, kept outside the repository (it reads the region headers and the NBT). `ReferenceWorldTest` checks the chunk count and the `InhabitedTime` groups again with the Java test reader:

```text
region files 8, 0 empty, 3693 chunks, max sectors 2 compression {2: 3693} mcc 0
entities files 8, 6 empty, 6 chunks, max sectors 1 compression {2: 6} mcc 0
poi files 8, 8 empty, 0 chunks, max sectors 0 compression {} mcc 0
. status {'minecraft:structure_starts': 2064, 'minecraft:biomes': 270, 'minecraft:carvers': 246, 'minecraft:initialize_light': 224, 'minecraft:full': 889}
. InhabitedTime zero 3170 low(1-199) 483 high(>=200) 40 max 1320
```

`InhabitedTime` groups: zero is 0, low is 1 to 199 ticks (under 10 seconds), high is 200 ticks or more.

Size: 15262799 bytes on disk, 1139358 bytes as a zip archive (`zip -9`). The limit for a committed fixture world is 2 MB zipped (docs/TESTING.md). On disk every chunk takes at least one 4 KiB sector, so the size on disk mostly counts chunks, and the start region of a vanilla server alone writes more than 2,000 of them.

## Use

This world is the committed layer of the fixtures (docs/TESTING.md): it is small, superflat, and checked on every pull request by the core tests. The expected values of those tests come from the separate test reader in `core/src/test/java/fr/palawi/chunkpruner/core/fixture/`, never from the engine. The normal-terrain worlds of the second layer are made in CI with the same script and are never committed.
