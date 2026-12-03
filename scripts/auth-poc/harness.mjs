#!/usr/bin/env node
import { createInterface } from 'node:readline/promises';
import { randomBytes } from 'node:crypto';
import { stdin, stdout } from 'node:process';
import { chmod, mkdir, readFile, rm, stat, writeFile } from 'node:fs/promises';
import { homedir } from 'node:os';
import { join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { createRequire } from 'node:module';
import {
  approveSyntheticFactor,
  grantSyntheticAdmin,
  revokeSyntheticAdmin,
  verifySyntheticAdminPrivilegesRevoked,
  verifySyntheticAdminRevoked,
} from './super-admin-cleanup.mjs';

const adminRequire = createRequire(
  new URL('../../apps/admin-web/package.json', import.meta.url),
);
const { createClient } = adminRequire('@supabase/supabase-js');

const PROTECTED_PRODUCTION_REF = 'bifarfiannbergjsgkzz';
const ALLOWED_DEVELOPMENT_REF = 'xnwjoevmzlnayxfyxwtr';
const CLI_PROJECT_REF_FILE = fileURLToPath(
  new URL('../../supabase/.temp/project-ref', import.meta.url),
);
const PREFIX = 'saha-totp-poc-';
const HEARTBEAT_LABEL = 'heartbeat-customer';
const DIAGNOSTIC_LABEL = 'claim-diagnostic';
const STATE_DIR = join(homedir(), '.saha', 'auth-poc');
const STATE_FILE = join(STATE_DIR, 'synthetic-users.json');
const DEVELOPMENT_ENV_FILE = fileURLToPath(
  new URL('./.env.development.local', import.meta.url),
);
const CLAIM_DIAGNOSTIC_FIELDS = Object.freeze([
  'individual_subject_present',
  'json_subject_present',
  'subject_sources_match',
  'session_id_present_and_valid',
  'auth_session_matches',
  'would_resolve_customer',
]);
let activeStage = 'preflight';

export function parseDevelopmentEnv(text) {
  const allowed = new Set([
    'SAHA_ENVIRONMENT',
    'SAHA_DEV_SUPABASE_PROJECT_REF',
    'SUPABASE_URL',
    'SUPABASE_SECRET_KEY',
    'SUPABASE_PUBLISHABLE_KEY',
    'SAHA_MEDIA_SCAN_API_URL',
  ]);
  const values = {};
  for (const sourceLine of text.split(/\r?\n/)) {
    const line = sourceLine.trim();
    if (!line || line.startsWith('#')) continue;
    const match = line.match(/^(?:export\s+)?([A-Z0-9_]+)=(.*)$/);
    if (!match || !allowed.has(match[1]) || match[1] in values)
      throw new Error('Refusing: development environment file is malformed.');
    let value = match[2].trim();
    if (
      (value.startsWith("'") && value.endsWith("'")) ||
      (value.startsWith('"') && value.endsWith('"'))
    )
      value = value.slice(1, -1);
    else if (/\s+#/.test(value)) value = value.replace(/\s+#.*$/, '').trim();
    if (/[`$\\]/.test(value))
      throw new Error(
        'Refusing: development environment values must be literal and non-interpolated.',
      );
    values[match[1]] = value;
  }
  return values;
}

export async function loadDevelopmentEnvFile(
  envFile = DEVELOPMENT_ENV_FILE,
  { read = readFile, getStat = stat } = {},
) {
  let fileStat;
  let text;
  try {
    [fileStat, text] = await Promise.all([
      getStat(envFile),
      read(envFile, 'utf8'),
    ]);
  } catch {
    throw new Error(
      'Refusing: ignored Development environment file is unavailable.',
    );
  }
  if (!fileStat.isFile() || (fileStat.mode & 0o077) !== 0)
    throw new Error(
      'Refusing: Development environment file permissions must be 0600 or stricter.',
    );
  const env = parseDevelopmentEnv(text);
  validateConfig(env);
  return env;
}

export function validateConfig(env) {
  const url = env.SUPABASE_URL;
  const projectRef = env.SAHA_DEV_SUPABASE_PROJECT_REF;
  const adminKey = env.SUPABASE_SECRET_KEY;
  const publicKey = env.SUPABASE_PUBLISHABLE_KEY;
  if (typeof url !== 'string' || !url)
    throw new Error('Refusing: SUPABASE_URL is required.');
  if (env.SAHA_ENVIRONMENT !== 'development')
    throw new Error(
      'Refusing: SAHA_ENVIRONMENT must be explicitly set to development.',
    );
  if (typeof projectRef !== 'string' || !/^[a-z0-9]{20}$/.test(projectRef))
    throw new Error(
      'Refusing: SAHA_DEV_SUPABASE_PROJECT_REF must be a valid development project reference.',
    );
  if (projectRef === PROTECTED_PRODUCTION_REF)
    throw new Error('Refusing: protected production project is never allowed.');
  if (projectRef !== ALLOWED_DEVELOPMENT_REF)
    throw new Error(
      'Refusing: project reference is not the configured SAHA development project.',
    );
  if (env.SUPABASE_PROJECT_REF && env.SUPABASE_PROJECT_REF !== projectRef)
    throw new Error('Refusing: conflicting Supabase project references.');
  const expectedUrl = `https://${projectRef}.supabase.co`;
  if (url !== expectedUrl)
    throw new Error(
      'Refusing: SUPABASE_URL must exactly match the allowlisted development project.',
    );
  if (!adminKey?.startsWith('sb_secret_'))
    throw new Error(
      'Refusing: SUPABASE_SECRET_KEY must be a modern sb_secret_ key.',
    );
  if (!publicKey?.startsWith('sb_publishable_'))
    throw new Error(
      'Refusing: SUPABASE_PUBLISHABLE_KEY must be an sb_publishable_ key.',
    );
  for (const name of Object.keys(env)) {
    if (name.startsWith('NEXT_PUBLIC_') && /SECRET|SERVICE_ROLE/i.test(name)) {
      throw new Error(
        'Refusing: privileged credentials cannot be set in NEXT_PUBLIC_ variables.',
      );
    }
  }
  return { url, projectRef, adminKey, publicKey };
}

export async function validateCliProjectLink(
  projectRef,
  projectRefFile = CLI_PROJECT_REF_FILE,
  read = readFile,
) {
  let linkedRef;
  try {
    linkedRef = (await read(projectRefFile, 'utf8')).trim();
  } catch (error) {
    if (error?.code === 'ENOENT') return;
    throw new Error(
      'Refusing: Supabase CLI project metadata cannot be verified.',
    );
  }
  if (!/^[a-z0-9]{20}$/.test(linkedRef))
    throw new Error('Refusing: Supabase CLI project metadata is malformed.');
  if (linkedRef === PROTECTED_PRODUCTION_REF)
    throw new Error(
      'Refusing: Supabase CLI is linked to protected production.',
    );
  if (linkedRef !== projectRef)
    throw new Error(
      'Refusing: Supabase CLI link conflicts with the development project.',
    );
}

export function createGuardedFetch(env, fetchImpl = globalThis.fetch) {
  return async (input, init) => {
    const { url } = validateConfig(env);
    const requestUrl =
      typeof input === 'string' || input instanceof URL
        ? new URL(input)
        : new URL(input.url);
    if (requestUrl.origin !== url || requestUrl.username || requestUrl.password)
      throw new Error(
        'Refusing: outbound Auth request does not match the development project.',
      );
    return fetchImpl(input, { ...init, redirect: 'error' });
  };
}

function client(url, key, env = process.env) {
  return createClient(url, key, {
    global: { fetch: createGuardedFetch(env) },
    auth: {
      autoRefreshToken: false,
      persistSession: false,
      detectSessionInUrl: false,
    },
  });
}

function cleanError() {
  return new Error(
    'Supabase operation failed; response details suppressed to prevent credential disclosure.',
  );
}

function assertOk(result) {
  if (result?.error) throw cleanError();
  return result?.data;
}

export function sanitizedDiagnostic(stage, error) {
  const heartbeatCategories = {
    HEARTBEAT_TRANSPORT_ERROR: 'heartbeat_transport_error',
    HEARTBEAT_HTTP_ERROR: 'heartbeat_http_error',
    HEARTBEAT_RPC_ERROR: 'heartbeat_rpc_error',
    HEARTBEAT_JSON_FALSE: 'heartbeat_json_false',
    HEARTBEAT_UNEXPECTED_RESPONSE: 'heartbeat_unexpected_response',
  };
  const diagnosticCategories = {
    CLAIM_DIAGNOSTIC_TRANSPORT_ERROR: 'transport_error',
    CLAIM_DIAGNOSTIC_HTTP_ERROR: 'http_error',
    CLAIM_DIAGNOSTIC_RPC_ERROR: 'rpc_error',
    CLAIM_DIAGNOSTIC_RESPONSE_SCHEMA: 'unexpected_response_schema',
  };
  const category =
    diagnosticCategories[error?.code] ??
    heartbeatCategories[error?.code] ??
    (error?.code === 'SYNTHETIC_REBAN_FAILED'
      ? 'critical_reban_failure'
      : error?.code === 'PRIVILEGE_PREFLIGHT_CONNECTION'
        ? 'preflight_connection_error'
        : error?.code === 'PRIVILEGE_PREFLIGHT_PERMISSION'
          ? 'preflight_permission_denied'
          : error?.code === 'PRIVILEGE_PREFLIGHT_QUERY_FAILED'
            ? 'preflight_query_error'
            : error?.code === 'PRIVILEGE_PREFLIGHT_RESPONSE'
              ? 'preflight_unexpected_response'
              : error?.code === 'PRIVILEGE_PREFLIGHT_MARKER'
                ? 'preflight_marker_mismatch'
                : error?.code === 'PRIVILEGE_PREFLIGHT_PRIVILEGES'
                  ? 'preflight_privileges_remain'
                  : error?.code === 'CLEANUP_INCOMPLETE'
                    ? 'cleanup_incomplete'
                    : error?.code === 'STALE_JWT_NOT_REJECTED'
                      ? 'stale_jwt_not_rejected'
                      : error?.code === 'OPERATOR_CONFIRMATION_MISMATCH'
                        ? 'confirmation_mismatch'
                        : error?.code === 'OPERATOR_INPUT_EOF'
                          ? 'operator_input_eof'
                          : error?.code === 'OPERATOR_INPUT_ERROR'
                            ? 'operator_input_error'
                            : error?.message?.startsWith('Refusing')
                              ? 'safety_guard'
                              : error?.message?.startsWith(
                                    'Supabase operation failed',
                                  )
                                ? 'supabase_request_failed'
                                : error instanceof TypeError
                                  ? 'invalid_response_or_input'
                                  : 'step_failed');
  const safeStage = /^[a-z0-9_.-]{1,48}$/.test(stage) ? stage : 'unknown';
  const status =
    Number.isInteger(error?.safeHttpStatus) &&
    error.safeHttpStatus >= 0 &&
    error.safeHttpStatus <= 599
      ? ` http_status=${error.safeHttpStatus}`
      : '';
  const apiCode =
    typeof error?.safeApiCode === 'string' &&
    /^(?:[0-9]{5}|PGRST[0-9]{3})$/.test(error.safeApiCode)
      ? ` api_error_code=${error.safeApiCode}`
      : '';
  const responseFormat =
    typeof error?.safeResponseFormat === 'string' &&
    /^(?:invalid_json|null|boolean|number|string|array|object)$/.test(
      error.safeResponseFormat,
    )
      ? ` response_format=${error.safeResponseFormat}`
      : '';
  return `PoC failure: stage=${safeStage} category=${category}${status}${apiCode}${responseFormat}. Sensitive details omitted.`;
}

export async function confirmOperator(
  io,
  projectUrl,
  action = 'RUN SAHA TOTP POC',
) {
  const required = `${action} for ${projectUrl}`;
  let answer;
  try {
    answer = await io.question(`Type exactly ${required}: `);
  } catch {
    throw Object.assign(new Error('Operator input failed.'), {
      code: 'OPERATOR_INPUT_ERROR',
    });
  }
  if (answer === undefined || answer === null || String(answer).trim() === '') {
    throw Object.assign(new Error('Operator confirmation input ended.'), {
      code: 'OPERATOR_INPUT_EOF',
    });
  }
  if (String(answer).trim() !== required) {
    throw Object.assign(new Error('Operator confirmation did not match.'), {
      code: 'OPERATOR_CONFIRMATION_MISMATCH',
    });
  }
  return true;
}

export async function saveState(
  ids,
  { stateDir = STATE_DIR, stateFile = STATE_FILE } = {},
) {
  await mkdir(stateDir, { recursive: true, mode: 0o700 });
  await chmod(stateDir, 0o700);
  await writeFile(stateFile, `${JSON.stringify(ids, null, 2)}\n`, {
    mode: 0o600,
    flag: 'w',
  });
  await chmod(stateFile, 0o600);
}

const UUID =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

export function sessionObservation(accessToken, factorId, phase, factorClass) {
  if (
    !UUID.test(factorId) ||
    !['verified', 'refreshed'].includes(phase) ||
    !['initial', 'second-unapproved'].includes(factorClass)
  )
    throw new Error('Refusing to record an invalid MFA observation.');
  let payload;
  try {
    const part = accessToken.split('.')[1];
    payload = JSON.parse(Buffer.from(part, 'base64url').toString('utf8'));
  } catch {
    throw new Error('Refusing to record an unreadable session observation.');
  }
  if (
    !UUID.test(payload.session_id ?? '') ||
    !UUID.test(payload.sub ?? '') ||
    !['aal1', 'aal2'].includes(payload.aal)
  )
    throw new Error('Refusing to record incomplete session claims.');
  const amr = Array.isArray(payload.amr)
    ? payload.amr
        .map((entry) => entry?.method)
        .filter((method) =>
          ['password', 'totp', 'otp', 'webauthn'].includes(method),
        )
    : [];
  return {
    phase,
    factorClass,
    userId: payload.sub,
    factorId,
    sessionId: payload.session_id,
    aal: payload.aal,
    amr,
  };
}

export function buildReadOnlyInspectionSql(state) {
  const users = state.users ?? [];
  const observations = state.observations ?? [];
  if (!users.length || users.length > 2 || observations.length > 12)
    throw new Error(
      'Refusing to generate inspection SQL for unexpected PoC state.',
    );
  const ids = [
    ...users.map((u) => u.id),
    ...observations.flatMap((o) => [o.userId, o.sessionId, o.factorId]),
  ];
  if (
    ids.some((id) => !UUID.test(id)) ||
    observations.some(
      (observation) =>
        !['verified', 'refreshed'].includes(observation.phase) ||
        !['initial', 'second-unapproved'].includes(observation.factorClass),
    )
  )
    throw new Error('Refusing invalid identifier in inspection SQL.');
  if (observations.some((o) => !users.some((u) => u.id === o.userId)))
    throw new Error(
      'Refusing an observation for an unrecorded synthetic user.',
    );
  const userValues = users.map((u) => `('${u.id}'::uuid)`).join(',\n      ');
  const observationValues = observations
    .map(
      (o) =>
        `('${o.userId}'::uuid, '${o.sessionId}'::uuid, '${o.factorId}'::uuid, '${o.phase}', '${o.factorClass}')`,
    )
    .join(',\n      ');
  return `-- Read-only; IDs are restricted to this synthetic run.\nWITH synthetic_users(user_id) AS (\n  VALUES ${userValues}\n), expected(user_id, session_id, observed_factor_id, phase, factor_class) AS (\n  VALUES ${observationValues || "(NULL::uuid, NULL::uuid, NULL::uuid, 'none'::text, 'none'::text)"}\n)\nSELECT e.session_id, u.user_id, s.factor_id AS recorded_factor_id, s.aal,\n       e.observed_factor_id, e.phase, e.factor_class, f.id AS factor_row_id, f.status AS factor_status, f.factor_type\nFROM expected e\nJOIN synthetic_users u ON u.user_id = e.user_id\nLEFT JOIN auth.sessions s ON s.id = e.session_id AND s.user_id = e.user_id\nLEFT JOIN auth.mfa_factors f ON f.id = COALESCE(s.factor_id, e.observed_factor_id) AND f.user_id = e.user_id\nORDER BY e.user_id, e.session_id;`;
}

export async function supervisedObservation(
  io,
  state,
  label,
  output = (text) => stdout.write(text),
) {
  const sql = buildReadOnlyInspectionSql(state);
  output(
    `\n${label}: run this read-only SQL in the trusted SQL editor; it contains synthetic IDs only.\n${sql}\n`,
  );
  let answer;
  try {
    answer = await io.question(
      'After recording the result, type OBSERVED to continue, or ABORT AND CLEAN UP to stop: ',
    );
  } catch {
    throw Object.assign(
      new Error('Observation pause interrupted; state retained for recovery.'),
      { code: 'OPERATOR_INPUT_ERROR' },
    );
  }
  if (String(answer ?? '').trim() === 'ABORT AND CLEAN UP') return 'abort';
  if (String(answer ?? '').trim() !== 'OBSERVED')
    throw Object.assign(
      new Error('Observation was not confirmed; state retained for recovery.'),
      {
        code:
          answer == null ? 'OPERATOR_INPUT_EOF' : 'OBSERVATION_NOT_CONFIRMED',
      },
    );
  return 'continue';
}

async function loadState() {
  const state = JSON.parse(await readFile(STATE_FILE, 'utf8'));
  if (
    !/^[a-z0-9]{20}$/.test(state.projectRef ?? '') ||
    state.projectRef === PROTECTED_PRODUCTION_REF ||
    state.projectUrl !== `https://${state.projectRef}.supabase.co` ||
    state.marker !== PREFIX ||
    !/^[0-9a-f-]{36}$/i.test(state.runId) ||
    !Array.isArray(state.users) ||
    state.users.length > 2
  ) {
    throw new Error(
      'Refusing cleanup: recorded state is invalid or does not belong to this PoC.',
    );
  }
  for (const user of state.users) {
    if (
      !/^[0-9a-f-]{36}$/i.test(user.id) ||
      !user.email?.startsWith(PREFIX) ||
      !user.email.endsWith('@example.invalid') ||
      user.runId !== state.runId ||
      user.marker !== PREFIX
    ) {
      throw new Error(
        'Refusing cleanup: an identity is not a recorded synthetic PoC user.',
      );
    }
  }
  return state;
}

export async function deleteRecorded(admin, state, io = {}) {
  // Recover an account created just before a crash and before its ID was saved.
  // Selection uses the unique server-stored app_metadata run marker, never email alone.
  const discovered = [];
  for (let page = 1; page <= 20; page += 1) {
    const batch = assertOk(
      await admin.auth.admin.listUsers({ page, perPage: 100 }),
    );
    for (const user of batch?.users ?? []) {
      if (
        user.app_metadata?.saha_auth_poc === PREFIX &&
        user.app_metadata?.saha_auth_poc_run_id === state.runId
      ) {
        let record = {
          id: user.id,
          email: user.email,
          runId: state.runId,
          marker: PREFIX,
        };
        if (user.app_metadata?.saha_auth_poc_user_id !== user.id) {
          if (
            !user.email?.startsWith(`${PREFIX}`) ||
            !user.email.includes(state.runId)
          )
            throw new Error(
              'Refusing cleanup: recovered identity does not match this PoC run.',
            );
          const updated = assertOk(
            await admin.auth.admin.updateUserById(user.id, {
              app_metadata: {
                ...user.app_metadata,
                saha_auth_poc_user_id: user.id,
              },
            }),
          );
          if (updated?.user?.app_metadata?.saha_auth_poc_user_id !== user.id)
            throw new Error(
              'Refusing cleanup: recovered identity marker could not be recorded.',
            );
        }
        discovered.push(record);
      }
    }
    if (!batch?.users || batch.users.length < 100) break;
  }
  const unique = new Map(
    [...state.users, ...discovered].map((user) => [user.id, user]),
  );
  const maximumUsers = io.maximumUsers ?? 2;
  if (unique.size > 2 || unique.size > maximumUsers)
    throw new Error(
      'Refusing cleanup: run marker matched more users than this mode permits.',
    );
  const verifiedRecords = [...unique.values()];
  await (io.saveState ?? saveState)(
    { ...state, users: verifiedRecords },
    io.paths,
  );
  const remaining = [];
  for (const record of verifiedRecords) {
    const lookup = await admin.auth.admin.getUserById(record.id);
    if (lookup?.error?.status === 404) continue;
    const found = assertOk(lookup);
    const user = found?.user;
    if (!user) continue;
    if (
      user.email !== record.email ||
      user.app_metadata?.saha_auth_poc !== PREFIX ||
      user.app_metadata?.saha_auth_poc_run_id !== state.runId ||
      user.app_metadata?.saha_auth_poc_user_id !== record.id
    ) {
      throw new Error(
        'Refusing cleanup: recorded user identity marker did not match.',
      );
    }
    assertOk(await admin.auth.admin.deleteUser(record.id));
    const after = await admin.auth.admin.getUserById(record.id);
    if (!after.error) remaining.push(record);
    else if (after.error.status !== 404) throw cleanError();
  }
  if (remaining.length) {
    await (io.saveState ?? saveState)({ ...state, users: remaining }, io.paths);
    throw new Error(
      'Cleanup incomplete; remaining recorded synthetic identities retained for retry.',
    );
  }
  await (io.removeState ?? rm)(io.paths?.stateFile ?? STATE_FILE, {
    force: true,
  });
  return verifiedRecords;
}

async function askCode(io, prompt) {
  activeStage = 'totp.code_entry';
  const value = (await io.question(prompt)).trim();
  if (!/^\d{6}$/.test(value))
    throw new Error('TOTP code must contain six digits.');
  return value;
}

export async function verifyTotp(io, userClient, factor, label, factorClass) {
  activeStage = `totp.challenge.${label}`;
  const challenge = assertOk(
    await userClient.auth.mfa.challenge({ factorId: factor.id }),
  );
  const code = await askCode(
    io,
    `Enter current authenticator code for ${label}: `,
  );
  activeStage = `totp.verify.${label}`;
  const verified = assertOk(
    await userClient.auth.mfa.verify({
      factorId: factor.id,
      challengeId: challenge.id,
      code,
    }),
  );
  if (!verified?.access_token)
    throw new Error('TOTP verification returned no authenticated session.');
  return {
    verified,
    observation: sessionObservation(
      verified.access_token,
      factor.id,
      'verified',
      factorClass,
    ),
  };
}

async function revealProvisioningUri(io, uri, label) {
  const consent = await io.question(
    `Reveal ${label} synthetic TOTP setup QR payload once in this terminal? Type SHOW to reveal: `,
  );
  if (consent !== 'SHOW')
    throw new Error(
      'TOTP setup reveal declined; leaving cleanup to remove the synthetic account.',
    );
  stdout.write(
    `\n${label} TOTP setup payload (sensitive; do not copy into logs):\n${uri}\n\n`,
  );
  await io.question(
    'After adding it to the test authenticator, press Enter to clear the visible terminal area.',
  );
  stdout.write('\x1Bc');
}

export async function signInAndEnroll(
  io,
  url,
  publishableKey,
  email,
  password,
  label,
  createUserClient = client,
  reveal = revealProvisioningUri,
  onObservation = async () => {},
) {
  const userClient = createUserClient(url, publishableKey);
  activeStage = `signin.${label}`;
  const session = assertOk(
    await userClient.auth.signInWithPassword({ email, password }),
  );
  if (!session?.session)
    throw new Error(`Synthetic account sign-in failed for ${label}.`);
  activeStage = `totp.enroll.${label}`;
  const enrolled = assertOk(
    await userClient.auth.mfa.enroll({
      factorType: 'totp',
      friendlyName: `${PREFIX}${label}`,
    }),
  );
  if (!enrolled?.id || !enrolled.totp?.uri || !enrolled.totp?.secret)
    throw new Error(`TOTP enrollment response incomplete for ${label}.`);
  await reveal(io, enrolled.totp.uri, label);
  const result = await verifyTotp(
    io,
    userClient,
    { id: enrolled.id },
    label,
    'initial',
  );
  await onObservation(label, result.observation);
  console.log(`${label}: TOTP enrollment verification succeeded.`);
  return { userClient, firstFactorId: enrolled.id };
}

export async function runMfaLifecycle({
  users,
  io,
  url,
  publicKey,
  createUserClient = client,
  log = () => {},
  reveal = revealProvisioningUri,
  onObservation = async () => {},
  pause = supervisedObservation,
  state = { users: [], observations: [] },
}) {
  if (users.length !== 2) throw new Error('Unexpected synthetic-user count.');
  const a = await signInAndEnroll(
    io,
    url,
    publicKey,
    users[0].email,
    users[0].password,
    users[0].label,
    createUserClient,
    reveal,
    async (_label, observation) => onObservation(0, observation),
  );
  const b = await signInAndEnroll(
    io,
    url,
    publicKey,
    users[1].email,
    users[1].password,
    users[1].label,
    createUserClient,
    reveal,
    async (_label, observation) => onObservation(1, observation),
  );
  activeStage = 'totp.enroll.second';
  const second = assertOk(
    await a.userClient.auth.mfa.enroll({
      factorType: 'totp',
      friendlyName: `${PREFIX}second-unapproved-factor`,
    }),
  );
  await reveal(io, second.totp.uri, 'second factor');
  activeStage = 'totp.verify.second';
  const verifiedSecond = await verifyTotp(
    io,
    a.userClient,
    second,
    'second factor',
    'second-unapproved',
  );
  await onObservation(0, verifiedSecond.observation);
  for (const [index, entry] of [a, b].entries()) {
    activeStage = `session.refresh.${index + 1}`;
    const refreshed = assertOk(await entry.userClient.auth.refreshSession());
    const sourceFactor = index === 0 ? second.id : entry.firstFactorId;
    if (!refreshed?.session?.access_token)
      throw new Error('Session refresh returned no authenticated session.');
    await onObservation(
      index,
      sessionObservation(
        refreshed.session.access_token,
        sourceFactor,
        'refreshed',
        index === 0 ? 'second-unapproved' : 'initial',
      ),
    );
  }
  const checkpoint = await pause(
    io,
    state,
    'PRE-UNENROLLMENT DATABASE CHECKPOINT',
  );
  if (checkpoint === 'abort') return 'abort';
  activeStage = 'factor.list';
  const factors = assertOk(await a.userClient.auth.mfa.listFactors());
  for (const factor of [...(factors?.totp ?? []), ...(factors?.phone ?? [])]) {
    if (![a.firstFactorId, second.id].includes(factor.id))
      throw new Error('Refusing unenrollment of an unrecorded factor.');
    activeStage = 'factor.unenroll';
    assertOk(await a.userClient.auth.mfa.unenroll({ factorId: factor.id }));
  }
  for (const [index, entry] of [a, b].entries()) {
    activeStage = `session.signout.${index + 1}`;
    assertOk(await entry.userClient.auth.signOut({ scope: 'global' }));
  }
  const post = await pause(
    io,
    state,
    'POST-UNENROLLMENT AND SIGN-OUT DATABASE CHECKPOINT',
  );
  if (post === 'abort') return 'abort';
  log('Synthetic user MFA lifecycle completed.');
  return 'complete';
}

export async function createSyntheticUsers({
  admin,
  runId,
  projectRef,
  projectUrl,
  save = saveState,
  passwordFactory = () => `SahaPoC-${crypto.randomUUID()}-Aa9!`,
}) {
  const records = [];
  const users = [];
  await save({ projectRef, projectUrl, marker: PREFIX, runId, users: [] });
  for (const label of ['admin-candidate-a', 'owner-control-b']) {
    const nonce = crypto.randomUUID();
    const email = `${PREFIX}${label}-${runId}-${nonce}@example.invalid`;
    const password = passwordFactory();
    activeStage = `user.create.${label}`;
    const created = assertOk(
      await admin.auth.admin.createUser({
        email,
        password,
        email_confirm: true,
        app_metadata: {
          saha_auth_poc: PREFIX,
          saha_auth_poc_label: label,
          saha_auth_poc_run_id: runId,
        },
        user_metadata: {
          saha_auth_poc_label: label,
          saha_auth_poc_run_id: runId,
        },
      }),
    );
    const user = created?.user;
    if (
      !user?.id ||
      user.email !== email ||
      user.app_metadata?.saha_auth_poc !== PREFIX ||
      user.app_metadata?.saha_auth_poc_run_id !== runId
    )
      throw new Error('Created identity failed synthetic marker verification.');
    activeStage = `user.mark.${label}`;
    const marked = assertOk(
      await admin.auth.admin.updateUserById(user.id, {
        app_metadata: { ...user.app_metadata, saha_auth_poc_user_id: user.id },
      }),
    );
    if (marked?.user?.app_metadata?.saha_auth_poc_user_id !== user.id)
      throw new Error('Synthetic ownership marker could not be confirmed.');
    const record = { id: user.id, email, runId, marker: PREFIX };
    records.push(record);
    await save({
      projectRef,
      projectUrl,
      marker: PREFIX,
      runId,
      users: records,
    });
    users.push({ label, email, password });
  }
  if (users.length !== 2 || records.length !== 2)
    throw new Error('Unexpected synthetic-user count.');
  return { records, users };
}

export function heartbeatAssociationSql(userId, sessionId) {
  if (!UUID.test(userId) || !UUID.test(sessionId))
    throw new Error(
      'Refusing to generate heartbeat SQL for invalid identifiers.',
    );
  return `-- Read-only; both identifiers belong to this marked synthetic user.\nSELECT\n  EXISTS (SELECT 1 FROM app_private.session_activity sa WHERE sa.user_id = '${userId}'::uuid AND sa.session_id = '${sessionId}'::uuid) AS activity_exists,\n  (SELECT sa.role FROM app_private.session_activity sa WHERE sa.user_id = '${userId}'::uuid AND sa.session_id = '${sessionId}'::uuid) AS activity_role,\n  EXISTS (SELECT 1 FROM auth.sessions s WHERE s.user_id = '${userId}'::uuid AND s.id = '${sessionId}'::uuid) AS auth_session_exists,\n  EXISTS (SELECT 1 FROM app_private.session_activity sa JOIN auth.sessions s ON s.user_id = sa.user_id AND s.id = sa.session_id WHERE sa.user_id = '${userId}'::uuid AND sa.session_id = '${sessionId}'::uuid) AS association_matches;`;
}

export function heartbeatCleanupSql(userId) {
  if (!UUID.test(userId))
    throw new Error(
      'Refusing to generate heartbeat cleanup SQL for an invalid identifier.',
    );
  return `-- Read-only cascade cleanup verification for this synthetic user only.\nSELECT\n  NOT EXISTS (SELECT 1 FROM auth.sessions s WHERE s.user_id = '${userId}'::uuid) AS auth_sessions_absent,\n  NOT EXISTS (SELECT 1 FROM app_private.session_activity sa WHERE sa.user_id = '${userId}'::uuid) AS session_activity_absent;`;
}

export function heartbeatRevocationSql(userId, sessionId) {
  if (!UUID.test(userId) || !UUID.test(sessionId))
    throw new Error(
      'Refusing to generate heartbeat revocation SQL for invalid identifiers.',
    );
  return `-- Read-only; confirms global sign-out removed this synthetic user's exact Auth session.\nSELECT NOT EXISTS (SELECT 1 FROM auth.sessions s WHERE s.user_id = '${userId}'::uuid AND s.id = '${sessionId}'::uuid) AS auth_session_absent;`;
}

export function staleJwtObservationSql(userId, sessionId) {
  if (!UUID.test(userId) || !UUID.test(sessionId))
    throw new Error(
      'Refusing to generate stale-JWT SQL for invalid identifiers.',
    );
  return `-- Read-only; run once before and once after the stale-JWT RPC, then compare activity_last_seen_at.\nSELECT\n  NOT EXISTS (SELECT 1 FROM auth.sessions s WHERE s.user_id = '${userId}'::uuid AND s.id = '${sessionId}'::uuid) AS auth_session_absent,\n  EXISTS (SELECT 1 FROM app_private.session_activity sa WHERE sa.user_id = '${userId}'::uuid AND sa.session_id = '${sessionId}'::uuid) AS activity_row_present,\n  (SELECT sa.last_seen_at FROM app_private.session_activity sa WHERE sa.user_id = '${userId}'::uuid AND sa.session_id = '${sessionId}'::uuid) AS activity_last_seen_at;`;
}

function assertAccessTokenUnexpired(token, now = Date.now()) {
  let payload;
  try {
    payload = JSON.parse(
      Buffer.from(token.split('.')[1], 'base64url').toString('utf8'),
    );
  } catch {
    throw new Error('Refusing stale-JWT test without readable token expiry.');
  }
  if (!Number.isSafeInteger(payload.exp) || payload.exp * 1000 <= now + 15_000)
    throw new Error(
      'Refusing stale-JWT test because the access token is expired or near expiry.',
    );
}

export async function heartbeatRequest({
  url,
  publicKey,
  accessToken,
  fetchImpl,
}) {
  let response;
  try {
    response = await fetchImpl(`${url}/rest/v1/rpc/touch_current_session`, {
      method: 'POST',
      headers: {
        apikey: publicKey,
        Authorization: `Bearer ${accessToken}`,
        'Content-Type': 'application/json',
        Accept: 'application/json',
      },
      body: '{}',
    });
  } catch {
    return { kind: 'transport_error' };
  }
  const status = response.status;
  let body;
  try {
    body = await response.json();
  } catch {
    return status === 200
      ? { kind: 'unexpected_response', status, responseFormat: 'invalid_json' }
      : { kind: 'http_error', status };
  }
  if (status !== 200) {
    const code =
      body &&
      typeof body === 'object' &&
      !Array.isArray(body) &&
      typeof body.code === 'string' &&
      /^(?:[0-9]{5}|PGRST[0-9]{3})$/.test(body.code)
        ? body.code
        : undefined;
    return {
      kind: code ? 'rpc_error' : 'http_error',
      status,
      ...(code ? { errorCode: code } : {}),
    };
  }
  if (body === true) return { kind: 'success', status };
  if (body === false) return { kind: 'json_false', status };
  const responseFormat =
    body === null ? 'null' : Array.isArray(body) ? 'array' : typeof body;
  return { kind: 'unexpected_response', status, responseFormat };
}

export function heartbeatRequestError(result) {
  const error = new Error(
    'Heartbeat request did not produce the expected successful result.',
  );
  error.code =
    {
      transport_error: 'HEARTBEAT_TRANSPORT_ERROR',
      http_error: 'HEARTBEAT_HTTP_ERROR',
      rpc_error: 'HEARTBEAT_RPC_ERROR',
      json_false: 'HEARTBEAT_JSON_FALSE',
      unexpected_response: 'HEARTBEAT_UNEXPECTED_RESPONSE',
    }[result.kind] ?? 'HEARTBEAT_UNEXPECTED_RESPONSE';
  if (Number.isInteger(result.status)) error.safeHttpStatus = result.status;
  if (result.errorCode) error.safeApiCode = result.errorCode;
  if (result.responseFormat) error.safeResponseFormat = result.responseFormat;
  return error;
}

export async function claimDiagnosticRequest({
  url,
  publicKey,
  accessToken,
  fetchImpl,
}) {
  let response;
  try {
    response = await fetchImpl(
      `${url}/rest/v1/rpc/saha_heartbeat_claim_diagnostic`,
      {
        method: 'POST',
        headers: {
          apikey: publicKey,
          Authorization: `Bearer ${accessToken}`,
          'Content-Type': 'application/json',
          Accept: 'application/json',
        },
        body: '{}',
      },
    );
  } catch {
    return { kind: 'transport_error' };
  }

  const status = response.status;
  let body;
  try {
    body = await response.json();
  } catch {
    return { kind: 'unexpected_response_schema', status };
  }
  if (status !== 200) {
    const apiCode =
      body &&
      typeof body === 'object' &&
      !Array.isArray(body) &&
      typeof body.code === 'string' &&
      /^(?:[0-9]{5}|PGRST[0-9]{3})$/.test(body.code)
        ? body.code
        : undefined;
    return {
      kind: apiCode ? 'rpc_error' : 'http_error',
      status,
      ...(apiCode ? { apiCode } : {}),
    };
  }
  if (
    !Array.isArray(body) ||
    body.length !== 1 ||
    !body[0] ||
    typeof body[0] !== 'object' ||
    Array.isArray(body[0])
  )
    return { kind: 'unexpected_response_schema', status };
  const row = body[0];
  const keys = Object.keys(row).sort();
  const expectedKeys = [...CLAIM_DIAGNOSTIC_FIELDS].sort();
  if (
    keys.length !== expectedKeys.length ||
    keys.some((key, index) => key !== expectedKeys[index]) ||
    CLAIM_DIAGNOSTIC_FIELDS.some((field) => typeof row[field] !== 'boolean')
  )
    return { kind: 'unexpected_response_schema', status };
  return {
    kind: 'success',
    status,
    diagnostics: Object.fromEntries(
      CLAIM_DIAGNOSTIC_FIELDS.map((field) => [field, row[field]]),
    ),
  };
}

function claimDiagnosticError(result) {
  const error = new Error('Claim diagnostic request failed.');
  error.code =
    {
      transport_error: 'CLAIM_DIAGNOSTIC_TRANSPORT_ERROR',
      http_error: 'CLAIM_DIAGNOSTIC_HTTP_ERROR',
      rpc_error: 'CLAIM_DIAGNOSTIC_RPC_ERROR',
      unexpected_response_schema: 'CLAIM_DIAGNOSTIC_RESPONSE_SCHEMA',
    }[result.kind] ?? 'CLAIM_DIAGNOSTIC_RESPONSE_SCHEMA';
  if (Number.isInteger(result.status)) error.safeHttpStatus = result.status;
  if (result.apiCode) error.safeApiCode = result.apiCode;
  return error;
}

export async function runClaimDiagnostic({
  env,
  io,
  deps = {},
  stateFile = STATE_FILE,
  stateDir = STATE_DIR,
} = {}) {
  const { url, projectRef, adminKey, publicKey } = validateConfig(env);
  await (deps.validateCliProjectLink ?? validateCliProjectLink)(projectRef);
  try {
    await (deps.stat ?? stat)(stateFile);
    throw new Error(
      'Refusing to start: prior PoC state exists; use cleanup first.',
    );
  } catch (error) {
    if (error?.code !== 'ENOENT') throw error;
  }

  const admin =
    deps.admin ?? (deps.createAdminClient ?? client)(url, adminKey, env);
  const input = io ?? createInterface({ input: stdin, output: stdout });
  const output = deps.log ?? console.log;
  const errorOutput = deps.error ?? console.error;
  const state = {
    projectRef,
    projectUrl: url,
    marker: PREFIX,
    runId: deps.randomUUID ? deps.randomUUID() : crypto.randomUUID(),
    users: [],
    observations: [],
    purpose: DIAGNOSTIC_LABEL,
  };
  let confirmed = false;
  let creationAttempted = false;
  let userId;
  let failure;
  let cleanupError = false;

  try {
    activeStage = 'operator_confirmation';
    await confirmOperator(input, url, 'RUN SAHA CLAIM DIAGNOSTIC');
    confirmed = true;
    await (deps.saveState ?? saveState)(state, { stateDir, stateFile });

    const nonce = deps.randomUUID ? deps.randomUUID() : crypto.randomUUID();
    const email = `${PREFIX}${DIAGNOSTIC_LABEL}-${state.runId}-${nonce}@example.invalid`;
    const password = deps.passwordFactory
      ? deps.passwordFactory()
      : randomBytes(32).toString('base64url');
    activeStage = 'user.create.claim_diagnostic';
    creationAttempted = true;
    const created = assertOk(
      await admin.auth.admin.createUser({
        email,
        password,
        email_confirm: true,
        app_metadata: {
          saha_auth_poc: PREFIX,
          saha_auth_poc_label: DIAGNOSTIC_LABEL,
          saha_auth_poc_run_id: state.runId,
        },
        user_metadata: {
          saha_auth_poc_label: DIAGNOSTIC_LABEL,
          saha_auth_poc_run_id: state.runId,
        },
      }),
    );
    const user = created?.user;
    if (user?.id && UUID.test(user.id) && user.email === email) {
      userId = user.id;
      state.users.push({
        id: userId,
        email,
        runId: state.runId,
        marker: PREFIX,
      });
      await (deps.saveState ?? saveState)(state, { stateDir, stateFile });
    }
    if (
      !userId ||
      user.app_metadata?.saha_auth_poc !== PREFIX ||
      user.app_metadata?.saha_auth_poc_run_id !== state.runId
    )
      throw new Error('Created identity failed synthetic marker verification.');

    activeStage = 'user.mark.claim_diagnostic';
    const marked = assertOk(
      await admin.auth.admin.updateUserById(userId, {
        app_metadata: { ...user.app_metadata, saha_auth_poc_user_id: userId },
      }),
    );
    if (marked?.user?.app_metadata?.saha_auth_poc_user_id !== userId)
      throw new Error('Synthetic ownership marker could not be confirmed.');
    await (deps.saveState ?? saveState)(state, { stateDir, stateFile });

    const userClient = (deps.createUserClient ?? client)(url, publicKey, env);
    activeStage = 'auth.sign_in';
    const signIn = await userClient.auth.signInWithPassword({
      email,
      password,
    });
    const session = assertOk(signIn)?.session;
    if (!session?.access_token || signIn?.data?.user?.id !== userId)
      throw new Error('Synthetic user sign-in returned no matching session.');

    activeStage = 'claim_diagnostic.request';
    const result = await (
      deps.claimDiagnosticRequest ?? claimDiagnosticRequest
    )({
      url,
      publicKey,
      accessToken: session.access_token,
      fetchImpl: deps.fetchImpl ?? createGuardedFetch(env),
    });
    if (result.kind !== 'success') throw claimDiagnosticError(result);
    output(`Diagnostic execution: PASS; HTTP ${result.status}.`);
    for (const field of CLAIM_DIAGNOSTIC_FIELDS)
      output(`${field}=${result.diagnostics[field]}`);
  } catch (error) {
    failure = error;
    errorOutput(sanitizedDiagnostic(activeStage, error));
  } finally {
    activeStage = 'cleanup';
    try {
      if (confirmed && creationAttempted) {
        await deleteRecorded(admin, state, {
          paths: { stateDir, stateFile },
          saveState: deps.saveState ?? saveState,
          removeState: async () => {},
        });
        output('Synthetic-user cleanup verified through Auth Admin API.');
        if (userId) {
          output(
            'Run the documented exact-identity read-only cleanup SQL; type PASS only after both absence checks succeed.',
          );
          const answer = await input.question(
            'After verifying auth.sessions and session_activity absence, type PASS to clear local recovery state: ',
          );
          if (String(answer ?? '').trim() !== 'PASS')
            throw new Error('Cleanup SQL observation was not confirmed.');
        }
      }
      if (confirmed) await (deps.removeState ?? rm)(stateFile, { force: true });
    } catch {
      cleanupError = true;
      errorOutput(
        'Diagnostic cleanup incomplete or unverified; stage=cleanup category=cleanup_unverified. Local recovery state retained where available.',
      );
    }
    if (!io) input.close();
  }
  if (failure || cleanupError) process.exitCode = cleanupError ? 2 : 1;
  else output('Diagnostic lifecycle and cleanup verification completed.');
}

function sessionClaims(token, expectedUserId) {
  let payload;
  try {
    payload = JSON.parse(
      Buffer.from(token.split('.')[1], 'base64url').toString('utf8'),
    );
  } catch {
    throw new Error('Refusing to continue without valid session claims.');
  }
  if (
    !UUID.test(payload.sub ?? '') ||
    payload.sub !== expectedUserId ||
    !UUID.test(payload.session_id ?? '')
  )
    throw new Error('Refusing to continue with mismatched session identity.');
  return { userId: payload.sub, sessionId: payload.session_id };
}

export async function runHeartbeat({
  env = process.env,
  io,
  deps = {},
  stateFile = STATE_FILE,
  stateDir = STATE_DIR,
} = {}) {
  const { url, projectRef, adminKey, publicKey } = validateConfig(env);
  await (deps.validateCliProjectLink ?? validateCliProjectLink)(projectRef);
  try {
    await (deps.stat ?? stat)(stateFile);
    throw new Error(
      'Refusing to start: prior PoC state exists; use cleanup first.',
    );
  } catch (error) {
    if (error?.code !== 'ENOENT') throw error;
  }
  const admin =
    deps.admin ?? (deps.createAdminClient ?? client)(url, adminKey, env);
  const input = io ?? createInterface({ input: stdin, output: stdout });
  const output = deps.log ?? console.log;
  const state = {
    mode: 'heartbeat',
    projectRef,
    projectUrl: url,
    marker: PREFIX,
    runId: deps.randomUUID ? deps.randomUUID() : crypto.randomUUID(),
    users: [],
    observations: [],
  };
  let userId;
  let sessionId;
  let cleanupError = false;
  let failure;
  let confirmed = false;
  let creationAttempted = false;
  try {
    activeStage = 'operator_confirmation';
    await confirmOperator(input, url, 'RUN SAHA HEARTBEAT TEST');
    confirmed = true;
    await (deps.saveState ?? saveState)(state, { stateDir, stateFile });

    const nonce = deps.randomUUID ? deps.randomUUID() : crypto.randomUUID();
    const email = `${PREFIX}${HEARTBEAT_LABEL}-${state.runId}-${nonce}@example.invalid`;
    activeStage = 'user.password_generation';
    const password = deps.passwordFactory
      ? deps.passwordFactory()
      : randomBytes(32).toString('base64url');
    activeStage = 'user.create.heartbeat';
    creationAttempted = true;
    const created = assertOk(
      await admin.auth.admin.createUser({
        email,
        password,
        email_confirm: true,
        app_metadata: {
          saha_auth_poc: PREFIX,
          saha_auth_poc_label: HEARTBEAT_LABEL,
          saha_auth_poc_run_id: state.runId,
        },
        user_metadata: {
          saha_auth_poc_label: HEARTBEAT_LABEL,
          saha_auth_poc_run_id: state.runId,
        },
      }),
    );
    const user = created?.user;
    if (user?.id && user.email === email && UUID.test(user.id)) {
      userId = user.id;
      state.users.push({
        id: userId,
        email,
        runId: state.runId,
        marker: PREFIX,
      });
      try {
        await (deps.saveState ?? saveState)(state, { stateDir, stateFile });
      } catch {
        throw new Error(
          'Synthetic identity created but local ownership state could not be saved.',
        );
      }
    }
    if (
      !user?.id ||
      user.email !== email ||
      user.app_metadata?.saha_auth_poc !== PREFIX ||
      user.app_metadata?.saha_auth_poc_run_id !== state.runId
    )
      throw new Error('Created identity failed synthetic marker verification.');
    activeStage = 'user.mark.heartbeat';
    const marked = assertOk(
      await admin.auth.admin.updateUserById(userId, {
        app_metadata: { ...user.app_metadata, saha_auth_poc_user_id: userId },
      }),
    );
    if (marked?.user?.app_metadata?.saha_auth_poc_user_id !== userId)
      throw new Error('Synthetic ownership marker could not be confirmed.');
    await (deps.saveState ?? saveState)(state, { stateDir, stateFile });
    output(
      'Created one marked synthetic customer identity; no SAHA role or MFA factor was assigned.',
    );

    const userClient = (deps.createUserClient ?? client)(url, publicKey, env);
    activeStage = 'auth.sign_in';
    const signIn = await userClient.auth.signInWithPassword({
      email,
      password,
    });
    const session = assertOk(signIn)?.session;
    if (!session?.access_token || signIn?.data?.user?.id !== userId)
      throw new Error('Synthetic user sign-in returned no matching session.');
    const token = session.access_token;
    const claims = sessionClaims(token, userId);
    sessionId = claims.sessionId;
    state.heartbeat = { userId, sessionId };
    await (deps.saveState ?? saveState)(state, { stateDir, stateFile });

    activeStage = 'heartbeat.request';
    const fetchImpl = deps.fetchImpl ?? createGuardedFetch(env);
    const result = await heartbeatRequest({
      url,
      publicKey,
      accessToken: token,
      fetchImpl,
    });
    if (result.kind !== 'success') {
      if (userId && sessionId) {
        output(
          `\nBefore cleanup, optionally run this read-only Development query to inspect the synthetic Auth session and activity row. It contains only this test user's identifiers.\n${heartbeatAssociationSql(userId, sessionId)}`,
        );
        try {
          await input.question(
            'After recording the query result, press Enter to continue cleanup (or type SKIP): ',
          );
        } catch {
          // Diagnostics are best-effort; failure cleanup must still run.
        }
      }
      throw heartbeatRequestError(result);
    }
    output('Heartbeat request: HTTP 200, JSON true.');
    const associationSql = heartbeatAssociationSql(userId, sessionId);
    output(
      `\nRun this read-only query in the trusted Development SQL editor and verify all four results: activity_exists=true, activity_role=customer, auth_session_exists=true, association_matches=true.\n${associationSql}`,
    );
    activeStage = 'heartbeat.database_observation';
    const associationAnswer = await input.question(
      'After verifying the query results, type PASS to continue: ',
    );
    if (String(associationAnswer ?? '').trim() !== 'PASS')
      throw Object.assign(
        new Error('Database observation was not confirmed.'),
        {
          code:
            associationAnswer == null
              ? 'OPERATOR_INPUT_EOF'
              : 'OBSERVATION_NOT_CONFIRMED',
        },
      );

    activeStage = 'auth.global_sign_out';
    assertOk(await userClient.auth.signOut({ scope: 'global' }));
    output(
      'Global sign-out completed; no further heartbeat request will be made.',
    );
    output(
      `\nRun this read-only query in the trusted Development SQL editor. The result must be auth_session_absent=true.\n${heartbeatRevocationSql(userId, sessionId)}`,
    );
    activeStage = 'heartbeat.revocation_observation';
    const revocationAnswer = await input.question(
      'After confirming auth_session_absent=true, type PASS to continue to synthetic-user cleanup: ',
    );
    if (String(revocationAnswer ?? '').trim() !== 'PASS')
      throw Object.assign(
        new Error('Auth session absence was not confirmed.'),
        {
          code:
            revocationAnswer == null
              ? 'OPERATOR_INPUT_EOF'
              : 'OBSERVATION_NOT_CONFIRMED',
        },
      );
  } catch (error) {
    failure = error;
    (deps.error ?? console.error)(sanitizedDiagnostic(activeStage, error));
  } finally {
    activeStage = 'cleanup';
    try {
      if (confirmed && creationAttempted) {
        await deleteRecorded(admin, state, {
          paths: { stateDir, stateFile },
          maximumUsers: 1,
          removeState: async () => {},
        });
        output('Synthetic-user cleanup verified through Auth Admin API.');
        if (userId) {
          const sql = heartbeatCleanupSql(userId);
          output(
            `\nRun this read-only query to verify cascaded cleanup; both results must be true.\n${sql}`,
          );
          const answer = await input.question(
            'After verifying both cleanup results, type PASS to remove local recovery state: ',
          );
          if (String(answer ?? '').trim() !== 'PASS')
            throw new Error(
              'Cleanup SQL observation was not confirmed; state retained.',
            );
        }
      }
      await (deps.removeState ?? rm)(stateFile, { force: true });
    } catch {
      cleanupError = true;
      (deps.error ?? console.error)(
        'Heartbeat cleanup incomplete or unverified; stage=cleanup category=cleanup_unverified. Local state retained when available. Review the marked run before retrying.',
      );
    }
    if (!io) input.close();
  }
  if (failure || cleanupError) process.exitCode = cleanupError ? 2 : 1;
  else
    output(
      'Focused heartbeat test completed and synthetic resources were verified absent.',
    );
}

export async function run({ env = process.env } = {}) {
  const { url, projectRef, adminKey, publicKey } = validateConfig(env);
  await validateCliProjectLink(projectRef);
  let runId;
  try {
    await stat(STATE_FILE);
    throw new Error(
      'Refusing to start: a prior PoC cleanup state file exists; use cleanup first.',
    );
  } catch (error) {
    if (error?.code !== 'ENOENT') throw error;
  }
  const admin = client(url, adminKey, env);
  const io = createInterface({ input: stdin, output: stdout });
  const records = [];
  let cleanupError;
  let cleanupAuthorized = false;
  try {
    activeStage = 'operator_confirmation';
    await confirmOperator(io, url);
    runId = crypto.randomUUID();
    activeStage = 'state.initialize';
    const created = await createSyntheticUsers({
      admin,
      runId,
      projectRef,
      projectUrl: url,
      save: saveState,
    });
    records.push(...created.records);
    const users = created.users;
    console.log(
      'Created exactly two uniquely marked synthetic identities; no SAHA roles were assigned.',
    );

    const state = {
      projectRef,
      projectUrl: url,
      marker: PREFIX,
      runId,
      users: records,
      observations: [],
    };
    const lifecycle = await runMfaLifecycle({
      admin,
      users,
      io,
      url,
      publicKey,
      log: console.log,
      state,
      onObservation: async (_userIndex, observation) => {
        state.observations.push(observation);
        await saveState(state);
      },
    });
    cleanupAuthorized = lifecycle === 'complete' || lifecycle === 'abort';
    if (lifecycle === 'abort') process.exitCode = 1;
  } catch (error) {
    console.error(sanitizedDiagnostic(activeStage, error));
    console.error(
      'Synthetic identities retained for explicit supervised recovery; no cleanup was attempted.',
    );
    process.exitCode = 1;
  } finally {
    activeStage = 'cleanup';
    try {
      if (runId && cleanupAuthorized)
        await deleteRecorded(admin, {
          projectRef,
          projectUrl: url,
          marker: PREFIX,
          runId,
          users: records,
        });
      if (cleanupAuthorized) console.log('Synthetic-user cleanup verified.');
      else if (runId)
        console.log(
          'Synthetic-user state retained; run the explicit cleanup command after reviewing observations.',
        );
    } catch {
      cleanupError = true;
      console.error(
        'PoC cleanup failure: stage=cleanup category=cleanup_unverified. State retained for safe retry; details omitted.',
      );
      process.exitCode = 2;
    }
    io.close();
    if (!cleanupError && !runId)
      await rm(STATE_FILE, { force: true }).catch(() => {});
  }
}

export async function runStaleJwt({
  env = process.env,
  io,
  deps = {},
  stateFile = STATE_FILE,
  stateDir = STATE_DIR,
} = {}) {
  const { url, projectRef, adminKey, publicKey } = validateConfig(env);
  await (deps.validateCliProjectLink ?? validateCliProjectLink)(projectRef);
  try {
    await (deps.stat ?? stat)(stateFile);
    throw new Error(
      'Refusing to start: prior PoC state exists; use cleanup first.',
    );
  } catch (error) {
    if (error?.code !== 'ENOENT') throw error;
  }

  const admin =
    deps.admin ?? (deps.createAdminClient ?? client)(url, adminKey, env);
  const input = io ?? createInterface({ input: stdin, output: stdout });
  const output = deps.log ?? console.log;
  const state = {
    mode: 'stale-jwt',
    projectRef,
    projectUrl: url,
    marker: PREFIX,
    runId: deps.randomUUID ? deps.randomUUID() : crypto.randomUUID(),
    users: [],
    observations: [],
  };
  let userId;
  let sessionId;
  let failure;
  let cleanupError = false;
  let confirmed = false;
  let creationAttempted = false;
  try {
    activeStage = 'operator_confirmation';
    await confirmOperator(input, url, 'RUN SAHA STALE JWT TEST');
    confirmed = true;
    await (deps.saveState ?? saveState)(state, { stateDir, stateFile });

    const nonce = deps.randomUUID ? deps.randomUUID() : crypto.randomUUID();
    const email = `${PREFIX}${HEARTBEAT_LABEL}-stale-jwt-${state.runId}-${nonce}@example.invalid`;
    const password = deps.passwordFactory
      ? deps.passwordFactory()
      : randomBytes(32).toString('base64url');
    activeStage = 'user.create.stale_jwt';
    creationAttempted = true;
    const created = assertOk(
      await admin.auth.admin.createUser({
        email,
        password,
        email_confirm: true,
        app_metadata: {
          saha_auth_poc: PREFIX,
          saha_auth_poc_label: 'stale-jwt-customer',
          saha_auth_poc_run_id: state.runId,
        },
        user_metadata: {
          saha_auth_poc_label: 'stale-jwt-customer',
          saha_auth_poc_run_id: state.runId,
        },
      }),
    );
    const user = created?.user;
    if (user?.id && UUID.test(user.id) && user.email === email) {
      userId = user.id;
      state.users.push({
        id: userId,
        email,
        runId: state.runId,
        marker: PREFIX,
      });
      try {
        await (deps.saveState ?? saveState)(state, { stateDir, stateFile });
      } catch {
        throw new Error(
          'Synthetic identity created but local ownership state could not be saved.',
        );
      }
    }
    if (
      !user?.id ||
      user.email !== email ||
      user.app_metadata?.saha_auth_poc !== PREFIX ||
      user.app_metadata?.saha_auth_poc_run_id !== state.runId ||
      user.app_metadata?.saha_auth_poc_label !== 'stale-jwt-customer'
    )
      throw new Error('Created identity failed synthetic marker verification.');
    activeStage = 'user.mark.stale_jwt';
    const marked = assertOk(
      await admin.auth.admin.updateUserById(userId, {
        app_metadata: { ...user.app_metadata, saha_auth_poc_user_id: userId },
      }),
    );
    if (marked?.user?.app_metadata?.saha_auth_poc_user_id !== userId)
      throw new Error('Synthetic ownership marker could not be confirmed.');
    await (deps.saveState ?? saveState)(state, { stateDir, stateFile });
    output(
      'Created one marked synthetic customer identity; no SAHA role or MFA factor was assigned.',
    );

    const userClient = (deps.createUserClient ?? client)(url, publicKey, env);
    activeStage = 'auth.sign_in';
    const signIn = await userClient.auth.signInWithPassword({
      email,
      password,
    });
    const session = assertOk(signIn)?.session;
    if (!session?.access_token || signIn?.data?.user?.id !== userId)
      throw new Error('Synthetic user sign-in returned no matching session.');
    const token = session.access_token;
    const claims = sessionClaims(token, userId);
    assertAccessTokenUnexpired(token, deps.now ? deps.now() : Date.now());
    sessionId = claims.sessionId;
    state.staleJwt = { userId, sessionId };
    await (deps.saveState ?? saveState)(state, { stateDir, stateFile });

    const fetchImpl = deps.fetchImpl ?? createGuardedFetch(env);
    activeStage = 'heartbeat.positive_control';
    const positive = await heartbeatRequest({
      url,
      publicKey,
      accessToken: token,
      fetchImpl,
    });
    if (positive.kind !== 'success') throw heartbeatRequestError(positive);
    output('Positive control: HTTP 200, JSON true.');
    output(
      `\nRun this read-only query in the trusted Development SQL editor and verify activity_exists=true, activity_role=customer, auth_session_exists=true, and association_matches=true.\n${heartbeatAssociationSql(userId, sessionId)}`,
    );
    activeStage = 'heartbeat.positive_observation';
    const positiveAnswer = await input.question(
      'After confirming all four positive-control results, type PASS to continue: ',
    );
    if (String(positiveAnswer ?? '').trim() !== 'PASS')
      throw new Error('Positive-control SQL observation was not confirmed.');

    activeStage = 'auth.global_sign_out';
    assertOk(await userClient.auth.signOut({ scope: 'global' }));
    output("Global sign-out completed for the synthetic user's sessions.");
    output(
      `\nRun this read-only query before the stale-token call. Record activity_last_seen_at, which must remain unchanged after that call; auth_session_absent must be true.\n${staleJwtObservationSql(userId, sessionId)}`,
    );
    activeStage = 'heartbeat.revocation_observation';
    const revocationAnswer = await input.question(
      'After confirming auth_session_absent=true and recording the activity timestamp (or that the row is absent), type PASS: ',
    );
    if (String(revocationAnswer ?? '').trim() !== 'PASS')
      throw new Error('Auth session revocation was not confirmed.');

    assertAccessTokenUnexpired(token, deps.now ? deps.now() : Date.now());
    activeStage = 'heartbeat.stale_jwt_request';
    const stale = await heartbeatRequest({
      url,
      publicKey,
      accessToken: token,
      fetchImpl,
    });
    output(
      stale.kind === 'json_false'
        ? 'Stale JWT heartbeat: HTTP 200, JSON false.'
        : `Stale JWT heartbeat returned an unexpected safe result: ${stale.kind}${Number.isInteger(stale.status) ? `, HTTP ${stale.status}` : ''}.`,
    );
    output(
      `\nRun the same read-only query again. Require auth_session_absent=true and activity_last_seen_at unchanged from the pre-call result (or the row still absent).\n${staleJwtObservationSql(userId, sessionId)}`,
    );
    activeStage = 'heartbeat.stale_jwt_observation';
    const staleObservation = await input.question(
      'After confirming the session is still absent and activity was not advanced, type PASS: ',
    );
    if (String(staleObservation ?? '').trim() !== 'PASS')
      throw new Error('Post-call SQL observation was not confirmed.');
    if (stale.kind !== 'json_false') {
      const error =
        stale.kind === 'success'
          ? Object.assign(
              new Error('Stale JWT heartbeat did not fail closed.'),
              { code: 'STALE_JWT_NOT_REJECTED' },
            )
          : heartbeatRequestError(stale);
      throw error;
    }
  } catch (error) {
    failure = error;
    (deps.error ?? console.error)(sanitizedDiagnostic(activeStage, error));
  } finally {
    activeStage = 'cleanup';
    try {
      if (confirmed && creationAttempted) {
        await deleteRecorded(admin, state, {
          paths: { stateDir, stateFile },
          maximumUsers: 1,
          removeState: async () => {},
        });
        output('Synthetic-user cleanup verified through Auth Admin API.');
        if (userId) {
          output(
            `\nRun this read-only query to verify final cleanup; both results must be true.\n${heartbeatCleanupSql(userId)}`,
          );
          const answer = await input.question(
            'After verifying auth_sessions_absent=true and session_activity_absent=true, type PASS to clear local recovery state: ',
          );
          if (String(answer ?? '').trim() !== 'PASS')
            throw new Error(
              'Cleanup SQL observation was not confirmed; state retained.',
            );
        }
      }
      await (deps.removeState ?? rm)(stateFile, { force: true });
    } catch {
      cleanupError = true;
      (deps.error ?? console.error)(
        'Stale-JWT cleanup incomplete or unverified; stage=cleanup category=cleanup_unverified. Local state retained when available. Review the marked run before retrying.',
      );
    }
    if (!io) input.close();
  }
  if (failure || cleanupError) process.exitCode = cleanupError ? 2 : 1;
  else output('Stale-JWT rejection test and synthetic-user cleanup verified.');
}

export async function cleanup({ env = process.env, io, deps = {} } = {}) {
  activeStage = 'cleanup.preflight';
  const { url, projectRef, adminKey } = validateConfig(env);
  await (deps.validateCliProjectLink ?? validateCliProjectLink)(projectRef);
  const state = await (deps.loadState ?? loadState)();
  if (url !== state.projectUrl || projectRef !== state.projectRef)
    throw new Error('Refusing cleanup: project mismatch.');
  const input = io ?? createInterface({ input: stdin, output: stdout });
  const stateFile = deps.stateFile ?? STATE_FILE;
  try {
    activeStage = 'cleanup.operator_confirmation';
    await confirmOperator(input, url, 'CLEAN UP SAHA TOTP POC');
    const admin = deps.admin ?? client(url, adminKey, env);
    if (state.mode === 'synthetic-super-admin') {
      if (state.users.length === 0) {
        await deleteRecorded(admin, state, {
          paths: { stateFile },
          maximumUsers: 1,
          removeState: async () => {},
        });
        await (deps.removeState ?? rm)(stateFile, { force: true });
        (deps.log ?? console.log)(
          'Unassigned synthetic identity recovered and removed.',
        );
        return;
      }
      if (state.users.length !== 1)
        throw new Error(
          'Refusing recovery: expected exactly one synthetic identity.',
        );
      const record = state.users[0];
      const lookup = assertOk(await admin.auth.admin.getUserById(record.id));
      const user = lookup?.user;
      if (
        !user ||
        user.id !== record.id ||
        user.email !== record.email ||
        user.app_metadata?.saha_auth_poc !== PREFIX ||
        user.app_metadata?.saha_auth_poc_label !== 'synthetic-super-admin' ||
        user.app_metadata?.saha_auth_poc_run_id !== state.runId ||
        user.app_metadata?.saha_auth_poc_user_id !== record.id
      )
        throw new Error(
          'Refusing recovery: synthetic identity marker mismatch.',
        );
      activeStage = 'cleanup.synthetic_privilege_revocation';
      await (deps.revokeSyntheticAdmin ?? revokeSyntheticAdmin)({
        userId: record.id,
        runId: state.runId,
        projectRef,
        reason: 'authorized synthetic Super Admin PoC recovery cleanup',
      });
      activeStage = 'cleanup.privilege_preflight';
      await (
        deps.verifySyntheticAdminPrivileges ??
        verifySyntheticAdminPrivilegesRevoked
      )({
        userId: record.id,
        runId: state.runId,
        projectRef,
        onDiagnostics:
          deps.onPreflightDiagnostics ??
          ((safe) =>
            console.error(`Preflight structure: ${JSON.stringify(safe)}`)),
      });
      // The immutable platform-role FK prevents deletion. Ban the retained
      // marked account after trusted role/factor revocation.
      activeStage = 'cleanup.synthetic_identity_ban';
      assertOk(
        await admin.auth.admin.updateUserById(record.id, {
          ban_duration: '876000h',
        }),
      );
      activeStage = 'cleanup.session_revocation';
      await (deps.revokeSyntheticSessions ?? revokeSyntheticSessions)({
        admin,
        url,
        publishableKey: env.SUPABASE_PUBLISHABLE_KEY,
        user,
        runId: state.runId,
        createUserClient: deps.createUserClient,
        makePassword: deps.makeRecoveryPassword,
      });
      activeStage = 'cleanup.hosted_verification';
      await (deps.verifySyntheticAdminState ?? verifySyntheticAdminRevoked)({
        userId: record.id,
        runId: state.runId,
        projectRef,
      });
      activeStage = 'cleanup.recovery_state_removal';
      await (deps.removeState ?? rm)(stateFile, { force: true });
      (deps.log ?? console.log)(
        'Synthetic Super Admin privileges revoked; marked identity retained and banned.',
      );
      return;
    }
    const isHeartbeatState =
      state.mode === 'heartbeat' ||
      state.mode === 'stale-jwt' ||
      Boolean(state.heartbeat) ||
      state.users.some((user) => user.email.includes(HEARTBEAT_LABEL));
    if (isHeartbeatState) {
      if (state.users.length > 1)
        throw new Error(
          'Refusing cleanup: heartbeat state contains multiple users.',
        );
      const deleted = await deleteRecorded(admin, state, {
        paths: { stateFile },
        maximumUsers: 1,
        removeState: async () => {},
      });
      const userId = deleted[0]?.id ?? state.users[0]?.id;
      (deps.log ?? console.log)(
        'Heartbeat synthetic-user deletion verified through Auth Admin API.',
      );
      if (userId) {
        (deps.log ?? console.log)(
          `\nRun this read-only query to verify final cleanup; both results must be true.\n${heartbeatCleanupSql(userId)}`,
        );
        const answer = await input.question(
          'After verifying both cleanup results, type PASS to remove local recovery state: ',
        );
        if (String(answer ?? '').trim() !== 'PASS')
          throw new Error(
            'Cleanup SQL observation was not confirmed; state retained.',
          );
      }
      await (deps.removeState ?? rm)(stateFile, { force: true });
    } else {
      await deleteRecorded(admin, state);
    }
  } finally {
    if (!io) input.close();
  }
  (deps.log ?? console.log)(
    'Recorded synthetic identities verified absent and state file removed.',
  );
}

export async function runCleanupPreflight({
  env = process.env,
  deps = {},
} = {}) {
  activeStage = 'cleanup.privilege_preflight';
  const { url, projectRef } = validateConfig(env);
  await (deps.validateCliProjectLink ?? validateCliProjectLink)(projectRef);
  const state = await (deps.loadState ?? loadState)();
  if (
    state.mode !== 'synthetic-super-admin' ||
    state.projectRef !== projectRef ||
    state.projectUrl !== url ||
    state.users.length !== 1
  )
    throw new Error('Refusing preflight for unexpected recovery state.');
  const result = await (
    deps.verifySyntheticAdminPrivileges ?? verifySyntheticAdminPrivilegesRevoked
  )({
    userId: state.users[0].id,
    runId: state.runId,
    projectRef,
    onDiagnostics:
      deps.onDiagnostics ?? ((safe) => console.log(JSON.stringify(safe))),
  });
  return result;
}

export async function finalizeCleanup({
  env = process.env,
  io,
  deps = {},
} = {}) {
  activeStage = 'cleanup_finalize.preflight';
  const { url, projectRef } = validateConfig(env);
  await (deps.validateCliProjectLink ?? validateCliProjectLink)(projectRef);
  const state = await (deps.loadState ?? loadState)();
  if (
    state.mode !== 'synthetic-super-admin' ||
    state.projectRef !== projectRef ||
    state.projectUrl !== url ||
    state.users.length !== 1
  )
    throw new Error('Refusing finalization for unexpected recovery state.');
  const verify = deps.verifySyntheticAdminState ?? verifySyntheticAdminRevoked;
  const target = { userId: state.users[0].id, runId: state.runId, projectRef };
  await verify(target);
  const input = io ?? createInterface({ input: stdin, output: stdout });
  try {
    activeStage = 'cleanup_finalize.operator_confirmation';
    await confirmOperator(input, url, 'FINALIZE SAHA TOTP POC');
    activeStage = 'cleanup_finalize.hosted_verification';
    await verify(target);
    activeStage = 'cleanup_finalize.state_removal';
    await (deps.removeState ?? rm)(deps.stateFile ?? STATE_FILE, {
      force: true,
    });
    (deps.log ?? console.log)('Synthetic Super Admin cleanup finalized.');
  } finally {
    if (!io) input.close();
  }
}

/**
 * Revokes a marked synthetic identity's sessions through supported Auth APIs.
 * The temporary password exists only in memory; the account is always re-banned.
 */
export async function revokeSyntheticSessions({
  admin,
  url,
  publishableKey,
  user,
  runId,
  createUserClient = (targetUrl, key) => client(targetUrl, key),
  makePassword = () => randomBytes(48).toString('base64url'),
}) {
  if (
    !user ||
    !UUID.test(user.id ?? '') ||
    typeof user.email !== 'string' ||
    !user.email.endsWith('@example.invalid') ||
    user.app_metadata?.saha_auth_poc !== PREFIX ||
    user.app_metadata?.saha_auth_poc_label !== 'synthetic-super-admin' ||
    user.app_metadata?.saha_auth_poc_run_id !== runId ||
    user.app_metadata?.saha_auth_poc_user_id !== user.id
  )
    throw new Error('Refusing session recovery for an unmarked identity.');
  if (
    url !== `https://${ALLOWED_DEVELOPMENT_REF}.supabase.co` ||
    !/^sb_publishable_/.test(publishableKey ?? '')
  )
    throw new Error(
      'Refusing session recovery for an invalid Development client.',
    );

  const password = makePassword();
  if (typeof password !== 'string' || password.length < 32)
    throw new Error(
      'Refusing session recovery with an invalid temporary credential.',
    );

  let recoveryError;
  try {
    assertOk(
      await admin.auth.admin.updateUserById(user.id, {
        password,
        ban_duration: 'none',
      }),
    );
    const userClient = createUserClient(url, publishableKey);
    const signIn = assertOk(
      await userClient.auth.signInWithPassword({
        email: user.email,
        password,
      }),
    );
    if (signIn?.user?.id !== user.id || signIn?.session?.user?.id !== user.id)
      throw new Error('Refusing session recovery after identity mismatch.');
    assertOk(await userClient.auth.signOut({ scope: 'global' }));
  } catch (error) {
    recoveryError = error;
  } finally {
    try {
      assertOk(
        await admin.auth.admin.updateUserById(user.id, {
          ban_duration: '876000h',
        }),
      );
    } catch {
      throw Object.assign(
        new Error(
          'Critical: synthetic identity re-ban failed; recovery state must be retained.',
        ),
        { code: 'SYNTHETIC_REBAN_FAILED' },
      );
    }
  }
  if (recoveryError) throw cleanError();
}

export async function runSuperAdminTest({
  env = process.env,
  io,
  deps = {},
  stateFile = STATE_FILE,
  stateDir = STATE_DIR,
} = {}) {
  const { url, projectRef, adminKey, publicKey } = validateConfig(env);
  await (deps.validateCliProjectLink ?? validateCliProjectLink)(projectRef);
  try {
    await (deps.stat ?? stat)(stateFile);
    throw new Error(
      'Refusing to start while a prior PoC recovery state exists.',
    );
  } catch (error) {
    if (error?.code !== 'ENOENT') throw error;
  }
  const input = io ?? createInterface({ input: stdin, output: stdout });
  const output = deps.log ?? console.log;
  const errorOutput = deps.error ?? console.error;
  const admin = deps.admin ?? client(url, adminKey, env);
  const state = {
    mode: 'synthetic-super-admin',
    projectRef,
    projectUrl: url,
    marker: PREFIX,
    runId: deps.randomUUID?.() ?? crypto.randomUUID(),
    users: [],
    factorId: null,
    roleAssigned: false,
  };
  let userId;
  let factorId;
  let userClient;
  let password;
  let confirmed = false;
  let roleAssigned = false;
  let failure;
  let cleanupFailed = false;
  const sqlExec = deps.sqlExec;
  const sqlDeps = {
    ...(sqlExec ? { exec: sqlExec } : {}),
    ...(deps.readLinkedRef ? { readLinkedRef: deps.readLinkedRef } : {}),
  };
  try {
    activeStage = 'operator_confirmation';
    await confirmOperator(input, url, 'RUN SAHA SUPER ADMIN TOTP TEST');
    confirmed = true;
    await (deps.saveState ?? saveState)(state, { stateDir, stateFile });
    if (state.users.length !== 0)
      throw new Error('Unexpected synthetic identity count.');

    const email = `${PREFIX}synthetic-super-admin-${state.runId}-${crypto.randomUUID()}@example.invalid`;
    password =
      deps.passwordFactory?.() ?? randomBytes(32).toString('base64url');
    activeStage = 'user.create.synthetic_super_admin';
    const created = assertOk(
      await admin.auth.admin.createUser({
        email,
        password,
        email_confirm: true,
        app_metadata: {
          saha_auth_poc: PREFIX,
          saha_auth_poc_label: 'synthetic-super-admin',
          saha_auth_poc_run_id: state.runId,
        },
        user_metadata: {
          saha_auth_poc_label: 'synthetic-super-admin',
          saha_auth_poc_run_id: state.runId,
        },
      }),
    );
    const user = created?.user;
    if (
      !user?.id ||
      !UUID.test(user.id) ||
      user.email !== email ||
      user.app_metadata?.saha_auth_poc !== PREFIX ||
      user.app_metadata?.saha_auth_poc_label !== 'synthetic-super-admin' ||
      user.app_metadata?.saha_auth_poc_run_id !== state.runId
    )
      throw new Error('Synthetic identity marker verification failed.');
    userId = user.id;
    state.users.push({ id: userId, email, runId: state.runId, marker: PREFIX });
    await (deps.saveState ?? saveState)(state, { stateDir, stateFile });
    const marked = assertOk(
      await admin.auth.admin.updateUserById(userId, {
        app_metadata: { ...user.app_metadata, saha_auth_poc_user_id: userId },
      }),
    );
    if (marked?.user?.app_metadata?.saha_auth_poc_user_id !== userId)
      throw new Error(
        'Synthetic identity ownership marker verification failed.',
      );
    if (state.users.length !== 1)
      throw new Error('Refusing more than one synthetic identity.');

    activeStage = 'trusted.role_assignment';
    // Persist cleanup intent before the trusted SQL call to cover a process
    // interruption between database commit and local state update.
    roleAssigned = true;
    state.roleAssigned = true;
    await (deps.saveState ?? saveState)(state, { stateDir, stateFile });
    await (deps.grantRole ?? grantSyntheticAdmin)({
      userId,
      runId: state.runId,
      projectRef,
      ...sqlDeps,
    });

    userClient = (deps.createUserClient ?? client)(url, publicKey, env);
    activeStage = 'auth.sign_in';
    const signedIn = assertOk(
      await userClient.auth.signInWithPassword({ email, password }),
    );
    if (signedIn?.user?.id !== userId || !signedIn?.session?.access_token)
      throw new Error(
        'Synthetic sign-in did not return the expected identity.',
      );
    const aal1Read = await userClient
      .from('platform_roles')
      .select('user_id')
      .eq('user_id', userId);
    if (aal1Read.error || (aal1Read.data ?? []).length !== 0)
      throw new Error('AAL1 Super Admin read was not denied.');
    const aal1Rpc = await userClient.rpc(
      'authorize_super_admin_factor_verification',
      { p_factor_id: '00000000-0000-4000-8000-000000000001' },
    );
    if (!aal1Rpc.error && aal1Rpc.data === true)
      throw new Error('AAL1 sensitive factor authorization RPC was allowed.');
    output('AAL1 role read and factor-authorization RPC denied.');

    activeStage = 'totp.enroll';
    const enrolled = assertOk(
      await userClient.auth.mfa.enroll({
        factorType: 'totp',
        friendlyName: `${PREFIX}synthetic-super-admin`,
      }),
    );
    if (!enrolled?.id || !enrolled.totp?.uri)
      throw new Error('TOTP enrollment response incomplete.');
    factorId = enrolled.id;
    state.factorId = factorId;
    await (deps.saveState ?? saveState)(state, { stateDir, stateFile });
    await (deps.reveal ?? revealProvisioningUri)(
      input,
      enrolled.totp.uri,
      'synthetic Super Admin',
    );
    const challenge = assertOk(
      await userClient.auth.mfa.challenge({ factorId }),
    );
    const code = await askCode(
      input,
      'Enter current synthetic Super Admin TOTP code: ',
    );
    activeStage = 'totp.verify';
    const verified = assertOk(
      await userClient.auth.mfa.verify({
        factorId,
        challengeId: challenge.id,
        code,
      }),
    );
    if (!verified?.access_token)
      throw new Error('TOTP verification returned no session.');
    const assurance = assertOk(
      await userClient.auth.mfa.getAuthenticatorAssuranceLevel(),
    );
    if (assurance?.currentLevel !== 'aal2')
      throw new Error('Verified TOTP did not establish AAL2.');
    const unapprovedRead = await userClient
      .from('platform_roles')
      .select('user_id')
      .eq('user_id', userId);
    if (unapprovedRead.error || (unapprovedRead.data ?? []).length !== 0)
      throw new Error('Unapproved AAL2 factor was not denied.');
    const unapprovedRpc = await userClient.rpc(
      'authorize_super_admin_factor_verification',
      { p_factor_id: factorId },
    );
    if (!unapprovedRpc.error && unapprovedRpc.data === true)
      throw new Error('Unapproved factor authorization RPC was allowed.');
    output('Unapproved verified TOTP at AAL2 denied.');

    activeStage = 'trusted.factor_approval';
    await (deps.approveFactor ?? approveSyntheticFactor)({
      userId,
      runId: state.runId,
      factorId,
      projectRef,
      ...sqlDeps,
    });
    const approvedRead = await userClient
      .from('platform_roles')
      .select('user_id')
      .eq('user_id', userId);
    if (
      approvedRead.error ||
      approvedRead.data?.length !== 1 ||
      approvedRead.data[0]?.user_id !== userId
    )
      throw new Error(
        'Approved AAL2 factor did not authorize Super Admin RLS access.',
      );
    output('Approved TOTP at AAL2 authorized the Super Admin RLS read.');

    // Recovery/enrollment RPCs intentionally remain disabled. Verify that an
    // AAL2 session cannot invoke the factor-verification gate as a mutation.
    if (!unapprovedRpc.error && unapprovedRpc.data !== false)
      throw new Error(
        'Sensitive factor-authorization RPC returned an unexpected result.',
      );
    output('Sensitive factor-authorization RPC remained non-granting.');

    const session = assertOk(await userClient.auth.getSession());
    const staleToken = session?.session?.access_token;
    if (!staleToken)
      throw new Error('No active AAL2 token available for revocation check.');
    activeStage = 'auth.global_sign_out';
    assertOk(await userClient.auth.signOut({ scope: 'global' }));
    const response = await (deps.fetchImpl ?? createGuardedFetch(env))(
      `${url}/rest/v1/platform_roles?select=user_id&user_id=eq.${encodeURIComponent(userId)}`,
      { headers: { apikey: publicKey, authorization: `Bearer ${staleToken}` } },
    );
    let staleDenied = response.status === 401 || response.status === 403;
    if (response.ok) {
      const rows = await response.json();
      staleDenied = Array.isArray(rows) && rows.length === 0;
    }
    if (!staleDenied)
      throw new Error('Revoked-session token retained Super Admin access.');
    output('Global sign-out revoked the synthetic Super Admin session.');
  } catch (error) {
    failure = error;
    errorOutput(sanitizedDiagnostic(activeStage, error));
  } finally {
    if (confirmed && userId && roleAssigned) {
      try {
        // Remove server-side authorization before touching Auth factors or
        // signing out, so a partial cleanup cannot retain an active admin role.
        await (deps.revokeRole ?? revokeSyntheticAdmin)({
          userId,
          runId: state.runId,
          reason: 'authorized synthetic Super Admin TOTP test cleanup',
          projectRef,
          ...sqlDeps,
        });
        roleAssigned = false;
        state.roleAssigned = false;
        await (deps.saveState ?? saveState)(state, { stateDir, stateFile });
        if (userClient && factorId) {
          const listed = await userClient.auth.mfa.listFactors();
          const target = (listed.data?.totp ?? []).find(
            (f) => f.id === factorId,
          );
          if (target)
            assertOk(await userClient.auth.mfa.unenroll({ factorId }));
          assertOk(await userClient.auth.signOut({ scope: 'global' }));
        }
        await (deps.removeState ?? rm)(stateFile, { force: true });
        output(
          'Synthetic factor approval and Super Admin role revoked; immutable identity history retained.',
        );
      } catch {
        cleanupFailed = true;
        errorOutput(
          'Synthetic Super Admin cleanup incomplete; stage=cleanup category=cleanup_unverified. Recovery state retained.',
        );
      }
    } else if (confirmed && userId && !roleAssigned) {
      try {
        const current = await admin.auth.admin.getUserById(userId);
        const existing = current.data?.user;
        if (
          existing?.app_metadata?.saha_auth_poc_user_id === userId &&
          existing.app_metadata?.saha_auth_poc_run_id === state.runId
        ) {
          assertOk(await admin.auth.admin.deleteUser(userId));
        }
        await (deps.removeState ?? rm)(stateFile, { force: true });
      } catch {
        cleanupFailed = true;
        errorOutput(
          'Synthetic identity cleanup incomplete; stage=cleanup category=cleanup_unverified. Recovery state retained.',
        );
      }
    }
    password = undefined;
    if (!io) input.close();
  }
  if (failure || cleanupFailed) process.exitCode = cleanupFailed ? 2 : 1;
  else
    output(
      'Super Admin TOTP authorization test completed; synthetic role revoked.',
    );
}

if (
  process.argv[1] &&
  pathToFileURL(resolve(process.argv[1])).href === import.meta.url
) {
  const mode = process.argv[2];
  if (mode === 'run') await run();
  else if (mode === 'heartbeat') await runHeartbeat();
  else if (mode === 'stale-jwt') await runStaleJwt();
  else if (mode === 'diagnostic') {
    try {
      const env = await loadDevelopmentEnvFile();
      await runClaimDiagnostic({ env });
    } catch (error) {
      console.error(
        error?.message?.startsWith('Refusing')
          ? error.message
          : sanitizedDiagnostic(activeStage, error),
      );
      process.exitCode = 1;
    }
  } else if (mode === 'cleanup') {
    try {
      await cleanup();
    } catch (error) {
      console.error(sanitizedDiagnostic(activeStage, error));
      process.exitCode = 1;
    }
  } else if (mode === 'cleanup-preflight') {
    try {
      await runCleanupPreflight();
    } catch (error) {
      console.error(sanitizedDiagnostic(activeStage, error));
      process.exitCode = 1;
    }
  } else if (mode === 'cleanup-finalize') {
    try {
      await finalizeCleanup();
    } catch (error) {
      console.error(sanitizedDiagnostic(activeStage, error));
      process.exitCode = 1;
    }
  } else if (mode === 'super-admin') {
    try {
      const env = await loadDevelopmentEnvFile();
      await runSuperAdminTest({ env });
    } catch (error) {
      console.error(
        error?.message?.startsWith('Refusing')
          ? error.message
          : sanitizedDiagnostic(activeStage, error),
      );
      process.exitCode = 1;
    }
  } else {
    console.log(
      'Usage: node scripts/auth-poc/harness.mjs run|heartbeat|stale-jwt|diagnostic|super-admin|cleanup|cleanup-preflight|cleanup-finalize',
    );
    console.log(
      'Both modes require SUPABASE_URL, SUPABASE_SECRET_KEY, and SUPABASE_PUBLISHABLE_KEY.',
    );
  }
}
