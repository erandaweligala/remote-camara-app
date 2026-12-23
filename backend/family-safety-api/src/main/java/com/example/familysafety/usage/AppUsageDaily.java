package com.example.familysafety.usage;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;
import java.time.LocalDate;
import java.util.UUID;

/** Time one app spent in the foreground on one local day, as Android reported it to the child's phone. */
@Entity
@Table(name = "app_usage_daily")
public class AppUsageDaily {

    @Id
    private UUID id;

    @Column(name = "device_id", nullable = false)
    private UUID deviceId;

    @Column(name = "package_name", nullable = false)
    private String packageName;

    @Column(name = "app_label", nullable = false)
    private String appLabel;

    @Column(name = "usage_date", nullable = false)
    private LocalDate usageDate;

    @Column(name = "foreground_seconds", nullable = false)
    private long foregroundSeconds;

    @Column(name = "recorded_at", nullable = false)
    private Instant recordedAt;

    protected AppUsageDaily() {
    }

    public AppUsageDaily(UUID deviceId, String packageName, String appLabel, LocalDate usageDate,
                         long foregroundSeconds, Instant recordedAt) {
        this.id = UUID.randomUUID();
        this.deviceId = deviceId;
        this.packageName = packageName;
        this.appLabel = appLabel;
        this.usageDate = usageDate;
        this.foregroundSeconds = foregroundSeconds;
        this.recordedAt = recordedAt;
    }

    public String getPackageName() { return packageName; }
    public String getAppLabel() { return appLabel; }
    public LocalDate getUsageDate() { return usageDate; }
    public long getForegroundSeconds() { return foregroundSeconds; }
    public Instant getRecordedAt() { return recordedAt; }
}
