package com.example.familysafety.identity.email;

import java.time.Duration;
import org.springframework.boot.context.properties.ConfigurationProperties;

@ConfigurationProperties(prefix = "familysafety.email-verification")
public record EmailVerificationProperties(Duration codeTtl, int maxAttempts) {
}
