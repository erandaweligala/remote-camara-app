package com.example.familysafety.identity;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import com.example.familysafety.IntegrationTest;
import com.example.familysafety.common.security.TokenService;
import com.example.familysafety.identity.mfa.Totp;
import com.fasterxml.jackson.databind.JsonNode;
import java.time.Duration;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.jdbc.core.JdbcTemplate;

class MfaAndVerificationIT extends IntegrationTest {

    @Autowired
    JdbcTemplate jdbc;

    @Autowired
    TokenService tokens;

    private String staleToken(UUID userId) {
        return tokens.issueParentAccessToken(userId, clock.instant().minus(Duration.ofMinutes(10)), List.of("pwd"))
                .token();
    }

    private String totp(String secret) {
        return Totp.code(Totp.base32Decode(secret), Totp.step(clock.instant().getEpochSecond()), 6);
    }

    private void nextTotpStep() {
        clock.advance(Duration.ofSeconds(Totp.PERIOD_SECONDS));
    }

    /** Enables MFA for a fresh parent; returns [secret, firstRecoveryCode]. */
    private String[] enableMfa(Parent p) throws Exception {
        JsonNode setup = call(post("/api/v1/auth/mfa/totp/setup"), p.accessToken(), null, 200);
        String secret = setup.get("secret").asText();
        JsonNode codes = call(post("/api/v1/auth/mfa/totp/confirm"), p.accessToken(), Map.of("code", totp(secret)), 200);
        nextTotpStep();
        return new String[] {secret, codes.get("recoveryCodes").get(0).asText()};
    }

    @Test
    void registrationEmailsACodeThatVerifiesTheAddress() throws Exception {
        Parent p = registerUnverifiedParent();
        assertThat(call(get("/api/v1/me"), p.accessToken(), null, 200).get("emailVerified").asBoolean()).isFalse();
        assertThat(mail.to(p.email())).hasSize(1);
        assertThat(mail.to(p.email()).getFirst().subject()).contains("verification code");

        call(post("/api/v1/auth/email/verify"), p.accessToken(), Map.of("code", mail.latestCodeFor(p.email())), 204);
        assertThat(call(get("/api/v1/me"), p.accessToken(), null, 200).get("emailVerified").asBoolean()).isTrue();
    }

    @Test
    void verificationCodeLocksAfterTooManyWrongAttemptsAndResendRetiresOldCode() throws Exception {
        Parent p = registerUnverifiedParent();
        String first = mail.latestCodeFor(p.email());
        String wrong = first.equals("000000") ? "111111" : "000000";
        for (int i = 0; i < 5; i++) {
            call(post("/api/v1/auth/email/verify"), p.accessToken(), Map.of("code", wrong), 400);
        }
        call(post("/api/v1/auth/email/verify"), p.accessToken(), Map.of("code", first), 400);

        call(post("/api/v1/auth/email/verification"), p.accessToken(), null, 202);
        String second = mail.latestCodeFor(p.email());
        if (!second.equals(first)) {
            call(post("/api/v1/auth/email/verify"), p.accessToken(), Map.of("code", first), 400);
        }
        call(post("/api/v1/auth/email/verify"), p.accessToken(), Map.of("code", second), 204);
    }

    @Test
    void expiredVerificationCodeIsRejected() throws Exception {
        Parent p = registerUnverifiedParent();
        clock.advance(Duration.ofMinutes(16));
        JsonNode err = call(post("/api/v1/auth/email/verify"), p.accessToken(),
                Map.of("code", mail.latestCodeFor(p.email())), 400);
        assertThat(err.get("code").asText()).isEqualTo("VERIFICATION_CODE_INVALID");
    }

    @Test
    void pairingRequiresVerifiedEmail() throws Exception {
        Parent p = registerUnverifiedParent();
        UUID family = createFamily(p);
        UUID child = createChild(p, family);
        JsonNode err = call(post("/api/v1/families/" + family + "/pairing-requests"), p.accessToken(),
                Map.of("childProfileId", child.toString()), 403);
        assertThat(err.get("code").asText()).isEqualTo("EMAIL_NOT_VERIFIED");
    }

