package fr.palawi.chunkpruner.core.fixture;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.util.ArrayList;
import java.util.List;
import java.util.stream.Stream;

/**
 * The fixture worlds: the committed superflat worlds, or the normal-terrain worlds generated in CI
 * when {@code chunkpruner.generatedWorlds} names their folder.
 */
public final class FixtureWorlds {
    public static final List<String> COMMITTED = List.of(
            "1.20.1", "1.20.2", "1.20.4", "1.20.6", "1.21.1", "1.21.8", "1.21.10", "1.21.11", "26.1.2", "26.2", "26.3");
    /** The worlds of the keep plan: a village, entities, a forced chunk and a datapack dimension. */
    public static final List<String> KEEP = List.of(
            "1.20.1-keep",
            "1.20.2-keep",
            "1.20.4-keep",
            "1.20.6-keep",
            "1.21.1-keep",
            "1.21.8-keep",
            "1.21.10-keep",
            "1.21.11-keep",
            "26.1.2-keep",
            "26.2-keep",
            "26.3-keep");

    public static final String LZ4 = "1.21.1-lz4";

    private FixtureWorlds() {}

    public static Path committed(String name) {
        String root = System.getProperty("chunkpruner.fixtures");
        if (root == null) {
            throw new IllegalStateException(
                    "the chunkpruner.fixtures system property is not set (see core/build.gradle)");
        }
        return Path.of(root, "worlds", name, "world");
    }

    /**
     * The worlds of the parameterized tests: the generated ones when their folder is given, else the
     * committed ones. The {@code Core tests} job of CI covers the committed worlds, so the jobs that
     * generate a world do not test them again.
     */
    public static List<Fixture> selected() throws IOException {
        List<Fixture> result = new ArrayList<>();
        String generated = System.getProperty("chunkpruner.generatedWorlds");
        if (generated == null || generated.isBlank()) {
            Stream.concat(COMMITTED.stream(), KEEP.stream())
                    .forEach(name -> result.add(new Fixture(name, committed(name), true)));
            return result;
        }
        try (Stream<Path> folders = Files.list(Path.of(generated))) {
            for (Path folder : folders.sorted().toList()) {
                if (Files.isRegularFile(folder.resolve("world/level.dat"))) {
                    result.add(new Fixture("generated " + folder.getFileName(), folder.resolve("world"), false));
                }
            }
        }
        if (result.isEmpty()) {
            throw new IllegalStateException("no generated world with a level.dat in " + generated);
        }
        return result;
    }

    /** Copies a fixture world to {@code target}, which must be empty or not exist yet. */
    public static Path copy(Path world, Path target) throws IOException {
        try (Stream<Path> files = Files.walk(world)) {
            for (Path source : files.sorted().toList()) {
                Path destination = target.resolve(world.relativize(source).toString());
                if (Files.isDirectory(source)) {
                    Files.createDirectories(destination);
                } else {
                    Files.copy(source, destination, StandardCopyOption.COPY_ATTRIBUTES);
                }
            }
        }
        return target;
    }

    public record Fixture(String label, Path world, boolean committed) {
        @Override
        public String toString() {
            return label;
        }
    }
}
