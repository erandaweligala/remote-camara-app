package com.example.familysafety.rules;

import jakarta.validation.Valid;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.time.Instant;
import java.time.LocalTime;
import java.util.List;
import java.util.UUID;

public final class RulesDtos {

    private RulesDtos() {
    }

    public record ScreenTimeRequest(
            @NotNull Boolean enabled,
            @NotNull @Min(15) @Max(1440) Integer dailyLimitMinutes) {
    }

    /** ISO day of week (1 = Monday). {@code end} before {@code start} runs past midnight. */
    public record DowntimeWindow(
            @NotNull @Min(1) @Max(7) Integer dayOfWeek,
            @NotNull LocalTime start,
            @NotNull LocalTime end) {
    }

    /** Replaces all downtime windows of the device. */
    public record DowntimeRequest(@NotNull Boolean enabled, @NotNull @Size(max = 28) List<@Valid DowntimeWindow> windows) {
    }

    public record ScreenTimeView(boolean enabled, int dailyLimitMinutes, Instant updatedAt) { }

    public record DowntimeView(boolean enabled, List<DowntimeWindow> windows, Instant updatedAt) { }

    /**
     * Everything the phone shows and reminds about. {@code screenTime} is null until a parent sets a limit.
     * {@code timezone} is the phone's (times are local to it). {@code paused}: the child turned reminders off.
     * {@code version} changes whenever a rule changes.
     */
    public record RulesResponse(
            UUID deviceId,
            String timezone,
            boolean paused,
            ScreenTimeView screenTime,
            DowntimeView downtime,
            String version) {
    }
}
