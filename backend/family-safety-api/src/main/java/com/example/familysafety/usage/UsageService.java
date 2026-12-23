package com.example.familysafety.usage;

import com.example.familysafety.audit.AuditEvent.ActorType;
import com.example.familysafety.audit.AuditEventType;
import com.example.familysafety.audit.AuditService;
import com.example.familysafety.common.error.ApiException;
import com.example.familysafety.common.error.ErrorCode;
import com.example.familysafety.common.ratelimit.RateLimitProperties;
import com.example.familysafety.common.ratelimit.RateLimiter;
import com.example.familysafety.common.security.CurrentActor;
import com.example.familysafety.common.security.DevicePrincipal;
import com.example.familysafety.device.Capability;
import com.example.familysafety.device.Device;
import com.example.familysafety.device.DeviceDtos.CapabilityState;
import com.example.familysafety.device.DeviceRepository;
import com.example.familysafety.device.DeviceStatusAssembler;
import com.example.familysafety.family.FamilyAccess;
import com.example.familysafety.realtime.FamilyEvent;
import com.example.familysafety.realtime.FamilyEvents;
import com.example.familysafety.rules.RulesService;
import com.example.familysafety.usage.UsageDtos.AppUsageInput;
import com.example.familysafety.usage.UsageDtos.AppUsageView;
import com.example.familysafety.usage.UsageDtos.UsageDayInput;
import com.example.familysafety.usage.UsageDtos.UsageDayView;
import com.example.familysafety.usage.UsageDtos.UsageSummaryResponse;
import com.example.familysafety.usage.UsageDtos.UsageUploadRequest;
import java.time.Clock;
import java.time.DateTimeException;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Daily app-usage summaries (spec §5.3, §10.1). The phone aggregates locally and sends per-app totals for whole
 * local days; nothing finer-grained is accepted. Only the child's own device can write, only while the child
 * agreed to share app usage and has not paused it.
 */
@Service
public class UsageService {

    private static final Duration MAX_CLOCK_SKEW = Duration.ofMinutes(2);

    private final DeviceRepository devices;
    private final AppUsageDailyRepository usage;
    private final FamilyAccess access;
    private final FamilyEvents events;
    private final AuditService audit;
    private final RateLimiter rateLimiter;
    private final RateLimitProperties limits;
    private final UsageProperties properties;
    private final RulesService rules;
    private final Clock clock;

    public UsageService(DeviceRepository devices, AppUsageDailyRepository usage, FamilyAccess access,
                        FamilyEvents events, AuditService audit, RateLimiter rateLimiter, RateLimitProperties limits,
                        UsageProperties properties, RulesService rules, Clock clock) {
        this.rules = rules;
        this.devices = devices;
        this.usage = usage;
        this.access = access;
        this.events = events;
        this.audit = audit;
        this.rateLimiter = rateLimiter;
        this.limits = limits;
        this.properties = properties;
        this.clock = clock;
    }

    @Transactional
    public void upload(DevicePrincipal principal, UUID deviceId, UsageUploadRequest req) {
        Device device = loadOwnDevice(principal, deviceId);
        rateLimiter.check("usage-upload", deviceId.toString(), limits.usageUploadPerHour(), Duration.ofHours(1));
        requireSharing(device);
        ZoneId zone = parseZone(req.timezone());
        LocalDate today = LocalDate.ofInstant(clock.instant().plus(MAX_CLOCK_SKEW), zone);
        LocalDate earliest = today.minusDays(properties.uploadDays() - 1L);

        Set<LocalDate> seen = new HashSet<>();
        for (UsageDayInput day : req.days()) {
            if (day.date().isAfter(today) || day.date().isBefore(earliest)) {
                throw new ApiException(ErrorCode.VALIDATION_FAILED,
                        "Usage can be sent for the last " + properties.uploadDays() + " local days only");
            }
            if (!seen.add(day.date())) {
                throw new ApiException(ErrorCode.VALIDATION_FAILED, "Each date may appear once");
            }
            Set<String> packages = new HashSet<>();
            for (AppUsageInput app : day.apps()) {
                if (!packages.add(app.packageName())) {
                    throw new ApiException(ErrorCode.VALIDATION_FAILED, "Each app may appear once per day");
                }
            }
        }

        Instant now = clock.instant();
        List<String> dates = new ArrayList<>();
        for (UsageDayInput day : req.days()) {
            usage.deleteDay(deviceId, day.date());
            for (AppUsageInput app : day.apps()) {
                if (app.foregroundSeconds() > 0) {
                    usage.save(new AppUsageDaily(deviceId, app.packageName(), cleanLabel(app.label(), app.packageName()),
                            day.date(), app.foregroundSeconds(), now));
                }
            }
            dates.add(day.date().toString());
        }
        device.reportTimezone(zone.getId());
        recordAccess(device, true); // reading usage at all means Android granted Usage Access
        events.publish(FamilyEvent.Type.USAGE_SUMMARY_UPDATED, device.getFamilyId(), deviceId,
                Map.of("dates", dates));
        LocalDate localToday = LocalDate.ofInstant(clock.instant(), zone);
        req.days().stream()
                .filter(d -> d.date().equals(localToday))
                .findFirst()
                .ifPresent(d -> rules.checkLimit(device, localToday,
                        d.apps().stream().mapToLong(AppUsageInput::foregroundSeconds).sum()));
    }

