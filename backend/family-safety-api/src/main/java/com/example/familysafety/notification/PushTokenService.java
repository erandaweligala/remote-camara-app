package com.example.familysafety.notification;

import com.example.familysafety.common.crypto.DataEncryptor;
import com.example.familysafety.common.crypto.SecureTokens;
import com.example.familysafety.notification.PushDtos.PushStatusResponse;
import java.time.Clock;
import java.util.UUID;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class PushTokenService {

    private final PushTokenRepository tokens;
    private final DataEncryptor encryptor;
    private final PushSender sender;
    private final Clock clock;

    public PushTokenService(PushTokenRepository tokens, DataEncryptor encryptor, PushSender sender, Clock clock) {
        this.tokens = tokens;
        this.encryptor = encryptor;
        this.sender = sender;
        this.clock = clock;
    }

    /** Idempotent. A token already held by another parent (same phone, new sign-in) moves to this parent. */
    @Transactional
    public void register(UUID userId, String rawToken, String platform) {
        String hash = SecureTokens.sha256Hex(rawToken);
        tokens.findByTokenHash(hash).ifPresentOrElse(
                t -> t.reassign(userId, clock.instant()),
                () -> tokens.save(new PushToken(userId, hash, encryptor.encrypt(rawToken), platform,
                        clock.instant())));
    }

    @Transactional
    public void unregister(UUID userId, String rawToken) {
        tokens.deleteByTokenHashAndUserId(SecureTokens.sha256Hex(rawToken), userId);
    }

    @Transactional(readOnly = true)
    public PushStatusResponse status(UUID userId) {
        return new PushStatusResponse(sender.available(), tokens.findByUserId(userId).size());
    }
}
