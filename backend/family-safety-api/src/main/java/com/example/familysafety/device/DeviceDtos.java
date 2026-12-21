package com.example.familysafety.device;

import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.time.Instant;
import java.util.List;
import java.util.UUID;

public final class DeviceDtos {

    private DeviceDtos() {
    }

    /** How a capability is currently available on a device, as shown to parent and child (spec §9.4). */
    public enum CapabilityState { AVAILABLE, PERMISSION_REQUIRED, UNSUPPORTED, OFFLINE, PAUSED_BY_CHILD }

    public record CapabilityView(Capability capability, CapabilityState state) { }

    public record BatteryView(int percent, boolean charging, Instant recordedAt) { }

    public record NetworkView(Device.NetworkType type, Instant recordedAt) { }

    /**
     * What is known about a device right now. {@code online} is false once the device has not been heard from
     * for {@code offlineAfterSeconds}, even before the background sweep runs, so stale data is never "live".
     */
    public record DeviceStatusResponse(
            UUID deviceId,
            boolean online,
            Instant lastSeenAt,
            BatteryView battery,
            NetworkView network,
            List<CapabilityView> capabilities,
            long heartbeatIntervalSeconds,
            long offlineAfterSeconds) {
    }

    public record DeviceResponse(
            UUID id,
            UUID familyId,
            UUID childProfileId,
            Device.Platform platform,
            String deviceName,
            String deviceModel,
            String appVersion,
            Device.Status status,
            Instant lastSeenAt,
            Instant createdAt,
            Instant confirmedAt,
            Instant revokedAt,
            boolean online,
            BatteryView battery,
            NetworkView network,
            List<CapabilityView> capabilities) {

        static DeviceResponse of(Device d, DeviceStatusResponse s) {
            return new DeviceResponse(d.getId(), d.getFamilyId(), d.getChildProfileId(), d.getPlatform(),
                    d.getDeviceName(), d.getDeviceModel(), d.getAppVersion(), d.getStatus(), d.getLastSeenAt(),
                    d.getCreatedAt(), d.getConfirmedAt(), d.getRevokedAt(), s.online(), s.battery(), s.network(),
                    s.capabilities());
        }
    }

    public record HeartbeatRequest(@Size(max = 32) String appVersion) { }

    public record TelemetryRequest(
            @NotNull @Min(0) @Max(100) Integer batteryPercent,
            @NotNull Boolean charging,
            @NotNull Device.NetworkType networkType,
            Instant recordedAt) {
    }

    public record SharingRequest(@NotNull Capability capability, @NotNull Boolean paused) { }
}
