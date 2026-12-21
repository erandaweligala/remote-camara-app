package com.example.familysafety.identity;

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

    public record MeResponse(UUID id, String email, String displayName, boolean emailVerified, boolean mfaEnabled) { }
}