    @Test
    void pairingRequiresRecentAuthenticationAndPasswordStepUpGrantsIt() throws Exception {
        Parent p = registerParent();
        UUID family = createFamily(p);
        UUID child = createChild(p, family);
        String stale = staleToken(p.userId());

        JsonNode err = call(post("/api/v1/families/" + family + "/pairing-requests"), stale,
                Map.of("childProfileId", child.toString()), 403);
        assertThat(err.get("code").asText()).isEqualTo("STEP_UP_REQUIRED");

        call(post("/api/v1/auth/step-up"), stale, Map.of("password", "wrong-password-123"), 401);
        String fresh = call(post("/api/v1/auth/step-up"), stale, Map.of("password", PASSWORD), 200)
                .get("accessToken").asText();
        call(post("/api/v1/families/" + family + "/pairing-requests"), fresh,
                Map.of("childProfileId", child.toString()), 201);
    }

    @Test
    void refreshingDoesNotCountAsReauthentication() throws Exception {
        Parent p = registerParent();
        UUID family = createFamily(p);
        UUID child = createChild(p, family);
        clock.advance(Duration.ofMinutes(6));
        String refreshed = call(post("/api/v1/auth/refresh"), null, Map.of("refreshToken", p.refreshToken()), 200)
                .get("accessToken").asText();
        call(post("/api/v1/families/" + family + "/pairing-requests"), refreshed,
                Map.of("childProfileId", child.toString()), 403);
    }

    @Test
    void mfaSetupRequiresRecentAuthAndAValidCode() throws Exception {
        Parent p = registerParent();
        call(post("/api/v1/auth/mfa/totp/setup"), staleToken(p.userId()), null, 403);
        call(post("/api/v1/auth/mfa/totp/confirm"), p.accessToken(), Map.of("code", "123456"), 409); // not started

        JsonNode setup = call(post("/api/v1/auth/mfa/totp/setup"), p.accessToken(), null, 200);
        String secret = setup.get("secret").asText();
        assertThat(setup.get("otpauthUri").asText())
                .startsWith("otpauth://totp/Family%20Safety:").contains("secret=" + secret).contains("issuer=");

        String wrong = totp(secret).equals("000000") ? "111111" : "000000";
        call(post("/api/v1/auth/mfa/totp/confirm"), p.accessToken(), Map.of("code", wrong), 401);
        JsonNode codes = call(post("/api/v1/auth/mfa/totp/confirm"), p.accessToken(), Map.of("code", totp(secret)), 200);
        assertThat(codes.get("recoveryCodes")).hasSize(10);
        assertThat(call(get("/api/v1/me"), p.accessToken(), null, 200).get("mfaEnabled").asBoolean()).isTrue();

        String stored = jdbc.queryForObject("select totp_secret_enc from users where id = ?", String.class, p.userId());
        assertThat(stored).startsWith("v1:").doesNotContain(secret);
        call(post("/api/v1/auth/mfa/totp/setup"), p.accessToken(), null, 409);
    }

    @Test
    void mfaLoginNeedsSecondFactorAndRejectsReplayedCode() throws Exception {
        Parent p = registerParent();
        JsonNode setup = call(post("/api/v1/auth/mfa/totp/setup"), p.accessToken(), null, 200);
        String secret = setup.get("secret").asText();
        String confirmCode = totp(secret);
        call(post("/api/v1/auth/mfa/totp/confirm"), p.accessToken(), Map.of("code", confirmCode), 200);

        JsonNode login = call(post("/api/v1/auth/login"), null, Map.of("email", p.email(), "password", PASSWORD), 200);
        assertThat(login.get("status").asText()).isEqualTo("MFA_REQUIRED");
        assertThat(login.has("accessToken")).isFalse();
        String challenge = login.get("mfaChallengeToken").asText();

        // The code used to confirm setup cannot be used again.
        call(post("/api/v1/auth/mfa/verify"), null, Map.of("challengeToken", challenge, "code", confirmCode), 401);
        nextTotpStep();
        JsonNode tokensJson = call(post("/api/v1/auth/mfa/verify"), null,
                Map.of("challengeToken", challenge, "code", totp(secret)), 200);
        assertThat(tokensJson.get("accessToken").asText()).isNotBlank();
        // The challenge is single-use.
        nextTotpStep();
        call(post("/api/v1/auth/mfa/verify"), null, Map.of("challengeToken", challenge, "code", totp(secret)), 401);
    }

