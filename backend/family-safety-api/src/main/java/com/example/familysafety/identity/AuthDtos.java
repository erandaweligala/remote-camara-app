package com.example.familysafety.identity;

import com.fasterxml.jackson.annotation.JsonInclude;
import jakarta.validation.constraints.Email;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;
import java.time.Instant;
import java.util.UUID;

public final class AuthDtos {

    private AuthDtos() {
    }

    public record RegisterRequest(
            @NotBlank @Email @Size(max = 320) String email,
            @NotBlank @Size(min = 12, max = 128, message = "must be 12-128 characters") String password,
            @NotBlank @Size(max = 100) String displayName) { }

    public record LoginRequest(
            @NotBlank @Email @Size(max = 320) String email,
            @NotBlank @Size(max = 128) String password) { }

    public record RefreshRequest(@NotBlank @Size(max = 200) String refreshToken) { }

    public record TokenResponse(
            String accessToken,
            Instant accessTokenExpiresAt,
            String refreshToken,
            Instant refreshTokenExpiresAt,
            String tokenType) {

        public static TokenResponse bearer(String access, Instant accessExp, String refresh, Instant refreshExp) {
            return new TokenResponse(access, accessExp, refresh, refreshExp, "Bearer");
        }
    }

    /**
     * Login result. {@code AUTHENTICATED}: token fields are set. {@code MFA_REQUIRED}: exchange
     * {@code mfaChallengeToken} and a code at {@code /auth/mfa/verify}.
     */
    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record LoginResponse(
            String status,
            String accessToken,
            Instant accessTokenExpiresAt,
            String refreshToken,
            Instant refreshTokenExpiresAt,
            String tokenType,
            String mfaChallengeToken,
            Instant mfaChallengeExpiresAt) {

        static LoginResponse authenticated(TokenResponse t) {
            return new LoginResponse("AUTHENTICATED", t.accessToken(), t.accessTokenExpiresAt(), t.refreshToken(),
                    t.refreshTokenExpiresAt(), t.tokenType(), null, null);
        }

        static LoginResponse mfaRequired(String challengeToken, Instant expiresAt) {
            return new LoginResponse("MFA_REQUIRED", null, null, null, null, null, challengeToken, expiresAt);
        }
    }

    /** Re-authentication for a sensitive action: password if MFA is off, otherwise an MFA code. */
    public record StepUpRequest(@Size(max = 128) String password, @Size(max = 32) String code) { }

    public record AccessTokenResponse(String accessToken, Instant accessTokenExpiresAt, String tokenType) { }

    public record EmailCodeRequest(@NotBlank @Size(max = 12) String code) { }

    public record MeResponse(UUID id, String email, String displayName, boolean emailVerified, boolean mfaEnabled) { }
}
