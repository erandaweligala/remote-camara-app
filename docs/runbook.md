# Runbook

## Local development

```bash
docker compose -f infra/docker/docker-compose.yml up -d
cd backend/family-safety-api
mvn spring-boot:run -Dspring-boot.run.profiles=dev
```

- API: http://localhost:8080/api/v1 · Swagger UI: http://localhost:8080/swagger-ui.html
- Mail (Mailpit): verification emails are caught at http://localhost:8025 — nothing is delivered.
- Health: `/actuator/health/liveness`, `/actuator/health/readiness` · Metrics: `/actuator/prometheus`

## Mobile apps

Flutter 3.50 stable. With the backend running locally and an Android emulator:

```bash
cd apps/parent_app && flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080
cd apps/child_app  && flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080
```

`flutter analyze && flutter test` in `packages/fs_core`, `apps/parent_app`, `apps/child_app`.
`apps/parent_app/test/backend_contract_test.dart` exercises the real client against a live backend when
`FS_E2E_BASE_URL` is set (e.g. `http://localhost:8080`); it reads the verification code from Mailpit
(`FS_E2E_MAILPIT_URL`, default `http://localhost:8025`).

## Device status and live updates

- Presence settings: `familysafety.presence.heartbeat-interval` (PT60S), `offline-after` (PT3M),
  `sweep-interval` (PT30S), `telemetry-retention` (P30D). Each API instance runs the sweep; it is safe to run
  concurrently.
- Live events go through the Redis channel `familysafety.realtime.channel` (`fs:family-events`). Watch
  `familysafety.realtime.relay.failed` (events delivered only locally because Redis was unavailable).
- Behind a load balancer, `/ws` needs WebSocket upgrade support and an idle timeout above 60 s.

## Background check-ins and alerts (M4b)

- Presence: `familysafety.presence.background-interval` (PT15M), `background-offline-after` (PT45M).
- Server push: set `FCM_PROJECT_ID` and `FCM_CREDENTIALS_FILE` (path to a Firebase service-account JSON with
  the *Firebase Cloud Messaging API* enabled; keep it in the secret store, never in the repository). Without both,
  push is disabled and `GET /me/push` reports `available: false`.
- Parent app alerts need a Firebase Android app for the parent package, passed at build time:

  ```bash
  flutter build apk --dart-define=API_BASE_URL=… --dart-define=FIREBASE_API_KEY=… \
    --dart-define=FIREBASE_APP_ID=… --dart-define=FIREBASE_MESSAGING_SENDER_ID=… --dart-define=FIREBASE_PROJECT_ID=…
  ```

  Without them the app shows "Alerts are not set up in this build".
- The child app's background job is an Android WorkManager periodic task (`family_safety.status_check_in`,
  network required). Android may defer it under Doze or battery saver; that is expected.

## Screen-time rules (M5b)

- No settings. Limit alerts use the push setup from M4b and need app usage to be shared.
- Reminder notifications on the phone come from background check-ins (channel "Screen-time reminders").

## App usage (M5a)

- Settings: `familysafety.usage.retention` (P90D), `upload-days` (7), `max-range-days` (31),
  `familysafety.rate-limit.usage-upload-per-hour` (30). Retention runs every 6 h.
- Kotlin plugin tests: `cd apps/child_app/android && ./gradlew :fs_usage_stats:testDebugUnitTest`.
- On a phone: *Settings → Apps → Special app access → Usage access → Family Safety Child* (the name of this
  screen varies by manufacturer; the app opens it directly).

## Tests

`mvn verify` runs unit tests (`*Test`) and integration tests (`*IT`). Integration tests need PostgreSQL
(`familysafety_test` database, created by the compose init script) and Redis on localhost; override with
`TEST_DB_URL`, `TEST_DB_USERNAME`, `TEST_DB_PASSWORD`. **They wipe the test database on start.** They use Redis
database 1 so their rate-limit counters do not affect a dev server on database 0.

## Production configuration

Required: `DB_URL`, `DB_USERNAME`, `DB_PASSWORD`, `REDIS_HOST`, `JWT_SECRET` (≥ 32 bytes),
`DATA_ENCRYPTION_KEY` (base64 of exactly 32 random bytes: `openssl rand -base64 32`; losing it makes enrolled
TOTP secrets unreadable), `MAIL_HOST`, `MAIL_PORT`, `MAIL_STARTTLS` (default true), `MAIL_USERNAME`, `MAIL_PASSWORD`, `MAIL_FROM`,
`SPRING_PROFILES_ACTIVE=prod` (JSON logs). Optional: `FCM_PROJECT_ID`, `FCM_CREDENTIALS_FILE` (push alerts). See `backend/family-safety-api/.env.example`.
