-- Milestone 4: heartbeat, device status telemetry, presence.

ALTER TABLE devices
    ADD COLUMN consented_capabilities JSONB       NOT NULL DEFAULT '[]'::jsonb, -- what the child agreed to at pairing
    ADD COLUMN paused_capabilities    JSONB       NOT NULL DEFAULT '[]'::jsonb, -- what the child has paused since
    ADD COLUMN online                 BOOLEAN     NOT NULL DEFAULT false,
    ADD COLUMN battery_percent        SMALLINT    CHECK (battery_percent BETWEEN 0 AND 100),
    ADD COLUMN is_charging            BOOLEAN,
    ADD COLUMN network_type           VARCHAR(16),
    ADD COLUMN telemetry_recorded_at  TIMESTAMPTZ;

UPDATE devices d
SET consented_capabilities = p.requested_capabilities
FROM pairing_requests p
WHERE p.id = d.pairing_request_id;

-- The offline sweep only looks at devices currently marked online.
CREATE INDEX ix_devices_online_last_seen ON devices (last_seen_at) WHERE online;

CREATE TABLE device_telemetry (
    id              UUID PRIMARY KEY,
    device_id       UUID        NOT NULL REFERENCES devices (id) ON DELETE CASCADE,
    battery_percent SMALLINT    NOT NULL CHECK (battery_percent BETWEEN 0 AND 100),
    is_charging     BOOLEAN     NOT NULL,
    network_type    VARCHAR(16) NOT NULL,
    recorded_at     TIMESTAMPTZ NOT NULL,
    received_at     TIMESTAMPTZ NOT NULL
);

CREATE INDEX ix_device_telemetry_device_recorded ON device_telemetry (device_id, recorded_at DESC);
CREATE INDEX ix_device_telemetry_received ON device_telemetry (received_at);
