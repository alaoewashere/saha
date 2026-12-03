# Phase 1 security remediation and remaining limits

**State:** local Phase 1 remediation plus the approved-factor authorization foundation are under local validation; no Cloud Auth setting has been changed. A separate audited publication-only exception is tracked under D39; it does not enable Phone Auth.

**Pre-production blocker:** Trusted approval of the specific Super Admin TOTP factor has not been verified end-to-end at hosted PostgREST, Storage, and privileged API boundaries. Mandatory TOTP remains required; do not add an authentication bypass or treat AAL2 alone as sufficient. Further TOTP proof-of-concept and synthetic-account cleanup activity is paused while product development continues.

## Local security pause after the 2026-11-18 Cloud inspection

Cloud Phone Auth is disabled; its displayed SMS OTP lifetime is 60 seconds, not the approved 300 seconds. Cloud verification is limited at 30 requests per five minutes **per IP**, not five failed attempts per challenge. The local Send SMS Hook can enforce the resend and per-phone send limits once configured, but it cannot intercept direct `/auth/v1/verify` failures. An app-only counter would be bypassable. Phone Auth must remain disabled until a supported Auth-boundary mechanism or a separately approved Supabase-hosted verification/session design meets the five-attempt requirement in direct API tests.

### Temporary Super Admin publication exception (D39, 2026-12-01)

The publication flow accepts a field-specific manual payment-destination check from an authenticated Super Admin while owner SMS/OTP remains unavailable. The separate immutable record keeps the OTP timestamp null and explicitly records that the phone-verification gate was bypassed for this publication. The admin must confirm an independent check using a trusted source and provide a non-sensitive method/reason; the reviewed payment-details version, active verified-owner assignment, approved application, media scan, and every other publication condition remain enforced. This publication rule applies regardless of the separate owner payment-edit OTP runtime setting. Development read-back on 2026-12-01 showed that setting is false; it was not changed by D39, so owner payment edits can currently be saved without OTP under that existing value. Customer booking OTP remains unchanged and Cloud Phone Auth stays disabled. Remove the publication exception when secure owner SMS/OTP is restored.

Cloud TOTP enrollment is currently enabled project-wide with a maximum of ten factors per user. The existing RLS `is_super_admin()` helper checks role, active session and AAL2, but AAL2 alone does not identify the approved factor. Direct Auth enrollment/verification may therefore yield a privileged AAL2 session if no Auth-boundary factor check is active. Supabase documents an MFA Verification Hook that receives `user_id`, `factor_id`, `factor_type` and `valid`, but the SAHA project plan does not expose this hook. It is not configured in Cloud. Local web routes and the follow-up migration pause enrollment and recovery RPCs; they do not restrict the hosted Auth factor API.

### MFA hook feasibility decision (2026-11-18)

The authenticated SAHA Auth Hooks menu explicitly marks **MFA Verification Attempt hook disabled** and says **Team or Enterprise Plan required**. Supabase's current Auth Hooks documentation lists it for Teams and Enterprise, while the Send SMS and Custom Access Token hooks are available on Free and Pro. The MFA hook documentation specifies a `factor_id`, `factor_type`, `user_id`, and `valid` input and a `reject` decision. It describes invocation on MFA verification attempts, but we have not tested direct Auth API calls, first enrollment, replacement, rejection timing relative to AAL2 issuance, or session effects in this project. Sources: https://supabase.com/docs/guides/auth/auth-hooks and https://supabase.com/docs/guides/auth/auth-hooks/mfa-verification-hook.

The MFA Verification Hook remains unavailable on this project plan. A hosted association PoC has since observed that the tested verified factor ID appears in `auth.sessions.factor_id` and remains associated after refresh. This is stronger evidence than JWT `aal`/`amr` alone, but `auth.sessions.factor_id` and `auth.mfa_factors` remain undocumented Auth internals. The local forward migration now uses those records inside one fail-closed database helper; this is not yet a hosted guarantee and is not production-ready.

