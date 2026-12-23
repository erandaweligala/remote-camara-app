package com.example.familysafety.usage;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;

import com.example.familysafety.IntegrationTest;
import com.example.familysafety.realtime.FamilyEvent;
import com.fasterxml.jackson.databind.JsonNode;
import java.time.Duration;
import java.time.LocalDate;
import java.time.ZoneId;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.test.context.event.ApplicationEvents;
import org.springframework.test.context.event.RecordApplicationEvents;

@RecordApplicationEvents
class UsageIT extends IntegrationTest {

    static final String ZONE = "Asia/Colombo";

    @Autowired
    ApplicationEvents applicationEvents;

    @Autowired
    UsageService usageService;

    @Autowired
    AppUsageDailyRepository usageRows;

    Parent parent;
    UUID familyId;
    PairedDevice device;
    LocalDate today;

    @BeforeEach
    void pair() throws Exception {
        parent = registerParent();
        familyId = createFamily(parent);
        device = pairConfirmedDevice(parent, familyId, List.of("DEVICE_STATUS", "APP_USAGE"));
        today = LocalDate.ofInstant(clock.instant(), ZoneId.of(ZONE));
    }

    @Test
    void parentSeesDailyTotalsOnlyAfterTheChildGrantsUsageAccess() throws Exception {
        JsonNode before = usage(parent.accessToken(), null);
        assertThat(before.get("state").asText()).isEqualTo("PERMISSION_REQUIRED");
        assertThat(before.get("days")).isEmpty();
        assertThat(capabilityState("APP_USAGE")).isEqualTo("PERMISSION_REQUIRED");

        upload(Map.of("timezone", ZONE, "days", List.of(
                day(today.minusDays(1), app("com.example.video", "Video", 3600), app("com.example.chat", "Chat", 600)),
                day(today, app("com.example.chat", "Chat", 1200), app("com.example.idle", "Idle", 0)))), 204);

        JsonNode s = usage(parent.accessToken(), null);
        assertThat(s.get("state").asText()).isEqualTo("AVAILABLE");
        assertThat(s.get("timezone").asText()).isEqualTo(ZONE);
        assertThat(s.get("to").asText()).isEqualTo(today.toString());
        assertThat(s.get("from").asText()).isEqualTo(today.minusDays(6).toString());
        assertThat(s.get("lastUploadedAt").isNull()).isFalse();
        JsonNode days = s.get("days");
        assertThat(days).hasSize(2);
        assertThat(days.get(0).get("date").asText()).isEqualTo(today.minusDays(1).toString());
        assertThat(days.get(0).get("totalSeconds").asLong()).isEqualTo(4200);
        assertThat(days.get(0).get("apps").get(0).get("label").asText()).isEqualTo("Video"); // largest first
        assertThat(days.get(1).get("totalSeconds").asLong()).isEqualTo(1200);
        assertThat(days.get(1).get("apps")).hasSize(1); // zero-second apps are not stored
        assertThat(capabilityState("APP_USAGE")).isEqualTo("AVAILABLE");

        // The device reads the same numbers its parent sees.
        assertThat(usage(device.credential(), null).get("days")).hasSize(2);

        assertThat(applicationEvents.stream(FamilyEvent.class)
                .filter(e -> e.type() == FamilyEvent.Type.USAGE_SUMMARY_UPDATED)).hasSize(1);
    }

    @Test
    void resendingADayReplacesIt() throws Exception {
        upload(Map.of("timezone", ZONE, "days", List.of(day(today, app("a.b", "A", 100), app("c.d", "C", 50)))), 204);
        upload(Map.of("timezone", ZONE, "days", List.of(day(today, app("a.b", "A", 400)))), 204);

        JsonNode day = usage(parent.accessToken(), null).get("days").get(0);
        assertThat(day.get("totalSeconds").asLong()).isEqualTo(400);
        assertThat(day.get("apps")).hasSize(1);
    }

    @Test
    void rejectsDaysOutsideTheWindowAndMalformedData() throws Exception {
        upload(Map.of("timezone", ZONE, "days", List.of(day(today.plusDays(1), app("a.b", "A", 1)))), 400);
        upload(Map.of("timezone", ZONE, "days", List.of(day(today.minusDays(7), app("a.b", "A", 1)))), 400);
        upload(Map.of("timezone", "Mars/Olympus", "days", List.of(day(today, app("a.b", "A", 1)))), 400);
        upload(Map.of("timezone", ZONE, "days", List.of(day(today, app("a.b", "A", 86_401)))), 400);
        upload(Map.of("timezone", ZONE, "days", List.of(day(today, app("not a package!", "A", 1)))), 400);
        upload(Map.of("timezone", ZONE, "days", List.of(day(today, app("a.b", "A", 1), app("a.b", "A", 2)))), 400);
        upload(Map.of("timezone", ZONE, "days", List.of(day(today), day(today))), 400);
        assertThat(usageRows.countByDeviceId(device.deviceId())).isZero();
    }

