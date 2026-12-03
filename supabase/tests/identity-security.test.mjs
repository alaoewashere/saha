import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';

const read = (path) => readFileSync(new URL(path, import.meta.url), 'utf8');
const migration = read(
  '../migrations/202611180001_phase1_identity_foundation.sql',
);
const factorMigration = read(
  '../migrations/202611190001_super_admin_approved_factor_authorization.sql',
);
const accessCodeMigration = read(
  '../migrations/202611200004_super_admin_access_codes.sql',
);
const accessCodeSqlTest = read('./super_admin_access_codes.sql');
const heartbeatMigration = read(
  '../migrations/202611190002_expose_session_heartbeat_rpc.sql',
);
const heartbeatDiagnosticMigration = read(
  '../migrations/202611190003_heartbeat_claim_diagnostic.sql',
);
const jwtSubjectMigration = read(
  '../migrations/202611190005_resolve_authenticated_jwt_subject.sql',
);
const heartbeatDiagnosticRemoval = read(
  '../diagnostics/202611190004_remove_heartbeat_claim_diagnostic.sql',
);
const heartbeatDiagnosticSqlTest = read('./heartbeat_claim_diagnostic.sql');
const jwtSubjectSqlTest = read('./hosted_jwt_subject_resolution.sql');
const eventTriggerMigration = read(
  '../migrations/202611180002_restrict_rls_event_trigger_rpc.sql',
);
const sqlIntegration = read('./phase1_identity_security.sql');
const factorSqlIntegration = read('./super_admin_factor_authorization.sql');
const authFixture = read('./phase1_auth_fixture.sql');
const adminLayout = read(
  '../../apps/admin-web/app/[locale]/admin/(protected)/layout.tsx',
);
const adminLogin = read(
  '../../apps/admin-web/app/[locale]/admin/login/sign-in.tsx',
);
const adminProxy = read('../../apps/admin-web/proxy.ts');
const adminHeartbeat = read(
  '../../apps/admin-web/components/session-heartbeat.tsx',
);
const recoveryRoute = read(
  '../../apps/admin-web/app/api/admin/recovery-code/route.ts',
);
const enrollmentRoute = read(
  '../../apps/admin-web/app/api/admin/mfa/enroll/route.ts',
);
const enrollmentVerifyRoute = read(
  '../../apps/admin-web/app/api/admin/mfa/verify-enrollment/route.ts',
);
const recoveryCodesRoute = read(
  '../../apps/admin-web/app/api/admin/recovery-codes/route.ts',
);
const mfaWorkflowGate = read('../../apps/admin-web/lib/mfa-workflow-gate.ts');
const adminServerClient = read('../../apps/admin-web/lib/supabase/server.ts');
const ownerPage = read('../../apps/owner-web/app/[locale]/dashboard/page.tsx');
const ownerProxy = read('../../apps/owner-web/proxy.ts');
const ownerHeartbeat = read(
  '../../apps/owner-web/components/session-heartbeat.tsx',
);
const customerApp = read('../../apps/customer/lib/main.dart');
const smsHook = read('../functions/auth-send-sms/index.ts');
const supabaseConfig = read('../config.toml');

