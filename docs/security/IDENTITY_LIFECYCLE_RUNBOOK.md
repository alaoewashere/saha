# SAHA Super Admin Identity Lifecycle Runbook

- **Status:** Local implementation and isolated test procedure only. Not approved for hosted use.
- **Migration:** `202611200001_audited_identity_lifecycle.sql`
- **Readiness:** Phase 1 remains **NOT READY**.

## Security boundary

The lifecycle SQL functions are in the unexposed `app_private` schema. `PUBLIC`, `anon`, `authenticated`, and `service_role` have no execution privilege. They are intended for an authorized database operator using a separately approved change procedure. No Next.js, Flutter, PostgREST, or Storage endpoint exposes handover or retirement.

`approval_ref` is only a pointer to external evidence. PostgreSQL cannot verify that a person named in a ticket exists, that two human approvals are independent, or that the database session belongs to a named human. Do not put names into actor columns as a substitute: `actor_user_id` is derived from trusted Auth request context and may be NULL for SQL Editor execution; `database_session_role` records the database role, not the human operator. For real identity handover/retirement, require the founder's approved dual-approval and MFA procedure outside this database, record its change reference, and retain independent platform/operator audit evidence.

The migration refuses to proceed if recovery-code hashes already reference missing Auth users. It also requires every existing platform role assignment to match exactly one original grant audit record, and every revoked assignment to match exactly one original revoke record including its recorded timestamp. Missing or ambiguous evidence blocks the migration for operator review. Matching facts are copied into the private history with pointers to the original audit row; source audit rows and role assignments are not rewritten, and no event is fabricated. New grants, revocations, handovers, and retirement are then recorded transactionally.

## Migration preflight checklist

Before a future separately approved Development migration:

1. Confirm the target is the explicitly allowlisted, disposable Development project; never use Production.
2. Confirm the expected prior migrations are applied and this migration is the only pending migration.
3. Read-only verify PostgreSQL 17+, required SAHA tables, `auth.users`, `auth.sessions`, `auth.mfa_factors`, their expected columns/types, and migration-owner privileges.
4. Read-only count orphaned `super_admin_recovery_codes` rows. The expected result is zero; any nonzero count blocks migration for founder review.
5. Read-only inspect existing active/revoked `platform_roles`, approved factors, recovery attempts, and venue memberships. Do not synthesize history or alter rows during preflight.
6. Verify the migration executor has `auth` schema USAGE; SELECT on `auth.users`, `auth.sessions`, and `auth.mfa_factors`; REFERENCES on `auth.users`; USAGE on the Auth factor enums; and ownership of the SAHA tables it alters or protects. It does not need TRIGGER on managed `auth.users` or global `BYPASSRLS`. For forced-RLS lifecycle tables, the migration creates narrowly scoped policies for the function owner, including trusted owner-only factor approval INSERT/UPDATE used for operator-controlled registry maintenance. API roles retain no table grants or lifecycle function access. Do not assume table SELECT implies grant option or ownership.
7. Verify each preexisting platform role and audit record reconciles one-to-one. Any missing, duplicate, or inconsistent grant/revocation evidence is a hard stop; preserve both sources for manual review.
8. Back up the Development project through its supported recovery mechanism and agree on the migration interruption procedure.
9. Apply only the named migration with stop-on-error. Do not use `db reset`, force, repair, or Production-linked CLI metadata.
10. Verify no API role has lifecycle-table privileges or lifecycle-function EXECUTE; verify history RLS, trigger definitions, recovery FK, and the unchanged one-active-admin index.
11. Run the full PostgreSQL/RLS integration suite against an isolated database before considering any hosted behavior.

## Handover and retirement sequence

The operation is SQL-atomic through `auth_delete_pending`; Supabase Auth API calls are not part of that transaction.

