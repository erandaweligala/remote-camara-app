package com.example.familysafety.identity;

import com.example.familysafety.common.ratelimit.RateLimitProperties;
import com.example.familysafety.common.ratelimit.RateLimiter;
import com.example.familysafety.common.security.CurrentActor;
import com.example.familysafety.common.security.StepUpPolicy;
import com.example.familysafety.common.web.ClientIp;
import com.example.familysafety.identity.AuthDtos.AccessTokenResponse;
import com.example.familysafety.identity.AuthDtos.EmailCodeRequest;
import com.example.familysafety.identity.AuthDtos.LoginRequest;
import com.example.familysafety.identity.AuthDtos.LoginResponse;
import com.example.familysafety.identity.AuthDtos.MeResponse;
import com.example.familysafety.identity.AuthDtos.RefreshRequest;
import com.example.familysafety.identity.AuthDtos.RegisterRequest;
import com.example.familysafety.identity.AuthDtos.StepUpRequest;
import com.example.familysafety.identity.AuthDtos.TokenResponse;
import com.example.familysafety.identity.email.EmailVerificationService;
import com.example.familysafety.identity.mfa.MfaDtos.CodeRequest;
import com.example.familysafety.identity.mfa.MfaDtos.MfaVerifyRequest;
import com.example.familysafety.identity.mfa.MfaDtos.RecoveryCodesResponse;
import com.example.familysafety.identity.mfa.MfaDtos.TotpSetupResponse;
import com.example.familysafety.identity.mfa.MfaService;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.security.SecurityRequirement;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import java.time.Duration;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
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

    private static final Logger log = LoggerFactory.getLogger(AuthController.class);

    private final AuthService authService;
    private final EmailVerificationService emailVerification;
    private final MfaService mfaService;
    private final StepUpPolicy stepUp;
    private final RateLimiter rateLimiter;
    private final RateLimitProperties limits;

    public AuthController(AuthService authService, EmailVerificationService emailVerification, MfaService mfaService,
                          StepUpPolicy stepUp, RateLimiter rateLimiter, RateLimitProperties limits) {
        this.authService = authService;
        this.emailVerification = emailVerification;
        this.mfaService = mfaService;
        this.stepUp = stepUp;
        this.rateLimiter = rateLimiter;
        this.limits = limits;
    }

    @PostMapping("/auth/register")
    @ResponseStatus(HttpStatus.CREATED)
    public TokenResponse register(@Valid @RequestBody RegisterRequest req, HttpServletRequest http) {
        rateLimiter.check("register-ip", ClientIp.of(http), limits.registerPerHour(), Duration.ofHours(1));
        AuthService.Registered registered = authService.register(req.email(), req.password(), req.displayName());
        sendVerificationQuietly(registered.userId());
        return registered.tokens();
    }

    @Operation(summary = "Password login; returns tokens, or an MFA challenge when two-step verification is on")
    @PostMapping("/auth/login")
    public LoginResponse login(@Valid @RequestBody LoginRequest req, HttpServletRequest http) {
        rateLimiter.check("login-ip", ClientIp.of(http), limits.loginPerMinute() * 5, Duration.ofMinutes(1));
        rateLimiter.check("login-email", req.email().trim().toLowerCase(), limits.loginPerMinute(),
                Duration.ofMinutes(1));
        return authService.login(req.email(), req.password());
    }

    @Operation(summary = "Complete an MFA login with a TOTP or recovery code")
    @PostMapping("/auth/mfa/verify")
    public TokenResponse verifyMfa(@Valid @RequestBody MfaVerifyRequest req, HttpServletRequest http) {
        rateLimiter.check("mfa-verify-ip", ClientIp.of(http), limits.mfaVerifyPerMinute(), Duration.ofMinutes(1));
        return authService.verifyMfa(req.challengeToken(), req.code());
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
    @Operation(summary = "Re-authenticate for a sensitive action (password, or MFA code when MFA is on)")
    @PostMapping("/auth/step-up")
    public AccessTokenResponse stepUp(@Valid @RequestBody StepUpRequest req) {
        UUID userId = CurrentActor.parentUserId();
        rateLimiter.check("step-up", userId.toString(), limits.stepUpPerMinute(), Duration.ofMinutes(1));
        return authService.stepUp(userId, req.password(), req.code());
    }

    @SecurityRequirement(name = "parentJwt")
    @GetMapping("/me")
    public MeResponse me() {
        return authService.me(CurrentActor.parentUserId());
    }

    @SecurityRequirement(name = "parentJwt")
    @Operation(summary = "Email a new verification code")
    @PostMapping("/auth/email/verification")
    @ResponseStatus(HttpStatus.ACCEPTED)
    public void sendEmailVerification() {
        UUID userId = CurrentActor.parentUserId();
        rateLimiter.check("email-verification-send", userId.toString(), limits.emailVerificationSendPerHour(),
                Duration.ofHours(1));
        emailVerification.sendCode(userId);
    }

    @SecurityRequirement(name = "parentJwt")
    @PostMapping("/auth/email/verify")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void verifyEmail(@Valid @RequestBody EmailCodeRequest req) {
        emailVerification.verify(CurrentActor.parentUserId(), req.code());
    }

    @SecurityRequirement(name = "parentJwt")
    @Operation(summary = "Start TOTP setup (requires recent sign-in)")
    @PostMapping("/auth/mfa/totp/setup")
    public TotpSetupResponse startTotpSetup() {
        UUID userId = CurrentActor.parentUserId();
        stepUp.requireRecentAuthentication();
        return mfaService.startSetup(userId);
    }

    @SecurityRequirement(name = "parentJwt")
    @Operation(summary = "Confirm TOTP setup with a code; returns one-time recovery codes")
    @PostMapping("/auth/mfa/totp/confirm")
    public RecoveryCodesResponse confirmTotpSetup(@Valid @RequestBody CodeRequest req) {
        UUID userId = CurrentActor.parentUserId();
        rateLimiter.check("mfa-confirm", userId.toString(), limits.mfaVerifyPerMinute(), Duration.ofMinutes(1));
        return mfaService.confirmSetup(userId, req.code());
    }

    @SecurityRequirement(name = "parentJwt")
    @Operation(summary = "Turn off two-step verification (requires recent step-up)")
    @PostMapping("/auth/mfa/disable")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void disableMfa() {
        UUID userId = CurrentActor.parentUserId();
        stepUp.requireRecentAuthentication();
        mfaService.disable(userId);
    }

    @SecurityRequirement(name = "parentJwt")
    @Operation(summary = "Replace recovery codes (requires recent step-up)")
    @PostMapping("/auth/mfa/recovery-codes")
    public RecoveryCodesResponse regenerateRecoveryCodes() {
        UUID userId = CurrentActor.parentUserId();
        stepUp.requireRecentAuthentication();
        return mfaService.regenerateRecoveryCodes(userId);
    }

    private void sendVerificationQuietly(UUID userId) {
        try {
            emailVerification.sendCode(userId);
        } catch (RuntimeException e) {
            // Registration must not fail because mail is down; the user can request a new code.
            log.warn("Could not send verification email for user {}: {}", userId, e.getClass().getSimpleName());
        }
    }
}
