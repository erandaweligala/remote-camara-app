package com.example.familysafety.notification;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

public final class PushDtos {

    private PushDtos() {
    }

    public record RegisterPushTokenRequest(
            @NotBlank @Size(max = 4096) String token,
            @NotBlank @Pattern(regexp = "ANDROID|IOS") String platform) {
    }

    public record UnregisterPushTokenRequest(@NotBlank @Size(max = 4096) String token) { }

    /** Whether this server can send notifications at all, so the app does not offer what cannot work. */
    public record PushStatusResponse(boolean available, int registeredInstallations) { }
}
