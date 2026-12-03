# Hosted TOTP session-factor PoC

This is a local harness for a separately approved test against a dedicated **development Supabase project only**. It has not been run against a hosted project as part of the production-protection work. The protected production project is hard-denied in code. Do not use production credentials, identities, or data.

## Safety gates

Every run and cleanup requires all of the following:

- `SAHA_ENVIRONMENT=development`.
- `SAHA_DEV_SUPABASE_PROJECT_REF` set to the exact allowlisted development project `xnwjoevmzlnayxfyxwtr`.
- `SUPABASE_URL` exactly equal to `https://xnwjoevmzlnayxfyxwtr.supabase.co`.
- If `SUPABASE_PROJECT_REF` is also set, it must equal the explicit development reference.
- A modern `sb_secret_` Admin key and `sb_publishable_` user key.
- Interactive confirmation bound to the exact development URL before a run (`RUN SAHA TOTP POC for …`) and cleanup (`CLEAN UP SAHA TOTP POC for …`).

The protected production project reference is rejected unconditionally, including during cleanup and every SDK HTTP request. The only permitted hosted target is the development project above. Invalid, absent, unapproved, or conflicting environment settings fail before network access. The harness never falls back to a project reference from a key or URL.

Before any hosted mode, the harness also reads `supabase/.temp/project-ref` without printing it. If that CLI link metadata exists, it must be well-formed and match the explicitly allowlisted development reference. The current link is expected to be the dedicated development project, but the harness checks it at runtime and refuses a mismatch or production link. Never run remote CLI commands against production.

## Local checks

Run mocked tests; they make no network requests and use a synthetic development reference:

```sh
node --test scripts/auth-poc/harness.test.mjs
```

## Future hosted commands

Hosted execution remains separately gated and is **not authorized by this README**. The ignored file `scripts/auth-poc/.env.development.local` is a blank, mode-restricted local template; fill it only with keys obtained from the dedicated development project's dashboard. Do not copy production credentials, use `.env.local`, put the secret in command arguments, enable shell tracing, or use `NEXT_PUBLIC_` variables for the secret key.

The template uses this development-only configuration:

```zsh
export SAHA_ENVIRONMENT='development'
export SAHA_DEV_SUPABASE_PROJECT_REF='xnwjoevmzlnayxfyxwtr'
export SUPABASE_URL="https://${SAHA_DEV_SUPABASE_PROJECT_REF}.supabase.co"
export SUPABASE_PUBLISHABLE_KEY='sb_publishable_replace_with_development_key'
export SUPABASE_SECRET_KEY='sb_secret_replace_with_development_key'
# Or source the ignored template after filling its two key placeholders:
# set -a; source scripts/auth-poc/.env.development.local; set +a
# Only after separate approval for this exact development project:
# node scripts/auth-poc/harness.mjs run
# Emergency cleanup is equally project-guarded:
# node scripts/auth-poc/harness.mjs cleanup
unset SAHA_ENVIRONMENT SAHA_DEV_SUPABASE_PROJECT_REF SUPABASE_PROJECT_REF
unset SUPABASE_URL SUPABASE_SECRET_KEY SUPABASE_PUBLISHABLE_KEY
```

Before a hosted PoC is separately approved, the operator must (1) obtain both keys from the development project's API settings, (2) populate the ignored template locally and retain mode `0600`, (3) after reviewing the current production CLI link, intentionally relink this checkout to the development project using `supabase link --project-ref xnwjoevmzlnayxfyxwtr`, then (4) confirm the harness preflight accepts the development ref. Relinking changes local CLI metadata; do not do it as part of this preparation task. The command above is an operator step for later, not executed here.

The `run` command creates exactly two synthetic Auth identities and TOTP factors. Cleanup only acts on identities with the recorded run marker and exact user-ID ownership marker. It refuses uncertain identities. Both commands require interactive confirmation before the first API request.

## Focused authenticated heartbeat test

`heartbeat` is a separate one-user Development-only mode for the public `touch_current_session()` RPC. It creates exactly one uniquely marked synthetic email identity with a random in-memory password. It does not assign a SAHA role or enroll MFA. It signs in with a user-scoped client, then sends exactly one PostgREST POST using the publishable key and that user's JWT. The expected response is HTTP 200 with JSON `true`. The harness never retries this RPC, including after global sign-out; stale-token authorization denial is not tested.

