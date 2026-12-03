-- Founder-approved replacement for Super Admin TOTP authorization.
-- Supabase Auth still authenticates email/password. These code sessions are a
-- separate application authorization signal and never claim AAL2.

DO $$
BEGIN
  IF to_regprocedure('extensions.crypt(text,text)') IS NULL
     OR to_regprocedure('extensions.gen_salt(text,integer)') IS NULL THEN
    RAISE EXCEPTION 'pgcrypto must be installed in extensions before access-code migration';
  END IF;
  IF to_regclass('app_private.session_activity') IS NULL
     OR to_regclass('app_private.identity_lifecycle_operations') IS NULL
     OR NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'saha_factor_authorizer') THEN
    RAISE EXCEPTION 'SAHA session and authorization prerequisites are missing';
  END IF;
END;
$$;

CREATE TABLE app_private.super_admin_access_code_sets (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  generation integer NOT NULL CHECK (generation > 0),
  verifier_one text NOT NULL CHECK (verifier_one LIKE '$2%'),
  verifier_two text NOT NULL CHECK (verifier_two LIKE '$2%'),
  verifier_three text NOT NULL CHECK (verifier_three LIKE '$2%'),
  created_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  revoked_at timestamptz,
  revoke_reason text,
  UNIQUE (user_id, generation),
  CHECK ((revoked_at IS NULL) = (revoke_reason IS NULL))
);
CREATE UNIQUE INDEX super_admin_one_active_access_code_set
  ON app_private.super_admin_access_code_sets(user_id) WHERE revoked_at IS NULL;

CREATE TABLE app_private.super_admin_access_code_sessions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  auth_session_id uuid NOT NULL,
  purpose text NOT NULL CHECK (purpose IN ('admin', 'successor_preparation')),
  verified_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  expires_at timestamptz NOT NULL,
  revoked_at timestamptz,
  revoke_reason text,
  CHECK (expires_at > verified_at),
  CHECK ((revoked_at IS NULL) = (revoke_reason IS NULL))
);
CREATE INDEX super_admin_code_sessions_lookup
  ON app_private.super_admin_access_code_sessions(user_id, auth_session_id, expires_at DESC);

CREATE TABLE app_private.super_admin_access_code_attempts (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  window_started_at timestamptz NOT NULL,
  failed_attempts integer NOT NULL CHECK (failed_attempts >= 0),
  locked_until timestamptz
);

ALTER TABLE app_private.super_admin_access_code_sets ENABLE ROW LEVEL SECURITY;
ALTER TABLE app_private.super_admin_access_code_sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE app_private.super_admin_access_code_attempts ENABLE ROW LEVEL SECURITY;
CREATE POLICY access_code_authorizer_session_read
  ON app_private.super_admin_access_code_sessions
  FOR SELECT TO saha_factor_authorizer USING (true);
REVOKE ALL ON app_private.super_admin_access_code_sets,
  app_private.super_admin_access_code_sessions,
  app_private.super_admin_access_code_attempts
  FROM PUBLIC, anon, authenticated, service_role, saha_factor_authorizer;
GRANT SELECT ON app_private.super_admin_access_code_sessions TO saha_factor_authorizer;
GRANT USAGE ON SCHEMA app_private TO saha_factor_authorizer;
GRANT EXECUTE ON FUNCTION app_private.current_actor_id(),
  app_private.current_session_is_active(text) TO saha_factor_authorizer;

-- Replace the helper-owned predicate under its existing least-privilege owner.
GRANT saha_factor_authorizer TO postgres
  WITH INHERIT FALSE, SET TRUE, ADMIN FALSE;
GRANT CREATE ON SCHEMA app_private TO saha_factor_authorizer;
SET ROLE saha_factor_authorizer;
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
  auth_session uuid;
