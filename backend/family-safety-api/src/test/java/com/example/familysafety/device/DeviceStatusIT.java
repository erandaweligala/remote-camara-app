package com.example.familysafety.device;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;

import com.example.familysafety.IntegrationTest;
import com.fasterxml.jackson.databind.JsonNode;
import java.time.Duration;
import java.time.Instant;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

class DeviceStatusIT extends IntegrationTest {

    @Autowired
    PresenceSweeper sweeper;

    @Autowired
    DeviceTelemetryRepository telemetry;

    Parent parent;
    UUID familyId;
    PairedDevice device;

    @BeforeEach
    void pair() throws Exception {
        parent = registerParent();
        familyId = createFamily(parent);
        device = pairConfirmedDevice(parent, familyId);
    }

    @Test
    void heartbeatAndTelemetryShowUpForTheParent() throws Exception {
        JsonNode before = status(parent.accessToken());
        assertThat(before.get("online").asBoolean()).isFalse();
        assertThat(before.has("battery")).isFalse();
        assertThat(before.get("capabilities").get(0).get("state").asText()).isEqualTo("OFFLINE");

        JsonNode hb = heartbeat(200);
        assertThat(hb.get("online").asBoolean()).isTrue();
        assertThat(hb.get("heartbeatIntervalSeconds").asLong()).isEqualTo(60);

        telemetryReading(Map.of("batteryPercent", 81, "charging", true, "networkType", "WIFI"), 200);

        JsonNode s = status(parent.accessToken());
        assertThat(s.get("online").asBoolean()).isTrue();
        assertThat(s.get("battery").get("percent").asInt()).isEqualTo(81);
        assertThat(s.get("battery").get("charging").asBoolean()).isTrue();
        assertThat(s.get("network").get("type").asText()).isEqualTo("WIFI");
        assertThat(s.get("capabilities").get(0).get("capability").asText()).isEqualTo("DEVICE_STATUS");
        assertThat(s.get("capabilities").get(0).get("state").asText()).isEqualTo("AVAILABLE");

        // The family device list carries the same status.
        JsonNode listed = call(get("/api/v1/families/" + familyId + "/devices"), parent.accessToken(), null, 200)
                .get(0);
        assertThat(listed.get("online").asBoolean()).isTrue();
        assertThat(listed.get("battery").get("percent").asInt()).isEqualTo(81);

        // The device can read what its parent sees.
        assertThat(status(device.credential()).get("battery").get("percent").asInt()).isEqualTo(81);
    }

    @Test
    void anOlderReadingIsStoredButDoesNotReplaceTheLatest() throws Exception {
        Instant now = clock.instant();
        telemetryReading(Map.of("batteryPercent", 50, "charging", false, "networkType", "CELLULAR",
                "recordedAt", now.toString()), 200);
        telemetryReading(Map.of("batteryPercent", 90, "charging", false, "networkType", "WIFI",
                "recordedAt", now.minus(Duration.ofMinutes(10)).toString()), 200);

        JsonNode s = status(parent.accessToken());
        assertThat(s.get("battery").get("percent").asInt()).isEqualTo(50);
        assertThat(s.get("network").get("type").asText()).isEqualTo("CELLULAR");
        assertThat(telemetry.countByDeviceId(device.deviceId())).isEqualTo(2);
    }

    @Test
    void readingsAreValidated() throws Exception {
        telemetryReading(Map.of("batteryPercent", 101, "charging", false, "networkType", "WIFI"), 400);
        telemetryReading(Map.of("batteryPercent", 10, "charging", false, "networkType", "CARRIER_PIGEON"), 400);
        telemetryReading(Map.of("batteryPercent", 10, "charging", false, "networkType", "WIFI",
                "recordedAt", clock.instant().plus(Duration.ofHours(1)).toString()), 400);
        telemetryReading(Map.of("batteryPercent", 10, "charging", false, "networkType", "WIFI",
                "recordedAt", clock.instant().minus(Duration.ofDays(2)).toString()), 400);
    }

    @Test
    void staleDevicesAreNeverShownOnline() throws Exception {
        heartbeat(200);
        clock.advance(Duration.ofMinutes(4));

        // Offline as soon as the data is stale, even before the sweep runs.
        assertThat(status(parent.accessToken()).get("online").asBoolean()).isFalse();
        assertThat(status(parent.accessToken()).get("capabilities").get(0).get("state").asText())
                .isEqualTo("OFFLINE");

        assertThat(sweeper.markSilentDevicesOffline()).isGreaterThanOrEqualTo(1);
        assertThat(sweeper.markSilentDevicesOffline()).isZero();

        assertThat(heartbeat(200).get("online").asBoolean()).isTrue();
    }

    @Test
    void theChildCanPauseAndResumeStatusSharing() throws Exception {
        heartbeat(200);
        telemetryReading(Map.of("batteryPercent", 40, "charging", false, "networkType", "WIFI"), 200);

        JsonNode paused = sharing(device.credential(), "DEVICE_STATUS", true, 200);
        assertThat(paused.get("online").asBoolean()).isFalse();
        assertThat(paused.has("battery")).isFalse();

        JsonNode seenByParent = status(parent.accessToken());
        assertThat(seenByParent.has("battery")).isFalse();
        assertThat(seenByParent.has("network")).isFalse();
        assertThat(seenByParent.get("capabilities").get(0).get("state").asText()).isEqualTo("PAUSED_BY_CHILD");

        assertThat(heartbeat(409).get("code").asText()).isEqualTo("CAPABILITY_NOT_SHARED");
        telemetryReading(Map.of("batteryPercent", 40, "charging", false, "networkType", "WIFI"), 409);

        // Only the device decides; a parent cannot switch it back on.
        sharing(parent.accessToken(), "DEVICE_STATUS", false, 403);

        sharing(device.credential(), "DEVICE_STATUS", false, 200);
        assertThat(heartbeat(200).get("online").asBoolean()).isTrue();

        JsonNode audit = call(get("/api/v1/families/" + familyId + "/audit-events"), parent.accessToken(), null,
                200);
        assertThat(audit.toString()).contains("DEVICE_SHARING_PAUSED", "DEVICE_SHARING_RESUMED");
    }

