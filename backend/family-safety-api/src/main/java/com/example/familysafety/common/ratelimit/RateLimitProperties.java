package com.example.familysafety.common.ratelimit;

import org.springframework.boot.context.properties.ConfigurationProperties;

@ConfigurationProperties(prefix = "familysafety.rate-limit")
public record RateLimitProperties(
        int loginPerMinute,
        int registerPerHour,
        int pairingCreatePerHour,
        int pairingRedeemPerMinute,
        int emailVerificationSendPerHour,
        int mfaVerifyPerMinute,
        int stepUpPerMinute,
        int deviceReportPerMinute,
        int pushTokenPerHour,
        int usageUploadPerHour) {
}
