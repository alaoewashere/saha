-- Super Admin access-code length update.
-- Newly generated codes use 12 CSPRNG bytes (96 bits) encoded as 16 base64url
-- characters. Accept the existing 43-character format during the transition
-- so the founder can sign in once and rotate to the new shorter set. Rotation
-- revokes the previous set and all authorizations bound to it.
-- Hashing, throttling, session binding, recent-password checks and audit events
-- remain unchanged. Private access codes are not Supabase AAL2.

BEGIN;

CREATE OR REPLACE FUNCTION public.bootstrap_super_admin_access_codes(p_codes text[])
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=pg_catalog,public,app_private,auth,extensions AS $$
DECLARE
  actor uuid := app_private.current_actor_id();
  sid uuid := app_private.current_auth_session_id();
  claims jsonb;
  next_generation integer;
  request_time timestamptz := statement_timestamp();
BEGIN
  IF actor IS NULL OR sid IS NULL OR p_codes IS NULL OR cardinality(p_codes) <> 3
    OR array_position(p_codes, NULL) IS NOT NULL
    OR p_codes[1] = p_codes[2] OR p_codes[1] = p_codes[3] OR p_codes[2] = p_codes[3]
    OR EXISTS (
      SELECT 1 FROM unnest(p_codes) AS supplied(code)
      WHERE supplied.code !~ '^[A-Za-z0-9_-]{16}$'
    ) THEN
    RETURN false;
  END IF;

  claims := NULLIF(current_setting('request.jwt.claims', true), '')::jsonb;
  IF jsonb_typeof(claims->'amr') IS DISTINCT FROM 'array' THEN RETURN false; END IF;

  IF NOT EXISTS (
    SELECT 1 FROM jsonb_array_elements(claims->'amr') AS entry(value)
    WHERE value->>'method' = 'password'
      AND CASE
        WHEN COALESCE(value->>'timestamp', '') ~ '^[0-9]+$' THEN
          (value->>'timestamp')::numeric >= floor(extract(epoch FROM request_time - interval '5 minutes'))
          AND (value->>'timestamp')::numeric <= floor(extract(epoch FROM request_time + interval '30 seconds'))
        ELSE false
      END
  ) THEN RETURN false; END IF;

  IF NOT EXISTS (
      SELECT 1 FROM public.platform_roles r
      WHERE r.user_id = actor AND r.role = 'super_admin' AND r.revoked_at IS NULL
    )
    OR (SELECT count(*) FROM public.platform_roles WHERE role = 'super_admin' AND revoked_at IS NULL) <> 1
    OR NOT EXISTS (
      SELECT 1 FROM auth.sessions s
      WHERE s.id = sid AND s.user_id = actor
        AND s.created_at >= request_time - interval '5 minutes'
        AND s.created_at <= request_time + interval '30 seconds'
    )
    OR NOT EXISTS (
      SELECT 1 FROM app_private.session_activity a
      WHERE a.auth_session_id = sid AND a.user_id = actor
        AND a.role = 'super_admin' AND a.revoked_at IS NULL
    )
    OR EXISTS (
      SELECT 1 FROM app_private.super_admin_access_code_sets c
      WHERE c.user_id = actor AND c.revoked_at IS NULL
    ) THEN RETURN false; END IF;

  SELECT COALESCE(max(generation), 0) + 1 INTO next_generation
  FROM app_private.super_admin_access_code_sets WHERE user_id = actor;

  INSERT INTO app_private.super_admin_access_code_sets
    (user_id, verifier_one, verifier_two, verifier_three, generation, created_by)
  VALUES (
    actor,
    extensions.crypt(p_codes[1], extensions.gen_salt('bf', 12)),
    extensions.crypt(p_codes[2], extensions.gen_salt('bf', 12)),
    extensions.crypt(p_codes[3], extensions.gen_salt('bf', 12)),
    next_generation,
    actor
  );

  INSERT INTO public.audit_events
    (actor_user_id, actor_role, action, entity_type, entity_id, operation_id, reason, after_state)
  VALUES (
    actor, 'super_admin', 'super_admin.access_codes_initialized',
    'super_admin_access_code_set', actor::text, gen_random_uuid(),
    'Exactly three access codes initialized',
    jsonb_build_object('generation', next_generation)
  );
  RETURN true;
EXCEPTION WHEN OTHERS THEN RETURN false;
END $$;

CREATE OR REPLACE FUNCTION public.verify_super_admin_access_code(p_code text)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=pg_catalog,public,app_private,auth,extensions AS $$
DECLARE
  actor uuid := app_private.current_actor_id();
  sid uuid := app_private.current_auth_session_id();
  setrow app_private.super_admin_access_code_sets%ROWTYPE;
  attempt app_private.super_admin_access_code_attempts%ROWTYPE;
  ok boolean;
