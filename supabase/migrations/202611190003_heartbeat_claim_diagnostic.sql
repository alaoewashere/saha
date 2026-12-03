-- Temporary, read-only Development diagnostic for the authenticated heartbeat.
-- This function returns booleans only and accepts no caller-provided identity.
-- Do not apply to Production. Remove after the approved Development diagnosis.
DO $$
DECLARE can_bypass_rls boolean;
BEGIN
  SELECT r.rolsuper OR r.rolbypassrls
    INTO can_bypass_rls
  FROM pg_roles r
  WHERE r.rolname = current_user;

  IF NOT COALESCE(can_bypass_rls, false)
     OR NOT has_schema_privilege(current_user, 'auth', 'USAGE')
     OR NOT has_table_privilege(current_user, 'auth.sessions', 'SELECT')
     OR NOT has_table_privilege(current_user, 'public.platform_roles', 'SELECT')
     OR NOT has_table_privilege(current_user, 'public.venue_memberships', 'SELECT') THEN
    RAISE EXCEPTION 'Heartbeat diagnostic migration role preflight failed';
  END IF;
  IF EXISTS (
    SELECT 1
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname = 'saha_heartbeat_claim_diagnostic'
  ) THEN
    RAISE EXCEPTION 'Heartbeat diagnostic RPC name already exists';
  END IF;
END;
$$;

CREATE FUNCTION public.saha_heartbeat_claim_diagnostic()
RETURNS TABLE (
  individual_subject_present boolean,
  json_subject_present boolean,
  subject_sources_match boolean,
  session_id_present_and_valid boolean,
  auth_session_matches boolean,
  would_resolve_customer boolean
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $$
DECLARE
  individual_sub text := NULLIF(current_setting('request.jwt.claim.sub', true), '');
  claims_text text := NULLIF(current_setting('request.jwt.claims', true), '');
  claims jsonb := '{}'::jsonb;
  json_sub text;
  session_text text;
  request_user uuid;
  request_session uuid;
  authenticated_request boolean :=
    current_setting('request.jwt.claim.role', true) = 'authenticated';
BEGIN
  individual_subject_present := individual_sub IS NOT NULL;

  BEGIN
    claims := COALESCE(claims_text::jsonb, '{}'::jsonb);
  EXCEPTION WHEN others THEN
    claims := '{}'::jsonb;
  END;

  json_sub := NULLIF(claims ->> 'sub', '');
  session_text := NULLIF(claims ->> 'session_id', '');
  json_subject_present := json_sub IS NOT NULL;
  subject_sources_match :=
    individual_sub IS NOT NULL
    AND json_sub IS NOT NULL
    AND individual_sub = json_sub;
  session_id_present_and_valid := false;
  auth_session_matches := false;
  would_resolve_customer := false;

  IF subject_sources_match THEN
    BEGIN
      request_user := individual_sub::uuid;
    EXCEPTION WHEN invalid_text_representation THEN
      request_user := NULL;
    END;
  END IF;

  IF session_text IS NOT NULL THEN
    BEGIN
      request_session := session_text::uuid;
      session_id_present_and_valid := true;
    EXCEPTION WHEN invalid_text_representation THEN
      request_session := NULL;
    END;
  END IF;

  IF authenticated_request AND request_user IS NOT NULL AND request_session IS NOT NULL THEN
    SELECT EXISTS (
      SELECT 1
      FROM auth.sessions s
      WHERE s.user_id = request_user
        AND s.id = request_session
    ) INTO auth_session_matches;

    SELECT NOT EXISTS (
      SELECT 1
      FROM public.platform_roles r
      WHERE r.user_id = request_user
        AND r.role = 'super_admin'
        AND r.revoked_at IS NULL
    ) AND NOT EXISTS (
      SELECT 1
      FROM public.venue_memberships m
      WHERE m.user_id = request_user
        AND m.role = 'venue_admin'
        AND m.revoked_at IS NULL
    ) INTO would_resolve_customer;
  END IF;

  RETURN NEXT;
  RETURN;
EXCEPTION WHEN others THEN
  -- Never return database error text or partially inferred positive results.
  individual_subject_present := false;
  json_subject_present := false;
  subject_sources_match := false;
  session_id_present_and_valid := false;
  auth_session_matches := false;
  would_resolve_customer := false;
  RETURN NEXT;
  RETURN;
END;
$$;

REVOKE ALL ON FUNCTION public.saha_heartbeat_claim_diagnostic()
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.saha_heartbeat_claim_diagnostic()
  TO authenticated;

DO $$
BEGIN
  IF has_function_privilege('anon', 'public.saha_heartbeat_claim_diagnostic()', 'EXECUTE')
     OR has_function_privilege('service_role', 'public.saha_heartbeat_claim_diagnostic()', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.saha_heartbeat_claim_diagnostic()', 'EXECUTE')
     OR EXISTS (
       SELECT 1
       FROM pg_proc p
       CROSS JOIN LATERAL aclexplode(COALESCE(p.proacl, acldefault('f', p.proowner))) acl
       WHERE p.oid = 'public.saha_heartbeat_claim_diagnostic()'::regprocedure
         AND acl.grantee = 0
         AND acl.privilege_type = 'EXECUTE'
     ) THEN
    RAISE EXCEPTION 'Heartbeat diagnostic RPC grants are not restricted to authenticated';
  END IF;
END;
$$;

NOTIFY pgrst, 'reload schema';
