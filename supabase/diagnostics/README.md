# Temporary heartbeat claim diagnostic

`../migrations/202611190003_heartbeat_claim_diagnostic.sql` is a forward-only, temporary Development migration. It adds one zero-argument function in `public` so PostgREST can expose the call without exposing `app_private`. The function is `SECURITY DEFINER`, fixes `search_path`, accepts no caller-supplied identity, and returns six booleans only. It makes no writes and returns all false on an internal SQL error.

Do not apply it to Production. Do not apply it to Development until separately approved. The migration preflight requires the migration executor to bypass RLS and have SELECT on the Auth sessions and SAHA role tables. Only `authenticated` receives EXECUTE; the function also requires the trusted request role claim to be `authenticated` before reporting a matching Auth session or customer-role result.

## Result meanings and limits

| Boolean                        | Establishes                                                                                                                                                           | Does not establish                                                                          |
| ------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------- |
| `individual_subject_present`   | The individual `request.jwt.claim.sub` setting is nonempty.                                                                                                           | That it is valid or matches a user.                                                         |
| `json_subject_present`         | JSON claims contain a nonempty `sub`.                                                                                                                                 | That it is a valid UUID or matches the individual setting.                                  |
| `subject_sources_match`        | Both strings exist and are equal.                                                                                                                                     | That either is a valid user UUID or signed correctly; PostgREST performs JWT verification.  |
| `session_id_present_and_valid` | JSON claims contain a UUID-form session ID.                                                                                                                           | That a database session exists or remains active.                                           |
| `auth_session_matches`         | The derived UUID subject and session ID match an `auth.sessions` row.                                                                                                 | That the SAHA activity record exists or the session meets every age/inactivity policy.      |
| `would_resolve_customer`       | With an authenticated request and valid UUID subject/session claims, the user has no active Super Admin role or Venue Owner membership under current SAHA role rules. | That the session is active, the heartbeat insert succeeds, or any authorization is granted. |

The function exposes no raw claims, IDs, token contents, session metadata, or SQL error text. Each invocation reveals a few booleans about the caller's own authenticated context. Keep the diagnostic window short and remove it immediately after collecting results. A database failure returns six false values, so all-false cannot distinguish a genuine missing context from a caught SQL error.

## Expected local output tuples

Values are ordered as listed above (`individual`, `JSON`, `match`, `valid session UUID`, `Auth session match`, `customer role`):

- Valid synthetic customer request: `(true, true, true, true, true, true)`.
- Different individual and JSON subjects with a valid session UUID: `(true, true, false, true, false, false)`.
- Missing individual subject and malformed session UUID: `(false, true, false, false, false, false)`.
- Nonempty individual subject with malformed JSON claims: `(true, false, false, false, false, false)`.
- Valid Super Admin request: `(true, true, true, true, true, false)`.
- Non-authenticated request-role claim: subject/session syntax may be true, but Auth-session match and customer-role results must be false.
- Anonymous SQL/API role: invocation is denied by EXECUTE privilege; there is no result tuple.

## Local validation

Apply the normal Phase 1 migrations and fixture only to an isolated PostgreSQL 17 database, then apply the diagnostic migration and run `../tests/heartbeat_claim_diagnostic.sql`. This suite tests matching claims, mismatched/missing subject, malformed session ID, non-customer role, and anonymous EXECUTE denial. It does not emulate hosted PostgREST JWT claim injection.

## Controlled Development procedure (approval required)

1. Confirm the project reference is the dedicated Development project, and confirm the migration table does not already contain this migration.
2. Review the SQL and current privileges using read-only checks. Do not use Production credentials or a Production-linked CLI.
3. Obtain separate approval to apply this migration to Development.
4. Apply only migration `202611190003_heartbeat_claim_diagnostic.sql` with stop-on-error; do not apply unrelated pending migrations.
5. With a separately approved one-user synthetic heartbeat run, call the zero-argument diagnostic RPC using that user's JWT. Capture only the six booleans and sanitized HTTP status/code.
6. Immediately apply `202611190004_remove_heartbeat_claim_diagnostic.sql` (or the equivalent forward-only revoke/drop SQL), verify the function is absent and PostgREST schema cache has reloaded.
7. Verify no Auth users/sessions or `session_activity` records remain for the synthetic run.

The removal file is outside `supabase/migrations` intentionally: it must not be applied in the same CLI batch as installation. Once the diagnostic is used, record the removal as a normal later forward migration if the project's migration workflow requires tracking it.

The one-time hosted subject diagnostic has now been completed. New local migration `202611190005_resolve_authenticated_jwt_subject.sql` also revokes and drops this RPC so a separately approved Development deployment of that migration removes the temporary public endpoint. Do not run the standalone removal script in addition if migration 005 has already been applied; verify the function is absent after deployment.
