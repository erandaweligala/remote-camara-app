package com.example.familysafety.rules;

import com.example.familysafety.audit.AuditEvent.ActorType;
import com.example.familysafety.audit.AuditEventType;
import com.example.familysafety.audit.AuditService;
import com.example.familysafety.common.error.ApiException;
import com.example.familysafety.common.error.ErrorCode;
import com.example.familysafety.common.security.CurrentActor;
import com.example.familysafety.device.Capability;
import com.example.familysafety.device.Device;
import com.example.familysafety.device.DeviceRepository;
import com.example.familysafety.family.FamilyAccess;
import com.example.familysafety.realtime.FamilyEvent;
import com.example.familysafety.realtime.FamilyEvents;
import com.example.familysafety.rules.RulesDtos.DowntimeRequest;
import com.example.familysafety.rules.RulesDtos.DowntimeView;
import com.example.familysafety.rules.RulesDtos.DowntimeWindow;
import com.example.familysafety.rules.RulesDtos.RulesResponse;
import com.example.familysafety.rules.RulesDtos.ScreenTimeRequest;
import com.example.familysafety.rules.RulesDtos.ScreenTimeView;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.util.Comparator;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Daily limit and downtime schedules (spec §5.3). Set by guardians, shown and reminded on the child's phone.
 * An ordinary app cannot lock other apps (spec §10.5), so these are never presented as enforced.
 */
@Service
public class RulesService {

    public static final String LIMIT_REACHED = "LIMIT_REACHED";

    private final DeviceRepository devices;
    private final ScreenTimeRuleRepository screenTime;
    private final DowntimeScheduleRepository downtime;
    private final FamilyAccess access;
    private final FamilyEvents events;
    private final AuditService audit;
    private final Clock clock;

    public RulesService(DeviceRepository devices, ScreenTimeRuleRepository screenTime,
                        DowntimeScheduleRepository downtime, FamilyAccess access, FamilyEvents events,
                        AuditService audit, Clock clock) {
        this.devices = devices;
        this.screenTime = screenTime;
        this.downtime = downtime;
        this.access = access;
        this.events = events;
        this.audit = audit;
        this.clock = clock;
    }

    @Transactional(readOnly = true)
    public RulesResponse get(CurrentActor.Actor actor, UUID deviceId) {
        Device device = devices.findById(deviceId).orElseThrow(() -> ApiException.notFound("Device"));
        switch (actor) {
            case CurrentActor.Parent p -> access.requireGuardian(device.getFamilyId(), p.userId());
            case CurrentActor.Device d -> {
                if (!d.principal().deviceId().equals(deviceId)) {
                    throw ApiException.notFound("Device");
                }
            }
        }
        requireConsented(device);
        return view(device);
    }

    @Transactional
    public RulesResponse setScreenTime(UUID userId, UUID deviceId, ScreenTimeRequest req) {
        Device device = loadForGuardian(userId, deviceId);
        ScreenTimeRule rule = screenTime.findByDeviceId(deviceId).orElseGet(() -> new ScreenTimeRule(deviceId));
        rule.update(req.enabled(), req.dailyLimitMinutes(), device.getTimezone(), userId, clock.instant());
        screenTime.save(rule);
        changed(device, userId, "SCREEN_TIME",
                Map.of("enabled", req.enabled(), "dailyLimitMinutes", req.dailyLimitMinutes()));
        return view(device);
    }

