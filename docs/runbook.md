# Runbook

## Local development

```bash
docker compose -f infra/docker/docker-compose.yml up -d
cd backend/family-safety-api
mvn spring-boot:run -Dspring-boot.run.profiles=dev
```

- API: http://localhost:8080/api/v1 · Swagger UI: http://localhost:8080/swagger-ui.html
- Health: `/actuator/health/liveness`, `/actuator/health/readiness` · Metrics: `/actuator/prometheus`

## Tests

`mvn verify` runs unit tests (`*Test`) and integration tests (`*IT`). Integration tests need PostgreSQL
(`familysafety_test` database, created by the compose init script) and Redis on localhost; override with
`TEST_DB_URL`, `TEST_DB_USERNAME`, `TEST_DB_PASSWORD`. **They wipe the test database on start.**

## Production configuration

Required: `DB_URL`, `DB_USERNAME`, `DB_PASSWORD`, `REDIS_HOST`, `JWT_SECRET` (≥ 32 bytes),
`SPRING_PROFILES_ACTIVE=prod` (JSON logs). See `backend/family-safety-api/.env.example`.
