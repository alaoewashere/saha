# SAHA Audited Identity Lifecycle Architecture & Security Design

- **Status:** Founder-approved architecture; local implementation recorded in `202611200001_audited_identity_lifecycle.sql`
- **Phase:** 1 — Identity & Security
- **Readiness:** Phase 1 remains **NOT READY**
- **Review date:** 2026-11-20

## 1. Executive summary

The current authorization predicate is designed to fail closed: Super Admin access requires an authenticated actor, an active Super Admin assignment, a live application/Auth session, AAL2, and a verified TOTP factor whose ID matches the private approved-factor registry and the current Auth session. API roles cannot directly modify that registry. These are source-level and previously reported isolated-PostgreSQL findings; hosted PostgREST authorization has not been proven.

The current identity lifecycle is incomplete for safe Super Admin retirement and synthetic-admin testing:

- `public.platform_roles.user_id` references `auth.users(id) ON DELETE RESTRICT`. Revoking a role leaves its row, so the Auth identity cannot be hard-deleted while that row remains.
- `audit_identity_change()` rejects unexpected role-row updates, but `audit_platform_role_change` is attached only to `INSERT OR UPDATE`; it does not audit or block `DELETE`.
- `app_private.super_admin_recovery_codes.user_id` has **no foreign key** to `auth.users`; hard deletion can leave orphaned recovery-code hashes.
- `app_private.super_admin_approved_factors` cascades on Auth-user deletion, but changes to that registry have no database audit trigger. A manual owner transaction must write corresponding audit events.
- `public.audit_events` has no FK from `actor_user_id` or textual `entity_id` to `auth.users`, so those references can survive deletion. The table has no immutability trigger against its owner; API roles lack mutation grants, but a database owner can still alter it.
- One partial unique index permits only one active Super Admin globally. A test that grants the synthetic user the only active role cannot use the normal production retirement rule and then delete that Auth user without a purpose-designed lifecycle.

**Founder decision:** Option B is approved. The local forward migration now adds private role history without an Auth-user FK, blocks direct role deletion, performs a single-admin successor handover transactionally, archives recovery-attempt metadata, and tracks the later Auth Admin deletion as a separate resumable stage. The migration remains unapplied to every hosted project. A disposable hosted test project remains a future test boundary only; project creation/deletion and hosted testing require separate approval.

At the time this architecture report was first drafted, no hosted request, local SQL execution, database test, migration, code change, or Supabase configuration change was performed. Subsequent local implementation status is recorded in the migration and runbook references above; hosted projects remain untouched by that work.

## 2. Evidence labels and scope

- **VERIFIED FROM SOURCE** — directly present in the repository files cited below.
- **PREVIOUSLY REPORTED** — an earlier read-only or test report in this project history; not rechecked in this design task.
- **INFERRED** — follows from the SQL definition under PostgreSQL semantics, but was not executed in this task.
- **NOT VERIFIED** — requires a hosted or privileged execution that this task forbids, or a fact not encoded in repository source.
- **RECOMMENDED** — proposed future behavior, not current implementation.

Relevant source files:

- `supabase/migrations/202611180001_phase1_identity_foundation.sql`
- `supabase/migrations/202611180002_restrict_rls_event_trigger_rpc.sql`
- `supabase/migrations/202611180003_pause_unverified_mfa_workflows.sql`
- `supabase/migrations/202611190001_super_admin_approved_factor_authorization.sql`
- `supabase/migrations/202611190002_expose_session_heartbeat_rpc.sql`
- `supabase/migrations/202611190005_resolve_authenticated_jwt_subject.sql`
- `supabase/tests/phase1_auth_fixture.sql` (a local fixture, not the hosted Auth schema definition)
- `supabase/tests/phase1_identity_security.sql`
- `supabase/tests/super_admin_factor_authorization.sql`
- `supabase/tests/hosted_jwt_subject_resolution.sql`
- `supabase/tests/README.md`
- `docs/PHASE_1_SECURITY_LIMITATIONS.md`
- `scripts/auth-poc/harness.mjs` and `scripts/auth-poc/README.md`

This is a repository-source review. It does not inspect project state, current CLI linkage, user records, database owners, deployed functions, or current Auth settings.

## 3. Current architecture

### 3.1 Authentication and Super Admin predicate

**VERIFIED FROM SOURCE:** migration `202611190005_resolve_authenticated_jwt_subject.sql` replaces `app_private.current_actor_id()` to use the verified JSON claim subject, require JWT role `authenticated`, reject malformed UUIDs, and reject a conflicting nonempty individual subject claim. It returns `NULL` on malformed or unexpected claims.

`app_private.current_session_is_active(expected_role)` in migration `202611180001` reads the request `session_id`, matches it to `app_private.session_activity` and `auth.sessions` for the same user, checks role equality and revocation, and applies the role limits: Super Admin 12-hour absolute / 15-minute idle, Venue Admin 24-hour absolute / 24-hour idle, and customer 30-day absolute / idle. Exceptions fail closed.

Migration `202611190001_super_admin_approved_factor_authorization.sql` replaces `app_private.is_super_admin()` to require:

1. Non-null authenticated actor.
2. AAL2.
3. Valid request `session_id`.
4. Active `public.platform_roles` Super Admin row.
5. Active role-specific session activity and matching current Auth session.
6. An active row in `app_private.super_admin_approved_factors` for that user.
7. `auth.sessions.factor_id` equal to that approved factor ID.
8. A matching `auth.mfa_factors` row owned by the same user, of type TOTP, with status `verified`.

Missing data, malformed context, schema drift, lookup failure, or permission error returns `false`. The factor lookup function is boolean-only, has a fixed `pg_catalog` search path, and is executable only by the dedicated `saha_factor_authorizer` function-owner role. The role is declared `NOLOGIN NOBYPASSRLS NOINHERIT`; it receives read access to the role and approval rows, but no direct Auth-table grants. `app_private.is_super_admin()` is transferred to that helper role. `public.platform_roles` and `public.audit_events` protected read policies use the factor-aware predicate.

`app_private.super_admin_approved_factors` permits one active factor per user and one active owner per factor. Its `user_id` references `auth.users(id) ON DELETE CASCADE`; `factor_id` is a UUID without an FK to the managed Auth factor table. A deleted or unverified factor therefore fails authorization through the lookup join, but the registry itself cannot enforce Auth factor existence with an FK.

### Ownership and privilege boundaries