    @Transactional
    public RulesResponse setDowntime(UUID userId, UUID deviceId, DowntimeRequest req) {
        Device device = loadForGuardian(userId, deviceId);
        Set<String> seen = new HashSet<>();
        for (DowntimeWindow w : req.windows()) {
            if (w.start().equals(w.end())) {
                throw new ApiException(ErrorCode.VALIDATION_FAILED, "A downtime window cannot start and end at the same time");
            }
            if (w.start().getSecond() != 0 || w.end().getSecond() != 0) {
                throw new ApiException(ErrorCode.VALIDATION_FAILED, "Downtime times are whole minutes");
            }
            if (!seen.add(w.dayOfWeek() + "@" + w.start())) {
                throw new ApiException(ErrorCode.VALIDATION_FAILED, "Two windows start at the same time on one day");
            }
        }
        Instant now = clock.instant();
        downtime.deleteByDevice(deviceId);
        for (DowntimeWindow w : req.windows()) {
            downtime.save(new DowntimeSchedule(deviceId, w.dayOfWeek(), w.start(), w.end(), device.getTimezone(),
                    req.enabled(), userId, now));
        }
        changed(device, userId, "DOWNTIME", Map.of("enabled", req.enabled(), "windows", req.windows().size()));
        return view(device);
    }

    /**
     * Called after a usage upload: records and announces, once per local day, that today's total reached the
     * limit. Nothing is enforced on the phone.
     */
    @Transactional
    public void checkLimit(Device device, LocalDate today, long todaySeconds) {
        Optional<ScreenTimeRule> rule = screenTime.findByDeviceId(device.getId());
        if (rule.isEmpty() || !rule.get().isEnabled() || !device.isSharing(Capability.SCREEN_TIME_RULES)) {
            return;
        }
        int limit = rule.get().getDailyLimitMinutes();
        if (todaySeconds < limit * 60L) {
            return;
        }
        if (downtime.recordAlert(device.getId(), today, LIMIT_REACHED, clock.instant()) == 1) {
            events.publish(FamilyEvent.Type.SCREEN_TIME_LIMIT_REACHED, device.getFamilyId(), device.getId(),
                    Map.of("date", today.toString(), "dailyLimitMinutes", limit, "usedSeconds", todaySeconds));
        }
    }

    private void changed(Device device, UUID userId, String rule, Map<String, Object> metadata) {
        audit.record(ActorType.USER, userId, device.getFamilyId(), device.getId(), AuditEventType.RULES_UPDATED,
                Map.of("rule", rule, "settings", metadata));
        events.publish(FamilyEvent.Type.RULES_UPDATED, device.getFamilyId(), device.getId(), Map.of("rule", rule));
    }

    private RulesResponse view(Device device) {
        ScreenTimeView st = screenTime.findByDeviceId(device.getId())
                .map(r -> new ScreenTimeView(r.isEnabled(), r.getDailyLimitMinutes(), r.getUpdatedAt()))
                .orElse(null);
        List<DowntimeSchedule> rows = downtime.findByDeviceIdOrderByDayOfWeekAscStartTimeAsc(device.getId());
        Instant downtimeUpdated = rows.stream().map(DowntimeSchedule::getUpdatedAt).max(Comparator.naturalOrder())
                .orElse(null);
        DowntimeView dt = new DowntimeView(!rows.isEmpty() && rows.get(0).isEnabled(),
                rows.stream().map(r -> new DowntimeWindow(r.getDayOfWeek(), r.getStartTime(), r.getEndTime())).toList(),
                downtimeUpdated);
        String version = (st == null ? "0" : String.valueOf(st.updatedAt().toEpochMilli())) + "-"
                + (downtimeUpdated == null ? "0" : String.valueOf(downtimeUpdated.toEpochMilli()));
        return new RulesResponse(device.getId(), device.getTimezone(), !device.isSharing(Capability.SCREEN_TIME_RULES),
                st, dt, version);
    }

    private Device loadForGuardian(UUID userId, UUID deviceId) {
        Device device = devices.findById(deviceId).orElseThrow(() -> ApiException.notFound("Device"));
        access.requireGuardian(device.getFamilyId(), userId);
        if (device.getStatus() != Device.Status.ACTIVE) {
            throw new ApiException(ErrorCode.INVALID_STATE, "Rules can be set once the device is confirmed");
        }
        requireConsented(device);
        return device;
    }

    private static void requireConsented(Device device) {
        if (!device.hasConsented(Capability.SCREEN_TIME_RULES)) {
            throw new ApiException(ErrorCode.CAPABILITY_NOT_SHARED,
                    "This device was not paired with screen-time rules");
        }
    }
}
