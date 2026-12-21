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
| GET | `/devices/{deviceId}` | parent or that device | |
| DELETE | `/devices/{deviceId}` | parent or that device | unlink + revoke credentials; idempotent |

Error codes added in milestone 3: `EMAIL_NOT_VERIFIED`, `VERIFICATION_CODE_INVALID`, `STEP_UP_REQUIRED`,
`MFA_CHALLENGE_INVALID`, `MFA_CODE_INVALID`, `MFA_ALREADY_ENABLED`, `MFA_NOT_ENABLED`, `MFA_SETUP_NOT_STARTED`.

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