**VERIFIED FROM SOURCE:** migrations do not explicitly assign ownership for most application tables/functions, so PostgreSQL assigns ownership to the migration executor. `app_private.is_super_admin()` is explicitly transferred to `saha_factor_authorizer`; `super_admin_factor_matches()` and `audit_identity_change()` are not explicitly transferred and therefore retain the migration executor as owner. `saha_factor_authorizer` has no login or RLS bypass and is stripped of schema CREATE and membership to the migration executor after the owner transfer.

The migrations revoke direct table privileges from `PUBLIC`, `anon`, `authenticated`, and `service_role`, then grant only scoped reads and selected functions. `authenticated` can SELECT `public.platform_roles`, `public.venue_memberships`, and `public.audit_events`, subject to RLS; it cannot grant or revoke roles. `is_super_admin()` is executable by authenticated because RLS calls it; the factor lookup function is not executable by API roles. Migration 003 revokes all public MFA/recovery wrappers from API roles. The `service_role` receives the SMS authorization function but no role-table or factor-registry DML grant in the identity migration; its RLS bypass property means privileged requests still must never be used as user-authorization evidence.

Exact hosted application-object owners and effective ACLs are **NOT VERIFIED in this task**. Prior development migration reports modeled the migration executor as a non-superuser `postgres` role. The local Auth fixture assigns managed Auth objects to `supabase_auth_admin`; that fixture is not evidence of the current hosted object owner.

### 3.2 RLS, RPCs, and application routes

**VERIFIED FROM SOURCE:** the admin layout verifies `auth.getUser()`, checks AAL2, and reads the current Super Admin assignment through the RLS-protected `platform_roles` table. The proxy checks session heartbeat and AAL2 for navigation; it is a user-experience gate, not the sole authorization boundary.

The public heartbeat wrapper accepts no identity inputs and is `SECURITY INVOKER`, with execution granted only to `authenticated`. It may initialize `session_activity`; it does not grant a Super Admin role or satisfy the factor-aware role predicate by itself.

Migration `202611180003_pause_unverified_mfa_workflows.sql` revokes API-role execution on the enrollment and recovery RPC wrappers. The four Next.js MFA/recovery routes also return 503 while `mfaEnrollmentAndRecoveryEnabled` is `false`. Their dormant implementation is not an available production enrollment or recovery workflow.

**VERIFIED FROM SOURCE:** `supabase/config.toml` exposes `public` and `graphql_public`, not `app_private`. `service_role` has RLS bypass semantics by role design, so a service-role request is not valid evidence for user-level access. The inspected Next.js and Flutter client sources use public configuration; this review found no service-role secret reference in those sources. No Super Admin business API or equivalent private Storage policy was found in the inspected Phase 1 implementation.

**NOT VERIFIED:** hosted project schema exposure, effective grants and ownership, direct Auth enrollment behavior, current Auth sessions/factors, and hosted RLS/PostgREST results.

### 3.3 Role assignment and bootstrap

**VERIFIED FROM SOURCE:** there is no application role-grant RPC. The only bootstrap function, `app_private.authorize_initial_super_admin_factor_enrollment(target_user_id)`, does not assign a role; it requires exactly one already-active Super Admin role, creates a short-lived enrollment grant, and writes a bootstrap audit event. Its execution is revoked from `PUBLIC`, `anon`, `authenticated`, and `service_role`.

Role insertion and revocation are performed through trusted database-owner operations in the existing test fixtures and documented operator procedure. `platform_roles` insertion triggers an audit event. A valid revocation update also triggers an audit event. No API role has role table write grants in the migration.

The partial unique index `platform_roles_single_active_admin` allows only one active `super_admin` row across the project. A second active grant is rejected even if it is a different user. **PREVIOUSLY REPORTED:** hosted Development had no SAHA role table before Phase 1 was applied; current active-role count is **NOT VERIFIED** and must be checked read-only before a future role test.

## 4. Dependency diagram

```mermaid
flowchart TD
  AU[auth.users — Supabase managed]
  AS[auth.sessions — Supabase managed]
  MF[auth.mfa_factors — Supabase managed]
  PR[public.platform_roles]
  VM[public.venue_memberships]
  PF[public.profiles]
  SA[app_private.session_activity]
  AF[app_private.super_admin_approved_factors]
  EG[app_private.super_admin_factor_enrollment_grants]
  RA[app_private.super_admin_recovery_attempts]
  RC[app_private.super_admin_recovery_codes]
  AE[public.audit_events]
  V[public.venues]
  C[public.cities]
  M[public.markets]

  AU -->|CASCADE| PF
  AU -->|RESTRICT| PR
  AU -->|RESTRICT| VM
  AU -->|CASCADE| SA
  AU -->|CASCADE| AF
  AU -->|CASCADE| EG
  AU -->|CASCADE| RA
  AU -.->|no FK; orphan risk| RC
  AU -.->|actor_user_id has no FK| AE
  AS -.->|Auth internal; source migration does not define FK| AU
  MF -.->|Auth internal; source migration does not define FK| AU
  AS -.->|factor_id association read by helper; no app FK| MF
  AF -.->|factor_id UUID, no FK| MF
  VM -->|RESTRICT| V
  VM -->|RESTRICT| AU
  AE -->|RESTRICT when venue_id is set| V
  V -->|RESTRICT| M
  V -->|RESTRICT composite| C
  C -->|RESTRICT| M
```

The auth.sessions and auth.mfa_factors nodes are provider-managed. Dashed edges indicate lookup assumptions or fixture-only semantics, not an FK established by a SAHA migration.

## 5. Foreign-key inventory and lifecycle effects

All application-schema relationships below are **VERIFIED FROM SOURCE** in migrations 001 and 190001. The fixture’s Auth relationships are listed separately and are **NOT VERIFIED** for hosted Supabase.

No declared foreign key references `public.platform_roles` in the inspected migrations. The role row blocks Auth-user deletion through its own FK; it is not a parent row with child-table references in this schema.

