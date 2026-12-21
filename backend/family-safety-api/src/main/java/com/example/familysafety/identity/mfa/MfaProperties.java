package com.example.familysafety.identity.mfa;

import java.time.Duration;
import org.springframework.boot.context.properties.ConfigurationProperties;

@ConfigurationProperties(prefix = "familysafety.mfa")
public record MfaProperties(String issuer, Duration challengeTtl, int maxAttempts) {
}