    /** The phone reports whether the child has granted Usage Access in Android settings. */
    @Transactional
    public void reportAccess(DevicePrincipal principal, UUID deviceId, boolean granted) {
        Device device = loadOwnDevice(principal, deviceId);
        if (!device.hasConsented(Capability.APP_USAGE)) {
            throw new ApiException(ErrorCode.CAPABILITY_NOT_SHARED, "This device never agreed to share app usage");
        }
        recordAccess(device, granted);
    }

    @Transactional(readOnly = true)
    public UsageSummaryResponse read(CurrentActor.Actor actor, UUID deviceId, LocalDate from, LocalDate to) {
        Device device = loadVisible(actor, deviceId);
        if (!device.hasConsented(Capability.APP_USAGE)) {
            throw new ApiException(ErrorCode.CAPABILITY_NOT_SHARED, "This device was not paired to share app usage");
        }
        ZoneId zone = device.getTimezone() == null ? ZoneOffset.UTC : ZoneId.of(device.getTimezone());
        LocalDate end = to != null ? to : LocalDate.ofInstant(clock.instant(), zone);
        LocalDate start = from != null ? from : end.minusDays(6);
        if (start.isAfter(end) || ChronoUnit.DAYS.between(start, end) + 1 > properties.maxRangeDays()) {
            throw new ApiException(ErrorCode.VALIDATION_FAILED,
                    "from must not be after to, and the range is at most " + properties.maxRangeDays() + " days");
        }
        CapabilityState state = DeviceStatusAssembler.state(device, Capability.APP_USAGE, false);
        List<UsageDayView> days = new ArrayList<>();
        Instant lastUploadedAt = null;
        if (device.getStatus() == Device.Status.ACTIVE && device.isSharing(Capability.APP_USAGE)) {
            Map<LocalDate, List<AppUsageView>> byDay = new LinkedHashMap<>();
            for (AppUsageDaily row : usage.findByDeviceIdAndUsageDateBetweenOrderByUsageDateAscForegroundSecondsDesc(
                    deviceId, start, end)) {
                byDay.computeIfAbsent(row.getUsageDate(), d -> new ArrayList<>())
                        .add(new AppUsageView(row.getPackageName(), row.getAppLabel(), row.getForegroundSeconds()));
            }
            byDay.forEach((date, apps) -> days.add(new UsageDayView(date,
                    apps.stream().mapToLong(AppUsageView::foregroundSeconds).sum(), apps)));
            lastUploadedAt = usage.lastRecordedAt(deviceId).orElse(null);
        }
        return new UsageSummaryResponse(deviceId, state, device.getTimezone(), start, end, lastUploadedAt, days);
    }

    /** Daily retention job. */
    @Transactional
    public int deleteExpired() {
        LocalDate cutoff = LocalDate.ofInstant(clock.instant().minus(properties.retention()), ZoneOffset.UTC);
        return usage.deleteBefore(cutoff);
    }

    private void recordAccess(Device device, boolean granted) {
        if (device.reportUsageAccess(granted)) {
            audit.record(ActorType.DEVICE, device.getId(), device.getFamilyId(), device.getId(),
                    granted ? AuditEventType.DEVICE_USAGE_ACCESS_GRANTED : AuditEventType.DEVICE_USAGE_ACCESS_REVOKED,
                    Map.of());
            events.publish(FamilyEvent.Type.DEVICE_STATUS_CHANGED, device.getFamilyId(), device.getId(),
                    Map.of("reason", granted ? "USAGE_ACCESS_GRANTED" : "USAGE_ACCESS_REVOKED"));
        }
    }

    private static void requireSharing(Device device) {
        if (!device.isSharing(Capability.APP_USAGE)) {
            throw new ApiException(ErrorCode.CAPABILITY_NOT_SHARED, "App usage sharing is off on this device");
        }
    }

    private static ZoneId parseZone(String id) {
        try {
            return ZoneId.of(id);
        } catch (DateTimeException e) {
            throw new ApiException(ErrorCode.VALIDATION_FAILED, "timezone must be an IANA time zone such as Asia/Colombo");
        }
    }

    /** App names come from the phone: keep them printable and short; fall back to the package name. */
    private static String cleanLabel(String label, String packageName) {
        String cleaned = label.replaceAll("\\p{Cntrl}", "").strip();
        if (cleaned.isEmpty()) {
            return packageName.length() > 128 ? packageName.substring(0, 128) : packageName;
        }
        return cleaned.length() > 128 ? cleaned.substring(0, 128) : cleaned;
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

    private Device loadVisible(CurrentActor.Actor actor, UUID deviceId) {
        Device device = devices.findById(deviceId).orElseThrow(() -> ApiException.notFound("Device"));
        switch (actor) {
            case CurrentActor.Parent p -> access.requireGuardian(device.getFamilyId(), p.userId());
            case CurrentActor.Device d -> {
                if (!d.principal().deviceId().equals(deviceId)) {
                    throw ApiException.notFound("Device");
                }
            }
        }
        return device;
    }
}
