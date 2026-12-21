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
     * What is known about a device right now. {@code live}: heard from within the foreground window (3 min), so
     * it may be shown as "Online". {@code online}: heard from within the window expected for its reporting mode
     * (longer when the child allowed background reporting), so it is checking in as expected. Both are computed
     * from the last contact, even before the sweep runs, so stale data is never shown as live.
     * {@code offlineAfterSeconds} is the window that applies to this device.
     */
    public record DeviceStatusResponse(
            UUID deviceId,
            boolean online,
            boolean live,
            boolean backgroundReporting,
            Instant lastSeenAt,
            BatteryView battery,
            NetworkView network,
            List<CapabilityView> capabilities,
            long heartbeatIntervalSeconds,
            long offlineAfterSeconds,
            long backgroundIntervalSeconds) {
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
            boolean live,
            boolean backgroundReporting,
            BatteryView battery,
            NetworkView network,
            List<CapabilityView> capabilities) {

        static DeviceResponse of(Device d, DeviceStatusResponse s) {
            return new DeviceResponse(d.getId(), d.getFamilyId(), d.getChildProfileId(), d.getPlatform(),
                    d.getDeviceName(), d.getDeviceModel(), d.getAppVersion(), d.getStatus(), d.getLastSeenAt(),
                    d.getCreatedAt(), d.getConfirmedAt(), d.getRevokedAt(), s.online(), s.live(), s.backgroundReporting(),
                    s.battery(), s.network(),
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

    public record BackgroundReportingRequest(@NotNull Boolean enabled) { }
}
