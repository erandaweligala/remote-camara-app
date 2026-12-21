package com.example.familysafety.device;

import com.example.familysafety.audit.AuditEvent.ActorType;
import com.example.familysafety.audit.AuditEventType;
import com.example.familysafety.audit.AuditService;
import com.example.familysafety.common.error.ApiException;
import com.example.familysafety.common.error.ErrorCode;
import com.example.familysafety.common.ratelimit.RateLimitProperties;
import com.example.familysafety.common.ratelimit.RateLimiter;
import com.example.familysafety.common.security.DevicePrincipal;
import com.example.familysafety.device.DeviceDtos.DeviceStatusResponse;
import com.example.familysafety.device.DeviceDtos.HeartbeatRequest;
import com.example.familysafety.device.DeviceDtos.SharingRequest;
import com.example.familysafety.device.DeviceDtos.TelemetryRequest;
import com.example.familysafety.realtime.FamilyEvent;
import com.example.familysafety.realtime.FamilyEvents;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.HashMap;
import java.util.Map;
import java.util.UUID;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/** Device-side reporting: heartbeats, status readings, and the child pausing or resuming what is shared. */
@Service
public class DeviceReportingService {

    /** Readings may be queued on the phone for a while, but not indefinitely. */
    private static final Duration MAX_READING_AGE = Duration.ofHours(24);
    private static final Duration MAX_CLOCK_SKEW = Duration.ofMinutes(2);

    private final DeviceRepository devices;
    private final DeviceTelemetryRepository telemetry;
    private final DeviceStatusAssembler assembler;
    private final FamilyEvents events;
    private final AuditService audit;
    private final RateLimiter rateLimiter;
    private final RateLimitProperties limits;
    private final Clock clock;

    public DeviceReportingService(DeviceRepository devices, DeviceTelemetryRepository telemetry,
                                  DeviceStatusAssembler assembler, FamilyEvents events, AuditService audit,
                                  RateLimiter rateLimiter, RateLimitProperties limits, Clock clock) {
        this.devices = devices;
        this.telemetry = telemetry;
        this.assembler = assembler;
        this.events = events;
        this.audit = audit;
        this.rateLimiter = rateLimiter;
        this.limits = limits;
        this.clock = clock;
    }

    @Transactional
    public DeviceStatusResponse heartbeat(DevicePrincipal principal, UUID deviceId, HeartbeatRequest req) {
        Device device = loadSharingDevice(principal, deviceId);
        if (req != null) {
            device.reportAppVersion(req.appVersion());
        }
        recordPresence(device, clock.instant());
        return reload(deviceId);
    }

    @Transactional
    public DeviceStatusResponse telemetry(DevicePrincipal principal, UUID deviceId, TelemetryRequest req) {
        Device device = loadSharingDevice(principal, deviceId);
        Instant now = clock.instant();
        Instant recordedAt = req.recordedAt() == null ? now : req.recordedAt();
        if (recordedAt.isAfter(now.plus(MAX_CLOCK_SKEW)) || recordedAt.isBefore(now.minus(MAX_READING_AGE))) {
            throw new ApiException(ErrorCode.VALIDATION_FAILED,
                    "recordedAt must be within the last 24 hours and not in the future");
        }
        telemetry.save(new DeviceTelemetry(deviceId, req.batteryPercent(), req.charging(), req.networkType(),
                recordedAt, now));
        recordPresence(device, now);
        if (devices.updateSnapshot(deviceId, req.batteryPercent(), req.charging(), req.networkType().name(),
                recordedAt) == 1) {
            Map<String, Object> payload = new HashMap<>();
            payload.put("batteryPercent", req.batteryPercent());
            payload.put("charging", req.charging());
            payload.put("networkType", req.networkType().name());
            payload.put("recordedAt", recordedAt.toString());
            events.publish(FamilyEvent.Type.BATTERY_UPDATED, device.getFamilyId(), deviceId, payload);
        }
        return reload(deviceId);
    }