After the RPC succeeds, the harness prints a read-only SQL query restricted to the generated user and JWT `session_id`. Run it in the trusted Development SQL editor and verify `activity_exists=true`, `activity_role=customer`, `auth_session_exists=true`, and `association_matches=true`; only then type `PASS`. The harness next performs global sign-out and prints a second query for that exact user/session. Verify `auth_session_absent=true` before typing `PASS`. Only then does marker-scoped Auth Admin cleanup run. Finally, run the user-scoped absence query and verify both `auth_sessions_absent=true` and `session_activity_absent=true`; type `PASS` to clear local recovery state.

Heartbeat failures use sanitized categories: `heartbeat_transport_error`, `heartbeat_http_error`, `heartbeat_rpc_error`, `heartbeat_json_false`, or `heartbeat_unexpected_response`. Where safe, output includes only HTTP status, a PostgreSQL SQLSTATE or PostgREST error code, or JSON value type. It never prints response bodies, API keys, JWTs, passwords, cookies, or tokens.

When the initial request fails after sign-in, the harness offers a read-only, synthetic-ID-only session/activity query before cleanup. This allows inspection of `auth.sessions` and `app_private.session_activity` while the test session still exists. The observation is optional; EOF or an input error cannot prevent cleanup.

The SQL result is supervised by an operator, not fetched or cryptographically validated by the harness. Do not type `PASS` if a result is missing or false. If input ends or an operation fails, cleanup is still attempted against only the recorded run marker and exact identity. Cleanup failure or unconfirmed final SQL retains the local state file for recovery; never delete a user manually based on email resemblance. If the process is interrupted and state remains, run `node scripts/auth-poc/harness.mjs cleanup`; confirm `CLEAN UP SAHA TOTP POC for https://xnwjoevmzlnayxfyxwtr.supabase.co`, then complete the printed final absence SQL checkpoint. Heartbeat recovery refuses more than one user for its run marker and preserves state until that checkpoint receives `PASS`. A failure after user deletion but before final SQL confirmation leaves the local state file and can be recovered by rerunning the cleanup command and read-only absence query. The session/factor/Auth schema remains an internal Supabase interface and this test does not establish production authorization safety or stale-token rejection.

## Separate stale-JWT rejection test

`stale-jwt` is a separately guarded Development-only mode. It creates exactly one marked, role-free customer identity, signs in once, and keeps the original access token only in memory. The token's `exp` is checked before the positive control and again immediately before the stale-token call; if it is expired or within 15 seconds of expiry, the stale-token call is skipped. It makes at most two authenticated heartbeat calls: one positive call before global sign-out, then exactly one call using the same original token after the operator confirms Auth session absence. It never refreshes the token or retries either request.

Expected behavior from the installed SQL path: once `auth.sessions` has no row for the JWT's `session_id`, `app_private.touch_current_session()` returns `false` before inserting/updating `session_activity`; its exception handler also returns `false`, and the public wrapper returns that boolean. Thus the expected direct RPC result is HTTP 200 with JSON `false`. A different status or result is reported as a failed/unexpected test outcome, even if it appears to deny access.

After the positive SQL checkpoint, global sign-out occurs. The operator runs the generated stale-observation query and confirms `auth_session_absent=true`, recording `activity_last_seen_at` (or that the activity row is absent). After the single stale-token call, run the same query and compare the timestamp; it must be unchanged, and the Auth session must remain absent. This timestamp comparison is manual and is not machine-validated by the harness. Then the harness deletes only the run-marked synthetic user and requires the final user-wide SQL absence check before clearing recovery state.

The exact future command, after separately approving hosted execution, is:

```zsh
cd /Users/iconicali/Desktop/SAHA
set -a; source scripts/auth-poc/.env.development.local; set +a
export SAHA_ENVIRONMENT='development'
export SAHA_DEV_SUPABASE_PROJECT_REF='xnwjoevmzlnayxfyxwtr'
node scripts/auth-poc/harness.mjs stale-jwt
unset SAHA_ENVIRONMENT SAHA_DEV_SUPABASE_PROJECT_REF SUPABASE_PROJECT_REF
unset SUPABASE_URL SUPABASE_SECRET_KEY SUPABASE_PUBLISHABLE_KEY
```

