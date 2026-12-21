package com.example.familysafety.realtime;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import com.example.familysafety.IntegrationTest;
import com.example.familysafety.device.PresenceSweeper;
import com.fasterxml.jackson.databind.JsonNode;
import java.time.Duration;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.BlockingQueue;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.LinkedBlockingQueue;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.web.socket.CloseStatus;
import org.springframework.web.socket.TextMessage;
import org.springframework.web.socket.WebSocketSession;
import org.springframework.web.socket.client.standard.StandardWebSocketClient;
import org.springframework.web.socket.handler.TextWebSocketHandler;

class LiveEventsIT extends IntegrationTest {

    @LocalServerPort
    int port;

    @Autowired
    PresenceSweeper sweeper;

    @Test
    void aSubscribedParentReceivesTheirDevicesEventsOnly() throws Exception {
        Parent parent = registerParent();
        UUID familyId = createFamily(parent);
        PairedDevice device = pairConfirmedDevice(parent, familyId);

        Parent other = registerParent();
        PairedDevice otherDevice = pairConfirmedDevice(other, createFamily(other));

        Socket ws = connect();
        ws.send(Map.of("type", "AUTH", "accessToken", parent.accessToken()));
        assertThat(ws.next().get("type").asText()).isEqualTo("AUTH_OK");
        ws.send(Map.of("type", "SUBSCRIBE", "familyId", familyId.toString()));
        assertThat(ws.next().get("type").asText()).isEqualTo("SUBSCRIBED");

        // Another family's activity first: it must never arrive.
        call(post("/api/v1/devices/" + otherDevice.deviceId() + "/heartbeat"), otherDevice.credential(), null,
                200);

        call(post("/api/v1/devices/" + device.deviceId() + "/heartbeat"), device.credential(), null, 200);
        JsonNode online = ws.next();
        assertThat(online.get("type").asText()).isEqualTo("DEVICE_ONLINE");
        assertThat(online.get("deviceId").asText()).isEqualTo(device.deviceId().toString());
        assertThat(online.get("familyId").asText()).isEqualTo(familyId.toString());
        assertThat(online.get("eventId").asText()).isNotBlank();

        call(post("/api/v1/devices/" + device.deviceId() + "/telemetry"), device.credential(),
                Map.of("batteryPercent", 33, "charging", false, "networkType", "CELLULAR"), 200);
        JsonNode battery = ws.next();
        assertThat(battery.get("type").asText()).isEqualTo("BATTERY_UPDATED");
        assertThat(battery.get("payload").get("batteryPercent").asInt()).isEqualTo(33);

        clock.advance(Duration.ofMinutes(5));
        sweeper.markSilentDevicesOffline();
        JsonNode offline = ws.next();
        assertThat(offline.get("type").asText()).isEqualTo("DEVICE_OFFLINE");
        assertThat(offline.get("deviceId").asText()).isEqualTo(device.deviceId().toString());

        call(post("/api/v1/devices/" + device.deviceId() + "/sharing").with(r -> {
            r.setMethod("PUT");
            return r;
        }), device.credential(), Map.of("capability", "DEVICE_STATUS", "paused", true), 200);
        JsonNode changed = ws.next();
        assertThat(changed.get("type").asText()).isEqualTo("DEVICE_STATUS_CHANGED");
        assertThat(changed.get("payload").get("reason").asText()).isEqualTo("SHARING_PAUSED");

        ws.send(Map.of("type", "PING"));
        assertThat(ws.next().get("type").asText()).isEqualTo("PONG"); // nothing from the other family queued
        ws.close();
    }

    @Test
    void subscribingToAnotherFamilyIsRefused() throws Exception {
        Parent parent = registerParent();
        Parent other = registerParent();
        UUID othersFamily = createFamily(other);

        Socket ws = connect();
        ws.send(Map.of("type", "AUTH", "accessToken", parent.accessToken()));
        ws.next();
        ws.send(Map.of("type", "SUBSCRIBE", "familyId", othersFamily.toString()));
        JsonNode error = ws.next();
        assertThat(error.get("type").asText()).isEqualTo("ERROR");
        assertThat(error.get("code").asText()).isEqualTo("NOT_FOUND");
        ws.close();
    }

    @Test
    void unauthenticatedSocketsAreClosed() throws Exception {
        Socket silent = connect();
        assertThat(silent.closed().get(5, TimeUnit.SECONDS).getCode()).isEqualTo(4401);

        Socket early = connect();
        early.send(Map.of("type", "SUBSCRIBE", "familyId", UUID.randomUUID().toString()));
        assertThat(early.closed().get(5, TimeUnit.SECONDS).getCode()).isEqualTo(4401);

        Socket forged = connect();
        forged.send(Map.of("type", "AUTH", "accessToken", "not-a-jwt"));
        assertThat(forged.closed().get(5, TimeUnit.SECONDS).getCode()).isEqualTo(4401);

        Parent parent = registerParent();
        PairedDevice device = pairConfirmedDevice(parent, createFamily(parent));
        Socket deviceCredential = connect();
        deviceCredential.send(Map.of("type", "AUTH", "accessToken", device.credential()));
        assertThat(deviceCredential.closed().get(5, TimeUnit.SECONDS).getCode()).isEqualTo(4401);
    }

    private Socket connect() throws Exception {
        Socket socket = new Socket();
        socket.session = new StandardWebSocketClient().execute(socket, "ws://localhost:" + port + "/ws")
                .get(5, TimeUnit.SECONDS);
        return socket;
    }

    private class Socket extends TextWebSocketHandler {
        final BlockingQueue<String> inbox = new LinkedBlockingQueue<>();
        final CompletableFuture<CloseStatus> closed = new CompletableFuture<>();
        WebSocketSession session;

        @Override
        protected void handleTextMessage(WebSocketSession s, TextMessage message) {
            inbox.add(message.getPayload());
        }

        @Override
        public void afterConnectionClosed(WebSocketSession s, CloseStatus status) {
            closed.complete(status);
        }

        void send(Map<String, Object> body) throws Exception {
            session.sendMessage(new TextMessage(json.writeValueAsString(body)));
        }

        JsonNode next() throws Exception {
            String message = inbox.poll(5, TimeUnit.SECONDS);
            assertThat(message).as("message within 5 s").isNotNull();
            return json.readTree(message);
        }

        CompletableFuture<CloseStatus> closed() {
            return closed;
        }

        void close() throws Exception {
            session.close();
        }
    }
}
