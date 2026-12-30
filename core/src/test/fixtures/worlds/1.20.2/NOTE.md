# Fixture world 1.20.2

Superflat 1.20.2 world with an explored strip, a flown-over area and a respawn point.

## How it was made

Made on 2026-12-30 by `scripts/make-fixture-world.ps1 -Minecraft 1.20.2` on the vanilla dedicated server 1.20.2 from Mojang (`server.jar`, SHA-1 `5b868151bd02b41319f54c8d4061b8cae84e665c`), with the join client from `testmod/join-bot/` as the only player (offline mode, name `Explorer`). Nothing in this folder was edited after the game wrote it. Tests copy it to a temporary folder before they run.

Server properties: online-mode=false, white-list=false, enable-rcon=true, level-seed=20261116, level-name=world, view-distance=5, simulation-distance=2, gamemode=creative, difficulty=peaceful, spawn-protection=0, level-type=minecraft\:flat (plus the RCON settings, with a random password).

Plan: strip, bot name Explorer, protocol 764, client view distance 5.

Timeline:

- server ready after 6 s
- joined at x=-1 z=-3 (the world spawn area)
- stayed 5 s at the join position
- explored strip: stop 1 at x=399 z=-3, 15 s, then a 5 by 5 glass fill under the player, 2 s
- explored strip: stop 2 at x=415 z=-3, 15 s, then a 5 by 5 glass fill under the player, 2 s
- explored strip: stop 3 at x=431 z=-3, 15 s, then a 5 by 5 glass fill under the player, 2 s
- explored strip: stop 4 at x=447 z=-3, 15 s, then a 5 by 5 glass fill under the player, 2 s
- flown-over area: stop 1 at x=-97 z=397, 1 s
- flown-over area: stop 2 at x=-65 z=397, 1 s
- flown-over area: stop 3 at x=-33 z=397, 1 s
- flown-over area: stop 4 at x=-1 z=397, 1 s
- flown-over area: stop 5 at x=31 z=397, 1 s
- flown-over area: stop 6 at x=63 z=397, 1 s
- flown-over area: stop 7 at x=95 z=397, 1 s
- respawn point set at x=-1 z=397
- back in the strip at x=447 z=-3, 5 s
- left after 87 s online

RCON commands, in order (UTC time, command, answer):

```text
18:06:37  list  ->  There are 0 of a max of 20 players online:
18:06:47  tp Explorer 399 100 -3  ->  Teleported Explorer to 399.500000, 100.000000, -2.500000
18:07:02  fill 397 99 -5 401 99 -1 minecraft:glass  ->  Successfully filled 25 block(s)
18:07:04  tp Explorer 415 100 -3  ->  Teleported Explorer to 415.500000, 100.000000, -2.500000
18:07:19  fill 413 99 -5 417 99 -1 minecraft:glass  ->  Successfully filled 25 block(s)
18:07:21  tp Explorer 431 100 -3  ->  Teleported Explorer to 431.500000, 100.000000, -2.500000
18:07:36  fill 429 99 -5 433 99 -1 minecraft:glass  ->  Successfully filled 25 block(s)
18:07:38  tp Explorer 447 100 -3  ->  Teleported Explorer to 447.500000, 100.000000, -2.500000
18:07:53  fill 445 99 -5 449 99 -1 minecraft:glass  ->  Successfully filled 25 block(s)
18:07:55  tp Explorer -97 140 397  ->  Teleported Explorer to -96.500000, 140.000000, 397.500000
18:07:56  tp Explorer -65 140 397  ->  Teleported Explorer to -64.500000, 140.000000, 397.500000
18:07:57  tp Explorer -33 140 397  ->  Teleported Explorer to -32.500000, 140.000000, 397.500000
18:07:58  tp Explorer -1 140 397  ->  Teleported Explorer to -0.500000, 140.000000, 397.500000
18:07:59  tp Explorer 31 140 397  ->  Teleported Explorer to 31.500000, 140.000000, 397.500000
18:08:00  tp Explorer 63 140 397  ->  Teleported Explorer to 63.500000, 140.000000, 397.500000
18:08:01  tp Explorer 95 140 397  ->  Teleported Explorer to 95.500000, 140.000000, 397.500000
18:08:02  spawnpoint Explorer -1 100 397  ->  Set spawn point to -1, 100, 397 [0.0] in minecraft:overworld for Explorer
18:08:02  tp Explorer 447 100 -3  ->  Teleported Explorer to 447.500000, 100.000000, -2.500000
18:08:08  save-all flush  ->  Saving the game (this may take a moment!)Saved the game
18:08:08  stop  ->  Stopping the server
```

## What the game wrote

Measured on the committed files with a Python script independent of the engine, kept outside the repository (it reads the region headers and the NBT). `ReferenceWorldTest` checks the chunk count and the `InhabitedTime` groups again with the Java test reader:

```text
region files 8, 0 empty, 3912 chunks, max sectors 2 compression {2: 3912} mcc 0
entities files 6, 3 empty, 12 chunks, max sectors 1 compression {2: 12} mcc 0
poi files 4, 4 empty, 0 chunks, max sectors 0 compression {} mcc 0
. status {'minecraft:structure_starts': 1924, 'minecraft:biomes': 252, 'minecraft:carvers': 278, 'minecraft:initialize_light': 254, 'minecraft:full': 1204}
. InhabitedTime zero 3691 low(1-199) 176 high(>=200) 45 max 1353
```

`InhabitedTime` groups: zero is 0, low is 1 to 199 ticks (under 10 seconds), high is 200 ticks or more.

Size: 16192025 bytes on disk, 1293267 bytes as a zip archive (`zip -9`). The limit for a committed fixture world is 2 MB zipped (docs/TESTING.md). On disk every chunk takes at least one 4 KiB sector, so the size on disk mostly counts chunks, and the start region of a vanilla server alone writes more than 2,000 of them.

## Use

This world is the committed layer of the fixtures (docs/TESTING.md): it is small, superflat, and checked on every pull request by the core tests. The expected values of those tests come from the separate test reader in `core/src/test/java/fr/palawi/chunkpruner/core/fixture/`, never from the engine. The normal-terrain worlds of the second layer are made in CI with the same script and are never committed.