| Source column                                                  | Referenced column               | Delete behavior | Lifecycle effect and audit note                                                                                                               |
| -------------------------------------------------------------- | ------------------------------- | --------------- | --------------------------------------------------------------------------------------------------------------------------------------------- |
| `public.cities.market_id`                                      | `public.markets.id`             | `RESTRICT`      | A market cannot be removed while cities reference it. Not an Auth identity edge.                                                              |
| `public.profiles.user_id`                                      | `auth.users.id`                 | `CASCADE`       | Profile row is removed on Auth hard deletion. `profiles.deleted_at` is not wired to disable Auth sessions.                                    |
| `public.venues.market_id`                                      | `public.markets.id`             | `RESTRICT`      | Market retention protects venue market configuration.                                                                                         |
| `public.venues.(city_id, market_id)`                           | `public.cities.(id, market_id)` | `RESTRICT`      | Prevents deleting/reassigning city identity under a venue.                                                                                    |
| `public.platform_roles.user_id`                                | `auth.users.id`                 | `RESTRICT`      | Any row, including a revoked row, blocks Auth-user deletion. This is the synthetic-admin cleanup blocker.                                     |
| `public.venue_memberships.user_id`                             | `auth.users.id`                 | `RESTRICT`      | Any historical membership row blocks Auth-user deletion, even after membership revocation.                                                    |
| `public.venue_memberships.venue_id`                            | `public.venues.id`              | `RESTRICT`      | Membership history blocks field deletion.                                                                                                     |
| `public.audit_events.venue_id`                                 | `public.venues.id`              | `RESTRICT`      | Venue-scoped audit history blocks venue deletion.                                                                                             |
| `app_private.super_admin_recovery_attempts.user_id`            | `auth.users.id`                 | `CASCADE`       | Failed-attempt monitoring rows are removed with the user. Retention must be considered before hard deletion.                                  |
| `app_private.super_admin_factor_enrollment_grants.user_id`     | `auth.users.id`                 | `CASCADE`       | Pending enrollment grants are removed with the user.                                                                                          |
| `app_private.session_activity.user_id`                         | `auth.users.id`                 | `CASCADE`       | Application session activity is removed with the user. Auth-session deletion behavior is provider-managed.                                    |
| `app_private.super_admin_approved_factors.user_id`             | `auth.users.id`                 | `CASCADE`       | Approval registry rows disappear on Auth hard deletion; no registry trigger preserves a separate approval/revocation event.                   |
| `app_private.super_admin_recovery_codes.user_id`               | **No FK**                       | None            | Recovery hashes can remain orphaned after Auth deletion. No plaintext codes are stored, but lifecycle cleanup is incomplete.                  |
| `public.audit_events.actor_user_id`                            | **No FK**                       | None            | Actor UUID survives Auth deletion. This preserves attribution but is pseudonymous personal data and requires retention rules.                 |
| `public.audit_events.entity_id`                                | **Text; no FK**                 | None            | Subject IDs in role/audit events survive deletion.                                                                                            |
| `platform_roles.granted_by`, `platform_roles.revoked_by`       | **No FK**                       | None            | Actor UUIDs are not referentially validated.                                                                                                  |
| `venue_memberships.granted_by`, `venue_memberships.revoked_by` | **No FK**                       | None            | Actor UUIDs are not referentially validated.                                                                                                  |
| `super_admin_approved_factors.factor_id`                       | **No FK**                       | None            | The helper checks live Auth ownership/type/status each time and fails closed; stale rows may remain until explicitly revoked or user cascade. |
| `super_admin_approved_factors.approved_by` / `revoked_by`      | **Text; no FK**                 | None            | Operator attribution is asserted text, not a database identity.                                                                               |

### Provider-managed relationships

`supabase/tests/phase1_auth_fixture.sql` models `auth.sessions.user_id → auth.users.id ON DELETE CASCADE` and `auth.mfa_factors.user_id → auth.users.id ON DELETE CASCADE`. Those are fixture definitions, not SAHA migrations. The exact hosted Auth constraints, factor deletion behavior, and Auth Admin deletion effects were not inspected in this task. Supabase’s documented Auth Admin hard-delete behavior says user deletion cascades to Auth sessions and invalidates refresh tokens; already-issued access JWTs remain stateless until expiry unless each sensitive request checks the session. The documentation does not establish the exact SAHA project’s managed-factor FK behavior.

## 6. Audit system findings

| Event / property            | Current behavior                                                                                                                                                                                               | Assessment                                                                                                                                                                             |
| --------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Role creation               | `audit_identity_change()` logs `platform_role.granted` after INSERT with entity/user, reason, actor role, operation ID, and after-state.                                                                       | **VERIFIED FROM SOURCE**; actor UUID may be null for trusted SQL sessions without request claims.                                                                                      |
| Role revocation             | Trigger accepts an UPDATE only when the row was active, becomes revoked, and grant-defining fields are unchanged. It logs `platform_role.revoked`. Other updates raise.                                        | **VERIFIED FROM SOURCE**.                                                                                                                                                              |
| Role deletion               | Trigger is declared `AFTER INSERT OR UPDATE`, not DELETE. The function contains a branch that would reject unsupported changes if invoked, but it is not invoked for DELETE.                                   | **VERIFIED FROM SOURCE**: direct owner DELETE is not blocked or automatically audited by this trigger. API roles have no DELETE grant; a database owner can bypass application grants. |
| Auth-user deletion          | `sync_auth_user_profile` is `AFTER INSERT OR UPDATE OF ...` and has no DELETE branch/trigger. No user-deletion event is written by the SAHA migration.                                                         | **VERIFIED FROM SOURCE**. Supabase dashboard/platform audit records are outside this repository and **NOT VERIFIED**.                                                                  |
| Factor approval/revocation  | Registry has constraints and API-role access is revoked, but no trigger writes `audit_events` on registry INSERT/UPDATE. The documented operator procedure must insert an audit event in the same transaction. | **VERIFIED FROM SOURCE**; actual hosted procedure execution **NOT VERIFIED**.                                                                                                          |
| Auth factor enroll/unenroll | No SAHA trigger on managed Auth factors. A dormant app completion RPC writes a generic `super_admin.mfa_factor.replaced` event, but current route/RPC gates are disabled.                                      | Current lifecycle audit is incomplete; exact Auth provider logs **NOT VERIFIED**.                                                                                                      |
| `audit_events` immutability | API roles lack insert/update/delete grants and RLS exposes reads only to Super Admin. No table trigger makes the event table immutable to its owner.                                                           | Client mutation blocked by source grants; owner tampering cannot be fully prevented by same-database controls.                                                                         |
| Audit survival              | `actor_user_id` and `entity_id` are not FKs. Audit rows can survive Auth deletion. `venue_id` is `ON DELETE RESTRICT`.                                                                                         | **VERIFIED FROM SOURCE**. This preserves identifiers but may retain personal data.                                                                                                     |
| `SECURITY DEFINER` safety   | Source functions generally set fixed `search_path`; migration 190001 uses a no-login helper owner and tight grants. API role execute grants are revoked from factor lookup and disabled MFA wrappers.          | **VERIFIED FROM SOURCE**. The database owner and Supabase platform owner remain privileged and can alter functions, grants, or rows.                                                   |
| Role row append-only gap    | The trigger function rejects an unsupported role UPDATE; no DELETE trigger is attached. `platform_roles.user_id ON DELETE RESTRICT` preserves role rows while the Auth identity exists.                        | **VERIFIED FROM SOURCE**; this is the direct cause of the cleanup conflict.                                                                                                            |

