package com.example.familysafety.realtime;

import com.example.familysafety.common.error.ApiException;
import com.example.familysafety.common.security.TokenService;
import com.example.familysafety.family.FamilyAccess;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import jakarta.annotation.PreDestroy;
import java.io.IOException;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.Executors;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.ScheduledFuture;
import java.util.concurrent.TimeUnit;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.security.oauth2.jwt.JwtDecoder;
import org.springframework.security.oauth2.jwt.JwtException;
import org.springframework.stereotype.Component;
import org.springframework.web.socket.CloseStatus;
import org.springframework.web.socket.TextMessage;
import org.springframework.web.socket.WebSocketSession;
import org.springframework.web.socket.handler.ConcurrentWebSocketSessionDecorator;
import org.springframework.web.socket.handler.TextWebSocketHandler;

/**
 * Parent live-update socket ({@code /ws}). Protocol, all JSON text frames:
 * <pre>
 * → {"type":"AUTH","accessToken":"…"}          first message, within auth-timeout; repeat before expiry to extend
 * ← {"type":"AUTH_OK","expiresAt":"…"}
 * → {"type":"SUBSCRIBE","familyId":"…"}         guardian membership is checked for every subscription
 * ← {"type":"SUBSCRIBED","familyId":"…"}  or  {"type":"ERROR","code":"NOT_FOUND",…}
 * → {"type":"UNSUBSCRIBE","familyId":"…"}  → {"type":"PING"} ← {"type":"PONG"}
 * ← event envelopes: {"eventId","type":"DEVICE_ONLINE",…,"familyId","deviceId","payload"}
 * </pre>
 * The socket is closed with 4401 when the access token expires without a fresh AUTH, and 4400 on protocol errors.
 */
@Component
public class LiveEventsHandler extends TextWebSocketHandler {

    static final CloseStatus UNAUTHORIZED = new CloseStatus(4401, "Unauthorized");
    static final CloseStatus BAD_MESSAGE = new CloseStatus(4400, "Bad message");

    private static final String USER = "fs.userId";
    private static final String FAMILIES = "fs.families";
    private static final String EXPIRY_TASK = "fs.expiryTask";

    private final JwtDecoder jwtDecoder;
    private final FamilyAccess access;
    private final LiveSessions sessions;
    private final RealtimeProperties props;
    private final ObjectMapper json;
    private final Clock clock;
    private final Map<String, WebSocketSession> open = new ConcurrentHashMap<>();
    private final ScheduledExecutorService timers = Executors.newSingleThreadScheduledExecutor(r -> {
        Thread t = new Thread(r, "ws-timers");
        t.setDaemon(true);
        return t;
    });

    public LiveEventsHandler(JwtDecoder jwtDecoder, FamilyAccess access, LiveSessions sessions,
                             RealtimeProperties props, ObjectMapper json, Clock clock) {
        this.jwtDecoder = jwtDecoder;
        this.access = access;
        this.sessions = sessions;
        this.props = props;
        this.json = json;
        this.clock = clock;
    }

    @PreDestroy
    void shutdown() {
        timers.shutdownNow();
    }

    @Override
    public void afterConnectionEstablished(WebSocketSession raw) {
        WebSocketSession session = new ConcurrentWebSocketSessionDecorator(raw, 5_000, 64 * 1024);
        open.put(raw.getId(), session);
        session.getAttributes().put(FAMILIES, ConcurrentHashMap.<UUID>newKeySet());
        schedule(session, props.authTimeout(), () -> {
            if (!session.getAttributes().containsKey(USER)) {
                close(session, UNAUTHORIZED);
            }
        });
    }

    @Override
    protected void handleTextMessage(WebSocketSession raw, TextMessage message) throws IOException {
        WebSocketSession session = open.getOrDefault(raw.getId(), raw);
        JsonNode msg;
        try {
            msg = json.readTree(message.getPayload());
        } catch (IOException e) {
            close(session, BAD_MESSAGE);
            return;
        }
        String type = msg.path("type").asText("");
        if (type.equals("AUTH")) {
            authenticate(session, msg.path("accessToken").asText(""));
            return;
        }
        UUID userId = (UUID) session.getAttributes().get(USER);
        if (userId == null) {
            close(session, UNAUTHORIZED);
            return;
        }
        switch (type) {
            case "SUBSCRIBE" -> subscribe(session, userId, msg.path("familyId").asText(""));
            case "UNSUBSCRIBE" -> unsubscribe(session, msg.path("familyId").asText(""));
            case "PING" -> send(session, Map.of("type", "PONG"));
            default -> close(session, BAD_MESSAGE);
        }
    }

