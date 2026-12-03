-- Audited Super Admin handover and identity retirement foundation.
-- Apply only through the approved migration runner; this migration is forward-only.

DO $$
BEGIN
  IF to_regclass('auth.users') IS NULL
     OR to_regclass('auth.sessions') IS NULL
     OR to_regclass('auth.mfa_factors') IS NULL
     OR to_regclass('public.platform_roles') IS NULL
     OR to_regclass('app_private.super_admin_approved_factors') IS NULL
     OR to_regclass('app_private.super_admin_recovery_codes') IS NULL
     OR to_regclass('app_private.super_admin_recovery_attempts') IS NULL
     OR to_regclass('app_private.super_admin_factor_enrollment_grants') IS NULL
     OR to_regclass('app_private.session_activity') IS NULL
     OR to_regclass('public.audit_events') IS NULL THEN
    RAISE EXCEPTION 'SAHA identity lifecycle prerequisites are missing';
  END IF;

  IF NOT has_schema_privilege(current_user, 'auth', 'USAGE')
     OR NOT has_table_privilege(current_user, 'auth.users', 'SELECT')
     OR NOT has_table_privilege(current_user, 'auth.users', 'REFERENCES')
     OR NOT has_table_privilege(current_user, 'auth.sessions', 'SELECT')
     OR NOT has_table_privilege(current_user, 'auth.mfa_factors', 'SELECT')
     OR NOT has_type_privilege(current_user, 'auth.factor_type', 'USAGE')
     OR NOT has_type_privilege(current_user, 'auth.factor_status', 'USAGE') THEN
    RAISE EXCEPTION 'Migration role lacks required Auth read, reference, schema, or enum access';
  END IF;
  IF NOT has_schema_privilege(current_user, 'app_private', 'USAGE,CREATE')
     OR NOT has_table_privilege(current_user, 'public.platform_roles', 'SELECT,INSERT,UPDATE,DELETE')
     OR NOT has_table_privilege(current_user, 'public.audit_events', 'INSERT')
     OR NOT has_table_privilege(current_user, 'app_private.super_admin_approved_factors', 'SELECT,UPDATE')
     OR NOT has_table_privilege(current_user, 'app_private.super_admin_recovery_attempts', 'SELECT')
     OR NOT has_table_privilege(current_user, 'app_private.super_admin_factor_enrollment_grants', 'SELECT')
     OR NOT has_table_privilege(current_user, 'app_private.session_activity', 'SELECT,UPDATE') THEN
    RAISE EXCEPTION 'Migration role lacks required SAHA lifecycle object privileges';
  END IF;
  IF EXISTS (
    SELECT 1
    FROM (VALUES
      ('public', 'platform_roles'),
      ('public', 'venue_memberships'),
      ('public', 'audit_events'),
      ('app_private', 'super_admin_approved_factors'),
      ('app_private', 'super_admin_recovery_codes'),
      ('app_private', 'super_admin_recovery_attempts'),
      ('app_private', 'super_admin_factor_enrollment_grants'),
      ('app_private', 'session_activity')
    ) AS required_owner(schema_name, relation_name)
    JOIN pg_class relation ON relation.oid = to_regclass(format('%I.%I', required_owner.schema_name, required_owner.relation_name))
    WHERE relation.relowner <> (SELECT role.oid FROM pg_roles role WHERE role.rolname = current_user)
  ) THEN
    RAISE EXCEPTION 'Migration role must own the SAHA relations it alters or protects';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM app_private.super_admin_recovery_codes code
    LEFT JOIN auth.users users ON users.id = code.user_id
    WHERE users.id IS NULL
  ) THEN
    RAISE EXCEPTION 'Orphaned recovery-code hashes exist; review them before lifecycle migration';
  END IF;

  -- Reconcile only role facts that are unambiguously supported by existing
  -- audit rows. Missing or ambiguous evidence blocks the migration.
  IF EXISTS (
    SELECT 1
    FROM public.platform_roles role_row
    WHERE (
      SELECT count(*)
      FROM public.audit_events event_row
      WHERE event_row.action = 'platform_role.granted'
        AND event_row.entity_type = 'platform_role'
        AND event_row.entity_id = role_row.user_id::text
        AND event_row.reason = role_row.grant_reason
        AND event_row.after_state ->> 'role' = role_row.role
    ) <> 1
    OR (role_row.revoked_at IS NOT NULL AND (
      SELECT count(*)
      FROM public.audit_events event_row
      WHERE event_row.action = 'platform_role.revoked'
        AND event_row.entity_type = 'platform_role'
        AND event_row.entity_id = role_row.user_id::text
        AND event_row.reason = role_row.revoke_reason
        AND event_row.before_state ->> 'role' = role_row.role
        AND (event_row.after_state ->> 'revoked_at')::timestamptz = role_row.revoked_at
    ) <> 1)
  ) THEN
    RAISE EXCEPTION 'Platform role history is missing or ambiguous in audit_events; reconcile before lifecycle migration';
  END IF;
  IF EXISTS (
    SELECT 1
    FROM public.audit_events event_row
    WHERE event_row.action IN ('platform_role.granted', 'platform_role.revoked')
      AND event_row.entity_type = 'platform_role'
      AND (
        SELECT count(*)
        FROM public.platform_roles role_row
        WHERE role_row.user_id::text = event_row.entity_id
          AND role_row.role = COALESCE(event_row.after_state ->> 'role', event_row.before_state ->> 'role')
          AND (
            (event_row.action = 'platform_role.granted' AND role_row.grant_reason = event_row.reason)
            OR
            (event_row.action = 'platform_role.revoked'
             AND role_row.revoke_reason = event_row.reason
             AND (event_row.after_state ->> 'revoked_at')::timestamptz = role_row.revoked_at)
          )
      ) <> 1
  ) THEN
    RAISE EXCEPTION 'Unmatched or ambiguous platform role audit evidence exists; reconcile before lifecycle migration';
  END IF;
END;
$$;

