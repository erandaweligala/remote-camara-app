-- Milestone 5b: parent-set daily limit and downtime schedules (shown and reminded on the phone, not enforced),
-- and a record of limit alerts already sent.

CREATE TABLE screen_time_rules (
    id                  UUID PRIMARY KEY,
    device_id           UUID        NOT NULL UNIQUE REFERENCES devices (id) ON DELETE CASCADE,
    daily_limit_minutes INT         NOT NULL CHECK (daily_limit_minutes BETWEEN 15 AND 1440),
    timezone            VARCHAR(64),
    enabled             BOOLEAN     NOT NULL,
    updated_by          UUID        REFERENCES users (id) ON DELETE SET NULL,
    updated_at          TIMESTAMPTZ NOT NULL
);

-- One row per day of week and window. ISO day of week: 1 = Monday … 7 = Sunday. end_time before start_time means
-- the window runs past midnight into the next day.
CREATE TABLE downtime_schedules (
    id          UUID PRIMARY KEY,
    device_id   UUID        NOT NULL REFERENCES devices (id) ON DELETE CASCADE,
    day_of_week SMALLINT    NOT NULL CHECK (day_of_week BETWEEN 1 AND 7),
    start_time  TIME        NOT NULL,
    end_time    TIME        NOT NULL CHECK (end_time <> start_time),
    timezone    VARCHAR(64),
    enabled     BOOLEAN     NOT NULL,
    updated_by  UUID        REFERENCES users (id) ON DELETE SET NULL,
    updated_at  TIMESTAMPTZ NOT NULL
);

CREATE INDEX ix_downtime_schedules_device ON downtime_schedules (device_id);

-- At most one "limit reached" alert per device and local day.
CREATE TABLE screen_time_alerts (
    device_id  UUID        NOT NULL REFERENCES devices (id) ON DELETE CASCADE,
    alert_date DATE        NOT NULL,
    kind       VARCHAR(32) NOT NULL,
    sent_at    TIMESTAMPTZ NOT NULL,
    PRIMARY KEY (device_id, alert_date, kind)
);
