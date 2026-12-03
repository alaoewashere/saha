import test from 'node:test';
import assert from 'node:assert/strict';
import { createInterface } from 'node:readline/promises';
import { mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import { PassThrough } from 'node:stream';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import {
  createSyntheticUsers,
  confirmOperator,
  deleteRecorded,
  runMfaLifecycle,
  sanitizedDiagnostic,
  saveState,
  sessionObservation,
  buildReadOnlyInspectionSql,
  supervisedObservation,
  validateConfig,
  validateCliProjectLink,
  createGuardedFetch,
  heartbeatRequest,
  heartbeatRequestError,
  heartbeatAssociationSql,
  heartbeatCleanupSql,
  heartbeatRevocationSql,
  staleJwtObservationSql,
  runHeartbeat,
  runStaleJwt,
  runClaimDiagnostic,
  claimDiagnosticRequest,
  parseDevelopmentEnv,
  loadDevelopmentEnvFile,
  run,
  cleanup,
  runCleanupPreflight,
  finalizeCleanup,
  revokeSyntheticSessions,
  runSuperAdminTest,
} from './harness.mjs';
import { verifySyntheticAdminPrivilegesRevoked } from './super-admin-cleanup.mjs';

const devRef = 'xnwjoevmzlnayxfyxwtr';
const good = {
  SAHA_ENVIRONMENT: 'development',
  SAHA_DEV_SUPABASE_PROJECT_REF: devRef,
  SUPABASE_URL: `https://${devRef}.supabase.co`,
  SUPABASE_SECRET_KEY: 'sb_secret_synthetic_test_value',
  SUPABASE_PUBLISHABLE_KEY: 'sb_publishable_synthetic_test_value',
};

test('Development environment parser accepts only literal allowlisted settings', () => {
  const parsed = parseDevelopmentEnv(`
    export SAHA_ENVIRONMENT='development'
    SAHA_DEV_SUPABASE_PROJECT_REF=${devRef}
    SUPABASE_URL='https://${devRef}.supabase.co'
    SUPABASE_SECRET_KEY='sb_secret_synthetic'
    SUPABASE_PUBLISHABLE_KEY='sb_publishable_synthetic'
  `);
  assert.deepEqual(parsed, {
    ...good,
    SUPABASE_SECRET_KEY: 'sb_secret_synthetic',
    SUPABASE_PUBLISHABLE_KEY: 'sb_publishable_synthetic',
  });
  assert.throws(
    () =>
      parseDevelopmentEnv(`SUPABASE_SECRET_KEY='x'\nSUPABASE_SECRET_KEY='y'`),
    /malformed/,
  );
  assert.throws(
    () => parseDevelopmentEnv('SUPABASE_URL="https://${REF}.supabase.co"'),
    /literal and non-interpolated/,
  );
  assert.throws(() => parseDevelopmentEnv('UNEXPECTED_KEY=value'), /malformed/);
});

test('Development environment loader requires a private regular file and validates its target', async () => {
  const text = Object.entries(good)
    .map(([key, value]) => `${key}='${value}'`)
    .join('\n');
  const fakeStat = { isFile: () => true, mode: 0o100600 };
  assert.deepEqual(
    await loadDevelopmentEnvFile('/private/dev.env', {
      read: async () => text,
      getStat: async () => fakeStat,
    }),
    good,
  );
  await assert.rejects(
    loadDevelopmentEnvFile('/private/dev.env', {
      read: async () => text,
      getStat: async () => ({ isFile: () => true, mode: 0o100644 }),
    }),
    /permissions must be 0600/,
  );
  await assert.rejects(
    loadDevelopmentEnvFile('/private/dev.env', {
      read: async () => text.replace(devRef, 'bifarfiannbergjsgkzz'),
      getStat: async () => fakeStat,
    }),
    /protected production project/,
  );
});

test('accepts exact project-specific operator confirmation with terminal whitespace normalization', async () => {
  let prompt;
  const accepted = await confirmOperator(
    {
      question: async (value) => {
        prompt = value;
        return `  RUN SAHA TOTP POC for ${good.SUPABASE_URL}\r\n`;
      },
    },
    good.SUPABASE_URL,
  );
  assert.equal(accepted, true);
  assert.match(
    prompt,
    new RegExp(`RUN SAHA TOTP POC for https://${devRef}\\.supabase\\.co`),
  );
});

test('rejects invalid operator confirmation without weakening project binding', async () => {
  await assert.rejects(
    confirmOperator(
      { question: async () => 'RUN SAHA TOTP POC' },
      good.SUPABASE_URL,
    ),
    (error) => error.code === 'OPERATOR_CONFIRMATION_MISMATCH',
  );
  await assert.rejects(
    confirmOperator(
      {
        question: async () => 'RUN SAHA TOTP POC for https://other.supabase.co',
      },
      good.SUPABASE_URL,
    ),
    (error) => error.code === 'OPERATOR_CONFIRMATION_MISMATCH',
  );
});

test('cleanup also requires an explicit project-bound operator confirmation', async () => {
  let prompt;
  assert.equal(
    await confirmOperator(
      {
        question: async (text) => {
          prompt = text;
          return `CLEAN UP SAHA TOTP POC for ${good.SUPABASE_URL}`;
        },
      },
      good.SUPABASE_URL,
      'CLEAN UP SAHA TOTP POC',
    ),
    true,
  );
  assert.match(prompt, /CLEAN UP SAHA TOTP POC/);
});

test('Markdown-formatted cleanup confirmation is rejected before privileged recovery', async () => {
  let privilegedCalls = 0;
  const userId = 'd2000000-0000-4000-8000-000000000001';
  const runId = 'd2000000-0000-4000-8000-000000000002';
  const state = {
    mode: 'synthetic-super-admin',
    projectRef: devRef,
    projectUrl: good.SUPABASE_URL,
    runId,
    users: [{ id: userId, email: 'synthetic@example.invalid' }],
  };
  await assert.rejects(
    cleanup({
      env: good,
      io: {
        question: async () =>
          `CLEAN UP SAHA TOTP POC for [${good.SUPABASE_URL}](${good.SUPABASE_URL})`,
      },
      deps: {
        validateCliProjectLink: async () => {},
        loadState: async () => state,
        admin: {
          auth: {
            admin: {
              getUserById: async () => {
                privilegedCalls += 1;
                return { data: { user: null } };
              },
            },
          },
        },
        revokeSyntheticAdmin: async () => {
          privilegedCalls += 1;
        },
        removeState: async () => {
          privilegedCalls += 1;
        },
      },
    }),
    (error) => error.code === 'OPERATOR_CONFIRMATION_MISMATCH',
  );
  assert.equal(privilegedCalls, 0);
});

test('cleanup diagnostics distinguish confirmation failure and incomplete verification safely', () => {
  assert.equal(
    sanitizedDiagnostic(
      'cleanup.operator_confirmation',
      Object.assign(new Error('untrusted detail'), {
        code: 'OPERATOR_CONFIRMATION_MISMATCH',
      }),
    ),
    'PoC failure: stage=cleanup.operator_confirmation category=confirmation_mismatch. Sensitive details omitted.',
  );
  assert.equal(
    sanitizedDiagnostic(
      'cleanup.hosted_verification',
      Object.assign(new Error('private identity detail'), {
        code: 'CLEANUP_INCOMPLETE',
      }),
    ),
    'PoC failure: stage=cleanup.hosted_verification category=cleanup_incomplete. Sensitive details omitted.',
  );
  assert.equal(
    sanitizedDiagnostic(
      'cleanup.session_revocation',
      Object.assign(new Error('sensitive Auth response'), {
        code: 'SYNTHETIC_REBAN_FAILED',
      }),
    ),
    'PoC failure: stage=cleanup.session_revocation category=critical_reban_failure. Sensitive details omitted.',
  );
});

test('synthetic session recovery globally signs out the exact marked account and re-bans it', async () => {
  const id = 'd2000000-0000-4000-8000-000000000003';
  const runId = 'd2000000-0000-4000-8000-000000000004';
  const user = {
    id,
    email: 'synthetic-recovery@example.invalid',
    app_metadata: {
      saha_auth_poc: 'saha-totp-poc-',
      saha_auth_poc_label: 'synthetic-super-admin',
      saha_auth_poc_run_id: runId,
      saha_auth_poc_user_id: id,
    },
  };
  const calls = [];
  const admin = {
    auth: {
      admin: {
        updateUserById: async (targetId, attributes) => {
          calls.push(['update', targetId, attributes]);
          return { data: { user } };
        },
      },
    },
  };
  await revokeSyntheticSessions({
    admin,
    url: good.SUPABASE_URL,
    publishableKey: good.SUPABASE_PUBLISHABLE_KEY,
    user,
    runId,
    makePassword: () => 'temporary-only-password-not-persisted',
    createUserClient: (url, key) => {
      assert.equal(url, good.SUPABASE_URL);
      assert.equal(key, good.SUPABASE_PUBLISHABLE_KEY);
      return {
        auth: {
          signInWithPassword: async (credentials) => {
            calls.push(['sign-in', credentials]);
            return {
              data: { user: { id }, session: { user: { id } } },
            };
          },
          signOut: async (options) => {
            calls.push(['sign-out', options]);
            return { data: null };
          },
        },
      };
    },
  });
  assert.deepEqual(
    calls.map(([name]) => name),
    ['update', 'sign-in', 'sign-out', 'update'],
  );
  assert.equal(calls[0][2].ban_duration, 'none');
  assert.equal(calls[0][2].password, 'temporary-only-password-not-persisted');
  assert.deepEqual(calls[2][1], { scope: 'global' });
  assert.equal(calls[3][2].ban_duration, '876000h');
  assert.equal(calls[3][2].password, undefined);
  const source = await readFile(
    new URL('./harness.mjs', import.meta.url),
    'utf8',
  );
  const start = source.indexOf(
    'export async function revokeSyntheticSessions(',
  );
  const end = source.indexOf(
    '\nexport async function runSuperAdminTest',
    start,
  );
  const implementation = source.slice(start, end);
  assert.doesNotMatch(
    implementation,
    /console\.|writeFile|saveState|STATE_FILE/,
  );
});

test('synthetic session recovery fails closed for unmarked identities and re-bans after sign-in or sign-out errors', async () => {
  const id = 'd2000000-0000-4000-8000-000000000005';
  const runId = 'd2000000-0000-4000-8000-000000000006';
  const user = {
    id,
    email: 'synthetic-recovery@example.invalid',
    app_metadata: {
      saha_auth_poc: 'saha-totp-poc-',
      saha_auth_poc_label: 'synthetic-super-admin',
      saha_auth_poc_run_id: runId,
      saha_auth_poc_user_id: id,
    },
  };
  const admin = {
    auth: {
      admin: {
        updateUserById: async () => {
          throw new Error('must not touch Admin API before identity checks');
        },
      },
    },
  };
  await assert.rejects(
    revokeSyntheticSessions({
      admin,
      url: 'https://bifarfiannbergjsgkzz.supabase.co',
      publishableKey: good.SUPABASE_PUBLISHABLE_KEY,
      user,
      runId,
    }),
    /invalid Development client/,
  );
  await assert.rejects(
    revokeSyntheticSessions({
      admin,
      url: good.SUPABASE_URL,
      publishableKey: good.SUPABASE_PUBLISHABLE_KEY,
      user: { ...user, app_metadata: {} },
      runId,
    }),
    /unmarked identity/,
  );
  for (const failureAt of ['sign-in', 'sign-out']) {
    let adminUpdates = 0;
    const admin = {
      auth: {
        admin: {
          updateUserById: async () => {
            adminUpdates += 1;
            return { data: { user } };
          },
        },
      },
    };
    await assert.rejects(
      revokeSyntheticSessions({
        admin,
        url: good.SUPABASE_URL,
        publishableKey: good.SUPABASE_PUBLISHABLE_KEY,
        user,
        runId,
        makePassword: () => 'temporary-only-password-not-persisted',
        createUserClient: () => ({
          auth: {
            signInWithPassword: async () =>
              failureAt === 'sign-in'
                ? { error: new Error('secret sign-in detail') }
                : {
                    data: { user: { id }, session: { user: { id } } },
                  },
            signOut: async () =>
              failureAt === 'sign-out'
                ? { error: new Error('secret token detail') }
                : { data: null },
          },
        }),
      }),
      (error) =>
        error.message.includes('details suppressed') &&
        !error.message.includes('secret'),
    );
    assert.equal(adminUpdates, 2, `${failureAt} failure still re-bans`);
  }

  let rebanAttempts = 0;
  await assert.rejects(
    revokeSyntheticSessions({
      admin: {
        auth: {
          admin: {
            updateUserById: async (_targetId, attributes) => {
              rebanAttempts += 1;
              if (attributes.ban_duration === '876000h')
                return { error: new Error('sensitive admin response') };
              return { data: { user } };
            },
          },
        },
      },
      url: good.SUPABASE_URL,
      publishableKey: good.SUPABASE_PUBLISHABLE_KEY,
      user,
      runId,
      makePassword: () => 'temporary-only-password-not-persisted',
      createUserClient: () => ({
        auth: {
          signInWithPassword: async () => ({
            data: { user: { id }, session: { user: { id } } },
          }),
          signOut: async () => ({ data: null }),
        },
      }),
    }),
    (error) =>
      error.code === 'SYNTHETIC_REBAN_FAILED' &&
      error.message.includes('Critical') &&
      !error.message.includes('sensitive admin response'),
  );
  assert.equal(rebanAttempts, 2);
});

test('Super Admin cleanup retains recovery state unless session revocation verifies completely', async () => {
  const userId = 'd2000000-0000-4000-8000-000000000007';
  const runId = 'd2000000-0000-4000-8000-000000000008';
  const user = {
    id: userId,
    email: 'synthetic-recovery@example.invalid',
    app_metadata: {
      saha_auth_poc: 'saha-totp-poc-',
      saha_auth_poc_label: 'synthetic-super-admin',
      saha_auth_poc_run_id: runId,
      saha_auth_poc_user_id: userId,
    },
  };
  const state = {
    mode: 'synthetic-super-admin',
    projectRef: devRef,
    projectUrl: good.SUPABASE_URL,
    marker: 'saha-totp-poc-',
    runId,
    users: [{ id: userId, email: user.email }],
  };
  let stateRemoved = false;
  const phases = [];
  const admin = {
    auth: {
      admin: {
        getUserById: async (id) => ({
          data: { user: id === userId ? user : null },
        }),
        updateUserById: async () => ({ data: { user } }),
      },
    },
  };
  await assert.rejects(
    cleanup({
      env: good,
      io: {
        question: async () => `CLEAN UP SAHA TOTP POC for ${good.SUPABASE_URL}`,
      },
      deps: {
        validateCliProjectLink: async () => {},
        loadState: async () => state,
        admin,
        revokeSyntheticAdmin: async () => phases.push('privileges-revoked'),
        verifySyntheticAdminPrivileges: async () =>
          phases.push('privileges-verified'),
        revokeSyntheticSessions: async () => phases.push('sessions-revoked'),
        verifySyntheticAdminState: async () => {
          throw Object.assign(new Error('private verification details'), {
            code: 'CLEANUP_INCOMPLETE',
          });
        },
        removeState: async () => {
          stateRemoved = true;
        },
      },
    }),
    (error) => error.code === 'CLEANUP_INCOMPLETE',
  );
  assert.deepEqual(phases, [
    'privileges-revoked',
    'privileges-verified',
    'sessions-revoked',
  ]);
  assert.equal(stateRemoved, false);
});

test('cleanup privilege preflight is read-only and requires zero active role and factor rows', async () => {
  const base = {
    userId: 'd2000000-0000-4000-8000-000000000009',
    runId: 'd2000000-0000-4000-8000-000000000010',
    projectRef: devRef,
    readLinkedRef: async () => devRef,
  };
  let executedSql = '';
  const verify = (row) =>
    verifySyntheticAdminPrivilegesRevoked({
      ...base,
      exec: async (_command, args) => {
        executedSql = args.at(-1);
        return { stdout: JSON.stringify({ rows: [row] }) };
      },
    });
  assert.equal(
    await verify({
      marked_user_count: 1,
      active_role_count: 0,
      active_approval_count: 0,
    }),
    true,
  );
  assert.match(executedSql, /SELECT/);
  assert.doesNotMatch(executedSql, /\b(?:INSERT|UPDATE|DELETE|ALTER|DROP)\b/i);
  for (const row of [
    { marked_user_count: 0, active_role_count: 0, active_approval_count: 0 },
    { marked_user_count: 1, active_role_count: 1, active_approval_count: 0 },
    { marked_user_count: 1, active_role_count: 0, active_approval_count: 1 },
  ]) {
    await assert.rejects(
      verify(row),
      (error) =>
        error.code ===
        (row.marked_user_count === 0
          ? 'PRIVILEGE_PREFLIGHT_MARKER'
          : 'PRIVILEGE_PREFLIGHT_PRIVILEGES'),
    );
  }
  await assert.rejects(
    verify({ marked_user_count: 'unexpected', active_role_count: 0 }),
    (error) => error.code === 'PRIVILEGE_PREFLIGHT_RESPONSE',
  );
  for (const [detail, code] of [
    ['ERROR: permission denied SQL details', 'PRIVILEGE_PREFLIGHT_PERMISSION'],
    [
      'connect: connection refused at private-host',
      'PRIVILEGE_PREFLIGHT_CONNECTION',
    ],
    ['unclassified private output', 'PRIVILEGE_PREFLIGHT_QUERY_FAILED'],
  ]) {
    await assert.rejects(
      verifySyntheticAdminPrivilegesRevoked({
        ...base,
        exec: async () => {
          throw Object.assign(new Error(detail), { stderr: detail });
        },
      }),
      (error) => error.code === code && !error.message.includes(detail),
    );
  }
});

test('privilege preflight accepts the actual Supabase CLI JSON envelope', async () => {
  const state = {
    userId: 'd2000000-0000-4000-8000-000000000011',
    runId: 'd2000000-0000-4000-8000-000000000012',
    projectRef: devRef,
    readLinkedRef: async () => devRef,
  };
  const observed = {
    boundary: 'safe-boundary-metadata',
    rows: [
      {
        marked_user_count: '1',
        active_role_count: '0',
        active_approval_count: '0',
      },
    ],
    warning: 'non-sensitive CLI warning metadata',
  };
  assert.equal(
    await verifySyntheticAdminPrivilegesRevoked({
      ...state,
      exec: async () => ({ stdout: JSON.stringify(observed) }),
    }),
    true,
  );
  assert.equal(
    await verifySyntheticAdminPrivilegesRevoked({
      ...state,
      exec: async () => ({ stdout: JSON.stringify(observed.rows) }),
    }),
    true,
  );
});

test('cleanup-preflight loads the recorded run and performs only the read-only verifier', async () => {
  const observed = [];
  const state = {
    mode: 'synthetic-super-admin',
    projectRef: devRef,
    projectUrl: good.SUPABASE_URL,
    runId: 'd2000000-0000-4000-8000-000000000012',
    users: [{ id: 'd2000000-0000-4000-8000-000000000011' }],
  };
  assert.equal(
    await runCleanupPreflight({
      env: good,
      deps: {
        validateCliProjectLink: async () => {},
        loadState: async () => state,
        verifySyntheticAdminPrivileges: async ({ onDiagnostics }) => {
          onDiagnostics({
            rootJsonType: 'object',
            validationFailureCategory: 'passed',
          });
          return true;
        },
        onDiagnostics: (value) => observed.push(value),
      },
    }),
    true,
  );
  assert.deepEqual(observed, [
    { rootJsonType: 'object', validationFailureCategory: 'passed' },
  ]);
  await assert.rejects(
    runCleanupPreflight({
      env: good,
      deps: {
        validateCliProjectLink: async () => {},
        loadState: async () => ({
          ...state,
          projectRef: 'bifarfiannbergjsgkzz',
        }),
      },
    }),
    /unexpected recovery state/,
  );
});

test('preflight emits safe structure for malformed and wrapped CLI responses', async () => {
  const base = {
    userId: 'd2000000-0000-4000-8000-000000000011',
    runId: 'd2000000-0000-4000-8000-000000000012',
    projectRef: devRef,
    readLinkedRef: async () => devRef,
  };
  for (const stdout of ['not json', JSON.stringify({ data: { rows: [] } })]) {
    let safe;
    await assert.rejects(
      verifySyntheticAdminPrivilegesRevoked({
        ...base,
        exec: async () => ({ stdout }),
        onDiagnostics: (value) => {
          safe = value;
        },
      }),
      (error) => error.code === 'PRIVILEGE_PREFLIGHT_RESPONSE',
    );
    assert.equal(safe.processExitStatus, 0);
    assert.equal(
      safe.validationFailureCategory,
      stdout === 'not json'
        ? 'json_parse_failure'
        : 'unexpected_response_shape',
    );
    assert.equal(JSON.stringify(safe).includes('d2000000'), false);
    assert.equal(JSON.stringify(safe).includes('not json'), false);
  }
});

test('cleanup-finalize verifies twice and removes only after exact confirmation', async () => {
  const state = {
    mode: 'synthetic-super-admin',
    projectRef: devRef,
    projectUrl: good.SUPABASE_URL,
    runId: 'd2000000-0000-4000-8000-000000000012',
    users: [{ id: 'd2000000-0000-4000-8000-000000000011' }],
  };
  const events = [];
  const base = {
    env: good,
    io: {
      question: async () => `FINALIZE SAHA TOTP POC for ${good.SUPABASE_URL}`,
    },
    deps: {
      validateCliProjectLink: async () => {},
      loadState: async () => state,
      verifySyntheticAdminState: async () => {
        events.push('verify');
        return true;
      },
      removeState: async () => {
        events.push('remove');
      },
      log: () => {},
    },
  };
  await finalizeCleanup(base);
  assert.deepEqual(events, ['verify', 'verify', 'remove']);
  events.length = 0;
  await assert.rejects(
    finalizeCleanup({
      ...base,
      deps: {
        ...base.deps,
        verifySyntheticAdminState: async () => {
          throw new Error('failed verification');
        },
      },
    }),
    /failed verification/,
  );
  assert.deepEqual(events, []);
  await assert.rejects(
    finalizeCleanup({ ...base, io: { question: async () => 'invalid' } }),
    (error) => error.code === 'OPERATOR_CONFIRMATION_MISMATCH',
  );
  assert.deepEqual(events, ['verify']);
  await assert.rejects(
    finalizeCleanup({
      ...base,
      env: {
        ...good,
        SUPABASE_URL: 'https://bifarfiannbergjsgkzz.supabase.co',
      },
    }),
    /protected production project|allowlisted development project/,
  );
});

test('handles EOF and readline input errors safely', async () => {
  await assert.rejects(
    confirmOperator({ question: async () => undefined }, good.SUPABASE_URL),
    (error) => error.code === 'OPERATOR_INPUT_EOF',
  );
  await assert.rejects(
    confirmOperator(
      {
        question: async () => {
          throw new Error('credential should not leak');
        },
      },
      good.SUPABASE_URL,
    ),
    (error) =>
      error.code === 'OPERATOR_INPUT_ERROR' &&
      !error.message.includes('credential'),
  );
});

test('heartbeat confirmation accepts exact project-bound input through readline', async () => {
  const input = new PassThrough();
  const output = new PassThrough();
  const terminal = createInterface({ input, output });
  try {
    const confirmation = confirmOperator(
      terminal,
      good.SUPABASE_URL,
      'RUN SAHA HEARTBEAT TEST',
    );
    input.write(`RUN SAHA HEARTBEAT TEST for ${good.SUPABASE_URL}\r\n`);
    assert.equal(await confirmation, true);
    assert.match(
      output.read()?.toString() ?? '',
      /Type exactly RUN SAHA HEARTBEAT TEST/,
    );
  } finally {
    terminal.close();
  }
});

test('heartbeat confirmation rejects incorrect input and handles EOF', async () => {
  await assert.rejects(
    confirmOperator(
      {
        question: async () =>
          'RUN SAHA HEARTBEAT TEST for https://other.supabase.co',
      },
      good.SUPABASE_URL,
      'RUN SAHA HEARTBEAT TEST',
    ),
    (error) => error.code === 'OPERATOR_CONFIRMATION_MISMATCH',
  );
  await assert.rejects(
    confirmOperator(
      { question: async () => undefined },
      good.SUPABASE_URL,
      'RUN SAHA HEARTBEAT TEST',
    ),
    (error) => error.code === 'OPERATOR_INPUT_EOF',
  );
});

test('rejects missing credentials', () => {
  assert.throws(() => validateConfig({}), /SUPABASE_URL/);
  assert.throws(
    () => validateConfig({ ...good, SUPABASE_SECRET_KEY: undefined }),
    /SUPABASE_SECRET_KEY/,
  );
});

test('requires explicit development environment and project allowlist', () => {
  assert.throws(
    () => validateConfig({ ...good, SAHA_ENVIRONMENT: undefined }),
    /explicitly set to development/,
  );
  assert.throws(
    () => validateConfig({ ...good, SAHA_DEV_SUPABASE_PROJECT_REF: undefined }),
    /valid development project reference/,
  );
  assert.throws(
    () =>
      validateConfig({
        ...good,
        SAHA_DEV_SUPABASE_PROJECT_REF: 'otherdevproject00000',
        SUPABASE_URL: 'https://otherdevproject00000.supabase.co',
      }),
    /not the configured SAHA development project/,
  );
  assert.throws(
    () =>
      validateConfig({
        ...good,
        SAHA_DEV_SUPABASE_PROJECT_REF: 'bifarfiannbergjsgkzz',
        SUPABASE_URL: 'https://bifarfiannbergjsgkzz.supabase.co',
      }),
    /protected production project/,
  );
  assert.throws(
    () =>
      validateConfig({
        ...good,
        SUPABASE_PROJECT_REF: 'otherdevproject000000',
      }),
    /conflicting Supabase project references/,
  );
  assert.throws(
    () =>
      validateConfig({ ...good, SUPABASE_URL: 'https://other.supabase.co' }),
    /must exactly match the allowlisted development project/,
  );
});

test('production and mismatched CLI links fail closed without exposing the ref', async () => {
  const directory = await mkdtemp(join(tmpdir(), 'saha-cli-guard-'));
  const projectFile = join(directory, 'project-ref');
  try {
    await validateCliProjectLink(devRef, join(directory, 'not-linked'));
    await writeFile(projectFile, 'bifarfiannbergjsgkzz\n');
    await assert.rejects(
      validateCliProjectLink(devRef, projectFile),
      /linked to protected production/,
    );
    await writeFile(projectFile, 'otherdevproject00000\n');
    await assert.rejects(
      validateCliProjectLink(devRef, projectFile),
      /link conflicts with the development project/,
    );
    await writeFile(projectFile, 'invalid\n');
    await assert.rejects(
      validateCliProjectLink(devRef, projectFile),
      /metadata is malformed/,
    );
    await writeFile(projectFile, `${devRef}\n`);
    await validateCliProjectLink(devRef, projectFile);
  } finally {
    await rm(directory, { recursive: true, force: true });
  }
});

test('production, missing, and mismatched configuration reject before fetch', async () => {
  let networkCalls = 0;
  const fetchImpl = async () => {
    networkCalls += 1;
    return new Response('{}');
  };
  const cases = [
    { ...good, SAHA_DEV_SUPABASE_PROJECT_REF: 'bifarfiannbergjsgkzz' },
    { ...good, SAHA_ENVIRONMENT: undefined },
    { ...good, SUPABASE_URL: 'https://other.supabase.co' },
  ];
  for (const env of cases) {
    await assert.rejects(
      createGuardedFetch(
        env,
        fetchImpl,
      )(`${good.SUPABASE_URL}/auth/v1/settings`),
    );
  }
  const validFetch = createGuardedFetch(good, fetchImpl);
  await assert.rejects(
    validFetch('https://bifarfiannbergjsgkzz.supabase.co/auth/v1/settings'),
  );
  assert.equal(networkCalls, 0);
});

test('run and cleanup reject the protected project before client or state operations', async () => {
  const production = {
    ...good,
    SAHA_DEV_SUPABASE_PROJECT_REF: 'bifarfiannbergjsgkzz',
    SUPABASE_URL: 'https://bifarfiannbergjsgkzz.supabase.co',
  };
  await assert.rejects(
    run({ env: production }),
    /protected production project/,
  );
  await assert.rejects(
    cleanup({ env: production, io: { question: async () => 'unexpected' } }),
    /protected production project/,
  );
});

test('rejects wrong project URL', () => {
  assert.throws(
    () =>
      validateConfig({
        ...good,
        SUPABASE_URL: 'https://elsewhere.supabase.co',
      }),
    /must exactly match the allowlisted development project/,
  );
});

test('rejects legacy JWT keys', () => {
  assert.throws(
    () => validateConfig({ ...good, SUPABASE_SECRET_KEY: 'eyJ.synthetic' }),
    /modern sb_secret_/,
  );
  assert.throws(
    () =>
      validateConfig({ ...good, SUPABASE_PUBLISHABLE_KEY: 'eyJ.synthetic' }),
    /sb_publishable_/,
  );
});

test('rejects public privileged variables', () => {
  assert.throws(
    () =>
      validateConfig({ ...good, NEXT_PUBLIC_SERVICE_ROLE_KEY: 'synthetic' }),
    /NEXT_PUBLIC_/,
  );
});

test('sanitized implementation never prints credential values or stores TOTP secrets', async () => {
  const source = await readFile(
    new URL('./harness.mjs', import.meta.url),
    'utf8',
  );
  assert.match(
    source,
    /PoC failure: stage=\$\{safeStage\} category=\$\{category\}/,
  );
  assert.doesNotMatch(source, /console\.(?:log|error)\([^\n]*process\.env/);
  assert.match(source, /users\.push\(\{ label, email, password \}\)/);
  assert.doesNotMatch(source, /save\([^\n]*(?:secret|password|factor)/i);
  assert.match(source, /Type SHOW to reveal/);
});

test('diagnostics reveal stage and allowlisted category but never raw error data', () => {
  const secretish = new Error(
    'token=ACCESS123 password=PASS secret=OTPSECRET otpauth://secret user@example.com',
  );
  const diagnostic = sanitizedDiagnostic(
    'totp.verify.admin-candidate-a',
    secretish,
  );
  assert.equal(
    diagnostic,
    'PoC failure: stage=totp.verify.admin-candidate-a category=step_failed. Sensitive details omitted.',
  );
  assert.doesNotMatch(
    diagnostic,
    /ACCESS123|PASS|OTPSECRET|otpauth|example\.com/,
  );
  assert.match(
    sanitizedDiagnostic(
      'session.refresh.1',
      new Error('Supabase operation failed; details suppressed'),
    ),
    /category=supabase_request_failed/,
  );
  assert.match(
    sanitizedDiagnostic('unsafe stage\nsecret', new Error('Refusing cleanup')),
    /stage=unknown category=safety_guard/,
  );
});

test('implements bounded identity count and fail-closed cleanup markers', async () => {
  const source = await readFile(
    new URL('./harness.mjs', import.meta.url),
    'utf8',
  );
  assert.match(source, /unique\.size > 2/);
  assert.match(source, /saha_auth_poc_run_id/);
  assert.match(source, /Refusing unenrollment of an unrecorded factor/);
  assert.match(source, /category=cleanup_unverified/);
});

const uuid = (n) => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
function jwt(sessionId, aal = 'aal2', sub = uuid(1)) {
  const payload = Buffer.from(
    JSON.stringify({
      sub,
      session_id: sessionId,
      aal,
      amr: [{ method: 'totp' }, { method: 'untrusted-method' }],
    }),
  ).toString('base64url');
  return `header.${payload}.signature`;
}
function jwtWithExpiry(
  sessionId,
  sub = uuid(1),
  exp = Math.floor(Date.now() / 1000) + 3600,
) {
  const payload = Buffer.from(
    JSON.stringify({ sub, session_id: sessionId, exp, aal: 'aal1' }),
  ).toString('base64url');
  return `header.${payload}.signature`;
}

test('captures only allowlisted session claims and factor identifier', () => {
  const observed = sessionObservation(
    jwt(uuid(301)),
    uuid(302),
    'verified',
    'initial',
  );
  assert.deepEqual(observed, {
    phase: 'verified',
    factorClass: 'initial',
    userId: uuid(1),
    factorId: uuid(302),
    sessionId: uuid(301),
    aal: 'aal2',
    amr: ['totp'],
  });
  assert.doesNotMatch(
    JSON.stringify(observed),
    /token|signature|secret|password/i,
  );
  assert.throws(() =>
    sessionObservation('bad.token', uuid(302), 'verified', 'initial'),
  );
});

test('inspection SQL is read-only and restricted to recorded synthetic identifiers', () => {
  const sql = buildReadOnlyInspectionSql({
    users: [{ id: uuid(310) }],
    observations: [
      {
        userId: uuid(310),
        sessionId: uuid(312),
        factorId: uuid(313),
        phase: 'verified',
        factorClass: 'second-unapproved',
      },
    ],
  });
  assert.match(sql, /auth\.sessions/);
  assert.match(sql, /auth\.mfa_factors/);
  assert.match(sql, /second-unapproved/);
  assert.match(sql, /WHERE|JOIN/);
  assert.match(sql, /FROM expected e[\s\S]*LEFT JOIN auth\.sessions/);
  assert.match(sql, /00000000-0000-4000-8000-000000000310/);
  assert.doesNotMatch(sql, /INSERT|UPDATE|DELETE|DROP/i);
  assert.throws(() =>
    buildReadOnlyInspectionSql({ users: [{ id: 'real-user' }] }),
  );
  assert.throws(() =>
    buildReadOnlyInspectionSql({
      users: [{ id: uuid(314) }],
      observations: [
        {
          userId: uuid(314),
          sessionId: uuid(315),
          factorId: uuid(316),
          phase: "'); DROP TABLE auth.users;--",
          factorClass: 'initial',
        },
      ],
    }),
  );
});

test('supervised checkpoint resumes only on explicit OBSERVED and supports explicit abort', async () => {
  const outputs = [];
  const state = { users: [{ id: uuid(321) }], observations: [] };
  assert.equal(
    await supervisedObservation(
      { question: async () => 'OBSERVED' },
      state,
      'checkpoint',
      (s) => outputs.push(s),
    ),
    'continue',
  );
  assert.match(outputs[0], /read-only SQL/);
  assert.equal(
    await supervisedObservation(
      { question: async () => 'ABORT AND CLEAN UP' },
      state,
      'checkpoint',
      () => {},
    ),
    'abort',
  );
  await assert.rejects(
    supervisedObservation(
      { question: async () => undefined },
      state,
      'checkpoint',
      () => {},
    ),
    (e) => e.code === 'OPERATOR_INPUT_EOF',
  );
  await assert.rejects(
    supervisedObservation(
      {
        question: async () => {
          throw Error('secret');
        },
      },
      state,
      'checkpoint',
      () => {},
    ),
    (e) => e.code === 'OPERATOR_INPUT_ERROR' && !e.message.includes('secret'),
  );
});

test('successful mocked lifecycle records verification and refresh observations before cleanup checkpoints', async () => {
  let clientIndex = 0;
  let factorCounter = 400;
  let sessionCounter = 500;
  const factorIds = [];
  const checkpoints = [];
  const createUserClient = () => {
    const userId = uuid(++clientIndex);
    const localFactors = [];
    return {
      auth: {
        signInWithPassword: async () => ({ data: { session: {} } }),
        mfa: {
          enroll: async () => {
            const id = uuid(++factorCounter);
            factorIds.push(id);
            localFactors.push({ id });
            return {
              data: {
                id,
                totp: { uri: 'otpauth://synthetic', secret: 'not-persisted' },
              },
            };
          },
          challenge: async () => ({
            data: { id: uuid(600 + ++sessionCounter) },
          }),
          verify: async () => ({
            data: { access_token: jwt(uuid(++sessionCounter), 'aal2', userId) },
          }),
          listFactors: async () => ({
            data: { totp: localFactors, phone: [] },
          }),
          unenroll: async () => ({ data: {} }),
        },
        refreshSession: async () => ({
          data: {
            session: {
              access_token: jwt(uuid(++sessionCounter), 'aal2', userId),
            },
          },
        }),
        signOut: async () => ({ data: {} }),
      },
    };
  };
  const state = { users: [{ id: uuid(1) }, { id: uuid(2) }], observations: [] };
  const result = await runMfaLifecycle({
    admin: {},
    users: [
      { label: 'a', email: 'a', password: 'ephemeral' },
      { label: 'b', email: 'b', password: 'ephemeral' },
    ],
    io: {
      question: async (prompt) =>
        prompt.startsWith('Enter current') ? '123456' : 'SHOW',
    },
    url: good.SUPABASE_URL,
    publicKey: good.SUPABASE_PUBLISHABLE_KEY,
    createUserClient,
    reveal: async () => {},
    onObservation: async (_index, observation) =>
      state.observations.push(observation),
    pause: async (_io, observedState, label) => {
      checkpoints.push({ label, count: observedState.observations.length });
      return 'continue';
    },
    state,
  });
  assert.equal(result, 'complete');
  assert.equal(state.observations.length, 5);
  assert.deepEqual(
    state.observations.map((o) => o.phase),
    ['verified', 'verified', 'verified', 'refreshed', 'refreshed'],
  );
  assert.equal(state.observations[2].factorId, factorIds[2]);
  assert.deepEqual(
    checkpoints.map((c) => c.label),
    [
      'PRE-UNENROLLMENT DATABASE CHECKPOINT',
      'POST-UNENROLLMENT AND SIGN-OUT DATABASE CHECKPOINT',
    ],
  );
  assert.equal(checkpoints[0].count, 5);
  assert.doesNotMatch(
    JSON.stringify(state),
    /ephemeral|otpauth|not-persisted|123456/,
  );
});

test('explicit proof abort stops before unenrollment and returns for authorized cleanup', async () => {
  let pauseCount = 0;
  let unenrollCount = 0;
  let clientIndex = 0;
  const createUserClient = () => {
    clientIndex += 1;
    const id = uuid(700 + clientIndex);
    return {
      auth: {
        signInWithPassword: async () => ({ data: { session: {} } }),
        mfa: {
          enroll: async () => ({
            data: { id, totp: { uri: 'uri', secret: 'secret' } },
          }),
          challenge: async () => ({ data: { id: uuid(710) } }),
          verify: async () => ({
            data: { access_token: jwt(uuid(720 + clientIndex)) },
          }),
          listFactors: async () => ({ data: { totp: [{ id }], phone: [] } }),
          unenroll: async () => {
            unenrollCount += 1;
            return { data: {} };
          },
        },
        refreshSession: async () => ({
          data: { session: { access_token: jwt(uuid(730 + clientIndex)) } },
        }),
        signOut: async () => ({ data: {} }),
      },
    };
  };
  const result = await runMfaLifecycle({
    admin: {},
    users: [
      { label: 'a', email: 'a', password: 'p' },
      { label: 'b', email: 'b', password: 'p' },
    ],
    io: {
      question: async (p) =>
        p.startsWith('Enter current') ? '123456' : 'SHOW',
    },
    url: good.SUPABASE_URL,
    publicKey: good.SUPABASE_PUBLISHABLE_KEY,
    createUserClient,
    reveal: async () => {},
    state: { users: [{ id: uuid(1) }], observations: [] },
    pause: async () => (++pauseCount === 1 ? 'abort' : 'continue'),
  });
  assert.equal(result, 'abort');
  assert.equal(pauseCount, 1);
  assert.equal(unenrollCount, 0);
});
function fakeAdmin({ failCreateAt = 0, failDeleteAt = 0, users = [] } = {}) {
  const db = new Map(users.map((u) => [u.id, structuredClone(u)]));
  let creates = 0;
  let deletes = 0;
  return {
    db,
    auth: {
      admin: {
        createUser: async (input) => {
          creates += 1;
          if (creates === failCreateAt)
            return { data: null, error: new Error('synthetic secret') };
          const id = uuid(creates);
          const user = {
            id,
            email: input.email,
            app_metadata: input.app_metadata,
          };
          db.set(id, user);
          return { data: { user }, error: null };
        },
        updateUserById: async (id, input) => {
          const user = db.get(id);
          Object.assign(user, input);
          return { data: { user }, error: null };
        },
        listUsers: async () => ({
          data: { users: [...db.values()] },
          error: null,
        }),
        getUserById: async (id) =>
          db.has(id)
            ? { data: { user: db.get(id) }, error: null }
            : {
                data: null,
                error: Object.assign(new Error('not found'), { status: 404 }),
              },
        deleteUser: async (id) => {
          deletes += 1;
          if (deletes === failDeleteAt)
            return { data: null, error: new Error('synthetic secret') };
          db.delete(id);
          return { data: {}, error: null };
        },
      },
    },
  };
}

function temporaryState() {
  return mkdtemp(join(tmpdir(), 'saha-poc-test-')).then((dir) => ({
    dir,
    file: join(dir, 'state.json'),
    save: (state) =>
      saveState(state, { stateDir: dir, stateFile: join(dir, 'state.json') }),
    remove: () => rm(dir, { recursive: true, force: true }),
  }));
}

test('first and second synthetic-user creation failures remain explicit and recoverable', async () => {
  for (const failCreateAt of [1, 2]) {
    const admin = fakeAdmin({ failCreateAt });
    const state = await temporaryState();
    const runId = uuid(99);
    await assert.rejects(
      createSyntheticUsers({
        admin,
        runId,
        projectRef: devRef,
        projectUrl: good.SUPABASE_URL,
        save: state.save,
        passwordFactory: () => 'not persisted',
      }),
      (error) => !error.message.includes('synthetic secret'),
    );
    await state.save({
      projectRef: devRef,
      projectUrl: good.SUPABASE_URL,
      marker: 'saha-totp-poc-',
      runId,
      users: [],
    });
    await deleteRecorded(
      admin,
      {
        projectRef: devRef,
        projectUrl: good.SUPABASE_URL,
        marker: 'saha-totp-poc-',
        runId,
        users: [],
      },
      {
        paths: { stateFile: state.file },
        removeState: async () => rm(state.file, { force: true }),
      },
    );
    assert.equal(admin.db.size, 0);
    await state.remove();
  }
});

test('run-marker recovery finds a created user before its ID was written', async () => {
  const runId = uuid(88);
  const user = {
    id: uuid(8),
    email: `saha-totp-poc-admin-candidate-a-${runId}-nonce@example.invalid`,
    app_metadata: {
      saha_auth_poc: 'saha-totp-poc-',
      saha_auth_poc_run_id: runId,
    },
  };
  const admin = fakeAdmin({ users: [user] });
  const state = await temporaryState();
  await state.save({
    projectRef: devRef,
    projectUrl: good.SUPABASE_URL,
    marker: 'saha-totp-poc-',
    runId,
    users: [],
  });
  await deleteRecorded(
    admin,
    {
      projectRef: devRef,
      projectUrl: good.SUPABASE_URL,
      marker: 'saha-totp-poc-',
      runId,
      users: [],
    },
    {
      paths: { stateFile: state.file },
      removeState: async () => rm(state.file, { force: true }),
    },
  );
  assert.equal(admin.db.size, 0);
  await state.remove();
});

test('MFA enrollment, verification, refresh, unenrollment and sign-out failures reject safely', async () => {
  const failAt = ['enroll', 'verify', 'refresh', 'unenroll', 'signOut'];
  for (const failure of failAt) {
    const callCount = new Map();
    const shouldFail = (name) => {
      const n = (callCount.get(name) || 0) + 1;
      callCount.set(name, n);
      return name === failure;
    };
    const userClient = {
      auth: {
        signInWithPassword: async () => ({ data: { session: {} } }),
        mfa: {
          enroll: async () =>
            shouldFail('enroll')
              ? { error: new Error('secret') }
              : {
                  data: {
                    id: uuid(330 + (callCount.get('enroll') || 1)),
                    totp: { uri: 'otpauth://synthetic', secret: 'TOTPSECRET' },
                  },
                },
          challenge: async () => ({ data: { id: 'challenge' } }),
          verify: async () =>
            shouldFail('verify')
              ? { error: new Error('secret') }
              : {
                  data: {
                    access_token: jwt(
                      uuid(340 + (callCount.get('verify') || 1)),
                    ),
                  },
                },
          listFactors: async () => ({
            data: { totp: [{ id: uuid(331) }, { id: uuid(333) }], phone: [] },
          }),
          unenroll: async () =>
            shouldFail('unenroll')
              ? { error: new Error('secret') }
              : { data: {} },
        },
        refreshSession: async () =>
          shouldFail('refresh')
            ? { error: new Error('secret') }
            : {
                data: {
                  session: {
                    access_token: jwt(
                      uuid(350 + (callCount.get('refresh') || 1)),
                    ),
                  },
                },
              },
        signOut: async () =>
          shouldFail('signOut') ? { error: new Error('secret') } : { data: {} },
      },
    };
    const io = {
      question: async (prompt) =>
        prompt.includes('Type SHOW')
          ? 'SHOW'
          : prompt.startsWith('Enter current')
            ? '123456'
            : '',
    };
    const users = [
      { label: 'a', email: 'a', password: 'pw' },
      { label: 'b', email: 'b', password: 'pw' },
    ];
    await assert.rejects(
      runMfaLifecycle({
        admin: {},
        users,
        io,
        url: good.SUPABASE_URL,
        publicKey: good.SUPABASE_PUBLISHABLE_KEY,
        createUserClient: () => userClient,
        log: () => {},
        reveal: async () => {},
        pause: async () => 'continue',
        state: { users: [], observations: [] },
      }),
      (error) => !error.message.includes('secret'),
    );
  }
});

test('partial deletion failure is reported and repeated cleanup is idempotent', async () => {
  const runId = uuid(77);
  const users = [1, 2].map((n) => ({
    id: uuid(n),
    email: `saha-totp-poc-u${n}-${runId}@example.invalid`,
    app_metadata: {
      saha_auth_poc: 'saha-totp-poc-',
      saha_auth_poc_run_id: runId,
      saha_auth_poc_user_id: uuid(n),
    },
  }));
  const admin = fakeAdmin({ users, failDeleteAt: 2 });
  const state = await temporaryState();
  let current = {
    projectRef: devRef,
    projectUrl: good.SUPABASE_URL,
    marker: 'saha-totp-poc-',
    runId,
    users: users.map((u) => ({
      id: u.id,
      email: u.email,
      runId,
      marker: 'saha-totp-poc-',
    })),
  };
  const save = async (s) => {
    current = s;
    await state.save(s);
  };
  await assert.rejects(
    deleteRecorded(admin, current, {
      saveState: save,
      paths: { stateFile: state.file },
      removeState: async () => rm(state.file, { force: true }),
    }),
    /Supabase operation failed/,
  );
  assert.equal(admin.db.size, 1);
  await deleteRecorded(admin, current, {
    saveState: save,
    paths: { stateFile: state.file },
    removeState: async () => rm(state.file, { force: true }),
  });
  await deleteRecorded(
    admin,
    { ...current, users: [] },
    {
      saveState: save,
      paths: { stateFile: state.file },
      removeState: async () => rm(state.file, { force: true }),
    },
  );
  assert.equal(admin.db.size, 0);
  await state.remove();
});

test('identity ID/marker mismatches and unrelated users are never deleted', async () => {
  const runId = uuid(66);
  const realish = {
    id: uuid(6),
    email: `saha-totp-poc-same-prefix-${runId}@example.invalid`,
    app_metadata: {
      saha_auth_poc: 'saha-totp-poc-',
      saha_auth_poc_run_id: uuid(65),
      saha_auth_poc_user_id: uuid(6),
    },
  };
  const admin = fakeAdmin({ users: [realish] });
  const state = await temporaryState();
  const stateObject = {
    projectRef: devRef,
    projectUrl: good.SUPABASE_URL,
    marker: 'saha-totp-poc-',
    runId,
    users: [
      { id: realish.id, email: realish.email, runId, marker: 'saha-totp-poc-' },
    ],
  };
  await assert.rejects(
    deleteRecorded(admin, stateObject, { paths: { stateFile: state.file } }),
    /marker did not match/,
  );
  assert.equal(admin.db.size, 1);
  await state.remove();
});

test('heartbeat SQL is read-only and scoped to the one synthetic user and session', () => {
  const association = heartbeatAssociationSql(uuid(901), uuid(902));
  const cleanupSql = heartbeatCleanupSql(uuid(901));
  const revocationSql = heartbeatRevocationSql(uuid(901), uuid(902));
  const staleObservation = staleJwtObservationSql(uuid(901), uuid(902));
  assert.match(association, /app_private\.session_activity/);
  assert.match(association, /auth\.sessions/);
  assert.match(association, /activity_role/);
  assert.match(association, /association_matches/);
  assert.match(association, new RegExp(uuid(901)));
  assert.match(association, new RegExp(uuid(902)));
  assert.match(cleanupSql, /session_activity_absent/);
  assert.match(cleanupSql, new RegExp(uuid(901)));
  assert.match(revocationSql, /auth_session_absent/);
  assert.match(revocationSql, new RegExp(uuid(901)));
  assert.match(revocationSql, new RegExp(uuid(902)));
  assert.match(staleObservation, /auth_session_absent/);
  assert.match(staleObservation, /activity_last_seen_at/);
  assert.doesNotMatch(
    `${association}${cleanupSql}${revocationSql}${staleObservation}`,
    /INSERT|UPDATE|DELETE|DROP/i,
  );
  assert.throws(() => heartbeatAssociationSql('real-user', uuid(902)));
  assert.throws(() => heartbeatRevocationSql(uuid(901), 'bad-session'));
  assert.throws(() => staleJwtObservationSql(uuid(901), 'bad-session'));
});

test('heartbeat request uses the publishable key and user JWT without exposing response data', async () => {
  let request;
  const result = await heartbeatRequest({
    url: good.SUPABASE_URL,
    publicKey: good.SUPABASE_PUBLISHABLE_KEY,
    accessToken: 'synthetic-user-jwt',
    fetchImpl: async (url, init) => {
      request = { url, init };
      return new Response('true', { status: 200 });
    },
  });
  assert.deepEqual(result, { kind: 'success', status: 200 });
  assert.equal(
    request.url,
    `${good.SUPABASE_URL}/rest/v1/rpc/touch_current_session`,
  );
  assert.equal(request.init.method, 'POST');
  assert.equal(request.init.headers.apikey, good.SUPABASE_PUBLISHABLE_KEY);
  assert.equal(request.init.headers.Authorization, 'Bearer synthetic-user-jwt');
  assert.equal(request.init.body, '{}');
  const rejected = await heartbeatRequest({
    url: good.SUPABASE_URL,
    publicKey: good.SUPABASE_PUBLISHABLE_KEY,
    accessToken: 'synthetic-stale-jwt',
    fetchImpl: async () =>
      new Response('sensitive body omitted', { status: 401 }),
  });
  assert.deepEqual(rejected, { kind: 'http_error', status: 401 });
});

test('heartbeat diagnostics distinguish transport, HTTP, RPC, false, and malformed responses without details', async () => {
  const call = (fetchImpl) =>
    heartbeatRequest({
      url: good.SUPABASE_URL,
      publicKey: good.SUPABASE_PUBLISHABLE_KEY,
      accessToken: 'synthetic-user-jwt',
      fetchImpl,
    });
  const outcomes = [
    [
      await call(async () => {
        throw new Error('token=do-not-show');
      }),
      'transport_error',
    ],
    [
      await call(
        async () =>
          new Response('{"message":"secret","code":"42501"}', { status: 403 }),
      ),
      'rpc_error',
    ],
    [
      await call(
        async () =>
          new Response('{"message":"credential","code":"PGRST202"}', {
            status: 404,
          }),
      ),
      'rpc_error',
    ],
    [
      await call(
        async () =>
          new Response('{"message":"private detail"}', { status: 502 }),
      ),
      'http_error',
    ],
    [
      await call(async () => new Response('false', { status: 200 })),
      'json_false',
    ],
    [
      await call(
        async () => new Response('{"private":"value"}', { status: 200 }),
      ),
      'unexpected_response',
    ],
    [
      await call(
        async () =>
          new Response('<html>private detail</html>', { status: 200 }),
      ),
      'unexpected_response',
    ],
  ];
  for (const [result, kind] of outcomes) assert.equal(result.kind, kind);
  const diagnostics = outcomes.map(([result]) =>
    sanitizedDiagnostic('heartbeat.request', heartbeatRequestError(result)),
  );
  assert.match(diagnostics[0], /category=heartbeat_transport_error/);
  assert.match(
    diagnostics[1],
    /category=heartbeat_rpc_error http_status=403 api_error_code=42501/,
  );
  assert.match(
    diagnostics[2],
    /category=heartbeat_rpc_error http_status=404 api_error_code=PGRST202/,
  );
  assert.match(diagnostics[3], /category=heartbeat_http_error http_status=502/);
  assert.match(diagnostics[4], /category=heartbeat_json_false http_status=200/);
  assert.match(
    diagnostics[5],
    /category=heartbeat_unexpected_response http_status=200 response_format=object/,
  );
  assert.match(diagnostics[6], /response_format=invalid_json/);
  assert.doesNotMatch(
    diagnostics.join('\n'),
    /do-not-show|secret|credential|private detail|token=/i,
  );
  assert.doesNotMatch(
    JSON.stringify(outcomes),
    /do-not-show|secret|credential|private detail|token=/i,
  );
});

test('claim diagnostic RPC validates exact six-boolean response and never calls heartbeat', async () => {
  const diagnostics = Object.fromEntries(
    [
      'individual_subject_present',
      'json_subject_present',
      'subject_sources_match',
      'session_id_present_and_valid',
      'auth_session_matches',
      'would_resolve_customer',
    ].map((key) => [key, true]),
  );
  let requestCount = 0;
  const result = await claimDiagnosticRequest({
    url: good.SUPABASE_URL,
    publicKey: good.SUPABASE_PUBLISHABLE_KEY,
    accessToken: 'synthetic-user-jwt',
    fetchImpl: async (url, init) => {
      requestCount += 1;
      assert.equal(
        url,
        `${good.SUPABASE_URL}/rest/v1/rpc/saha_heartbeat_claim_diagnostic`,
      );
      assert.equal(init.method, 'POST');
      assert.equal(init.body, '{}');
      return Response.json([diagnostics]);
    },
  });
  assert.deepEqual(result, { kind: 'success', status: 200, diagnostics });
  assert.equal(requestCount, 1);

  const malformed = await claimDiagnosticRequest({
    url: good.SUPABASE_URL,
    publicKey: good.SUPABASE_PUBLISHABLE_KEY,
    accessToken: 'synthetic-user-jwt',
    fetchImpl: async () =>
      Response.json([{ ...diagnostics, user_id: uuid(9) }]),
  });
  assert.deepEqual(malformed, {
    kind: 'unexpected_response_schema',
    status: 200,
  });
});

test('claim diagnostic mode creates one marked role-free user, invokes only its RPC once, and safely cleans', async () => {
  const state = await temporaryState();
  const admin = fakeAdmin();
  const userId = uuid(1);
  const token = jwt(uuid(951), 'aal1', userId);
  const answers = [
    `RUN SAHA CLAIM DIAGNOSTIC for ${good.SUPABASE_URL}`,
    'PASS',
  ];
  const output = [];
  const errors = [];
  const calls = [];
  let createCount = 0;
  const originalCreate = admin.auth.admin.createUser;
  admin.auth.admin.createUser = async (input) => {
    createCount += 1;
    assert.equal(input.email_confirm, true);
    assert.equal(input.app_metadata.saha_auth_poc_label, 'claim-diagnostic');
    assert.equal(input.app_metadata.saha_auth_poc_run_id, uuid(952));
    return originalCreate(input);
  };
  const diagnostics = Object.fromEntries(
    [
      'individual_subject_present',
      'json_subject_present',
      'subject_sources_match',
      'session_id_present_and_valid',
      'auth_session_matches',
      'would_resolve_customer',
    ].map((key) => [key, true]),
  );
  try {
    process.exitCode = 0;
    await runClaimDiagnostic({
      env: good,
      stateFile: state.file,
      stateDir: state.dir,
      io: { question: async () => answers.shift(), close() {} },
      deps: {
        validateCliProjectLink: async (ref) => assert.equal(ref, devRef),
        stat: async () => {
          const error = new Error('missing');
          error.code = 'ENOENT';
          throw error;
        },
        admin,
        randomUUID: () => uuid(952),
        passwordFactory: () => 'never-log-this-password',
        saveState: (value, options) => saveState(value, options),
        removeState: (file, options) => rm(file, options),
        createUserClient: (url, key) => {
          assert.equal(url, good.SUPABASE_URL);
          assert.equal(key, good.SUPABASE_PUBLISHABLE_KEY);
          return {
            auth: {
              signInWithPassword: async ({ email, password }) => {
                assert.equal(password, 'never-log-this-password');
                const record = [...admin.db.values()][0];
                assert.equal(email, record.email);
                return {
                  data: {
                    session: { access_token: token },
                    user: { id: userId },
                  },
                  error: null,
                };
              },
            },
          };
        },
        fetchImpl: async (url, init) => {
          calls.push({ url, init });
          return Response.json([diagnostics]);
        },
        log: (line) => output.push(line),
        error: (line) => errors.push(line),
      },
    });
    assert.equal(createCount, 1);
    assert.equal(calls.length, 1);
    assert.match(calls[0].url, /saha_heartbeat_claim_diagnostic$/);
    assert.doesNotMatch(calls[0].url, /touch_current_session$/);
    assert.equal(calls[0].init.body, '{}');
    assert.ok(output.some((line) => line === 'subject_sources_match=true'));
    assert.ok(output.some((line) => line === 'would_resolve_customer=true'));
    assert.ok(output.some((line) => line.includes('cleanup verified')));
    assert.deepEqual(errors, []);
    assert.doesNotMatch(
      [...output, ...errors].join('\n'),
      new RegExp(
        `${userId}|never-log-this-password|synthetic-user-jwt|@example\\.invalid`,
      ),
    );
    assert.equal(admin.db.size, 0);
    await assert.rejects(readFile(state.file));
    assert.equal(process.exitCode, 0);
  } finally {
    process.exitCode = 0;
    await state.remove();
  }
});

test('claim diagnostic production target is denied before client creation or network access', async () => {
  let externalCalls = 0;
  const production = {
    ...good,
    SAHA_DEV_SUPABASE_PROJECT_REF: 'bifarfiannbergjsgkzz',
    SUPABASE_URL: 'https://bifarfiannbergjsgkzz.supabase.co',
  };
  await assert.rejects(
    runClaimDiagnostic({
      env: production,
      deps: {
        createAdminClient: () => {
          externalCalls += 1;
        },
        fetchImpl: async () => {
          externalCalls += 1;
        },
      },
    }),
    /protected production project/,
  );
  assert.equal(externalCalls, 0);
});

test('claim diagnostic requires fresh project-bound confirmation before mutation and preserves unrelated state', async () => {
  const state = await temporaryState();
  let adminCalls = 0;
  let networkCalls = 0;
  const safeErrors = [];
  try {
    process.exitCode = 0;
    await runClaimDiagnostic({
      env: good,
      stateFile: state.file,
      stateDir: state.dir,
      io: {
        question: async () => 'RUN SAHA CLAIM DIAGNOSTIC',
        close() {},
      },
      deps: {
        validateCliProjectLink: async () => {},
        stat: async () => {
          await writeFile(state.file, 'operator-owned-existing-state');
          const error = new Error('missing before simulated race');
          error.code = 'ENOENT';
          throw error;
        },
        admin: {
          auth: {
            admin: {
              createUser: async () => {
                adminCalls += 1;
              },
            },
          },
        },
        fetchImpl: async () => {
          networkCalls += 1;
        },
        error: (line) => safeErrors.push(line),
      },
    });
    assert.equal(process.exitCode, 1);
    assert.equal(adminCalls, 0);
    assert.equal(networkCalls, 0);
    assert.match(safeErrors[0], /category=confirmation_mismatch/);
    assert.equal(
      await readFile(state.file, 'utf8'),
      'operator-owned-existing-state',
    );
  } finally {
    process.exitCode = 0;
    await state.remove();
  }
});

test('claim diagnostic reports partial cleanup and retains recovery state', async () => {
  const state = await temporaryState();
  const admin = fakeAdmin({ failDeleteAt: 1 });
  const messages = [];
  const diagnostics = Object.fromEntries(
    [
      'individual_subject_present',
      'json_subject_present',
      'subject_sources_match',
      'session_id_present_and_valid',
      'auth_session_matches',
      'would_resolve_customer',
    ].map((key) => [key, true]),
  );
  const answers = [
    `RUN SAHA CLAIM DIAGNOSTIC for ${good.SUPABASE_URL}`,
    'PASS',
  ];
  try {
    process.exitCode = 0;
    await runClaimDiagnostic({
      env: good,
      stateFile: state.file,
      stateDir: state.dir,
      io: { question: async () => answers.shift(), close() {} },
      deps: {
        validateCliProjectLink: async () => {},
        stat: async () => {
          const error = new Error('missing');
          error.code = 'ENOENT';
          throw error;
        },
        admin,
        randomUUID: () => uuid(953),
        saveState: (value, options) => saveState(value, options),
        createUserClient: () => ({
          auth: {
            signInWithPassword: async () => ({
              data: {
                session: { access_token: jwt(uuid(954), 'aal1', uuid(1)) },
                user: { id: uuid(1) },
              },
              error: null,
            }),
          },
        }),
        fetchImpl: async () => Response.json([diagnostics]),
        log: (line) => messages.push(line),
        error: (line) => messages.push(line),
      },
    });
    assert.equal(process.exitCode, 2);
    assert.ok(messages.some((line) => line.includes('cleanup_unverified')));
    const retained = JSON.parse(await readFile(state.file, 'utf8'));
    assert.equal(retained.users.length, 1);
    assert.equal(admin.db.size, 1);
  } finally {
    process.exitCode = 0;
    await state.remove();
  }
});

test('focused heartbeat flow creates one role-free user, verifies results, revokes, and cleans safely', async () => {
  const state = await temporaryState();
  const admin = fakeAdmin();
  const userId = uuid(1);
  const sessionId = uuid(910);
  const accessToken = jwt(sessionId, 'aal1', userId);
  const prompts = [
    `RUN SAHA HEARTBEAT TEST for ${good.SUPABASE_URL}`,
    'PASS',
    'PASS',
    'PASS',
  ];
  const logs = [];
  const persistedStates = [];
  let createCount = 0;
  let createInput;
  const originalCreate = admin.auth.admin.createUser;
  admin.auth.admin.createUser = async (input) => {
    createCount += 1;
    createInput = input;
    return originalCreate(input);
  };
  let signOutScope;
  const eventOrder = [];
  let fetchCalls = 0;
  try {
    process.exitCode = 0;
    await runHeartbeat({
      env: good,
      stateFile: state.file,
      stateDir: state.dir,
      io: { question: async () => prompts.shift(), close() {} },
      deps: {
        validateCliProjectLink: async (ref) => assert.equal(ref, devRef),
        admin,
        saveState: async (value, options) => {
          persistedStates.push(structuredClone(value));
          await saveState(value, options);
        },
        randomUUID: (() => {
          let i = 0;
          return () => uuid(920 + i++);
        })(),
        createUserClient: () => ({
          auth: {
            signInWithPassword: async () => ({
              data: {
                user: { id: userId },
                session: { access_token: accessToken },
              },
              error: null,
            }),
            signOut: async ({ scope }) => {
              signOutScope = scope;
              eventOrder.push('global-sign-out');
              return { data: {}, error: null };
            },
          },
        }),
        fetchImpl: async (_url, init) => {
          fetchCalls += 1;
          eventOrder.push('heartbeat');
          assert.equal(init.headers.apikey, good.SUPABASE_PUBLISHABLE_KEY);
          assert.equal(init.headers.Authorization, `Bearer ${accessToken}`);
          return new Response('true', { status: 200 });
        },
        log: (message) => logs.push(message),
      },
    });
    assert.equal(admin.db.size, 0);
    assert.equal(createCount, 1);
    assert.match(createInput.email, /heartbeat-customer/);
    assert.equal(typeof createInput.password, 'string');
    assert.ok(createInput.password.length > 20);
    assert.equal('role' in createInput.app_metadata, false);
    assert.equal(fetchCalls, 1);
    assert.equal(signOutScope, 'global');
    assert.deepEqual(eventOrder, ['heartbeat', 'global-sign-out']);
    assert.match(logs.join('\n'), /HTTP 200, JSON true/);
    assert.match(logs.join('\n'), /auth_session_absent/);
    assert.match(logs.join('\n'), /session_activity_absent/);
    assert.doesNotMatch(logs.join('\n'), /stale.token|retry/i);
    assert.equal(logs.includes(createInput.password), false);
    assert.doesNotMatch(logs.join('\n'), /synthetic-user-jwt|header\./);
    assert.equal(
      JSON.stringify(persistedStates).includes(createInput.password),
      false,
    );
    assert.equal(process.exitCode, 0);
  } finally {
    process.exitCode = 0;
    await state.remove();
  }
});

test('stale-JWT mode makes two ordered calls, requires verified revocation, and redacts token state', async () => {
  const state = await temporaryState();
  const admin = fakeAdmin();
  const userId = uuid(1);
  const sessionId = uuid(980);
  const accessToken = jwtWithExpiry(sessionId, userId);
  const requiredConfirmation = `RUN SAHA STALE JWT TEST for ${good.SUPABASE_URL}`;
  const logs = [];
  const errors = [];
  const events = [];
  const saved = [];
  let promptIndex = 0;
  let fetchCalls = 0;
  let signOutComplete = false;
  try {
    process.exitCode = 0;
    await runStaleJwt({
      env: good,
      stateFile: state.file,
      stateDir: state.dir,
      io: {
        question: async (prompt) => {
          promptIndex += 1;
          if (promptIndex === 1) {
            assert.match(prompt, /RUN SAHA STALE JWT TEST/);
            return requiredConfirmation;
          }
          if (promptIndex === 2) {
            events.push('positive-sql-confirmed');
            return 'PASS';
          }
          if (promptIndex === 3) {
            events.push('revocation-sql-confirmed');
            return 'PASS';
          }
          if (promptIndex === 4) {
            events.push('post-stale-sql-confirmed');
            return 'PASS';
          }
          events.push('final-cleanup-sql-confirmed');
          return 'PASS';
        },
        close() {},
      },
      deps: {
        now: () => Date.now(),
        validateCliProjectLink: async (ref) => assert.equal(ref, devRef),
        admin,
        passwordFactory: () => 'stale-test-password-never-log',
        randomUUID: (() => {
          let i = 981;
          return () => uuid(i++);
        })(),
        saveState: async (value, options) => {
          saved.push(structuredClone(value));
          await saveState(value, options);
        },
        createUserClient: () => ({
          auth: {
            signInWithPassword: async () => ({
              data: {
                user: { id: userId },
                session: { access_token: accessToken },
              },
              error: null,
            }),
            signOut: async ({ scope }) => {
              assert.equal(scope, 'global');
              signOutComplete = true;
              events.push('sign-out');
              return { data: {}, error: null };
            },
          },
        }),
        fetchImpl: async (_url, init) => {
          fetchCalls += 1;
          assert.equal(init.headers.Authorization, `Bearer ${accessToken}`);
          if (fetchCalls === 1) {
            events.push('positive-heartbeat');
            assert.equal(signOutComplete, false);
            return new Response('true', { status: 200 });
          }
          events.push('stale-heartbeat');
          assert.equal(signOutComplete, true);
          assert.ok(
            events.indexOf('revocation-sql-confirmed') <
              events.indexOf('stale-heartbeat'),
          );
          return new Response('false', { status: 200 });
        },
        log: (message) => logs.push(message),
        error: (message) => errors.push(message),
      },
    });
    assert.equal(fetchCalls, 2);
    assert.equal(promptIndex, 5);
    assert.deepEqual(events, [
      'positive-heartbeat',
      'positive-sql-confirmed',
      'sign-out',
      'revocation-sql-confirmed',
      'stale-heartbeat',
      'post-stale-sql-confirmed',
      'final-cleanup-sql-confirmed',
    ]);
    assert.equal(admin.db.size, 0);
    assert.equal(process.exitCode, 0);
    assert.match(logs.join('\n'), /Positive control: HTTP 200, JSON true/);
    assert.match(logs.join('\n'), /Stale JWT heartbeat: HTTP 200, JSON false/);
    assert.match(logs.join('\n'), /activity_last_seen_at/);
    assert.doesNotMatch(logs.join('\n'), /stale-test-password-never-log/);
    assert.doesNotMatch(logs.join('\n'), new RegExp(accessToken));
    assert.equal(JSON.stringify(saved).includes(accessToken), false);
    assert.equal(
      JSON.stringify(saved).includes('stale-test-password-never-log'),
      false,
    );
    assert.deepEqual(errors, []);
  } finally {
    process.exitCode = 0;
    await state.remove();
  }
});

test('stale-JWT mode stops before stale call unless session absence is confirmed', async () => {
  const state = await temporaryState();
  const admin = fakeAdmin();
  const userId = uuid(1);
  const accessToken = jwtWithExpiry(uuid(990), userId);
  const prompts = [
    `RUN SAHA STALE JWT TEST for ${good.SUPABASE_URL}`,
    'PASS',
    'NO',
    'PASS',
  ];
  let fetchCalls = 0;
  try {
    process.exitCode = 0;
    await runStaleJwt({
      env: good,
      stateFile: state.file,
      stateDir: state.dir,
      io: { question: async () => prompts.shift(), close() {} },
      deps: {
        validateCliProjectLink: async () => {},
        admin,
        randomUUID: (() => {
          let i = 991;
          return () => uuid(i++);
        })(),
        createUserClient: () => ({
          auth: {
            signInWithPassword: async () => ({
              data: {
                user: { id: userId },
                session: { access_token: accessToken },
              },
              error: null,
            }),
            signOut: async () => ({ data: {}, error: null }),
          },
        }),
        fetchImpl: async () => {
          fetchCalls += 1;
          return new Response('true', { status: 200 });
        },
        log: () => {},
        error: () => {},
      },
    });
    assert.equal(fetchCalls, 1);
    assert.equal(admin.db.size, 0);
    assert.equal(process.exitCode, 1);
  } finally {
    process.exitCode = 0;
    await state.remove();
  }
});

test('stale-JWT mode refuses to use an expired or near-expiry token', async () => {
  const state = await temporaryState();
  const admin = fakeAdmin();
  const userId = uuid(1);
  const nearExpiry = jwtWithExpiry(
    uuid(993),
    userId,
    Math.floor(Date.now() / 1000) + 5,
  );
  const prompts = [`RUN SAHA STALE JWT TEST for ${good.SUPABASE_URL}`, 'PASS'];
  let fetchCalls = 0;
  const errors = [];
  try {
    process.exitCode = 0;
    await runStaleJwt({
      env: good,
      stateFile: state.file,
      stateDir: state.dir,
      io: { question: async () => prompts.shift(), close() {} },
      deps: {
        validateCliProjectLink: async () => {},
        admin,
        randomUUID: (() => {
          let i = 994;
          return () => uuid(i++);
        })(),
        createUserClient: () => ({
          auth: {
            signInWithPassword: async () => ({
              data: {
                user: { id: userId },
                session: { access_token: nearExpiry },
              },
              error: null,
            }),
            signOut: async () => ({ data: {}, error: null }),
          },
        }),
        fetchImpl: async () => {
          fetchCalls += 1;
          return new Response('true', { status: 200 });
        },
        log: () => {},
        error: (message) => errors.push(message),
      },
    });
    assert.equal(fetchCalls, 0);
    assert.equal(admin.db.size, 0);
    assert.equal(process.exitCode, 1);
    assert.match(errors.join('\n'), /safety_guard/);
    assert.doesNotMatch(errors.join('\n'), new RegExp(nearExpiry));
  } finally {
    process.exitCode = 0;
    await state.remove();
  }
});

test('stale-JWT mode rejects production and unexpected targets before Auth or HTTP access', async () => {
  let networkCalls = 0;
  let authCalls = 0;
  const envs = [
    {
      ...good,
      SAHA_DEV_SUPABASE_PROJECT_REF: 'bifarfiannbergjsgkzz',
      SUPABASE_URL: 'https://bifarfiannbergjsgkzz.supabase.co',
    },
    { ...good, SUPABASE_URL: 'https://unexpected.supabase.co' },
  ];
  for (const env of envs) {
    await assert.rejects(
      runStaleJwt({
        env,
        io: { question: async () => 'not-confirmed' },
        deps: {
          createAdminClient: () => {
            authCalls += 1;
            throw new Error('must not create client');
          },
          fetchImpl: async () => {
            networkCalls += 1;
          },
        },
      }),
    );
  }
  assert.equal(networkCalls, 0);
  assert.equal(authCalls, 0);
});

test('stale-JWT mode fails closed on an unexpected stale response without retrying', async () => {
  const state = await temporaryState();
  const admin = fakeAdmin();
  const userId = uuid(1);
  const accessToken = jwtWithExpiry(uuid(995), userId);
  const prompts = [
    `RUN SAHA STALE JWT TEST for ${good.SUPABASE_URL}`,
    'PASS',
    'PASS',
    'PASS',
    'NOT PASS',
    'PASS',
  ];
  const errors = [];
  let fetchCalls = 0;
  try {
    process.exitCode = 0;
    await runStaleJwt({
      env: good,
      stateFile: state.file,
      stateDir: state.dir,
      io: { question: async () => prompts.shift(), close() {} },
      deps: {
        validateCliProjectLink: async () => {},
        admin,
        randomUUID: (() => {
          let i = 996;
          return () => uuid(i++);
        })(),
        createUserClient: () => ({
          auth: {
            signInWithPassword: async () => ({
              data: {
                user: { id: userId },
                session: { access_token: accessToken },
              },
              error: null,
            }),
            signOut: async () => ({ data: {}, error: null }),
          },
        }),
        fetchImpl: async () => {
          fetchCalls += 1;
          return new Response('true', { status: 200 });
        },
        log: () => {},
        error: (message) => errors.push(message),
      },
    });
    assert.equal(fetchCalls, 2);
    assert.equal(admin.db.size, 0);
    assert.equal(process.exitCode, 2);
    assert.match(errors.join('\n'), /stale_jwt_not_rejected/);
    assert.match(errors.join('\n'), /cleanup_unverified/);
    const retained = JSON.parse(await readFile(state.file, 'utf8'));
    assert.equal(retained.mode, 'stale-jwt');
    assert.equal(JSON.stringify(retained).includes(accessToken), false);
  } finally {
    process.exitCode = 0;
    await state.remove();
  }
});

test('heartbeat malformed JWT claims prevent the RPC and retain state when cleanup SQL is unconfirmed', async () => {
  const state = await temporaryState();
  const admin = fakeAdmin();
  const prompts = [
    `RUN SAHA HEARTBEAT TEST for ${good.SUPABASE_URL}`,
    'not-pass',
  ];
  const errors = [];
  let fetchCalls = 0;
  try {
    process.exitCode = 0;
    await runHeartbeat({
      env: good,
      stateFile: state.file,
      stateDir: state.dir,
      io: { question: async () => prompts.shift(), close() {} },
      deps: {
        validateCliProjectLink: async () => {},
        admin,
        randomUUID: (() => {
          let next = 950;
          return () => uuid(next++);
        })(),
        createUserClient: () => ({
          auth: {
            signInWithPassword: async () => ({
              data: {
                user: { id: uuid(1) },
                session: { access_token: 'malformed.jwt' },
              },
              error: null,
            }),
            signOut: async () => ({ data: {}, error: null }),
          },
        }),
        fetchImpl: async () => {
          fetchCalls += 1;
          return new Response('true', { status: 200 });
        },
        error: (message) => errors.push(message),
      },
    });
    assert.equal(fetchCalls, 0);
    assert.equal(admin.db.size, 0);
    assert.equal(process.exitCode, 2);
    assert.match(errors.join('\n'), /cleanup_unverified/);
    assert.doesNotMatch(errors.join('\n'), /malformed\.jwt/);
    const retained = JSON.parse(await readFile(state.file, 'utf8'));
    assert.equal(retained.users.length, 1);
  } finally {
    process.exitCode = 0;
    await state.remove();
  }
});

test('heartbeat unexpected RPC response stops after one call and never retries', async () => {
  const state = await temporaryState();
  const admin = fakeAdmin();
  const prompts = [
    `RUN SAHA HEARTBEAT TEST for ${good.SUPABASE_URL}`,
    'SKIP',
    'PASS',
  ];
  const errors = [];
  let fetchCalls = 0;
  try {
    process.exitCode = 0;
    await runHeartbeat({
      env: good,
      stateFile: state.file,
      stateDir: state.dir,
      io: { question: async () => prompts.shift(), close() {} },
      deps: {
        validateCliProjectLink: async () => {},
        admin,
        randomUUID: (() => {
          let next = 960;
          return () => uuid(next++);
        })(),
        createUserClient: () => ({
          auth: {
            signInWithPassword: async () => ({
              data: {
                user: { id: uuid(1) },
                session: { access_token: jwt(uuid(961), 'aal1', uuid(1)) },
              },
              error: null,
            }),
            signOut: async () => ({ data: {}, error: null }),
          },
        }),
        fetchImpl: async () => {
          fetchCalls += 1;
          return Response.json({ unexpected: 'sensitive-body' });
        },
        error: (message) => errors.push(message),
      },
    });
    assert.equal(fetchCalls, 1);
    assert.equal(admin.db.size, 0);
    assert.equal(process.exitCode, 1);
    assert.match(errors.join('\n'), /heartbeat_unexpected_response/);
    assert.doesNotMatch(errors.join('\n'), /sensitive-body/);
  } finally {
    process.exitCode = 0;
    await state.remove();
  }
});

test('heartbeat crash recovery deletes only the run-marked user and retains state until SQL PASS', async () => {
  const localState = await temporaryState();
  const runId = uuid(970);
  const userId = uuid(971);
  const email = `saha-totp-poc-heartbeat-customer-${runId}@example.invalid`;
  const syntheticUser = {
    id: userId,
    email,
    app_metadata: {
      saha_auth_poc: 'saha-totp-poc-',
      saha_auth_poc_run_id: runId,
      saha_auth_poc_user_id: userId,
    },
  };
  const unrelatedUser = {
    id: uuid(972),
    email: 'unrelated@example.invalid',
    app_metadata: { saha_auth_poc: 'other-marker' },
  };
  const admin = fakeAdmin({ users: [syntheticUser, unrelatedUser] });
  const state = {
    mode: 'heartbeat',
    projectRef: devRef,
    projectUrl: good.SUPABASE_URL,
    marker: 'saha-totp-poc-',
    runId,
    users: [],
    observations: [],
  };
  const prompts = [
    `CLEAN UP SAHA TOTP POC for ${good.SUPABASE_URL}`,
    'not-pass',
  ];
  const logs = [];
  let stateRemoved = false;
  await assert.rejects(
    cleanup({
      env: good,
      io: { question: async () => prompts.shift(), close() {} },
      deps: {
        validateCliProjectLink: async () => {},
        loadState: async () => state,
        admin,
        saveState: async () => {},
        stateFile: localState.file,
        removeState: async () => {
          stateRemoved = true;
        },
        log: (message) => logs.push(message),
      },
    }),
    /state retained/,
  );
  assert.equal(admin.db.has(userId), false);
  assert.equal(admin.db.has(unrelatedUser.id), true);
  assert.equal(stateRemoved, false);
  assert.match(logs.join('\n'), new RegExp(userId));
  assert.match(logs.join('\n'), /auth_sessions_absent/);
  await localState.remove();
});

test('heartbeat flow attempts exact marked-user cleanup after request failure', async () => {
  const state = await temporaryState();
  const admin = fakeAdmin();
  const prompts = [
    `RUN SAHA HEARTBEAT TEST for ${good.SUPABASE_URL}`,
    'OBSERVED',
    'PASS',
  ];
  const logs = [];
  const errors = [];
  try {
    process.exitCode = 0;
    await runHeartbeat({
      env: good,
      stateFile: state.file,
      stateDir: state.dir,
      io: { question: async () => prompts.shift(), close() {} },
      deps: {
        validateCliProjectLink: async () => {},
        admin,
        randomUUID: () => uuid(930),
        passwordFactory: () => 'failure-path-password',
        createUserClient: () => ({
          auth: {
            signInWithPassword: async () => ({
              data: {
                user: { id: uuid(1) },
                session: { access_token: jwt(uuid(931), 'aal1', uuid(1)) },
              },
              error: null,
            }),
            signOut: async () => ({ data: {}, error: null }),
          },
        }),
        fetchImpl: async () => new Response('false', { status: 200 }),
        log: (message) => logs.push(message),
        error: (message) => errors.push(message),
      },
    });
    assert.equal(admin.db.size, 0);
    assert.equal(process.exitCode, 1);
    assert.match(logs.join('\n'), /cleanup verified/);
    assert.match(
      logs.join('\n'),
      /Before cleanup, optionally run this read-only Development query/,
    );
    assert.ok(
      logs.join('\n').indexOf('Before cleanup') <
        logs.join('\n').indexOf('cleanup verified'),
    );
    assert.match(
      errors.join('\n'),
      /stage=heartbeat\.request category=heartbeat_json_false http_status=200/,
    );
    assert.doesNotMatch(logs.join('\n'), /failure-path-password/);
  } finally {
    process.exitCode = 0;
    await state.remove();
  }
});

test('heartbeat rejects production and mismatched targets before any injected network access', async () => {
  let networkCalls = 0;
  await assert.rejects(
    runHeartbeat({
      env: {
        ...good,
        SAHA_DEV_SUPABASE_PROJECT_REF: 'bifarfiannbergjsgkzz',
        SUPABASE_URL: 'https://bifarfiannbergjsgkzz.supabase.co',
      },
      io: { question: async () => 'unexpected' },
      deps: {
        fetchImpl: async () => {
          networkCalls += 1;
        },
      },
    }),
    /protected production project/,
  );
  await assert.rejects(
    runHeartbeat({
      env: { ...good, SUPABASE_URL: 'https://other.supabase.co' },
      io: { question: async () => 'unexpected' },
      deps: {
        fetchImpl: async () => {
          networkCalls += 1;
        },
      },
    }),
    /allowlisted development project/,
  );
  assert.equal(networkCalls, 0);
});

test('heartbeat requires confirmation before any Auth API operation', async () => {
  const state = await temporaryState();
  const admin = fakeAdmin();
  let authCalls = 0;
  for (const method of [
    'createUser',
    'updateUserById',
    'listUsers',
    'getUserById',
    'deleteUser',
  ]) {
    const original = admin.auth.admin[method];
    admin.auth.admin[method] = async (...args) => {
      authCalls += 1;
      return original(...args);
    };
  }
  try {
    process.exitCode = 0;
    await runHeartbeat({
      env: good,
      stateFile: state.file,
      stateDir: state.dir,
      io: { question: async () => 'no', close() {} },
      deps: {
        validateCliProjectLink: async () => {},
        admin,
        error: () => {},
      },
    });
    assert.equal(authCalls, 0);
    assert.equal(admin.db.size, 0);
    assert.equal(process.exitCode, 1);
    await assert.rejects(readFile(state.file), { code: 'ENOENT' });
  } finally {
    process.exitCode = 0;
    await state.remove();
  }
});

test('password-generation failure is correctly staged and leaves no user or state', async () => {
  const state = await temporaryState();
  const admin = fakeAdmin();
  let adminCalls = 0;
  const methods = admin.auth.admin;
  for (const name of [
    'createUser',
    'updateUserById',
    'listUsers',
    'getUserById',
    'deleteUser',
  ]) {
    const original = methods[name];
    methods[name] = async (...args) => {
      adminCalls += 1;
      return original(...args);
    };
  }
  const errors = [];
  try {
    process.exitCode = 0;
    await runHeartbeat({
      env: good,
      stateFile: state.file,
      stateDir: state.dir,
      io: {
        question: async () =>
          `RUN SAHA HEARTBEAT TEST for ${good.SUPABASE_URL}`,
        close() {},
      },
      deps: {
        validateCliProjectLink: async () => {},
        admin,
        randomUUID: () => uuid(940),
        passwordFactory: () => {
          throw new TypeError('safe synthetic failure');
        },
        error: (message) => errors.push(message),
      },
    });
    assert.equal(adminCalls, 0);
    assert.equal(admin.db.size, 0);
    assert.match(
      errors[0],
      /stage=user\.password_generation category=invalid_response_or_input/,
    );
    await assert.rejects(readFile(state.file), { code: 'ENOENT' });
  } finally {
    process.exitCode = 0;
    await state.remove();
  }
});

test('single-user Super Admin mode enforces AAL checks, factor approval, stale session denial, and cleanup', async () => {
  const state = await temporaryState();
  const output = [];
  const errors = [];
  const answers = [
    `RUN SAHA SUPER ADMIN TOTP TEST for ${good.SUPABASE_URL}`,
    '123456',
  ];
  const userId = uuid(990);
  const factorId = uuid(991);
  let approved = false;
  let creates = 0;
  let grants = 0;
  let approvals = 0;
  let revocations = 0;
  let userReads = 0;
  const token = 'synthetic-in-memory-access-token';
  const userClient = {
    auth: {
      signInWithPassword: async () => ({
        data: { user: { id: userId }, session: { access_token: token } },
      }),
      mfa: {
        enroll: async () => ({
          data: { id: factorId, totp: { uri: 'otpauth://secret' } },
        }),
        challenge: async () => ({ data: { id: uuid(992) } }),
        verify: async () => ({ data: { access_token: token } }),
        getAuthenticatorAssuranceLevel: async () => ({
          data: { currentLevel: 'aal2' },
        }),
        listFactors: async () => ({ data: { totp: [{ id: factorId }] } }),
        unenroll: async () => ({ data: {} }),
      },
      signOut: async () => ({ data: {} }),
      getSession: async () => ({ data: { session: { access_token: token } } }),
    },
    from: () => ({
      select: () => ({
        eq: async () => ({
          data: approved ? [{ user_id: userId }] : [],
          error: null,
        }),
      }),
    }),
    rpc: async () => ({ data: false, error: null }),
  };
  const admin = {
    auth: {
      admin: {
        createUser: async ({ email, app_metadata }) => {
          creates += 1;
          return { data: { user: { id: userId, email, app_metadata } } };
        },
        updateUserById: async (_id, { app_metadata }) => ({
          data: { user: { id: userId, email: 'synthetic', app_metadata } },
        }),
        getUserById: async () => ({ data: { user: null } }),
        deleteUser: async () => ({ data: {} }),
      },
    },
  };
  try {
    process.exitCode = 0;
    await runSuperAdminTest({
      env: good,
      stateFile: state.file,
      stateDir: state.dir,
      io: { question: async () => answers.shift(), close() {} },
      deps: {
        validateCliProjectLink: async () => {},
        stat: async () => {
          throw Object.assign(new Error(), { code: 'ENOENT' });
        },
        saveState: async () => {},
        removeState: async () => {},
        randomUUID: () => uuid(993),
        passwordFactory: () => 'synthetic-password-never-logged',
        admin,
        createUserClient: () => userClient,
        reveal: async () => {},
        grantRole: async ({ userId: target }) => {
          assert.equal(target, userId);
          grants += 1;
        },
        approveFactor: async ({ userId: target, factorId: targetFactor }) => {
          assert.equal(target, userId);
          assert.equal(targetFactor, factorId);
          approved = true;
          approvals += 1;
        },
        revokeRole: async ({ userId: target }) => {
          assert.equal(target, userId);
          approved = false;
          revocations += 1;
        },
        fetchImpl: async (_url, init) => {
          assert.equal(init.headers.authorization, `Bearer ${token}`);
          return new Response('[]', { status: 200 });
        },
        log: (message) => output.push(String(message)),
        error: (message) => errors.push(String(message)),
      },
    });
    assert.equal(creates, 1);
    assert.equal(grants, 1);
    assert.equal(approvals, 1, errors[0]);
    assert.equal(revocations, 1);
    assert.equal(approved, false);
    assert.equal(errors.length, 0);
    assert.ok(
      output.some((line) => line.includes('AAL1') && line.includes('denied')),
    );
    assert.ok(output.some((line) => line.includes('Unapproved verified TOTP')));
    assert.ok(
      output.some((line) =>
        line.includes('authorized the Super Admin RLS read'),
      ),
    );
    assert.ok(!output.join('\n').includes(token));
    assert.ok(!output.join('\n').includes('synthetic-password-never-logged'));
  } finally {
    process.exitCode = 0;
    await state.remove();
  }
});

test('single-user Super Admin mode rejects unexpected projects before Auth operations', async () => {
  let authOperations = 0;
  await assert.rejects(
    runSuperAdminTest({
      env: {
        ...good,
        SUPABASE_URL: 'https://bifarfiannbergjsgkzz.supabase.co',
        SAHA_DEV_SUPABASE_PROJECT_REF: 'bifarfiannbergjsgkzz',
      },
      deps: {
        admin: {
          auth: {
            admin: {
              createUser: async () => {
                authOperations += 1;
              },
            },
          },
        },
        validateCliProjectLink: async () => {
          authOperations += 1;
        },
      },
    }),
    /protected production|allowlisted development/i,
  );
  assert.equal(authOperations, 0);
});