The new local design does not authorize a factor merely because Auth verified it. A database-owner operator must independently verify the intended Super Admin identity and TOTP factor, then insert one approved factor record. An unapproved factor may still authenticate through the direct hosted Auth API, but the factor-aware RLS helper must deny it. No client RPC or web endpoint can register or replace an approved factor. Recovery, enrollment and factor replacement workflows remain disabled. Before Cloud use, direct API tests must verify unapproved AAL2 denial at PostgREST, Storage and every privileged API, and test refresh, unenrollment, sign-out, session revocation and stale JWT behavior.

Required hosted negative matrix for the database-boundary design: an AAL1 admin must be denied at SQL, API, and Storage; a verified but unapproved factor may receive an Auth AAL2 session, but must be denied at every SAHA privileged boundary; a newly enrolled factor remains unapproved; factor mismatch, cross-user ownership, missing registry/factor/session, factor unenrollment, session revocation, sign-out, and previously issued JWTs after each revocation must all deny access. Direct `/auth/v1/factors/{id}/verify` may succeed for an unapproved factor because the free Auth boundary does not provide conditional factor verification; that is an acknowledged Auth capability, not SAHA authorization. The hosted database helper must deny the resulting session. No recovery or replacement workflow is enabled.

Cloud session timebox and inactivity settings are 0 (never) and disabled on the current plan. The local RLS activity checks must therefore be applied and tested across every PostgREST, API, and Storage path; a 3600-second access token by itself is not revoked by an app-side idle timeout. Cloud refresh-token replay detection is on with a ten-second reuse interval. Direct storage access and hosted revocation remain untested.

Cloud Email Auth is enabled, while secure password change and current-password-on-update are off. Prepare a separately approved change to enable both, set a strong minimum length and an available password requirement; leaked-password protection is labeled Pro and is not active. The minimum length display was redacted during inspection.

The new local `202611180002` migration revokes public execution of the pre-existing event-trigger function after checking its identity. It passed in a disposable PostgreSQL 17 cluster: effective `anon`, `authenticated`, and `service_role` EXECUTE privileges were false and the event trigger still enabled RLS on a newly created test table. This fixture does not prove the exact hosted event-trigger implementation; recheck in Cloud after separate approval. The `202611180003` migration pauses the public enrollment/recovery RPCs. Its syntax and effective revocation passed against isolated stub functions, but it has not run against a complete Phase 1 SQL fixture or Cloud.

## Implemented locally

- The identity migration explicitly revokes grants from `PUBLIC`, `anon`, `authenticated`, and `service_role` on its new objects before granting minimum access. It also clears the observed `postgres` default ACL grants for future `public` and `app_private` tables, sequences, and functions.
- RLS and table/column grants separate public catalog reads, profile self-access, field membership reads, and Super Admin access. Venue membership is named `venue_admin` in the database; product UI continues to call the role Venue Owner.
- `profiles` references `auth.users` and includes phone verification, locale, and soft-deletion fields. An Auth user trigger synchronizes Auth-owned phone state and invalidates app session records after phone/password changes.
- Audit rows include actor role, field/resource, evidence references, request ID, operation ID, reason, and before/after state. Auth credential-change and identity grant changes are audited without logging credentials.
- Earlier local Super Admin factor setup/replacement RPCs remain revoked by migration `202611180003`; the web routes remain paused. The new approved-factor registry has no client-facing enrollment, approval or replacement RPC.
- Recovery codes remain 10 unique 128-bit random values; only SHA-256 hashes are stored. Consumption is atomic; an advisory lock applies a five-failure/15-minute account limit; failed and successful attempts are monitored without storing code values.
- A signed Supabase Send SMS Hook source implements a keyed phone hash, 60-second cooldown, and maximum five sends per number per hour. Provider delivery is behind a fail-closed gateway adapter; no SMS vendor or credentials are selected.
- Web role sessions are recorded and checked in RLS: Super Admin 15-minute idle/12-hour absolute, Venue Admin 24-hour idle, customer 30-day cap. The web proxies and interaction heartbeat maintain activity. Flutter registers/restores its session with the database.
- A PostgreSQL 17 SQL integration test script is prepared. It checks effective grants/default ACLs, RLS isolation, append-only role protection, trigger audit metadata, recovery replay, and one-time enrollment grants.

