package com.example.familysafety.device;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;
import java.util.UUID;

/** Only the SHA-256 hash of a device credential is stored; the raw value is shown to the device once. */
@Entity
@Table(name = "device_credentials")
public class DeviceCredential {

    @Id
    private UUID id;

    @Column(name = "device_id", nullable = false)
    private UUID deviceId;

    @Column(name = "credential_hash", nullable = false)
    private String credentialHash;

    @Column(name = "expires_at", nullable = false)
    private Instant expiresAt;

    @Column(name = "revoked_at")
    private Instant revokedAt;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    protected DeviceCredential() {
    }

    public DeviceCredential(UUID deviceId, String credentialHash, Instant expiresAt, Instant now) {
        this.id = UUID.randomUUID();
        this.deviceId = deviceId;
        this.credentialHash = credentialHash;
        this.expiresAt = expiresAt;
        this.createdAt = now;
    }

    public boolean isUsable(Instant now) {
        return revokedAt == null && expiresAt.isAfter(now);
    }

    public UUID getDeviceId() { return deviceId; }
    public Instant getExpiresAt() { return expiresAt; }
}
