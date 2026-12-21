package com.example.familysafety.common.security;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.Base64;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.validation.annotation.Validated;

@Validated
@ConfigurationProperties(prefix = "familysafety.security")
public record SecurityProperties(
        @NotBlank String jwtSecret,
        @NotBlank String jwtIssuer,
        @NotNull Duration accessTokenTtl,
        @NotNull Duration refreshTokenTtl,
        @NotNull Duration deviceCredentialTtl,
        @NotNull Duration stepUpMaxAge,
        @NotBlank String dataEncryptionKey) {

    public SecurityProperties {
        if (jwtSecret == null || jwtSecret.getBytes(StandardCharsets.UTF_8).length < 32) {
            throw new IllegalStateException(
                    "familysafety.security.jwt-secret (JWT_SECRET) must be set and at least 32 bytes long");
        }
        if (decodedKeyLength(dataEncryptionKey) != 32) {
            throw new IllegalStateException("familysafety.security.data-encryption-key (DATA_ENCRYPTION_KEY) "
                    + "must be the base64 encoding of exactly 32 random bytes");
        }
    }

    private static int decodedKeyLength(String base64) {
        if (base64 == null || base64.isBlank()) {
            return 0;
        }
        try {
            return Base64.getDecoder().decode(base64).length;
        } catch (IllegalArgumentException e) {
            return 0;
        }
    }
}
