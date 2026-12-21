# Runbook

## Local development

```bash
docker compose -f infra/docker/docker-compose.yml up -d
cd backend/family-safety-api
mvn spring-boot:run -Dspring-boot.run.profiles=dev
```

- API: http://localhost:8080/api/v1 · Swagger UI: http://localhost:8080/swagger-ui.html
- Health: `/actuator/health/liveness`, `/actuator/health/readiness` · Metrics: `/actuator/prometheus`

## Mobile apps

Flutter 3.50 stable. With the backend running locally and an Android emulator:

```bash
cd apps/parent_app && flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080
cd apps/child_app  && flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080
```

`flutter analyze && flutter test` in `packages/fs_core`, `apps/parent_app`, `apps/child_app`.
`apps/parent_app/test/backend_contract_test.dart` exercises the real client against a live backend when
`FS_E2E_BASE_URL` is set.

## Tests

`mvn verify` runs unit tests (`*Test`) and integration tests (`*IT`). Integration tests need PostgreSQL
(`familysafety_test` database, created by the compose init script) and Redis on localhost; override with
`TEST_DB_URL`, `TEST_DB_USERNAME`, `TEST_DB_PASSWORD`. **They wipe the test database on start.** They use Redis
database 1 so their rate-limit counters do not affect a dev server on database 0.

## Production configuration

Required: `DB_URL`, `DB_USERNAME`, `DB_PASSWORD`, `REDIS_HOST`, `JWT_SECRET` (≥ 32 bytes),
`SPRING_PROFILES_ACTIVE=prod` (JSON logs). See `backend/family-safety-api/.env.example`.
