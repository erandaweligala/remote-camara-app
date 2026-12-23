# Implementation plan

Source spec: *Parental Control & Remote Monitoring App — Implementation Specification* (§17 asks for this plan).

## Milestones

| # | Milestone | Spec phase | Status |
|---|-----------|-----------|--------|
| 1 | Monorepo, backend foundation: Postgres/Flyway, Redis, OpenAPI, validation, structured logs; auth, families, child profiles, secure pairing, confirm/unlink, audit | 1 (backend) | **Done** |
| 2 | Flutter parent + child apps and shared `fs_core` package: design system (blue header, rounded cards, bottom nav Device / Location / Family / My Account), auth with token refresh, family/children, QR + typed-code pairing with child consent and parent confirmation, device status, unlink from either side | 1 (apps) | **Done** |
| 3 | Email verification, MFA (TOTP) + step-up for sensitive actions, `/auth/mfa/verify` | 1 / §12 | **Done** |
| 4a | Heartbeat, battery/network telemetry, online/offline presence, child pause/resume, WebSocket `/ws` live updates, parent dashboard | 2 | **Done** |
| 4b | Opt-in background status check-ins (WorkManager, visible notification), parent alerts via FCM push (off until a Firebase project is configured) | 2 | **Done** |
| 5a | Kotlin `UsageStatsManager` plugin, Usage Access flow, daily per-app usage upload, parent usage chart | 3 | **Done** |
| 5b | Daily limits, downtime schedules, rule sync to the child app, threshold alerts | 3 | **Done** |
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

## Assumptions made in milestone 2

- Flutter 3.50 (stable). Material widgets come from the `material_ui` package (`package:flutter/material.dart`
  is deprecated since 3.47). Riverpod 3, go_router, dio, flutter_secure_storage, mobile_scanner, qr_flutter.
- Hand-written typed models instead of freezed/json_serializable (no codegen step yet; revisit when models grow).
- A shared Dart package `packages/fs_core` holds the API client, models, secure storage and design system.
- The parent app manages the parent's **first** family (multi-family switching later).
- Device features are not implemented yet, so every capability shows **"Not available yet"** and the child app
  states that nothing is being shared. No mock data is shown as real device capability.
- "Online" is shown only if the device was seen in the last 5 minutes; otherwise "Offline" with "last seen".
  Until heartbeats land (milestone 4) active devices will therefore show Offline.
- API base URL is a build-time `--dart-define=API_BASE_URL` (default `http://10.0.2.2:8080`); cleartext HTTP is
  allowed in debug builds only.

## Assumptions made in milestone 3

- **Email verification** by a 6-digit code (15 min, 5 attempts, stored as a hash), sent over plain SMTP.
  Registration sends the first code; failure to send does not fail registration. Mailpit stands in locally;
  the production provider is still open (question 3).
- **MFA is optional** and TOTP only (RFC 6238, SHA-1, 6 digits, 30 s, ±1 step, a code is accepted once).
  The secret is encrypted at rest with AES-256-GCM (`DATA_ENCRYPTION_KEY`). Enabling MFA issues
  **10 single-use recovery codes**, shown once and stored as hashes. SMS/email OTP are not offered.
- Login for an MFA account returns `MFA_REQUIRED` with a 5-minute, 5-attempt challenge instead of tokens.
- **Step-up**: sensitive actions need a sign-in no older than 5 minutes (`auth_time` claim). Otherwise the API
  answers `403 STEP_UP_REQUIRED` and the app asks for the password, or a TOTP/recovery code when MFA is on.
  Refreshing tokens keeps the original `auth_time`, so a refresh does not count as re-authentication.
- Step-up currently guards: creating a pairing request, starting MFA setup, disabling MFA, regenerating
  recovery codes. **Creating a pairing request also needs a verified email** (`403 EMAIL_NOT_VERIFIED`).
  Later milestones will add location access, remote sessions and guardian changes to the step-up list.

## Assumptions made in milestone 4a

- **Status sharing follows consent.** A device stores the capabilities the child agreed to at pairing. Heartbeat
  and telemetry are accepted only for `DEVICE_STATUS`, only from the confirmed device itself.
- **The child can pause status sharing at any time** from the child app; a parent cannot turn it back on. While
  paused, the parent sees "Sharing paused" and no battery/network values (the last snapshot is cleared; history
  rows stay until retention removes them).
- **Foreground only for now**: the child app reports battery and network about once a minute while it is open
  and stops when it leaves the screen. Background reporting needs WorkManager plus a visible notification and an
  Android build to verify; it is milestone 4b. The child app says "while this app is open".
