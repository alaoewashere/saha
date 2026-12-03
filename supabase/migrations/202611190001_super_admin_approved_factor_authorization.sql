-- Bind Super Admin authorization to the factor recorded by Supabase Auth for
-- the current session. auth.sessions.factor_id is an undocumented Auth detail;
-- every missing or incompatible value fails closed in the helper below.

CREATE ROLE saha_factor_authorizer NOLOGIN NOBYPASSRLS NOINHERIT;

DO $$
BEGIN
  IF to_regclass('auth.sessions') IS NULL OR to_regclass('auth.mfa_factors') IS NULL
     OR NOT EXISTS (
       SELECT 1 FROM pg_attribute
       WHERE attrelid = 'auth.sessions'::regclass AND attname = 'id'
         AND atttypid = 'uuid'::regtype AND NOT attisdropped
     ) OR NOT EXISTS (
       SELECT 1 FROM pg_attribute
       WHERE attrelid = 'auth.sessions'::regclass AND attname = 'user_id'
         AND atttypid = 'uuid'::regtype AND NOT attisdropped
     ) OR NOT EXISTS (
       SELECT 1 FROM pg_attribute
       WHERE attrelid = 'auth.sessions'::regclass AND attname = 'factor_id'
         AND atttypid = 'uuid'::regtype AND NOT attisdropped
     ) OR NOT EXISTS (
       SELECT 1 FROM pg_attribute
       WHERE attrelid = 'auth.sessions'::regclass AND attname = 'created_at'
         AND atttypid = 'timestamptz'::regtype AND NOT attisdropped
     ) OR NOT EXISTS (
       SELECT 1 FROM pg_attribute
       WHERE attrelid = 'auth.mfa_factors'::regclass AND attname = 'id'
         AND atttypid = 'uuid'::regtype AND NOT attisdropped
     ) OR NOT EXISTS (
       SELECT 1 FROM pg_attribute
       WHERE attrelid = 'auth.mfa_factors'::regclass AND attname = 'user_id'
         AND atttypid = 'uuid'::regtype AND NOT attisdropped
     ) OR NOT EXISTS (
       SELECT 1 FROM pg_attribute
       WHERE attrelid = 'auth.mfa_factors'::regclass AND attname = 'factor_type'
         AND atttypid = to_regtype('auth.factor_type') AND NOT attisdropped
     ) OR NOT EXISTS (
       SELECT 1 FROM pg_attribute
       WHERE attrelid = 'auth.mfa_factors'::regclass AND attname = 'status'
         AND atttypid = to_regtype('auth.factor_status') AND NOT attisdropped
     ) THEN
    RAISE EXCEPTION 'Unsupported Supabase Auth factor/session schema; refusing authorization migration';
  END IF;
  IF NOT has_schema_privilege(current_user, 'auth', 'USAGE')
     OR NOT has_table_privilege(current_user, 'auth.sessions', 'SELECT')
     OR NOT has_table_privilege(current_user, 'auth.mfa_factors', 'SELECT')
     OR NOT has_type_privilege(current_user, 'auth.factor_type', 'USAGE')
     OR NOT has_type_privilege(current_user, 'auth.factor_status', 'USAGE') THEN
    RAISE EXCEPTION 'Migration role requires auth schema USAGE, Auth SELECT, and factor enum USAGE';
  END IF;
END;
$$;

CREATE TABLE app_private.super_admin_approved_factors (
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  factor_id uuid NOT NULL,
  approved_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  approved_by text NOT NULL CHECK (length(btrim(approved_by)) > 0),
  approval_reason text NOT NULL CHECK (length(btrim(approval_reason)) > 0),
  revoked_at timestamptz,
  revoked_by text,
  revoke_reason text,
  PRIMARY KEY (user_id, factor_id),
  CHECK (
    (revoked_at IS NULL AND revoked_by IS NULL AND revoke_reason IS NULL)
    OR
    (revoked_at IS NOT NULL AND length(btrim(revoked_by)) > 0
      AND length(btrim(revoke_reason)) > 0)
  )
);

CREATE UNIQUE INDEX super_admin_one_active_approved_factor
  ON app_private.super_admin_approved_factors (user_id)
  WHERE revoked_at IS NULL;
CREATE UNIQUE INDEX super_admin_active_factor_has_one_owner
  ON app_private.super_admin_approved_factors (factor_id)
  WHERE revoked_at IS NULL;

ALTER TABLE app_private.super_admin_approved_factors ENABLE ROW LEVEL SECURITY;
ALTER TABLE app_private.super_admin_approved_factors FORCE ROW LEVEL SECURITY;
CREATE POLICY approved_factor_authorizer_read
  ON app_private.super_admin_approved_factors
  FOR SELECT TO saha_factor_authorizer USING (true);
CREATE POLICY factor_authorizer_role_read
  ON public.platform_roles
  FOR SELECT TO saha_factor_authorizer USING (true);
DROP POLICY roles_admin_read ON public.platform_roles;
CREATE POLICY roles_admin_read
  ON public.platform_roles
  FOR SELECT TO authenticated USING (app_private.is_super_admin());
REVOKE ALL ON app_private.super_admin_approved_factors
  FROM PUBLIC, anon, authenticated, service_role;
GRANT USAGE ON SCHEMA app_private, public TO saha_factor_authorizer;
GRANT SELECT ON app_private.super_admin_approved_factors,
  public.platform_roles TO saha_factor_authorizer;
GRANT EXECUTE ON FUNCTION app_private.current_actor_id(),
  app_private.current_aal2(), app_private.current_session_is_active(text)
  TO saha_factor_authorizer;

