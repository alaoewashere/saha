import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const sql = readFileSync(
  new URL('../migrations/20261121022214_20261121150000_venue_owner_management.sql', import.meta.url),
  'utf8',
);

test('venue management migration is additive and does not touch managed schemas', () => {
  assert.doesNotMatch(sql, /\b(DROP\s+(TABLE|SCHEMA|FUNCTION|POLICY)|TRUNCATE|CASCADE)\b/i);
  assert.doesNotMatch(sql, /\bALTER\s+(TABLE|FUNCTION)\s+(auth|storage|realtime|extensions)\./i);
  assert.match(sql, /ALTER TABLE public\.venues\s+ADD COLUMN area/);
  assert.match(sql, /ALTER TABLE public\.venue_applications\s+ADD COLUMN area/);
});

test('new owner data tables enable RLS and expose authenticated reads only', () => {
  for (const table of ['venue_photos', 'venue_facilities', 'venue_opening_hours', 'venue_change_requests']) {
    assert.match(sql, new RegExp(`ALTER TABLE public\\.${table} ENABLE ROW LEVEL SECURITY`));
    assert.match(sql, new RegExp(`CREATE POLICY ${table}_owner_admin_read`));
  }
  assert.match(sql, /GRANT SELECT ON public\.venue_photos, public\.venue_facilities, public\.venue_opening_hours, public\.venue_change_requests TO authenticated/);
  assert.match(sql, /REVOKE ALL ON public\.venue_photos, public\.venue_facilities, public\.venue_opening_hours, public\.venue_change_requests FROM PUBLIC, anon, authenticated, service_role/);
});

test('every privileged RPC fixes search_path, checks the current actor and emits audit records', () => {
  const functions = sql.split(/(?=CREATE(?: OR REPLACE)? FUNCTION public\.)/).filter((chunk) => /^CREATE(?: OR REPLACE)? FUNCTION public\./.test(chunk));
  assert.ok(functions.length >= 6, `Expected six or more functions; found ${functions.length}`);
  for (const chunk of functions) {
    const name = chunk.match(/FUNCTION public\.([a-z_]+)/)?.[1] ?? 'unknown';
    const header = chunk.slice(0, chunk.indexOf('AS $$'));
    const body = chunk.slice(chunk.indexOf('AS $$') + 5).split('$$;')[0];
    assert.match(header, /SECURITY DEFINER/);
    assert.match(header, /SET search_path=pg_catalog/);
    assert.match(body, /current_actor_id\(\)/, `${name} must identify the authenticated actor`);
  }
  assert.match(sql, /admin_assign_venue_owner[\s\S]*?INSERT INTO public\.audit_events/);
  assert.match(sql, /owner_save_venue_profile[\s\S]*?INSERT INTO public\.audit_events/);
  assert.match(sql, /admin_review_venue_change[\s\S]*?INSERT INTO public\.audit_events/);
});

test('owner writes are ownership-checked and publication stays blocked without entitlement backend', () => {
  assert.match(sql, /app_private\.is_active_owner_session\(\) AND app_private\.owns_venue\(p_venue\)/);
  assert.match(sql, /IF p_status='published' THEN\s+RAISE EXCEPTION 'venue_activation_not_configured'/);
  assert.match(sql, /owner_request_venue_change/);
  assert.match(sql, /admin_review_venue_change/);
  assert.match(sql, /venue_already_has_active_owner/);
});

test('public and anonymous roles cannot execute privileged RPCs', () => {
  assert.match(sql, /REVOKE ALL ON FUNCTION public\.admin_create_venue[\s\S]*?FROM PUBLIC, anon, service_role/);
  assert.match(sql, /GRANT EXECUTE ON FUNCTION public\.admin_create_venue[\s\S]*?TO authenticated/);
});
