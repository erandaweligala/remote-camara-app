package com.example.familysafety.pairing;

import com.example.familysafety.device.Capability;
import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;
import java.util.List;
import java.util.UUID;
import org.hibernate.annotations.JdbcTypeCode;
import org.hibernate.type.SqlTypes;

@Entity
@Table(name = "pairing_requests")
public class PairingRequest {

    @Id
    private UUID id;

    @Column(name = "family_id", nullable = false)
    private UUID familyId;

    @Column(name = "child_profile_id", nullable = false)
    private UUID childProfileId;

    @Column(name = "created_by", nullable = false)
    private UUID createdBy;

    @Column(name = "token_hash", nullable = false)
    private String tokenHash;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "requested_capabilities", nullable = false, columnDefinition = "jsonb")
    private List<Capability> requestedCapabilities;

    @Column(name = "expires_at", nullable = false)
    private Instant expiresAt;

    @Column(name = "consumed_at")
    private Instant consumedAt;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    protected PairingRequest() {
    }

    public PairingRequest(UUID familyId, UUID childProfileId, UUID createdBy, String tokenHash,
                          List<Capability> requestedCapabilities, Instant expiresAt, Instant now) {
        this.id = UUID.randomUUID();
        this.familyId = familyId;
        this.childProfileId = childProfileId;
        this.createdBy = createdBy;
        this.tokenHash = tokenHash;
        this.requestedCapabilities = List.copyOf(requestedCapabilities);
        this.expiresAt = expiresAt;
        this.createdAt = now;
    }

    public boolean isRedeemable(Instant now) {
        return consumedAt == null && expiresAt.isAfter(now);
    }

    public UUID getId() { return id; }
    public UUID getFamilyId() { return familyId; }
    public UUID getChildProfileId() { return childProfileId; }
    public UUID getCreatedBy() { return createdBy; }
    public List<Capability> getRequestedCapabilities() { return requestedCapabilities; }
    public Instant getExpiresAt() { return expiresAt; }
    public Instant getConsumedAt() { return consumedAt; }
}
