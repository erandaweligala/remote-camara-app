package com.example.familysafety.notification;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;
import java.util.UUID;

/** A parent app installation that can receive notifications. The raw token is stored encrypted. */
@Entity
@Table(name = "push_tokens")
public class PushToken {

    @Id
    private UUID id;

    @Column(name = "user_id", nullable = false)
    private UUID userId;

    @Column(name = "token_hash", nullable = false, unique = true)
    private String tokenHash;

    @Column(name = "token_enc", nullable = false)
    private String tokenEnc;

    @Column(nullable = false)
    private String platform;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    @Column(name = "last_seen_at", nullable = false)
    private Instant lastSeenAt;

    protected PushToken() {
    }

    public PushToken(UUID userId, String tokenHash, String tokenEnc, String platform, Instant now) {
        this.id = UUID.randomUUID();
        this.userId = userId;
        this.tokenHash = tokenHash;
        this.tokenEnc = tokenEnc;
        this.platform = platform;
        this.createdAt = now;
        this.lastSeenAt = now;
    }

    /** The same installation re-registered, possibly after another parent signed in on that phone. */
    void reassign(UUID newUserId, Instant now) {
        this.userId = newUserId;
        this.lastSeenAt = now;
    }

    public UUID getId() { return id; }
    public UUID getUserId() { return userId; }
    public String getTokenHash() { return tokenHash; }
    public String getTokenEnc() { return tokenEnc; }
    public String getPlatform() { return platform; }
    public Instant getLastSeenAt() { return lastSeenAt; }
}
