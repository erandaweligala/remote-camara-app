package com.example.familysafety.device;

import java.time.Instant;
import java.util.UUID;

public final class DeviceDtos {

    private DeviceDtos() {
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
            Instant revokedAt) {

        public static DeviceResponse of(Device d) {
            return new DeviceResponse(d.getId(), d.getFamilyId(), d.getChildProfileId(), d.getPlatform(),
                    d.getDeviceName(), d.getDeviceModel(), d.getAppVersion(), d.getStatus(), d.getLastSeenAt(),
                    d.getCreatedAt(), d.getConfirmedAt(), d.getRevokedAt());
        }
    }
}
