package com.example.familysafety.identity.mfa;

import com.example.familysafety.audit.AuditEvent.ActorType;
import com.example.familysafety.audit.AuditEventType;
import com.example.familysafety.audit.AuditService;
import com.example.familysafety.common.crypto.DataEncryptor;
import com.example.familysafety.common.crypto.SecureTokens;
import com.example.familysafety.identity.User;
import java.time.Clock;
import java.time.Instant;
import java.util.Map;
import java.util.Optional;
import java.util.OptionalLong;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

/** Checks a second-factor code for a user: a 6-digit TOTP code or a one-time recovery code. */
@Component
public class MfaVerifier {

    public enum Method {
        TOTP("mfa"), RECOVERY_CODE("rcv");

        public final String amr;

        Method(String amr) {
            this.amr = amr;
        }
    }

    private final DataEncryptor encryptor;
    private final RecoveryCodeRepository recoveryCodes;
    private final AuditService audit;
    private final Clock clock;

    public MfaVerifier(DataEncryptor encryptor, RecoveryCodeRepository recoveryCodes, AuditService audit, Clock clock) {
        this.encryptor = encryptor;
        this.recoveryCodes = recoveryCodes;
        this.audit = audit;
        this.clock = clock;
    }

    /** Must run inside the caller's transaction: it records the TOTP step / consumes the recovery code. */
    @Transactional(propagation = Propagation.MANDATORY)
    public Optional<Method> verify(User user, String rawCode) {
        if (!user.isMfaEnabled() || rawCode == null) {
            return Optional.empty();
        }
        String code = rawCode.trim().replace(" ", "");
        Instant now = clock.instant();
        if (code.matches("\\d{6}")) {
            OptionalLong step = Totp.verify(encryptor.decrypt(user.getTotpSecretEnc()), code,
                    now.getEpochSecond(), user.getTotpLastStep());
            if (step.isPresent()) {
                user.recordTotpStep(step.getAsLong());
                return Optional.of(Method.TOTP);
            }
            return Optional.empty();
        }
        Optional<RecoveryCode> recovery = recoveryCodes.findUnusedForUpdate(user.getId(), hashRecoveryCode(code));
        if (recovery.isPresent()) {
            recovery.get().markUsed(now);
            audit.record(ActorType.USER, user.getId(), null, null, AuditEventType.MFA_RECOVERY_CODE_USED,
                    Map.of("remaining", recoveryCodes.countUnused(user.getId())));
            return Optional.of(Method.RECOVERY_CODE);
        }
        return Optional.empty();
    }

    static String hashRecoveryCode(String code) {
        return SecureTokens.sha256Hex(SecureTokens.normalizePairingCode(code));
    }
}
