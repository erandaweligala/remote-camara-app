package com.example.familysafety.device;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;
import java.util.UUID;

/** One status reading from a device. History is kept for {@code familysafety.telemetry.retention}. */
@Entity
@Table(name = "device_telemetry")
public class DeviceTelemetry {

    @Id
    private UUID id;

    @Column(name = "device_id", nullable = false)
    private UUID deviceId;

    @Column(name = "battery_percent", nullable = false)
    private short batteryPercent;

    @Column(name = "is_charging", nullable = false)
    private boolean charging;

    @Enumerated(EnumType.STRING)
    @Column(name = "network_type", nullable = false)
    private Device.NetworkType networkType;

    @Column(name = "recorded_at", nullable = false)
    private Instant recordedAt;

    @Column(name = "received_at", nullable = false)
    private Instant receivedAt;

    protected DeviceTelemetry() {
    }

    public DeviceTelemetry(UUID deviceId, int batteryPercent, boolean charging, Device.NetworkType networkType,
                           Instant recordedAt, Instant receivedAt) {
        this.id = UUID.randomUUID();
        this.deviceId = deviceId;
        this.batteryPercent = (short) batteryPercent;
        this.charging = charging;
        this.networkType = networkType;
        this.recordedAt = recordedAt;
        this.receivedAt = receivedAt;
    }
}
