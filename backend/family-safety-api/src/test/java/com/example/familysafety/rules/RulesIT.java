package com.example.familysafety.rules;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;

import com.example.familysafety.IntegrationTest;
import com.example.familysafety.realtime.FamilyEvent;
import com.example.familysafety.support.CapturingPushSender.Sent;
import com.fasterxml.jackson.databind.JsonNode;
import java.time.LocalDate;
import java.time.ZoneId;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.scheduling.concurrent.ThreadPoolTaskExecutor;
import org.springframework.test.context.event.ApplicationEvents;
import org.springframework.test.context.event.RecordApplicationEvents;

@RecordApplicationEvents
class RulesIT extends IntegrationTest {

    static final String ZONE = "Asia/Colombo";

    @Autowired
    ApplicationEvents applicationEvents;

    @Autowired
    @Qualifier("pushExecutor")
    ThreadPoolTaskExecutor pushExecutor;

    Parent parent;
    UUID familyId;
    PairedDevice device;
    LocalDate today;

    @BeforeEach
    void pair() throws Exception {
        parent = registerParent();
        familyId = createFamily(parent);
        device = pairConfirmedDevice(parent, familyId, List.of("DEVICE_STATUS", "APP_USAGE", "SCREEN_TIME_RULES"));
        today = LocalDate.ofInstant(clock.instant(), ZoneId.of(ZONE));
    }

    @Test
    void parentSetsALimitAndDowntimeAndThePhoneReadsThem() throws Exception {
        JsonNode empty = rules(device.credential());
        assertThat(empty.path("screenTime").isMissingNode() || empty.path("screenTime").isNull()).isTrue();
        assertThat(empty.get("downtime").get("enabled").asBoolean()).isFalse();
        assertThat(empty.get("downtime").get("windows")).isEmpty();
        String v0 = empty.get("version").asText();

        call(put(base() + "/screen-time"), parent.accessToken(), Map.of("enabled", true, "dailyLimitMinutes", 120),
                200);
        JsonNode after = call(put(base() + "/downtime"), parent.accessToken(), Map.of("enabled", true, "windows",
                List.of(window(1, "21:00", "07:00"), window(6, "22:30", "08:00"))), 200);
        assertThat(after.get("screenTime").get("dailyLimitMinutes").asInt()).isEqualTo(120);
        assertThat(after.get("downtime").get("windows")).hasSize(2);

        JsonNode seen = rules(device.credential());
        assertThat(seen.get("screenTime").get("enabled").asBoolean()).isTrue();
        assertThat(seen.get("downtime").get("windows").get(0).get("start").asText()).isEqualTo("21:00:00");
        assertThat(seen.get("downtime").get("windows").get(0).get("end").asText()).isEqualTo("07:00:00");
        assertThat(seen.get("version").asText()).isNotEqualTo(v0);

        // Replacing the schedule removes old windows.
        call(put(base() + "/downtime"), parent.accessToken(),
                Map.of("enabled", false, "windows", List.of(window(3, "20:00", "21:00"))), 200);
        JsonNode replaced = rules(parent.accessToken());
        assertThat(replaced.get("downtime").get("enabled").asBoolean()).isFalse();
        assertThat(replaced.get("downtime").get("windows")).hasSize(1);

        assertThat(applicationEvents.stream(FamilyEvent.class)
                .filter(e -> e.type() == FamilyEvent.Type.RULES_UPDATED)).hasSize(3);
        assertThat(capabilityState("SCREEN_TIME_RULES")).isEqualTo("AVAILABLE");
        JsonNode audit = call(get("/api/v1/families/" + familyId + "/audit-events"), parent.accessToken(), null, 200);
        assertThat(audit.toString()).contains("RULES_UPDATED");
    }