No same-database trigger can make data tamper-proof against a sufficiently privileged database owner. Meaningful accountability therefore needs least-privilege operational access, independent platform audit logs/change approvals, and export/retention controls outside the database owner’s write boundary.

## 7. Identity lifecycle alternatives

| Option                                                          | Security and audit                                                                                                                                                                                                                          | Cleanup / test value                                                                                                                                | Complexity / cost                                                                                                                                           | Assessment                                                                                                                                                                              |
| --------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **A — Audited role deletion**                                   | A narrow owner-only lifecycle function records revoke/retire events and removes one exact role row. If relying only on `audit_events`, event immutability and deletion-history semantics remain weaker.                                     | Can unblock hard deletion if function, role checks, approval revocation, and FK ordering are correct. A generic DELETE is unsafe.                   | Lowest schema change; moderate function and recovery logic.                                                                                                 | Acceptable as a short-term path only if it writes durable history before deletion, enforces last-admin protection, and has no API grant. Less clear than separating state from history. |
| **B — Separate current assignments and immutable role history** | `platform_roles` stores current assignments; a separate append-only role-history record preserves grant/revoke/transfer/retirement events using subject UUIDs without an Auth FK. History writes and state changes are one SQL transaction. | Current assignment can be removed after audited revocation, allowing Auth deletion when no other RESTRICT references remain. Role history survives. | Moderate forward-only migration and query updates; no ongoing vendor cost.                                                                                  | **Recommended production architecture.** Clear state/history semantics and better account-retirement auditability.                                                                      |
| **C — Soft deletion / tombstone**                               | Retains Auth or application identity data; `profiles.deleted_at` alone does not block Auth sign-in/refresh or remove role/FK rows. Supabase Admin soft deletion is distinct from hard deletion.                                             | Does not meet “no synthetic identity remains.” May retain enough row state to continue blocking hard deletion.                                      | Low initial change; ongoing retention and authentication-denial complexity.                                                                                 | Use only where legal/audit retention requires it. Never call it complete deletion or test cleanup.                                                                                      |
| **D — Disposable Supabase test project**                        | Strong isolation from Production and durable Development data if credentials, data, and project references are strictly separated. Tests the real Supabase Auth/PostgREST stack.                                                            | Retire the entire ephemeral project after the test, avoiding partial synthetic-user cleanup in the persistent project.                              | Extra project setup, migrations/configuration, operator steps, and possible plan/compute costs. Exact cost depends on current plan and is **NOT VERIFIED**. | Recommended for hosted privileged MFA tests, alongside—not instead of—the production lifecycle fix.                                                                                     |
| **E — Hybrid: B for production, D for hosted lifecycle tests**  | Separates role state/history for real operations and confines destructive tests to a disposable project.                                                                                                                                    | Gives a clean teardown boundary without bypassing audit policy.                                                                                     | More setup than A, but no external IdP or microservice.                                                                                                     | **Recommended overall.** Best balance of lifecycle safety, history, and safe hosted testing.                                                                                            |

## 8. Recommended production architecture

1. **Separate current role state from role history.** Keep `public.platform_roles` as the current assignment table; retain the existing table name for compatibility. Add a private or tightly protected `public.platform_role_history` (schema choice requires project conventions) with append-only grant, revoke, transfer, and retirement events. Store target subject UUID as a value without an FK so history survives Auth deletion. Do not add Support Admin, Finance Admin, or Market Manager roles to the MVP.
2. **Keep current-assignment deletion guarded.** Prefer `ON DELETE RESTRICT` on `platform_roles.user_id`: it prevents raw Auth deletion while an assignment still exists. A trusted lifecycle transaction first writes history, revokes factor approval, revokes app sessions, and removes the current assignment. Only then may a separately controlled Auth Admin operation delete the user. Do not change the FK to unconditional cascade.
3. **Preserve the one-active-admin rule.** Keep the partial unique index (or an equivalent single-row constraint). Production retirement of the active Super Admin requires an authorized successor and atomic handover. Lock a singleton role-lifecycle key and the current assignment; revoke/archive the old assignment and insert the successor in one transaction. If no successor is authorized, block retirement/deletion of the last active Super Admin. A disposable hosted test project can be destroyed after testing; do not add a production bypass for tests.
4. **Treat revocation and identity deletion as separate operations.** Revocation immediately denies app authorization: revoke the factor approval, revoke `session_activity`, and remove the current role assignment in one transaction. The Auth identity may remain for non-admin use or legal retention. Hard deletion is a separate, explicit Auth lifecycle step after dependency checks.
5. **Protect the approval registry.** In the same role lifecycle transaction, write a role-history event and `audit_events` row. Factor approval/revocation must be included in the same audit transaction. The operator identity must be derived from an approved operator workflow; do not trust a client-supplied actor or factor ID. Current source lacks automatic factor-registry audit triggers.
6. **Do not let clients invoke lifecycle functions.** Any future `SECURITY DEFINER` functions need fixed `search_path`, fully qualified relations, no dynamic caller-controlled SQL, strict exact-user/run-marker checks, row/advisory locks, narrow output, explicit `REVOKE` from `PUBLIC`, `anon`, `authenticated`, and `service_role`, and no PostgREST exposure. Prefer a dedicated `NOLOGIN NOBYPASSRLS` owner role. The trusted operator should use a named, MFA-protected Dashboard account and an independently approved change record; never use a service-role request as operator identity.
7. **Make operator attribution honest.** Supabase SQL Editor may execute under a shared database role. The repository does not prove that it provides a human principal to SQL. Until a named, independently verifiable principal is available, record an external change/ticket reference and reconcile it with the platform’s organization audit log. Do not represent a free-form `approved_by` string as cryptographic attribution.
8. **Handle Auth deletion as a saga, not a cross-system transaction.** A database transaction can atomically write history, revoke approval, revoke app sessions, remove the current role row, and create an idempotent lifecycle-operation record. Auth Admin session/factor/user operations happen outside that transaction. Store a durable operation ID and stage; retries must validate the exact identity and resume only the incomplete stage. A failure after role revocation leaves the account nonprivileged. A failure after Auth deletion cannot be rolled back by restoring database rows.
9. **Prevent concurrent grant/retirement races.** Serialize role changes with a transaction advisory lock and `SELECT ... FOR UPDATE` on the lifecycle control/current assignment row; retain the unique active-role index as the final constraint. Write history and state changes in the same transaction. On any SQL error, roll back all SQL-side effects.
10. **Handle Auth sessions and factors conservatively.** Revoke the SAHA application session records before any provider call. Use supported user-scoped MFA unenrollment where possible, then supported Auth Admin deletion for hard deletion. Do not directly delete from managed `auth.sessions` or `auth.mfa_factors`. Verify session/factor removal in the target environment. Existing access JWTs are stateless and may remain usable until expiry unless every privileged path validates current session state.
11. **Repair recovery-code referential lifecycle.** Add a user FK or a deliberate archival/retention design for `app_private.super_admin_recovery_codes`; the current table has no FK and can leave orphaned hashes. The legal retention decision must determine whether to cascade-delete or retain only non-reversible audit evidence.
12. **Data minimization and legal retention.** Keep role history limited to subject UUID, role, event, reason, actor/change reference, operation ID, timestamp, and required evidence reference. Do not copy email, phone, TOTP material, passwords, or full Auth records. Confirm retention and erasure rules with counsel; the current repository does not establish jurisdiction-specific retention obligations.
13. **Future role expansion.** Keep the MVP’s single `super_admin` role. Design history with a constrained role key that can be extended by a later approved migration. Do not add future roles now. When approved, decide whether ownership/market scope belongs in a separate assignment scope table and update RLS accordingly.

