# API (v1)

Base path `/api/v1`. Live OpenAPI: `/v3/api-docs`, Swagger UI: `/swagger-ui.html`.
Errors are RFC 9457 problem documents with a stable `code` field (and `fields` for validation errors).

## Authentication

| Caller | Header |
|---|---|
| Parent | `Authorization: Bearer <JWT access token>` (claims `auth_time`, `amr`: `pwd`, `mfa` or `rcv`) |
| Child device | `Authorization: Bearer fsd_<device credential>` |

## Endpoints

| Method | Path | Caller | Notes |
|---|---|---|---|
| POST | `/auth/register` | public | email, password (12–128), displayName → tokens; emails a verification code |
| POST | `/auth/login` | public | rate-limited per email and IP; `status: AUTHENTICATED` + tokens, or `MFA_REQUIRED` + `mfaChallengeToken` |
| POST | `/auth/mfa/verify` | public | `{challengeToken, code}` (TOTP or recovery code) → tokens; rate-limited |
| POST | `/auth/refresh` | public | rotates; replaying an old token revokes the chain |
| POST | `/auth/logout` | public | body: refreshToken; revokes that login |
| GET | `/me` | parent | includes `emailVerified`, `mfaEnabled` |
| POST | `/auth/email/verification` | parent | send a new code (202); rate-limited |
| POST | `/auth/email/verify` | parent | `{code}` → 204 |
| POST | `/auth/step-up` | parent | `{password}` or, with MFA, `{code}` → fresh access token |
| POST | `/auth/mfa/totp/setup` | parent, step-up | → `secret`, `otpauthUri` (not yet active) |
| POST | `/auth/mfa/totp/confirm` | parent | `{code}` → recovery codes (shown once) |
| POST | `/auth/mfa/disable` | parent, step-up | 204 |
| POST | `/auth/mfa/recovery-codes` | parent, step-up | → new recovery codes; old ones stop working |
| POST | `/families` | parent | creator becomes `PARENT` |
| GET | `/families` | parent | families where caller is a guardian |
| GET | `/families/{familyId}` | parent | includes members |
| POST | `/families/{familyId}/children` | parent | create child profile |
| GET | `/families/{familyId}/devices` | parent | excludes revoked |
| GET | `/families/{familyId}/audit-events?page&size` | parent | newest first, size ≤ 100 |
| POST | `/families/{familyId}/pairing-requests` | parent, verified email, step-up | `{childProfileId, capabilities?}` → code shown once |
| POST | `/pairing/preview` | public | `{pairingCode}` → family/child/capabilities; does not consume |
| POST | `/devices/pair` | public | `{pairingCode, platform, deviceName, deviceModel?, appVersion?}` → credential shown once |
| POST | `/devices/{deviceId}/confirm` | parent | `PENDING_CONFIRMATION` → `ACTIVE` |
| GET | `/devices/{deviceId}` | parent or that device | includes `online`, `battery`, `network`, `capabilities` |
| GET | `/devices/{deviceId}/status` | parent or that device | `online`, `lastSeenAt`, `battery`, `network`, capability states, intervals |
| POST | `/devices/{deviceId}/heartbeat` | that device, confirmed | `{appVersion?}`; 409 `CAPABILITY_NOT_SHARED` while paused |
| POST | `/devices/{deviceId}/telemetry` | that device, confirmed | `{batteryPercent 0–100, charging, networkType, recordedAt?}`; also a heartbeat |
| PUT | `/devices/{deviceId}/sharing` | that device only | `{capability, paused}`; the child's pause/resume |
| PUT | `/devices/{deviceId}/background-reporting` | that device only | `{enabled}`; 409 `CAPABILITY_NOT_SHARED` when status sharing is off/paused |
| POST | `/devices/{deviceId}/usage/daily` | that device, confirmed | `{timezone, days: [{date, apps: [{packageName, label, foregroundSeconds}]}]}` → 204; 1–7 days, each within the last 7 local days, replaces that day; 409 when app usage is not shared or paused; 30/h |
| PUT | `/devices/{deviceId}/usage-access` | that device only | `{granted}` → 204; Android Usage Access state |
| GET | `/devices/{deviceId}/rules` | parent or that device | `{deviceId, timezone, paused, screenTime?: {enabled, dailyLimitMinutes, updatedAt}, downtime: {enabled, windows: [{dayOfWeek 1–7, start "HH:mm", end}], updatedAt}, version}`; 409 when not paired with screen-time rules |
| PUT | `/devices/{deviceId}/rules/screen-time` | parent | `{enabled, dailyLimitMinutes 15–1440}` → rules |
| PUT | `/devices/{deviceId}/rules/downtime` | parent | `{enabled, windows (≤ 28)}` → rules; replaces all windows; `end` before `start` runs past midnight |
| GET | `/devices/{deviceId}/usage?from&to` | parent or that device | `{state, timezone, from, to, lastUploadedAt, days: [{date, totalSeconds, apps}]}`; default last 7 local days, ≤ 31 days; days without a report are omitted |
| GET | `/me/push` | parent | `{available, registeredInstallations}` |
| PUT | `/me/push-tokens` | parent | `{token, platform: ANDROID\|IOS}` → 204; idempotent; rate-limited |
| POST | `/me/push-tokens/unregister` | parent | `{token}` → 204 |
| DELETE | `/devices/{deviceId}` | parent or that device | unlink + revoke credentials; idempotent |

