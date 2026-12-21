package com.example.familysafety.device;

import com.example.familysafety.device.DeviceDtos.BatteryView;
import com.example.familysafety.device.DeviceDtos.CapabilityState;
import com.example.familysafety.device.DeviceDtos.CapabilityView;
import com.example.familysafety.device.DeviceDtos.DeviceResponse;
import com.example.familysafety.device.DeviceDtos.DeviceStatusResponse;
import com.example.familysafety.device.DeviceDtos.NetworkView;
import java.time.Clock;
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
        boolean online = sharing && isOnline(d);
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
        return new DeviceStatusResponse(d.getId(), online, d.getLastSeenAt(), battery, network, capabilities,
                presence.heartbeatInterval().toSeconds(), presence.offlineAfter().toSeconds());
    }

    private boolean isOnline(Device d) {
        Instant lastSeen = d.getLastSeenAt();
        return d.isOnline() && lastSeen != null
                && lastSeen.isAfter(clock.instant().minus(presence.offlineAfter()));
    }

    private static CapabilityState state(Device d, Capability c, boolean online) {
        if (d.isPaused(c)) {
            return CapabilityState.PAUSED_BY_CHILD;
        }
        if (c != Capability.DEVICE_STATUS) {
            return CapabilityState.UNSUPPORTED; // arrives with later milestones; never shown as working
        }
        return online ? CapabilityState.AVAILABLE : CapabilityState.OFFLINE;
    }
}
