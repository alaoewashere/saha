import { execFile } from 'node:child_process';
import { promisify } from 'node:util';
import { readFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';

const execFileAsync = promisify(execFile);
const DEVELOPMENT_REF = 'xnwjoevmzlnayxfyxwtr';
const PRODUCTION_REF = 'bifarfiannbergjsgkzz';
const CLI_PROJECT_REF_FILE = fileURLToPath(
  new URL('../../supabase/.temp/project-ref', import.meta.url),
);
const UUID =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

/**
 * One-statement, operator-only cleanup transaction. It disables only the
 * lifecycle guard for the duration of this transaction. Audit and immutable
 * history triggers remain enabled. Any assertion/trigger failure rolls back
 * both the role update and trigger state.
 */
export function buildSyntheticAdminRevocationSql({ userId, runId, reason }) {
  if (!UUID.test(userId ?? '') || !UUID.test(runId ?? ''))
    throw new Error('Refusing cleanup for malformed synthetic identity.');
  if (
    typeof reason !== 'string' ||
    reason.trim().length < 12 ||
    reason.length > 240
  )
    throw new Error('Refusing cleanup without a specific audit reason.');
  const safeReason = reason.replaceAll("'", "''");
  return `DO $saha_cleanup$
DECLARE affected integer; factor_row record; had_active_role boolean;
BEGIN
  IF current_user <> 'postgres' THEN RAISE EXCEPTION 'trusted_development_operator_required' USING ERRCODE='42501'; END IF;
  IF NOT EXISTS (SELECT 1 FROM auth.users u WHERE u.id='${userId}'::uuid AND u.raw_app_meta_data ->> 'saha_auth_poc'='saha-totp-poc-' AND u.raw_app_meta_data ->> 'saha_auth_poc_label'='synthetic-super-admin' AND u.raw_app_meta_data ->> 'saha_auth_poc_run_id'='${runId}' AND u.raw_app_meta_data ->> 'saha_auth_poc_user_id'=u.id::text) THEN RAISE EXCEPTION 'synthetic_identity_marker_mismatch' USING ERRCODE='42501'; END IF;
  FOR factor_row IN UPDATE app_private.super_admin_approved_factors SET revoked_at=statement_timestamp(), revoked_by='saha-dev-totp-test-cleanup', revoke_reason='${safeReason}' WHERE user_id='${userId}'::uuid AND revoked_at IS NULL RETURNING factor_id LOOP
    INSERT INTO public.audit_events(actor_role,action,entity_type,entity_id,operation_id,reason,before_state,after_state) VALUES ('system','super_admin.factor_approval_revoked','approved_factor',factor_row.factor_id::text,'${runId}','${safeReason}',jsonb_build_object('user_id','${userId}','active',true),jsonb_build_object('active',false));
  END LOOP;
  SELECT EXISTS (SELECT 1 FROM public.platform_roles WHERE user_id='${userId}'::uuid AND role='super_admin' AND revoked_at IS NULL) INTO had_active_role;
  IF had_active_role THEN
    IF NOT EXISTS (SELECT 1 FROM pg_trigger t WHERE t.tgrelid='public.platform_roles'::regclass AND t.tgname='platform_roles_lifecycle_guard' AND NOT t.tgisinternal AND t.tgenabled <> 'D') THEN RAISE EXCEPTION 'lifecycle_guard_missing_or_disabled'; END IF;
    EXECUTE 'ALTER TABLE public.platform_roles DISABLE TRIGGER platform_roles_lifecycle_guard';
    UPDATE public.platform_roles SET revoked_at=statement_timestamp(), revoked_by=NULL, revoke_reason='${safeReason}' WHERE user_id='${userId}'::uuid AND role='super_admin' AND revoked_at IS NULL;
    GET DIAGNOSTICS affected = ROW_COUNT;
    IF affected <> 1 THEN RAISE EXCEPTION 'expected_exactly_one_role_revocation'; END IF;
    EXECUTE 'ALTER TABLE public.platform_roles ENABLE TRIGGER platform_roles_lifecycle_guard';
    IF NOT EXISTS (SELECT 1 FROM public.audit_events WHERE action='platform_role.revoked' AND entity_id='${userId}' AND reason='${safeReason}') OR NOT EXISTS (SELECT 1 FROM app_private.platform_role_history h JOIN public.platform_roles r ON r.id=h.role_assignment_id WHERE r.user_id='${userId}'::uuid AND h.event_type='revoke' AND h.reason='${safeReason}') THEN RAISE EXCEPTION 'revocation_audit_or_immutable_history_missing'; END IF;
  END IF;
  IF EXISTS (SELECT 1 FROM pg_trigger WHERE tgrelid='public.platform_roles'::regclass AND tgname='platform_roles_lifecycle_guard' AND tgenabled='D') OR EXISTS (SELECT 1 FROM public.platform_roles WHERE user_id='${userId}'::uuid AND role='super_admin' AND revoked_at IS NULL) OR EXISTS (SELECT 1 FROM app_private.super_admin_approved_factors WHERE user_id='${userId}'::uuid AND revoked_at IS NULL) THEN RAISE EXCEPTION 'synthetic_privilege_remains_or_guard_disabled'; END IF;
END
$saha_cleanup$;`;
}

function sqlIdentity(userId, runId, label = 'synthetic-super-admin') {
  if (!UUID.test(userId ?? '') || !UUID.test(runId ?? ''))
    throw new Error('Refusing trusted SQL for malformed synthetic identity.');
  return `u.id='${userId}'::uuid AND u.raw_app_meta_data ->> 'saha_auth_poc'='saha-totp-poc-' AND u.raw_app_meta_data ->> 'saha_auth_poc_label'='${label}' AND u.raw_app_meta_data ->> 'saha_auth_poc_run_id'='${runId}' AND u.raw_app_meta_data ->> 'saha_auth_poc_user_id'=u.id::text`;
}

async function trustedQuery(
  sql,
  projectRef,
  { exec = execFileAsync, readLinkedRef = readFile } = {},
) {
  let linked;
  try {
    linked = (await readLinkedRef(CLI_PROJECT_REF_FILE, 'utf8')).trim();
  } catch {
    throw new Error('Refusing trusted SQL: CLI project link unavailable.');
  }
  if (projectRef === PRODUCTION_REF || linked === PRODUCTION_REF)
    throw new Error('Refusing protected Production operation.');
  if (projectRef !== DEVELOPMENT_REF || linked !== DEVELOPMENT_REF)
    throw new Error(
      'Refusing trusted SQL outside the allowlisted Development project.',
    );
  try {
    await exec(
      'supabase',
      ['db', 'query', '--linked', '--output', 'json', sql],
      { shell: false, maxBuffer: 1024 * 1024 },
    );
  } catch {
    throw new Error(
      'Trusted Development SQL operation failed; inspect state before retry.',
    );
  }
}

export async function grantSyntheticAdmin({
  userId,
  runId,
  projectRef,
  exec,
  readLinkedRef,
}) {
  const who = sqlIdentity(userId, runId);
  await trustedQuery(
    `DO $grant$ BEGIN IF current_user <> 'postgres' THEN RAISE EXCEPTION 'trusted_operator_required' USING ERRCODE='42501'; END IF; IF NOT EXISTS (SELECT 1 FROM auth.users u WHERE ${who}) THEN RAISE EXCEPTION 'synthetic_identity_marker_mismatch'; END IF; IF (SELECT count(*) FROM public.platform_roles WHERE role='super_admin' AND revoked_at IS NULL) <> 0 OR (SELECT count(*) FROM app_private.super_admin_approved_factors WHERE revoked_at IS NULL) <> 0 THEN RAISE EXCEPTION 'unexpected_existing_super_admin_state'; END IF; INSERT INTO public.platform_roles(user_id,role,grant_reason) VALUES ('${userId}'::uuid,'super_admin','authorized isolated synthetic TOTP verification'); END $grant$;`,
    projectRef,
    { exec, readLinkedRef },
  );
}

export async function approveSyntheticFactor({
  userId,
  runId,
  factorId,
  projectRef,
  exec,
  readLinkedRef,
}) {
  if (!UUID.test(factorId ?? ''))
    throw new Error('Refusing approval for malformed factor.');
  const who = sqlIdentity(userId, runId);
  await trustedQuery(
    `DO $approve$ BEGIN IF current_user <> 'postgres' THEN RAISE EXCEPTION 'trusted_operator_required' USING ERRCODE='42501'; END IF; IF NOT EXISTS (SELECT 1 FROM auth.users u WHERE ${who}) OR NOT EXISTS (SELECT 1 FROM public.platform_roles WHERE user_id='${userId}'::uuid AND role='super_admin' AND revoked_at IS NULL) OR (SELECT count(*) FROM public.platform_roles WHERE role='super_admin' AND revoked_at IS NULL) <> 1 OR (SELECT count(*) FROM app_private.super_admin_approved_factors WHERE revoked_at IS NULL) <> 0 OR NOT EXISTS (SELECT 1 FROM auth.mfa_factors WHERE id='${factorId}'::uuid AND user_id='${userId}'::uuid AND factor_type='totp'::auth.factor_type AND status='verified'::auth.factor_status) THEN RAISE EXCEPTION 'synthetic_verified_factor_preconditions_failed'; END IF; INSERT INTO app_private.super_admin_approved_factors(user_id,factor_id,approved_by,approval_reason) VALUES ('${userId}'::uuid,'${factorId}'::uuid,'saha-dev-totp-test','founder-authorized isolated hosted TOTP test'); INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,before_state,after_state) VALUES ('${userId}'::uuid,'system','super_admin.factor_approved','approved_factor','${factorId}','${runId}','founder-authorized isolated hosted TOTP test',NULL,jsonb_build_object('user_id','${userId}','factor_id','${factorId}')); END $approve$;`,
    projectRef,
    { exec, readLinkedRef },
  );
}

export async function revokeSyntheticAdmin({
  userId,
  runId,
  reason,
  projectRef,
  exec = execFileAsync,
  readLinkedRef = readFile,
}) {
  let linkedRef;
  try {
    linkedRef = (await readLinkedRef(CLI_PROJECT_REF_FILE, 'utf8')).trim();
  } catch {
    throw new Error(
      'Refusing cleanup: linked Supabase project cannot be verified.',
    );
  }
  if (projectRef === PRODUCTION_REF || linkedRef === PRODUCTION_REF)
    throw new Error('Refusing protected Production cleanup.');
  if (projectRef !== DEVELOPMENT_REF || linkedRef !== DEVELOPMENT_REF)
    throw new Error(
      'Refusing cleanup unless both project references are SAHA Development.',
    );
  const sql = buildSyntheticAdminRevocationSql({ userId, runId, reason });
  try {
    await exec(
      'supabase',
      ['db', 'query', '--linked', '--output', 'json', sql],
      {
        maxBuffer: 1024 * 1024,
        shell: false,
      },
    );
  } catch {
    throw new Error(
      'Synthetic Super Admin revocation failed; inspect trusted Development state before retry.',
    );
  }
}

export async function verifySyntheticAdminRevoked({
  userId,
  runId,
  projectRef,
  exec = execFileAsync,
  readLinkedRef = readFile,
}) {
  const who = sqlIdentity(userId, runId);
  let linked;
  try {
    linked = (await readLinkedRef(CLI_PROJECT_REF_FILE, 'utf8')).trim();
  } catch {
    throw new Error(
      'Refusing verification: linked project cannot be verified.',
    );
  }
  if (
    projectRef !== DEVELOPMENT_REF ||
    linked !== DEVELOPMENT_REF ||
    linked === PRODUCTION_REF
  )
    throw new Error(
      'Refusing verification outside the allowlisted Development project.',
    );
  const sql = `SELECT
    (SELECT count(*) FROM auth.users u WHERE ${who}) AS marked_user_count,
    (SELECT count(*) FROM public.platform_roles WHERE user_id='${userId}'::uuid AND role='super_admin' AND revoked_at IS NULL) AS active_role_count,
    (SELECT count(*) FROM app_private.super_admin_approved_factors WHERE user_id='${userId}'::uuid AND revoked_at IS NULL) AS active_approval_count,
    (SELECT count(*) FROM auth.sessions WHERE user_id='${userId}'::uuid) AS remaining_session_count,
    (SELECT banned_until > now() FROM auth.users u WHERE ${who}) AS identity_banned`;
  let output;
  try {
    ({ stdout: output } = await exec(
      'supabase',
      ['db', 'query', '--linked', '--output', 'json', sql],
      { shell: false, maxBuffer: 1024 * 1024 },
    ));
  } catch {
    throw new Error(
      'Cleanup verification query failed; recovery state retained.',
    );
  }
  let row;
  try {
    const parsed = JSON.parse(output);
    row = (Array.isArray(parsed) ? parsed : parsed.rows)?.[0];
  } catch {
    row = undefined;
  }
  if (
    !row ||
    Number(row.marked_user_count) !== 1 ||
    Number(row.active_role_count) !== 0 ||
    Number(row.active_approval_count) !== 0 ||
    Number(row.remaining_session_count) !== 0 ||
    row.identity_banned !== true
  )
    throw Object.assign(
      new Error('Cleanup is incomplete; recovery state must be retained.'),
      { code: 'CLEANUP_INCOMPLETE' },
    );
  return true;
}

export async function verifySyntheticAdminPrivilegesRevoked({
  userId,
  runId,
  projectRef,
  exec = execFileAsync,
  readLinkedRef = readFile,
  onDiagnostics = () => {},
}) {
  const who = sqlIdentity(userId, runId);
  let linked;
  try {
    linked = (await readLinkedRef(CLI_PROJECT_REF_FILE, 'utf8')).trim();
  } catch {
    throw new Error(
      'Refusing verification: linked project cannot be verified.',
    );
  }
  if (
    projectRef !== DEVELOPMENT_REF ||
    linked !== DEVELOPMENT_REF ||
    linked === PRODUCTION_REF
  )
    throw new Error(
      'Refusing verification outside the allowlisted Development project.',
    );
  const sql = `SELECT
    (SELECT count(*) FROM auth.users u WHERE ${who}) AS marked_user_count,
    (SELECT count(*) FROM public.platform_roles WHERE user_id='${userId}'::uuid AND role='super_admin' AND revoked_at IS NULL) AS active_role_count,
    (SELECT count(*) FROM app_private.super_admin_approved_factors WHERE user_id='${userId}'::uuid AND revoked_at IS NULL) AS active_approval_count`;
  let output;
  const diagnostic = {
    processExitStatus: null,
    jsonParseSuccess: false,
    rootJsonType: 'unavailable',
    rootPropertyNames: [],
    rowsExists: false,
    rowsType: 'unavailable',
    rowCount: null,
    firstRowColumnNames: [],
    validationFailureCategory: 'not_evaluated',
    markerConditionPassed: false,
    privilegeCountsConditionPassed: false,
  };
  try {
    const processResult = await exec(
      'supabase',
      ['db', 'query', '--linked', '--output', 'json', sql],
      { shell: false, maxBuffer: 1024 * 1024 },
    );
    output = processResult.stdout;
    diagnostic.processExitStatus = 0;
  } catch (error) {
    diagnostic.processExitStatus = Number.isInteger(error?.code)
      ? error.code
      : 1;
    const detail =
      `${error?.stderr ?? ''} ${error?.message ?? ''}`.toLowerCase();
    const code =
      /42501|permission denied|insufficient privilege|not authorized/.test(
        detail,
      )
        ? 'PRIVILEGE_PREFLIGHT_PERMISSION'
        : /could not connect|connection refused|timed out|timeout|network|dns|tls/.test(
              detail,
            )
          ? 'PRIVILEGE_PREFLIGHT_CONNECTION'
          : 'PRIVILEGE_PREFLIGHT_QUERY_FAILED';
    diagnostic.validationFailureCategory = code;
    onDiagnostics(diagnostic);
    throw Object.assign(
      new Error('Privilege preflight query failed; account remains banned.'),
      { code },
    );
  }
  let parsed;
  try {
    parsed = JSON.parse(output);
    diagnostic.jsonParseSuccess = true;
  } catch {
    diagnostic.validationFailureCategory = 'json_parse_failure';
    onDiagnostics(diagnostic);
    throw Object.assign(
      new Error(
        'Privilege preflight returned invalid JSON; account remains banned.',
      ),
      { code: 'PRIVILEGE_PREFLIGHT_RESPONSE' },
    );
  }
  diagnostic.rootJsonType = Array.isArray(parsed)
    ? 'array'
    : parsed === null
      ? 'null'
      : typeof parsed;
  diagnostic.rootPropertyNames =
    parsed && typeof parsed === 'object' && !Array.isArray(parsed)
      ? Object.keys(parsed)
          .filter((key) => /^[a-zA-Z0-9_]{1,40}$/.test(key))
          .sort()
          .slice(0, 20)
      : [];
  diagnostic.rowsExists = Boolean(
    parsed && typeof parsed === 'object' && Object.hasOwn(parsed, 'rows'),
  );
  // Supabase CLI emits either { rows: [...] } or the rows array directly.
  const rows = Array.isArray(parsed) ? parsed : parsed?.rows;
  diagnostic.rowsType = Array.isArray(rows)
    ? 'array'
    : rows === null
      ? 'null'
      : typeof rows;
  diagnostic.rowCount = Array.isArray(rows) ? rows.length : null;
  const row = Array.isArray(rows) ? rows[0] : undefined;
  diagnostic.firstRowColumnNames =
    row && typeof row === 'object' && !Array.isArray(row)
      ? Object.keys(row)
          .filter((key) => /^[a-zA-Z0-9_]{1,40}$/.test(key))
          .sort()
          .slice(0, 20)
      : [];
  if (
    !row ||
    !['marked_user_count', 'active_role_count', 'active_approval_count'].every(
      (key) => /^(?:0|[1-9][0-9]*)$/.test(String(row[key] ?? '')),
    )
  ) {
    diagnostic.validationFailureCategory = 'unexpected_response_shape';
    onDiagnostics(diagnostic);
    throw Object.assign(
      new Error(
        'Privilege preflight returned an unexpected result; account remains banned.',
      ),
      { code: 'PRIVILEGE_PREFLIGHT_RESPONSE' },
    );
  }
  diagnostic.markerConditionPassed = Number(row.marked_user_count) === 1;
  diagnostic.privilegeCountsConditionPassed =
    Number(row.active_role_count) === 0 &&
    Number(row.active_approval_count) === 0;
  if (Number(row.marked_user_count) !== 1) {
    diagnostic.validationFailureCategory = 'marker_mismatch';
    onDiagnostics(diagnostic);
    throw Object.assign(
      new Error(
        'Synthetic identity marker did not match; account remains banned.',
      ),
      { code: 'PRIVILEGE_PREFLIGHT_MARKER' },
    );
  }
  if (
    Number(row.active_role_count) !== 0 ||
    Number(row.active_approval_count) !== 0
  ) {
    diagnostic.validationFailureCategory = 'privileges_remain';
    onDiagnostics(diagnostic);
    throw Object.assign(
      new Error('Synthetic privileges remain active; account remains banned.'),
      { code: 'PRIVILEGE_PREFLIGHT_PRIVILEGES' },
    );
  }
  diagnostic.validationFailureCategory = 'passed';
  onDiagnostics(diagnostic);
  return true;
}