BEGIN
  IF actor IS NULL OR sid IS NULL OR p_code IS NULL
    OR p_code !~ '^([A-Za-z0-9_-]{16}|[A-Za-z0-9_-]{43})$'
    OR NOT EXISTS (SELECT 1 FROM auth.sessions s WHERE s.id = sid AND s.user_id = actor)
    OR NOT EXISTS (SELECT 1 FROM public.platform_roles r WHERE r.user_id = actor AND r.role = 'super_admin' AND r.revoked_at IS NULL)
    OR (SELECT count(*) FROM public.platform_roles WHERE role = 'super_admin' AND revoked_at IS NULL) <> 1
    OR NOT EXISTS (
      SELECT 1 FROM app_private.session_activity a
      WHERE a.auth_session_id = sid AND a.user_id = actor AND a.role = 'super_admin'
        AND a.revoked_at IS NULL AND a.issued_at > statement_timestamp() - interval '12 hours'
        AND a.last_seen_at > statement_timestamp() - interval '15 minutes'
    ) THEN RETURN false; END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended('saha.admin-code:' || actor::text, 0));
  SELECT * INTO attempt FROM app_private.super_admin_access_code_attempts WHERE user_id = actor FOR UPDATE;
  IF FOUND AND attempt.locked_until > statement_timestamp() THEN RETURN false; END IF;

  SELECT * INTO setrow FROM app_private.super_admin_access_code_sets
  WHERE user_id = actor AND revoked_at IS NULL FOR UPDATE;
  IF NOT FOUND THEN RETURN false; END IF;

  ok := extensions.crypt(p_code, setrow.verifier_one) = setrow.verifier_one
    OR extensions.crypt(p_code, setrow.verifier_two) = setrow.verifier_two
    OR extensions.crypt(p_code, setrow.verifier_three) = setrow.verifier_three;

  IF NOT ok THEN
    INSERT INTO app_private.super_admin_access_code_attempts
      (user_id, window_started_at, failed_attempts, locked_until)
    VALUES (actor, statement_timestamp(), 1, NULL)
    ON CONFLICT (user_id) DO UPDATE SET
      failed_attempts = CASE
        WHEN app_private.super_admin_access_code_attempts.window_started_at <= statement_timestamp() - interval '15 minutes'
          THEN 1 ELSE LEAST(5, app_private.super_admin_access_code_attempts.failed_attempts + 1) END,
      window_started_at = CASE
        WHEN app_private.super_admin_access_code_attempts.window_started_at <= statement_timestamp() - interval '15 minutes'
          THEN statement_timestamp() ELSE app_private.super_admin_access_code_attempts.window_started_at END,
      locked_until = CASE
        WHEN app_private.super_admin_access_code_attempts.window_started_at <= statement_timestamp() - interval '15 minutes'
          THEN NULL
        WHEN app_private.super_admin_access_code_attempts.failed_attempts + 1 >= 5
          THEN statement_timestamp() + interval '15 minutes'
        ELSE app_private.super_admin_access_code_attempts.locked_until END;

    INSERT INTO public.audit_events
      (actor_user_id, actor_role, action, entity_type, entity_id, operation_id, reason, after_state)
    VALUES (
      actor, 'super_admin', 'super_admin.access_code_rejected',
      'super_admin_access_session', sid::text, gen_random_uuid(),
      'Access-code check rejected; submitted value omitted',
      jsonb_build_object('authorized', false)
    );
    RETURN false;
  END IF;

  DELETE FROM app_private.super_admin_access_code_attempts WHERE user_id = actor;
  UPDATE app_private.super_admin_access_code_sessions SET revoked_at = statement_timestamp()
  WHERE user_id = actor AND auth_session_id = sid AND revoked_at IS NULL;
  INSERT INTO app_private.super_admin_access_code_sessions(user_id, auth_session_id, expires_at)
  VALUES (actor, sid, statement_timestamp() + interval '12 hours');
  INSERT INTO public.audit_events
    (actor_user_id, actor_role, action, entity_type, entity_id, operation_id, reason, after_state)
  VALUES (
    actor, 'super_admin', 'super_admin.access_code_verified',
    'super_admin_access_session', sid::text, gen_random_uuid(),
    'Access code accepted', jsonb_build_object('authorized', true)
  );
  RETURN true;
EXCEPTION WHEN OTHERS THEN RETURN false;
END $$;

CREATE OR REPLACE FUNCTION public.rotate_super_admin_access_codes(p_codes text[])
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=pg_catalog,public,app_private,auth,extensions AS $$
DECLARE
  actor uuid := app_private.current_actor_id();
  sid uuid := app_private.current_auth_session_id();
  claims jsonb;
  auth_time bigint;
  old_set app_private.super_admin_access_code_sets%ROWTYPE;
  next_generation integer;
