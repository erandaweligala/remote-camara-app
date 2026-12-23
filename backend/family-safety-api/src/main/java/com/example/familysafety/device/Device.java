package com.example.familysafety.device;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import org.hibernate.annotations.JdbcTypeCode;
import org.hibernate.type.SqlTypes;

@Entity
@Table(name = "devices")
public class Device {

    public enum Platform { ANDROID, IOS }

    public enum NetworkType { WIFI, CELLULAR, ETHERNET, NONE, OTHER }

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

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "consented_capabilities", nullable = false, columnDefinition = "jsonb")
    private List<Capability> consentedCapabilities = new ArrayList<>();

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "paused_capabilities", nullable = false, columnDefinition = "jsonb")
    private List<Capability> pausedCapabilities = new ArrayList<>();

    // Presence and the latest status snapshot are written by DeviceRepository's conditional updates, never through
    // the entity, so concurrent heartbeats and the offline sweep cannot overwrite each other.
    @Column(nullable = false, insertable = false, updatable = false)
    private boolean online;

    @Column(name = "background_reporting", nullable = false)
    private boolean backgroundReporting;

    /** Null until the phone reports it; Android's Usage Access is granted by the child in system settings. */
    @Column(name = "usage_access_granted")
    private Boolean usageAccessGranted;

    @Column(name = "timezone")
    private String timezone;

    @Column(name = "battery_percent", insertable = false, updatable = false)
    private Short batteryPercent;

    @Column(name = "is_charging", insertable = false, updatable = false)
    private Boolean charging;

    @Enumerated(EnumType.STRING)
    @Column(name = "network_type", insertable = false, updatable = false)
    private NetworkType networkType;

    @Column(name = "telemetry_recorded_at", insertable = false, updatable = false)
    private Instant telemetryRecordedAt;

    protected Device() {
    }

    public Device(UUID familyId, UUID childProfileId, UUID pairingRequestId, Platform platform, String deviceName,
                  String deviceModel, String appVersion, List<Capability> consentedCapabilities, Instant now) {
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
        this.consentedCapabilities = new ArrayList<>(consentedCapabilities);
    }

    /** The child turns reporting while the app is closed on or off. @return true if it changed. */
    public boolean setBackgroundReporting(boolean enabled) {
        if (backgroundReporting == enabled) {
            return false;
        }
        backgroundReporting = enabled;
        return true;
    }

    /** @return true if the reported Usage Access state changed. */
    public boolean reportUsageAccess(boolean granted) {
        if (Boolean.valueOf(granted).equals(usageAccessGranted)) {
            return false;
        }
        usageAccessGranted = granted;
        return true;
    }

    public void reportTimezone(String zoneId) {
        timezone = zoneId;
    }

    public void reportAppVersion(String version) {
        if (version != null && !version.isBlank()) {
            appVersion = version.trim();
        }
    }

    public boolean hasConsented(Capability capability) {
        return consentedCapabilities.contains(capability);
    }

    public boolean isPaused(Capability capability) {
        return pausedCapabilities.contains(capability);
    }

    /** Consented and not paused by the child. */
    public boolean isSharing(Capability capability) {
        return hasConsented(capability) && !isPaused(capability);
    }

    /** The child pauses or resumes sharing one capability. @return true if anything changed. */
    public boolean setPaused(Capability capability, boolean paused) {
        if (!hasConsented(capability) || paused == isPaused(capability)) {
            return false;
        }
        List<Capability> next = new ArrayList<>(pausedCapabilities);
        if (paused) {
            next.add(capability);
        } else {
            next.remove(capability);
        }
        pausedCapabilities = next;
        return true;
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
    public List<Capability> getConsentedCapabilities() { return List.copyOf(consentedCapabilities); }
    public List<Capability> getPausedCapabilities() { return List.copyOf(pausedCapabilities); }
    public boolean isOnline() { return online; }
    public boolean isBackgroundReporting() { return backgroundReporting; }
    public boolean isUsageAccessGranted() { return Boolean.TRUE.equals(usageAccessGranted); }
    public String getTimezone() { return timezone; }
    public Short getBatteryPercent() { return batteryPercent; }
    public Boolean getCharging() { return charging; }
    public NetworkType getNetworkType() { return networkType; }
    public Instant getTelemetryRecordedAt() { return telemetryRecordedAt; }
}
