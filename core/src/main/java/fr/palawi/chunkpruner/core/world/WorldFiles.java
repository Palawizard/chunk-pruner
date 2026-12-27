package fr.palawi.chunkpruner.core.world;

import java.nio.file.Files;
import java.nio.file.LinkOption;
import java.nio.file.Path;

/** Tells a world file that does not exist from one that cannot be reached. */
public final class WorldFiles {
    private WorldFiles() {}

    /**
     * True only when nothing has this path. A folder without access rights, a broken link or a path
     * of the wrong type is not absent: reading it must fail, so that the chunks it would protect are
     * kept instead of being taken as unprotected.
     */
    public static boolean isAbsent(Path path) {
        return Files.notExists(path, LinkOption.NOFOLLOW_LINKS);
    }
}
