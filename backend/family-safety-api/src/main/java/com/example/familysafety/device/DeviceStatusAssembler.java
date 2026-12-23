package com.example.familysafety.device;

import com.example.familysafety.device.DeviceDtos.BatteryView;
import com.example.familysafety.device.DeviceDtos.CapabilityState;
import com.example.familysafety.device.DeviceDtos.CapabilityView;
import com.example.familysafety.device.DeviceDtos.DeviceResponse;
import com.example.familysafety.device.DeviceDtos.DeviceStatusResponse;
import com.example.familysafety.device.DeviceDtos.NetworkView;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import org.springframework.stereotype.Component;

@Component
public class DeviceStatusAssembler {

    private final PresenceProperties presence;
    private final Clock clock;

    public DeviceStatusAssembler(PresenceProperties presence, Clock clock) {
        this.presence = presence;
        this.clock = clock;
    }

    public DeviceResponse response(Device d) {
        return DeviceResponse.of(d, status(d));
    }

    public DeviceStatusResponse status(Device d) {
        boolean sharing = d.getStatus() == Device.Status.ACTIVE && d.isSharing(Capability.DEVICE_STATUS);
        Instant now = clock.instant();
        boolean online = sharing && d.isOnline() && heardWithin(d, windowFor(d), now);
        boolean live = online && heardWithin(d, presence.offlineAfter(), now);
        BatteryView battery = null;
        NetworkView network = null;
        if (sharing && d.getTelemetryRecordedAt() != null) {
            battery = new BatteryView(d.getBatteryPercent(), Boolean.TRUE.equals(d.getCharging()),
                    d.getTelemetryRecordedAt());
            network = new NetworkView(d.getNetworkType(), d.getTelemetryRecordedAt());
        }
        List<CapabilityView> capabilities = d.getConsentedCapabilities().stream()
                .sorted()
                .map(c -> new CapabilityView(c, state(d, c, online)))
                .toList();
        return new DeviceStatusResponse(d.getId(), online, live, d.isBackgroundReporting(), d.getLastSeenAt(),
                battery, network, capabilities, presence.heartbeatInterval().toSeconds(),
                windowFor(d).toSeconds(), presence.backgroundInterval().toSeconds());
    }

    /** Silence tolerated before the device counts as offline: longer when it reports in the background. */
    public Duration windowFor(Device d) {
        return d.isBackgroundReporting() ? presence.backgroundOfflineAfter() : presence.offlineAfter();
    }

    private static boolean heardWithin(Device d, Duration window, Instant now) {
        Instant lastSeen = d.getLastSeenAt();
        return lastSeen != null && lastSeen.isAfter(now.minus(window));
    }

    /** Public for the usage module, which reports the same state alongside the data. */
    public static CapabilityState state(Device d, Capability c, boolean online) {
        if (d.isPaused(c)) {
            return CapabilityState.PAUSED_BY_CHILD;
        }
        if (c == Capability.SCREEN_TIME_RULES) {
            return CapabilityState.AVAILABLE; // shown and reminded on the phone; nothing to grant
        }
        if (c == Capability.APP_USAGE) {
            // Daily summaries do not depend on the phone being online right now.
            return d.isUsageAccessGranted() ? CapabilityState.AVAILABLE : CapabilityState.PERMISSION_REQUIRED;
        }
        if (c != Capability.DEVICE_STATUS) {
            return CapabilityState.UNSUPPORTED; // arrives with later milestones; never shown as working
        }
        return online ? CapabilityState.AVAILABLE : CapabilityState.OFFLINE;
    }
}
