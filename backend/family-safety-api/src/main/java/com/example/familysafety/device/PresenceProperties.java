package com.example.familysafety.device;

import java.time.Duration;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.validation.annotation.Validated;

/**
 * @param heartbeatInterval how often a device is asked to report while sharing status
 * @param offlineAfter      a device not heard from for this long is shown offline (must exceed the interval)
 * @param telemetryRetention how long status history is kept
 * @param backgroundInterval how often a device reports while its app is closed (Android allows 15 min at best)
 * @param backgroundOfflineAfter silence tolerated for a background-reporting device (Doze can delay runs)
 */
@Validated
@ConfigurationProperties(prefix = "familysafety.presence")
public record PresenceProperties(Duration heartbeatInterval, Duration offlineAfter, Duration telemetryRetention,
                                 Duration backgroundInterval, Duration backgroundOfflineAfter) {

    public PresenceProperties {
        if (offlineAfter.compareTo(heartbeatInterval.multipliedBy(2)) < 0) {
            throw new IllegalArgumentException("offline-after must be at least twice heartbeat-interval");
        }
        if (backgroundOfflineAfter.compareTo(backgroundInterval.multipliedBy(2)) < 0) {
            throw new IllegalArgumentException("background-offline-after must be at least twice background-interval");
        }
    }
}