Error codes added in milestone 3: `EMAIL_NOT_VERIFIED`, `VERIFICATION_CODE_INVALID`, `STEP_UP_REQUIRED`,
`MFA_CHALLENGE_INVALID`, `MFA_CODE_INVALID`, `MFA_ALREADY_ENABLED`, `MFA_NOT_ENABLED`, `MFA_SETUP_NOT_STARTED`.

Capability states: `AVAILABLE`, `PERMISSION_REQUIRED`, `UNSUPPORTED` (not built yet), `OFFLINE`,
`PAUSED_BY_CHILD`. Network types: `WIFI`, `CELLULAR`, `ETHERNET`, `NONE`, `OTHER`.
Added in milestone 4a: `CAPABILITY_NOT_SHARED` (409).

Presence (M4b): `online` = sharing and heard from within the device's window (3 min, or 45 min with background
reporting); `live` = heard from within 3 min. Clients show `live` as "Online" and an online-but-not-live
background device as "Checking in".

## Live updates (`/ws`)

JSON text frames. No credentials in the URL.

```text
→ {"type":"AUTH","accessToken":"<parent JWT>"}     first, within 10 s; send again before expiry to extend
← {"type":"AUTH_OK","expiresAt":"…"}               otherwise closed with 4401
→ {"type":"SUBSCRIBE","familyId":"…"}              guardian of that family only
← {"type":"SUBSCRIBED","familyId":"…"} | {"type":"ERROR","code":"NOT_FOUND"}
→ {"type":"PING"}  ← {"type":"PONG"}               every 30 s; idle sockets close after 2 min
← {"eventId","type","occurredAt","familyId","deviceId","payload"}
```

Event types: `DEVICE_ONLINE`, `DEVICE_OFFLINE` (`payload.lastSeenAt`), `BATTERY_UPDATED`
(`batteryPercent`, `charging`, `networkType`, `recordedAt`), `DEVICE_STATUS_CHANGED` (`reason`: `PAIRED`,
`CONFIRMED`, `UNLINKED` (`initiatedBy`: `PARENT` or `DEVICE`), `SHARING_PAUSED`, `SHARING_RESUMED`,
`BACKGROUND_REPORTING_ON`, `BACKGROUND_REPORTING_OFF`, `USAGE_ACCESS_GRANTED`, `USAGE_ACCESS_REVOKED`),
`USAGE_SUMMARY_UPDATED` (`payload.dates`), `RULES_UPDATED` (`payload.rule`), `SCREEN_TIME_LIMIT_REACHED`
(`payload.date`, `dailyLimitMinutes`, `usedSeconds`; also a push, once per device and local day). `DEVICE_OFFLINE` also carries `backgroundReporting`. Clients drop duplicate `eventId`s, re-read state
after every (re)connect, and reconnect with exponential backoff (1 s … 30 s, with jitter). Close codes: 4401
unauthenticated or token expired, 4400 malformed message.

## Pairing sequence

```text
Parent app            Backend                       Child app
    | POST pairing-requests |                            |
    |---------------------->| code (5 min, single use)   |
    |<----------------------|                            |
    |  show QR / code       |       POST pairing/preview |
    |                       |<---------------------------|
    |                       | family, child, capabilities|
    |                       |--------------------------->|  child reviews & accepts
    |                       |         POST devices/pair  |
    |                       |<---------------------------|
    |                       | deviceId, fsd_ credential  |
    |                       |--------------------------->|  status PENDING_CONFIRMATION
    | POST devices/{id}/confirm                          |
    |---------------------->| ACTIVE                     |  polls GET devices/{id}
```
