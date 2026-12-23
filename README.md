# Family Safety

Consent-based parental-control product: a **parent app** and a **child app** (Flutter, Android first) backed by
a **Spring Boot** API. Remote features are always visible, permission-based and stoppable from the child device;
the product does not hide monitoring or bypass OS permission flows.

```text
apps/parent_app, apps/child_app   Flutter apps (Android first)
packages/fs_core                  Shared Dart: API client, models, secure storage, design system
packages/fs_usage_stats           Android Kotlin plugin: Usage Access check, per-app daily totals
backend/family-safety-api         Java 21 / Spring Boot 3 modular monolith
infra/docker                      Local Postgres, Redis, Mailpit
docs/                             Plan, API, architecture, security, runbook
```

Status: **milestone 5b** — parents set a daily limit and downtime; the child's phone shows them and sends
reminder notifications (nothing is locked: an ordinary app can't), and the parent gets one alert a day when the
limit is reached. The child can turn reminders off, and the parent sees that.
Earlier, **milestone 5a** — with the child's Usage Access (granted in Android settings), the child app sends daily
per-app totals and the parent sees a 7-day chart and app list; the child sees exactly what is sent and can pause it.
Earlier, **milestone 4b** — the child can opt in to background status check-ins (about every 15 minutes, always
with a visible notification on the phone; the parent sees "Checking in", not "Online"), and parents can turn on
push alerts (sharing paused, phone unlinked, check-ins stopped) once a Firebase project is configured.
Earlier: live device dashboard over WebSocket with battery, network and online/offline status (the child can
pause it at any time); email verification, optional TOTP two-step verification, step-up re-authentication; families, secure QR/code pairing with child consent and parent
confirmation, unlink from either side, audit trail; parent and child Flutter apps for these flows. Device
features (usage, location, screen sharing) are not implemented yet and the apps say so. See [docs/implementation-plan.md](docs/implementation-plan.md) and [docs/runbook.md](docs/runbook.md).
