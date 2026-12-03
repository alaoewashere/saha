import assert from 'node:assert/strict';
import test from 'node:test';
import {
  approveSyntheticFactor,
  buildSyntheticAdminRevocationSql,
  grantSyntheticAdmin,
  revokeSyntheticAdmin,
  verifySyntheticAdminRevoked,
} from './super-admin-cleanup.mjs';

const id = 'd1000000-0000-4000-8000-000000000001';
const run = 'd2000000-0000-4000-8000-000000000001';

test('cleanup SQL is identity/run-marker scoped and preserves both audit triggers', () => {
  const sql = buildSyntheticAdminRevocationSql({
    userId: id,
    runId: run,
    reason: 'authorized synthetic TOTP test cleanup',
  });
  assert.match(sql, /saha_auth_poc_label'='synthetic-super-admin'/);
  assert.match(sql, /saha_auth_poc_run_id'='d200/);
  assert.match(sql, /saha_auth_poc_user_id'=u\.id::text/);
  assert.match(sql, /DISABLE TRIGGER platform_roles_lifecycle_guard/);
  assert.match(sql, /ENABLE TRIGGER platform_roles_lifecycle_guard/);
  assert.match(sql, /platform_role\.revoked/);
  assert.match(sql, /platform_role_history/);
  assert.doesNotMatch(
    sql,
    /DISABLE TRIGGER ALL|session_replication_role|DROP TRIGGER/,
  );
});

test('trusted role grant and factor approval bind one marked user to one factor', async () => {
  const queries = [];
  const exec = async (_file, args, options) => {
    assert.equal(options.shell, false);
    queries.push(args.at(-1));
  };
  const readLinkedRef = async () => 'xnwjoevmzlnayxfyxwtr';
  await grantSyntheticAdmin({
    userId: id,
    runId: run,
    projectRef: 'xnwjoevmzlnayxfyxwtr',
    exec,
    readLinkedRef,
  });
  await approveSyntheticFactor({
    userId: id,
    runId: run,
    factorId: 'd3000000-0000-4000-8000-000000000001',
    projectRef: 'xnwjoevmzlnayxfyxwtr',
    exec,
    readLinkedRef,
  });
  assert.equal(queries.length, 2);
  assert.match(queries[0], /count\(\*\).*platform_roles/);
  assert.match(queries[0], /synthetic_identity_marker_mismatch/);
  assert.match(queries[1], /auth\.mfa_factors/);
  assert.match(queries[1], /d3000000-0000-4000-8000-000000000001/);
  assert.match(queries[1], /factor_type='totp'/);
  assert.match(queries[1], /status='verified'/);
});

test('cleanup refuses non-synthetic identities and malformed inputs', () => {
  assert.throws(
    () =>
      buildSyntheticAdminRevocationSql({
        userId: id,
        runId: run,
        reason: 'short',
      }),
    /specific audit reason/,
  );
  assert.throws(
    () =>
      buildSyntheticAdminRevocationSql({
        userId: 'not-a-uuid',
        runId: run,
        reason: 'approved cleanup reason',
      }),
    /malformed synthetic identity/,
  );
});

test('hosted cleanup requires Development refs before spawning CLI', async () => {
  let invoked = false;
  await assert.rejects(
    revokeSyntheticAdmin({
      userId: id,
      runId: run,
      reason: 'authorized synthetic TOTP test cleanup',
      projectRef: 'bifarfiannbergjsgkzz',
      readLinkedRef: async () => 'bifarfiannbergjsgkzz',
      exec: async () => {
        invoked = true;
      },
    }),
    /Production/,
  );
  assert.equal(invoked, false);
});

test('CLI execution is argument-based and errors are redacted', async () => {
  let args;
  await revokeSyntheticAdmin({
    userId: id,
    runId: run,
    reason: 'authorized synthetic TOTP test cleanup',
    projectRef: 'xnwjoevmzlnayxfyxwtr',
    readLinkedRef: async () => 'xnwjoevmzlnayxfyxwtr',
    exec: async (file, passed, options) => {
      args = { file, passed, options };
    },
  });
  assert.equal(args.file, 'supabase');
  assert.equal(args.passed[0], 'db');
  assert.equal(args.options.shell, false);
  await assert.rejects(
    revokeSyntheticAdmin({
      userId: id,
      runId: run,
      reason: 'authorized synthetic TOTP test cleanup',
      projectRef: 'xnwjoevmzlnayxfyxwtr',
      readLinkedRef: async () => 'xnwjoevmzlnayxfyxwtr',
      exec: async () => {
        throw new Error('secret token detail');
      },
    }),
    (error) => !error.message.includes('secret token detail'),
  );
});

test('cleanup verification requires zero roles, approvals, and sessions', async () => {
  const run = async (row) =>
    verifySyntheticAdminRevoked({
      userId: id,
      runId: 'd2000000-0000-4000-8000-000000000001',
      projectRef: 'xnwjoevmzlnayxfyxwtr',
      readLinkedRef: async () => 'xnwjoevmzlnayxfyxwtr',
      exec: async () => ({ stdout: JSON.stringify({ rows: [row] }) }),
    });
  await assert.rejects(
    run({
      marked_user_count: 1,
      active_role_count: 0,
      active_approval_count: 0,
      remaining_session_count: 1,
      identity_banned: true,
    }),
    /incomplete/,
  );
  assert.equal(
    await run({
      marked_user_count: 1,
      active_role_count: 0,
      active_approval_count: 0,
      remaining_session_count: 0,
      identity_banned: true,
    }),
    true,
  );
  assert.equal(
    await verifySyntheticAdminRevoked({
      userId: id,
      runId: 'd2000000-0000-4000-8000-000000000001',
      projectRef: 'xnwjoevmzlnayxfyxwtr',
      readLinkedRef: async () => 'xnwjoevmzlnayxfyxwtr',
      exec: async () => ({
        stdout: JSON.stringify([
          {
            marked_user_count: '1',
            active_role_count: '0',
            active_approval_count: '0',
            remaining_session_count: '0',
            identity_banned: true,
          },
        ]),
      }),
    }),
    true,
  );
  await assert.rejects(
    run({
      marked_user_count: 1,
      active_role_count: 0,
      active_approval_count: 0,
      remaining_session_count: 0,
      identity_banned: false,
    }),
    /incomplete/,
  );
});
