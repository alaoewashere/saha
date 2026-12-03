import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const migration = readFileSync(
  new URL(
    '../migrations/202611210001_saha_initial_foundation.sql',
    import.meta.url,
  ),
  'utf8',
);
const supabaseConfig = readFileSync(
  new URL('../config.toml', import.meta.url),
  'utf8',
);

test('fresh baseline fails closed on wrong executor, incompatible Auth setup, or existing SAHA schema', () => {
  assert.match(migration, /current_user\s*<>\s*'postgres'/);
  assert.match(migration, /server_version_num.*150000/s);
  assert.match(migration, /auth\.users/);
  assert.match(migration, /auth\.sessions/);
  assert.match(migration, /extensions\.crypt/);
  assert.match(migration, /app_private already exists/);
  assert.doesNotMatch(
    migration,
    /has_table_privilege\(current_user,'auth\.users','TRIGGER'\)/,
  );
  assert.doesNotMatch(migration, /CREATE TRIGGER[^;]*ON auth\.users/i);
  assert.match(migration, /public\.venue_memberships.*IS NOT NULL/s);
});

test('foundation creates only Phase 1 identity and venue-onboarding objects', () => {
  for (const object of [
    'public.markets',
    'public.cities',
    'public.profiles',
    'public.platform_roles',
    'public.venue_applications',
    'public.venues',
    'public.venue_memberships',
    'public.audit_events',
    'app_private.session_activity',
    'app_private.super_admin_access_code_sets',
  ])
    assert.ok(
      migration.includes(`CREATE TABLE ${object}`),
      `missing ${object}`,
    );
  assert.doesNotMatch(
    migration,
    /CREATE TABLE public\.(bookings|subscriptions|booking_receipts)\b/i,
  );
  assert.doesNotMatch(
    migration,
    /\bDROP\s+(TABLE|SCHEMA|POLICY|FUNCTION|TRIGGER)\b/i,
  );
  assert.doesNotMatch(migration, /ALTER\s+TABLE\s+(auth|storage|realtime)\./i);
});

test('public application tables enable RLS and expose only least-privilege reads', () => {
  for (const table of [
    'markets',
    'cities',
    'profiles',
    'platform_roles',
    'venue_memberships',
    'venue_applications',
    'venues',
    'audit_events',
  ])
    assert.match(
      migration,
      new RegExp(`ALTER TABLE public\\.${table} ENABLE ROW LEVEL SECURITY`),
    );
  assert.match(
    migration,
    /REVOKE ALL ON public\.markets[\s\S]*FROM PUBLIC,anon,authenticated,service_role/,
  );
  assert.match(
    migration,
    /GRANT SELECT ON public\.markets,public\.cities,public\.venues TO anon,authenticated/,
  );
  assert.match(
    migration,
    /venues_authenticated_read[\s\S]*is_active_owner_session\(\).*owns_venue/s,
  );
  assert.match(
    migration,
    /memberships_self_or_admin_read[\s\S]*is_active_owner_session/s,
  );
  for (const table of [
    'session_activity',
    'super_admin_access_code_sets',
    'super_admin_access_code_sessions',
    'super_admin_access_code_attempts',
  ])
    assert.match(
      migration,
      new RegExp(
        `ALTER TABLE app_private\\.${table} ENABLE ROW LEVEL SECURITY`,
      ),
    );
});

test('every migration function pins search_path and the private schema stays unexposed', () => {
  const headers = [
    ...migration.matchAll(/CREATE FUNCTION\s+[\s\S]*?AS\s+\$\$/gi),
  ];
  assert.ok(headers.length >= 20, 'expected the baseline helper/RPC functions');
  for (const [header] of headers)
    assert.match(header, /SET search_path\s*=\s*pg_catalog(?:\s*,|\s+AS)/i);
  assert.match(
    supabaseConfig,
    /schemas\s*=\s*\["public",\s*"graphql_public"\]/,
  );
  assert.match(
    migration,
    /REVOKE ALL ON SCHEMA app_private FROM PUBLIC, anon, authenticated, service_role/,
  );
});

test('Super Admin access codes are hashed, session-bound, throttled, and not represented as AAL2', () => {
  assert.match(
    migration,
    /crypt\(p_codes\[1\],extensions\.gen_salt\('bf',12\)\)/,
  );
  assert.match(migration, /c !~ '\^\[A-Za-z0-9_-\]\{43\}\$'/);
  assert.match(migration, /auth_session_id uuid NOT NULL/);
  assert.match(migration, /c\.auth_session_id=s\.id/);
  assert.match(migration, /pg_advisory_xact_lock/);
  assert.match(migration, /failed_attempts BETWEEN 1 AND 5/);
  assert.match(migration, /interval '15 minutes'/);
  assert.match(migration, /interval '12 hours'/);
  assert.match(migration, /Private access codes are not AAL2/);
  assert.doesNotMatch(
    migration,
    /auth\.jwt\(\).*aal2|super_admin_factor|totp/i,
  );
  assert.match(
    migration,
    /REVOKE ALL ON FUNCTION public\.touch_current_session\(\)[\s\S]*FROM PUBLIC,anon,service_role/,
  );
  assert.match(
    migration,
    /GRANT EXECUTE ON FUNCTION public\.touch_current_session\(\)[\s\S]*TO authenticated/,
  );
});

test('sole-admin lifecycle and operator provisioning remain inaccessible to API roles', () => {
  assert.match(
    migration,
    /platform_roles_one_active_super_admin[\s\S]*WHERE revoked_at IS NULL/,
  );
  assert.match(migration, /platform_roles_no_delete/);
  assert.match(migration, /platform_roles_immutable_history/);
  assert.match(migration, /platform_roles_audit/);
  for (const op of [
    'assign_initial_super_admin(uuid,text)',
    'handover_super_admin(uuid,text)',
  ]) {
    assert.match(
      migration,
      new RegExp(
        `REVOKE ALL ON FUNCTION[\\s\\S]*${op.replace(/[()[\],]/g, '\\$&')}`,
      ),
    );
    assert.match(
      migration,
      new RegExp(
        `has_function_privilege\\('authenticated','app_private\\.${op.replace(/[()[\],]/g, '\\$&')}`,
      ),
    );
  }
  assert.match(migration, /audit_events_no_mutation/);
  assert.match(migration, /access_code_sets_immutable_history/);
  assert.match(
    migration,
    /FUNCTION app_private\.handover_super_admin[\s\S]*successor_access_codes_not_prepared[\s\S]*handover_access_codes_revoked[\s\S]*platform_roles SET revoked_at/s,
  );
  assert.match(
    migration,
    /UPDATE app_private\.session_activity SET revoked_at[\s\S]*WHERE user_id=incumbent\.user_id/s,
  );
});

test('venue application review creates a draft and owner membership atomically in the trusted RPC', () => {
  assert.match(
    migration,
    /FUNCTION public\.admin_review_venue_application[\s\S]*SECURITY DEFINER[\s\S]*is_super_admin\(\)/,
  );
  assert.match(
    migration,
    /INSERT INTO public\.venue_memberships\(venue_id,user_id,role,granted_by,grant_reason\)/,
  );
  assert.match(migration, /publication_status text NOT NULL DEFAULT 'draft'/);
  assert.match(
    migration,
    /FUNCTION public\.admin_set_venue_publication[\s\S]*is_super_admin\(\)/,
  );
  assert.match(migration, /venue\.publication_changed/);
});