    @Test
    void mfaChallengeLocksAfterTooManyWrongCodes() throws Exception {
        Parent p = registerParent();
        String secret = enableMfa(p)[0];
        String challenge = call(post("/api/v1/auth/login"), null, Map.of("email", p.email(), "password", PASSWORD), 200)
                .get("mfaChallengeToken").asText();
        String wrong = totp(secret).equals("000000") ? "111111" : "000000";
        for (int i = 0; i < 5; i++) {
            call(post("/api/v1/auth/mfa/verify"), null, Map.of("challengeToken", challenge, "code", wrong), 401);
        }
        JsonNode err = call(post("/api/v1/auth/mfa/verify"), null,
                Map.of("challengeToken", challenge, "code", totp(secret)), 401);
        assertThat(err.get("code").asText()).isEqualTo("MFA_CHALLENGE_INVALID");
    }

    @Test
    void recoveryCodeWorksOnceForLoginAndStepUp() throws Exception {
        Parent p = registerParent();
        String recovery = enableMfa(p)[1];
        String challenge = call(post("/api/v1/auth/login"), null, Map.of("email", p.email(), "password", PASSWORD), 200)
                .get("mfaChallengeToken").asText();
        call(post("/api/v1/auth/mfa/verify"), null,
                Map.of("challengeToken", challenge, "code", recovery.toLowerCase()), 200);

        // Already used: rejected for step-up too.
        call(post("/api/v1/auth/step-up"), staleToken(p.userId()), Map.of("code", recovery), 401);
    }

    @Test
    void mfaUsersStepUpWithACodeNotAPassword() throws Exception {
        Parent p = registerParent();
        String secret = enableMfa(p)[0];
        String stale = staleToken(p.userId());
        JsonNode err = call(post("/api/v1/auth/step-up"), stale, Map.of("password", PASSWORD), 401);
        assertThat(err.get("code").asText()).isEqualTo("MFA_CODE_INVALID");

        String fresh = call(post("/api/v1/auth/step-up"), stale, Map.of("code", totp(secret)), 200)
                .get("accessToken").asText();
        call(post("/api/v1/auth/mfa/disable"), stale, null, 403);
        call(post("/api/v1/auth/mfa/disable"), fresh, null, 204);

        JsonNode login = call(post("/api/v1/auth/login"), null, Map.of("email", p.email(), "password", PASSWORD), 200);
        assertThat(login.get("status").asText()).isEqualTo("AUTHENTICATED");
        Integer codesLeft = jdbc.queryForObject("select count(*) from mfa_recovery_codes where user_id = ?",
                Integer.class, p.userId());
        assertThat(codesLeft).isZero();
    }

    @Test
    void regeneratingRecoveryCodesInvalidatesOldOnes() throws Exception {
        Parent p = registerParent();
        String[] mfa = enableMfa(p);
        JsonNode fresh = call(post("/api/v1/auth/mfa/recovery-codes"), p.accessToken(), null, 200);
        assertThat(fresh.get("recoveryCodes")).hasSize(10);
        call(post("/api/v1/auth/step-up"), staleToken(p.userId()), Map.of("code", mfa[1]), 401);
        call(post("/api/v1/auth/step-up"), staleToken(p.userId()),
                Map.of("code", fresh.get("recoveryCodes").get(0).asText()), 200);
    }

    @Test
    void securityEventsAreAuditedWithoutSecrets() throws Exception {
        Parent p = registerParent();
        String[] mfa = enableMfa(p);
        call(post("/api/v1/auth/step-up"), staleToken(p.userId()), Map.of("code", mfa[1]), 200);

        List<String> types = new ArrayList<>(jdbc.queryForList(
                "select event_type from audit_events where actor_id = ? order by created_at", String.class, p.userId()));
        assertThat(types).contains("EMAIL_VERIFIED", "MFA_ENABLED", "MFA_RECOVERY_CODE_USED", "STEP_UP_COMPLETED");
        String metadata = String.join(" ", jdbc.queryForList(
                "select metadata::text from audit_events where actor_id = ?", String.class, p.userId()));
        assertThat(metadata).doesNotContain(mfa[0]).doesNotContain(mfa[1]);
    }
}