Initial confirmation must exactly match `RUN SAHA STALE JWT TEST for https://xnwjoevmzlnayxfyxwtr.supabase.co`. The mode has positive-control, post-sign-out, post-stale-call, and final-cleanup SQL checkpoints. Never type `PASS` unless the displayed predicates are true and the before/after activity timestamps match. If interrupted, do not rerun the test; use the guarded `cleanup` command and finish its SQL checkpoint.

### Development migration preflight (read-only, not run by the harness)

Before a separately approved Development test, check in the Development SQL Editor that `app_private.current_actor_id()` contains the JSON-claims subject resolution from migration `202611190005_resolve_authenticated_jwt_subject.sql`, and that the temporary diagnostic RPC is absent. For migration history, first run `SELECT to_regclass('supabase_migrations.schema_migrations') IS NOT NULL AS migration_history_available;`. If true, run `SELECT EXISTS (SELECT 1 FROM supabase_migrations.schema_migrations WHERE version = '202611190005') AS jwt_subject_migration_installed;`. If migration history is unavailable, use a read-only definition check instead; do not apply or repair migrations as part of this preflight.

Definition check (run only if `app_private.current_actor_id()` exists):

```sql
SELECT
  pg_get_functiondef('app_private.current_actor_id()'::regprocedure)
    LIKE '%request.jwt.claims%' AS json_claim_resolution_present,
  to_regprocedure('public.saha_heartbeat_claim_diagnostic()') IS NULL
    AS temporary_diagnostic_removed;
```

Require both values to be `true`. This is a structural read-only check, not proof of the hosted function's runtime behavior.

After a separately approved hosted Development run, the exact command is:

```zsh
cd /Users/iconicali/Desktop/SAHA
set -a; source scripts/auth-poc/.env.development.local; set +a
export SAHA_ENVIRONMENT='development'
export SAHA_DEV_SUPABASE_PROJECT_REF='xnwjoevmzlnayxfyxwtr'
node scripts/auth-poc/harness.mjs heartbeat
unset SAHA_ENVIRONMENT SAHA_DEV_SUPABASE_PROJECT_REF SUPABASE_PROJECT_REF
unset SUPABASE_URL SUPABASE_SECRET_KEY SUPABASE_PUBLISHABLE_KEY
```

Expected safe progress output includes `Created one marked synthetic customer identity`, `Heartbeat request: HTTP 200, JSON true`, `Global sign-out completed; no further heartbeat request will be made`, `Synthetic-user cleanup verified through Auth Admin API`, and final SQL cleanup confirmation. The three operator checkpoints require `PASS` after (1) the activity/session association query, (2) the post-sign-out exact-session absence query, and (3) the final user-wide cleanup query. The initial confirmation is project-bound and requires `RUN SAHA HEARTBEAT TEST for https://xnwjoevmzlnayxfyxwtr.supabase.co`. This command is for a separately supervised run and is not executed during local preparation.

## One-time JWT claim diagnostic

`diagnostic` is a separate Development-only mode for the temporary, zero-argument `public.saha_heartbeat_claim_diagnostic()` RPC. It reads configuration only from the ignored `scripts/auth-poc/.env.development.local` file; it does not use shell environment variables as a fallback. The file must be a regular file with permissions `0600` or stricter and contain only literal values for the five allowed Development settings. Set the URL literally to `https://xnwjoevmzlnayxfyxwtr.supabase.co`; shell interpolation is intentionally rejected. Never show the file contents in logs or screenshots.

Run from the repository root:

```sh
node scripts/auth-poc/harness.mjs diagnostic
```

The harness first checks the Development allowlist, rejects Production, checks local Supabase CLI link metadata, and refuses if prior recovery state exists. It then requires this exact fresh confirmation:

```text
RUN SAHA CLAIM DIAGNOSTIC for https://xnwjoevmzlnayxfyxwtr.supabase.co
```

