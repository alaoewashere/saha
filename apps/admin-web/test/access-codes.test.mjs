import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import {
  generateSuperAdminAccessCodes,
  isSuperAdminAccessCode,
} from '../lib/access-codes.mjs';

const read = (path) => readFileSync(new URL(path, import.meta.url), 'utf8');

test('generates exactly three unique 96-bit base64url access codes', () => {
  const codes = generateSuperAdminAccessCodes();
  assert.equal(codes.length, 3);
  assert.equal(new Set(codes).size, 3);
  assert.ok(codes.every(isSuperAdminAccessCode));
  assert.ok(
    codes.every((value) => Buffer.from(value, 'base64url').length === 12),
  );
});

test('access-code endpoints are same-origin, no-store, and do not log submitted values', () => {
  const bootstrap = read('../app/api/admin/access-codes/bootstrap/route.ts');
  const verify = read('../app/api/admin/access-codes/verify/route.ts');
  const rotate = read('../app/api/admin/access-codes/rotate/route.ts');
  const signOut = read('../app/auth/sign-out/route.ts');
  for (const source of [bootstrap, verify, rotate]) {
    assert.match(source, /headers\.get\('origin'\)/);
    assert.match(source, /Cache-Control': 'no-store/);
    assert.doesNotMatch(source, /console\.(?:log|error|warn)/);
  }
  assert.match(verify, /verify_super_admin_access_code/);
  assert.doesNotMatch(
    verify,
    /touch_current_session\(\)[\s\S]*p_code:\s*code[\s\S]*console/,
  );
  assert.match(signOut, /revoke_current_super_admin_access_code_session/);
  assert.match(signOut, /finally[\s\S]*auth\.signOut\(\{ scope: 'global' \}\)/);
});

test('bootstrap requires a fresh password AMR and session instead of undocumented auth_time', () => {
  const migration = read(
    '../../../supabase/migrations/20261121011054_fix_super_admin_access_code_bootstrap_recent_password_claim.sql',
  );
  assert.match(migration, /jsonb_array_elements\(claims->'amr'\)/);
  assert.match(migration, /value->>'method' = 'password'/);
  assert.match(migration, /value->>'timestamp'/);
  assert.match(migration, /s\.created_at >= request_time - interval '5 minutes'/);
  assert.doesNotMatch(migration.replace(/--.*$/gm, ''), /auth_time/);

  const login = read('../app/[locale]/admin/login/sign-in.tsx');
  assert.match(login, /setMessage\(t\.accessCodeSetupUnavailable\)/);
});

test('browser bundle contains no code hashing or privileged key material', () => {
  const login = read('../app/[locale]/admin/login/sign-in.tsx');
  const rotation = read('../components/access-code-rotation.tsx');
  for (const source of [login, rotation]) {
    assert.doesNotMatch(
      source,
      /crypt\(|gen_salt|SUPABASE_SECRET_KEY|SERVICE_ROLE_KEY/,
    );
    assert.doesNotMatch(source, /console\.(?:log|error|warn)/);
  }
  assert.match(login, /fetch\('\/api\/admin\/access-codes\/verify'/);
});

test('validator rejects malformed lengths and alphabet', () => {
  assert.equal(isSuperAdminAccessCode('short'), false);
  assert.equal(isSuperAdminAccessCode('x'.repeat(42)), false);
  assert.equal(isSuperAdminAccessCode(`${'x'.repeat(42)}!`), false);
});
