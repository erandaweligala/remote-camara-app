package com.example.familysafety.identity;

import com.example.familysafety.common.ratelimit.RateLimitProperties;
import com.example.familysafety.common.ratelimit.RateLimiter;
import com.example.familysafety.common.security.CurrentActor;
import com.example.familysafety.common.web.ClientIp;
import com.example.familysafety.identity.AuthDtos.LoginRequest;
import com.example.familysafety.identity.AuthDtos.MeResponse;
import com.example.familysafety.identity.AuthDtos.RefreshRequest;
import com.example.familysafety.identity.AuthDtos.RegisterRequest;
import com.example.familysafety.identity.AuthDtos.TokenResponse;
import io.swagger.v3.oas.annotations.security.SecurityRequirement;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import java.time.Duration;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

@Tag(name = "Authentication")
@RestController
@RequestMapping("/api/v1")
public class AuthController {

    private final AuthService authService;
    private final RateLimiter rateLimiter;
    private final RateLimitProperties limits;

    public AuthController(AuthService authService, RateLimiter rateLimiter, RateLimitProperties limits) {
        this.authService = authService;
        this.rateLimiter = rateLimiter;
        this.limits = limits;
    }

    @PostMapping("/auth/register")
    @ResponseStatus(HttpStatus.CREATED)
    public TokenResponse register(@Valid @RequestBody RegisterRequest req, HttpServletRequest http) {
        rateLimiter.check("register-ip", ClientIp.of(http), limits.registerPerHour(), Duration.ofHours(1));
        return authService.register(req.email(), req.password(), req.displayName());
    }

    @PostMapping("/auth/login")
    public TokenResponse login(@Valid @RequestBody LoginRequest req, HttpServletRequest http) {
        rateLimiter.check("login-ip", ClientIp.of(http), limits.loginPerMinute() * 5, Duration.ofMinutes(1));
        rateLimiter.check("login-email", req.email().trim().toLowerCase(), limits.loginPerMinute(),
                Duration.ofMinutes(1));
        return authService.login(req.email(), req.password());
    }

    @PostMapping("/auth/refresh")
    public TokenResponse refresh(@Valid @RequestBody RefreshRequest req) {
        return authService.refresh(req.refreshToken());
    }

    @PostMapping("/auth/logout")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void logout(@Valid @RequestBody RefreshRequest req) {
        authService.logout(req.refreshToken());
    }

    @SecurityRequirement(name = "parentJwt")
    @GetMapping("/me")
    public MeResponse me() {
        return authService.me(CurrentActor.parentUserId());
    }
}
