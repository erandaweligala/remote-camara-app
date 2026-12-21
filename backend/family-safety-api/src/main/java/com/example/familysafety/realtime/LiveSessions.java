package com.example.familysafety.realtime;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.io.IOException;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.ConcurrentHashMap;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;
import org.springframework.web.socket.TextMessage;
import org.springframework.web.socket.WebSocketSession;

/** This instance's sockets, indexed by the family they follow. Only authorised subscriptions are ever added. */
@Component
public class LiveSessions {

    private static final Logger log = LoggerFactory.getLogger(LiveSessions.class);

    private final Map<UUID, Set<WebSocketSession>> byFamily = new ConcurrentHashMap<>();
    private final ObjectMapper json;

    public LiveSessions(ObjectMapper json) {
        this.json = json;
    }

    void subscribe(UUID familyId, WebSocketSession session) {
        byFamily.computeIfAbsent(familyId, k -> ConcurrentHashMap.newKeySet()).add(session);
    }

    void unsubscribe(UUID familyId, WebSocketSession session) {
        byFamily.computeIfPresent(familyId, (k, set) -> {
            set.remove(session);
            return set.isEmpty() ? null : set;
        });
    }

    void removeEverywhere(WebSocketSession session) {
        for (UUID familyId : Set.copyOf(byFamily.keySet())) {
            unsubscribe(familyId, session);
        }
    }

    public void deliver(FamilyEvent event) {
        Set<WebSocketSession> targets = byFamily.get(event.familyId());
        if (targets == null || targets.isEmpty()) {
            return;
        }
        TextMessage message;
        try {
            message = new TextMessage(json.writeValueAsString(event));
        } catch (JsonProcessingException e) {
            throw new IllegalStateException(e);
        }
        for (WebSocketSession session : targets) {
            try {
                if (session.isOpen()) {
                    session.sendMessage(message);
                }
            } catch (IOException | RuntimeException e) {
                log.debug("Dropping event for a closing socket");
            }
        }
    }
}
