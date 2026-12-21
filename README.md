# Family Safety

Consent-based parental-control product: a **parent app** and a **child app** (Flutter, Android first) backed by
a **Spring Boot** API. Remote features are always visible, permission-based and stoppable from the child device;
the product does not hide monitoring or bypass OS permission flows.

```text
apps/parent_app, apps/child_app   Flutter apps (Android first)
packages/fs_core                  Shared Dart: API client, models, secure storage, design system
backend/family-safety-api         Java 21 / Spring Boot 3 modular monolith
infra/docker                      Local Postgres, Redis, Mailpit
docs/                             Plan, API, architecture, security, runbook
```

Status: **milestone 3** — backend auth with email verification, optional TOTP two-step verification,
recovery codes and step-up re-authentication for sensitive actions; families, secure QR/code pairing with child consent and parent
confirmation, unlink from either side, audit trail; parent and child Flutter apps for these flows. Device
features (usage, location, screen sharing) are not implemented yet and the apps say so. See [docs/implementation-plan.md](docs/implementation-plan.md) and [docs/runbook.md](docs/runbook.md).