## Local approved-factor authorization foundation (2026-11-19)

Migration `202611190001_super_admin_approved_factor_authorization.sql` creates a private registry with at most one active TOTP factor per Super Admin and a dedicated `NOLOGIN`, `NOBYPASSRLS` function-owner role. Only that role can read the RLS-protected registry; it receives only the SELECT rights and function execution needed to evaluate authorization. API roles cannot read or modify registry rows. The migration replaces `app_private.is_super_admin()` so its result requires the active role, AAL2, active role-specific session, matching `auth.sessions.factor_id`, an active approval row, and a verified TOTP factor owned by the same user. Errors, missing rows, malformed session context, and unavailable/incompatible Auth records return false; migration-time schema checks abort on missing required columns.

Bootstrap/approval is an operator-controlled database-owner action after independent identity and factor verification. It must record operator and reason, verify factor ownership/type/status, and be performed only through a separately approved trusted SQL session. Do not expose this operation through PostgREST, a client, or an application route. Factor replacement remains disabled; revoke the registry row to immediately deny further database authorization, then use a separately reviewed recovery process if replacement is needed.

The reviewed operator procedure is: (1) independently verify the founder-designated Super Admin identity and intended authenticator; (2) obtain that synthetic/real admin's active, MFA-verified session ID and confirm its `auth.sessions.factor_id`; (3) in one trusted database-owner transaction, select and lock the active `platform_roles` row, matching verified `auth.mfa_factors` TOTP row, and matching `auth.sessions` row; (4) insert the registry row with operator identity and reason; (5) insert the corresponding `audit_events` record in the same transaction; (6) require exactly one inserted row and commit, otherwise roll back. The operator must never approve a factor based solely on an ID supplied by the client. Revocation is a database-owner update that sets `revoked_at`, `revoked_by`, and a nonempty `revoke_reason`; do not replace a factor by changing its ID in place. This procedure is documentation only and was not executed against Cloud.

The factor association depends on undocumented `auth.sessions.factor_id` and `auth.mfa_factors` schema. Encapsulation and fail-closed checks reduce the effect of drift but cannot make the internal schema a supported contract. PostgreSQL 17 fixture tests prove only local SQL behavior. Hosted migration compatibility, signed-JWT behavior, direct PostgREST/Storage denial, factor unenrollment semantics, and stale-token revocation remain unverified. Do not infer production readiness from local tests.

## Managed Supabase constraints: unresolved security blockers

### Per-challenge customer/owner OTP attempt limit

Supabase Auth's hosted `/auth/v1/verify` rate limit is IP-based. The reviewed Auth API and current Auth Hooks do not provide a hook for failed phone OTP verification attempts keyed to a challenge. A trusted proxy cannot enforce this while clients retain the public project URL and publishable key, because clients can call Auth directly.

The Send SMS Hook enforces send frequency and hourly per-number limits once configured, but it does not control verification attempts. Therefore **five incorrect attempts per challenge is not implemented or verified**. A secure compatible solution requires an Auth provider/implementation with per-challenge attempt controls, or replacing this phone-OTP flow with a server-controlled verification service and session issuance boundary. Do not claim OTP launch readiness until selected and tested.

### Conditional TOTP enrollment

The web/API flow checks a single-use SAHA bootstrap/recovery grant and factor ID. Supabase Auth factor enrollment is still reachable directly by a client holding its user session when project-wide TOTP enrollment is enabled. Supabase exposes an enrollment setting at project scope; it does not condition enrollment on a database recovery grant. The local config therefore keeps TOTP enrollment disabled and verification enabled.

