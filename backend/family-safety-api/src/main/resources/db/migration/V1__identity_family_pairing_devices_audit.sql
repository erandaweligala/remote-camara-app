-- Phase 1 foundation schema: identity, families, pairing, devices, audit.
-- All timestamps are UTC (TIMESTAMPTZ); all primary keys are application-generated UUIDs.

CREATE TABLE users (
    id              UUID PRIMARY KEY,
    email           VARCHAR(320) NOT NULL,
    phone           VARCHAR(32),
    display_name    VARCHAR(100) NOT NULL,
    password_hash   VARCHAR(255) NOT NULL,
    status          VARCHAR(32)  NOT NULL,
    email_verified  BOOLEAN      NOT NULL DEFAULT FALSE,
    mfa_enabled     BOOLEAN      NOT NULL DEFAULT FALSE,
    created_at      TIMESTAMPTZ  NOT NULL,
    updated_at      TIMESTAMPTZ  NOT NULL
);
CREATE UNIQUE INDEX ux_users_email ON users (lower(email));
CREATE UNIQUE INDEX ux_users_phone ON users (phone) WHERE phone IS NOT NULL;

CREATE TABLE refresh_tokens (
    id           UUID PRIMARY KEY,
    user_id      UUID         NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    token_hash   VARCHAR(64)  NOT NULL,
    chain_id     UUID         NOT NULL,   -- all rotations of one login share a chain
    expires_at   TIMESTAMPTZ  NOT NULL,
    revoked_at   TIMESTAMPTZ,
    created_at   TIMESTAMPTZ  NOT NULL
);
CREATE UNIQUE INDEX ux_refresh_tokens_hash ON refresh_tokens (token_hash);
CREATE INDEX ix_refresh_tokens_chain ON refresh_tokens (chain_id);

CREATE TABLE families (
    id          UUID PRIMARY KEY,
    name        VARCHAR(100) NOT NULL,
    created_by  UUID         NOT NULL REFERENCES users (id),
    created_at  TIMESTAMPTZ  NOT NULL
);

-- user_id is NULL for CHILD_PROFILE members that have no login of their own.
CREATE TABLE family_members (
    id            UUID PRIMARY KEY,
    family_id     UUID         NOT NULL REFERENCES families (id) ON DELETE CASCADE,
    user_id       UUID         REFERENCES users (id),
    display_name  VARCHAR(100) NOT NULL,
    role          VARCHAR(32)  NOT NULL CHECK (role IN ('PARENT', 'CO_PARENT', 'CHILD_PROFILE')),
    status        VARCHAR(32)  NOT NULL,
    created_at    TIMESTAMPTZ  NOT NULL,
    CHECK (role = 'CHILD_PROFILE' OR user_id IS NOT NULL)
);
CREATE INDEX ix_family_members_family ON family_members (family_id);
CREATE UNIQUE INDEX ux_family_members_user ON family_members (family_id, user_id) WHERE user_id IS NOT NULL;

CREATE TABLE pairing_requests (
    id                UUID PRIMARY KEY,
    family_id         UUID         NOT NULL REFERENCES families (id) ON DELETE CASCADE,
    child_profile_id  UUID         NOT NULL REFERENCES family_members (id) ON DELETE CASCADE,
    created_by        UUID         NOT NULL REFERENCES users (id),
    token_hash        VARCHAR(64)  NOT NULL,
    requested_capabilities JSONB   NOT NULL,   -- shown to the child before they accept pairing
    expires_at        TIMESTAMPTZ  NOT NULL,
    consumed_at       TIMESTAMPTZ,
    created_at        TIMESTAMPTZ  NOT NULL
);
CREATE UNIQUE INDEX ux_pairing_requests_token ON pairing_requests (token_hash);
CREATE INDEX ix_pairing_requests_family ON pairing_requests (family_id);

CREATE TABLE devices (
    id                UUID PRIMARY KEY,
    family_id         UUID         NOT NULL REFERENCES families (id) ON DELETE CASCADE,
    child_profile_id  UUID         NOT NULL REFERENCES family_members (id),
    pairing_request_id UUID        REFERENCES pairing_requests (id) ON DELETE SET NULL,
    platform          VARCHAR(16)  NOT NULL,
    device_name       VARCHAR(100) NOT NULL,
    device_model      VARCHAR(100),
    app_version       VARCHAR(32),
    device_status     VARCHAR(32)  NOT NULL,
    last_seen_at      TIMESTAMPTZ,
    created_at        TIMESTAMPTZ  NOT NULL,
    confirmed_at      TIMESTAMPTZ,
    revoked_at        TIMESTAMPTZ
);
CREATE INDEX ix_devices_family ON devices (family_id);

CREATE TABLE device_credentials (
    id               UUID PRIMARY KEY,
    device_id        UUID         NOT NULL REFERENCES devices (id) ON DELETE CASCADE,
    credential_hash  VARCHAR(64)  NOT NULL,
    expires_at       TIMESTAMPTZ  NOT NULL,
    revoked_at       TIMESTAMPTZ,
    created_at       TIMESTAMPTZ  NOT NULL
);
CREATE UNIQUE INDEX ux_device_credentials_hash ON device_credentials (credential_hash);
CREATE INDEX ix_device_credentials_device ON device_credentials (device_id);

-- Audit metadata must never contain passwords, tokens, pairing secrets or precise location.
CREATE TABLE audit_events (
    id          UUID PRIMARY KEY,
    actor_type  VARCHAR(16)  NOT NULL,
    actor_id    UUID,
    family_id   UUID,
    device_id   UUID,
    event_type  VARCHAR(64)  NOT NULL,
    metadata    JSONB        NOT NULL DEFAULT '{}'::jsonb,
    created_at  TIMESTAMPTZ  NOT NULL
);
CREATE INDEX ix_audit_events_family_created ON audit_events (family_id, created_at DESC);
