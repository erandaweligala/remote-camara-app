package com.example.familysafety.usage;

import java.time.Duration;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.validation.annotation.Validated;

/**
 * @param retention   how long daily summaries are kept
 * @param uploadDays  how many past local days (including today) a phone may send or correct
 * @param maxRangeDays the longest range a parent can read in one call
 */
@Validated
@ConfigurationProperties(prefix = "familysafety.usage")
public record UsageProperties(Duration retention, int uploadDays, int maxRangeDays) {

    public UsageProperties {
        if (retention == null || retention.isNegative() || retention.isZero()) {
            throw new IllegalArgumentException("familysafety.usage.retention must be positive");
        }
        if (uploadDays < 1 || maxRangeDays < 1) {
            throw new IllegalArgumentException("familysafety.usage upload-days and max-range-days must be >= 1");
        }
    }
}