BEGIN
  IF actor IS NULL OR NOT app_private.current_session_is_active('super_admin') THEN
    RETURN false;
  END IF;
  claims := NULLIF(current_setting('request.jwt.claims', true), '')::jsonb;
  auth_session := NULLIF(claims ->> 'session_id', '')::uuid;
  IF auth_session IS NULL THEN RETURN false; END IF;
  RETURN EXISTS (
    SELECT 1 FROM public.platform_roles role_row
    WHERE role_row.user_id = actor
      AND role_row.role = 'super_admin'
      AND role_row.revoked_at IS NULL
  ) AND EXISTS (
    SELECT 1 FROM app_private.super_admin_access_code_sessions code_session
    WHERE code_session.user_id = actor
      AND code_session.auth_session_id = auth_session
      AND code_session.purpose = 'admin'
      AND code_session.revoked_at IS NULL
      AND code_session.verified_at <= statement_timestamp()
      AND code_session.expires_at > statement_timestamp()
  );
EXCEPTION WHEN OTHERS THEN
  RETURN false;
END;
$$;
RESET ROLE;
REVOKE CREATE ON SCHEMA app_private FROM saha_factor_authorizer;
REVOKE saha_factor_authorizer FROM postgres;
REVOKE ALL ON FUNCTION app_private.is_super_admin() FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION app_private.is_super_admin() TO authenticated;

CREATE OR REPLACE FUNCTION public.bootstrap_super_admin_access_codes(p_codes text[])
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, app_private, public, extensions
AS $$
DECLARE
  actor uuid := app_private.current_actor_id();
  claims jsonb;
  auth_session uuid;
  auth_time bigint;
  code text;
  generation_number integer;
BEGIN
  IF auth.role() <> 'authenticated' OR actor IS NULL OR p_codes IS NULL
     OR cardinality(p_codes) <> 3 OR p_codes[1] = p_codes[2]
     OR p_codes[1] = p_codes[3] OR p_codes[2] = p_codes[3]
     OR array_position(p_codes, NULL) IS NOT NULL
     OR EXISTS (SELECT 1 FROM unnest(p_codes) AS supplied(code) WHERE supplied.code !~ '^[A-Za-z0-9_-]{43}$') THEN
    RETURN false;
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended('saha.super_admin.identity_lifecycle', 0));
  claims := NULLIF(current_setting('request.jwt.claims', true), '')::jsonb;
  auth_session := NULLIF(claims ->> 'session_id', '')::uuid;
  auth_time := NULLIF(claims ->> 'auth_time', '')::bigint;
  IF auth_session IS NULL OR auth_time IS NULL
     OR to_timestamp(auth_time) < statement_timestamp() - interval '5 minutes'
     OR to_timestamp(auth_time) > statement_timestamp() + interval '30 seconds'
     OR NOT app_private.current_session_is_active('super_admin')
     OR (SELECT count(*) FROM public.platform_roles WHERE role='super_admin' AND revoked_at IS NULL) <> 1
     OR NOT EXISTS (SELECT 1 FROM public.platform_roles WHERE user_id=actor AND role='super_admin' AND revoked_at IS NULL)
     OR EXISTS (SELECT 1 FROM app_private.super_admin_access_code_sets WHERE user_id=actor AND revoked_at IS NULL) THEN
    RETURN false;
  END IF;
  FOREACH code IN ARRAY p_codes LOOP
    IF length(code) <> 43 THEN RETURN false; END IF;
  END LOOP;
  SELECT COALESCE(max(generation),0)+1 INTO generation_number
  FROM app_private.super_admin_access_code_sets WHERE user_id=actor;
  INSERT INTO app_private.super_admin_access_code_sets(
    user_id, generation, verifier_one, verifier_two, verifier_three, created_by
  ) VALUES (
    actor, generation_number,
    extensions.crypt(p_codes[1], extensions.gen_salt('bf', 12)),
    extensions.crypt(p_codes[2], extensions.gen_salt('bf', 12)),
    extensions.crypt(p_codes[3], extensions.gen_salt('bf', 12)), actor
  );
  INSERT INTO public.audit_events(actor_user_id, actor_role, action, entity_type, entity_id,
    operation_id, reason, before_state, after_state)
  VALUES (actor, 'super_admin', 'super_admin.access_codes_initialized', 'super_admin_access_codes',
    actor::text, gen_random_uuid()::text, 'Initial three-code authorization initialized',
    jsonb_build_object('active_generation', generation_number-1), jsonb_build_object('active_generation', generation_number));
  RETURN true;