-- postgres retains the observed read privilege on managed Auth tables. Keep
-- that access behind a boolean-only SECURITY DEFINER function: the helper role
-- gets neither direct Auth-table grants nor any table data.
CREATE OR REPLACE FUNCTION app_private.super_admin_factor_matches(
  p_user_id uuid,
  p_session_id uuid,
  p_factor_id uuid
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM auth.sessions s
    JOIN auth.mfa_factors f
      ON f.id = s.factor_id
     AND f.user_id = s.user_id
    WHERE s.id = p_session_id
      AND s.user_id = p_user_id
      AND s.factor_id = p_factor_id
      AND f.id = p_factor_id
      AND f.factor_type = 'totp'::auth.factor_type
      AND f.status = 'verified'::auth.factor_status
  )
$$;
REVOKE ALL ON FUNCTION app_private.super_admin_factor_matches(uuid, uuid, uuid)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION app_private.super_admin_factor_matches(uuid, uuid, uuid)
  TO saha_factor_authorizer;

CREATE OR REPLACE FUNCTION app_private.is_super_admin()
RETURNS boolean
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, app_private
AS $$
DECLARE
  actor uuid := app_private.current_actor_id();
  claims jsonb;
  session_id uuid;
BEGIN
  IF actor IS NULL OR NOT app_private.current_aal2() THEN RETURN false; END IF;
  claims := NULLIF(current_setting('request.jwt.claims', true), '')::jsonb;
  session_id := NULLIF(claims ->> 'session_id', '')::uuid;
  IF session_id IS NULL THEN RETURN false; END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.platform_roles r
    WHERE r.user_id = actor AND r.role = 'super_admin' AND r.revoked_at IS NULL
  ) OR NOT app_private.current_session_is_active('super_admin') THEN
    RETURN false;
  END IF;

  RETURN EXISTS (
    SELECT 1
    FROM app_private.super_admin_approved_factors approved
    WHERE approved.user_id = actor
      AND approved.revoked_at IS NULL
      AND app_private.super_admin_factor_matches(actor, session_id, approved.factor_id)
  );
EXCEPTION WHEN OTHERS THEN
  -- Auth schema drift, permission errors, malformed context, and unexpected
  -- nulls must never turn into privileged access.
  RETURN false;
END;
$$;

REVOKE ALL ON FUNCTION app_private.is_super_admin()
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION app_private.is_super_admin() TO authenticated;
-- PostgreSQL requires CREATE on the function schema for OWNER TO. Grant it
-- and SET ROLE membership only for the ownership transfer, then remove both
-- before the transaction ends.
GRANT saha_factor_authorizer TO postgres
  WITH INHERIT FALSE, SET TRUE, ADMIN FALSE;
GRANT CREATE ON SCHEMA app_private TO saha_factor_authorizer;
ALTER FUNCTION app_private.is_super_admin() OWNER TO saha_factor_authorizer;
REVOKE CREATE ON SCHEMA app_private FROM saha_factor_authorizer;
REVOKE saha_factor_authorizer FROM postgres;

DO $$
DECLARE
  api_role text;
  privilege_name text;
BEGIN
  FOREACH api_role IN ARRAY ARRAY['anon', 'authenticated', 'service_role'] LOOP
    FOREACH privilege_name IN ARRAY ARRAY['SELECT', 'INSERT', 'UPDATE', 'DELETE', 'TRUNCATE', 'REFERENCES', 'TRIGGER'] LOOP
      IF has_table_privilege(api_role, 'app_private.super_admin_approved_factors', privilege_name) THEN
        RAISE EXCEPTION 'API role % has direct % privilege on approved-factor registry', api_role, privilege_name;
      END IF;
    END LOOP;
  END LOOP;
  IF (SELECT rolcanlogin OR rolbypassrls FROM pg_roles WHERE rolname = 'saha_factor_authorizer')
     OR pg_has_role('authenticated', 'saha_factor_authorizer', 'MEMBER')
     OR pg_has_role('anon', 'saha_factor_authorizer', 'MEMBER')
     OR pg_has_role('service_role', 'saha_factor_authorizer', 'MEMBER') THEN
    RAISE EXCEPTION 'factor authorization definer role has unsafe login or membership';
  END IF;
  IF has_function_privilege('anon', 'app_private.is_super_admin()', 'EXECUTE')
     OR has_function_privilege('service_role', 'app_private.is_super_admin()', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'app_private.is_super_admin()', 'EXECUTE') THEN
    RAISE EXCEPTION 'approved-factor authorization helper grants are unsafe';
  END IF;
  IF has_table_privilege('saha_factor_authorizer', 'auth.sessions', 'SELECT')
     OR has_table_privilege('saha_factor_authorizer', 'auth.mfa_factors', 'SELECT')
     OR has_schema_privilege('saha_factor_authorizer', 'app_private', 'CREATE') THEN
    RAISE EXCEPTION 'factor authorizer retained direct managed-Auth or schema-creation privileges';
  END IF;
  IF pg_has_role('postgres', 'saha_factor_authorizer', 'SET') THEN
    RAISE EXCEPTION 'migration role retained SET ROLE access to factor authorizer';
  END IF;
  IF has_function_privilege('authenticated', 'app_private.super_admin_factor_matches(uuid,uuid,uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'app_private.super_admin_factor_matches(uuid,uuid,uuid)', 'EXECUTE')
     OR has_function_privilege('service_role', 'app_private.super_admin_factor_matches(uuid,uuid,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'API role can directly execute the managed Auth factor lookup';
  END IF;
  IF NOT has_function_privilege('saha_factor_authorizer', 'app_private.super_admin_factor_matches(uuid,uuid,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'factor authorizer cannot execute the managed Auth factor lookup';
  END IF;
END;
$$;
