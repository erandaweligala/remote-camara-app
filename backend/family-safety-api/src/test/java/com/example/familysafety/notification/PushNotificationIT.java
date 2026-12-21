package com.example.familysafety.notification;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;

import com.example.familysafety.IntegrationTest;
import com.example.familysafety.device.PresenceSweeper;
import com.example.familysafety.support.CapturingPushSender.Sent;
import com.fasterxml.jackson.databind.JsonNode;
import java.time.Duration;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.scheduling.concurrent.ThreadPoolTaskExecutor;

class PushNotificationIT extends IntegrationTest {

    @Autowired
    ThreadPoolTaskExecutor pushExecutor;

    @Autowired
    PresenceSweeper sweeper;

    @Autowired
    JdbcTemplate jdbc;

    Parent parent;
    UUID familyId;
    PairedDevice device;
    String token;

    @BeforeEach
    void setUp() throws Exception {
        parent = registerParent();
        familyId = createFamily(parent);
        device = pairConfirmedDevice(parent, familyId);
        token = "fcm-token-" + UUID.randomUUID();
        register(parent, token);
    }

    @Test
    void registrationIsIdempotentAndTheTokenIsStoredEncrypted() throws Exception {
        register(parent, token);
        JsonNode status = call(get("/api/v1/me/push"), parent.accessToken(), null, 200);
        assertThat(status.get("available").asBoolean()).isTrue();
        assertThat(status.get("registeredInstallations").asInt()).isEqualTo(1);

        String stored = jdbc.queryForObject("SELECT token_enc FROM push_tokens WHERE user_id = ?", String.class,
                parent.userId());
        assertThat(stored).startsWith("v1:").doesNotContain(token);
    }

    @Test
    void theParentIsToldWhenTheChildPausesSharingOrUnlinksThePhone() throws Exception {
        pause();
        Sent paused = awaitOne(token);
        assertThat(paused.message().title()).isEqualTo("Family Safety");
        assertThat(paused.message().body()).isEqualTo("Sam's phone paused sharing its status.");
        assertThat(paused.message().data()).containsEntry("deviceId", device.deviceId().toString())
                .containsEntry("type", "DEVICE_STATUS_CHANGED");

        call(del("/api/v1/devices/" + device.deviceId()), device.credential(), null, 204);
        awaitIdle();
        assertThat(push.to(token)).hasSize(2);
        assertThat(push.to(token).get(1).message().body()).contains("was unlinked from your family on the phone");
    }

    @Test
    void whatTheParentDidThemselvesIsNotNotified() throws Exception {
        call(del("/api/v1/devices/" + device.deviceId()), parent.accessToken(), null, 204);
        awaitIdle();
        assertThat(push.to(token)).isEmpty();
    }

    @Test
    void aMissedBackgroundCheckInIsNotifiedButAClosedForegroundAppIsNot() throws Exception {
        PairedDevice foregroundOnly = pairConfirmedDevice(parent, familyId);
        call(post("/api/v1/devices/" + foregroundOnly.deviceId() + "/heartbeat"), foregroundOnly.credential(),
                null, 200);
        call(put("/api/v1/devices/" + device.deviceId() + "/background-reporting"), device.credential(),
                Map.of("enabled", true), 200);
        call(post("/api/v1/devices/" + device.deviceId() + "/heartbeat"), device.credential(), null, 200);

        clock.advance(Duration.ofMinutes(10));
        sweeper.markSilentDevicesOffline(); // the foreground-only phone goes offline: no notification
        awaitIdle();
        assertThat(push.to(token)).isEmpty();

        clock.advance(Duration.ofMinutes(40));
        sweeper.markSilentDevicesOffline();
        Sent missed = awaitOne(token);
        assertThat(missed.message().body()).isEqualTo("Sam's phone hasn't checked in for a while.");
        assertThat(missed.message().data()).containsEntry("deviceId", device.deviceId().toString());
    }

    @Test
    void otherFamiliesAreNeverNotified() throws Exception {
        Parent stranger = registerParent();
        String strangerToken = "fcm-stranger-" + UUID.randomUUID();
        register(stranger, strangerToken);
        pause();
        awaitOne(token);
        assertThat(push.to(strangerToken)).isEmpty();
    }

    @Test
    void invalidTokensAreRemovedAndUnregisteredOnesGetNothing() throws Exception {
        push.invalid.add(token);
        pause();
        awaitIdle();
        assertThat(jdbc.queryForObject("SELECT count(*) FROM push_tokens WHERE user_id = ?", Long.class,
                parent.userId())).isZero();

        push.invalid.clear();
        String second = "fcm-second-" + UUID.randomUUID();
        register(parent, second);
        call(post("/api/v1/me/push-tokens/unregister"), parent.accessToken(), Map.of("token", second), 204);
        call(put("/api/v1/devices/" + device.deviceId() + "/sharing"), device.credential(),
                Map.of("capability", "DEVICE_STATUS", "paused", false), 200);
        pause();
        awaitIdle();
        assertThat(push.to(second)).isEmpty();
    }

    @Test
    void registrationIsValidated() throws Exception {
        call(put("/api/v1/me/push-tokens"), parent.accessToken(), Map.of("token", "x", "platform", "WINDOWS"), 400);
        call(put("/api/v1/me/push-tokens"), device.credential(), Map.of("token", "x", "platform", "ANDROID"), 403);
    }

    private void register(Parent p, String t) throws Exception {
        call(put("/api/v1/me/push-tokens"), p.accessToken(), Map.of("token", t, "platform", "ANDROID"), 204);
    }

    private void pause() throws Exception {
        call(put("/api/v1/devices/" + device.deviceId() + "/sharing"), device.credential(),
                Map.of("capability", "DEVICE_STATUS", "paused", true), 200);
    }

    private Sent awaitOne(String t) throws InterruptedException {
        awaitIdle();
        List<Sent> got = push.to(t);
        assertThat(got).hasSize(1);
        return got.get(0);
    }

    private void awaitIdle() throws InterruptedException {
        for (int i = 0; i < 100; i++) {
            if (pushExecutor.getActiveCount() == 0 && pushExecutor.getThreadPoolExecutor().getQueue().isEmpty()) {
                Thread.sleep(50);
                if (pushExecutor.getActiveCount() == 0) {
                    return;
                }
            }
            Thread.sleep(50);
        }
        throw new AssertionError("push executor did not go idle");
    }
}