1. Obtain and independently verify the founder's required human approvals and MFA. Create a change record with scope, evidence, rollback plan, and named approvers in the organization's independent audit system. The SQL function does not verify those humans.
2. Confirm the outgoing and successor UUIDs from trusted records. The successor must have an active Auth identity, a verified TOTP factor, an active Auth session whose `factor_id` equals that factor, and an active server-controlled approved-factor registry row. The function derives the factor from database relations; it accepts no factor ID. Handover additionally requires matching, non-revoked `session_activity`, an Auth session no older than 12 hours, last activity within 15 minutes, and a current customer or venue-admin activity role consistent with current membership. An absent, revoked, idle, expired, or inconsistent session blocks handover.
3. Check there are no venue-membership rows or other restrictive/no-action Auth foreign-key dependencies for the outgoing identity. The function checks the current catalog and deliberately stops for these dependencies; it does not remove owner access or transfer fields implicitly. Hosted Auth FK actions still require Development verification.
4. Generate a fresh UUID operation ID. Execute `app_private.prepare_super_admin_identity_retirement(operation_id, outgoing_user_id, successor_user_id, reason, change_record_reference)` through the approved trusted SQL operator path. Store no passwords, phone numbers, tokens, TOTP material, or recovery codes in the reason/reference.
5. Require return stage `auth_delete_pending`. In this one transaction the function verifies exactly one current Super Admin, locks the lifecycle key, revokes the outgoing role and factor approval, revokes application session activity, inserts role/audit history, archives recovery-attempt metadata, and assigns the role to the eligible successor. Any SQL exception rolls the entire transaction back.
6. Verify the role/history/approval/session state read-only. Handover does not elevate the successor's preexisting customer or venue-admin session: its role-scoped activity row cannot authorize Super Admin access. The successor must establish a new Auth session after the handover and heartbeat that session; access remains denied until its active Super Admin session row, AAL2, and approved-factor association all pass.
7. Only after those checks and separately approved Auth Admin credentials are available, globally sign out and delete exactly the outgoing Auth user through the supported Auth Admin API. This is a separate irreversible provider operation. Do not include a service key in SQL, browser/mobile code, or logs.
8. If the Auth API call fails or the operator is interrupted, call `record_identity_retirement_failure` with one of its sanitized categories. Preserve the operation and do not repeat the role transfer. Retry is idempotent for the same operation ID and exact identities.
9. After the Auth API reports success, call `mark_identity_auth_deleted(operation_id)`. It requires the exact target to be absent and checks for remaining Auth sessions, factors, current role rows, venue memberships, recovery records, enrollment grants, app sessions, and factor approvals. If any remain, stop and investigate.
10. Call `complete_identity_retirement(operation_id)` only after the previous verification succeeds. Confirm the operation is `completed` and retained role/recovery-attempt history remains.

The migration does not implement an Auth Admin caller, credential management, or automatic retry worker. No hosted execution is authorized by this runbook.

## Interruption and rollback

- **Before SQL commit:** PostgreSQL rolls back the entire handover. Re-read the current state and restart only with the same operation reference after confirming no operation committed.
- **After SQL commit, before Auth deletion:** role handover and revocation are already committed. Keep the successor as the sole active Super Admin. Resume only the Auth deletion for the exact outgoing UUID after rechecking independent approvals and the operation stage.
- **Auth deletion failed:** record a sanitized failure category. The same operation can be advanced back to `auth_delete_pending` only while the exact target still exists. Do not roll back or restore the outgoing role as an ad hoc repair.
- **Auth deletion succeeded, confirmation failed:** preserve operation and history. `mark_identity_auth_deleted` is safe to retry; it checks Auth absence and dependencies.
- **Unexpected or ambiguous state:** stop. Do not delete role/history rows, clear operation state, recreate accounts, reapprove a factor, or weaken MFA/RLS to force completion.

There is no database rollback for a committed role handover or hard Auth-user deletion. Recovery is a new audited forward operation. Restoring the previous administrator is not automatic and must satisfy the same verified-factor, approval, and single-active-admin controls.

## What remains unimplemented or unverified

- Hosted migration compatibility, actual managed Auth foreign keys, and function/table ownership.
- Cryptographic or platform-level proof of distinct human approvals and operator identity.
- Any application workflow for invoking the owner-only functions (intentionally absent).
- Automated Auth Admin delete orchestration and interruption recovery across provider outages.
- Venue membership/field-transfer handling as part of a broader Venue Owner identity retirement.
- Legal retention period for UUID-linked role and recovery-attempt history in Iraq and Türkiye.
- Initial Super Admin bootstrap and direct hosted Auth factor-enrollment restrictions.
- Private Storage/API enforcement and hosted stale-token behavior.

No retention period is set here. Consult qualified legal counsel before production retention/deletion policy.
