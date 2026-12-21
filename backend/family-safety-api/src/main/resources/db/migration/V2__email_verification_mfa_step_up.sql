-- Milestone 3: email verification, TOTP MFA with recovery codes, step-up authentication.

ALTER TABLE users
    ADD COLUMN email_verified_at        TIMESTAMPTZ,
    ADD COLUMN totp_secret_enc          VARCHAR(255),   -- AES-GCM encrypted; never stored in plain text
    ADD COLUMN totp_pending_secret_enc  VARCHAR(255),   -- enrolment in progress, not yet confirmed
    ADD COLUMN totp_last_step           BIGINT,         -- last accepted TOTP time step (replay protection)
    ADD COLUMN mfa_enabled_at           TIMESTAMPTZ;

-- Every token issued from a refresh chain keeps the time and method of the original sign-in, so
-- refreshing never counts as re-authentication.
ALTER TABLE refresh_tokens
    ADD COLUMN auth_time  TIMESTAMPTZ  NOT NULL DEFAULT now(),
    ADD COLUMN amr        VARCHAR(64)  NOT NULL DEFAULT 'pwd';

CREATE TABLE email_verifications (
    id           UUID PRIMARY KEY,
    user_id      UUID         NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    email        VARCHAR(320) NOT NULL,   -- address the code was sent to
    code_hash    VARCHAR(64)  NOT NULL,
    attempts     INT          NOT NULL DEFAULT 0,
    expires_at   TIMESTAMPTZ  NOT NULL,
    consumed_at  TIMESTAMPTZ,
    created_at   TIMESTAMPTZ  NOT NULL
);
CREATE INDEX ix_email_verifications_user ON email_verifications (user_id, created_at DESC);

CREATE TABLE mfa_challenges (
    id           UUID PRIMARY KEY,
    user_id      UUID         NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    token_hash   VARCHAR(64)  NOT NULL,
    attempts     INT          NOT NULL DEFAULT 0,
    expires_at   TIMESTAMPTZ  NOT NULL,
    consumed_at  TIMESTAMPTZ,
    created_at   TIMESTAMPTZ  NOT NULL
);
CREATE UNIQUE INDEX ux_mfa_challenges_token ON mfa_challenges (token_hash);

CREATE TABLE mfa_recovery_codes (
    id          UUID PRIMARY KEY,
    user_id     UUID         NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    code_hash   VARCHAR(64)  NOT NULL,
    used_at     TIMESTAMPTZ,
    created_at  TIMESTAMPTZ  NOT NULL
);
CREATE INDEX ix_mfa_recovery_codes_user ON mfa_recovery_codes (user_id);
