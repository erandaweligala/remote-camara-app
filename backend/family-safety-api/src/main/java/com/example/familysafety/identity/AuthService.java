package com.example.familysafety.identity;

import com.example.familysafety.audit.AuditEvent.ActorType;
import com.example.familysafety.audit.AuditEventType;
import com.example.familysafety.audit.AuditService;
import com.example.familysafety.common.crypto.SecureTokens;
import com.example.familysafety.common.error.ApiException;
import com.example.familysafety.common.error.ErrorCode;
import com.example.familysafety.common.security.SecurityProperties;
import com.example.familysafety.common.security.TokenService;
import com.example.familysafety.identity.AuthDtos.AccessTokenResponse;
import com.example.familysafety.identity.AuthDtos.LoginResponse;
import com.example.familysafety.identity.AuthDtos.MeResponse;
import com.example.familysafety.identity.AuthDtos.TokenResponse;
import com.example.familysafety.identity.mfa.MfaChallenge;
import com.example.familysafety.identity.mfa.MfaChallengeRepository;
import com.example.familysafety.identity.mfa.MfaProperties;
import com.example.familysafety.identity.mfa.MfaVerifier;
import java.time.Clock;
import java.time.Instant;
import java.util.Arrays;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class AuthService {

    private static final Logger log = LoggerFactory.getLogger(AuthService.class);
    private static final String REFRESH_PREFIX = "fsr_";
    private static final String MFA_CHALLENGE_PREFIX = "fsm_";
    private static final String AMR_PASSWORD = "pwd";

    private final UserRepository users;
    private final RefreshTokenRepository refreshTokens;
    private final MfaChallengeRepository challenges;
    private final MfaVerifier mfaVerifier;
    private final MfaProperties mfaProps;
    private final PasswordEncoder passwordEncoder;
    private final TokenService tokenService;
    private final SecurityProperties props;
    private final AuditService audit;
    private final Clock clock;
    /** Compared against when the email is unknown, so login timing does not reveal registered emails. */
    private final String dummyHash;

    public AuthService(UserRepository users, RefreshTokenRepository refreshTokens, MfaChallengeRepository challenges,
                       MfaVerifier mfaVerifier, MfaProperties mfaProps, PasswordEncoder passwordEncoder,
                       TokenService tokenService, SecurityProperties props, AuditService audit, Clock clock) {
        this.users = users;
        this.refreshTokens = refreshTokens;
        this.challenges = challenges;
        this.mfaVerifier = mfaVerifier;
        this.mfaProps = mfaProps;
        this.passwordEncoder = passwordEncoder;
        this.tokenService = tokenService;
        this.props = props;
        this.audit = audit;
        this.clock = clock;
        this.dummyHash = passwordEncoder.encode(UUID.randomUUID().toString());
    }

    public record Registered(UUID userId, TokenResponse tokens) { }

    @Transactional
    public Registered register(String email, String password, String displayName) {
        String normalizedEmail = email.trim();
        if (users.existsByEmailIgnoreCase(normalizedEmail)) {
            throw new ApiException(ErrorCode.EMAIL_ALREADY_REGISTERED, "Email is already registered");
        }
        Instant now = clock.instant();
        User user = new User(normalizedEmail, displayName.trim(), passwordEncoder.encode(password), now);
        try {
            users.saveAndFlush(user);
        } catch (DataIntegrityViolationException e) {
            throw new ApiException(ErrorCode.EMAIL_ALREADY_REGISTERED, "Email is already registered");
        }
        audit.record(ActorType.USER, user.getId(), null, null, AuditEventType.USER_REGISTERED, Map.of());
        return new Registered(user.getId(), issueTokens(user.getId(), UUID.randomUUID(), now, List.of(AMR_PASSWORD)));
    }

    /** Password check. With MFA on, returns a short-lived challenge instead of tokens. */
    @Transactional
    public LoginResponse login(String email, String password) {
        User user = checkPassword(users.findByEmailIgnoreCase(email.trim()), password)
                .orElseThrow(() -> new ApiException(ErrorCode.INVALID_CREDENTIALS, "Invalid email or password"));
        Instant now = clock.instant();
        if (user.isMfaEnabled()) {
            String raw = SecureTokens.randomToken(MFA_CHALLENGE_PREFIX, 32);
            Instant exp = now.plus(mfaProps.challengeTtl());
            challenges.save(new MfaChallenge(user.getId(), SecureTokens.sha256Hex(raw), exp, now));
            return LoginResponse.mfaRequired(raw, exp);
        }
        return LoginResponse.authenticated(issueTokens(user.getId(), UUID.randomUUID(), now, List.of(AMR_PASSWORD)));
    }

    /** Second step of an MFA login. Attempts are counted even when the code is wrong. */
    @Transactional(noRollbackFor = ApiException.class)
    public TokenResponse verifyMfa(String rawChallenge, String code) {
        Instant now = clock.instant();
        MfaChallenge challenge = challenges.findByTokenHashForUpdate(SecureTokens.sha256Hex(rawChallenge))
                .filter(c -> c.isUsable(now, mfaProps.maxAttempts()))
                .orElseThrow(() -> new ApiException(ErrorCode.MFA_CHALLENGE_INVALID,
                        "Sign-in expired. Enter your password again."));
        challenge.recordAttempt();
        User user = users.findById(challenge.getUserId())
                .filter(u -> u.getStatus() == User.Status.ACTIVE)
                .orElseThrow(() -> new ApiException(ErrorCode.MFA_CHALLENGE_INVALID, "Sign-in expired"));
        MfaVerifier.Method method = mfaVerifier.verify(user, code)
                .orElseThrow(() -> new ApiException(ErrorCode.MFA_CODE_INVALID, "That code didn't work"));
        challenge.consume(now);
        return issueTokens(user.getId(), UUID.randomUUID(), now, List.of(AMR_PASSWORD, method.amr));
    }

    /**
     * Rotates a refresh token. Presenting an already-rotated (revoked) token is treated as theft:
     * the whole chain is revoked, forcing the legitimate user to log in again.
     */
    @Transactional(noRollbackFor = ApiException.class)
    public TokenResponse refresh(String rawRefreshToken) {
        Instant now = clock.instant();
        RefreshToken token = refreshTokens.findByTokenHashForUpdate(SecureTokens.sha256Hex(rawRefreshToken))
                .orElseThrow(() -> new ApiException(ErrorCode.INVALID_REFRESH_TOKEN, "Invalid refresh token"));
        if (token.getRevokedAt() != null) {
            log.warn("Refresh token reuse detected; revoking token chain {}", token.getChainId());
            refreshTokens.revokeChain(token.getChainId(), now);
            throw new ApiException(ErrorCode.INVALID_REFRESH_TOKEN, "Invalid refresh token");
        }
        if (!token.isUsable(now)) {
            throw new ApiException(ErrorCode.INVALID_REFRESH_TOKEN, "Invalid refresh token");
        }
        User user = users.findById(token.getUserId())
                .filter(u -> u.getStatus() == User.Status.ACTIVE)
                .orElseThrow(() -> new ApiException(ErrorCode.INVALID_REFRESH_TOKEN, "Invalid refresh token"));
        token.revoke(now);
        // Refreshing is not re-authentication: keep the original sign-in time and methods.
        return issueTokens(user.getId(), token.getChainId(), token.getAuthTime(), Arrays.asList(token.getAmr().split(",")));
    }

    /**
     * Step-up: proves the user is present now. MFA users must give a TOTP/recovery code; others their
     * password. Returns a fresh access token with a new auth_time; the refresh token is unchanged.
     */
    @Transactional(noRollbackFor = ApiException.class)
    public AccessTokenResponse stepUp(UUID userId, String password, String code) {
        User user = users.findById(userId).filter(u -> u.getStatus() == User.Status.ACTIVE)
                .orElseThrow(() -> new ApiException(ErrorCode.INVALID_CREDENTIALS, "Invalid credentials"));
        List<String> amr;
        if (user.isMfaEnabled()) {
            MfaVerifier.Method method = mfaVerifier.verify(user, code)
                    .orElseThrow(() -> new ApiException(ErrorCode.MFA_CODE_INVALID, "That code didn't work"));
            amr = List.of(method.amr);
        } else {
            if (password == null || !passwordEncoder.matches(password, user.getPasswordHash())) {
                throw new ApiException(ErrorCode.INVALID_CREDENTIALS, "Incorrect password");
            }
            amr = List.of(AMR_PASSWORD);
        }
        audit.record(ActorType.USER, userId, null, null, AuditEventType.STEP_UP_COMPLETED,
                Map.of("method", String.join(",", amr)));
        TokenService.IssuedAccessToken access = tokenService.issueParentAccessToken(userId, clock.instant(), amr);
        return new AccessTokenResponse(access.token(), access.expiresAt(), "Bearer");
    }

    /** Revokes the presented refresh token's whole chain (this login). Idempotent; unknown tokens are ignored. */
    @Transactional
    public void logout(String rawRefreshToken) {
        refreshTokens.findByTokenHashForUpdate(SecureTokens.sha256Hex(rawRefreshToken))
                .ifPresent(t -> refreshTokens.revokeChain(t.getChainId(), clock.instant()));
    }

    @Transactional(readOnly = true)
    public MeResponse me(UUID userId) {
        User u = users.findById(userId).orElseThrow(() -> ApiException.notFound("User"));
        return new MeResponse(u.getId(), u.getEmail(), u.getDisplayName(), u.isEmailVerified(), u.isMfaEnabled());
    }

    private Optional<User> checkPassword(Optional<User> found, String password) {
        String hash = found.map(User::getPasswordHash).orElse(dummyHash);
        boolean matches = passwordEncoder.matches(password, hash);
        return found.filter(u -> matches && u.getStatus() == User.Status.ACTIVE);
    }

    private TokenResponse issueTokens(UUID userId, UUID chainId, Instant authTime, List<String> amr) {
        Instant now = clock.instant();
        String rawRefresh = SecureTokens.randomToken(REFRESH_PREFIX, 32);
        Instant refreshExp = now.plus(props.refreshTokenTtl());
        refreshTokens.save(new RefreshToken(userId, SecureTokens.sha256Hex(rawRefresh), chainId, refreshExp,
                authTime, String.join(",", amr), now));
        TokenService.IssuedAccessToken access = tokenService.issueParentAccessToken(userId, authTime, amr);
        return TokenResponse.bearer(access.token(), access.expiresAt(), rawRefresh, refreshExp);
    }
}
