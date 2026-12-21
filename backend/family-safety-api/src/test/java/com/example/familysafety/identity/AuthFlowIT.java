package com.example.familysafety.identity;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import com.example.familysafety.IntegrationTest;
import com.fasterxml.jackson.databind.JsonNode;
import java.util.Map;
import org.junit.jupiter.api.Test;

class AuthFlowIT extends IntegrationTest {

    @Test
    void registerThenAccessProfile() throws Exception {
        Parent p = registerParent();
        JsonNode me = call(get("/api/v1/me"), p.accessToken(), null, 200);
        assertThat(me.get("email").asText()).isEqualTo(p.email());
        assertThat(me.has("passwordHash")).isFalse();
    }

    @Test
    void duplicateEmailIsRejectedCaseInsensitively() throws Exception {
        Parent p = registerParent();
        JsonNode err = call(post("/api/v1/auth/register"), null,
                Map.of("email", p.email().toUpperCase(), "password", PASSWORD, "displayName", "X"), 409);
        assertThat(err.get("code").asText()).isEqualTo("EMAIL_ALREADY_REGISTERED");
    }

    @Test
    void weakPasswordAndBadEmailFailValidation() throws Exception {
        JsonNode err = call(post("/api/v1/auth/register"), null,
                Map.of("email", "not-an-email", "password", "short", "displayName", "X"), 400);
        assertThat(err.get("fields").has("email")).isTrue();
        assertThat(err.get("fields").has("password")).isTrue();
    }

    @Test
    void loginWithWrongPasswordOrUnknownEmailGivesSameError() throws Exception {
        Parent p = registerParent();
        JsonNode wrongPw = call(post("/api/v1/auth/login"), null,
                Map.of("email", p.email(), "password", "wrong-password-123"), 401);
        JsonNode unknown = call(post("/api/v1/auth/login"), null,
                Map.of("email", "nobody-" + p.userId() + "@example.test", "password", PASSWORD), 401);
        assertThat(wrongPw.get("detail")).isEqualTo(unknown.get("detail"));
        call(post("/api/v1/auth/login"), null, Map.of("email", p.email(), "password", PASSWORD), 200);
    }

    @Test
    void refreshRotatesAndReuseRevokesWholeChain() throws Exception {
        Parent p = registerParent();
        JsonNode rotated = call(post("/api/v1/auth/refresh"), null, Map.of("refreshToken", p.refreshToken()), 200);
        String newRefresh = rotated.get("refreshToken").asText();
        assertThat(newRefresh).isNotEqualTo(p.refreshToken());

        // Replaying the old token signals theft: it fails and the newer token is revoked too.
        call(post("/api/v1/auth/refresh"), null, Map.of("refreshToken", p.refreshToken()), 401);
        call(post("/api/v1/auth/refresh"), null, Map.of("refreshToken", newRefresh), 401);
    }

    @Test
    void logoutRevokesRefreshToken() throws Exception {
        Parent p = registerParent();
        call(post("/api/v1/auth/logout"), null, Map.of("refreshToken", p.refreshToken()), 204);
        call(post("/api/v1/auth/refresh"), null, Map.of("refreshToken", p.refreshToken()), 401);
    }

    @Test
    void loginIsRateLimitedPerEmail() throws Exception {
        Parent p = registerParent();
        Map<String, String> bad = Map.of("email", p.email(), "password", "wrong-password-123");
        for (int i = 0; i < 5; i++) {
            call(post("/api/v1/auth/login"), null, bad, 401);
        }
        JsonNode err = call(post("/api/v1/auth/login"), null, bad, 429);
        assertThat(err.get("code").asText()).isEqualTo("RATE_LIMITED");
    }

    @Test
    void protectedEndpointsRequireAValidToken() throws Exception {
        call(get("/api/v1/me"), null, null, 401);
        call(get("/api/v1/me"), "not.a.jwt", null, 401);
    }
}