    @Test
    void sharingCanOnlyChangeWhatTheChildAgreedTo() throws Exception {
        // Pairing asked only for device status.
        assertThat(sharing(device.credential(), "LOCATION", true, 409).get("code").asText())
                .isEqualTo("CAPABILITY_NOT_SHARED");
    }

    @Test
    void onlyTheConfirmedDeviceItselfCanReport() throws Exception {
        UUID child = createChild(parent, familyId);
        JsonNode pending = redeem(createPairingCode(parent, familyId, child));
        String pendingCredential = pending.get("deviceCredential").asText();
        call(post("/api/v1/devices/" + pending.get("deviceId").asText() + "/heartbeat"), pendingCredential, null,
                409);

        // Another device's id, a parent token, or no credential at all.
        call(post("/api/v1/devices/" + device.deviceId() + "/heartbeat"), pendingCredential, null, 404);
        call(post("/api/v1/devices/" + device.deviceId() + "/heartbeat"), parent.accessToken(), null, 403);
        call(post("/api/v1/devices/" + device.deviceId() + "/heartbeat"), null, null, 401);

        Parent stranger = registerParent();
        call(get("/api/v1/devices/" + device.deviceId() + "/status"), stranger.accessToken(), null, 404);
    }

    @Test
    void reportingIsRateLimitedPerDevice() throws Exception {
        for (int i = 0; i < 12; i++) {
            heartbeat(200);
        }
        heartbeat(429);
    }

    @Test
    void oldHistoryIsDeleted() throws Exception {
        telemetryReading(Map.of("batteryPercent", 40, "charging", false, "networkType", "WIFI"), 200);
        clock.advance(Duration.ofDays(31));
        assertThat(sweeper.deleteExpiredTelemetry()).isGreaterThanOrEqualTo(1);
        assertThat(telemetry.countByDeviceId(device.deviceId())).isZero();
    }

    @Test
    void backgroundReportingWidensTheCheckInWindowButIsNeverShownAsLive() throws Exception {
        JsonNode on = background(device.credential(), true, 200);
        assertThat(on.get("backgroundReporting").asBoolean()).isTrue();
        assertThat(on.get("offlineAfterSeconds").asLong()).isEqualTo(45 * 60);
        assertThat(on.get("backgroundIntervalSeconds").asLong()).isEqualTo(15 * 60);

        heartbeat(200);
        assertThat(status(parent.accessToken()).get("live").asBoolean()).isTrue();

        clock.advance(Duration.ofMinutes(20));
        JsonNode between = status(parent.accessToken());
        assertThat(between.get("online").asBoolean()).as("checking in as expected").isTrue();
        assertThat(between.get("live").asBoolean()).as("but not live").isFalse();
        sweeper.markSilentDevicesOffline();
        assertThat(status(parent.accessToken()).get("online").asBoolean()).isTrue();

        clock.advance(Duration.ofMinutes(30));
        assertThat(status(parent.accessToken()).get("online").asBoolean()).isFalse();
        assertThat(sweeper.markSilentDevicesOffline()).isGreaterThanOrEqualTo(1);

        JsonNode audit = call(get("/api/v1/families/" + familyId + "/audit-events"), parent.accessToken(), null,
                200);
        assertThat(audit.toString()).contains("DEVICE_BACKGROUND_REPORTING_ON");
    }

    @Test
    void onlyTheChildControlsBackgroundReportingAndPausingStopsIt() throws Exception {
        background(parent.accessToken(), true, 403);
        background(device.credential(), true, 200);

        sharing(device.credential(), "DEVICE_STATUS", true, 200);
        assertThat(status(parent.accessToken()).get("backgroundReporting").asBoolean()).isFalse();

        assertThat(background(device.credential(), true, 409).get("code").asText())
                .isEqualTo("CAPABILITY_NOT_SHARED");
        background(device.credential(), false, 200); // turning it off is always allowed
    }

    private JsonNode heartbeat(int expected) throws Exception {
        return call(post("/api/v1/devices/" + device.deviceId() + "/heartbeat"), device.credential(),
                Map.of("appVersion", "0.2.0"), expected);
    }

    private void telemetryReading(Map<String, Object> body, int expected) throws Exception {
        call(post("/api/v1/devices/" + device.deviceId() + "/telemetry"), device.credential(), body, expected);
    }

    private JsonNode status(String bearer) throws Exception {
        return call(get("/api/v1/devices/" + device.deviceId() + "/status"), bearer, null, 200);
    }

    private JsonNode background(String bearer, boolean enabled, int expected) throws Exception {
        return call(put("/api/v1/devices/" + device.deviceId() + "/background-reporting"), bearer,
                Map.of("enabled", enabled), expected);
    }

    private JsonNode sharing(String bearer, String capability, boolean paused, int expected) throws Exception {
        return call(put("/api/v1/devices/" + device.deviceId() + "/sharing"), bearer,
                Map.of("capability", capability, "paused", paused), expected);
    }
}
