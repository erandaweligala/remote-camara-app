package com.example.familysafety.identity.mfa;

import com.example.familysafety.audit.AuditEvent.ActorType;
import com.example.familysafety.audit.AuditEventType;
import com.example.familysafety.audit.AuditService;
import com.example.familysafety.common.crypto.DataEncryptor;
import com.example.familysafety.common.crypto.SecureTokens;
import com.example.familysafety.common.error.ApiException;
import com.example.familysafety.common.error.ErrorCode;
import com.example.familysafety.identity.User;
import com.example.familysafety.identity.UserRepository;
import com.example.familysafety.identity.mfa.MfaDtos.RecoveryCodesResponse;
import com.example.familysafety.identity.mfa.MfaDtos.TotpSetupResponse;
import java.net.URLEncoder;
import java.nio.charset.StandardCharsets;
import java.time.Clock;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.OptionalLong;
import java.util.UUID;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/** TOTP enrolment, confirmation, disabling and recovery codes. Callers enforce step-up first. */
@Service
public class MfaService {

    static final int RECOVERY_CODE_COUNT = 10;

    private final UserRepository users;
    private final RecoveryCodeRepository recoveryCodes;
    private final DataEncryptor encryptor;
    private final MfaProperties props;
    private final AuditService audit;
    private final Clock clock;

    public MfaService(UserRepository users, RecoveryCodeRepository recoveryCodes, DataEncryptor encryptor,
                      MfaProperties props, AuditService audit, Clock clock) {
        this.users = users;
        this.recoveryCodes = recoveryCodes;
        this.encryptor = encryptor;
        this.props = props;
        this.audit = audit;
        this.clock = clock;
    }

    @Transactional
    public TotpSetupResponse startSetup(UUID userId) {
        User user = load(userId);
        if (user.isMfaEnabled()) {
            throw new ApiException(ErrorCode.MFA_ALREADY_ENABLED, "Two-step verification is already on");
        }
        String secret = Totp.newSecret();
        user.startTotpEnrollment(encryptor.encrypt(secret), clock.instant());
        String label = enc(props.issuer()) + ":" + enc(user.getEmail());
        String uri = "otpauth://totp/" + label + "?secret=" + secret + "&issuer=" + enc(props.issuer())
                + "&algorithm=SHA1&digits=" + Totp.DIGITS + "&period=" + Totp.PERIOD_SECONDS;
        return new TotpSetupResponse(secret, uri);
    }

    @Transactional(noRollbackFor = ApiException.class)
    public RecoveryCodesResponse confirmSetup(UUID userId, String code) {
        User user = load(userId);
        if (user.isMfaEnabled()) {
            throw new ApiException(ErrorCode.MFA_ALREADY_ENABLED, "Two-step verification is already on");
        }
        if (user.getTotpPendingSecretEnc() == null) {
            throw new ApiException(ErrorCode.MFA_SETUP_NOT_STARTED, "Start two-step verification setup first");
        }
        Instant now = clock.instant();
        OptionalLong step = Totp.verify(encryptor.decrypt(user.getTotpPendingSecretEnc()), code,
                now.getEpochSecond(), null);
        if (step.isEmpty()) {
            throw new ApiException(ErrorCode.MFA_CODE_INVALID, "That code didn't match. Check the time on your phone.");
        }
        user.enableMfa(step.getAsLong(), now);
        List<String> codes = issueRecoveryCodes(userId, now);
        audit.record(ActorType.USER, userId, null, null, AuditEventType.MFA_ENABLED, Map.of());
        return new RecoveryCodesResponse(codes);
    }

    @Transactional
    public void disable(UUID userId) {
        User user = load(userId);
        if (!user.isMfaEnabled()) {
            throw new ApiException(ErrorCode.MFA_NOT_ENABLED, "Two-step verification is not on");
        }
        user.disableMfa(clock.instant());
        recoveryCodes.deleteAllForUser(userId);
        audit.record(ActorType.USER, userId, null, null, AuditEventType.MFA_DISABLED, Map.of());
    }

    @Transactional
    public RecoveryCodesResponse regenerateRecoveryCodes(UUID userId) {
        User user = load(userId);
        if (!user.isMfaEnabled()) {
            throw new ApiException(ErrorCode.MFA_NOT_ENABLED, "Two-step verification is not on");
        }
        List<String> codes = issueRecoveryCodes(userId, clock.instant());
        audit.record(ActorType.USER, userId, null, null, AuditEventType.MFA_RECOVERY_CODES_REGENERATED, Map.of());
        return new RecoveryCodesResponse(codes);
    }

    private List<String> issueRecoveryCodes(UUID userId, Instant now) {
        recoveryCodes.deleteAllForUser(userId);
        List<String> codes = new ArrayList<>(RECOVERY_CODE_COUNT);
        for (int i = 0; i < RECOVERY_CODE_COUNT; i++) {
            String code = SecureTokens.pairingCode(12);
            codes.add(code);
            recoveryCodes.save(new RecoveryCode(userId, MfaVerifier.hashRecoveryCode(code), now));
        }
        return codes;
    }

    private User load(UUID userId) {
        return users.findById(userId).orElseThrow(() -> ApiException.notFound("User"));
    }

    private static String enc(String s) {
        return URLEncoder.encode(s, StandardCharsets.UTF_8).replace("+", "%20");
    }
}