    @Override
    public void afterConnectionClosed(WebSocketSession raw, CloseStatus status) {
        WebSocketSession session = open.remove(raw.getId());
        if (session != null) {
            sessions.removeEverywhere(session);
            cancelExpiry(session);
        }
    }

    private void authenticate(WebSocketSession session, String token) throws IOException {
        Jwt jwt;
        try {
            jwt = jwtDecoder.decode(token);
        } catch (JwtException e) {
            close(session, UNAUTHORIZED);
            return;
        }
        if (!TokenService.PARENT_SCOPE.equals(jwt.getClaimAsString("scope")) || jwt.getExpiresAt() == null) {
            close(session, UNAUTHORIZED);
            return;
        }
        UUID userId = UUID.fromString(jwt.getSubject());
        UUID previous = (UUID) session.getAttributes().get(USER);
        if (previous != null && !previous.equals(userId)) {
            close(session, UNAUTHORIZED); // a socket belongs to one parent for its whole life
            return;
        }
        session.getAttributes().put(USER, userId);
        // Re-check every subscription on refresh so a parent removed from a family stops receiving its events.
        for (UUID familyId : families(session)) {
            if (!isGuardian(familyId, userId)) {
                unsubscribe(session, familyId.toString());
            }
        }
        cancelExpiry(session);
        Instant expiresAt = jwt.getExpiresAt();
        session.getAttributes().put(EXPIRY_TASK, schedule(session,
                Duration.between(clock.instant(), expiresAt), () -> close(session, UNAUTHORIZED)));
        send(session, Map.of("type", "AUTH_OK", "expiresAt", expiresAt.toString()));
    }

    private void subscribe(WebSocketSession session, UUID userId, String rawFamilyId) throws IOException {
        UUID familyId = parse(rawFamilyId);
        if (familyId == null || !isGuardian(familyId, userId)) {
            // Same answer for "no such family" and "not yours", as in the REST API.
            send(session, error("NOT_FOUND", "Family not found", rawFamilyId));
            return;
        }
        Set<UUID> families = families(session);
        if (!families.contains(familyId) && families.size() >= props.maxSubscriptions()) {
            send(session, error("TOO_MANY_SUBSCRIPTIONS", "Too many subscriptions", rawFamilyId));
            return;
        }
        families.add(familyId);
        sessions.subscribe(familyId, session);
        send(session, Map.of("type", "SUBSCRIBED", "familyId", familyId.toString()));
    }

    private void unsubscribe(WebSocketSession session, String rawFamilyId) {
        UUID familyId = parse(rawFamilyId);
        if (familyId != null) {
            families(session).remove(familyId);
            sessions.unsubscribe(familyId, session);
        }
    }

    private boolean isGuardian(UUID familyId, UUID userId) {
        try {
            access.requireGuardian(familyId, userId);
            return true;
        } catch (ApiException e) {
            return false;
        }
    }

    @SuppressWarnings("unchecked")
    private static Set<UUID> families(WebSocketSession session) {
        return (Set<UUID>) session.getAttributes().get(FAMILIES);
    }

    private static UUID parse(String value) {
        try {
            return UUID.fromString(value);
        } catch (IllegalArgumentException e) {
            return null;
        }
    }

    private static Map<String, Object> error(String code, String message, String familyId) {
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("type", "ERROR");
        body.put("code", code);
        body.put("message", message);
        body.put("familyId", familyId);
        return body;
    }

    private void send(WebSocketSession session, Map<String, Object> body) throws IOException {
        if (session.isOpen()) {
            session.sendMessage(new TextMessage(json.writeValueAsString(body)));
        }
    }

    private ScheduledFuture<?> schedule(WebSocketSession session, Duration delay, Runnable task) {
        long millis = Math.max(0, delay.toMillis());
        return timers.schedule(() -> {
            if (session.isOpen()) {
                task.run();
            }
        }, millis, TimeUnit.MILLISECONDS);
    }

    private static void cancelExpiry(WebSocketSession session) {
        Object task = session.getAttributes().remove(EXPIRY_TASK);
        if (task instanceof ScheduledFuture<?> f) {
            f.cancel(false);
        }
    }

    private void close(WebSocketSession session, CloseStatus status) {
        try {
            session.close(status);
        } catch (IOException ignored) {
            // already closing
        }
    }
}
