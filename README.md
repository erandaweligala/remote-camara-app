# Family Safety

Consent-based parental-control product: a **parent app** and a **child app** (Flutter, Android first) backed by
a **Spring Boot** API. Remote features are always visible, permission-based and stoppable from the child device;
the product does not hide monitoring or bypass OS permission flows.

```text
apps/parent_app, apps/child_app   Flutter apps (milestone 2)
backend/family-safety-api         Java 21 / Spring Boot 3 modular monolith
infra/docker                      Local Postgres + Redis
docs/                             Plan, API, architecture, security, runbook
```

Status: **milestone 1** — backend auth, families, secure QR/code pairing with parent confirmation, unlink and
audit trail. See [docs/implementation-plan.md](docs/implementation-plan.md) and [docs/runbook.md](docs/runbook.md).