    @Test
    void labelsAreCleanedAndParentsCannotUpload() throws Exception {
        upload(Map.of("timezone", ZONE, "days", List.of(day(today, app("a.b", "Ga\u0000me\n", 60)))), 204);
        assertThat(usage(parent.accessToken(), null).get("days").get(0).get("apps").get(0).get("label").asText())
                .isEqualTo("Game");

        call(post("/api/v1/devices/" + device.deviceId() + "/usage/daily"), parent.accessToken(),
                Map.of("timezone", ZONE, "days", List.of(day(today, app("a.b", "A", 1)))), 403);
    }

    @Test
    void pausingHidesUsageAndStopsUploads() throws Exception {
        upload(Map.of("timezone", ZONE, "days", List.of(day(today, app("a.b", "A", 60)))), 204);
        call(put("/api/v1/devices/" + device.deviceId() + "/sharing"), device.credential(),
                Map.of("capability", "APP_USAGE", "paused", true), 200);

        JsonNode s = usage(parent.accessToken(), null);
        assertThat(s.get("state").asText()).isEqualTo("PAUSED_BY_CHILD");
        assertThat(s.get("days")).isEmpty();
        upload(Map.of("timezone", ZONE, "days", List.of(day(today, app("a.b", "A", 90)))), 409);

        call(put("/api/v1/devices/" + device.deviceId() + "/sharing"), device.credential(),
                Map.of("capability", "APP_USAGE", "paused", false), 200);
        assertThat(usage(parent.accessToken(), null).get("days").get(0).get("totalSeconds").asLong()).isEqualTo(60);
    }

    @Test
    void revokedUsageAccessIsShownAndAudited() throws Exception {
        call(put("/api/v1/devices/" + device.deviceId() + "/usage-access"), device.credential(),
                Map.of("granted", true), 204);
        assertThat(capabilityState("APP_USAGE")).isEqualTo("AVAILABLE");
        call(put("/api/v1/devices/" + device.deviceId() + "/usage-access"), device.credential(),
                Map.of("granted", false), 204);
        assertThat(capabilityState("APP_USAGE")).isEqualTo("PERMISSION_REQUIRED");

        JsonNode audit = call(get("/api/v1/families/" + familyId + "/audit-events"), parent.accessToken(), null,
                200);
        assertThat(audit.toString()).contains("DEVICE_USAGE_ACCESS_GRANTED", "DEVICE_USAGE_ACCESS_REVOKED");
    }

    @Test
    void notConsentedMeansNoUsageAtAll() throws Exception {
        PairedDevice statusOnly = pairConfirmedDevice(parent, familyId);
        call(post("/api/v1/devices/" + statusOnly.deviceId() + "/usage/daily"), statusOnly.credential(),
                Map.of("timezone", ZONE, "days", List.of(day(today, app("a.b", "A", 1)))), 409);
        call(put("/api/v1/devices/" + statusOnly.deviceId() + "/usage-access"), statusOnly.credential(),
                Map.of("granted", true), 409);
        call(get("/api/v1/devices/" + statusOnly.deviceId() + "/usage"), parent.accessToken(), null, 409);
    }

    @Test
    void otherFamiliesAndOtherDevicesCannotRead() throws Exception {
        Parent stranger = registerParent();
        call(get("/api/v1/devices/" + device.deviceId() + "/usage"), stranger.accessToken(), null, 404);
        PairedDevice sibling = pairConfirmedDevice(parent, familyId, List.of("APP_USAGE"));
        call(get("/api/v1/devices/" + device.deviceId() + "/usage"), sibling.credential(), null, 404);
        call(post("/api/v1/devices/" + device.deviceId() + "/usage/daily"), sibling.credential(),
                Map.of("timezone", ZONE, "days", List.of(day(today, app("a.b", "A", 1)))), 404);
    }

    @Test
    void rangeIsLimitedAndOldSummariesExpire() throws Exception {
        call(get("/api/v1/devices/" + device.deviceId() + "/usage?from=" + today.minusDays(31) + "&to=" + today),
                parent.accessToken(), null, 400);
        call(get("/api/v1/devices/" + device.deviceId() + "/usage?from=" + today + "&to=" + today.minusDays(1)),
                parent.accessToken(), null, 400);

        upload(Map.of("timezone", ZONE, "days", List.of(day(today, app("a.b", "A", 60)))), 204);
        clock.advance(Duration.ofDays(92));
        assertThat(usageService.deleteExpired()).isPositive();
        assertThat(usageRows.countByDeviceId(device.deviceId())).isZero();
    }

    private void upload(Map<String, Object> body, int expected) throws Exception {
        call(post("/api/v1/devices/" + device.deviceId() + "/usage/daily"), device.credential(), body, expected);
    }

    private JsonNode usage(String bearer, String query) throws Exception {
        return call(get("/api/v1/devices/" + device.deviceId() + "/usage" + (query == null ? "" : query)), bearer,
                null, 200);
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

    private static Map<String, Object> day(LocalDate date, Map<?, ?>... apps) {
        return Map.of("date", date.toString(), "apps", List.of(apps));
    }

    private static Map<String, Object> app(String pkg, String label, long seconds) {
        return Map.of("packageName", pkg, "label", label, "foregroundSeconds", seconds);
    }
}