- **Presence**: heartbeat interval 60 s, offline after 3 min of silence. The API computes `online` from the last
  contact as well as the stored flag, and the parent app re-checks it every 20 s, so stale data is never shown as
  online. A 30 s sweep marks silent devices offline and emits `DEVICE_OFFLINE` exactly once (conditional update).
- Status history (`device_telemetry`) is kept **30 days** (open question 8 covers location only).
- **WebSocket auth** uses a first message `AUTH` with the 15-minute access token (nothing in the URL); the socket is
  closed when that token expires unless the client re-authenticates. Membership is checked on every
  `SUBSCRIBE` and re-checked on re-auth. Events fan out across instances through Redis pub/sub after commit;
  if Redis is down, events reach only the local instance and clients fall back to polling every minute.
- Readings are accepted up to 24 h old (queued offline) and at most 2 min in the future; older readings are stored
  but never replace a newer snapshot.
- Device reporting is rate-limited to 12 calls per minute per device.

## Assumptions made in milestone 4b

- **Background sharing is a separate, explicit choice by the child** ("Also share when the app is closed"),
  off by default, offered only while status sharing is on. Turning it on shows Android's own notification
  permission dialog (Android 13+); if notifications are refused or later blocked, background sharing stays off
  or stops — the phone never shares in the background without the visible "Sharing device status with …"
  notification. The notification is re-shown on every check-in and removed when sharing stops.
- **Cadence is honest**: Android WorkManager runs about every 15 minutes at best and later under Doze or battery
  saver. The parent app shows such a device as **"Checking in"** ("Checked in 10 min ago"), never as "Online";
  "Online" still means heard from within 3 minutes. A background device is marked offline after **45 minutes**
  without a check-in (foreground devices: 3 minutes).
- Pausing status sharing, unlinking (either side) or a revoked credential stops background check-ins; the
  background job also stops itself on 401/404/409. Opening the child app reconciles phone and server.
- **Parent alerts (push)** are sent for: the child paused sharing, the phone was unlinked *from the phone*, and a
  background-reporting phone stopped checking in. Alerts carry the device name only. Parents turn alerts on per
  phone in *My Account*; signing out removes that phone's token from the server first. Tokens are stored
  encrypted (AES-GCM) and looked up by SHA-256 hash; tokens FCM reports as unregistered are deleted.
- **Push is off unless configured**: the server sends nothing without `FCM_PROJECT_ID` + `FCM_CREDENTIALS_FILE`
  and says so (`GET /me/push` → `available: false`); the parent app built without `FIREBASE_*` dart-defines says
  "Alerts are not set up in this build" instead of offering a switch that does nothing.
- **Verified**: debug APKs of both apps build (Android SDK 36, AGP from Flutter 3.50); unit/widget tests,
  backend ITs with a fake FCM endpoint and the live-backend contract test pass. **Not verified**: behaviour on
  a real phone (WorkManager timing, notifications) and real FCM delivery (no Firebase project yet).
- `workmanager` 0.10 still applies the Kotlin Gradle plugin; Flutter warns that a future release will require
  plugins to use built-in Kotlin. Watch for a workmanager update.

## Assumptions made in milestone 5a

- **Usage Access is granted only by the child in Android settings.** The child app explains what is collected
  (a daily total per app; nothing inside apps: no messages, photos or websites) and opens the system *Usage
  access* screen; it never bypasses it. Until access is granted the parent sees "Waiting for your child to allow
  Usage access" and nothing is read. If the child later turns access off, the phone reports it and the parent sees
  *Permission required* again.
- **Only daily per-app totals leave the phone** (spec §10.1). The Kotlin plugin `packages/fs_usage_stats` reads
  `UsageStatsManager` events for the period plus a 6 h look-back, aggregates foreground time per app locally
  (`UsageAggregator`, unit tested) and drops the home screen and apps without a launcher entry. Raw events are
  never sent.
- Each upload carries **yesterday and today** as whole local days in the phone's IANA time zone; a day replaces
  what was stored, so totals converge as the day goes on. Days up to 7 days back are accepted. Days with no
  upload are shown as "no report", never as zero.
- Uploads happen while the child app is open (at once, then every 15 min) and with background check-ins when the
  child turned those on (the notification then says "Battery, network and daily app usage").
- **The child can pause app usage** separately from device status. While paused the parent sees the pause and no
  usage data (stored days stay until retention).
