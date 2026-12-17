# Fixture world 26.2

Superflat 26.2 world with an explored strip, a flown-over area and a respawn point. 26.2 keeps every dimension under `dimensions/<namespace>/<path>/` and player data under `players/data/`.

## How it was made

Made on 2026-12-17 by `scripts/make-fixture-world.ps1 -Minecraft 26.2` on the vanilla dedicated server 26.2 from Mojang (`server.jar`, SHA-1 `823e2250d24b3ddac457a60c92a6a941943fcd6a`), with the join client from `testmod/join-bot/` as the only player (offline mode, name `Explorer`). Nothing in this folder was edited after the game wrote it. Tests copy it to a temporary folder before they run.

Server properties: online-mode=false, white-list=false, enable-rcon=true, level-seed=20261116, level-name=world, view-distance=5, simulation-distance=2, gamemode=creative, difficulty=peaceful, spawn-protection=0, level-type=minecraft\:flat (plus the RCON settings, with a random password).

Plan: strip, bot name Explorer, protocol 776, client view distance 5.

Timeline:

- server ready after 5 s
- joined at x=5 z=8 (the world spawn area)
- stayed 5 s at the join position
- explored strip: stop 1 at x=405 z=8, 15 s, then a 5 by 5 glass fill under the player, 2 s
- explored strip: stop 2 at x=421 z=8, 15 s, then a 5 by 5 glass fill under the player, 2 s
- explored strip: stop 3 at x=437 z=8, 15 s, then a 5 by 5 glass fill under the player, 2 s
- explored strip: stop 4 at x=453 z=8, 15 s, then a 5 by 5 glass fill under the player, 2 s
- flown-over area: stop 1 at x=-91 z=408, 1 s
- flown-over area: stop 2 at x=-59 z=408, 1 s
- flown-over area: stop 3 at x=-27 z=408, 1 s
- flown-over area: stop 4 at x=5 z=408, 1 s
- flown-over area: stop 5 at x=37 z=408, 1 s
- flown-over area: stop 6 at x=69 z=408, 1 s
- flown-over area: stop 7 at x=101 z=408, 1 s
- respawn point set at x=5 z=408
- back in the strip at x=453 z=8, 5 s
- left after 88 s online

RCON commands, in order (UTC time, command, answer):

```text
15:47:52  list  ->  There are 0 of a max of 20 players online:
15:48:01  tp Explorer 405 100 8  ->  Teleported Explorer to 405.500000, 100.000000, 8.500000
15:48:16  fill 403 99 6 407 99 10 minecraft:glass  ->  Successfully filled 25 block(s)
15:48:18  tp Explorer 421 100 8  ->  Teleported Explorer to 421.500000, 100.000000, 8.500000
15:48:33  fill 419 99 6 423 99 10 minecraft:glass  ->  Successfully filled 25 block(s)
15:48:35  tp Explorer 437 100 8  ->  Teleported Explorer to 437.500000, 100.000000, 8.500000
15:48:50  fill 435 99 6 439 99 10 minecraft:glass  ->  Successfully filled 25 block(s)
15:48:52  tp Explorer 453 100 8  ->  Teleported Explorer to 453.500000, 100.000000, 8.500000
15:49:07  fill 451 99 6 455 99 10 minecraft:glass  ->  Successfully filled 25 block(s)
15:49:09  tp Explorer -91 140 408  ->  Teleported Explorer to -90.500000, 140.000000, 408.500000
15:49:10  tp Explorer -59 140 408  ->  Teleported Explorer to -58.500000, 140.000000, 408.500000
15:49:11  tp Explorer -27 140 408  ->  Teleported Explorer to -26.500000, 140.000000, 408.500000
15:49:12  tp Explorer 5 140 408  ->  Teleported Explorer to 5.500000, 140.000000, 408.500000
15:49:13  tp Explorer 37 140 408  ->  Teleported Explorer to 37.500000, 140.000000, 408.500000
15:49:14  tp Explorer 69 140 408  ->  Teleported Explorer to 69.500000, 140.000000, 408.500000
15:49:15  tp Explorer 101 140 408  ->  Teleported Explorer to 101.500000, 140.000000, 408.500000
15:49:16  spawnpoint Explorer 5 100 408  ->  Set spawn point to 5, 100, 408 [0.0, 0.0] in minecraft:overworld for Explorer
15:49:16  tp Explorer 453 100 8  ->  Teleported Explorer to 453.500000, 100.000000, 8.500000
15:49:22  save-all flush  ->  Saving the game (this may take a moment!)Saved the game
15:49:22  stop  ->  Stopping the server
```

## What the game wrote

Measured on the committed files with a Python script independent of the engine, kept outside the repository (it reads the region headers and the NBT). `ReferenceWorldTest` checks the chunk count and the `InhabitedTime` groups again with the Java test reader:

```text
dimensions/minecraft/overworld/region files 8, 0 empty, 3702 chunks, max sectors 2 compression {2: 3702} mcc 0
dimensions/minecraft/overworld/entities files 8, 5 empty, 9 chunks, max sectors 1 compression {2: 9} mcc 0
dimensions/minecraft/overworld/poi files 8, 8 empty, 0 chunks, max sectors 0 compression {} mcc 0
dimensions/minecraft/overworld status {'minecraft:structure_starts': 2064, 'minecraft:biomes': 270, 'minecraft:carvers': 246, 'minecraft:initialize_light': 222, 'minecraft:full': 900}
dimensions/minecraft/overworld InhabitedTime zero 3109 low(1-199) 553 high(>=200) 40 max 1322
```

`InhabitedTime` groups: zero is 0, low is 1 to 199 ticks (under 10 seconds), high is 200 ticks or more.

Size: 15332186 bytes on disk, 1335313 bytes as a zip archive (`zip -9`). The limit for a committed fixture world is 2 MB zipped (docs/TESTING.md). On disk every chunk takes at least one 4 KiB sector, so the size on disk mostly counts chunks, and the start region of a vanilla server alone writes more than 2,000 of them.

## Use

This world is the committed layer of the fixtures (docs/TESTING.md): it is small, superflat, and checked on every pull request by the core tests. The expected values of those tests come from the separate test reader in `core/src/test/java/fr/palawi/chunkpruner/core/fixture/`, never from the engine. The normal-terrain worlds of the second layer are made in CI with the same script and are never committed.
