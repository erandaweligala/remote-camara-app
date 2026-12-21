-- Milestone 4b: background status reporting (child opt-in) and parent push notifications.

-- Set only by the child device; changes how long silence is tolerated before the device counts as offline.
ALTER TABLE devices ADD COLUMN background_reporting BOOLEAN NOT NULL DEFAULT false;

CREATE TABLE push_tokens (
    id           UUID PRIMARY KEY,
    user_id      UUID         NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    token_hash   VARCHAR(64)  NOT NULL UNIQUE,   -- SHA-256, for lookup without decrypting
    token_enc    TEXT         NOT NULL,          -- AES-GCM (DATA_ENCRYPTION_KEY); needed to send
    platform     VARCHAR(16)  NOT NULL,
    created_at   TIMESTAMPTZ  NOT NULL,
    last_seen_at TIMESTAMPTZ  NOT NULL
);

CREATE INDEX ix_push_tokens_user ON push_tokens (user_id);
