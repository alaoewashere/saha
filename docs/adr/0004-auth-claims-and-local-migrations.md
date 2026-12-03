# ADR 0004: Portable schema with Supabase Auth claim adapter

Status: accepted technical implementation for Phase 1; it does not change approved business policy.

## Decision

Keep application tables, constraints, grants, functions, and row security in plain PostgreSQL migrations. The initial actor-context adapter reads Supabase Auth's transaction request JWT claims (`sub` and `aal`). The schema has no dependency on Supabase-only table types, Edge Functions, or service-role credentials.

## Consequences

- PostgreSQL can host the schema independently, but its trusted API/auth adapter must set equivalent transaction-local claims; clients must never set actor claims.
- Public discovery is limited to enabled markets/cities and published venues. Authenticated field ownership is resolved through `venue_memberships` and RLS.
- Super Admin authorization requires an active role plus AAL2. A single-use recovery code is accepted only for an existing Super Admin's authenticated session and exists only to re-enroll TOTP. It never satisfies database AAL2 checks or grants Admin route access; the new TOTP must be verified first.
- Cloud Auth settings, SMS provider setup, initial Super Admin provisioning, and migration application remain separate operational changes requiring approval.

## Alternatives considered

- Supabase-specific triggers/extensions across application schema: rejected to preserve PostgreSQL portability.
- Service-role authorization in application servers: rejected because it bypasses RLS and would broaden credential exposure.
