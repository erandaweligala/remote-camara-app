package com.example.familysafety.device;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;
import java.util.UUID;

@Entity
@Table(name = "devices")
public class Device {

    public enum Platform { ANDROID, IOS }

    /** PENDING_CONFIRMATION until a parent confirms the pairing; REVOKED is terminal. */
    public enum Status { PENDING_CONFIRMATION, ACTIVE, REVOKED }

    @Id
    private UUID id;

    @Column(name = "family_id", nullable = false)
    private UUID familyId;

    @Column(name = "child_profile_id", nullable = false)
    private UUID childProfileId;

    @Column(name = "pairing_request_id")
    private UUID pairingRequestId;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false)
    private Platform platform;

    @Column(name = "device_name", nullable = false)
    private String deviceName;

    @Column(name = "device_model")
    private String deviceModel;

    @Column(name = "app_version")
    private String appVersion;

    @Enumerated(EnumType.STRING)
    @Column(name = "device_status", nullable = false)
    private Status status;

    @Column(name = "last_seen_at")
    private Instant lastSeenAt;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    @Column(name = "confirmed_at")
    private Instant confirmedAt;

    @Column(name = "revoked_at")
    private Instant revokedAt;

    protected Device() {
    }

    public Device(UUID familyId, UUID childProfileId, UUID pairingRequestId, Platform platform, String deviceName,
                  String deviceModel, String appVersion, Instant now) {
        this.id = UUID.randomUUID();
        this.familyId = familyId;
        this.childProfileId = childProfileId;
        this.pairingRequestId = pairingRequestId;
        this.platform = platform;
        this.deviceName = deviceName;
        this.deviceModel = deviceModel;
        this.appVersion = appVersion;
        this.status = Status.PENDING_CONFIRMATION;
        this.createdAt = now;
        this.lastSeenAt = now;
    }

    public void confirm(Instant now) {
        if (status != Status.PENDING_CONFIRMATION) {
            throw new IllegalStateException("Device is " + status);
        }
        status = Status.ACTIVE;
        confirmedAt = now;
    }

    /** @return true if this call revoked the device, false if it was already revoked. */
    public boolean revoke(Instant now) {
        if (status == Status.REVOKED) {
            return false;
        }
        status = Status.REVOKED;
        revokedAt = now;
        return true;
    }

    public UUID getId() { return id; }
    public UUID getFamilyId() { return familyId; }
    public UUID getChildProfileId() { return childProfileId; }
    public Platform getPlatform() { return platform; }
    public String getDeviceName() { return deviceName; }
    public String getDeviceModel() { return deviceModel; }
    public String getAppVersion() { return appVersion; }
    public Status getStatus() { return status; }
    public Instant getLastSeenAt() { return lastSeenAt; }
    public Instant getCreatedAt() { return createdAt; }
    public Instant getConfirmedAt() { return confirmedAt; }
    public Instant getRevokedAt() { return revokedAt; }
}