EXCEPTION WHEN OTHERS THEN
  RETURN false;
END;
$$;

CREATE OR REPLACE FUNCTION public.verify_super_admin_access_code(p_code text)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, app_private, public, extensions
AS $$
DECLARE
  actor uuid := app_private.current_actor_id();
  claims jsonb;
  auth_session uuid;
  attempt app_private.super_admin_access_code_attempts%ROWTYPE;
  matched boolean := false;
  active_admin uuid;
  admin_actor boolean;
  session_purpose text;
BEGIN
  IF auth.role() <> 'authenticated' OR actor IS NULL THEN RETURN false; END IF;
  claims := NULLIF(current_setting('request.jwt.claims', true), '')::jsonb;
  auth_session := NULLIF(claims ->> 'session_id', '')::uuid;
  SELECT user_id INTO active_admin FROM public.platform_roles
  WHERE role='super_admin' AND revoked_at IS NULL LIMIT 1;
  admin_actor := EXISTS (SELECT 1 FROM public.platform_roles
    WHERE user_id=actor AND role='super_admin' AND revoked_at IS NULL);
  IF auth_session IS NULL OR p_code IS NULL OR p_code !~ '^[A-Za-z0-9_-]{43}$'
     OR NOT EXISTS (SELECT 1 FROM auth.sessions s WHERE s.id=auth_session AND s.user_id=actor)
     OR (SELECT count(*) FROM public.platform_roles WHERE role='super_admin' AND revoked_at IS NULL) <> 1 THEN
    RETURN false;
  END IF;
  IF admin_actor THEN
    IF NOT app_private.current_session_is_active('super_admin') THEN RETURN false; END IF;
    session_purpose := 'admin';
  ELSE
    IF EXISTS (SELECT 1 FROM public.platform_roles WHERE user_id=actor AND revoked_at IS NULL)
       OR NOT (app_private.current_session_is_active('customer') OR app_private.current_session_is_active('venue_admin')) THEN
      RETURN false;
    END IF;
    session_purpose := 'successor_preparation';
  END IF;
  -- Serialize verification with code rotation, logout, bootstrap and handover.
  -- Without this, a correct old code could insert a live authorization row
  -- after a concurrent rotation had already revoked all existing sessions.
  PERFORM pg_advisory_xact_lock(hashtextextended('saha.super_admin.identity_lifecycle', 0));
  PERFORM pg_advisory_xact_lock(hashtextextended('saha.super_admin.code:' || actor::text, 0));
  SELECT * INTO attempt FROM app_private.super_admin_access_code_attempts WHERE user_id=actor FOR UPDATE;
  IF FOUND AND attempt.locked_until > statement_timestamp() THEN RETURN false; END IF;

  SELECT (
    extensions.crypt(p_code, code_set.verifier_one) = code_set.verifier_one OR
    extensions.crypt(p_code, code_set.verifier_two) = code_set.verifier_two OR
    extensions.crypt(p_code, code_set.verifier_three) = code_set.verifier_three
  ) AND (admin_actor OR code_set.created_by = active_admin) INTO matched
  FROM app_private.super_admin_access_code_sets code_set
  WHERE code_set.user_id=actor AND code_set.revoked_at IS NULL;

  IF COALESCE(matched, false) IS NOT TRUE THEN
    INSERT INTO app_private.super_admin_access_code_attempts(user_id, window_started_at, failed_attempts, locked_until)
    VALUES (actor, statement_timestamp(), 1, NULL)
    ON CONFLICT (user_id) DO UPDATE SET
      failed_attempts = CASE
        WHEN app_private.super_admin_access_code_attempts.window_started_at <= statement_timestamp() - interval '15 minutes'
          THEN 1 ELSE app_private.super_admin_access_code_attempts.failed_attempts + 1 END,
      window_started_at = CASE
        WHEN app_private.super_admin_access_code_attempts.window_started_at <= statement_timestamp() - interval '15 minutes'
          THEN statement_timestamp() ELSE app_private.super_admin_access_code_attempts.window_started_at END,
      locked_until = CASE
        WHEN app_private.super_admin_access_code_attempts.window_started_at <= statement_timestamp() - interval '15 minutes'
          THEN NULL
        WHEN app_private.super_admin_access_code_attempts.failed_attempts + 1 >= 5
          THEN statement_timestamp() + interval '15 minutes'
        ELSE app_private.super_admin_access_code_attempts.locked_until END;
    INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,before_state,after_state)
    VALUES (actor,app_private.current_actor_role(),
      CASE WHEN admin_actor THEN 'super_admin.access_code_rejected' ELSE 'super_admin.successor_code_rejected' END,
      'super_admin_access_session',auth_session::text,gen_random_uuid()::text,
      'Access-code verification failed; submitted value omitted',
      NULL,jsonb_build_object('accepted',false));
    RETURN false;
  END IF;

  DELETE FROM app_private.super_admin_access_code_attempts WHERE user_id=actor;
  UPDATE app_private.super_admin_access_code_sessions
  SET revoked_at=statement_timestamp(), revoke_reason='replaced by a new code verification'
  WHERE user_id=actor AND auth_session_id=auth_session AND purpose='admin' AND revoked_at IS NULL;
  INSERT INTO app_private.super_admin_access_code_sessions(user_id, auth_session_id, purpose, expires_at)
  VALUES (actor, auth_session, session_purpose, statement_timestamp() + interval '12 hours');
  INSERT INTO public.audit_events(actor_user_id, actor_role, action, entity_type, entity_id,
    operation_id, reason, before_state, after_state)
  VALUES (actor, app_private.current_actor_role(),
    CASE WHEN admin_actor THEN 'super_admin.access_code_verified' ELSE 'super_admin.successor_code_proof_verified' END,
    'super_admin_access_session', auth_session::text, gen_random_uuid()::text,
    CASE WHEN admin_actor THEN 'Super Admin access code accepted' ELSE 'Successor access-code proof accepted' END,
    jsonb_build_object('authorized', false), jsonb_build_object('authorized', true));
  RETURN true;
