package com.example.familysafety.pairing;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import com.example.familysafety.IntegrationTest;
import com.fasterxml.jackson.databind.JsonNode;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.Callable;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.jdbc.core.JdbcTemplate;

class PairingFlowIT extends IntegrationTest {

    @Autowired
    JdbcTemplate jdbc;

    @Test
    void fullPairingFlowRequiresParentConfirmation() throws Exception {
        Parent p = registerParent();
        UUID family = createFamily(p);
        UUID child = createChild(p, family);

        JsonNode created = call(post("/api/v1/families/" + family + "/pairing-requests"), p.accessToken(),
                Map.of("childProfileId", child.toString(), "capabilities", List.of("DEVICE_STATUS", "LOCATION")),
                201);
        String code = created.get("pairingCode").asText();
        assertThat(code).matches("[0-9A-Z]{4}-[0-9A-Z]{4}-[0-9A-Z]{4}");
        assertThat(created.get("qrPayload").asText()).isEqualTo("familysafety://pair?code=" + code);

        // Child sees who is asking and for what, before accepting. Lower-case / no dashes is accepted.
        JsonNode preview = call(post("/api/v1/pairing/preview"), null,
                Map.of("pairingCode", code.replace("-", "").toLowerCase()), 200);
        assertThat(preview.get("familyName").asText()).isEqualTo("The Testers");
        assertThat(preview.get("childDisplayName").asText()).isEqualTo("Sam");
        assertThat(preview.get("requestedCapabilities").toString()).contains("DEVICE_STATUS", "LOCATION");

        JsonNode redeemed = redeem(code);
        UUID deviceId = UUID.fromString(redeemed.get("deviceId").asText());
        String credential = redeemed.get("deviceCredential").asText();
        assertThat(credential).startsWith("fsd_");
        assertThat(redeemed.get("status").asText()).isEqualTo("PENDING_CONFIRMATION");

        // The device can poll its own status while pending.
        JsonNode self = call(get("/api/v1/devices/" + deviceId), credential, null, 200);
        assertThat(self.get("status").asText()).isEqualTo("PENDING_CONFIRMATION");

        JsonNode confirmed = call(post("/api/v1/devices/" + deviceId + "/confirm"), p.accessToken(), null, 200);
        assertThat(confirmed.get("status").asText()).isEqualTo("ACTIVE");
        call(post("/api/v1/devices/" + deviceId + "/confirm"), p.accessToken(), null, 409);

        JsonNode list = call(get("/api/v1/families/" + family + "/devices"), p.accessToken(), null, 200);
        assertThat(list).hasSize(1);
    }

    @Test
    void pairingCodeIsSingleUse() throws Exception {
        Parent p = registerParent();
        UUID family = createFamily(p);
        String code = createPairingCode(p, family, createChild(p, family));
        redeem(code);
        JsonNode err = call(post("/api/v1/devices/pair"), null, Map.of("pairingCode", code, "platform", "ANDROID",
                "deviceName", "Replay"), 400);
        assertThat(err.get("code").asText()).isEqualTo("PAIRING_TOKEN_INVALID");
        call(post("/api/v1/pairing/preview"), null, Map.of("pairingCode", code), 400);
    }

    @Test
    void concurrentRedemptionYieldsExactlyOneDevice() throws Exception {
        Parent p = registerParent();
        UUID family = createFamily(p);
        String code = createPairingCode(p, family, createChild(p, family));
        String body = json.writeValueAsString(Map.of("pairingCode", code, "platform", "ANDROID", "deviceName", "R"));

        ExecutorService pool = Executors.newFixedThreadPool(6);
        try {
            List<Callable<Integer>> tasks = new ArrayList<>();
            for (int i = 0; i < 6; i++) {
                tasks.add(() -> mvc.perform(post("/api/v1/devices/pair")
                                .contentType("application/json").content(body))
                        .andReturn().getResponse().getStatus());
            }
            List<Integer> statuses = new ArrayList<>();
            for (Future<Integer> f : pool.invokeAll(tasks)) {
                statuses.add(f.get());
            }
            assertThat(statuses).filteredOn(s -> s == 201).hasSize(1);
            assertThat(statuses).filteredOn(s -> s == 400).hasSize(5);
        } finally {
            pool.shutdown();
        }
        Integer devices = jdbc.queryForObject("select count(*) from devices where family_id = ?", Integer.class, family);
        assertThat(devices).isEqualTo(1);
    }

