package com.example.familysafety.notification;

import com.example.familysafety.common.ratelimit.RateLimitProperties;
import com.example.familysafety.common.ratelimit.RateLimiter;
import com.example.familysafety.common.security.CurrentActor;
import com.example.familysafety.notification.PushDtos.PushStatusResponse;
import com.example.familysafety.notification.PushDtos.RegisterPushTokenRequest;
import com.example.familysafety.notification.PushDtos.UnregisterPushTokenRequest;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.security.SecurityRequirement;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import java.time.Duration;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

@Tag(name = "Notifications")
@SecurityRequirement(name = "parentJwt")
@RestController
@RequestMapping("/api/v1/me")
public class PushController {

    private final PushTokenService service;
    private final RateLimiter rateLimiter;
    private final RateLimitProperties limits;

    public PushController(PushTokenService service, RateLimiter rateLimiter, RateLimitProperties limits) {
        this.service = service;
        this.rateLimiter = rateLimiter;
        this.limits = limits;
    }

    @Operation(summary = "Whether this server can send notifications, and how many installations are registered")
    @GetMapping("/push")
    public PushStatusResponse status() {
        return service.status(CurrentActor.parentUserId());
    }

    @Operation(summary = "Register this app installation for notifications (idempotent)")
    @PutMapping("/push-tokens")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void register(@Valid @RequestBody RegisterPushTokenRequest req) {
        UUID userId = CurrentActor.parentUserId();
        rateLimiter.check("push-token", userId.toString(), limits.pushTokenPerHour(), Duration.ofHours(1));
        service.register(userId, req.token(), req.platform());
    }

    @Operation(summary = "Stop notifications to this installation, e.g. before signing out")
    @PostMapping("/push-tokens/unregister")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void unregister(@Valid @RequestBody UnregisterPushTokenRequest req) {
        service.unregister(CurrentActor.parentUserId(), req.token());
    }
}