BEGIN
  IF actor IS NULL OR sid IS NULL OR p_codes IS NULL OR cardinality(p_codes) <> 3
    OR array_position(p_codes, NULL) IS NOT NULL
    OR p_codes[1] = p_codes[2] OR p_codes[1] = p_codes[3] OR p_codes[2] = p_codes[3]
    OR EXISTS (SELECT 1 FROM unnest(p_codes) c WHERE c !~ '^[A-Za-z0-9_-]{16}$')
    THEN RETURN false; END IF;

  claims := NULLIF(current_setting('request.jwt.claims', true), '')::jsonb;
  auth_time := NULLIF(claims->>'auth_time', '')::bigint;
  IF auth_time IS NULL OR to_timestamp(auth_time) < statement_timestamp() - interval '5 minutes'
    OR NOT app_private.is_super_admin() THEN RETURN false; END IF;

  SELECT * INTO old_set FROM app_private.super_admin_access_code_sets
  WHERE user_id = actor AND revoked_at IS NULL FOR UPDATE;
  IF NOT FOUND THEN RETURN false; END IF;

  UPDATE app_private.super_admin_access_code_sets SET revoked_at = statement_timestamp() WHERE id = old_set.id;
  SELECT COALESCE(max(generation), 0) + 1 INTO next_generation
  FROM app_private.super_admin_access_code_sets WHERE user_id = actor;
  INSERT INTO app_private.super_admin_access_code_sets
    (user_id, verifier_one, verifier_two, verifier_three, generation, created_by)
  VALUES (
    actor,
    extensions.crypt(p_codes[1], extensions.gen_salt('bf', 12)),
    extensions.crypt(p_codes[2], extensions.gen_salt('bf', 12)),
    extensions.crypt(p_codes[3], extensions.gen_salt('bf', 12)),
    next_generation, actor
  );
  UPDATE app_private.super_admin_access_code_sessions SET revoked_at = statement_timestamp()
  WHERE user_id = actor AND revoked_at IS NULL;
  INSERT INTO public.audit_events
    (actor_user_id, actor_role, action, entity_type, entity_id, operation_id, reason, before_state, after_state)
  VALUES (
    actor, 'super_admin', 'super_admin.access_codes_rotated',
    'super_admin_access_code_set', actor::text, gen_random_uuid(),
    'Three access codes rotated; all prior authorizations revoked',
    jsonb_build_object('generation', old_set.generation),
    jsonb_build_object('generation', next_generation)
  );
  RETURN true;
EXCEPTION WHEN OTHERS THEN RETURN false;
END $$;

CREATE OR REPLACE FUNCTION public.prepare_super_admin_successor_access_codes(
  p_successor_user_id uuid,
  p_codes text[]
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=pg_catalog,public,app_private,auth,extensions AS $$
DECLARE actor uuid := app_private.current_actor_id(); next_generation integer;
BEGIN
  IF actor IS NULL OR p_successor_user_id IS NULL OR p_successor_user_id = actor
    OR p_codes IS NULL OR cardinality(p_codes) <> 3 OR array_position(p_codes, NULL) IS NOT NULL
    OR p_codes[1] = p_codes[2] OR p_codes[1] = p_codes[3] OR p_codes[2] = p_codes[3]
    OR EXISTS (SELECT 1 FROM unnest(p_codes) c WHERE c !~ '^[A-Za-z0-9_-]{16}$')
    OR NOT app_private.is_super_admin()
    OR NOT EXISTS (SELECT 1 FROM auth.users u WHERE u.id = p_successor_user_id AND u.is_anonymous IS FALSE)
    OR EXISTS (
      SELECT 1 FROM app_private.super_admin_access_code_sets s
      WHERE s.user_id = p_successor_user_id AND s.revoked_at IS NULL
    ) THEN RETURN false; END IF;

  SELECT COALESCE(max(generation), 0) + 1 INTO next_generation
  FROM app_private.super_admin_access_code_sets WHERE user_id = p_successor_user_id;
  INSERT INTO app_private.super_admin_access_code_sets
    (user_id, verifier_one, verifier_two, verifier_three, generation, created_by)
  VALUES (
    p_successor_user_id,
    extensions.crypt(p_codes[1], extensions.gen_salt('bf', 12)),
    extensions.crypt(p_codes[2], extensions.gen_salt('bf', 12)),
    extensions.crypt(p_codes[3], extensions.gen_salt('bf', 12)),
    next_generation, actor
  );
  INSERT INTO public.audit_events
    (actor_user_id, actor_role, action, entity_type, entity_id, operation_id, reason, after_state)
  VALUES (
    actor, 'super_admin', 'super_admin.successor_access_codes_prepared',
    'super_admin_access_code_set', p_successor_user_id::text, gen_random_uuid(),
    'Successor access-code verifiers prepared', jsonb_build_object('generation', next_generation)
  );
  RETURN true;
EXCEPTION WHEN OTHERS THEN RETURN false;
END $$;

COMMIT;
