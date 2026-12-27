# Fixture world 1.20.6

Superflat 1.20.6 world with an explored strip, a flown-over area and a respawn point.

## How it was made

Made on 2026-12-27 by `scripts/make-fixture-world.ps1 -Minecraft 1.20.6` on the vanilla dedicated server 1.20.6 from Mojang (`server.jar`, SHA-1 `145ff0858209bcfc164859ba735d4199aafa1eea`), with the join client from `testmod/join-bot/` as the only player (offline mode, name `Explorer`). Nothing in this folder was edited after the game wrote it. Tests copy it to a temporary folder before they run.

Server properties: online-mode=false, white-list=false, enable-rcon=true, level-seed=20261116, level-name=world, view-distance=5, simulation-distance=2, gamemode=creative, difficulty=peaceful, spawn-protection=0, level-type=minecraft\:flat (plus the RCON settings, with a random password).

Plan: strip, bot name Explorer, protocol 766, client view distance 5.

Timeline:

- server ready after 11 s
- joined at x=10 z=-5 (the world spawn area)
- stayed 5 s at the join position
- explored strip: stop 1 at x=410 z=-5, 15 s, then a 5 by 5 glass fill under the player, 2 s
- explored strip: stop 2 at x=426 z=-5, 15 s, then a 5 by 5 glass fill under the player, 2 s
- explored strip: stop 3 at x=442 z=-5, 15 s, then a 5 by 5 glass fill under the player, 2 s
- explored strip: stop 4 at x=458 z=-5, 15 s, then a 5 by 5 glass fill under the player, 2 s
- flown-over area: stop 1 at x=-86 z=395, 1 s
- flown-over area: stop 2 at x=-54 z=395, 1 s
- flown-over area: stop 3 at x=-22 z=395, 1 s
- flown-over area: stop 4 at x=10 z=395, 1 s
- flown-over area: stop 5 at x=42 z=395, 1 s
- flown-over area: stop 6 at x=74 z=395, 1 s
- flown-over area: stop 7 at x=106 z=395, 1 s
- respawn point set at x=10 z=395
- back in the strip at x=458 z=-5, 5 s
- left after 88 s online

RCON commands, in order (UTC time, command, answer):

```text
12:31:31  list  ->  There are 0 of a max of 20 players online:
12:31:41  tp Explorer 410 100 -5  ->  Teleported Explorer to 410.500000, 100.000000, -4.500000
12:31:56  fill 408 99 -7 412 99 -3 minecraft:glass  ->  Successfully filled 25 block(s)
12:31:58  tp Explorer 426 100 -5  ->  Teleported Explorer to 426.500000, 100.000000, -4.500000
12:32:13  fill 424 99 -7 428 99 -3 minecraft:glass  ->  Successfully filled 25 block(s)
12:32:15  tp Explorer 442 100 -5  ->  Teleported Explorer to 442.500000, 100.000000, -4.500000
12:32:30  fill 440 99 -7 444 99 -3 minecraft:glass  ->  Successfully filled 25 block(s)
12:32:32  tp Explorer 458 100 -5  ->  Teleported Explorer to 458.500000, 100.000000, -4.500000
12:32:47  fill 456 99 -7 460 99 -3 minecraft:glass  ->  Successfully filled 25 block(s)
12:32:49  tp Explorer -86 140 395  ->  Teleported Explorer to -85.500000, 140.000000, 395.500000
12:32:50  tp Explorer -54 140 395  ->  Teleported Explorer to -53.500000, 140.000000, 395.500000
12:32:51  tp Explorer -22 140 395  ->  Teleported Explorer to -21.500000, 140.000000, 395.500000
12:32:52  tp Explorer 10 140 395  ->  Teleported Explorer to 10.500000, 140.000000, 395.500000
12:32:53  tp Explorer 42 140 395  ->  Teleported Explorer to 42.500000, 140.000000, 395.500000
12:32:54  tp Explorer 74 140 395  ->  Teleported Explorer to 74.500000, 140.000000, 395.500000
12:32:55  tp Explorer 106 140 395  ->  Teleported Explorer to 106.500000, 140.000000, 395.500000
12:32:56  spawnpoint Explorer 10 100 395  ->  Set spawn point to 10, 100, 395 [0.0] in minecraft:overworld for Explorer
12:32:56  tp Explorer 458 100 -5  ->  Teleported Explorer to 458.500000, 100.000000, -4.500000
12:33:02  save-all flush  ->  Saving the game (this may take a moment!)Saved the game
12:33:02  stop  ->  Stopping the server
```

## What the game wrote

Measured on the committed files with a Python script independent of the engine, kept outside the repository (it reads the region headers and the NBT). `ReferenceWorldTest` checks the chunk count and the `InhabitedTime` groups again with the Java test reader:

```text
region files 8, 0 empty, 3628 chunks, max sectors 2 compression {2: 3628} mcc 0
entities files 6, 4 empty, 11 chunks, max sectors 1 compression {2: 11} mcc 0
poi files 5, 5 empty, 0 chunks, max sectors 0 compression {} mcc 0
. status {'minecraft:structure_starts': 2032, 'minecraft:biomes': 266, 'minecraft:carvers': 242, 'minecraft:initialize_light': 218, 'minecraft:full': 870}
. InhabitedTime zero 3417 low(1-199) 171 high(>=200) 40 max 1302
```

`InhabitedTime` groups: zero is 0, low is 1 to 199 ticks (under 10 seconds), high is 200 ticks or more.

Size: 15008587 bytes on disk, 1196490 bytes as a zip archive (`zip -9`). The limit for a committed fixture world is 2 MB zipped (docs/TESTING.md). On disk every chunk takes at least one 4 KiB sector, so the size on disk mostly counts chunks, and the start region of a vanilla server alone writes more than 2,000 of them.

## Use

This world is the committed layer of the fixtures (docs/TESTING.md): it is small, superflat, and checked on every pull request by the core tests. The expected values of those tests come from the separate test reader in `core/src/test/java/fr/palawi/chunkpruner/core/fixture/`, never from the engine. The normal-terrain worlds of the second layer are made in CI with the same script and are never committed.