-- Role assignments remain current authorization state. Durable history has no
-- Auth-user FK, so it survives deletion of an identity.
CREATE TABLE app_private.platform_role_history (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  operation_id uuid NOT NULL,
  event_type text NOT NULL CHECK (event_type IN ('grant', 'revoke', 'handover', 'retirement')),
  role_assignment_id uuid NOT NULL,
  subject_user_id uuid NOT NULL,
  counterparty_user_id uuid,
  actor_user_id uuid,
  actor_role text NOT NULL CHECK (actor_role IN ('anonymous', 'customer', 'venue_admin', 'super_admin', 'system')),
  database_session_role text NOT NULL,
  reason text NOT NULL CHECK (length(btrim(reason)) > 0),
  approval_ref text,
  request_id text,
  source_audit_event_id bigint,
  occurred_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  CHECK (subject_user_id IS DISTINCT FROM counterparty_user_id),
  CHECK (event_type <> 'handover' OR counterparty_user_id IS NOT NULL)
);
ALTER TABLE app_private.platform_role_history
  ADD CONSTRAINT platform_role_history_operation_event_assignment
  UNIQUE (operation_id, event_type, role_assignment_id);
CREATE UNIQUE INDEX platform_role_history_source_audit_event
  ON app_private.platform_role_history(source_audit_event_id)
  WHERE source_audit_event_id IS NOT NULL;
CREATE INDEX platform_role_history_subject_time
  ON app_private.platform_role_history(subject_user_id, occurred_at DESC);

CREATE TABLE app_private.identity_lifecycle_operations (
  operation_id uuid PRIMARY KEY,
  operation_type text NOT NULL CHECK (operation_type = 'super_admin_retirement'),
  target_user_id uuid NOT NULL,
  target_role_assignment_id uuid NOT NULL,
  successor_user_id uuid NOT NULL,
  stage text NOT NULL CHECK (stage IN (
    'initiated', 'auth_delete_pending', 'auth_delete_failed', 'auth_deleted', 'completed'
  )),
  reason text NOT NULL CHECK (length(btrim(reason)) > 0),
  approval_ref text NOT NULL CHECK (length(btrim(approval_ref)) > 0),
  failure_code text CHECK (failure_code IN (
    'admin_api_unavailable', 'auth_delete_rejected', 'dependency_conflict', 'operator_interrupted', 'other'
  )),
  created_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  updated_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  completed_at timestamptz,
  CHECK (target_user_id <> successor_user_id),
  CHECK ((stage = 'auth_delete_failed') = (failure_code IS NOT NULL)),
  CHECK ((stage = 'completed') = (completed_at IS NOT NULL))
);
CREATE INDEX identity_lifecycle_target_time
  ON app_private.identity_lifecycle_operations(target_user_id, created_at DESC);

-- Recovery hashes are disposable Auth-linked state. Failed-attempt evidence is
-- copied to this no-FK table before the Auth user is deleted.
CREATE TABLE app_private.super_admin_recovery_attempt_history (
  operation_id uuid NOT NULL REFERENCES app_private.identity_lifecycle_operations(operation_id) ON DELETE RESTRICT,
  source_attempt_id bigint NOT NULL,
  subject_user_id uuid NOT NULL,
  attempted_at timestamptz NOT NULL,
  succeeded boolean NOT NULL,
  archived_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  PRIMARY KEY (operation_id, source_attempt_id)
);

ALTER TABLE public.platform_roles ADD COLUMN operation_id uuid;

-- Preserve exact legacy role facts with pointers to the matching original audit
-- rows. A deterministic UUID is only a reconciliation key; old role rows are
-- not rewritten and no new historical event is asserted.

-- Legacy revoked assignments remain untouched until an explicit retirement.
-- Permit a null human actor only when a stable owner-operation UUID is present;
-- never falsify an actor UUID to satisfy the old row constraint.
DO $$
DECLARE constraint_name text;
BEGIN
  FOR constraint_name IN
    SELECT conname
    FROM pg_constraint
    WHERE conrelid = 'public.platform_roles'::regclass
      AND contype = 'c'
      AND position('revoked_by IS NOT NULL' IN pg_get_constraintdef(oid)) > 0
  LOOP
    EXECUTE format('ALTER TABLE public.platform_roles DROP CONSTRAINT %I', constraint_name);
  END LOOP;
END;
$$;

ALTER TABLE public.platform_roles
  ADD CONSTRAINT platform_roles_revocation_metadata_check CHECK (
    (revoked_at IS NULL AND revoked_by IS NULL AND revoke_reason IS NULL)
    OR (revoked_at IS NOT NULL
        AND length(btrim(revoke_reason)) > 0
        AND (revoked_by IS NOT NULL OR operation_id IS NOT NULL))
  );

-- Existing orphan hashes are a migration blocker, not silently discarded data.
ALTER TABLE app_private.super_admin_recovery_codes
  ADD CONSTRAINT super_admin_recovery_codes_user_fk
  FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE NOT VALID;
ALTER TABLE app_private.super_admin_recovery_codes
  VALIDATE CONSTRAINT super_admin_recovery_codes_user_fk;

ALTER TABLE app_private.platform_role_history ENABLE ROW LEVEL SECURITY;
ALTER TABLE app_private.platform_role_history FORCE ROW LEVEL SECURITY;
ALTER TABLE app_private.identity_lifecycle_operations ENABLE ROW LEVEL SECURITY;
ALTER TABLE app_private.identity_lifecycle_operations FORCE ROW LEVEL SECURITY;
ALTER TABLE app_private.super_admin_recovery_attempt_history ENABLE ROW LEVEL SECURITY;
ALTER TABLE app_private.super_admin_recovery_attempt_history FORCE ROW LEVEL SECURITY;

