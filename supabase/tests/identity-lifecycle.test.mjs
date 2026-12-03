import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';

const migration = readFileSync(
  new URL(
    '../migrations/202611200001_audited_identity_lifecycle.sql',
    import.meta.url,
  ),
  'utf8',
);
const integration = readFileSync(
  new URL('./identity_lifecycle.sql', import.meta.url),
  'utf8',
);
const legacyFixture = readFileSync(
  new URL('./identity_lifecycle_legacy_fixture.sql', import.meta.url),
  'utf8',
);
const concurrency = readFileSync(
  new URL('./identity_lifecycle_concurrency.sh', import.meta.url),
  'utf8',
);
const concurrencyFixture = readFileSync(
  new URL('./identity_lifecycle_concurrency_fixture.sql', import.meta.url),
  'utf8',
);
const migrationsReadme = readFileSync(
  new URL('../migrations/README.md', import.meta.url),
  'utf8',
);

test('history survives Auth deletion and is mutation guarded', () => {
  assert.match(
    migration,
    /CREATE TABLE app_private\.platform_role_history \([\s\S]*?subject_user_id uuid NOT NULL/,
  );
  assert.doesNotMatch(
    migration.match(
      /CREATE TABLE app_private\.platform_role_history \(([\s\S]*?)\n\);/,
    )?.[1] ?? '',
    /REFERENCES auth\.users/,
  );
  assert.match(
    migration,
    /event_type text NOT NULL CHECK \(event_type IN \('grant', 'revoke', 'handover', 'retirement'\)\)/,
  );
  assert.match(migration, /source_audit_event_id bigint/);
  assert.match(
    migration,
    /Platform role history is missing or ambiguous in audit_events/,
  );
  assert.match(migration, /legacy_audit_reconciled/);
  assert.doesNotMatch(
    migration,
    /UPDATE public\.platform_roles\s+SET operation_id/,
  );
  assert.match(
    migration,
    /BEFORE UPDATE OR DELETE ON app_private\.platform_role_history/,
  );
  assert.match(
    migration,
    /REVOKE ALL ON app_private\.platform_role_history[\s\S]*FROM PUBLIC, anon, authenticated, service_role/,
  );
});

test('retirement requires a recent active role-consistent session and approved verified TOTP', () => {
  const operation =
    migration.match(
      /CREATE OR REPLACE FUNCTION app_private\.prepare_super_admin_identity_retirement\([\s\S]*?\n\$\$;/,
    )?.[0] ?? '';
  assert.match(operation, /pg_advisory_xact_lock/);
  assert.match(operation, /active_admin_count <> 1/);
  assert.match(operation, /auth\.mfa_factors/);
  assert.match(operation, /auth\.sessions/);
  assert.match(operation, /approved\.factor_id/);
  assert.match(operation, /factor\.factor_type = 'totp'::auth\.factor_type/);
  assert.match(operation, /factor\.status = 'verified'::auth\.factor_status/);
  assert.match(operation, /session\.factor_id = approved\.factor_id/);
  assert.match(
    operation,
    /session\.created_at > statement_timestamp\(\) - interval '12 hours'/,
  );
  assert.match(
    operation,
    /activity\.last_seen_at > statement_timestamp\(\) - interval '15 minutes'/,
  );
  assert.match(operation, /activity\.revoked_at IS NULL/);
  assert.match(operation, /activity\.issued_at = session\.created_at/);
  assert.match(operation, /target_role_assignment_id/);
  assert.doesNotMatch(operation, /p_factor_id/);
  assert.match(
    operation,
    /successor_requires_recent_active_saha_session_and_approved_verified_totp/,
  );
  assert.match(
    integration,
    /pre-handover customer session gained Super Admin access/,
  );
  assert.match(
    integration,
    /fresh verified successor session failed factor-aware Super Admin authorization/,
  );
});

test('role deletion and lifecycle SQL interfaces remain unavailable to API roles', () => {
  assert.match(migration, /BEFORE DELETE ON public\.platform_roles/);
  assert.match(migration, /platform_role_delete_requires_lifecycle_operation/);
  assert.match(
    migration,
    /REVOKE ALL ON FUNCTION app_private\.prepare_super_admin_identity_retirement[\s\S]*FROM PUBLIC, anon, authenticated, service_role/,
  );
  assert.match(migration, /SET search_path = pg_catalog, app_private/);
  assert.match(
    migration,
    /REVOKE ALL ON app_private\.platform_role_history,[\s\S]*app_private\.identity_lifecycle_operations[\s\S]*FROM PUBLIC, anon, authenticated, service_role/,
  );
  assert.match(migration, /identity_lifecycle_operation_id/);
  assert.match(migration, /OLD\.operation_id IS DISTINCT FROM op_id/);
  assert.match(migration, /operation\.target_role_assignment_id = OLD\.id/);
  assert.match(migration, /OLD\.role <> 'super_admin'/);
  assert.match(
    integration,
    /operation targeting another identity deleted a role/,
  );
  assert.match(
    integration,
    /caller-supplied GUC without an operation deleted a role/,
  );
  assert.match(
    integration,
    /reused completed operation ID deleted an unrelated role/,
  );
  assert.match(integration, /direct Super Admin role revocation was accepted/);
  assert.match(
    integration,
    /venue membership revocation was blocked or not audited/,
  );
  assert.match(
    migration,
    /CREATE OR REPLACE FUNCTION app_private\.identity_has_auth_user_dependencies\(p_user_id uuid\)/,
  );
  assert.match(
    migration,
    /CREATE OR REPLACE FUNCTION app_private\.identity_has_restricting_auth_user_dependencies\(p_user_id uuid\)/,
  );
  assert.match(migration, /identity_has_auth_user_dependencies\(target_id\)/);
});

test('lifecycle migration uses table-scoped RLS instead of broad Auth trigger or BYPASSRLS grants', () => {
  assert.match(
    migration,
    /has_table_privilege\(current_user, 'auth\.users', 'REFERENCES'\)/,
  );
  assert.match(
    migration,
    /has_schema_privilege\(current_user, 'auth', 'USAGE'\)/,
  );
  assert.match(migration, /CREATE POLICY lifecycle_owner_operations_read/);
  assert.match(
    migration,
    /CREATE POLICY lifecycle_owner_approved_factor_insert/,
  );
  assert.match(
    migration,
    /CREATE POLICY lifecycle_owner_approved_factor_update/,
  );
  assert.doesNotMatch(
    migration,
    /has_table_privilege\(current_user, 'auth\.users', 'TRIGGER'\)/,
  );
  assert.doesNotMatch(migration, /rolbypassrls/);
  assert.match(
    integration,
    /lifecycle migration fixture unexpectedly grants TRIGGER/,
  );
  assert.match(
    integration,
    /lifecycle integration executor must not have BYPASSRLS/,
  );
  assert.match(legacyFixture, /legacy active admin grant/);
  assert.match(legacyFixture, /legacy admin revocation/);
  assert.match(concurrencyFixture, /concurrency-successor-a/);
});

test('recovery hashes cascade only after orphan preflight; attempts are archived first', () => {
  assert.match(
    migration,
    /Orphaned recovery-code hashes exist; review them before lifecycle migration/,
  );
  assert.match(
    migration,
    /FOREIGN KEY \(user_id\) REFERENCES auth\.users\(id\) ON DELETE CASCADE NOT VALID/,
  );
  assert.match(
    migration,
    /INSERT INTO app_private\.super_admin_recovery_attempt_history[\s\S]*FROM app_private\.super_admin_recovery_attempts attempt/,
  );
  assert.doesNotMatch(
    migration,
    /code_hash[^\n]*platform_role_history|password|phone_e164|totp_secret|jwt/i,
  );
});

test('SQL suite covers idempotency, denial, rollback, deletion and retained evidence', () => {
  for (const assertion of [
    'last-admin retirement without successor was accepted',
    'unapproved successor factor was accepted',
    'idempotent retry changed lifecycle stage',
    'operation ID reuse with another identity was accepted',
    'identity with venue membership was accepted for retirement',
    'unreviewed restrictive FK dependency was accepted',
    'failed operation did not resume safely',
    'authenticated direct role deletion unexpectedly succeeded',
    'Auth deletion left disposable recovery/session data',
    'durable history did not survive Auth deletion',
    'failed lifecycle SQL transaction left partial state',
  ])
    assert.ok(
      integration.includes(assertion),
      `missing SQL assertion: ${assertion}`,
    );
  assert.match(integration, /BEGIN;[\s\S]*ROLLBACK;/);
  assert.match(
    concurrency,
    /PGHOST must be an absolute local Unix-socket directory/,
  );
  assert.match(
    concurrency,
    /PGDATABASE must start with saha_identity_lifecycle_/,
  );
  assert.match(
    concurrency,
    /competing handovers did not yield exactly one winner/,
  );
  assert.match(concurrency, /one active successor/);
  for (const assertion of [
    'expired successor session was accepted',
    'idle successor session was accepted',
    'revoked successor session was accepted',
    'missing app activity was accepted',
    'missing Auth session was accepted',
    'future-dated Auth session was accepted',
  ])
    assert.ok(
      integration.includes(assertion),
      `missing session assertion: ${assertion}`,
    );
});

test('migration notes explain the operator and hosted-verification boundaries', () => {
  assert.match(
    migrationsReadme,
    /202611200001_audited_identity_lifecycle\.sql/,
  );
  assert.match(migrationsReadme, /cannot cryptographically verify/);
  assert.match(migrationsReadme, /Auth Admin API/);
});
