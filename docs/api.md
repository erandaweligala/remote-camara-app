# API (v1)

Base path `/api/v1`. Live OpenAPI: `/v3/api-docs`, Swagger UI: `/swagger-ui.html`.
Errors are RFC 9457 problem documents with a stable `code` field (and `fields` for validation errors).

## Authentication

| Caller | Header |
|---|---|
| Parent | `Authorization: Bearer <JWT access token>` |
| Child device | `Authorization: Bearer fsd_<device credential>` |

## Endpoints (milestone 1)

| Method | Path | Caller | Notes |
|---|---|---|---|
| POST | `/auth/register` | public | email, password (12–128), displayName → tokens |
| POST | `/auth/login` | public | rate-limited per email and IP |
| POST | `/auth/refresh` | public | rotates; replaying an old token revokes the chain |
| POST | `/auth/logout` | public | body: refreshToken; revokes that login |
| GET | `/me` | parent | |
| POST | `/families` | parent | creator becomes `PARENT` |
| GET | `/families` | parent | families where caller is a guardian |
| GET | `/families/{familyId}` | parent | includes members |
| POST | `/families/{familyId}/children` | parent | create child profile |
| GET | `/families/{familyId}/devices` | parent | excludes revoked |
| GET | `/families/{familyId}/audit-events?page&size` | parent | newest first, size ≤ 100 |
| POST | `/families/{familyId}/pairing-requests` | parent | `{childProfileId, capabilities?}` → code shown once |
| POST | `/pairing/preview` | public | `{pairingCode}` → family/child/capabilities; does not consume |
| POST | `/devices/pair` | public | `{pairingCode, platform, deviceName, deviceModel?, appVersion?}` → credential shown once |
| POST | `/devices/{deviceId}/confirm` | parent | `PENDING_CONFIRMATION` → `ACTIVE` |
| GET | `/devices/{deviceId}` | parent or that device | |
| DELETE | `/devices/{deviceId}` | parent or that device | unlink + revoke credentials; idempotent |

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
