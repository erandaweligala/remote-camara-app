package com.example.familysafety;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.util.Map;
import java.util.UUID;
import com.example.familysafety.support.CapturingEmailSender;
import com.example.familysafety.support.CapturingPushSender;
import com.example.familysafety.support.MutableClock;
import org.flywaydb.core.Flyway;
import org.junit.jupiter.api.BeforeEach;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.autoconfigure.flyway.FlywayMigrationStrategy;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Import;
import org.springframework.context.annotation.Primary;
import org.springframework.data.redis.core.RedisCallback;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.http.MediaType;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;

/**
 * Base for integration tests: real PostgreSQL (schema rebuilt by Flyway once per context) and Redis.
 * Connection settings come from application-test.yml / TEST_DB_URL; CI provides both as services.
 */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT)
@AutoConfigureMockMvc
@ActiveProfiles("test")
@Import(IntegrationTest.CleanSchema.class)
public abstract class IntegrationTest {

    protected static final String PASSWORD = "correct-horse-battery";

    @Autowired
    protected MockMvc mvc;

    @Autowired
    protected ObjectMapper json;

    @Autowired
    protected CapturingEmailSender mail;

    @Autowired
    protected MutableClock clock;

    @Autowired
    protected CapturingPushSender push;

    @Autowired
    private StringRedisTemplate redis;

    /** Rate-limit windows outlive a test (and a test run); start each test from empty counters in the test DB. */
    @BeforeEach
    void resetRateLimits() {
        redis.execute((RedisCallback<Void>) c -> {
            c.serverCommands().flushDb();
            return null;
        });
    }

    @TestConfiguration
    static class CleanSchema {
        @Bean
        @Primary
        CapturingEmailSender capturingEmailSender() {
            return new CapturingEmailSender();
        }

        @Bean
        @Primary
        CapturingPushSender capturingPushSender() {
            return new CapturingPushSender();
        }

        @Bean
        @Primary
        MutableClock mutableClock() {
            return new MutableClock();
        }

        @Bean
        FlywayMigrationStrategy cleanMigrate() {
            return (Flyway flyway) -> {
                flyway.clean();
                flyway.migrate();
            };
        }
    }

    protected record Parent(UUID userId, String email, String accessToken, String refreshToken) { }

    protected record PairedDevice(UUID deviceId, String credential) { }

    /** Registers a parent and verifies their email (needed for pairing). */
    protected Parent registerParent() throws Exception {
        Parent p = registerUnverifiedParent();
        call(post("/api/v1/auth/email/verify"), p.accessToken(), Map.of("code", mail.latestCodeFor(p.email())), 204);
        return p;
    }

    protected Parent registerUnverifiedParent() throws Exception {
        String email = "parent-" + UUID.randomUUID() + "@example.test";
        JsonNode body = call(post("/api/v1/auth/register"), null,
                Map.of("email", email, "password", PASSWORD, "displayName", "Parent"), 201);
        String access = body.get("accessToken").asText();
        JsonNode me = call(get("/api/v1/me"), access, null, 200);
        return new Parent(UUID.fromString(me.get("id").asText()), email, access, body.get("refreshToken").asText());
    }

    protected UUID createFamily(Parent p) throws Exception {
        return id(call(post("/api/v1/families"), p.accessToken(), Map.of("name", "The Testers"), 201));
    }

    protected UUID createChild(Parent p, UUID familyId) throws Exception {
        return id(call(post("/api/v1/families/" + familyId + "/children"), p.accessToken(),
                Map.of("displayName", "Sam"), 201));
    }

    protected String createPairingCode(Parent p, UUID familyId, UUID childId) throws Exception {
        return call(post("/api/v1/families/" + familyId + "/pairing-requests"), p.accessToken(),
                Map.of("childProfileId", childId.toString()), 201).get("pairingCode").asText();
    }

    protected JsonNode redeem(String code) throws Exception {
        return call(post("/api/v1/devices/pair"), null, Map.of("pairingCode", code, "platform", "ANDROID",
                "deviceName", "Sam's phone", "deviceModel", "Pixel", "appVersion", "0.1.0"), 201);
    }

    /** Family + child + redeemed and parent-confirmed device. */
    protected PairedDevice pairConfirmedDevice(Parent p, UUID familyId) throws Exception {
        UUID child = createChild(p, familyId);
        return confirm(p, redeem(createPairingCode(p, familyId, child)));
    }

    /** Same, with the capabilities the parent asks for (and the child agrees to). */
    protected PairedDevice pairConfirmedDevice(Parent p, UUID familyId, java.util.List<String> capabilities)
            throws Exception {
        UUID child = createChild(p, familyId);
        String code = call(post("/api/v1/families/" + familyId + "/pairing-requests"), p.accessToken(),
                Map.of("childProfileId", child.toString(), "capabilities", capabilities), 201)
                .get("pairingCode").asText();
        return confirm(p, redeem(code));
    }

    private PairedDevice confirm(Parent p, JsonNode redeemed) throws Exception {
        UUID deviceId = UUID.fromString(redeemed.get("deviceId").asText());
        call(post("/api/v1/devices/" + deviceId + "/confirm"), p.accessToken(), null, 200);
        return new PairedDevice(deviceId, redeemed.get("deviceCredential").asText());
    }

    protected JsonNode call(MockHttpServletRequestBuilder req, String bearer, Object body, int expectedStatus)
            throws Exception {
        if (bearer != null) {
            req.header("Authorization", "Bearer " + bearer);
        }
        if (body != null) {
            req.contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsString(body));
        }
        ResultActions result = mvc.perform(req).andExpect(status().is(expectedStatus));
        String content = result.andReturn().getResponse().getContentAsString();
        return content.isBlank() ? json.nullNode() : json.readTree(content);
    }

    protected static UUID id(JsonNode node) {
        return UUID.fromString(node.get("id").asText());
    }

    protected static MockHttpServletRequestBuilder del(String path) {
        return delete(path);
    }
}