-- Forced RLS remains enabled. Grant only this migration/function owner the
-- row access needed by its SECURITY DEFINER functions; no global BYPASSRLS is
-- required. The approved-factor table gets only the SELECT/UPDATE it needs.
DO $$
DECLARE migration_role name := current_user;
BEGIN
  EXECUTE format(
    'CREATE POLICY lifecycle_owner_history_read ON app_private.platform_role_history FOR SELECT TO %I USING (true)',
    migration_role
  );
  EXECUTE format(
    'CREATE POLICY lifecycle_owner_history_insert ON app_private.platform_role_history FOR INSERT TO %I WITH CHECK (true)',
    migration_role
  );
  EXECUTE format(
    'CREATE POLICY lifecycle_owner_operations_read ON app_private.identity_lifecycle_operations FOR SELECT TO %I USING (true)',
    migration_role
  );
  EXECUTE format(
    'CREATE POLICY lifecycle_owner_operations_insert ON app_private.identity_lifecycle_operations FOR INSERT TO %I WITH CHECK (true)',
    migration_role
  );
  EXECUTE format(
    'CREATE POLICY lifecycle_owner_operations_update ON app_private.identity_lifecycle_operations FOR UPDATE TO %I USING (true) WITH CHECK (true)',
    migration_role
  );
  EXECUTE format(
    'CREATE POLICY lifecycle_owner_attempt_history_read ON app_private.super_admin_recovery_attempt_history FOR SELECT TO %I USING (true)',
    migration_role
  );
  EXECUTE format(
    'CREATE POLICY lifecycle_owner_attempt_history_insert ON app_private.super_admin_recovery_attempt_history FOR INSERT TO %I WITH CHECK (true)',
    migration_role
  );
  EXECUTE format(
    'CREATE POLICY lifecycle_owner_approved_factor_read ON app_private.super_admin_approved_factors FOR SELECT TO %I USING (true)',
    migration_role
  );
  EXECUTE format(
    'CREATE POLICY lifecycle_owner_approved_factor_insert ON app_private.super_admin_approved_factors FOR INSERT TO %I WITH CHECK (true)',
    migration_role
  );
  EXECUTE format(
    'CREATE POLICY lifecycle_owner_approved_factor_update ON app_private.super_admin_approved_factors FOR UPDATE TO %I USING (true) WITH CHECK (true)',
    migration_role
  );
END;
$$;

-- Preserve original audit facts after the migration owner has narrowly scoped
-- RLS access. Each copied row points to exactly one pre-existing audit event.
INSERT INTO app_private.platform_role_history(
  operation_id, event_type, role_assignment_id, subject_user_id,
  actor_user_id, actor_role, database_session_role, reason,
  request_id, source_audit_event_id, occurred_at
)
SELECT COALESCE(role_row.operation_id, md5('saha-role-history:' || role_row.id::text)::uuid),
       'grant', role_row.id, role_row.user_id,
       event_row.actor_user_id, event_row.actor_role, 'legacy_audit_reconciled',
       event_row.reason, event_row.request_id, event_row.id, event_row.created_at
FROM public.platform_roles role_row
CROSS JOIN LATERAL (
  SELECT event_row.*
  FROM public.audit_events event_row
  WHERE event_row.action = 'platform_role.granted'
    AND event_row.entity_type = 'platform_role'
    AND event_row.entity_id = role_row.user_id::text
    AND event_row.reason = role_row.grant_reason
    AND event_row.after_state ->> 'role' = role_row.role
) event_row;

INSERT INTO app_private.platform_role_history(
  operation_id, event_type, role_assignment_id, subject_user_id,
  actor_user_id, actor_role, database_session_role, reason,
  request_id, source_audit_event_id, occurred_at
)
SELECT COALESCE(role_row.operation_id, md5('saha-role-history:' || role_row.id::text)::uuid),
       'revoke', role_row.id, role_row.user_id,
       event_row.actor_user_id, event_row.actor_role, 'legacy_audit_reconciled',
       event_row.reason, event_row.request_id, event_row.id, event_row.created_at
FROM public.platform_roles role_row
CROSS JOIN LATERAL (
  SELECT event_row.*
  FROM public.audit_events event_row
  WHERE role_row.revoked_at IS NOT NULL
    AND event_row.action = 'platform_role.revoked'
    AND event_row.entity_type = 'platform_role'
    AND event_row.entity_id = role_row.user_id::text
    AND event_row.reason = role_row.revoke_reason
    AND event_row.before_state ->> 'role' = role_row.role
    AND (event_row.after_state ->> 'revoked_at')::timestamptz = role_row.revoked_at
) event_row;

REVOKE ALL ON app_private.platform_role_history,
  app_private.identity_lifecycle_operations,
  app_private.super_admin_recovery_attempt_history
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON SEQUENCE app_private.platform_role_history_id_seq
  FROM PUBLIC, anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION app_private.guard_platform_role_assignment()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, app_private
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NEW.role <> 'super_admin' OR NEW.revoked_at IS NOT NULL THEN
      RAISE EXCEPTION 'platform_role_insert_must_be_an_active_super_admin_grant' USING ERRCODE = '42501';
    END IF;
    IF NEW.operation_id IS NULL THEN
      NEW.operation_id := gen_random_uuid();
    ELSIF NOT EXISTS (
      SELECT 1 FROM app_private.identity_lifecycle_operations operation
      WHERE operation.operation_id = NEW.operation_id
        AND operation.operation_type = 'super_admin_retirement'
        AND operation.successor_user_id = NEW.user_id
        AND operation.stage = 'initiated'
    ) THEN
      RAISE EXCEPTION 'platform_role_insert_operation_mismatch' USING ERRCODE = '42501';
    END IF;
  ELSIF TG_OP = 'UPDATE' AND OLD.revoked_at IS NULL AND NEW.revoked_at IS NOT NULL THEN
    IF OLD.role <> 'super_admin'
       OR (NEW.id, NEW.user_id, NEW.role, NEW.granted_at, NEW.granted_by, NEW.grant_reason)
          IS DISTINCT FROM
          (OLD.id, OLD.user_id, OLD.role, OLD.granted_at, OLD.granted_by, OLD.grant_reason) THEN
      RAISE EXCEPTION 'platform_role_revocation_cannot_change_assignment_identity' USING ERRCODE = '42501';
    END IF;
    IF NOT EXISTS (
      SELECT 1 FROM app_private.identity_lifecycle_operations operation
      WHERE operation.operation_id = NEW.operation_id
        AND operation.operation_type = 'super_admin_retirement'
        AND operation.target_user_id = OLD.user_id
        AND operation.target_role_assignment_id = OLD.id
        AND operation.reason = NEW.revoke_reason
        AND operation.stage = 'initiated'
    ) THEN
      RAISE EXCEPTION 'super_admin_retirement_requires_successor_operation' USING ERRCODE = '42501';
    END IF;
    IF NEW.revoked_by IS DISTINCT FROM app_private.current_actor_id()
       OR NULLIF(btrim(NEW.revoke_reason), '') IS NULL THEN
      RAISE EXCEPTION 'platform_role_revocation_metadata_must_match_authorized_operation' USING ERRCODE = '42501';
    END IF;
  ELSE
    RAISE EXCEPTION 'platform_role_assignments_are_append_only' USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION app_private.prevent_unapproved_platform_role_delete()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, app_private
