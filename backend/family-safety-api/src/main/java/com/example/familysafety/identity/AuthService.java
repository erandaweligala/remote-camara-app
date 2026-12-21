package com.example.familysafety.identity;

import com.example.familysafety.audit.AuditEvent.ActorType;
import com.example.familysafety.audit.AuditEventType;
import com.example.familysafety.audit.AuditService;
import com.example.familysafety.common.crypto.SecureTokens;
import com.example.familysafety.common.error.ApiException;
import com.example.familysafety.common.error.ErrorCode;
import com.example.familysafety.common.security.SecurityProperties;
import com.example.familysafety.common.security.TokenService;
import com.example.familysafety.identity.AuthDtos.MeResponse;
import com.example.familysafety.identity.AuthDtos.TokenResponse;
import java.time.Clock;
import java.time.Instant;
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

    private final UserRepository users;
    private final RefreshTokenRepository refreshTokens;
    private final PasswordEncoder passwordEncoder;
    private final TokenService tokenService;
    private final SecurityProperties props;
    private final AuditService audit;
    private final Clock clock;
    /** Compared against when the email is unknown, so login timing does not reveal registered emails. */
    private final String dummyHash;

    public AuthService(UserRepository users, RefreshTokenRepository refreshTokens, PasswordEncoder passwordEncoder,
                       TokenService tokenService, SecurityProperties props, AuditService audit, Clock clock) {
        this.users = users;
        this.refreshTokens = refreshTokens;
        this.passwordEncoder = passwordEncoder;
        this.tokenService = tokenService;
        this.props = props;
        this.audit = audit;
        this.clock = clock;
        this.dummyHash = passwordEncoder.encode(UUID.randomUUID().toString());
    }

    @Transactional
    public TokenResponse register(String email, String password, String displayName) {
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
        return issueTokens(user.getId(), UUID.randomUUID(), now);
    }

    @Transactional
    public TokenResponse login(String email, String password) {
        Optional<User> found = users.findByEmailIgnoreCase(email.trim());
        String hash = found.map(User::getPasswordHash).orElse(dummyHash);
        boolean matches = passwordEncoder.matches(password, hash);
        if (found.isEmpty() || !matches || found.get().getStatus() != User.Status.ACTIVE) {
            throw new ApiException(ErrorCode.INVALID_CREDENTIALS, "Invalid email or password");
        }
        return issueTokens(found.get().getId(), UUID.randomUUID(), clock.instant());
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
        return issueTokens(user.getId(), token.getChainId(), now);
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

    private TokenResponse issueTokens(UUID userId, UUID chainId, Instant now) {
        String rawRefresh = SecureTokens.randomToken(REFRESH_PREFIX, 32);
        Instant refreshExp = now.plus(props.refreshTokenTtl());
        refreshTokens.save(new RefreshToken(userId, SecureTokens.sha256Hex(rawRefresh), chainId, refreshExp, now));
        TokenService.IssuedAccessToken access = tokenService.issueParentAccessToken(userId);
        return TokenResponse.bearer(access.token(), access.expiresAt(), rawRefresh, refreshExp);
    }
}
