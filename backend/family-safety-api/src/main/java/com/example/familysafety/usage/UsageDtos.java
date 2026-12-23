package com.example.familysafety.usage;

import com.example.familysafety.device.DeviceDtos.CapabilityState;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.UUID;

public final class UsageDtos {

    private UsageDtos() {
    }

    public record AppUsageInput(
            @NotBlank @Size(max = 255) @Pattern(regexp = "[A-Za-z0-9_.]+") String packageName,
            @NotBlank @Size(max = 128) String label,
            @NotNull @Min(0) @Max(86_400) Long foregroundSeconds) {
    }

    /** The whole day as the phone sees it now; it replaces what was stored for that date. */
    public record UsageDayInput(@NotNull LocalDate date, @NotNull @Size(max = 500) List<@Valid AppUsageInput> apps) {
    }

    public record UsageUploadRequest(
            @NotBlank @Size(max = 64) String timezone,
            @NotNull @Size(min = 1, max = 7) List<@Valid UsageDayInput> days) {
    }

    public record UsageAccessRequest(@NotNull Boolean granted) { }

    public record AppUsageView(String packageName, String label, long foregroundSeconds) { }

    public record UsageDayView(LocalDate date, long totalSeconds, List<AppUsageView> apps) { }

    /**
     * Days without a stored summary are left out (unknown, not zero). {@code state} is the APP_USAGE capability
     * state; while the child has paused it or Usage Access is missing, {@code days} is empty.
     */
    public record UsageSummaryResponse(
            UUID deviceId,
            CapabilityState state,
            String timezone,
            LocalDate from,
            LocalDate to,
            Instant lastUploadedAt,
            List<UsageDayView> days) {
    }
}
