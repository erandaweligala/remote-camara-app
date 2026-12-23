# Security notes

- Passwords: BCrypt cost 12; login uses a dummy hash for unknown emails to equalise timing; identical error
  for wrong password and unknown email.
- Access tokens: HS256 JWT, 15 min, issuer-validated. `JWT_SECRET` (≥ 32 bytes) is required; the app refuses
  to start without it. Production must source it from a managed secret store.
- Refresh tokens, device credentials, pairing codes: high-entropy random values; only SHA-256 hashes stored;
  raw values returned exactly once.
- Refresh rotation with reuse detection (row-locked); logout revokes the chain.
- Pairing: 60-bit code, 5-minute TTL (max 15 configurable), atomic single-use consumption (tested under
  concurrency), parent confirmation required before a device is `ACTIVE`.
- Unlink revokes every credential for the device; the child device can unlink itself.
- Authorization: every family/device endpoint checks active guardian membership or device identity;
  cross-family access returns 404. Covered by `CrossFamilyAuthorizationIT`.
- Rate limits (Redis, fixed window, keys hold hashed subjects): login per email/IP, registration per IP,
  pairing create per parent, pairing preview/redeem per IP.
- Audit events for registration, family/child creation, pairing create/redeem/confirm, unlink. Metadata never
  contains codes, tokens or credentials (asserted in tests).
- Logs: correlation ID per request (`X-Correlation-Id`); ECS JSON logs under the `prod` profile; no tokens logged.
- `server.forward-headers-strategy=framework`: the edge proxy **must overwrite** `X-Forwarded-For`, otherwise
  clients can spoof their IP for rate limiting.

- Email verification (M3): 6-digit code, 15 min, 5 attempts, SHA-256 of user id + code stored; a new code
  retires older ones; sending is rate-limited. Pairing a device requires a verified email.
- MFA (M3): TOTP secrets encrypted with AES-256-GCM using `DATA_ENCRYPTION_KEY` (32 bytes, required; the app
  refuses to start without it). Replay of a used time step is rejected. Recovery codes are hashed, single use.
  MFA challenges are hashed, expire after 5 minutes and lock after 5 wrong codes.
- Step-up (M3): `auth_time` in the access token must be ≤ 5 minutes old for sensitive actions; refresh keeps
  the original `auth_time`/`amr` so it cannot be used to refresh the "recent sign-in" state.
- Audit events for email verification, MFA enabled/disabled, recovery codes regenerated/used, step-up.
  Codes, secrets and tokens never appear in audit metadata or logs.

- Device status (M4a): only the confirmed device itself can report, only for capabilities the child agreed to,
  and never while the child has paused sharing; the parent cannot override a pause. Pausing clears the
  parent-visible snapshot. Readings are range-checked and rate-limited per device.
- WebSocket (M4a): access token sent as the first message, never in the URL; 10 s auth deadline; closed at token
  expiry; guardian check per subscription (same 404-style answer for "not yours" and "does not exist"); events
  go only to sockets subscribed to that family; 8 KB message limit; a socket is bound to one parent.
  Payloads carry no names or precise data beyond battery/network.

- Background reporting (M4b): only on the child's explicit action, only while the phone can show the ongoing
  notification (Android's permission dialog is used, never bypassed); stops on pause, unlink, revoked credential
  or blocked notifications. The parent cannot turn it on.
- Push (M4b): FCM tokens encrypted at rest (`DATA_ENCRYPTION_KEY`), looked up by SHA-256 hash, never logged;
  removed on sign-out and when FCM reports them unregistered. Alert texts contain the device name only, no
  readings. The FCM service-account key is read from a file path (`FCM_CREDENTIALS_FILE`) and never committed;
  Firebase client settings come from build-time dart-defines, not from files in the repository.

- Screen-time rules (M5b): only guardians of the family change them (the phone may only read its own, 404 for
  others, 403 for writes); every change is audited (`RULES_UPDATED`); inputs are bounded; nothing is enforced on
  the phone and the child can turn reminders off, which the parent sees.
- App usage (M5a): readable only with Android Usage Access, which the child grants in system settings; only daily
  per-app totals are uploaded (no raw events, no in-app content); only the confirmed device can write, only for a
  consented and unpaused capability; inputs are bounded (7 days, 500 apps/day, ≤ 86 400 s per app, package-name
  pattern, cleaned labels) and rate-limited; guardians of the family read it (404 for others); 90-day retention.

## Not yet implemented (tracked in the plan)

New-parent-access alerts, credential rotation, pending-device expiry, `DATA_ENCRYPTION_KEY` rotation (values are
versioned `v1:` to allow it), database/disk encryption configuration, admin access auditing, mandatory MFA
(open question).
