-- Supabase does not guarantee an auth_time claim in access tokens. Bootstrap
-- instead requires both a fresh Auth session row and a recent password AMR.
-- No stored access-code data, roles, or sessions are changed by this migration.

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
    OR EXISTS (SELECT 1 FROM unnest(p_codes) c WHERE c !~ '^[A-Za-z0-9_-]{43}$') THEN
    RETURN false;
  END IF;

  claims := NULLIF(current_setting('request.jwt.claims', true), '')::jsonb;
  IF jsonb_typeof(claims->'amr') IS DISTINCT FROM 'array' THEN
    RETURN false;
  END IF;

  -- Bind setup to a recent password-authenticated session. The password AMR
  -- timestamp is retained across token refreshes, unlike the token iat.
  IF NOT EXISTS (
    SELECT 1
    FROM jsonb_array_elements(claims->'amr') AS entry(value)
    WHERE value->>'method' = 'password'
      AND CASE
        WHEN COALESCE(value->>'timestamp', '') ~ '^[0-9]+$' THEN
          (value->>'timestamp')::numeric >= floor(extract(epoch FROM request_time - interval '5 minutes'))
          AND (value->>'timestamp')::numeric <= floor(extract(epoch FROM request_time + interval '30 seconds'))
        ELSE false
      END
  ) THEN
    RETURN false;
  END IF;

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
    ) THEN
    RETURN false;
  END IF;

  SELECT COALESCE(max(generation), 0) + 1
  INTO next_generation
  FROM app_private.super_admin_access_code_sets
  WHERE user_id = actor;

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
EXCEPTION WHEN OTHERS THEN
  RETURN false;
END $$;
