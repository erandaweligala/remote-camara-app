package com.example.familysafety.family;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;
import java.util.UUID;

@Entity
@Table(name = "family_members")
public class FamilyMember {

    public enum Role {
        PARENT, CO_PARENT, CHILD_PROFILE;

        public boolean isGuardian() {
            return this == PARENT || this == CO_PARENT;
        }
    }

    public enum Status { ACTIVE, REMOVED }

    @Id
    private UUID id;

    @Column(name = "family_id", nullable = false)
    private UUID familyId;

    /** Null for child profiles, which have no login of their own. */
    @Column(name = "user_id")
    private UUID userId;

    @Column(name = "display_name", nullable = false)
    private String displayName;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false)
    private Role role;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false)
    private Status status;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    protected FamilyMember() {
    }

    private FamilyMember(UUID familyId, UUID userId, String displayName, Role role, Instant now) {
        this.id = UUID.randomUUID();
        this.familyId = familyId;
        this.userId = userId;
        this.displayName = displayName;
        this.role = role;
        this.status = Status.ACTIVE;
        this.createdAt = now;
    }

    public static FamilyMember guardian(UUID familyId, UUID userId, String displayName, Role role, Instant now) {
        if (!role.isGuardian()) {
            throw new IllegalArgumentException("Not a guardian role: " + role);
        }
        return new FamilyMember(familyId, userId, displayName, role, now);
    }

    public static FamilyMember childProfile(UUID familyId, String displayName, Instant now) {
        return new FamilyMember(familyId, null, displayName, Role.CHILD_PROFILE, now);
    }

    public boolean isActive() {
        return status == Status.ACTIVE;
    }

    public UUID getId() { return id; }
    public UUID getFamilyId() { return familyId; }
    public UUID getUserId() { return userId; }
    public String getDisplayName() { return displayName; }
    public Role getRole() { return role; }
    public Status getStatus() { return status; }
    public Instant getCreatedAt() { return createdAt; }
}
