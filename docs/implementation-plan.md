# Implementation plan

Source spec: *Parental Control & Remote Monitoring App — Implementation Specification* (§17 asks for this plan).

## Milestones

| # | Milestone | Spec phase | Status |
|---|-----------|-----------|--------|
| 1 | Monorepo, backend foundation: Postgres/Flyway, Redis, OpenAPI, validation, structured logs; auth, families, child profiles, secure pairing, confirm/unlink, audit | 1 (backend) | **Done** |
| 2 | Flutter parent + child app shells: design system (blue header, rounded cards, bottom nav Device / Location / Family / My Account), auth, family, QR pairing (display + scan), unlink | 1 (apps) | Next |
| 3 | Email verification, MFA (TOTP) + step-up for sensitive actions, `/auth/mfa/verify` | 1 / §12 | |
| 4 | Heartbeat, telemetry (battery / network), online/stale status, FCM push, WebSocket `/ws` events | 2 | |
| 5 | Kotlin `UsageStatsManager` module, daily usage upload, screen-time rules, downtime schedules | 3 | |
| 6 | Permission-based location, retention job, geofences + alerts | 4 | |
| 7 | Remote-session state machine + signalling, MediaProjection, WebRTC/TURN (behind capability flag) | 5 | |
| 8 | Hardening: security review, load tests, store compliance, runbooks | 6 | |

Camera/microphone and iOS parity are separate workstreams after their own feasibility and privacy review.

## Assumptions made in milestone 1

- **Email + password** for parent sign-up; phone column exists but is unused.
- **BCrypt (cost 12)** for passwords (spec allows Argon2id or BCrypt).
- **HS256 JWT access tokens** (15 min) signed with a secret from the environment; opaque rotating
  **refresh tokens** (30 days) stored as SHA-256 hashes with reuse detection (reuse revokes the whole chain).
- **Device credentials** are opaque `fsd_` bearer tokens (365 days), hash-only storage, revoked on unlink.
- **Child profiles** are family members without a login (`family_members.user_id` is nullable for `CHILD_PROFILE`).
  A pairing request is always for a specific child profile.
- **Pairing code**: 12 Crockford-base32 chars (60 bits), 5-minute TTL, single use enforced by an atomic
  conditional `UPDATE`; QR payload is `familysafety://pair?code=<code>`. The same code can be typed by hand.
- **Rate limiter fails open** if Redis is down (Redis is not the source of truth); failures are counted in
  `familysafety.ratelimit.unavailable` for alerting.
- Non-members receive **404 rather than 403** for another family's resources so existence is not leaked.

## Deviations / additions to the spec

- Pairing flow is **preview → redeem → parent confirm** to satisfy §5.2 steps 5–7:
  `POST /pairing/preview` (child sees family, child name, requested capabilities; nothing consumed),
  `POST /devices/pair` (consumes code, creates device `PENDING_CONFIRMATION`, returns credential once),
  `POST /devices/{id}/confirm` (parent activates). A pending device can only read/unlink itself.
- Added `POST /families/{id}/children`, `GET /families`, `GET /me`, `GET /families/{id}/audit-events`.
- Added `pairing_requests.child_profile_id` and `requested_capabilities`, `devices.pairing_request_id`
  and `confirmed_at`, `users.display_name` and `email_verified`, and the `refresh_tokens` table.
- Only Phase 1 tables are migrated; telemetry/usage/location/session tables arrive with their milestones.

## Open questions (spec §18, still unresolved)

1. Android minimum supported version (affects MediaProjection, background location, usage APIs).
2. Personal family devices vs. managed/supervised (Device Owner) deployment for the first release.
3. Phone, email, or both for parent accounts; email-verification provider.
4. Expected child devices per family (drives rate limits and dashboard design).
5. Launch countries and legal review (child-data, consent, retention).
6. Cloud provider and hosting region; managed secret store.
7. Subscription model.
8. Location retention period.
9. Is screen sharing required in the first public release?
10. **New:** Should pending (redeemed but unconfirmed) devices expire automatically, and after how long?
11. **New:** Should a parent be able to remove a child profile, and what happens to its devices and data?