EXCEPTION WHEN OTHERS THEN
  RETURN false;
END;
$$;

CREATE OR REPLACE FUNCTION public.rotate_super_admin_access_codes(p_codes text[])
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, app_private, public, extensions
AS $$
DECLARE actor uuid := app_private.current_actor_id(); generation_number integer;
BEGIN
  IF auth.role() <> 'authenticated' OR NOT app_private.is_super_admin() OR p_codes IS NULL
     OR cardinality(p_codes) <> 3 OR p_codes[1] = p_codes[2]
     OR p_codes[1] = p_codes[3] OR p_codes[2] = p_codes[3]
     OR array_position(p_codes, NULL) IS NOT NULL
     OR EXISTS (SELECT 1 FROM unnest(p_codes) AS supplied(code) WHERE supplied.code !~ '^[A-Za-z0-9_-]{43}$') THEN
    RETURN false;
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended('saha.super_admin.identity_lifecycle', 0));
  SELECT COALESCE(max(generation), 0) + 1 INTO generation_number
  FROM app_private.super_admin_access_code_sets WHERE user_id=actor;
  UPDATE app_private.super_admin_access_code_sets
  SET revoked_at=statement_timestamp(), revoke_reason='rotated by authorized Super Admin'
  WHERE user_id=actor AND revoked_at IS NULL;
  UPDATE app_private.super_admin_access_code_sessions
  SET revoked_at=statement_timestamp(), revoke_reason='code rotation'
  WHERE user_id=actor AND revoked_at IS NULL;
  INSERT INTO app_private.super_admin_access_code_sets(user_id,generation,verifier_one,verifier_two,verifier_three,created_by)
  VALUES (actor,generation_number,
    extensions.crypt(p_codes[1],extensions.gen_salt('bf',12)),
    extensions.crypt(p_codes[2],extensions.gen_salt('bf',12)),
    extensions.crypt(p_codes[3],extensions.gen_salt('bf',12)),actor);
  INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,before_state,after_state)
  VALUES (actor,'super_admin','super_admin.access_codes_rotated','super_admin_access_codes',actor::text,
    gen_random_uuid()::text,'Three Super Admin access codes rotated',
    jsonb_build_object('generation',generation_number-1),jsonb_build_object('generation',generation_number));
  RETURN true;