- Totals are labelled "as Android reports it": they can differ slightly from Digital Wellbeing, and some
  manufacturers report fewer events.
- Daily summaries are kept **90 days** (`familysafety.usage.retention`), see open question 11.
- App names come from the phone (`app_label`, an addition to the spec's table); they are cleaned and length-limited.

## Assumptions made in milestone 5b

- **Rules are reminders, not locks** (spec §10.5). A personal phone without device-owner / Family Link management
  cannot have other apps blocked by an ordinary app, so the parent app, the child app and the reminders all say
  "Family Safety can't lock apps". Nothing is presented as enforced.
- **Daily limit**: 15 min – 24 h, counted from the reported app usage (M5a). The child sees the limit, the time
  left and a progress bar; without app usage the child sees the limit only, and there are no alerts.
- **Downtime**: windows per day of week in the phone's local time; an end before the start runs into the next
  morning. The parent editor adds the same times to several days at once.
- **Sync**: the phone reads rules when the app opens, every 15 min while open, and with each background check-in;
  the last copy is cached for offline use. A change can take up to ~15 min to reach a closed phone.
- **Reminders on the phone** are ordinary notifications ("almost up" 10 min before, "limit reached", "downtime
  until …"), each at most once per day / window, shown from background check-ins, so only when the child turned
  those on. They can arrive up to ~15 min late.
- **Parent alert**: one push per device and local day when today's reported total reaches the limit
  (`SCREEN_TIME_LIMIT_REACHED`), from the usage upload.
- **The child can turn reminders off** (pauses `SCREEN_TIME_RULES`). The parent sees this, and no limit alerts are
  sent while off. Rules stay visible to the child.

## Deviations / additions to the spec

- Pairing flow is **preview → redeem → parent confirm** to satisfy §5.2 steps 5–7:
  `POST /pairing/preview` (child sees family, child name, requested capabilities; nothing consumed),
  `POST /devices/pair` (consumes code, creates device `PENDING_CONFIRMATION`, returns credential once),
  `POST /devices/{id}/confirm` (parent activates). A pending device can only read/unlink itself.
- Added `POST /families/{id}/children`, `GET /families`, `GET /me`, `GET /families/{id}/audit-events`.
- Added `pairing_requests.child_profile_id` and `requested_capabilities`, `devices.pairing_request_id`
  and `confirmed_at`, `users.display_name` and `email_verified`, and the `refresh_tokens` table.
- Added `PUT /devices/{id}/sharing` (child pause/resume) and `DEVICE_STATUS_CHANGED` / `PAUSED_BY_CHILD`.
  Telemetry is also accepted as a heartbeat, so the child app sends one call per minute.
- Added `PUT /devices/{id}/background-reporting`, `devices.background_reporting`, `GET /me/push`,
  `PUT /me/push-tokens`, `POST /me/push-tokens/unregister` and the `push_tokens` table (M4b). Status responses
  add `live`, `backgroundReporting` and `backgroundIntervalSeconds`.
- Added `GET /devices/{id}/rules`, `PUT /devices/{id}/rules/screen-time`, `PUT /devices/{id}/rules/downtime`
  (replaces all windows), `screen_time_alerts` table, `timezone` columns kept on both rule tables (M5b).
- Added `POST /devices/{id}/usage/daily` (several days per call), `PUT /devices/{id}/usage-access`,
  `GET /devices/{id}/usage?from&to`, `app_usage_daily.app_label`, `devices.usage_access_granted` and
  `devices.timezone` (M5a).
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
10. **New (M3):** Should MFA be mandatory for parents, at least before enabling location or screen sharing?
11. **New (M4):** How long may status history be kept, and should a parent see a history graph or only the
    latest reading? (Usage summaries currently 90 days.)
12. **New (M4):** Which Firebase project / account hosts FCM? Alerts currently cover sharing paused, unlinked
    from the phone and background check-ins stopping; should low battery or others be added?
13. **New:** Should pending (redeemed but unconfirmed) devices expire automatically, and after how long?
14. **New:** Should a parent be able to remove a child profile, and what happens to its devices and data?
15. **New (M4b):** Is a ~15-minute background check-in acceptable, or is a foreground service (permanent
    notification, more battery) wanted for specific cases?
16. **New (M5a):** Should parents see package names as well as app names, and should some apps (e.g. phone,
    messages) be excluded from usage reports by default?
17. **New (M5b):** Should a child be able to ask for more time from the phone (a request the parent approves), and
    should there be per-app limits? Both are possible as reminders only.
