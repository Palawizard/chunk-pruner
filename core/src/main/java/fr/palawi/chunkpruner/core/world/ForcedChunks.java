package fr.palawi.chunkpruner.core.world;

import fr.palawi.chunkpruner.core.nbt.NbtFieldReader;
import java.io.IOException;
import java.io.InputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.zip.GZIPInputStream;

/**
 * The force-loaded chunks of one dimension (K3), read from its saved data. Checked in the
 * decompiled sources and in files the game wrote:
 *
 * <ul>
 *   <li>1.20.1 to 1.21.1, in {@code <dimension>/data/chunks.dat}, written by
 *       {@code ForcedChunksSavedData}: the chunks of {@code /forceload} in the long array
 *       {@code data.Forced}. Forge and NeoForge add the chunks forced by mods in
 *       {@code data.ForgeForced} and {@code data.ModForced}: lists of owners, each with a list
 *       {@code ModForced} of entries holding a {@code Chunk} long.
 *   <li>1.21.8 to 26.3, written by {@code TicketStorage}: every saved ticket in
 *       {@code data.tickets}, with a {@code chunk_pos} int array of two and a {@code type} such as
 *       {@code minecraft:forced}. NeoForge adds {@code data.neo_ticket_data}
 *       ({@code ForcedChunkManager.OwnedChunks}): a list of controllers, each with
 *       {@code block_chunks} and {@code entity_chunks}, whose {@code tickets} hold the chunks in the
 *       long lists {@code normal} and {@code natural_spawning}. The file is still
 *       {@code data/chunks.dat} up to 1.21.11, and {@code data/minecraft/chunk_tickets.dat} from data
 *       version 4772 (26.1.2 to 26.3).
 * </ul>
 *
 * <p>The folder layout gives the file, and the keys in it give the content: the game converts an
 * older {@code chunks.dat} only when it saves it again, so the data version does not tell which of
 * the two it holds.
 *
 * <p>Chunk positions are packed as in {@code ChunkPos.pack}: x in the low 32 bits, z in the high
 * ones. When the file cannot be read, or holds data this version does not know, the forced chunks
 * are unknown and every chunk of the dimension counts as forced.
 */
public final class ForcedChunks {
    private static final String DATA = "data";
    private static final Set<String> KNOWN_KEYS =
            Set.of("Forced", "ForgeForced", "ModForced", "tickets", "neo_ticket_data");
    private static final Set<String> CONTROLLER_KEYS = Set.of("controller", "block_chunks", "entity_chunks");
    private static final Set<String> TICKET_ENTRY_KEYS = Set.of("position", "uuid", "tickets");
    private static final Set<String> TICKET_SETS = Set.of("normal", "natural_spawning");

    private final Set<Long> chunks;
    private final String unknownReason;

    private ForcedChunks(Set<Long> chunks, String unknownReason) {
        this.chunks = chunks;
        this.unknownReason = unknownReason;
    }

    public static ForcedChunks none() {
        return new ForcedChunks(Set.of(), null);
    }

    public static Path file(Path dimensionFolder, WorldLayout layout) {
        Path data = dimensionFolder.resolve("data");
        return layout == WorldLayout.LEGACY
                ? data.resolve("chunks.dat")
                : data.resolve("minecraft").resolve("chunk_tickets.dat");
    }

    public static ForcedChunks read(Path dimensionFolder, WorldLayout layout) {
        Path file = file(dimensionFolder, layout);
        if (WorldFiles.isAbsent(file)) {
            return none();
        }
        Object data;
        try (InputStream in = new GZIPInputStream(Files.newInputStream(file))) {
            data = NbtFieldReader.read(in, Set.of(DATA)).get(DATA);
            in.transferTo(java.io.OutputStream.nullOutputStream());
        } catch (IOException | RuntimeException e) {
            return unknown(file.getFileName() + " cannot be read: " + e);
        }
        if (!(data instanceof Map<?, ?> map)) {
            return unknown(file.getFileName() + " has no data compound");
        }
        Set<Long> found = new HashSet<>();
        for (Object key : map.keySet()) {
            if (!KNOWN_KEYS.contains(key)) {
                return unknown(file.getFileName() + " has data this version does not read (" + key + ")");
            }
        }
        for (Map.Entry<?, ?> entry : map.entrySet()) {
            boolean read = switch ((String) entry.getKey()) {
                case "Forced" -> addLongs(entry.getValue(), found);
                case "ForgeForced", "ModForced" -> collectOwnedChunks(entry.getValue(), found);
                case "tickets" -> collectTickets(entry.getValue(), found);
                default -> collectTicketSets(entry.getValue(), found);
            };
            if (!read) {
                return unknown(file.getFileName() + " has " + entry.getKey() + " data this version does not read");
            }
        }
        return new ForcedChunks(Set.copyOf(found), null);
    }