EXCEPTION WHEN OTHERS THEN
  RETURN false;
END;
$$;

CREATE OR REPLACE FUNCTION public.prepare_super_admin_successor_access_codes(
  p_successor_user_id uuid,
  p_codes text[]
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, app_private, public, extensions
AS $$
DECLARE actor uuid := app_private.current_actor_id(); generation_number integer;
BEGIN
  IF auth.role() <> 'authenticated' OR NOT app_private.is_super_admin()
     OR p_successor_user_id IS NULL OR p_successor_user_id = actor
     OR p_codes IS NULL OR cardinality(p_codes) <> 3
     OR array_position(p_codes, NULL) IS NOT NULL
     OR p_codes[1] = p_codes[2] OR p_codes[1] = p_codes[3] OR p_codes[2] = p_codes[3]
     OR EXISTS (SELECT 1 FROM unnest(p_codes) AS supplied(code) WHERE supplied.code !~ '^[A-Za-z0-9_-]{43}$') THEN
    RETURN false;
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended('saha.super_admin.identity_lifecycle', 0));
  IF (SELECT count(*) FROM public.platform_roles WHERE role='super_admin' AND revoked_at IS NULL) <> 1
     OR NOT EXISTS (SELECT 1 FROM auth.users WHERE id=p_successor_user_id)
     OR EXISTS (SELECT 1 FROM public.platform_roles WHERE user_id=p_successor_user_id AND revoked_at IS NULL) THEN
    RETURN false;
  END IF;
  IF EXISTS (SELECT 1 FROM app_private.super_admin_access_code_sets
             WHERE user_id=p_successor_user_id AND revoked_at IS NULL) THEN
    IF NOT EXISTS (SELECT 1 FROM app_private.super_admin_access_code_sets
                   WHERE user_id=p_successor_user_id AND created_by=actor AND revoked_at IS NULL) THEN
      RETURN false;
    END IF;
    UPDATE app_private.super_admin_access_code_sets
    SET revoked_at=statement_timestamp(), revoke_reason='replaced by active Super Admin before handover'
    WHERE user_id=p_successor_user_id AND created_by=actor AND revoked_at IS NULL;
    UPDATE app_private.super_admin_access_code_sessions
    SET revoked_at=statement_timestamp(), revoke_reason='successor code set replaced before handover'
    WHERE user_id=p_successor_user_id AND purpose='successor_preparation' AND revoked_at IS NULL;
    INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,before_state,after_state)
    VALUES (actor,'super_admin','super_admin.successor_access_codes_replaced','super_admin_identity',p_successor_user_id::text,
      gen_random_uuid()::text,'Previously issued successor code set replaced before handover',
      jsonb_build_object('active_code_set',true),jsonb_build_object('active_code_set',false));
  END IF;
  SELECT COALESCE(max(generation),0)+1 INTO generation_number
  FROM app_private.super_admin_access_code_sets WHERE user_id=p_successor_user_id;
  INSERT INTO app_private.super_admin_access_code_sets(user_id,generation,verifier_one,verifier_two,verifier_three,created_by)
  VALUES (p_successor_user_id,generation_number,
    extensions.crypt(p_codes[1],extensions.gen_salt('bf',12)),
    extensions.crypt(p_codes[2],extensions.gen_salt('bf',12)),
    extensions.crypt(p_codes[3],extensions.gen_salt('bf',12)),actor);
  INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,before_state,after_state)
  VALUES (actor,'super_admin','super_admin.successor_access_codes_prepared','super_admin_identity',p_successor_user_id::text,
    gen_random_uuid()::text,'Successor access codes prepared before approved handover',
    jsonb_build_object('active_code_set',false),jsonb_build_object('active_code_set',true));
  RETURN true;
