package com.example.familysafety.rules;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;
import java.time.LocalTime;
import java.util.UUID;

/** One downtime window on one day of the week, in the phone's local time. */
@Entity
@Table(name = "downtime_schedules")
public class DowntimeSchedule {

    @Id
    private UUID id;

    @Column(name = "device_id", nullable = false)
    private UUID deviceId;

    @Column(name = "day_of_week", nullable = false)
    private short dayOfWeek;

    @Column(name = "start_time", nullable = false)
    private LocalTime startTime;

    @Column(name = "end_time", nullable = false)
    private LocalTime endTime;

    @Column(name = "timezone")
    private String timezone;

    @Column(nullable = false)
    private boolean enabled;

    @Column(name = "updated_by")
    private UUID updatedBy;

    @Column(name = "updated_at", nullable = false)
    private Instant updatedAt;

    protected DowntimeSchedule() {
    }

    public DowntimeSchedule(UUID deviceId, int dayOfWeek, LocalTime start, LocalTime end, String timezone,
                            boolean enabled, UUID by, Instant now) {
        this.id = UUID.randomUUID();
        this.deviceId = deviceId;
        this.dayOfWeek = (short) dayOfWeek;
        this.startTime = start;
        this.endTime = end;
        this.timezone = timezone;
        this.enabled = enabled;
        this.updatedBy = by;
        this.updatedAt = now;
    }

    public int getDayOfWeek() { return dayOfWeek; }
    public LocalTime getStartTime() { return startTime; }
    public LocalTime getEndTime() { return endTime; }
    public boolean isEnabled() { return enabled; }
    public Instant getUpdatedAt() { return updatedAt; }
}
