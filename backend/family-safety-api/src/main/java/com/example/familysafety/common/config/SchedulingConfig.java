package com.example.familysafety.common.config;

import com.example.familysafety.device.PresenceSweeper;
import com.example.familysafety.usage.UsageService;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.context.annotation.Configuration;
import org.springframework.scheduling.annotation.EnableScheduling;
import org.springframework.scheduling.annotation.Scheduled;

/** Background jobs. Disabled in tests, which call the jobs directly with a controlled clock. */
@Configuration
@EnableScheduling
@ConditionalOnProperty(name = "familysafety.scheduling.enabled", havingValue = "true", matchIfMissing = true)
public class SchedulingConfig {

    private final PresenceSweeper sweeper;
    private final UsageService usage;

    public SchedulingConfig(PresenceSweeper sweeper, UsageService usage) {
        this.sweeper = sweeper;
        this.usage = usage;
    }

    @Scheduled(fixedDelayString = "${familysafety.presence.sweep-interval:PT30S}")
    void presenceSweep() {
        sweeper.markSilentDevicesOffline();
    }

    @Scheduled(fixedDelayString = "PT6H", initialDelayString = "PT5M")
    void telemetryRetention() {
        sweeper.deleteExpiredTelemetry();
    }

    @Scheduled(fixedDelayString = "PT6H", initialDelayString = "PT7M")
    void usageRetention() {
        usage.deleteExpired();
    }
}