### Last-active-admin behavior

The normal production lifecycle must reject retiring/deleting the last active Super Admin. To change the sole active identity, use a single controlled handover transaction: verify the successor identity and verified factor out of band; acquire the lifecycle lock; record the outgoing revocation and incoming grant; update factor approvals; invalidate outgoing app sessions; and commit. The existing partial unique index requires transaction ordering that never leaves two active rows; the transaction hides its intermediate state from other transactions. If there is no valid successor, stop and use a separately governed recovery process. Do not silently remove the last admin.

## 9. Proposed forward-only migration strategy (design only)

No migration file was created. If approved, use new forward-only migrations in this order:

1. **Preflight and inventory.** Assert PostgreSQL/Auth schema prerequisites; count active Super Admin roles; detect revoked/current-role rows, duplicate or stale factor approvals, orphan recovery hashes, role/audit event mismatches, and all `auth.users` dependencies. Abort on unexplained data. Do not repair automatically.
2. **Create durable history and operation records.** Add a role-history table with no FK to `auth.users`; operation IDs unique for idempotency; constrained event type; actor/change reference; reason; before/after role state; timestamp. Add an identity-lifecycle operation table whose target user UUID also has no Auth FK so interrupted/deleted identities remain traceable. Revoke API mutation grants and add append-only guards for non-owner roles.
3. **Backfill.** Copy every extant `platform_roles` grant and revocation into history, and reconcile with existing `audit_events`. Do not infer a missing deletion event. Report any gaps for founder review and require an explicit migration gate before proceeding.
4. **Update role semantics.** Make `platform_roles` the current-assignment set. Update `app_private.is_super_admin()`, role queries, RLS policies, and relevant Next.js calls to consult only current rows. Preserve the one-active-admin unique constraint. Keep a restrictive Auth FK until the trusted operation removes the current row.
5. **Add narrowly scoped lifecycle operations.** Add separate grant/handover and revoke/retire operations, with transaction advisory locking, row locks, exact identities, reason/change reference, explicit audit/history writes, and fail-closed checks. Revoke execution from all API roles and do not expose them through PostgREST. Grant execution only to a trusted owner/operator context that can be independently audited. Do not accept a caller-selected factor ID as approval proof; validate the current Auth session/factor relationship internally.
6. **Audit protection.** Attach the intended DELETE protection/audit behavior or make `platform_roles` current-only and require lifecycle operations for deletion. Add explicit audit rows for approved-factor revocation and Auth-identity retirement request/completion. Add owner-boundary operational logging; database triggers cannot stop the owner itself.
7. **Recovery-code FK.** Decide legal retention first. Then either add `user_id REFERENCES auth.users(id) ON DELETE CASCADE` or move hashed-code history into a retention-controlled archive. Ensure no plaintext recovery values are persisted.
8. **Data migration constraints.** Preserve all old role rows in history before removing current rows. Maintain role lookup compatibility until app code has migrated. Do not edit migrations 001–005. Deploy code and schema in backward-compatible order, then remove obsolete revoked columns only in a later approved migration.

### Transaction and rollback properties

Role state, role-history events, factor-approval changes, `session_activity` revocation, and lifecycle-operation stage changes should be one SQL transaction. Any constraint, audit, or authorization failure rolls all of those SQL changes back. Supabase Auth API calls cannot participate in that SQL transaction. Use a resumable operation state machine; never claim distributed atomicity.

Before Auth hard deletion, the SQL changes can be rolled back if the transaction has not committed. After Auth deletion, identity credentials and possibly provider-side factor material cannot be restored; rollback means creating a new Auth identity and re-provisioning TOTP through the approved enrollment process, not restoring the deleted principal. Audit/history records should remain. Reverting a migration cannot restore deleted Auth identities, factors, sessions, or personally identifying data.

### RLS and privileges

RLS continues to use the same approved-factor-aware helper. API roles can read only the current role row when authorized; they cannot write role history, lifecycle operations, or approval registry. No lifecycle or cleanup function should be callable by browser/mobile clients or `service_role`. Storage and future APIs must consume the same server-side authorization predicate and require separate end-to-end tests.

## 10. Synthetic Super Admin cleanup design

### Current state

**BLOCKED:** there is no complete cleanup that both deletes the synthetic Auth identity and preserves the current role/audit rules. Retaining a revoked role row blocks Auth deletion. Deleting the role row directly would bypass the attached role audit trigger. The recovery-code table may also retain an orphan hash. Do not run the prior proposed test against the persistent Development project until a lifecycle design is approved and implemented.