test('schema aligns profiles, role names, audit context, and independent fields', () => {
  assert.match(
    migration,
    /user_id uuid PRIMARY KEY REFERENCES auth\.users\(id\) ON DELETE CASCADE/,
  );
  for (const field of [
    'phone_e164',
    'phone_verified_at',
    'locale',
    'deleted_at',
  ])
    assert.match(migration, new RegExp(`\\b${field}\\b`));
  assert.match(migration, /role text NOT NULL CHECK \(role = 'venue_admin'\)/);
  assert.doesNotMatch(migration, /role = 'venue_owner'/);
  for (const field of [
    'actor_role',
    'venue_id uuid REFERENCES public.venues',
    'evidence_refs',
    'request_id',
    'operation_id',
  ])
    assert.match(
      migration,
      new RegExp(field.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')),
    );
  assert.match(
    migration,
    /UNIQUE INDEX IF NOT EXISTS venue_memberships_one_active_owner\s+ON public\.venue_memberships \(venue_id\) WHERE revoked_at IS NULL/,
  );
  assert.match(
    migration,
    /FOREIGN KEY \(city_id, market_id\) REFERENCES public\.cities\(id, market_id\)/,
  );
  assert.match(
    migration,
    /CREATE POLICY venues_assigned_owner_read[\s\S]*app_private\.owns_venue\(id\)/,
  );
  assert.doesNotMatch(
    migration,
    /user_id = app_private\.current_actor_id\(\) OR app_private\.is_super_admin\(\)/,
  );
});

test('Auth migration preflights required managed-table privileges', () => {
  assert.match(
    migration,
    /has_schema_privilege\(current_user, 'auth', 'USAGE'\)/,
  );
  assert.match(
    migration,
    /has_table_privilege\(current_user, 'auth\.users', 'REFERENCES'\)/,
  );
  assert.match(
    migration,
    /has_table_privilege\(current_user, 'auth\.users', 'TRIGGER'\)/,
  );
  assert.match(
    migration,
    /Migration role requires USAGE on auth and REFERENCES\/TRIGGER on auth\.users/,
  );
  assert.match(
    factorMigration,
    /has_schema_privilege\(current_user, 'auth', 'USAGE'\)/,
  );
  assert.match(
    factorMigration,
    /has_table_privilege\(current_user, 'auth\.sessions', 'SELECT'\)/,
  );
  assert.match(
    factorMigration,
    /has_table_privilege\(current_user, 'auth\.mfa_factors', 'SELECT'\)/,
  );
  assert.match(
    factorMigration,
    /has_type_privilege\(current_user, 'auth\.factor_type', 'USAGE'\)/,
  );
  assert.match(
    factorMigration,
    /has_type_privilege\(current_user, 'auth\.factor_status', 'USAGE'\)/,
  );
});

test('effective grants and future default ACLs are explicitly least privilege', () => {
  assert.match(migration, /FROM PUBLIC, anon, authenticated, service_role/);
  assert.match(
    migration,
    /REVOKE ALL PRIVILEGES ON TABLES FROM PUBLIC, anon, authenticated, service_role/,
  );
  assert.match(
    migration,
    /REVOKE ALL PRIVILEGES ON SEQUENCES FROM PUBLIC, anon, authenticated, service_role/,
  );
  assert.match(
    migration,
    /REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC, anon, authenticated, service_role/,
  );
  assert.match(
    migration,
    /GRANT EXECUTE ON FUNCTION public\.authorize_saha_sms_send\(text\) TO service_role/,
  );
  assert.match(
    migration,
    /GRANT EXECUTE ON FUNCTION public\.replace_super_admin_recovery_codes\(text\[\]\), public\.consume_super_admin_recovery_code\(text\) TO authenticated/,
  );
  assert.doesNotMatch(
    migration,
    /GRANT EXECUTE ON FUNCTION public\.(?:consume_super_admin_recovery_code|replace_super_admin_recovery_codes)[^;]*TO anon/,
  );
  assert.match(
    sqlIntegration,
    /has_table_privilege\('anon', 'public\.platform_roles', 'TRUNCATE'\)/,
  );
  assert.match(sqlIntegration, /pg_default_acl/);
});

test('security-definer functions pin search_path and session limits reach RLS', () => {
  const securityDefinerBlocks =
    migration.match(/CREATE OR REPLACE FUNCTION[\s\S]*?\$\$;/g) ?? [];
  for (const block of securityDefinerBlocks.filter((item) =>
    /SECURITY DEFINER/.test(item),
  ))
    assert.match(block, /SET search_path = pg_catalog(?:, app_private)?/);
  assert.match(migration, /WHEN 'super_admin' THEN interval '12 hours'/);
  assert.match(migration, /WHEN 'super_admin' THEN interval '15 minutes'/);
  assert.match(migration, /WHEN 'venue_admin' THEN interval '24 hours'/);
  assert.match(migration, /ELSE interval '30 days'/);
  assert.match(
    migration,
    /NEW\.encrypted_password IS DISTINCT FROM OLD\.encrypted_password/,
  );
  assert.match(
    migration,
    /UPDATE app_private\.session_activity SET revoked_at/,
  );
  assert.match(adminProxy, /touch_current_session/);
  assert.match(adminHeartbeat, /pointerdown/);
  assert.match(read('../../apps/owner-web/app/[locale]/dashboard/layout.tsx'), /touch_current_session/);
  assert.match(ownerHeartbeat, /touch_current_session/);
  assert.match(
    migration,
    /CREATE OR REPLACE FUNCTION app_private\.touch_current_session\(\)[\s\S]*?SECURITY DEFINER[\s\S]*?ON CONFLICT \(session_id\)[\s\S]*?revoked_at IS NULL/,
  );
  assert.match(
    migration,
    /GRANT EXECUTE ON FUNCTION app_private\.touch_current_session\(\) TO authenticated/,
  );
  assert.doesNotMatch(
    migration,
    /CREATE OR REPLACE FUNCTION public\.touch_current_session/,
  );
  assert.match(supabaseConfig, /schemas = \["public", "graphql_public"\]/);
  assert.match(
    factorSqlIntegration,
    /unapproved-factor session was not registered for heartbeat/,
  );
  assert.match(
    factorSqlIntegration,
    /first registration revived an over-age Super Admin Auth session/,
  );
  assert.match(
    factorSqlIntegration,
    /revoked session was refreshed or authorized/,
  );
  assert.match(
    factorSqlIntegration,
    /role promotion plus AAL2 bypassed approved-factor authorization/,
  );
  assert.match(
    factorSqlIntegration,
    /role downgrade reused old Super Admin session activity/,
  );
  assert.match(supabaseConfig, /timebox = "720h"/);
});

test('recovery codes are hashed, atomic, rate limited, monitored, and grant only enrollment', () => {
  assert.match(
    migration,
    /COALESCE\(array_length\(code_hashes, 1\), 0\) <> 10/,
  );
  assert.match(migration, /c\.used_at IS NULL/);
  assert.match(
    migration,
    /pg_advisory_xact_lock\(hashtextextended\(actor::text, 0\)\)/,
  );
  assert.match(migration, /recent_failures >= 5/);
  assert.match(migration, /interval '15 minutes'/);
  assert.match(migration, /super_admin\.recovery_code\.failed/);
  assert.match(migration, /super_admin_factor_enrollment_grants/);
  assert.match(recoveryRoute, /accepted !== true/);
  assert.match(recoveryRoute, /p_code_hash: codeHash/);
  assert.match(enrollmentRoute, /begin_super_admin_factor_enrollment/);
  assert.match(enrollmentRoute, /initial_bootstrap/);
  assert.match(enrollmentVerifyRoute, /revoke_other_app_sessions/);
  assert.match(enrollmentVerifyRoute, /signOut\(\{\s*scope: 'others',?\s*\}\)/);
  assert.doesNotMatch(adminLogin, /\.auth\.mfa\.enroll\(/);
  assert.doesNotMatch(adminLogin, /Enroll or replace TOTP/);
  assert.match(supabaseConfig, /enroll_enabled = false/);
  assert.match(sqlIntegration, /replayed recovery code was accepted/);
  assert.match(sqlIntegration, /enrollment grant was reusable/);
});

test('SMS hook authenticates Supabase, uses keyed phone hashes, and enforces send throttles', () => {
  assert.match(smsHook, /webhook-signature/);
  assert.match(smsHook, /HMAC/);
  assert.match(smsHook, /SAHA_SMS_RATE_LIMIT_HMAC_KEY/);
  assert.match(smsHook, /SUPABASE_SERVICE_ROLE_KEY/);
  assert.match(smsHook, /authorize_saha_sms_send/);
  assert.doesNotMatch(smsHook, /console\.(?:log|error).*otp/i);
  assert.match(migration, /interval '60 seconds'/);
  assert.match(migration, /existing\.sent_count >= 5/);
  assert.match(supabaseConfig, /max_frequency = "60s"/);
});

test('clients use scoped Auth, and PostgreSQL negative tests cover cross-owner access', () => {
  assert.doesNotMatch(adminLayout, /getAuthenticatorAssuranceLevel|aal2/);
  assert.match(
    accessCodeMigration,
    /app_private\.super_admin_access_code_sessions/,
  );
  assert.match(accessCodeMigration, /purpose = 'admin'/);
  assert.match(
    accessCodeMigration,
    /current_session_is_active\('super_admin'\)/,
  );
  assert.match(
    accessCodeSqlTest,
    /password-only Super Admin access was granted/,
  );
  assert.match(accessCodeSqlTest, /AAL1/);
  assert.match(ownerPage, /supabase\.auth\.getUser\(\)/);
  assert.match(ownerPage, /\.from\('venue_memberships'\)/);
  for (const source of [adminLayout, adminLogin, ownerPage, customerApp])
    assert.doesNotMatch(
      source,
      /SERVICE_ROLE|service_role|SUPABASE_SERVICE_ROLE_KEY/i,
    );
  assert.match(sqlIntegration, /owner can read another owner field/);
  assert.match(
    sqlIntegration,
    /authenticated client can grant venue membership/,
  );
  assert.match(sqlIntegration, /AAL1 owner escalated to Super Admin/);
});

test('access-code migration replaces TOTP only for Super Admin data authorization', () => {
  assert.match(
    accessCodeMigration,
    /extensions\.crypt\(p_codes\[1\],\s*extensions\.gen_salt\('bf',\s*12\)\)/,
  );
  assert.match(accessCodeMigration, /cardinality\(p_codes\) <> 3/);
  assert.match(accessCodeMigration, /random|gen_salt\('bf',\s*12\)/i);
  assert.match(accessCodeMigration, /auth_session_id = auth_session/);
  assert.match(accessCodeMigration, /locked_until/);
  assert.match(
    accessCodeMigration,
    /Serialize verification with code rotation, logout, bootstrap and handover/,
  );
  assert.match(accessCodeMigration, /failed_attempts \+ 1 >= 5/);
  assert.match(accessCodeMigration, /interval '15 minutes'/);
  assert.match(accessCodeMigration, /expires_at > statement_timestamp\(\)/);
  assert.match(accessCodeMigration, /rotate_super_admin_access_codes/);
  assert.match(
    accessCodeMigration,
    /revoke_current_super_admin_access_code_session/,
  );
  assert.match(
    accessCodeMigration,
    /successor_requires_fresh_active_auth_session_and_access_code_proof/,
  );
  assert.match(accessCodeMigration, /successor_access_codes_replaced/);
  assert.match(
    accessCodeMigration,
    /revoke_reason = 'handover completed; a fresh Auth session must re-verify a code'/,
  );
  const codePredicate = accessCodeMigration.match(
    /CREATE OR REPLACE FUNCTION app_private\.is_super_admin\(\)[\s\S]*?\n\$\$;/,
  )?.[0];
  assert.ok(codePredicate);
  assert.doesNotMatch(
    codePredicate,
    /current_aal2|aal2|factor_matches|auth\.mfa_factors/i,
  );
  assert.match(
    accessCodeMigration,
    /legacy Super Admin TOTP\/recovery RPCs remain reachable/,
  );
  assert.match(
    accessCodeSqlTest,
    /another user used the Super Admin access code/,
  );
  assert.match(
    accessCodeSqlTest,
    /revoked Super Admin role retained authorization/,
  );
  assert.match(
    accessCodeSqlTest,
    /code authorization leaked to another Auth session/,
  );
  assert.match(accessCodeSqlTest, /brute-force lockout was not recorded/);
  assert.match(accessCodeSqlTest, /old code survived rotation/);
  assert.match(
    accessCodeSqlTest,
    /handover did not preserve sole-role and session invariants/,
  );
});

test('approved-factor registry and helper fail closed with least-privilege ownership', () => {
  assert.match(
    factorMigration,
    /CREATE TABLE app_private\.super_admin_approved_factors/,
  );
  assert.match(factorMigration, /super_admin_one_active_approved_factor/);
  assert.match(factorMigration, /super_admin_active_factor_has_one_owner/);
  assert.match(factorMigration, /FORCE ROW LEVEL SECURITY/);
  assert.match(
    factorMigration,
    /CREATE POLICY approved_factor_authorizer_read[\s\S]*TO saha_factor_authorizer/,
  );
  assert.match(
    factorMigration,
    /CREATE ROLE saha_factor_authorizer NOLOGIN NOBYPASSRLS NOINHERIT/,
  );
  assert.match(
    factorMigration,
    /ALTER FUNCTION app_private\.is_super_admin\(\) OWNER TO saha_factor_authorizer/,
  );
  assert.match(factorMigration, /SET search_path = pg_catalog, app_private/);
  assert.match(
    factorMigration,
    /super_admin_factor_matches\(actor, session_id, approved\.factor_id\)/,
  );
  const factorAwarePredicate = factorMigration.match(
    /CREATE OR REPLACE FUNCTION app_private\.is_super_admin\(\)[\s\S]*?\n\$\$;/,
  )?.[0];
  assert.ok(factorAwarePredicate, 'factor-aware predicate exists');
  assert.doesNotMatch(
    factorAwarePredicate,
    /FROM auth\.sessions|FROM auth\.mfa_factors/,
    'restricted helper role must not directly query managed Auth tables',
  );
  assert.match(
    factorMigration,
    /f\.factor_type = 'totp'::auth\.factor_type[\s\S]*f\.status = 'verified'::auth\.factor_status/,
  );
  assert.doesNotMatch(
    factorMigration,
    /GRANT SELECT[^;]*auth\.(?:sessions|mfa_factors)/,
  );
  assert.match(
    factorMigration,
    /GRANT saha_factor_authorizer TO postgres[\s\S]*GRANT CREATE ON SCHEMA app_private TO saha_factor_authorizer;[\s\S]*ALTER FUNCTION app_private\.is_super_admin\(\) OWNER TO saha_factor_authorizer;[\s\S]*REVOKE CREATE ON SCHEMA app_private FROM saha_factor_authorizer;[\s\S]*REVOKE saha_factor_authorizer FROM postgres;/,
  );
  assert.match(
    factorMigration,
    /SECURITY DEFINER[\s\S]*SET search_path = pg_catalog[\s\S]*FROM auth\.sessions s[\s\S]*JOIN auth\.mfa_factors f/,
  );
  assert.match(
    factorMigration,
    /REVOKE ALL ON FUNCTION app_private\.super_admin_factor_matches\(uuid, uuid, uuid\)[\s\S]*FROM PUBLIC, anon, authenticated, service_role/,
  );
  assert.match(
    factorMigration,
    /NOT EXISTS \([\s\S]*attname = 'factor_type'[\s\S]*to_regtype\('auth\.factor_type'\)/,
  );
  assert.match(
    factorMigration,
    /NOT EXISTS \([\s\S]*attname = 'status'[\s\S]*to_regtype\('auth\.factor_status'\)/,
  );
  assert.match(factorMigration, /attname = 'created_at'[\s\S]*timestamptz/);
  assert.match(
    eventTriggerMigration,
    /REVOKE EXECUTE ON FUNCTION public\.rls_auto_enable\(\)[\s\S]*has_function_privilege/,
  );
  assert.match(factorSqlIntegration, /rls_event_trigger_probe/);
  assert.match(authFixture, /factor_type AS ENUM/);
  assert.match(authFixture, /factor_status AS ENUM/);
  assert.match(
    authFixture,
    /does not own the managed tables and cannot pass these grants onward/,
  );
  assert.match(factorMigration, /WHEN OTHERS THEN[\s\S]*RETURN false/);
  assert.match(
    factorMigration,
    /REVOKE ALL ON app_private\.super_admin_approved_factors[\s\S]*anon, authenticated, service_role/,
  );
  assert.match(
    factorMigration,
    /DROP POLICY roles_admin_read[\s\S]*TO authenticated USING \(app_private\.is_super_admin\(\)\)/,
  );
  assert.match(
    factorSqlIntegration,
    /unapproved factor gained access despite AAL2/,
  );
  assert.match(
    factorSqlIntegration,
    /missing approved-factor record did not deny access/,
  );
  assert.match(
    factorSqlIntegration,
    /cross-user factor ownership mismatch was accepted/,
  );
  assert.match(factorSqlIntegration, /unenrolled factor was accepted/);
  assert.match(
    factorSqlIntegration,
    /revoked session was refreshed or authorized/,
  );
  assert.match(
    factorSqlIntegration,
    /stale JWT after sign-out retained Super Admin access/,
  );
  assert.match(factorSqlIntegration, /direct PostgREST-style RLS read/);
  assert.match(factorSqlIntegration, /AAL2 without any session factor/);
  assert.match(factorSqlIntegration, /matching unverified factor/);
  assert.match(factorSqlIntegration, /revoked approved-factor record/);
  assert.match(factorSqlIntegration, /mismatched request subject/);
  assert.match(factorSqlIntegration, /missing session ID/);
  assert.match(factorSqlIntegration, /malformed session ID/);
  assert.match(
    factorSqlIntegration,
    /unexpectedly executed registry statement/,
  );
  assert.match(migration, /is_super_admin\(\)/);
  assert.match(migration, /app_private\.is_super_admin\(\)/);
});

test('Super Admin enrollment and recovery remain server-disabled and client-safe', () => {
  assert.match(
    mfaWorkflowGate,
    /mfaEnrollmentAndRecoveryEnabled:\s*boolean\s*=\s*false/,
  );
  for (const route of [
    enrollmentRoute,
    enrollmentVerifyRoute,
    recoveryRoute,
    recoveryCodesRoute,
  ]) {
    const disabledGuard = route.indexOf(
      'if (!mfaEnrollmentAndRecoveryEnabled)',
    );
    const firstSensitiveAction = Math.min(
      ...[
        route.indexOf('.auth.mfa.enroll('),
        route.indexOf('.auth.mfa.verify('),
        route.indexOf('.auth.mfa.unenroll('),
        route.indexOf('consume_super_admin_recovery_code'),
        route.indexOf('replace_super_admin_recovery_codes'),
      ].filter((position) => position >= 0),
    );
    assert.notEqual(disabledGuard, -1, 'route has server-side disabled gate');
    assert.ok(
      firstSensitiveAction > disabledGuard,
      'gate precedes MFA mutation',
    );
    assert.match(route, /status:\s*503/);
  }
  assert.match(adminServerClient, /NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY/);
  for (const source of [adminServerClient, adminProxy, adminLayout, adminLogin])
    assert.doesNotMatch(
      source,
      /SUPABASE_SECRET_KEY|SUPABASE_SERVICE_ROLE_KEY|service_role|sb_secret_/i,
    );
  assert.match(adminLayout, /supabase\.auth\.getUser\(\)/);
  assert.match(adminLayout, /isAuthorizedAdminSession\(/);
  assert.doesNotMatch(adminLayout, /getAuthenticatorAssuranceLevel|aal2/);
  assert.match(adminLayout, /from\('platform_roles'\)/);
  assert.match(
    factorMigration,
    /CREATE POLICY roles_admin_read[\s\S]*app_private\.is_super_admin\(\)/,
  );
  assert.doesNotMatch(supabaseConfig, /schemas\s*=\s*\[[^\]]*app_private/);
});

test('a revoked Super Admin role row prevents synthetic Auth-user cleanup', () => {
  assert.match(
    migration,
    /CREATE TABLE IF NOT EXISTS public\.platform_roles \([\s\S]*?user_id uuid NOT NULL REFERENCES auth\.users\(id\) ON DELETE RESTRICT/,
  );
  assert.match(migration, /platform_role_grants_are_append_only/);
  assert.match(
    migration,
    /CREATE TRIGGER audit_platform_role_change AFTER INSERT OR UPDATE ON public\.platform_roles/,
  );
  assert.match(
    factorSqlIntegration,
    /cleanup restriction regression test[\s\S]*?Auth user deletion ignored the retained revoked platform role/,
  );
});

test('public heartbeat RPC is authenticated-only and delegates without identity inputs', () => {
  assert.match(
    heartbeatMigration,
    /CREATE OR REPLACE FUNCTION public\.touch_current_session\(\)[\s\S]*?SECURITY INVOKER[\s\S]*?SET search_path = pg_catalog[\s\S]*?SELECT app_private\.touch_current_session\(\)/,
  );
  assert.match(
    heartbeatMigration,
    /REVOKE ALL ON FUNCTION public\.touch_current_session\(\)\s+FROM PUBLIC, anon, authenticated, service_role;[\s\S]*GRANT EXECUTE ON FUNCTION public\.touch_current_session\(\) TO authenticated;/,
  );
  assert.match(heartbeatMigration, /NOTIFY pgrst, 'reload schema'/);
  assert.match(supabaseConfig, /schemas = \["public", "graphql_public"\]/);
  assert.doesNotMatch(heartbeatMigration, /GRANT USAGE ON SCHEMA app_private/);
  assert.match(factorSqlIntegration, /anonymous caller executed heartbeat RPC/);
  assert.match(
    factorSqlIntegration,
    /service_role executed user heartbeat RPC/,
  );
  assert.match(
    factorSqlIntegration,
    /public heartbeat wrapper has unsafe grants or caller-controlled parameters/,
  );
  assert.match(factorSqlIntegration, /public\.touch_current_session\(\)/);
});

test('heartbeat claim-path and exception masking limitations remain explicit', () => {
  const currentActor = migration.match(
    /CREATE OR REPLACE FUNCTION app_private\.current_actor_id\(\)[\s\S]*?\n\$\$;/,
  )?.[0];
  const touch = migration.match(
    /CREATE OR REPLACE FUNCTION app_private\.touch_current_session\(\)[\s\S]*?\n\$\$;/,
  )?.[0];
  assert.ok(currentActor);
  assert.ok(touch);
  assert.match(
    currentActor,
    /current_setting\('request\.jwt\.claim\.sub', true\)/,
  );
  assert.doesNotMatch(
    currentActor,
    /auth\.uid\(|auth\.jwt\(|request\.jwt\.claims/,
  );
  assert.match(touch, /current_setting\('request\.jwt\.claims', true\)/);
  assert.match(touch, /claims\s*->>\s*'session_id'/);
  assert.match(touch, /EXCEPTION WHEN others THEN RETURN false/);
  assert.match(
    authFixture,
    /auth\.sessions[\s\S]*?factor_id uuid[\s\S]*?created_at timestamptz NOT NULL/,
  );
  assert.doesNotMatch(authFixture, /CREATE FUNCTION auth\.(?:uid|jwt)\(/);
  assert.match(
    sqlIntegration,
    /set_config\('request\.jwt\.claim\.sub',[\s\S]*?set_config\('request\.jwt\.claims'/,
  );
});

test('temporary heartbeat diagnostic is boolean-only, authenticated-only, and removable', () => {
  assert.match(
    heartbeatDiagnosticMigration,
    /FUNCTION public\.saha_heartbeat_claim_diagnostic\(\)[\s\S]*?RETURNS TABLE \([\s\S]*?individual_subject_present boolean[\s\S]*?would_resolve_customer boolean[\s\S]*?SECURITY DEFINER[\s\S]*?SET search_path = pg_catalog/,
  );
  assert.match(
    heartbeatDiagnosticMigration,
    /REVOKE ALL ON FUNCTION public\.saha_heartbeat_claim_diagnostic\(\)[\s\S]*?FROM PUBLIC, anon, authenticated, service_role;[\s\S]*?GRANT EXECUTE ON FUNCTION public\.saha_heartbeat_claim_diagnostic\(\)[\s\S]*?TO authenticated;/,
  );
  assert.match(
    heartbeatDiagnosticMigration,
    /current_setting\('request\.jwt\.claim\.sub'/,
  );
  assert.match(
    heartbeatDiagnosticMigration,
    /current_setting\('request\.jwt\.claims'/,
  );
  assert.match(
    heartbeatDiagnosticMigration,
    /EXCEPTION WHEN others THEN[\s\S]*?would_resolve_customer := false;[\s\S]*?RETURN NEXT/,
  );
  assert.doesNotMatch(
    heartbeatDiagnosticMigration,
    /app_private\s*,?\s*TO|GRANT .*SCHEMA app_private/,
  );
  assert.doesNotMatch(
    heartbeatDiagnosticMigration,
    /p_(?:user|session|factor)_id/i,
  );
  assert.match(
    heartbeatDiagnosticRemoval,
    /REVOKE ALL[\s\S]*?DROP FUNCTION public\.saha_heartbeat_claim_diagnostic\(\)/,
  );
  for (const scenario of [
    'matching customer request context was not diagnosed',
    'mismatched subject sources were not rejected',
    'missing subject or invalid session ID was not rejected',
    'non-customer role was diagnosed as customer',
    'anonymous caller executed heartbeat diagnostic',
  ])
    assert.ok(heartbeatDiagnosticSqlTest.includes(scenario));
});

test('hosted JWT subject fix uses verified JSON claims, rejects conflicts, and removes the temporary RPC', () => {
  assert.match(
    jwtSubjectMigration,
    /CREATE OR REPLACE FUNCTION app_private\.current_actor_id\(\)[\s\S]*?SET search_path = pg_catalog[\s\S]*?request\.jwt\.claim\.sub[\s\S]*?request\.jwt\.claims[\s\S]*?RETURN json_sub::uuid[\s\S]*?EXCEPTION WHEN OTHERS[\s\S]*?RETURN NULL;/,
  );
  assert.match(
    jwtSubjectMigration,
    /claims ->> 'role' IS DISTINCT FROM 'authenticated'/,
  );
  assert.match(
    jwtSubjectMigration,
    /request_role IS NOT NULL AND request_role <> 'authenticated'/,
  );
  assert.match(
    jwtSubjectMigration,
    /individual_sub IS NOT NULL AND individual_sub <> json_sub/,
  );
  assert.match(jwtSubjectMigration, /json_sub !~\* '\^\[0-9a-f\]/);
  assert.match(
    jwtSubjectMigration,
    /to_regprocedure\('public\.saha_heartbeat_claim_diagnostic\(\)'\)[\s\S]*?REVOKE ALL[\s\S]*?DROP FUNCTION public\.saha_heartbeat_claim_diagnostic\(\)/,
  );
  assert.match(jwtSubjectSqlTest, /request\.jwt\.claim\.sub', '', true/);
  assert.match(jwtSubjectSqlTest, /mismatched individual and JSON subjects/);
  assert.match(jwtSubjectSqlTest, /malformed JSON claims/);
  assert.match(jwtSubjectSqlTest, /missing JSON subject/);
  assert.match(jwtSubjectSqlTest, /malformed subject UUID/);
  assert.match(
    jwtSubjectSqlTest,
    /JSON-only Super Admin with approved verified TOTP/,
  );
  assert.match(jwtSubjectSqlTest, /AAL2 session with unapproved TOTP factor/);
  assert.match(
    jwtSubjectSqlTest,
    /temporary public claim diagnostic was not removed/,
  );
});