    /** Only the device itself (the child) can pause or resume; a parent cannot override it. */
    @Transactional
    public DeviceStatusResponse setSharing(DevicePrincipal principal, UUID deviceId, SharingRequest req) {
        Device device = loadOwnDevice(principal, deviceId);
        if (!device.hasConsented(req.capability())) {
            throw new ApiException(ErrorCode.CAPABILITY_NOT_SHARED, "This device never agreed to share that");
        }
        if (device.setPaused(req.capability(), req.paused())) {
            if (req.capability() == Capability.DEVICE_STATUS && req.paused()) {
                device.setBackgroundReporting(false); // pausing stops everything, including background check-ins
                devices.clearStatus(deviceId);
            }
            audit.record(ActorType.DEVICE, deviceId, device.getFamilyId(), deviceId,
                    req.paused() ? AuditEventType.DEVICE_SHARING_PAUSED : AuditEventType.DEVICE_SHARING_RESUMED,
                    Map.of("capability", req.capability().name()));
            events.publish(FamilyEvent.Type.DEVICE_STATUS_CHANGED, device.getFamilyId(), deviceId,
                    Map.of("reason", req.paused() ? "SHARING_PAUSED" : "SHARING_RESUMED",
                            "capability", req.capability().name()));
        }
        return reload(deviceId);
    }

    /**
     * The child allows (or stops) reporting while the app is closed. The phone shows a notification for as long
     * as it is on; the parent sees which mode applies so a gap between check-ins is not mistaken for a fault.
     */
    @Transactional
    public DeviceStatusResponse setBackgroundReporting(DevicePrincipal principal, UUID deviceId, boolean enabled) {
        Device device = loadOwnDevice(principal, deviceId);
        if (enabled && !device.isSharing(Capability.DEVICE_STATUS)) {
            throw new ApiException(ErrorCode.CAPABILITY_NOT_SHARED, "Device status sharing is off on this device");
        }
        if (device.setBackgroundReporting(enabled)) {
            audit.record(ActorType.DEVICE, deviceId, device.getFamilyId(), deviceId,
                    enabled ? AuditEventType.DEVICE_BACKGROUND_REPORTING_ON
                            : AuditEventType.DEVICE_BACKGROUND_REPORTING_OFF, Map.of());
            events.publish(FamilyEvent.Type.DEVICE_STATUS_CHANGED, device.getFamilyId(), deviceId,
                    Map.of("reason", enabled ? "BACKGROUND_REPORTING_ON" : "BACKGROUND_REPORTING_OFF"));
        }
        return reload(deviceId);
    }

    private void recordPresence(Device device, Instant now) {
        if (devices.markOnline(device.getId(), now) == 1) {
            events.publish(FamilyEvent.Type.DEVICE_ONLINE, device.getFamilyId(), device.getId(), Map.of());
        } else {
            devices.touch(device.getId(), now);
        }
    }

    private Device loadSharingDevice(DevicePrincipal principal, UUID deviceId) {
        Device device = loadOwnDevice(principal, deviceId);
        rateLimiter.check("device-report", deviceId.toString(), limits.deviceReportPerMinute(),
                Duration.ofMinutes(1));
        if (!device.isSharing(Capability.DEVICE_STATUS)) {
            throw new ApiException(ErrorCode.CAPABILITY_NOT_SHARED, "Device status sharing is off on this device");
        }
        return device;
    }

    private Device loadOwnDevice(DevicePrincipal principal, UUID deviceId) {
        if (!principal.deviceId().equals(deviceId)) {
            throw ApiException.notFound("Device");
        }
        if (!principal.confirmed()) {
            throw new ApiException(ErrorCode.INVALID_STATE, "Waiting for a parent to confirm this device");
        }
        return devices.findById(deviceId).orElseThrow(() -> ApiException.notFound("Device"));
    }

    private DeviceStatusResponse reload(UUID deviceId) {
        return assembler.status(devices.findById(deviceId).orElseThrow(() -> ApiException.notFound("Device")));
    }
}