### Recommended hosted-test boundary

Use a disposable Supabase project configured from reviewed migrations and synthetic data only. It must have a separate project reference, URL, keys, CLI link, and allowlist. Never copy production users, credentials, or data. After the supervised test, verify the test’s revocations and data cleanup, then retire the entire disposable project through separately approved project-owner actions. This project is a test-containment measure, not a production lifecycle solution.

### Normal successful test cleanup (future design; not executed)

1. Confirm target project identity and test run ID locally; confirm exact synthetic Auth `user_id`, server-controlled app-metadata marker, run ID, and the factor/session IDs captured during that run. Never select by email resemblance alone.
2. In a trusted owner transaction, lock the lifecycle operation and role row; verify that this exact identity is marked synthetic, the role is the expected test assignment, the approved factor belongs to this user and is currently verified TOTP, and the current Auth session’s factor association matches. Record a retirement operation.
3. Revoke the factor approval and write its audit/history event. Revoke `session_activity` for the test user. Revoke the role and record the role-history event. In a disposable test environment, permit no surviving active Super Admin only as part of the separately approved project teardown; the normal production lifecycle function must not permit last-admin retirement.
4. Commit. If any SQL check fails, roll back all SQL changes and stop.
5. Through supported user-scoped Auth APIs, sign out globally and unenroll only factors whose IDs are recorded for this run. Do not call direct Auth table DML.
6. Through the server-only Admin API, delete only the exact recorded synthetic Auth identity after re-reading and verifying its immutable marker. Do not use `shouldSoftDelete` when the test requires hard deletion.
7. Verify through read-only SQL: no matching `auth.sessions`, `auth.mfa_factors`, `session_activity`, approval registry, enrollment grants, recovery attempts/codes, current role assignments, or run operation stage remains, except intentionally retained audit/history rows keyed by the synthetic subject and run. Verify the expected retained history and its reference.
8. Independently verify Auth Admin lookup returns not found. Clear local recovery state only after both provider and database checks succeed.

### Emergency recovery after interruption

- Keep the local state file with only project ref, run ID, user ID, factor/session IDs, operation ID, and completed checkpoints; no passwords, JWTs, OTP values, or TOTP seeds.
- Revalidate project binding and markers before every retry. Never broaden a cleanup query to all users or all roles.
- If the SQL transaction never committed, repeat the exact role/factor inspection; do not assume it partially committed.
- If SQL revocation committed but Auth cleanup failed, the user remains nonprivileged; resume only the exact recorded Auth step.
- If Auth deletion succeeded but final SQL confirmation failed, preserve state and audit/history. Do not recreate or delete other identities to make checks pass.
- If ownership, marker, factor, or stage is ambiguous, stop and escalate to the founder. Never force-clear state.
- Repeated calls must be idempotent by operation ID and exact target. A completed deletion returns the prior completed result without touching other records.

### Atomicity boundary

SQL role/factor/session state and audit writes can be transactional. Auth API unenrollment, global sign-out, and user deletion are separate operations. Use a durable state machine and explicit checkpoints; there is no single transaction spanning Postgres and Supabase Auth HTTP APIs.

## 11. Threat model

Severity uses Critical / High / Medium / Low. “Existing” describes source protections, not a hosted result.