    /** The {@code chunk_pos} of every ticket; false on any other shape. */
    private static boolean collectTickets(Object value, Set<Long> found) {
        if (!(value instanceof List<?> tickets)) {
            return false;
        }
        for (Object ticket : tickets) {
            if (!(ticket instanceof Map<?, ?> t) || !(t.get("chunk_pos") instanceof int[] pos) || pos.length != 2) {
                return false;
            }
            found.add(pack(pos[0], pos[1]));
        }
        return true;
    }

    /** The {@code Chunk} of every {@code ModForced} entry of every owner; false on any other shape. */
    private static boolean collectOwnedChunks(Object value, Set<Long> found) {
        if (!(value instanceof List<?> owners)) {
            return false;
        }
        for (Object owner : owners) {
            if (!(owner instanceof Map<?, ?> owned) || !(owned.get("ModForced") instanceof List<?> entries)) {
                return false;
            }
            for (Object entry : entries) {
                if (!(entry instanceof Map<?, ?> e) || !(e.get("Chunk") instanceof Long chunk)) {
                    return false;
                }
                found.add(chunk);
            }
        }
        return true;
    }

    /**
     * The chunks of every {@code normal} and {@code natural_spawning} list; false on any other shape.
     * NeoForge leaves out an empty list, so a missing one is read as empty.
     */
    private static boolean collectTicketSets(Object value, Set<Long> found) {
        if (!(value instanceof List<?> controllers)) {
            return false;
        }
        for (Object controller : controllers) {
            if (!(controller instanceof Map<?, ?> owned) || !CONTROLLER_KEYS.containsAll(owned.keySet())) {
                return false;
            }
            for (String kind : List.of("block_chunks", "entity_chunks")) {
                Object entries = owned.get(kind);
                if (entries == null) {
                    continue;
                }
                if (!(entries instanceof List<?> list)) {
                    return false;
                }
                for (Object entry : list) {
                    if (!(entry instanceof Map<?, ?> e)
                            || !TICKET_ENTRY_KEYS.containsAll(e.keySet())
                            || !(e.get("tickets") instanceof Map<?, ?> tickets)
                            || !TICKET_SETS.containsAll(tickets.keySet())) {
                        return false;
                    }
                    for (String set : TICKET_SETS) {
                        if (!addLongs(tickets.get(set), found)) {
                            return false;
                        }
                    }
                }
            }
        }
        return true;
    }

    private static boolean addLongs(Object value, Set<Long> found) {
        if (value == null) {
            return true;
        }
        if (value instanceof long[] longs) {
            for (long chunk : longs) {
                found.add(chunk);
            }
            return true;
        }
        if (value instanceof List<?> list) {
            for (Object item : list) {
                if (!(item instanceof Long chunk)) {
                    return false;
                }
                found.add(chunk);
            }
            return true;
        }
        return false;
    }

    private static ForcedChunks unknown(String reason) {
        return new ForcedChunks(Set.of(), reason);
    }

    public static long pack(int chunkX, int chunkZ) {
        return chunkX & 0xFFFFFFFFL | (chunkZ & 0xFFFFFFFFL) << 32;
    }

    /** Null when the forced chunks are known; otherwise why every chunk counts as forced. */
    public String unknownReason() {
        return unknownReason;
    }

    public boolean isForced(int chunkX, int chunkZ) {
        return unknownReason != null || chunks.contains(pack(chunkX, chunkZ));
    }

    public int size() {
        return chunks.size();
    }
}
