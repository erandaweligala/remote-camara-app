package com.example.familysafety.rules;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;
import java.util.UUID;

/** A parent's daily screen-time limit for one device. Shown and reminded on the phone; not enforced. */
@Entity
@Table(name = "screen_time_rules")
public class ScreenTimeRule {

    @Id
    private UUID id;

    @Column(name = "device_id", nullable = false, unique = true)
    private UUID deviceId;

    @Column(name = "daily_limit_minutes", nullable = false)
    private int dailyLimitMinutes;

    @Column(name = "timezone")
    private String timezone;

    @Column(nullable = false)
    private boolean enabled;

    @Column(name = "updated_by")
    private UUID updatedBy;

    @Column(name = "updated_at", nullable = false)
    private Instant updatedAt;

    protected ScreenTimeRule() {
    }

    public ScreenTimeRule(UUID deviceId) {
        this.id = UUID.randomUUID();
        this.deviceId = deviceId;
    }

    public void update(boolean enabled, int dailyLimitMinutes, String timezone, UUID by, Instant now) {
        this.enabled = enabled;
        this.dailyLimitMinutes = dailyLimitMinutes;
        this.timezone = timezone;
        this.updatedBy = by;
        this.updatedAt = now;
    }

    public UUID getDeviceId() { return deviceId; }
    public int getDailyLimitMinutes() { return dailyLimitMinutes; }
    public boolean isEnabled() { return enabled; }
    public Instant getUpdatedAt() { return updatedAt; }
}