| Threat                                           | Existing protection                                                                                          | Gap                                                                                                  | Recommended mitigation                                                                                                      | Verification                                                                                                | Severity |
| ------------------------------------------------ | ------------------------------------------------------------------------------------------------------------ | ---------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------- | -------- |
| Unauthorized role deletion                       | API roles lack DML grants; role audit function rejects unsupported changes if triggered.                     | No DELETE trigger is attached; owner deletion can bypass audit.                                      | Current-only assignments plus role-history transaction; no general DELETE API.                                              | Direct role mutation denied to API roles; owner operation writes history atomically; negative delete tests. | High     |
| Audit-log bypass                                 | Role grant/revoke trigger; API roles cannot mutate `audit_events`.                                           | Owner can alter logs; role DELETE is not triggered; factor registry changes need manual audit.       | Explicit lifecycle functions, append-only guards for non-owner roles, external change log, audit factor/identity lifecycle. | Attempt API mutations; verify role/factor events and owner audit evidence.                                  | High     |
| Privilege escalation during cleanup              | Factor-aware predicate, private registry, narrow helper.                                                     | Unsafe cleanup SQL or service-role calls could bypass RLS.                                           | DB-owner-only operation; user-scoped JWT for RLS evidence; never use service role to prove authorization.                   | Direct PostgREST with synthetic JWT; API-role privilege tests.                                              | High     |
| Deleting active Super Admin                      | Unique active-role index; role checks.                                                                       | No lifecycle operation enforcing successor handover.                                                 | Require atomic successor handover; block last-admin removal.                                                                | Concurrent swap/retire tests and no-successor denial.                                                       | Critical |
| Deleting last active Super Admin                 | Partial unique index limits count to one.                                                                    | Unique index does not prohibit count becoming zero.                                                  | Lifecycle operation requires successor for production retirement.                                                           | Last-role retirement returns denial, with no partial writes.                                                | Critical |
| Self-approval of role changes                    | API roles cannot write role table; approval registry has no client write grants.                             | Trusted SQL actor is not cryptographically identified in app audit; owner can self-authorize.        | Two-person approval/change reference; no client route; named operator access and platform audit.                            | Verify operator identity and ticket evidence; negative self-approval API tests.                             | High     |
| Self-deletion to conceal activity                | Role and audit identifiers are mostly not FK-linked; role FK restricts user delete.                          | Auth deletion is not SAHA-audited; audit table owner can mutate.                                     | Require retirement transaction and retained subject-keyed history before Auth API delete.                                   | Verify history survives deletion and external deletion log correlates.                                      | High     |
| Forged lifecycle events                          | Database constraints require reasons and fields.                                                             | Free-form `approved_by`, actor IDs, and request context can be forged by a DB owner.                 | Record external signed/controlled change reference; derive app actors from verified claims only.                            | Compare database event against independent provider audit trail.                                            | Medium   |
| Audit-history loss through FK cascades           | `audit_events` actor/entity identifiers have no Auth FK.                                                     | Role history is not separate/immutable; approval registry cascades; recovery attempt data cascades.  | Durable role history with no subject FK; retention policy for audit and attempts.                                           | Delete synthetic identity and assert history remains.                                                       | High     |
| Orphaned private registry/recovery records       | Factor helper fails closed if Auth factor absent; user-scoped factor registry FK cascades.                   | Recovery-code table lacks user FK; factor ID lacks FK; registry removal is not audited.              | Add recovery-code FK or archival policy; explicit approval events; orphan audit query.                                      | Delete fixture user locally after approved lifecycle and assert intended cascade/archive.                   | Medium   |
| Reuse of revoked TOTP factor                     | Active registry partial unique constraints; matching helper requires verified factor and session factor ID.  | Factor ID row may be stale or Auth semantics may change; no direct hosted enrollment control proven. | Recheck current factor ownership/status/session for each protected request; never reapprove automatically.                  | Hosted unapproved/revoked factor PostgREST tests.                                                           | High     |
| Session persistence after role revocation        | `current_session_is_active` checks role activity, Auth session, revocation and limits; helper rechecks role. | Untracked endpoints or Storage policies may omit the predicate; JWT remains valid until expiry.      | Apply same predicate to all sensitive boundaries; revoke app activity and provider sessions as needed.                      | Stale token test across PostgREST, APIs, Storage.                                                           | High     |
| Concurrent role assignment/deletion              | Unique active-role index prevents two active role rows.                                                      | No explicit lifecycle lock or saga coordination.                                                     | Advisory transaction lock, row locks, operation idempotency, unique index.                                                  | Parallel grant/retire and duplicate operation tests.                                                        | High     |
| Interrupted cleanup                              | Existing PoC harness has run markers and retained local recovery state for non-admin identities.             | No admin lifecycle saga or safe cleanup for retained role history.                                   | Durable lifecycle-operation stage and idempotent checkpoints.                                                               | Inject failure after every SQL/Auth boundary; recover exact run.                                            | High     |
| Service-role misuse                              | Client source uses public keys; table grants are revoked; role predicate checks JWT/session.                 | `service_role` bypasses RLS if used for protected reads; server secret is powerful.                  | Server-only Admin operations; user JWT for RLS checks; no service key in clients or logs.                                   | Static secret scan and request-header/client tests.                                                         | High     |
| Accidental Production execution                  | Existing PoC harness hard-denies known Production ref and allowlists Development.                            | Local CLI/env configuration may change; this design task did not inspect it.                         | Independent project-ref+URL validation in every operation; ephemeral target; no CLI fallback.                               | Negative tests before network and runtime target preflight.                                                 | Critical |
| Private identity exposure                        | No test data copied; role/audit primarily hold UUIDs and reasons.                                            | UUIDs, phone/profile, audit evidence, and deleted-user references may be personal data.              | Data minimization, no credentials/TOTP in state, documented retention and access controls.                                  | Log/storage scans and retention review.                                                                     | Medium   |
| Synthetic test identity becomes persistent admin | Role index constrains count; PoC markers available in `app_metadata`.                                        | Cleanup can fail on FK; persistent Dev may retain role row/user.                                     | Run privileged tests in disposable project; marker-scoped saga and project retirement.                                      | Final account/session/factor/role absence and project teardown verification.                                | Critical |
| Auth deletion leaves live access JWT             | App checks current session on sensitive paths; Supabase JWTs are stateless.                                  | Other paths may accept a still-valid JWT until expiry.                                               | Check `session_id` in every sensitive DB/API/Storage boundary and keep token TTL bounded.                                   | Reuse captured stale token against each boundary after deletion/revocation.                                 | High     |
| Legal retention conflict                         | Profile includes `deleted_at`; auth deletion can cascade profile.                                            | No market-specific policy or legal hold implementation is specified here.                            | Counsel-approved retention/erasure matrix before customer/owner deletion features.                                          | Legal signoff plus data-inventory deletion tests.                                                           | High     |

## 12. Local test plan (future; not run in this task)

Run only against a newly created isolated PostgreSQL 17 database with the Auth fixture. Existing prior reports say the migration suites passed; this document task did not rerun them.

1. Verify current-role and history foreign keys, unique active-admin index, role audit trigger event coverage, history append-only permissions, and exact owner grants.
2. Grant, revoke, transfer, retire, and repeat the same operation ID; require single history event per operation and correct current-role state.
3. Attempt direct `INSERT`, `UPDATE`, `DELETE`, and `TRUNCATE` as `anon`, `authenticated`, and `service_role`; require privilege denial.
4. Attempt retirement of an active role without successor; require rollback and unchanged row/history.
5. Attempt deletion of the last active admin and concurrent handovers; require prevention or exactly one committed successor.
6. Inject SQL failures at each step; verify role, approval, activity, history, and operation state are all rolled back together.
7. Verify factor approval revoke makes `is_super_admin()` false; verify factor mismatch, deleted factor, stale JWT, revoked activity, absent Auth session, and missing user all fail closed.
8. Verify the `super_admin_approved_factors` user cascade or archival behavior and resolve orphaned `super_admin_recovery_codes`.
9. Verify hard Auth-user deletion is blocked while current assignment/membership rows remain and succeeds only after authorized lifecycle transitions.
10. Verify role-history and audit events survive hard identity deletion and are immutable to API roles; explicitly document owner-level mutation limits.
11. Simulate saga interruption after SQL commit, after session revocation, after factor unenrollment, after Auth deletion, and before final verification; retry must be idempotent and exact-identity scoped.
12. Confirm RLS queries still return DENY/ALLOW/DENY for unapproved/approved/revoked factors when executed with the `authenticated` role, not a privileged role.

## 13. Hosted Development test plan (future; requires separate approval)

This plan is not permission to execute. Use only a disposable Development/test project for the complete create-role-delete flow. Do not use Production or a service-role request as RLS evidence.

### Read-only preflight

- Verify project ref and URL match the explicit disposable-project allowlist; explicitly reject `bifarfiannbergjsgkzz` and every unexpected ref.
- Verify required migrations and lifecycle objects through read-only schema/migration metadata checks.
- Verify current active Super Admin count and stop if there is an unrecognized role.
- Verify current TOTP enrollment configuration without changing it; if disabled or unknown, stop.
- Verify no prior test run state or synthetic artifacts; inspect no unrelated user rows.
- Verify the API client will use the publishable key plus the synthetic user’s JWT.

### Supervised identity/authorization checks