AS $$
DECLARE op_id uuid;
BEGIN
  BEGIN
    op_id := NULLIF(current_setting('saha.identity_lifecycle_operation_id', true), '')::uuid;
  EXCEPTION WHEN invalid_text_representation THEN
    op_id := NULL;
  END;
  IF op_id IS NULL OR OLD.role <> 'super_admin' OR OLD.revoked_at IS NULL
     OR OLD.operation_id IS DISTINCT FROM op_id OR NOT EXISTS (
    SELECT 1 FROM app_private.identity_lifecycle_operations operation
    WHERE operation.operation_id = op_id
      AND operation.operation_type = 'super_admin_retirement'
      AND operation.target_user_id = OLD.user_id
      AND operation.target_role_assignment_id = OLD.id
      AND operation.stage = 'initiated'
  ) THEN
    RAISE EXCEPTION 'platform_role_delete_requires_lifecycle_operation' USING ERRCODE = '42501';
  END IF;
  RETURN OLD;
END;
$$;

CREATE OR REPLACE FUNCTION app_private.record_platform_role_history()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, app_private
AS $$
DECLARE
  op_id uuid;
  event_kind text;
  assignment_id uuid;
  subject_id uuid;
  other_id uuid;
  event_reason text;
  approval_reference text;
  request_identifier text;
BEGIN
  IF TG_OP = 'INSERT' THEN
    op_id := NEW.operation_id;
    event_kind := 'grant';
    assignment_id := NEW.id;
    subject_id := NEW.user_id;
    event_reason := NEW.grant_reason;
  ELSIF TG_OP = 'UPDATE' THEN
    op_id := NEW.operation_id;
    event_kind := 'revoke';
    assignment_id := NEW.id;
    subject_id := NEW.user_id;
    event_reason := NEW.revoke_reason;
  ELSE
    BEGIN
      op_id := NULLIF(current_setting('saha.identity_lifecycle_operation_id', true), '')::uuid;
    EXCEPTION WHEN invalid_text_representation THEN
      op_id := NULL;
    END;
    IF op_id IS NULL THEN
      RAISE EXCEPTION 'role_retirement_history_requires_operation_id';
    END IF;
    SELECT operation.successor_user_id, operation.reason, operation.approval_ref
      INTO other_id, event_reason, approval_reference
    FROM app_private.identity_lifecycle_operations operation
    WHERE operation.operation_id = op_id
      AND operation.target_user_id = OLD.user_id
      AND operation.target_role_assignment_id = OLD.id
      AND operation.stage = 'initiated';
    IF NOT FOUND THEN RAISE EXCEPTION 'role_retirement_operation_not_found'; END IF;
    event_kind := 'retirement';
    assignment_id := OLD.id;
    subject_id := OLD.user_id;
  END IF;

  request_identifier := NULLIF(current_setting('request.headers', true), '')::jsonb ->> 'x-request-id';
  INSERT INTO app_private.platform_role_history(
    operation_id, event_type, role_assignment_id, subject_user_id, counterparty_user_id,
    actor_user_id, actor_role, database_session_role, reason,
    approval_ref, request_id
  ) VALUES (
    op_id, event_kind, assignment_id, subject_id, other_id,
    app_private.current_actor_id(), app_private.current_actor_role(), session_user,
    COALESCE(NULLIF(btrim(event_reason), ''), 'identity lifecycle operation'),
    approval_reference, request_identifier
  ) ON CONFLICT ON CONSTRAINT platform_role_history_operation_event_assignment DO NOTHING;
  IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION app_private.reject_history_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog
AS $$
BEGIN
  RAISE EXCEPTION 'identity_history_is_append_only' USING ERRCODE = '42501';
END;
$$;

