# Fixture world 26.1.2

Superflat 26.1.2 world with an explored strip, a flown-over area and a respawn point. 26.1.2 keeps every dimension under `dimensions/<namespace>/<path>/` and player data under `players/data/`.

## How it was made

Made on 2026-12-18 by `scripts/make-fixture-world.ps1 -Minecraft 26.1.2` on the vanilla dedicated server 26.1.2 from Mojang (`server.jar`, SHA-1 `97ccd4c0ed3f81bbb7bfacddd1090b0c56f9bc51`), with the join client from `testmod/join-bot/` as the only player (offline mode, name `Explorer`). Nothing in this folder was edited after the game wrote it. Tests copy it to a temporary folder before they run.

Server properties: online-mode=false, white-list=false, enable-rcon=true, level-seed=20261116, level-name=world, view-distance=5, simulation-distance=2, gamemode=creative, difficulty=peaceful, spawn-protection=0, level-type=minecraft\:flat (plus the RCON settings, with a random password).

Plan: strip, bot name Explorer, protocol 775, client view distance 5.

Timeline:

- server ready after 9 s
- joined at x=2 z=8 (the world spawn area)
- stayed 5 s at the join position
- explored strip: stop 1 at x=402 z=8, 15 s, then a 5 by 5 glass fill under the player, 2 s
- explored strip: stop 2 at x=418 z=8, 15 s, then a 5 by 5 glass fill under the player, 2 s
- explored strip: stop 3 at x=434 z=8, 15 s, then a 5 by 5 glass fill under the player, 2 s
- explored strip: stop 4 at x=450 z=8, 15 s, then a 5 by 5 glass fill under the player, 2 s
- flown-over area: stop 1 at x=-94 z=408, 1 s
- flown-over area: stop 2 at x=-62 z=408, 1 s
- flown-over area: stop 3 at x=-30 z=408, 1 s
- flown-over area: stop 4 at x=2 z=408, 1 s
- flown-over area: stop 5 at x=34 z=408, 1 s
- flown-over area: stop 6 at x=66 z=408, 1 s
- flown-over area: stop 7 at x=98 z=408, 1 s
- respawn point set at x=2 z=408
- back in the strip at x=450 z=8, 5 s
- left after 88 s online

RCON commands, in order (UTC time, command, answer):

```text
08:07:25  list  ->  There are 0 of a max of 20 players online:
08:07:35  tp Explorer 402 100 8  ->  Teleported Explorer to 402.500000, 100.000000, 8.500000
08:07:50  fill 400 99 6 404 99 10 minecraft:glass  ->  Successfully filled 25 block(s)
08:07:52  tp Explorer 418 100 8  ->  Teleported Explorer to 418.500000, 100.000000, 8.500000
08:08:07  fill 416 99 6 420 99 10 minecraft:glass  ->  Successfully filled 25 block(s)
08:08:09  tp Explorer 434 100 8  ->  Teleported Explorer to 434.500000, 100.000000, 8.500000
08:08:24  fill 432 99 6 436 99 10 minecraft:glass  ->  Successfully filled 25 block(s)
08:08:26  tp Explorer 450 100 8  ->  Teleported Explorer to 450.500000, 100.000000, 8.500000
08:08:41  fill 448 99 6 452 99 10 minecraft:glass  ->  Successfully filled 25 block(s)
08:08:43  tp Explorer -94 140 408  ->  Teleported Explorer to -93.500000, 140.000000, 408.500000
08:08:44  tp Explorer -62 140 408  ->  Teleported Explorer to -61.500000, 140.000000, 408.500000
08:08:45  tp Explorer -30 140 408  ->  Teleported Explorer to -29.500000, 140.000000, 408.500000
08:08:46  tp Explorer 2 140 408  ->  Teleported Explorer to 2.500000, 140.000000, 408.500000
08:08:47  tp Explorer 34 140 408  ->  Teleported Explorer to 34.500000, 140.000000, 408.500000
08:08:48  tp Explorer 66 140 408  ->  Teleported Explorer to 66.500000, 140.000000, 408.500000
08:08:49  tp Explorer 98 140 408  ->  Teleported Explorer to 98.500000, 140.000000, 408.500000
08:08:50  spawnpoint Explorer 2 100 408  ->  Set spawn point to 2, 100, 408 [0.0, 0.0] in minecraft:overworld for Explorer
08:08:50  tp Explorer 450 100 8  ->  Teleported Explorer to 450.500000, 100.000000, 8.500000
08:08:56  save-all flush  ->  Saving the game (this may take a moment!)Saved the game
08:08:56  stop  ->  Stopping the server
```

## What the game wrote

Measured on the committed files with a Python script independent of the engine, kept outside the repository (it reads the region headers and the NBT). `ReferenceWorldTest` checks the chunk count and the `InhabitedTime` groups again with the Java test reader:

```text
dimensions/minecraft/overworld/region files 8, 0 empty, 3702 chunks, max sectors 2 compression {2: 3702} mcc 0
dimensions/minecraft/overworld/entities files 8, 5 empty, 9 chunks, max sectors 1 compression {2: 9} mcc 0
dimensions/minecraft/overworld/poi files 8, 8 empty, 0 chunks, max sectors 0 compression {} mcc 0
dimensions/minecraft/overworld status {'minecraft:structure_starts': 2064, 'minecraft:biomes': 270, 'minecraft:carvers': 246, 'minecraft:initialize_light': 222, 'minecraft:full': 900}
dimensions/minecraft/overworld InhabitedTime zero 3115 low(1-199) 547 high(>=200) 40 max 1329
```

`InhabitedTime` groups: zero is 0, low is 1 to 199 ticks (under 10 seconds), high is 200 ticks or more.

Size: 15332209 bytes on disk, 1333222 bytes as a zip archive (`zip -9`). The limit for a committed fixture world is 2 MB zipped (docs/TESTING.md). On disk every chunk takes at least one 4 KiB sector, so the size on disk mostly counts chunks, and the start region of a vanilla server alone writes more than 2,000 of them.

## Use

This world is the committed layer of the fixtures (docs/TESTING.md): it is small, superflat, and checked on every pull request by the core tests. The expected values of those tests come from the separate test reader in `core/src/test/java/fr/palawi/chunkpruner/core/fixture/`, never from the engine. The normal-terrain worlds of the second layer are made in CI with the same script and are never committed.