1. Create one uniquely marked synthetic Auth user with no application role and no copied real-user data.
2. Enroll and verify one synthetic TOTP factor through supported user-scoped Auth APIs only if existing Development configuration permits it. Keep password, TOTP seed, OTP, and JWT only in memory; reveal setup data only after explicit operator consent.
3. Record the current JWT session ID and verify `auth.sessions.factor_id`, user/factor ownership, type, and verified status using trusted read-only SQL. Treat the Auth schema as an internal dependency.
4. Through a user-scoped PostgREST request, verify the synthetic user's `platform_roles` query is empty before factor approval, after role setup and session activity have been independently verified.
5. In a separately supervised trusted operator transaction, assign the synthetic role and write role history/audit. Never modify an existing role.
6. Insert approval for only the exact verified factor after locking/validating the synthetic role, current session, and factor ownership. Repeat the same RLS read and require only that synthetic user’s role row to be returned.
7. Revoke the exact approval, record audit/history, and require the same user-scoped read to return no row.
8. Test session revocation and stale access-token denial through each actual protected boundary. Do not infer Storage or API behavior from PostgREST results.
9. Revoke the test role and application session, unenroll the exact factor, delete the exact synthetic identity, and run final read-only absence queries. Verify retained role/audit history explicitly.
10. Retire the disposable project after all checks, using a separate explicit project-owner approval. Record that project deletion, not an unlogged role-row deletion, is the final test-environment cleanup boundary.

### Required outcomes

| Test state                                         | Expected `platform_roles` query using the synthetic JWT |
| -------------------------------------------------- | ------------------------------------------------------- |
| Verified AAL2 TOTP, role exists, factor unapproved | Empty result (RLS DENY)                                 |
| Exact verified factor approved; session active     | One matching synthetic role row (ALLOW)                 |
| Approval revoked, same session/JWT                 | Empty result (RLS DENY)                                 |

Any SQL error, multiple rows, unexpected target, provider status change, missing audit event, or cleanup mismatch stops the run. Do not retry hosted mutations automatically.

## 14. External documentation and boundaries

Official Supabase documentation reviewed for design context:

- [Auth Admin `deleteUser`](https://supabase.com/docs/reference/javascript/auth-admin-deleteuser) — documents server-side Admin API use and the `shouldSoftDelete` option.
- [Supabase user management](https://supabase.com/docs/guides/auth/managing-user-data) — documents hard deletion/session effects and warns that already-issued access JWTs remain valid until expiry unless sensitive requests check session state.
- [Supabase TOTP MFA](https://supabase.com/docs/guides/auth/auth-mfa/totp) — documents enroll/challenge/verify and that successful verification marks the factor active.
- [Supabase Auth Hooks](https://supabase.com/docs/guides/auth/auth-hooks) — documents plan availability for hooks; current plan settings for SAHA were not inspected in this task.
- [PostgreSQL cascading deletes](https://supabase.com/docs/guides/database/postgres/cascade-deletes) — describes RESTRICT/CASCADE behavior.

These provider documents do not prove the current SAHA Development configuration or exact managed Auth foreign keys. The precise `auth.sessions.factor_id` and `auth.mfa_factors` behavior is an internal-schema dependency documented by the project itself; preserve a fail-closed response to drift and revalidate after provider upgrades.

## 15. Implementation status and decision record

### Approved decisions and remaining phases

1. **Local implementation and validation:** migration transaction tests, RLS/security tests, concurrency, interruption/recovery, last-admin denial, and Auth deletion dependency cases in isolated PostgreSQL 17.
2. **Development migration review:** separate read-only preflight and separate explicit approval before any Development migration. Production is protected and excluded.
3. **Disposable hosted authorization test:** requires explicit approval, disposable project provisioning approval, synthetic identity only, verified factor/session evidence, and separate project retirement approval.
4. **Production lifecycle approval:** only after hosted evidence, legal retention review, independently verified operator/dual-approval process, and incident recovery runbook review. This is not Phase 2 authorization.

### Founder decisions now resolved / external dependencies remain open

Founder decisions 1–6 from the implementation authorization approve Option B, a separate disposable test project for future hosted MFA tests, founder-authorized operations with independent second approval for real Super Admin handover/deletion, preservation of the one-active-admin invariant, manual emergency recovery without MFA bypass, and deletion of recovery hashes with preservation of necessary attempt evidence. No decision supplies a retention duration or makes the database capable of proving human approvals.

## 16. Risks and unresolved questions

- Current active role count and existing role/audit consistency in Development: **NOT VERIFIED**.
- Current effective hosted ownership and grants for application objects: **NOT VERIFIED in this task**.
- Supabase Auth’s exact hosted foreign keys for sessions and MFA factors: **NOT VERIFIED**.
- Whether current Development permits direct user-scoped TOTP enrollment without changing settings: **NOT VERIFIED**.
- Whether factor unenrollment removes/updates the relevant session factor metadata immediately: **NOT VERIFIED**.
- Direct hosted RLS behavior and approval-revocation latency: **NOT VERIFIED**.
- Private Storage authorization: **NOT IMPLEMENTED / NOT VERIFIED**.
- Database-owner human attribution through SQL Editor: **NOT VERIFIED**; use independent organization audit evidence.
- Jurisdiction-specific account, audit, recovery, and identity data retention: **OPEN legal dependency**.
- Existing orphaned recovery-code hashes from prior Auth deletion, if any: **NOT VERIFIED**; no data query was run.
- Role retirement and Auth hard deletion cannot be atomic across SQL and Auth APIs; a saga and interruption recovery are required.

## 17. Final recommendation and readiness

**Approved direction:** Option B, separated current role assignment and durable role history, with a disposable project only as the containment boundary for future hosted privileged tests. Keep the MVP to one active Super Admin. Require atomic successor handover before production retirement, and never delete a last active production administrator. Keep direct Auth enrollment/recovery disabled until their Auth-boundary security is separately resolved.

**Why:** it avoids treating a role row as both current authorization and the only durable history, preserves audit evidence when an Auth identity is removed, and makes role retirement a narrowly scoped transaction. A disposable project lets the hosted test exercise real Auth and PostgREST without leaving privileged synthetic identities in persistent Development. Neither choice relies on an unlogged DELETE or a service-role RLS test.

**Local foundation status:** Implemented in the forward-only migration and runbook named above; it is not hosted-applied or production-ready. Separate Development migration approval is still required after local PostgreSQL 17 validation. Retention durations and legal bases remain open and must be supplied by qualified counsel. Human identity and two-person approval are external operational controls, not database-verified claims. No hosted test is authorized by this design report.

Phase 1 remains **NOT READY**.
