# Architecture

Modular monolith (Spring Boot 3.5, Java 21) per spec §3. Package per module under
`com.example.familysafety`; each module owns its entities, repositories, service, DTOs and controller.
Controllers hold no business logic and never expose JPA entities.

| Module | Milestone 1 contents |
|---|---|
| `common` | security (JWT + device-credential filter, `CurrentActor`), errors, crypto helpers, rate limiter, correlation IDs |
| `identity` | users, refresh tokens, register/login/refresh/logout |
| `family` | families, members (guardians, child profiles), `FamilyAccess` authorization |
| `pairing` | pairing requests: create, preview, redeem |
| `device` | devices, credentials, confirm, unlink, credential verification |
| `audit` | append-only audit events (written in the caller's transaction) |

Schema is owned by Flyway (`ddl-auto=validate`). PostgreSQL is the source of truth; Redis holds only
ephemeral rate-limit counters.