Only after confirmation it creates one randomly named synthetic email/password identity with the existing server-side PoC run marker and exact user-ID ownership marker. The password remains in memory. The identity receives no SAHA role and no MFA factor. A user-scoped client signs in, then the harness makes exactly one authenticated POST to `public.saha_heartbeat_claim_diagnostic()` with the publishable key and that user's JWT. It never invokes `touch_current_session()`, changes `session_activity`, or retries the diagnostic RPC. The service secret is used only by the Auth Admin API for synthetic identity creation and cleanup.

On success, safe output is limited to execution status, HTTP status, and these six booleans (with no user/session IDs or raw JWT claims):

```text
Diagnostic execution: PASS; HTTP 200.
individual_subject_present=true
json_subject_present=true
subject_sources_match=true
session_id_present_and_valid=true
auth_session_matches=true
would_resolve_customer=true
```

The values above are illustrative, not an expected result guarantee. The response must be exactly one PostgREST row with precisely the six documented boolean columns. A transport, HTTP, PostgREST, or response-schema failure reports only a sanitized stage/category, optional HTTP status, and allowlisted API error code. No raw body or credential is printed.

### Cleanup and SQL verification

After the single invocation, the existing marker-scoped Admin API cleanup verifies deletion of only the synthetic identity created for this run. The local recovery state remains until both the Admin API check and the operator's read-only database check are confirmed. If cleanup or confirmation fails, the run state is retained; use the existing, project-guarded `cleanup` command only after reviewing the run. Never delete an account based on its email appearance alone.

Before clearing the state, substitute the exact synthetic `user_id` from the private local recovery state into this query in the trusted Development SQL editor. Do not paste the identifier into logs or chat. The query checks only that user's Auth sessions and SAHA session-activity rows and performs no writes:

```sql
SELECT
  NOT EXISTS (
    SELECT 1 FROM auth.sessions
    WHERE user_id = '<SYNTHETIC_USER_UUID>'::uuid
  ) AS auth_sessions_absent,
  NOT EXISTS (
    SELECT 1 FROM app_private.session_activity
    WHERE user_id = '<SYNTHETIC_USER_UUID>'::uuid
  ) AS session_activity_absent;
```

Only type `PASS` at the harness prompt if both values are `true`. If the account was never created, no database query is needed. If output is unclear, EOF occurs, or either value is false, do not force-clear local recovery state.

The six booleans characterize the authenticated PostgREST request context only. They do not prove heartbeat insertion, session authorization, or that `auth.sessions` internals are a stable interface. The RPC's short-lived availability also allows authenticated callers to inspect these limited facts about their own context; remove the temporary RPC immediately after the single approved Development test using the separately approved removal procedure. This mode does not apply or remove migrations.

## Run markers and recovery

Before creating users, the harness persists a random run ID to `~/.saha/auth-poc/synthetic-users.json` (directory mode `0700`, file mode `0600`). Each identity receives server-side `app_metadata` with the fixed PoC marker and run ID. Recovery uses that metadata marker, verifies exact recorded identity ownership before deletion, and never deletes an account based only on email resemblance. Repeated cleanup is idempotent; uncertain ownership or partial deletion retains state and reports failure.

The state file is bound to the development project reference and URL. Cleanup rejects state created for another project, malformed state, and any production reference. It stores synthetic identifiers and observations only, never passwords or TOTP material.

## Supervised factor observation

During the approved run, the harness records only synthetic subject UUID, factor UUID, JWT `session_id`, `aal`, allowlisted `amr` method names, and a test label. It never stores or prints access/refresh tokens, passwords, OTP codes, TOTP secrets, or provisioning URIs during normal output. The JWT claims are locally decoded observations and are not independently signature-verified.

The operator must explicitly type `SHOW` to reveal a synthetic TOTP setup payload in the terminal. At the database checkpoints, the harness prints a read-only SQL query restricted to synthetic IDs and pauses until `OBSERVED` or explicit abort. EOF, interruption, or an unconfirmed observation retains local state for supervised cleanup. `aal2` alone does not prove an approved SAHA factor was used.

`auth.sessions` and `auth.mfa_factors` are internal Auth schema details, not stable public APIs. The PoC does not prove RLS, PostgREST, API, or Storage authorization. Phone Auth remains disabled. No production authorization may rely on these observations until separately designed and validated.
