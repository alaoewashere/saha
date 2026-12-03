# Super Admin password and access-code operations

**Founder-approved design update:** 2026-11-20. This forward-only local migration replaces TOTP/AAL2 as the SAHA application authorization predicate. It does not change Supabase Auth's assurance claim and must not be described as AAL2.

## Authorization model

1. Supabase Auth verifies the administrator's email and password.
2. The authenticated user submits any one of three 43-character base64url codes generated from 32 CSPRNG bytes.
3. PostgreSQL checks the submitted value against three individually salted bcrypt verifiers (cost 12). Plaintext codes are not stored. The SQL audit and failure tables never receive the submitted value.
4. A successful check creates a 12-hour code-authorization row bound to the verified user and the exact JWT `session_id`. `app_private.is_super_admin()` also requires the current active Super Admin role and the existing valid session activity/Auth session checks (15-minute inactivity, 12-hour absolute lifetime).
5. RLS uses that predicate. The code alone does not create a role, authenticate a user, authorize another Auth session, or grant access after role revocation.

Wrong-code responses are generic. Attempts are serialized per user and five failures in a rolling 15-minute window lock code checks for 15 minutes. Success, failures, bootstrap, rotations, logout revocations, recovery and handover are audited without code values or verifiers. API roles have no direct table access. Security-definer functions use fixed search paths and accept no caller-supplied identity/session for verification.

## Initial code setup

The local login UI attempts initial setup only after email/password authentication. The database accepts it only for the current authenticated user when they hold the sole active Super Admin role, have a current active session, have a recent Auth `auth_time` (five minutes), and have no active code set. It is one-time. The server generates the three codes and returns them once with `Cache-Control: no-store`; save them in a secure password manager and do not put them in chat, source control, screenshots, analytics, or shared logs. The user must then enter one code to create the first authorization session.

If the one-time response is lost after the database commit, do not try to re-bootstrap or inspect verifier rows. Use the recovery procedure below after verifying account ownership.

## Rotation

An authorized Super Admin can open `/{locale}/admin/security`, choose **Rotate all three codes**, and confirm. Rotation revokes all previous code sets and active code-authorization sessions before inserting the new three hashes. The UI displays the new values once; after saving them, enter one new code to restore access to the current Auth session. A failed or lost response can leave the new codes unknown; follow recovery rather than guessing or querying hashes.

## Successor handover

While authorized, the outgoing Super Admin prepares a successor's three codes for the exact Auth user UUID through the Security page. The successor receives the codes out of band, signs in to their own Auth account, and verifies one code. This creates only a `successor_preparation` record, which cannot satisfy admin RLS. If the one-time response is lost before handover, the active administrator can prepare a replacement set; that revokes the earlier set and any proof made with it. The existing audited lifecycle transaction requires a fresh, active Auth session and a recent (10-minute) successor code proof, the candidate's prepared code set, and the sole active outgoing role. In the same transaction it retires the outgoing role, code set and sessions, preserves role/audit history, and records the handover. The candidate must then create a fresh Supabase Auth session and verify a code again; the pre-handover Auth session is not promoted. The one-active-Super-Admin constraint remains enforced by the existing unique index and lifecycle lock.

## Recovery when all codes are lost

Recovery requires documented identity verification outside the email/password channel and an approved evidence reference. A trusted database owner (`postgres`) may call the non-API function `app_private.reset_super_admin_access_codes_for_recovery(user_uuid, reason, evidence_ref)`. It only works for the sole active Super Admin, revokes active code sets and code sessions, and writes an audit event. It cannot create or assign an account or role. The owner then signs in again with password; the five-minute one-time bootstrap can issue a fresh set. Never grant this function to `anon`, `authenticated`, or `service_role`; never manually alter verifier tables; preserve the audit trail.

## Development deployment gate

Migration `202611200004_super_admin_access_codes.sql` and the web flow have only been validated locally. Before a separate hosted deployment approval, verify the linked project is exactly `xnwjoevmzlnayxfyxwtr`, verify the previously exposed Development secret key is revoked and the local replacement matches the active key without printing either value, inspect the pending migration set and review test output. The prior local evidence recorded an active-key mismatch, so hosted deployment and account provisioning remain blocked. Obtain explicit confirmation before any hosted mutation. Never access Production (`bifarfiannbergjsgkzz`).

## Security limits

These access codes are a founder-selected second application authorization step, not Supabase MFA, not a cryptographic authenticator factor, and not an independent identity. Any one code is reusable until rotation and has the same authority as the other two. Protect them as high-impact credentials. Auth JWTs can remain valid until expiry after Supabase sign-out; the application revokes its code-authorization row before global sign-out, and protected RLS continues to check that revocation. Hosted PostgREST behavior, hosted bcrypt/extension availability, Auth JWT/session lifecycle, and the complete founder onboarding flow remain unverified until the separately approved Development validation.