    @Test
    void reachingTheLimitAlertsTheParentOncePerDay() throws Exception {
        String token = "fcm-" + UUID.randomUUID();
        call(put("/api/v1/me/push-tokens"), parent.accessToken(), Map.of("token", token, "platform", "ANDROID"), 204);
        call(put(base() + "/screen-time"), parent.accessToken(), Map.of("enabled", true, "dailyLimitMinutes", 60),
                200);

        upload(3000); // 50 min: under the limit
        awaitIdle();
        assertThat(push.to(token)).isEmpty();

        upload(3600); // reached
        upload(4000); // still over: no second alert today
        awaitIdle();
        List<Sent> sent = push.to(token);
        assertThat(sent).hasSize(1);
        assertThat(sent.get(0).message().body()).isEqualTo("Sam's phone reached today's screen-time limit of 1 h.");
        assertThat(sent.get(0).message().data()).containsEntry("type", "SCREEN_TIME_LIMIT_REACHED");
        assertThat(applicationEvents.stream(FamilyEvent.class)
                .filter(e -> e.type() == FamilyEvent.Type.SCREEN_TIME_LIMIT_REACHED)).hasSize(1);
    }

    @Test
    void aDisabledLimitOrAPausedFeatureSendsNoAlert() throws Exception {
        String token = "fcm-" + UUID.randomUUID();
        call(put("/api/v1/me/push-tokens"), parent.accessToken(), Map.of("token", token, "platform", "ANDROID"), 204);
        call(put(base() + "/screen-time"), parent.accessToken(), Map.of("enabled", false, "dailyLimitMinutes", 30),
                200);
        upload(3600);
        call(put(base() + "/screen-time"), parent.accessToken(), Map.of("enabled", true, "dailyLimitMinutes", 30),
                200);
        call(put("/api/v1/devices/" + device.deviceId() + "/sharing"), device.credential(),
                Map.of("capability", "SCREEN_TIME_RULES", "paused", true), 200);
        assertThat(call(get(base()), device.credential(), null, 200).get("paused").asBoolean()).isTrue();
        upload(3700);
        awaitIdle();
        assertThat(push.to(token).stream().filter(s -> s.message().body().contains("limit"))).isEmpty();
    }

    @Test
    void rulesAreValidatedAndScoped() throws Exception {
        call(put(base() + "/screen-time"), parent.accessToken(), Map.of("enabled", true, "dailyLimitMinutes", 5), 400);
        call(put(base() + "/screen-time"), parent.accessToken(), Map.of("enabled", true, "dailyLimitMinutes", 2000),
                400);
        call(put(base() + "/downtime"), parent.accessToken(),
                Map.of("enabled", true, "windows", List.of(window(8, "21:00", "07:00"))), 400);
        call(put(base() + "/downtime"), parent.accessToken(),
                Map.of("enabled", true, "windows", List.of(window(1, "21:00", "21:00"))), 400);
        call(put(base() + "/downtime"), parent.accessToken(), Map.of("enabled", true,
                "windows", List.of(window(1, "21:00", "22:00"), window(1, "21:00", "23:00"))), 400);

        // The phone may read but never change its own rules.
        call(put(base() + "/screen-time"), device.credential(), Map.of("enabled", false, "dailyLimitMinutes", 60),
                403);

        Parent stranger = registerParent();
        call(get(base()), stranger.accessToken(), null, 404);
        call(put(base() + "/screen-time"), stranger.accessToken(), Map.of("enabled", true, "dailyLimitMinutes", 60),
                404);

        PairedDevice other = pairConfirmedDevice(parent, familyId, List.of("DEVICE_STATUS"));
        call(get(base()), other.credential(), null, 404);
        call(get("/api/v1/devices/" + other.deviceId() + "/rules"), parent.accessToken(), null, 409);
    }

    private String base() {
        return "/api/v1/devices/" + device.deviceId() + "/rules";
    }

    private JsonNode rules(String bearer) throws Exception {
        return call(get(base()), bearer, null, 200);
    }

    private void upload(long seconds) throws Exception {
        call(post("/api/v1/devices/" + device.deviceId() + "/usage/daily"), device.credential(),
                Map.of("timezone", ZONE, "days", List.of(Map.of("date", today.toString(), "apps",
                        List.of(Map.of("packageName", "com.example.game", "label", "Game",
                                "foregroundSeconds", seconds))))), 204);
    }

    private String capabilityState(String capability) throws Exception {
        for (JsonNode c : call(get("/api/v1/devices/" + device.deviceId() + "/status"), parent.accessToken(), null,
                200).get("capabilities")) {
            if (c.get("capability").asText().equals(capability)) {
                return c.get("state").asText();
            }
        }
        throw new AssertionError("no " + capability);
    }

    private static Map<String, Object> window(int day, String start, String end) {
        return Map.of("dayOfWeek", day, "start", start, "end", end);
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