CREATE OR REPLACE FUNCTION app_private.validate_identity_operation_transition()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog
AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'identity_lifecycle_operations_are_retained' USING ERRCODE = '42501';
  END IF;
  IF (NEW.operation_id, NEW.operation_type, NEW.target_user_id, NEW.target_role_assignment_id, NEW.successor_user_id,
      NEW.reason, NEW.approval_ref, NEW.created_at)
     IS DISTINCT FROM
     (OLD.operation_id, OLD.operation_type, OLD.target_user_id, OLD.target_role_assignment_id, OLD.successor_user_id,
      OLD.reason, OLD.approval_ref, OLD.created_at) THEN
    RAISE EXCEPTION 'identity_lifecycle_operation_identity_is_immutable' USING ERRCODE = '42501';
  END IF;
  IF NOT (
    (OLD.stage = 'initiated' AND NEW.stage = 'auth_delete_pending') OR
    (OLD.stage = 'auth_delete_pending' AND NEW.stage IN ('auth_delete_failed', 'auth_deleted')) OR
    (OLD.stage = 'auth_delete_failed' AND NEW.stage IN ('auth_delete_pending', 'auth_deleted')) OR
    (OLD.stage = 'auth_deleted' AND NEW.stage = 'completed')
  ) THEN
    RAISE EXCEPTION 'invalid_identity_lifecycle_stage_transition' USING ERRCODE = '42501';
  END IF;
  NEW.updated_at := statement_timestamp();
  IF NEW.stage = 'completed' THEN NEW.completed_at := statement_timestamp(); END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION app_private.identity_has_auth_user_dependencies(p_user_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $$
DECLARE dependency record; has_row boolean;
BEGIN
  FOR dependency IN
    SELECT child_namespace.nspname AS schema_name,
           child_relation.relname AS table_name,
           child_attribute.attname AS column_name
    FROM pg_constraint foreign_key
    JOIN pg_class child_relation ON child_relation.oid = foreign_key.conrelid
    JOIN pg_namespace child_namespace ON child_namespace.oid = child_relation.relnamespace
    CROSS JOIN LATERAL unnest(foreign_key.conkey) WITH ORDINALITY AS child_key(attnum, key_order)
    CROSS JOIN LATERAL unnest(foreign_key.confkey) WITH ORDINALITY AS parent_key(attnum, key_order)
    JOIN pg_attribute child_attribute
      ON child_attribute.attrelid = child_relation.oid
     AND child_attribute.attnum = child_key.attnum
    JOIN pg_attribute parent_attribute
      ON parent_attribute.attrelid = foreign_key.confrelid
     AND parent_attribute.attnum = parent_key.attnum
    WHERE foreign_key.contype = 'f'
      AND foreign_key.confrelid = 'auth.users'::regclass
      AND child_key.key_order = parent_key.key_order
      AND parent_attribute.attname = 'id'
      AND child_relation.oid <> 'auth.users'::regclass
  LOOP
    EXECUTE format(
      'SELECT EXISTS (SELECT 1 FROM %I.%I WHERE %I = $1)',
      dependency.schema_name, dependency.table_name, dependency.column_name
    ) INTO has_row USING p_user_id;
    IF has_row THEN RETURN true; END IF;
  END LOOP;
  RETURN false;
END;
$$;

CREATE OR REPLACE FUNCTION app_private.identity_has_restricting_auth_user_dependencies(p_user_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $$
DECLARE dependency record; has_row boolean;
BEGIN
  FOR dependency IN
    SELECT child_namespace.nspname AS schema_name,
           child_relation.relname AS table_name,
           child_attribute.attname AS column_name
    FROM pg_constraint foreign_key
    JOIN pg_class child_relation ON child_relation.oid = foreign_key.conrelid
    JOIN pg_namespace child_namespace ON child_namespace.oid = child_relation.relnamespace
    CROSS JOIN LATERAL unnest(foreign_key.conkey) WITH ORDINALITY AS child_key(attnum, key_order)
    CROSS JOIN LATERAL unnest(foreign_key.confkey) WITH ORDINALITY AS parent_key(attnum, key_order)
    JOIN pg_attribute child_attribute
      ON child_attribute.attrelid = child_relation.oid
     AND child_attribute.attnum = child_key.attnum
    JOIN pg_attribute parent_attribute
      ON parent_attribute.attrelid = foreign_key.confrelid
     AND parent_attribute.attnum = parent_key.attnum
    WHERE foreign_key.contype = 'f'
      AND foreign_key.confrelid = 'auth.users'::regclass
      AND foreign_key.confdeltype IN ('a', 'r')
      AND child_key.key_order = parent_key.key_order
      AND parent_attribute.attname = 'id'
      AND child_relation.oid NOT IN (
        'auth.users'::regclass, 'public.platform_roles'::regclass, 'public.venue_memberships'::regclass
      )
  LOOP
    EXECUTE format(
      'SELECT EXISTS (SELECT 1 FROM %I.%I WHERE %I = $1)',
      dependency.schema_name, dependency.table_name, dependency.column_name
    ) INTO has_row USING p_user_id;
    IF has_row THEN RETURN true; END IF;
  END LOOP;
  RETURN false;
END;
$$;

CREATE TRIGGER platform_roles_lifecycle_guard
BEFORE INSERT OR UPDATE ON public.platform_roles
FOR EACH ROW EXECUTE FUNCTION app_private.guard_platform_role_assignment();
CREATE TRIGGER platform_roles_no_direct_delete
BEFORE DELETE ON public.platform_roles
FOR EACH ROW EXECUTE FUNCTION app_private.prevent_unapproved_platform_role_delete();
CREATE TRIGGER platform_roles_lifecycle_history
AFTER INSERT OR UPDATE OR DELETE ON public.platform_roles
FOR EACH ROW EXECUTE FUNCTION app_private.record_platform_role_history();
CREATE TRIGGER platform_role_history_no_update_delete
BEFORE UPDATE OR DELETE ON app_private.platform_role_history
FOR EACH ROW EXECUTE FUNCTION app_private.reject_history_mutation();
CREATE TRIGGER lifecycle_operations_validate_transition
BEFORE UPDATE OR DELETE ON app_private.identity_lifecycle_operations
FOR EACH ROW EXECUTE FUNCTION app_private.validate_identity_operation_transition();
CREATE TRIGGER recovery_attempt_history_no_update_delete
BEFORE UPDATE OR DELETE ON app_private.super_admin_recovery_attempt_history
FOR EACH ROW EXECUTE FUNCTION app_private.reject_history_mutation();

CREATE OR REPLACE FUNCTION app_private.prepare_super_admin_identity_retirement(
  p_operation_id uuid,
  p_target_user_id uuid,
  p_successor_user_id uuid,
  p_reason text,
  p_approval_ref text
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, app_private
AS $$
DECLARE
  existing_operation app_private.identity_lifecycle_operations%ROWTYPE;
  active_admin_count integer;
  approved_factor uuid;
  target_role_assignment_id uuid;
  request_identifier text;
  active_session_count integer;
BEGIN
  IF p_operation_id IS NULL OR p_target_user_id IS NULL OR p_successor_user_id IS NULL
     OR p_target_user_id = p_successor_user_id
     OR NULLIF(btrim(p_reason), '') IS NULL
     OR NULLIF(btrim(p_approval_ref), '') IS NULL THEN
    RAISE EXCEPTION 'valid_operation_target_successor_reason_and_approval_reference_required'
      USING ERRCODE = '22023';
  END IF;
  IF length(p_reason) > 500 OR length(p_approval_ref) > 200 THEN
    RAISE EXCEPTION 'lifecycle_metadata_too_long' USING ERRCODE = '22023';
  END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended('saha.super_admin.identity_lifecycle', 0));
  SELECT * INTO existing_operation
  FROM app_private.identity_lifecycle_operations
  WHERE operation_id = p_operation_id
  FOR UPDATE;
  IF FOUND THEN
    IF existing_operation.operation_type <> 'super_admin_retirement'
       OR existing_operation.target_user_id <> p_target_user_id
       OR existing_operation.successor_user_id <> p_successor_user_id
       OR existing_operation.reason <> p_reason
       OR existing_operation.approval_ref <> p_approval_ref THEN
      RAISE EXCEPTION 'operation_id_reused_with_different_identity_or_evidence' USING ERRCODE = '22023';
    END IF;
    IF existing_operation.stage = 'auth_delete_failed' THEN
      IF NOT EXISTS (SELECT 1 FROM auth.users WHERE id = p_target_user_id) THEN
        RETURN 'auth_delete_failed';
      END IF;
      UPDATE app_private.identity_lifecycle_operations
      SET stage = 'auth_delete_pending', failure_code = NULL
      WHERE operation_id = p_operation_id;
      RETURN 'auth_delete_pending';
    END IF;
    RETURN existing_operation.stage;
  END IF;

  SELECT role_row.id INTO target_role_assignment_id
  FROM public.platform_roles role_row
  WHERE role_row.user_id = p_target_user_id AND role_row.role = 'super_admin' AND role_row.revoked_at IS NULL
  FOR UPDATE;
  SELECT count(*) INTO active_admin_count
  FROM public.platform_roles
  WHERE role = 'super_admin' AND revoked_at IS NULL;
  IF target_role_assignment_id IS NULL OR active_admin_count <> 1 THEN
    RAISE EXCEPTION 'target_must_be_the_single_active_super_admin' USING ERRCODE = '42501';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM auth.users WHERE id = p_target_user_id)
     OR NOT EXISTS (SELECT 1 FROM auth.users WHERE id = p_successor_user_id) THEN
    RAISE EXCEPTION 'target_and_successor_auth_identities_must_exist' USING ERRCODE = '23503';
  END IF;
  IF EXISTS (SELECT 1 FROM public.platform_roles WHERE user_id = p_successor_user_id AND revoked_at IS NULL) THEN
    RAISE EXCEPTION 'successor_already_has_an_active_platform_role' USING ERRCODE = '23505';
  END IF;
  IF EXISTS (SELECT 1 FROM public.venue_memberships WHERE user_id = p_target_user_id) THEN
    RAISE EXCEPTION 'target_has_venue_membership_dependencies_requiring_separate_review' USING ERRCODE = '55000';
  END IF;
  IF app_private.identity_has_restricting_auth_user_dependencies(p_target_user_id) THEN
    RAISE EXCEPTION 'target_has_other_restricting_auth_foreign_key_dependencies' USING ERRCODE = '55000';
  END IF;

  SELECT approved.factor_id INTO approved_factor
  FROM app_private.super_admin_approved_factors approved
  JOIN auth.mfa_factors factor
    ON factor.id = approved.factor_id
   AND factor.user_id = approved.user_id
   AND factor.factor_type = 'totp'::auth.factor_type
   AND factor.status = 'verified'::auth.factor_status
  JOIN auth.sessions session
    ON session.user_id = approved.user_id
   AND session.factor_id = approved.factor_id
  JOIN app_private.session_activity activity
    ON activity.session_id = session.id
   AND activity.user_id = session.user_id
   AND activity.revoked_at IS NULL
   AND activity.issued_at = session.created_at
   AND activity.issued_at <= statement_timestamp()
   AND activity.issued_at > statement_timestamp() - interval '12 hours'
   AND activity.last_seen_at <= statement_timestamp()
   AND activity.last_seen_at > statement_timestamp() - interval '15 minutes'
   AND activity.role = CASE
     WHEN EXISTS (
       SELECT 1 FROM public.venue_memberships membership
       WHERE membership.user_id = session.user_id
         AND membership.role = 'venue_admin'
         AND membership.revoked_at IS NULL
     ) THEN 'venue_admin'
     ELSE 'customer'
   END
  WHERE approved.user_id = p_successor_user_id
    AND approved.revoked_at IS NULL
    AND session.created_at <= statement_timestamp()
    AND session.created_at > statement_timestamp() - interval '12 hours'
  ORDER BY session.created_at DESC
  LIMIT 1;
  IF approved_factor IS NULL THEN
    RAISE EXCEPTION 'successor_requires_recent_active_saha_session_and_approved_verified_totp'
      USING ERRCODE = '42501';
  END IF;

  INSERT INTO app_private.identity_lifecycle_operations(
    operation_id, operation_type, target_user_id, target_role_assignment_id, successor_user_id,
    stage, reason, approval_ref
  ) VALUES (
    p_operation_id, 'super_admin_retirement', p_target_user_id, target_role_assignment_id, p_successor_user_id,
    'initiated', p_reason, p_approval_ref
  );

  UPDATE public.platform_roles
  SET revoked_at = statement_timestamp(),
      revoked_by = app_private.current_actor_id(),
      revoke_reason = p_reason,
      operation_id = p_operation_id
  WHERE id = target_role_assignment_id
    AND user_id = p_target_user_id AND role = 'super_admin' AND revoked_at IS NULL;
  IF NOT FOUND THEN RAISE EXCEPTION 'target_role_changed_during_retirement'; END IF;

  INSERT INTO app_private.platform_role_history(
    operation_id, event_type, role_assignment_id, subject_user_id, counterparty_user_id,
    actor_user_id, actor_role, database_session_role, reason, approval_ref
  ) VALUES (
    p_operation_id, 'handover', target_role_assignment_id, p_target_user_id, p_successor_user_id,
    app_private.current_actor_id(), app_private.current_actor_role(), session_user,
    p_reason, p_approval_ref
  );

  PERFORM set_config('saha.identity_lifecycle_operation_id', p_operation_id::text, true);
  DELETE FROM public.platform_roles
  WHERE id = target_role_assignment_id
    AND user_id = p_target_user_id
    AND role = 'super_admin'
    AND revoked_at IS NOT NULL
    AND operation_id = p_operation_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'target_role_assignment_delete_not_authorized'; END IF;
  PERFORM set_config('saha.identity_lifecycle_operation_id', '', true);
  request_identifier := NULLIF(current_setting('request.headers', true), '')::jsonb ->> 'x-request-id';

  INSERT INTO public.audit_events(
    actor_user_id, actor_role, action, entity_type, entity_id, request_id,
    operation_id, reason, evidence_refs, before_state, after_state
  ) VALUES (
    app_private.current_actor_id(), app_private.current_actor_role(),
    'super_admin.role_handover', 'super_admin_identity', p_target_user_id::text,
    request_identifier, p_operation_id::text, p_reason, jsonb_build_array(p_approval_ref),
    jsonb_build_object('active_super_admin_user_id', p_target_user_id),
    jsonb_build_object('active_super_admin_user_id', p_successor_user_id)
  );
  INSERT INTO public.audit_events(
    actor_user_id, actor_role, action, entity_type, entity_id, request_id,
    operation_id, reason, evidence_refs, before_state, after_state
  ) VALUES (
    app_private.current_actor_id(), app_private.current_actor_role(),
    'super_admin.role_retired', 'super_admin_identity', p_target_user_id::text,
    request_identifier, p_operation_id::text, p_reason, jsonb_build_array(p_approval_ref),
    jsonb_build_object('assignment', 'revoked'),
    jsonb_build_object('assignment', 'removed_from_current_role_table')
  );

  INSERT INTO public.platform_roles(
    user_id, role, grant_reason, granted_by, operation_id
  ) VALUES (
    p_successor_user_id, 'super_admin', p_reason,
    app_private.current_actor_id(), p_operation_id
  );

  UPDATE app_private.super_admin_approved_factors
  SET revoked_at = statement_timestamp(),
      revoked_by = session_user,
      revoke_reason = p_reason
  WHERE user_id = p_target_user_id AND revoked_at IS NULL;

  INSERT INTO public.audit_events(
    actor_user_id, actor_role, action, entity_type, entity_id, request_id,
    operation_id, reason, evidence_refs, before_state, after_state
  ) VALUES (
    app_private.current_actor_id(), app_private.current_actor_role(),
    'super_admin.factor_approvals_revoked', 'super_admin_identity', p_target_user_id::text,
    request_identifier, p_operation_id::text, p_reason, jsonb_build_array(p_approval_ref),
    jsonb_build_object('active_approved_factor_count', 1),
    jsonb_build_object('active_approved_factor_count', 0)
  );

  SELECT count(*) INTO active_session_count
  FROM app_private.session_activity
  WHERE user_id = p_target_user_id AND revoked_at IS NULL;
  UPDATE app_private.session_activity
  SET revoked_at = COALESCE(revoked_at, statement_timestamp())
  WHERE user_id = p_target_user_id;
  INSERT INTO public.audit_events(
    actor_user_id, actor_role, action, entity_type, entity_id, request_id,
    operation_id, reason, evidence_refs, before_state, after_state
  ) VALUES (
    app_private.current_actor_id(), app_private.current_actor_role(),
    'super_admin.application_sessions_revoked', 'super_admin_identity', p_target_user_id::text,
    request_identifier, p_operation_id::text, p_reason, jsonb_build_array(p_approval_ref),
    jsonb_build_object('active_session_count', active_session_count),
    jsonb_build_object('active_session_count', 0)
  );

  INSERT INTO app_private.super_admin_recovery_attempt_history(
    operation_id, source_attempt_id, subject_user_id, attempted_at, succeeded
  )
  SELECT p_operation_id, attempt.id, attempt.user_id, attempt.attempted_at, attempt.succeeded
  FROM app_private.super_admin_recovery_attempts attempt
  WHERE attempt.user_id = p_target_user_id
  ON CONFLICT (operation_id, source_attempt_id) DO NOTHING;

  UPDATE app_private.identity_lifecycle_operations
  SET stage = 'auth_delete_pending'
  WHERE operation_id = p_operation_id;
  RETURN 'auth_delete_pending';
END;
$$;

CREATE OR REPLACE FUNCTION app_private.record_identity_retirement_failure(
  p_operation_id uuid,
  p_failure_code text
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, app_private
AS $$
DECLARE next_stage text;
BEGIN
  IF p_failure_code NOT IN (
    'admin_api_unavailable', 'auth_delete_rejected', 'dependency_conflict', 'operator_interrupted', 'other'
  ) THEN
    RAISE EXCEPTION 'unsupported_sanitized_failure_code' USING ERRCODE = '22023';
  END IF;
  UPDATE app_private.identity_lifecycle_operations
  SET stage = 'auth_delete_failed', failure_code = p_failure_code
  WHERE operation_id = p_operation_id AND stage = 'auth_delete_pending'
  RETURNING stage INTO next_stage;
  IF next_stage IS NULL THEN
    SELECT stage INTO next_stage FROM app_private.identity_lifecycle_operations
    WHERE operation_id = p_operation_id;
  END IF;
  IF next_stage IS NULL THEN RAISE EXCEPTION 'identity_lifecycle_operation_not_found'; END IF;
  RETURN next_stage;
END;
$$;

CREATE OR REPLACE FUNCTION app_private.mark_identity_auth_deleted(p_operation_id uuid)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, app_private
AS $$
DECLARE target_id uuid;
BEGIN
  SELECT target_user_id INTO target_id
  FROM app_private.identity_lifecycle_operations
  WHERE operation_id = p_operation_id AND stage IN ('auth_delete_pending', 'auth_delete_failed')
  FOR UPDATE;
  IF target_id IS NULL THEN
    IF EXISTS (SELECT 1 FROM app_private.identity_lifecycle_operations WHERE operation_id = p_operation_id AND stage IN ('auth_deleted', 'completed')) THEN
      RETURN (SELECT stage FROM app_private.identity_lifecycle_operations WHERE operation_id = p_operation_id);
    END IF;
    RAISE EXCEPTION 'identity_lifecycle_operation_not_ready_for_deletion_verification';
  END IF;
  IF EXISTS (SELECT 1 FROM auth.users WHERE id = target_id)
     OR EXISTS (SELECT 1 FROM public.platform_roles WHERE user_id = target_id)
     OR EXISTS (SELECT 1 FROM public.venue_memberships WHERE user_id = target_id)
     OR EXISTS (SELECT 1 FROM auth.sessions WHERE user_id = target_id)
     OR EXISTS (SELECT 1 FROM auth.mfa_factors WHERE user_id = target_id)
     OR EXISTS (SELECT 1 FROM app_private.super_admin_recovery_codes WHERE user_id = target_id)
     OR EXISTS (SELECT 1 FROM app_private.super_admin_recovery_attempts WHERE user_id = target_id)
     OR EXISTS (SELECT 1 FROM app_private.super_admin_factor_enrollment_grants WHERE user_id = target_id)
     OR EXISTS (SELECT 1 FROM app_private.session_activity WHERE user_id = target_id)
     OR EXISTS (SELECT 1 FROM app_private.super_admin_approved_factors WHERE user_id = target_id)
     OR app_private.identity_has_auth_user_dependencies(target_id) THEN
    RAISE EXCEPTION 'auth_deletion_or_identity_dependency_verification_failed';
  END IF;
  UPDATE app_private.identity_lifecycle_operations
  SET stage = 'auth_deleted', failure_code = NULL
  WHERE operation_id = p_operation_id;
  RETURN 'auth_deleted';
END;
$$;

CREATE OR REPLACE FUNCTION app_private.complete_identity_retirement(p_operation_id uuid)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, app_private
AS $$
DECLARE next_stage text;
BEGIN
  UPDATE app_private.identity_lifecycle_operations
  SET stage = 'completed'
  WHERE operation_id = p_operation_id AND stage = 'auth_deleted'
  RETURNING stage INTO next_stage;
  IF next_stage IS NULL THEN
    SELECT stage INTO next_stage FROM app_private.identity_lifecycle_operations
    WHERE operation_id = p_operation_id;
  END IF;
  IF next_stage IS NULL THEN RAISE EXCEPTION 'identity_lifecycle_operation_not_found'; END IF;
  RETURN next_stage;
END;
$$;

-- The operation functions are private owner-operated SQL interfaces, not API RPCs.
REVOKE ALL ON FUNCTION app_private.prepare_super_admin_identity_retirement(uuid, uuid, uuid, text, text),
  app_private.record_identity_retirement_failure(uuid, text),
  app_private.mark_identity_auth_deleted(uuid),
  app_private.complete_identity_retirement(uuid)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION app_private.guard_platform_role_assignment(),
  app_private.prevent_unapproved_platform_role_delete(),
  app_private.record_platform_role_history(),
  app_private.reject_history_mutation(),
  app_private.validate_identity_operation_transition(),
  app_private.identity_has_auth_user_dependencies(uuid),
  app_private.identity_has_restricting_auth_user_dependencies(uuid)
  FROM PUBLIC, anon, authenticated, service_role;

DO $$
DECLARE api_role text; object_name text; privilege_name text;
BEGIN
  FOREACH api_role IN ARRAY ARRAY['anon', 'authenticated', 'service_role'] LOOP
    FOREACH object_name IN ARRAY ARRAY[
      'app_private.platform_role_history',
      'app_private.identity_lifecycle_operations',
      'app_private.super_admin_recovery_attempt_history'
    ] LOOP
      FOREACH privilege_name IN ARRAY ARRAY[
        'SELECT', 'INSERT', 'UPDATE', 'DELETE', 'TRUNCATE', 'REFERENCES', 'TRIGGER'
      ] LOOP
        IF has_table_privilege(api_role, object_name, privilege_name) THEN
          RAISE EXCEPTION 'API role % has direct % privilege on %', api_role, privilege_name, object_name;
        END IF;
      END LOOP;
    END LOOP;
    IF has_sequence_privilege(api_role, 'app_private.platform_role_history_id_seq', 'USAGE')
       OR has_sequence_privilege(api_role, 'app_private.platform_role_history_id_seq', 'SELECT')
       OR has_sequence_privilege(api_role, 'app_private.platform_role_history_id_seq', 'UPDATE') THEN
      RAISE EXCEPTION 'API role % has direct lifecycle sequence privileges', api_role;
    END IF;
    IF has_function_privilege(api_role, 'app_private.prepare_super_admin_identity_retirement(uuid,uuid,uuid,text,text)', 'EXECUTE')
       OR has_function_privilege(api_role, 'app_private.record_identity_retirement_failure(uuid,text)', 'EXECUTE')
       OR has_function_privilege(api_role, 'app_private.mark_identity_auth_deleted(uuid)', 'EXECUTE')
       OR has_function_privilege(api_role, 'app_private.complete_identity_retirement(uuid)', 'EXECUTE')
       OR has_function_privilege(api_role, 'app_private.identity_has_auth_user_dependencies(uuid)', 'EXECUTE')
       OR has_function_privilege(api_role, 'app_private.identity_has_restricting_auth_user_dependencies(uuid)', 'EXECUTE') THEN
      RAISE EXCEPTION 'API role % can execute a privileged identity lifecycle operation', api_role;
    END IF;
  END LOOP;
  IF NOT has_table_privilege(current_user, 'app_private.platform_role_history', 'INSERT')
     OR NOT has_table_privilege(current_user, 'app_private.identity_lifecycle_operations', 'SELECT,INSERT,UPDATE') THEN
    RAISE EXCEPTION 'Migration executor lacks lifecycle operation table privileges';
  END IF;
END;
$$;
