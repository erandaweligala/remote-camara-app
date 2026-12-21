package com.example.familysafety.device;

import com.example.familysafety.realtime.FamilyEvent;
import com.example.familysafety.realtime.FamilyEvents;
import java.sql.Timestamp;
import java.time.Clock;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

/**
 * Marks silent devices offline and trims old status history. Safe on several instances at once: the conditional
 * UPDATE moves each device offline exactly once, so exactly one instance emits DEVICE_OFFLINE.
 */
@Component
public class PresenceSweeper {

    private final JdbcTemplate jdbc;
    private final DeviceTelemetryRepository telemetry;
    private final FamilyEvents events;
    private final PresenceProperties presence;
    private final Clock clock;

    public PresenceSweeper(JdbcTemplate jdbc, DeviceTelemetryRepository telemetry, FamilyEvents events,
                           PresenceProperties presence, Clock clock) {
        this.jdbc = jdbc;
        this.telemetry = telemetry;
        this.events = events;
        this.presence = presence;
        this.clock = clock;
    }

    /** @return how many devices went offline. */
    @Transactional
    public int markSilentDevicesOffline() {
        Instant cutoff = clock.instant().minus(presence.offlineAfter());
        List<Map<String, Object>> rows = jdbc.queryForList(
                "UPDATE devices SET online = false WHERE online AND last_seen_at < ? RETURNING id, family_id, "
                        + "last_seen_at", Timestamp.from(cutoff));
        for (Map<String, Object> row : rows) {
            Instant lastSeen = ((Timestamp) row.get("last_seen_at")).toInstant();
            events.publish(FamilyEvent.Type.DEVICE_OFFLINE, (UUID) row.get("family_id"), (UUID) row.get("id"),
                    Map.of("lastSeenAt", lastSeen.toString()));
        }
        return rows.size();
    }

    @Transactional
    public int deleteExpiredTelemetry() {
        return telemetry.deleteReceivedBefore(clock.instant().minus(presence.telemetryRetention()));
    }
}