    @Test
    void expiredCodeIsRejected() throws Exception {
        Parent p = registerParent();
        UUID family = createFamily(p);
        String code = createPairingCode(p, family, createChild(p, family));
        jdbc.update("update pairing_requests set expires_at = now() - interval '1 second' where family_id = ?",
                family);
        call(post("/api/v1/pairing/preview"), null, Map.of("pairingCode", code), 400);
        call(post("/api/v1/devices/pair"), null, Map.of("pairingCode", code, "platform", "ANDROID",
                "deviceName", "Late"), 400);
    }

    @Test
    void unlinkRevokesDeviceCredential() throws Exception {
        Parent p = registerParent();
        UUID family = createFamily(p);
        PairedDevice d = pairConfirmedDevice(p, family);
        call(get("/api/v1/devices/" + d.deviceId()), d.credential(), null, 200);

        call(del("/api/v1/devices/" + d.deviceId()), p.accessToken(), null, 204);
        call(del("/api/v1/devices/" + d.deviceId()), p.accessToken(), null, 204); // idempotent

        call(get("/api/v1/devices/" + d.deviceId()), d.credential(), null, 401);
        assertThat(call(get("/api/v1/families/" + family + "/devices"), p.accessToken(), null, 200)).isEmpty();
    }

    @Test
    void childDeviceCanUnlinkItself() throws Exception {
        Parent p = registerParent();
        UUID family = createFamily(p);
        PairedDevice d = pairConfirmedDevice(p, family);
        call(del("/api/v1/devices/" + d.deviceId()), d.credential(), null, 204);
        call(get("/api/v1/devices/" + d.deviceId()), d.credential(), null, 401);
        JsonNode device = call(get("/api/v1/devices/" + d.deviceId()), p.accessToken(), null, 200);
        assertThat(device.get("status").asText()).isEqualTo("REVOKED");
    }

    @Test
    void auditTrailRecordsPairingWithoutSecrets() throws Exception {
        Parent p = registerParent();
        UUID family = createFamily(p);
        UUID child = createChild(p, family);
        String code = createPairingCode(p, family, child);
        JsonNode redeemed = redeem(code);
        UUID deviceId = UUID.fromString(redeemed.get("deviceId").asText());
        call(post("/api/v1/devices/" + deviceId + "/confirm"), p.accessToken(), null, 200);
        call(del("/api/v1/devices/" + deviceId), p.accessToken(), null, 204);

        JsonNode page = call(get("/api/v1/families/" + family + "/audit-events?size=500"), p.accessToken(), null, 200);
        assertThat(page.get("size").asInt()).isEqualTo(100); // page size is capped
        List<String> types = new ArrayList<>();
        page.get("items").forEach(e -> types.add(e.get("eventType").asText()));
        assertThat(types).containsExactly("DEVICE_UNLINKED", "DEVICE_PAIRING_CONFIRMED", "DEVICE_PAIRING_REDEEMED",
                "PAIRING_REQUEST_CREATED", "CHILD_PROFILE_CREATED", "FAMILY_CREATED");

        String all = page.toString();
        assertThat(all).doesNotContain(code).doesNotContain(code.replace("-", ""))
                .doesNotContain(redeemed.get("deviceCredential").asText());
        Integer leaked = jdbc.queryForObject("select count(*) from audit_events where metadata::text like ?",
                Integer.class, "%" + code.replace("-", "").substring(0, 8) + "%");
        assertThat(leaked).isZero();
    }
}
