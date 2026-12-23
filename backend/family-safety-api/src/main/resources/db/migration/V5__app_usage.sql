-- Milestone 5a: daily app-usage summaries (Android Usage Access), never raw event streams.

ALTER TABLE devices
    ADD COLUMN usage_access_granted BOOLEAN,     -- null until the phone reports; false = Usage Access not granted
    ADD COLUMN timezone             VARCHAR(64); -- IANA zone the phone reports; usage dates are local to it

CREATE TABLE app_usage_daily (
    id                 UUID PRIMARY KEY,
    device_id          UUID         NOT NULL REFERENCES devices (id) ON DELETE CASCADE,
    package_name       VARCHAR(255) NOT NULL,
    app_label          VARCHAR(128) NOT NULL,
    usage_date         DATE         NOT NULL,
    foreground_seconds BIGINT       NOT NULL CHECK (foreground_seconds BETWEEN 0 AND 86400),
    recorded_at        TIMESTAMPTZ  NOT NULL
);

CREATE UNIQUE INDEX ux_app_usage_daily_device_package_date ON app_usage_daily (device_id, package_name, usage_date);
CREATE INDEX ix_app_usage_daily_device_date ON app_usage_daily (device_id, usage_date);
CREATE INDEX ix_app_usage_daily_date ON app_usage_daily (usage_date);