This is defense in depth, **not a complete Auth-boundary guarantee**. Enabling project-wide enrollment to make the server route work would also reopen direct enrollment and preserve the original recovery bypass. A secure resolution needs an Auth boundary with per-user enrollment authorization, or a separately designed Super Admin factor/session architecture that does not depend on Supabase's directly callable factor-enrollment endpoint. Do not enable TOTP enrollment in Cloud until that boundary is resolved and tested.

### Rate limits, SMS, and sessions

- Local config sets SMS resend frequency to 60 seconds, IP rate limits use the Supabase Auth controls, and the signed send hook adds a per-number five-per-hour limit. The hook is not deployed or configured in Cloud. Device-specific abuse controls are not implemented; client-provided device IDs are not trusted identities.
- OTP expiry must be set to **300 seconds** in the hosted Auth provider settings and verified. The inspected project setting is **60 seconds** and has not been changed.
- The Supabase session timebox is project-wide. The local config caps it at 30 days; database checks add role-specific inactivity and Super Admin absolute limits. These checks passed in an isolated PostgreSQL 17 fixture, including expired-session rejection and lookup of `auth.sessions.created_at`; hosted Auth behavior remains untested. Password/phone changes revoke tracked application sessions; MFA route replacement revokes other app records and Auth sessions. Direct Auth factor changes remain outside that controlled route.
- OTP/SMS behavior and provider delivery in Iraq and Türkiye have not been tested. O01 remains a vendor/operational launch dependency.

## PostgreSQL verification scope

PostgreSQL 17.12 was installed locally. The migration and SQL integration suite passed in a disposable cluster with a private Unix socket and no TCP listener. API-role RLS checks ran after `SET ROLE` to nonprivileged `anon` and `authenticated` roles. The fixture simulates `auth.users`, `auth.sessions`, API roles and request JWT settings; it does not reproduce hosted Auth, PostgREST, Storage or Cloud default ACLs. Cloud migration readiness still requires review of those differences and resolution of the managed-Auth blockers.

## Pre-existing Cloud advisor finding: `public.rls_auto_enable()`

The linked project’s read-only advisor reported the existing `SECURITY DEFINER` event-trigger function as executable by `anon` and `authenticated`. Its definition has a pinned `pg_catalog` search path, and it is registered as the `ddl_command_end` event trigger that enables RLS on new public tables. The advisor's `/rest/v1/rpc` exposure warning may be conservative for an event-trigger return type; actual direct RPC behavior has not been proven here.

Recommended separate, reviewed remediation: inspect its effective ACL and PostgREST exposure, confirm that the event trigger still fires after revoking API-role `EXECUTE`, then revoke direct API-role access (including `PUBLIC`, `anon`, `authenticated`, and `service_role`) if the event trigger remains unaffected. Do not change the remote function or grants without separate approval. This remediation task has not modified it.

## Exact future Cloud prerequisites (not performed)

1. Resolve the managed-Auth approved-factor TOTP and per-challenge OTP-attempt blockers. The current plan cannot use the MFA Verification Attempt Hook; any paid-plan option requires founder approval and hosted direct-API proof.
2. Configure and verify the 300-second phone OTP expiry, 60-second resend cooldown, IP rate limits, SMS hook signing secret, gateway secrets, and per-phone limiter. Select/test SMS routes for Iraq and Türkiye.
3. Apply the reviewed migration only after it passes on disposable PostgreSQL 17 and after a separate approval for the Cloud migration.
4. Recheck effective grants, RLS, Auth settings, and Supabase advisors after approved changes.
5. Review the pre-existing `rls_auto_enable()` warning as a separate approved remote change.

No Cloud setting, SQL write, function deployment, commit, or push was made during remediation.
