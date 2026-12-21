package com.example.familysafety.identity.email;

import com.example.familysafety.audit.AuditEvent.ActorType;
import com.example.familysafety.audit.AuditEventType;
import com.example.familysafety.audit.AuditService;
import com.example.familysafety.common.crypto.SecureTokens;
import com.example.familysafety.common.error.ApiException;
import com.example.familysafety.common.error.ErrorCode;
import com.example.familysafety.common.mail.EmailSender;
import com.example.familysafety.identity.User;
import com.example.familysafety.identity.UserRepository;
import java.security.MessageDigest;
import java.security.SecureRandom;
import java.nio.charset.StandardCharsets;
import java.time.Clock;
import java.time.Instant;
import java.util.Map;
import java.util.UUID;
import org.springframework.data.domain.PageRequest;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * Email ownership check with a 6-digit code (easy to type on a phone). Codes are short, so they are
 * protected by a short TTL, an attempt limit per code and a per-user send rate limit. Only hashes are stored.
 */
@Service
public class EmailVerificationService {

    private static final SecureRandom RANDOM = new SecureRandom();
    private static final String INVALID = "That code is wrong or has expired. Request a new one.";

    private final UserRepository users;
    private final EmailVerificationRepository verifications;
    private final EmailSender emailSender;
    private final EmailVerificationProperties props;
    private final AuditService audit;
    private final TransactionTemplate tx;
    private final Clock clock;

    public EmailVerificationService(UserRepository users, EmailVerificationRepository verifications,
                                    EmailSender emailSender, EmailVerificationProperties props, AuditService audit,
                                    TransactionTemplate tx, Clock clock) {
        this.users = users;
        this.verifications = verifications;
        this.emailSender = emailSender;
        this.props = props;
        this.audit = audit;
        this.tx = tx;
        this.clock = clock;
    }

    /**
     * Creates a new code (retiring older ones) and emails it. The code is committed before sending, so a
     * mail failure leaves a valid code the user can't see; they simply request another.
     */
    public void sendCode(UUID userId) {
        String code = String.format("%06d", RANDOM.nextInt(1_000_000));
        String email = tx.execute(status -> {
            User user = users.findById(userId).orElseThrow(() -> ApiException.notFound("User"));
            if (user.isEmailVerified()) {
                return null;
            }
            Instant now = clock.instant();
            verifications.retireOpen(userId, now);
            verifications.save(new EmailVerification(userId, user.getEmail(), hash(userId, code),
                    now.plus(props.codeTtl()), now));
            return user.getEmail();
        });
        if (email != null) {
            emailSender.send(email, "Your Family Safety verification code",
                    "Your verification code is " + code + ".\n\n"
                            + "It expires in " + props.codeTtl().toMinutes() + " minutes. "
                            + "If you didn't create a Family Safety account, you can ignore this email.");
        }
    }

    @Transactional(noRollbackFor = ApiException.class)
    public void verify(UUID userId, String code) {
        User user = users.findById(userId).orElseThrow(() -> ApiException.notFound("User"));
        if (user.isEmailVerified()) {
            return;
        }
        Instant now = clock.instant();
        EmailVerification v = verifications.findLatestOpenForUpdate(userId, PageRequest.of(0, 1)).stream()
                .findFirst()
                .filter(x -> x.isUsable(now, props.maxAttempts()))
                .orElseThrow(() -> new ApiException(ErrorCode.VERIFICATION_CODE_INVALID, INVALID));
        v.recordAttempt();
        String normalized = code == null ? "" : code.trim();
        boolean matches = MessageDigest.isEqual(v.getCodeHash().getBytes(StandardCharsets.UTF_8),
                hash(userId, normalized).getBytes(StandardCharsets.UTF_8));
        if (!matches || !v.getEmail().equalsIgnoreCase(user.getEmail())) {
            throw new ApiException(ErrorCode.VERIFICATION_CODE_INVALID, INVALID);
        }
        v.consume(now);
        user.markEmailVerified(now);
        audit.record(ActorType.USER, userId, null, null, AuditEventType.EMAIL_VERIFIED, Map.of());
    }

    private static String hash(UUID userId, String code) {
        return SecureTokens.sha256Hex(userId + ":" + code);
    }
}
