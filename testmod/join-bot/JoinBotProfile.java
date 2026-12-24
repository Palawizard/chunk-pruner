import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * Packet ids of one protocol version, by name: incoming ids, then outgoing ones ending in
 * {@code Out}. A packet that does not exist in that version has no entry.
 */
record JoinBotProfile(
        String minecraft,
        int protocol,
        boolean configurationPhase,
        boolean helloHasOptionalUuid,
        boolean particleStatusInClientInfo,
        boolean teleportIdFirst,
        boolean positionInTeleportAccept,
        Map<String, Integer> ids) {
    // 1.20.1 (protocol 763): ids are the registration order in ConnectionProtocol.
    private static final JoinBotProfile MC_1_20_1 = new JoinBotProfile(
            "1.20.1",
            763,
            false,
            true,
            false,
            false,
            false,
            Map.ofEntries(
                    Map.entry("loginDisconnect", 0),
                    Map.entry("loginSuccess", 2),
                    Map.entry("loginCompression", 3),
                    Map.entry("loginCustomQuery", 4),
                    Map.entry("loginCustomQueryAnswer", 2),
                    Map.entry("playDisconnect", 26),
                    Map.entry("playKeepAlive", 35),
                    Map.entry("playLogin", 40),
                    Map.entry("playPing", 50),
                    Map.entry("playPlayerPosition", 60),
                    Map.entry("playAcceptTeleportationOut", 0),
                    Map.entry("playClientInformationOut", 8),
                    Map.entry("playKeepAliveOut", 18),
                    Map.entry("playMovePlayerPosRotOut", 21),
                    Map.entry("playPongOut", 32)));

    // 1.20.2 (protocol 764) to 1.20.6 (766): ids are the registration order too, in ConnectionProtocol
    // up to 1.20.4 and in LoginProtocols, ConfigurationProtocols and GameProtocols from 1.20.5.
    private static final JoinBotProfile MC_1_20_2 = new JoinBotProfile(
            "1.20.2",
            764,
            true,
            false,
            false,
            false,
            false,
            Map.ofEntries(
                    Map.entry("loginDisconnect", 0),
                    Map.entry("loginSuccess", 2),
                    Map.entry("loginCompression", 3),
                    Map.entry("loginCustomQuery", 4),
                    Map.entry("loginAcknowledged", 3),
                    Map.entry("loginCustomQueryAnswer", 2),
                    Map.entry("cfgDisconnect", 1),
                    Map.entry("cfgFinish", 2),
                    Map.entry("cfgKeepAlive", 3),
                    Map.entry("cfgPing", 4),
                    Map.entry("cfgClientInformationOut", 0),
                    Map.entry("cfgFinishOut", 2),
                    Map.entry("cfgKeepAliveOut", 3),
                    Map.entry("cfgPongOut", 4),
                    Map.entry("playChunkBatchFinished", 12),
                    Map.entry("playDisconnect", 27),
                    Map.entry("playKeepAlive", 36),
                    Map.entry("playLogin", 41),
                    Map.entry("playPing", 51),
                    Map.entry("playPlayerPosition", 62),
                    Map.entry("playStartConfiguration", 101),
                    Map.entry("playAcceptTeleportationOut", 0),
                    Map.entry("playChunkBatchReceivedOut", 7),
                    Map.entry("playClientInformationOut", 9),
                    Map.entry("playConfigurationAcknowledgedOut", 11),
                    Map.entry("playKeepAliveOut", 20),
                    Map.entry("playMovePlayerPosRotOut", 23),
                    Map.entry("playPongOut", 35)));

    private static final JoinBotProfile MC_1_20_4 = MC_1_20_2.next(
            "1.20.4",
            765,
            Map.ofEntries(
                    Map.entry("playStartConfiguration", 103),
                    Map.entry("playKeepAliveOut", 21),
                    Map.entry("playMovePlayerPosRotOut", 24),
                    Map.entry("playPongOut", 36)));

    // 1.21.1 (protocol 767): ids from the server's generated packets.json report, as for every later version.
    private static final JoinBotProfile MC_1_21_1 = new JoinBotProfile(
            "1.21.1",
            767,
            true,
            false,
            false,
            false,
            false,
            Map.ofEntries(
                    Map.entry("loginDisconnect", 0),
                    Map.entry("loginSuccess", 2),
                    Map.entry("loginCompression", 3),
                    Map.entry("loginCustomQuery", 4),
                    Map.entry("loginCookieRequest", 5),
                    Map.entry("loginAcknowledged", 3),
                    Map.entry("loginCustomQueryAnswer", 2),
                    Map.entry("loginCookieResponse", 4),
                    Map.entry("cfgCookieRequest", 0),
                    Map.entry("cfgDisconnect", 2),
                    Map.entry("cfgFinish", 3),
                    Map.entry("cfgKeepAlive", 4),
                    Map.entry("cfgPing", 5),
                    Map.entry("cfgSelectKnownPacks", 14),
                    Map.entry("cfgClientInformationOut", 0),
                    Map.entry("cfgCookieResponseOut", 1),
                    Map.entry("cfgFinishOut", 3),
                    Map.entry("cfgKeepAliveOut", 4),
                    Map.entry("cfgPongOut", 5),
                    Map.entry("cfgSelectKnownPacksOut", 7),
                    Map.entry("playChunkBatchFinished", 12),
                    Map.entry("playDisconnect", 29),
                    Map.entry("playKeepAlive", 38),
                    Map.entry("playLogin", 43),
                    Map.entry("playPing", 53),
                    Map.entry("playPlayerPosition", 64),
                    Map.entry("playStartConfiguration", 105),
                    Map.entry("playAcceptTeleportationOut", 0),
                    Map.entry("playChunkBatchReceivedOut", 8),
                    Map.entry("playClientInformationOut", 10),
                    Map.entry("playConfigurationAcknowledgedOut", 12),
                    Map.entry("playKeepAliveOut", 24),
                    Map.entry("playMovePlayerPosRotOut", 27),
                    Map.entry("playPongOut", 39)));

    private static final JoinBotProfile MC_1_20_6 = MC_1_21_1.next("1.20.6", 766, Map.of());

    private static final JoinBotProfile MC_1_21_3 = MC_1_21_1
            .next(
                    "1.21.3",
                    768,
                    Map.ofEntries(
                            Map.entry("playKeepAlive", 39),
                            Map.entry("playLogin", 44),
                            Map.entry("playPing", 55),
                            Map.entry("playPlayerPosition", 66),
                            Map.entry("playStartConfiguration", 112),
                            Map.entry("playChunkBatchReceivedOut", 9),
                            Map.entry("playClientInformationOut", 12),
                            Map.entry("playClientTickEndOut", 11),
                            Map.entry("playConfigurationAcknowledgedOut", 14),
                            Map.entry("playKeepAliveOut", 26),
                            Map.entry("playMovePlayerPosRotOut", 29),
                            Map.entry("playPongOut", 41)))
            .withLayoutOf1_21_2();

    private static final JoinBotProfile MC_1_21_4 = MC_1_21_3.next(
            "1.21.4", 769, Map.ofEntries(Map.entry("playPlayerLoadedOut", 42), Map.entry("playPongOut", 43)));

    private static final JoinBotProfile MC_1_21_5 = MC_1_21_4.next(
            "1.21.5",
            770,
            Map.ofEntries(
                    Map.entry("playChunkBatchFinished", 11),
                    Map.entry("playDisconnect", 28),
                    Map.entry("playKeepAlive", 38),
                    Map.entry("playLogin", 43),
                    Map.entry("playPing", 54),
                    Map.entry("playPlayerPosition", 65),
                    Map.entry("playStartConfiguration", 111)));

    private static final JoinBotProfile MC_1_21_6 = MC_1_21_5.next(
            "1.21.6",
            771,
            Map.ofEntries(
                    Map.entry("playChunkBatchReceivedOut", 10),
                    Map.entry("playClientInformationOut", 13),
                    Map.entry("playClientTickEndOut", 12),
                    Map.entry("playConfigurationAcknowledgedOut", 15),
                    Map.entry("playKeepAliveOut", 27),
                    Map.entry("playMovePlayerPosRotOut", 30),
                    Map.entry("playPlayerLoadedOut", 43),
                    Map.entry("playPongOut", 44)));

    private static final JoinBotProfile MC_1_21_8 = MC_1_21_6.next("1.21.8", 772, Map.of());

    private static final JoinBotProfile MC_1_21_10 = MC_1_21_8.next(
            "1.21.10",
            773,
            Map.ofEntries(
                    Map.entry("cfgCodeOfConduct", 19),
                    Map.entry("cfgAcceptCodeOfConductOut", 9),
                    Map.entry("playDisconnect", 32),
                    Map.entry("playKeepAlive", 43),
                    Map.entry("playLogin", 48),
                    Map.entry("playPing", 59),
                    Map.entry("playPlayerPosition", 70),
                    Map.entry("playStartConfiguration", 116)));

    private static final JoinBotProfile MC_1_21_11 = new JoinBotProfile(
            "1.21.11",
            774,
            true,
            false,
            true,
            true,
            false,
            Map.ofEntries(
                    Map.entry("loginDisconnect", 0),
                    Map.entry("loginSuccess", 2),
                    Map.entry("loginCompression", 3),
                    Map.entry("loginCustomQuery", 4),
                    Map.entry("loginCookieRequest", 5),
                    Map.entry("loginAcknowledged", 3),
                    Map.entry("loginCustomQueryAnswer", 2),
                    Map.entry("loginCookieResponse", 4),
                    Map.entry("cfgCookieRequest", 0),
                    Map.entry("cfgDisconnect", 2),
                    Map.entry("cfgFinish", 3),
                    Map.entry("cfgKeepAlive", 4),
                    Map.entry("cfgPing", 5),
                    Map.entry("cfgSelectKnownPacks", 14),
                    Map.entry("cfgCodeOfConduct", 19),
                    Map.entry("cfgClientInformationOut", 0),
                    Map.entry("cfgCookieResponseOut", 1),
                    Map.entry("cfgFinishOut", 3),
                    Map.entry("cfgKeepAliveOut", 4),
                    Map.entry("cfgPongOut", 5),
                    Map.entry("cfgSelectKnownPacksOut", 7),
                    Map.entry("cfgAcceptCodeOfConductOut", 9),
                    Map.entry("playChunkBatchFinished", 11),
                    Map.entry("playDisconnect", 32),
                    Map.entry("playKeepAlive", 43),
                    Map.entry("playLogin", 48),
                    Map.entry("playPing", 59),
                    Map.entry("playPlayerPosition", 70),
                    Map.entry("playStartConfiguration", 116),
                    Map.entry("playAcceptTeleportationOut", 0),
                    Map.entry("playChunkBatchReceivedOut", 10),
                    Map.entry("playClientInformationOut", 13),
                    Map.entry("playClientTickEndOut", 12),
                    Map.entry("playConfigurationAcknowledgedOut", 15),
                    Map.entry("playKeepAliveOut", 27),
                    Map.entry("playMovePlayerPosRotOut", 30),
                    Map.entry("playPlayerLoadedOut", 43),
                    Map.entry("playPongOut", 44)));

    private static final JoinBotProfile MC_26_1 = new JoinBotProfile(
            "26.1",
            775,
            true,
            false,
            true,
            true,
            false,
            Map.ofEntries(
                    Map.entry("loginDisconnect", 0),
                    Map.entry("loginSuccess", 2),
                    Map.entry("loginCompression", 3),
                    Map.entry("loginCustomQuery", 4),
                    Map.entry("loginCookieRequest", 5),
                    Map.entry("loginAcknowledged", 3),
                    Map.entry("loginCustomQueryAnswer", 2),
                    Map.entry("loginCookieResponse", 4),
                    Map.entry("cfgCookieRequest", 0),
                    Map.entry("cfgDisconnect", 2),
                    Map.entry("cfgFinish", 3),
                    Map.entry("cfgKeepAlive", 4),
                    Map.entry("cfgPing", 5),
                    Map.entry("cfgSelectKnownPacks", 14),
                    Map.entry("cfgCodeOfConduct", 19),
                    Map.entry("cfgClientInformationOut", 0),
                    Map.entry("cfgCookieResponseOut", 1),
                    Map.entry("cfgFinishOut", 3),
                    Map.entry("cfgKeepAliveOut", 4),
                    Map.entry("cfgPongOut", 5),
                    Map.entry("cfgSelectKnownPacksOut", 7),
                    Map.entry("cfgAcceptCodeOfConductOut", 9),
                    Map.entry("playChunkBatchFinished", 11),
                    Map.entry("playDisconnect", 32),
                    Map.entry("playKeepAlive", 44),
                    Map.entry("playLogin", 49),
                    Map.entry("playPing", 61),
                    Map.entry("playPlayerPosition", 72),
                    Map.entry("playStartConfiguration", 118),
                    Map.entry("playAcceptTeleportationOut", 0),
                    Map.entry("playChunkBatchReceivedOut", 11),
                    Map.entry("playClientInformationOut", 14),
                    Map.entry("playClientTickEndOut", 13),
                    Map.entry("playConfigurationAcknowledgedOut", 16),
                    Map.entry("playKeepAliveOut", 28),
                    Map.entry("playMovePlayerPosRotOut", 31),
                    Map.entry("playPlayerLoadedOut", 44),
                    Map.entry("playPongOut", 45)));

    private static final JoinBotProfile MC_26_2 = new JoinBotProfile(
            "26.2",
            776,
            true,
            false,
            true,
            true,
            false,
            Map.ofEntries(
                    Map.entry("loginDisconnect", 0),
                    Map.entry("loginSuccess", 2),
                    Map.entry("loginCompression", 3),
                    Map.entry("loginCustomQuery", 4),
                    Map.entry("loginCookieRequest", 5),
                    Map.entry("loginAcknowledged", 3),
                    Map.entry("loginCustomQueryAnswer", 2),
                    Map.entry("loginCookieResponse", 4),
                    Map.entry("cfgCookieRequest", 0),
                    Map.entry("cfgDisconnect", 2),
                    Map.entry("cfgFinish", 3),
                    Map.entry("cfgKeepAlive", 4),
                    Map.entry("cfgPing", 5),
                    Map.entry("cfgSelectKnownPacks", 14),
                    Map.entry("cfgCodeOfConduct", 19),
                    Map.entry("cfgClientInformationOut", 0),
                    Map.entry("cfgCookieResponseOut", 1),
                    Map.entry("cfgFinishOut", 3),
                    Map.entry("cfgKeepAliveOut", 4),
                    Map.entry("cfgPongOut", 5),
                    Map.entry("cfgSelectKnownPacksOut", 7),
                    Map.entry("cfgAcceptCodeOfConductOut", 9),
                    Map.entry("playChunkBatchFinished", 11),
                    Map.entry("playDisconnect", 32),
                    Map.entry("playKeepAlive", 44),
                    Map.entry("playLogin", 49),
                    Map.entry("playPing", 61),
                    Map.entry("playPlayerPosition", 72),
                    Map.entry("playStartConfiguration", 118),
                    Map.entry("playAcceptTeleportationOut", 0),
                    Map.entry("playChunkBatchReceivedOut", 11),
                    Map.entry("playClientInformationOut", 14),
                    Map.entry("playClientTickEndOut", 13),
                    Map.entry("playConfigurationAcknowledgedOut", 16),
                    Map.entry("playKeepAliveOut", 28),
                    Map.entry("playMovePlayerPosRotOut", 31),
                    Map.entry("playPlayerLoadedOut", 44),
                    Map.entry("playPongOut", 45)));

    private static final JoinBotProfile MC_26_3 = new JoinBotProfile(
            "26.3",
            777,
            true,
            false,
            true,
            true,
            true,
            Map.ofEntries(
                    Map.entry("loginDisconnect", 0),
                    Map.entry("loginSuccess", 2),
                    Map.entry("loginCompression", 3),
                    Map.entry("loginCustomQuery", 4),
                    Map.entry("loginCookieRequest", 5),
                    Map.entry("loginAcknowledged", 3),
                    Map.entry("loginCustomQueryAnswer", 2),
                    Map.entry("loginCookieResponse", 4),
                    Map.entry("cfgCookieRequest", 0),
                    Map.entry("cfgDisconnect", 2),
                    Map.entry("cfgFinish", 3),
                    Map.entry("cfgKeepAlive", 4),
                    Map.entry("cfgPing", 5),
                    Map.entry("cfgSelectKnownPacks", 15),
                    Map.entry("cfgCodeOfConduct", 20),
                    Map.entry("cfgClientInformationOut", 0),
                    Map.entry("cfgCookieResponseOut", 1),
                    Map.entry("cfgFinishOut", 3),
                    Map.entry("cfgKeepAliveOut", 4),
                    Map.entry("cfgPongOut", 5),
                    Map.entry("cfgSelectKnownPacksOut", 7),
                    Map.entry("cfgAcceptCodeOfConductOut", 9),
                    Map.entry("playChunkBatchFinished", 11),
                    Map.entry("playDisconnect", 32),
                    Map.entry("playKeepAlive", 45),
                    Map.entry("playLogin", 50),
                    Map.entry("playPing", 62),
                    Map.entry("playPlayerPosition", 73),
                    Map.entry("playStartConfiguration", 120),
                    Map.entry("playAcceptTeleportationOut", 0),
                    Map.entry("playChunkBatchReceivedOut", 11),
                    Map.entry("playClientInformationOut", 14),
                    Map.entry("playClientTickEndOut", 13),
                    Map.entry("playConfigurationAcknowledgedOut", 16),
                    Map.entry("playKeepAliveOut", 28),
                    Map.entry("playMovePlayerPosRotOut", 31),
                    Map.entry("playPlayerLoadedOut", 44),
                    Map.entry("playPongOut", 45)));

    static final List<JoinBotProfile> ALL = List.of(
            MC_1_20_1,
            MC_1_20_2,
            MC_1_20_4,
            MC_1_20_6,
            MC_1_21_1,
            MC_1_21_3,
            MC_1_21_4,
            MC_1_21_5,
            MC_1_21_6,
            MC_1_21_8,
            MC_1_21_10,
            MC_1_21_11,
            MC_26_1,
            MC_26_2,
            MC_26_3);

    /** The next protocol, with the ids that change and the same packet layouts. */
    private JoinBotProfile next(String nextMinecraft, int nextProtocol, Map<String, Integer> changedIds) {
        Map<String, Integer> nextIds = new HashMap<>(ids);
        nextIds.putAll(changedIds);
        return new JoinBotProfile(
                nextMinecraft,
                nextProtocol,
                configurationPhase,
                helloHasOptionalUuid,
                particleStatusInClientInfo,
                teleportIdFirst,
                positionInTeleportAccept,
                Map.copyOf(nextIds));
    }

    /** 1.21.2 adds the particle status to the client information and starts a teleport with its id. */
    private JoinBotProfile withLayoutOf1_21_2() {
        return new JoinBotProfile(
                minecraft,
                protocol,
                configurationPhase,
                helloHasOptionalUuid,
                true,
                true,
                positionInTeleportAccept,
                ids);
    }

    /** Text components are JSON strings before 1.20.3 and network NBT from 1.20.3. */
    boolean componentsAreNbt() {
        return protocol >= 765;
    }

    int id(String packet) {
        return ids.getOrDefault(packet, -1);
    }
}
