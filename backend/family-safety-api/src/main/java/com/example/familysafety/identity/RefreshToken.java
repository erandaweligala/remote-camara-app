package com.example.familysafety.identity;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;
import java.util.UUID;

@Entity
@Table(name = "refresh_tokens")
public class RefreshToken {

    @Id
    private UUID id;

    @Column(name = "user_id", nullable = false)
    private UUID userId;

    @Column(name = "token_hash", nullable = false)
    private String tokenHash;

    @Column(name = "chain_id", nullable = false)
    private UUID chainId;

    @Column(name = "expires_at", nullable = false)
    private Instant expiresAt;

    @Column(name = "revoked_at")
    private Instant revokedAt;

    /** Time and method of the original sign-in; carried unchanged through every rotation. */
    @Column(name = "auth_time", nullable = false)
    private Instant authTime;

    @Column(name = "amr", nullable = false)
    private String amr;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    protected RefreshToken() {
    }

    public RefreshToken(UUID userId, String tokenHash, UUID chainId, Instant expiresAt, Instant authTime,
                        String amr, Instant now) {
        this.authTime = authTime;
        this.amr = amr;
        this.id = UUID.randomUUID();
        this.userId = userId;
        this.tokenHash = tokenHash;
        this.chainId = chainId;
        this.expiresAt = expiresAt;
        this.createdAt = now;
    }

    public boolean isUsable(Instant now) {
        return revokedAt == null && expiresAt.isAfter(now);
    }

    public void revoke(Instant now) {
        if (revokedAt == null) {
            revokedAt = now;
        }
    }

    public UUID getId() { return id; }
    public UUID getUserId() { return userId; }
    public UUID getChainId() { return chainId; }
    public Instant getRevokedAt() { return revokedAt; }
    public Instant getAuthTime() { return authTime; }
    public String getAmr() { return amr; }
}
