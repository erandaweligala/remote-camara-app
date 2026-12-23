package com.example.familysafety.realtime;

import java.time.Instant;
import java.util.Map;
import java.util.UUID;

/**
 * Event envelope sent to subscribed parents (spec §8). Payloads stay minimal: clients re-read the resource when
 * they need more. {@code eventId} lets clients drop duplicates.
 */
public record FamilyEvent(
        UUID eventId,
        Type type,
        Instant occurredAt,
        UUID familyId,
        UUID deviceId,
        Map<String, Object> payload) {

    public enum Type {
        DEVICE_ONLINE,
        DEVICE_OFFLINE,
        BATTERY_UPDATED,
        /** Pairing, confirmation, unlink, or the child pausing/resuming sharing. */
        DEVICE_STATUS_CHANGED,
        /** A phone uploaded daily app usage ({@code payload.dates}). */
        USAGE_SUMMARY_UPDATED,
        /** A guardian changed the daily limit or downtime ({@code payload.rule}). */
        RULES_UPDATED,
        /** Today's reported usage reached the daily limit (once per local day). */
        SCREEN_TIME_LIMIT_REACHED
    }
}
