package com.example.familysafety.pairing;

import java.time.Duration;
import org.springframework.boot.context.properties.ConfigurationProperties;

@ConfigurationProperties(prefix = "familysafety.pairing")
public record PairingProperties(Duration tokenTtl) {

    public PairingProperties {
        if (tokenTtl == null || tokenTtl.isNegative() || tokenTtl.isZero() || tokenTtl.toMinutes() > 15) {
            throw new IllegalStateException("familysafety.pairing.token-ttl must be between 1s and 15m");
        }
    }
}
