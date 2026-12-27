package fr.palawi.chunkpruner.core.world;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

import fr.palawi.chunkpruner.core.fixture.FixtureWorlds;
import fr.palawi.chunkpruner.core.fixture.ReferenceNbt;
import fr.palawi.chunkpruner.core.fixture.ReferenceNbtWriter;
import fr.palawi.chunkpruner.core.fixture.ReferenceWorld;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.stream.Stream;
import java.util.zip.GZIPInputStream;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.junit.jupiter.params.provider.ValueSource;

class WorldDataTest {
    @TempDir
    Path temp;

    /** Without its player files, a world has unknown player positions (K2): the run must not start. */
    @Test
    void aPlayerFolderThatCannotBeListedStopsTheRun() throws Exception {
        Path world = Files.createDirectories(temp.resolve("world"));
        Files.copy(FixtureWorlds.committed("1.21.1").resolve("level.dat"), world.resolve("level.dat"));
        assertEquals(1, WorldData.read(world).protectedPoints().size(), "a world no player joined");

        Files.writeString(world.resolve("playerdata"), "not a folder");
        assertThrows(WorldException.class, () -> WorldData.read(world));
    }

    @ParameterizedTest
    @CsvSource({
        "1.20.1, 3465, LEGACY",
        "1.20.4, 3700, LEGACY",
        "1.20.6, 3839, LEGACY",
        "1.21.1, 3955, LEGACY",
        "1.21.8, 4440, LEGACY",
        "1.21.10, 4556, LEGACY",
        "1.21.11, 4671, LEGACY",
        "26.1.2, 4790, DIMENSION_FOLDERS",
        "26.2, 4903, DIMENSION_FOLDERS",
        "26.3, 5023, DIMENSION_FOLDERS"
    })
    void readsVersionLayoutAndPoints(String name, int dataVersion, WorldLayout layout) throws Exception {
        Path world = FixtureWorlds.committed(name);
        WorldData data = WorldData.read(world);
        assertEquals(dataVersion, data.dataVersion());
        assertEquals(name, data.versionName());
        assertEquals(layout, data.layout());
        assertTrue(Files.isDirectory(
                layout.dimensionFolder(world, DimensionId.OVERWORLD).resolve("region")));
        assertTrue(Files.isDirectory(layout.playerDataFolder(world)));
        List<ProtectedPoint> points = data.protectedPoints();
        List<int[]> reference = ReferenceWorld.read(world).overworldPoints();
        assertEquals(reference.size(), points.size());
        for (int i = 0; i < points.size(); i++) {
            assertEquals(DimensionId.OVERWORLD, points.get(i).dimension());
            assertEquals(
                    reference.get(i)[0], points.get(i).chunkX(), points.get(i).source());
            assertEquals(
                    reference.get(i)[1], points.get(i).chunkZ(), points.get(i).source());
        }
        assertEquals("world spawn", points.get(0).source());
    }

    /** Singleplayer up to 1.21.11 writes the host player's data in level.dat, as Data.Player. */
    @ParameterizedTest
    @ValueSource(strings = {"1.20.1", "1.20.4", "1.20.6", "1.21.1", "1.21.8", "1.21.10", "1.21.11"})
    void theHostPlayerInLevelDatIsRead(String name) throws Exception {
        Path world = FixtureWorlds.committed(name);
        Path playerFile;
        try (Stream<Path> files = Files.list(world.resolve("playerdata"))) {
            playerFile =
                    files.filter(f -> f.toString().endsWith(".dat")).findFirst().orElseThrow();
        }
        Map<String, Object> root = new LinkedHashMap<>(readGzip(world.resolve("level.dat")));
        Map<String, Object> level = new LinkedHashMap<>(ReferenceNbt.compound(root, "Data"));
        level.put("Player", readGzip(playerFile));
        root.put("Data", level);
        ReferenceNbtWriter.writeGzip(temp.resolve("level.dat"), root);

        WorldData host = WorldData.read(temp);
        List<ProtectedPoint> expected = WorldData.read(world).protectedPoints();
        assertEquals(3, expected.size(), "spawn, last position and respawn point of the only player");
        assertEquals(
                expected.stream()
                        .map(p -> p.dimension() + " " + p.chunkX() + " " + p.chunkZ())
                        .toList(),
                host.protectedPoints().stream()
                        .map(p -> p.dimension() + " " + p.chunkX() + " " + p.chunkZ())
                        .toList());
        assertEquals(
                "last position of the host player in level.dat",
                host.protectedPoints().get(1).source());
        assertEquals(Set.of(UUID.fromString(playerFile.getFileName().toString().replace(".dat", ""))), host.players());
    }

    private static Map<String, Object> readGzip(Path file) throws Exception {
        try (GZIPInputStream in = new GZIPInputStream(Files.newInputStream(file))) {
            return ReferenceNbt.readRoot(in.readAllBytes());
        }
    }

    @Test
    void legacyAndNewFolders() {
        Path world = Path.of("w");
        assertEquals(world, WorldLayout.LEGACY.dimensionFolder(world, DimensionId.OVERWORLD));
        assertEquals(world.resolve("DIM-1"), WorldLayout.LEGACY.dimensionFolder(world, DimensionId.NETHER));
        assertEquals(world.resolve("DIM1"), WorldLayout.LEGACY.dimensionFolder(world, DimensionId.END));
        DimensionId modded = DimensionId.parse("examplemod:mining");
        assertEquals(world.resolve("dimensions/examplemod/mining"), WorldLayout.LEGACY.dimensionFolder(world, modded));
        assertEquals(
                world.resolve("dimensions/minecraft/the_nether"),
                WorldLayout.DIMENSION_FOLDERS.dimensionFolder(world, DimensionId.NETHER));
        assertEquals(WorldLayout.LEGACY, WorldLayout.forDataVersion(4771));
        assertEquals(WorldLayout.DIMENSION_FOLDERS, WorldLayout.forDataVersion(4772));
    }

    @Test
    void aBrokenPlayerFileStopsTheRun() throws Exception {
        Path world = FixtureWorlds.copy(FixtureWorlds.committed("1.21.1"), temp.resolve("world"));
        Path player;
        try (var files = Files.list(world.resolve("playerdata"))) {
            player =
                    files.filter(p -> p.toString().endsWith(".dat")).findFirst().orElseThrow();
        }
        byte[] bytes = Files.readAllBytes(player);
        Files.write(player, java.util.Arrays.copyOf(bytes, bytes.length / 2));
        WorldException e = assertThrows(WorldException.class, () -> WorldData.read(world));
        assertTrue(e.getMessage().contains(player.getFileName().toString()), e.getMessage());
    }

    @Test
    void aMissingLevelDatIsAnError() {
        WorldException e = assertThrows(WorldException.class, () -> WorldData.read(temp));
        assertTrue(e.getMessage().contains("no level.dat"), e.getMessage());
    }
}
