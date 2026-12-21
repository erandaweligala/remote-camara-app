# Security notes (milestone 1)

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

## Not yet implemented (tracked in the plan)

Email verification, MFA/step-up auth, new-parent-access alerts, credential rotation, pending-device expiry,
encryption at rest configuration, admin access auditing.
