package com.example.familysafety.identity;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;
import java.util.UUID;

@Entity
@Table(name = "users")
public class User {

    public enum Status { ACTIVE, DISABLED }

    @Id
    private UUID id;

    @Column(nullable = false)
    private String email;

    private String phone;

    @Column(name = "display_name", nullable = false)
    private String displayName;

    @Column(name = "password_hash", nullable = false)
    private String passwordHash;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false)
    private Status status;

    @Column(name = "email_verified", nullable = false)
    private boolean emailVerified;

    @Column(name = "mfa_enabled", nullable = false)
    private boolean mfaEnabled;

    @Column(name = "email_verified_at")
    private Instant emailVerifiedAt;

    @Column(name = "totp_secret_enc")
    private String totpSecretEnc;

    @Column(name = "totp_pending_secret_enc")
    private String totpPendingSecretEnc;

    @Column(name = "totp_last_step")
    private Long totpLastStep;

    @Column(name = "mfa_enabled_at")
    private Instant mfaEnabledAt;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    @Column(name = "updated_at", nullable = false)
    private Instant updatedAt;

    protected User() {
    }

    public User(String email, String displayName, String passwordHash, Instant now) {
        this.id = UUID.randomUUID();
        this.email = email;
        this.displayName = displayName;
        this.passwordHash = passwordHash;
        this.status = Status.ACTIVE;
        this.createdAt = now;
        this.updatedAt = now;
    }

    public void markEmailVerified(Instant now) {
        if (!emailVerified) {
            emailVerified = true;
            emailVerifiedAt = now;
            updatedAt = now;
        }
    }

    public void startTotpEnrollment(String encryptedSecret, Instant now) {
        totpPendingSecretEnc = encryptedSecret;
        updatedAt = now;
    }

    /** Promotes the pending secret; {@code acceptedStep} is recorded so the confirming code cannot be replayed. */
    public void enableMfa(long acceptedStep, Instant now) {
        if (totpPendingSecretEnc == null) {
            throw new IllegalStateException("No TOTP enrolment in progress");
        }
        totpSecretEnc = totpPendingSecretEnc;
        totpPendingSecretEnc = null;
        totpLastStep = acceptedStep;
        mfaEnabled = true;
        mfaEnabledAt = now;
        updatedAt = now;
    }

    public void disableMfa(Instant now) {
        totpSecretEnc = null;
        totpPendingSecretEnc = null;
        totpLastStep = null;
        mfaEnabled = false;
        mfaEnabledAt = null;
        updatedAt = now;
    }

    public void recordTotpStep(long step) {
        totpLastStep = step;
    }

    public UUID getId() { return id; }
    public String getTotpSecretEnc() { return totpSecretEnc; }
    public String getTotpPendingSecretEnc() { return totpPendingSecretEnc; }
    public Long getTotpLastStep() { return totpLastStep; }
    public String getEmail() { return email; }
    public String getPhone() { return phone; }
    public String getDisplayName() { return displayName; }
    public String getPasswordHash() { return passwordHash; }
    public Status getStatus() { return status; }
    public boolean isEmailVerified() { return emailVerified; }
    public boolean isMfaEnabled() { return mfaEnabled; }
    public Instant getCreatedAt() { return createdAt; }
}