EXCEPTION WHEN OTHERS THEN RETURN false;
END;
$$;

CREATE OR REPLACE FUNCTION public.revoke_current_super_admin_access_code_session()
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, app_private, public
AS $$
DECLARE actor uuid := app_private.current_actor_id(); claims jsonb; auth_session uuid; revoked_count integer;
BEGIN
  IF auth.role() <> 'authenticated' OR actor IS NULL THEN RETURN false; END IF;
  claims := NULLIF(current_setting('request.jwt.claims', true), '')::jsonb;
  auth_session := NULLIF(claims ->> 'session_id', '')::uuid;
  IF auth_session IS NULL THEN RETURN false; END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended('saha.super_admin.identity_lifecycle', 0));
  UPDATE app_private.super_admin_access_code_sessions
  SET revoked_at=statement_timestamp(), revoke_reason='user sign-out'
  WHERE user_id=actor AND auth_session_id=auth_session AND revoked_at IS NULL;
  GET DIAGNOSTICS revoked_count = ROW_COUNT;
  IF revoked_count > 0 THEN
    INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,before_state,after_state)
    VALUES (actor,app_private.current_actor_role(),'super_admin.access_code_session_revoked',
      'super_admin_access_session',auth_session::text,gen_random_uuid()::text,'User sign-out',
      jsonb_build_object('active',true),jsonb_build_object('active',false));
  END IF;
  RETURN true;
EXCEPTION WHEN OTHERS THEN RETURN false;
END;
$$;

-- Account recovery is a database-owner operation after documented identity
-- verification. It revokes codes and application authorization only; it does
-- not grant a role or claim that the user's password was reset.
CREATE OR REPLACE FUNCTION app_private.reset_super_admin_access_codes_for_recovery(
  p_user_id uuid,
  p_reason text,
  p_evidence_ref text
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, app_private, public
AS $$
DECLARE revoked_sets integer; revoked_sessions integer;
BEGIN
  IF p_user_id IS NULL OR NULLIF(btrim(p_reason),'') IS NULL OR length(p_reason) > 500
     OR NULLIF(btrim(p_evidence_ref),'') IS NULL OR length(p_evidence_ref) > 200
     OR (SELECT count(*) FROM public.platform_roles WHERE role='super_admin' AND revoked_at IS NULL) <> 1
     OR NOT EXISTS (SELECT 1 FROM public.platform_roles WHERE user_id=p_user_id AND role='super_admin' AND revoked_at IS NULL) THEN
    RETURN false;
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended('saha.super_admin.identity_lifecycle',0));
  UPDATE app_private.super_admin_access_code_sets
  SET revoked_at=statement_timestamp(), revoke_reason='credential recovery: ' || p_reason
  WHERE user_id=p_user_id AND revoked_at IS NULL;
  GET DIAGNOSTICS revoked_sets = ROW_COUNT;
  UPDATE app_private.super_admin_access_code_sessions
  SET revoked_at=statement_timestamp(), revoke_reason='credential recovery: ' || p_reason
  WHERE user_id=p_user_id AND revoked_at IS NULL;
  GET DIAGNOSTICS revoked_sessions = ROW_COUNT;
  IF revoked_sets = 0 THEN RETURN false; END IF;
  INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,evidence_refs,before_state,after_state)
  VALUES (NULL,'system','super_admin.access_codes_revoked_for_recovery','super_admin_identity',p_user_id::text,
    gen_random_uuid()::text,p_reason,jsonb_build_array(p_evidence_ref),
    jsonb_build_object('active_code_sets',revoked_sets,'active_code_sessions',revoked_sessions),
    jsonb_build_object('active_code_sets',0,'active_code_sessions',0));
  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION public.bootstrap_super_admin_access_codes(text[]),
  public.verify_super_admin_access_code(text),
  public.rotate_super_admin_access_codes(text[]),
  public.prepare_super_admin_successor_access_codes(uuid,text[]),
  public.revoke_current_super_admin_access_code_session()
  FROM PUBLIC, anon, service_role;
REVOKE ALL ON FUNCTION app_private.reset_super_admin_access_codes_for_recovery(uuid,text,text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION app_private.reset_super_admin_access_codes_for_recovery(uuid,text,text)
  TO postgres;

-- The selected login no longer uses Supabase TOTP enrollment or recovery.
-- Keep the historical functions and evidence, but remove their API entry points.
REVOKE ALL ON FUNCTION public.replace_super_admin_recovery_codes(text[]),
  public.consume_super_admin_recovery_code(text),
  public.begin_super_admin_factor_enrollment(),
  public.release_super_admin_factor_enrollment(),
  public.record_super_admin_factor_enrollment(uuid),
  public.authorize_super_admin_factor_verification(uuid),
  public.complete_super_admin_factor_enrollment(uuid)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION app_private.replace_super_admin_recovery_codes(text[]),
  app_private.consume_super_admin_recovery_code(text),
  app_private.consume_factor_enrollment_grant(),
  app_private.record_factor_enrollment(uuid),
  app_private.authorize_factor_verification(uuid),
  app_private.complete_factor_enrollment(uuid),
  app_private.release_recent_factor_enrollment_grant(),
  app_private.authorize_initial_super_admin_factor_enrollment(uuid)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.bootstrap_super_admin_access_codes(text[]),
  public.verify_super_admin_access_code(text),
  public.rotate_super_admin_access_codes(text[]),
  public.prepare_super_admin_successor_access_codes(uuid,text[]),
  public.revoke_current_super_admin_access_code_session() TO authenticated;

DO $$
DECLARE api_role text; rpc text;
BEGIN
  FOREACH api_role IN ARRAY ARRAY['anon','authenticated','service_role'] LOOP
    IF has_table_privilege(api_role,'app_private.super_admin_access_code_sets','SELECT,INSERT,UPDATE,DELETE')
       OR has_table_privilege(api_role,'app_private.super_admin_access_code_sessions','SELECT,INSERT,UPDATE,DELETE')
       OR has_table_privilege(api_role,'app_private.super_admin_access_code_attempts','SELECT,INSERT,UPDATE,DELETE') THEN
      RAISE EXCEPTION 'API role % has direct access to private Super Admin code data',api_role;
    END IF;
  END LOOP;
  FOREACH rpc IN ARRAY ARRAY[
    'public.bootstrap_super_admin_access_codes(text[])',
    'public.verify_super_admin_access_code(text)',
    'public.rotate_super_admin_access_codes(text[])',
    'public.prepare_super_admin_successor_access_codes(uuid,text[])',
    'public.revoke_current_super_admin_access_code_session()'
  ] LOOP
    IF has_function_privilege('anon',rpc,'EXECUTE')
       OR has_function_privilege('service_role',rpc,'EXECUTE')
       OR NOT has_function_privilege('authenticated',rpc,'EXECUTE') THEN
      RAISE EXCEPTION 'Super Admin access-code RPC grants are unsafe';
    END IF;
  END LOOP;
  IF has_function_privilege('authenticated','public.begin_super_admin_factor_enrollment()','EXECUTE')
     OR has_function_privilege('authenticated','public.consume_super_admin_recovery_code(text)','EXECUTE')
     OR has_function_privilege('authenticated','public.replace_super_admin_recovery_codes(text[])','EXECUTE') THEN
    RAISE EXCEPTION 'legacy Super Admin TOTP/recovery RPCs remain reachable by API roles';
  END IF;
END;
$$;

-- Replace the TOTP-only handover proof with a fresh candidate-owned code proof.
-- The existing identity lifecycle transaction, history, role guard and audit logic remain intact.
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
  active_approval_count integer;
  successor_access_session_id uuid;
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

  IF NOT EXISTS (SELECT 1 FROM app_private.super_admin_access_code_sets
                 WHERE user_id = p_target_user_id AND revoked_at IS NULL)
     OR NOT EXISTS (SELECT 1 FROM app_private.super_admin_access_code_sets
                    WHERE user_id = p_successor_user_id AND revoked_at IS NULL) THEN
    RAISE EXCEPTION 'outgoing_and_successor_access_codes_must_be_initialized' USING ERRCODE = '42501';
  END IF;

  SELECT code_session.id INTO successor_access_session_id
  FROM app_private.super_admin_access_code_sessions code_session
  JOIN auth.sessions session_row
    ON session_row.id = code_session.auth_session_id
   AND session_row.user_id = code_session.user_id
  JOIN app_private.session_activity activity
    ON activity.session_id = session_row.id
   AND activity.user_id = session_row.user_id
   AND activity.issued_at = session_row.created_at
   AND activity.revoked_at IS NULL
   AND activity.issued_at > statement_timestamp() - interval '12 hours'
   AND activity.last_seen_at > statement_timestamp() - interval '15 minutes'
   AND activity.last_seen_at <= statement_timestamp()
   AND activity.role = CASE WHEN EXISTS (
     SELECT 1 FROM public.venue_memberships membership
     WHERE membership.user_id = session_row.user_id
       AND membership.role = 'venue_admin' AND membership.revoked_at IS NULL
   ) THEN 'venue_admin' ELSE 'customer' END
  WHERE code_session.user_id = p_successor_user_id
    AND code_session.purpose = 'successor_preparation'
    AND code_session.revoked_at IS NULL
    AND code_session.verified_at > statement_timestamp() - interval '10 minutes'
    AND code_session.verified_at <= statement_timestamp()
    AND code_session.expires_at > statement_timestamp()
    AND session_row.created_at > statement_timestamp() - interval '12 hours'
    AND session_row.created_at <= statement_timestamp()
  ORDER BY code_session.verified_at DESC
  LIMIT 1
  FOR UPDATE OF code_session;
  IF successor_access_session_id IS NULL THEN
    RAISE EXCEPTION 'successor_requires_fresh_active_auth_session_and_access_code_proof'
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

  SELECT count(*) INTO active_approval_count
  FROM app_private.super_admin_approved_factors
  WHERE user_id = p_target_user_id AND revoked_at IS NULL;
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
    jsonb_build_object('active_approved_factor_count', active_approval_count),
    jsonb_build_object('active_approved_factor_count', 0)
  );

  UPDATE app_private.super_admin_access_code_sets
  SET revoked_at = statement_timestamp(), revoke_reason = 'Super Admin handover: ' || p_reason
  WHERE user_id = p_target_user_id AND revoked_at IS NULL;
  UPDATE app_private.super_admin_access_code_sessions
  SET revoked_at = statement_timestamp(), revoke_reason = 'Super Admin handover: ' || p_reason
  WHERE user_id = p_target_user_id AND revoked_at IS NULL;
  UPDATE app_private.super_admin_access_code_sessions
  SET revoked_at = statement_timestamp(),
      revoke_reason = 'handover completed; a fresh Auth session must re-verify a code'
  WHERE id = successor_access_session_id AND user_id = p_successor_user_id
    AND purpose = 'successor_preparation' AND revoked_at IS NULL;
  IF NOT FOUND THEN RAISE EXCEPTION 'successor_access_session_changed_during_handover'; END IF;
  UPDATE app_private.super_admin_access_code_sessions
  SET revoked_at = statement_timestamp(), revoke_reason = 'another successor session became active'
  WHERE user_id = p_successor_user_id AND id <> successor_access_session_id
    AND revoked_at IS NULL;
  INSERT INTO public.audit_events(
    actor_user_id, actor_role, action, entity_type, entity_id, request_id,
    operation_id, reason, evidence_refs, before_state, after_state
  ) VALUES (
    app_private.current_actor_id(), app_private.current_actor_role(),
    'super_admin.access_code_authorization_handed_over', 'super_admin_identity', p_target_user_id::text,
    request_identifier, p_operation_id::text, p_reason, jsonb_build_array(p_approval_ref),
    jsonb_build_object('outgoing_code_set_revoked', true, 'successor_proof', 'successor_preparation'),
    jsonb_build_object('outgoing_code_set_revoked', true, 'successor_proof', 'fresh_auth_session_required')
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
