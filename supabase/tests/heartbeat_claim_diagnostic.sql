-- Run only on an isolated PostgreSQL 17 database after Phase 1 and the
-- temporary diagnostic migration. No hosted data is used.
BEGIN;

INSERT INTO auth.users (id, aud, role, email, encrypted_password, email_confirmed_at)
VALUES
  ('d1000000-0000-4000-8000-000000000001', 'authenticated', 'authenticated', 'diag-customer@saha.test', '', now()),
  ('d1000000-0000-4000-8000-000000000002', 'authenticated', 'authenticated', 'diag-admin@saha.test', '', now());
INSERT INTO auth.sessions (id, user_id, created_at)
VALUES
  ('d2000000-0000-4000-8000-000000000001', 'd1000000-0000-4000-8000-000000000001', now()),
  ('d2000000-0000-4000-8000-000000000002', 'd1000000-0000-4000-8000-000000000002', now());
INSERT INTO public.platform_roles (user_id, role, grant_reason)
VALUES ('d1000000-0000-4000-8000-000000000002', 'super_admin', 'isolated diagnostic test');

DO $$
DECLARE d record;
BEGIN
  IF has_function_privilege('anon', 'public.saha_heartbeat_claim_diagnostic()', 'EXECUTE')
     OR has_function_privilege('service_role', 'public.saha_heartbeat_claim_diagnostic()', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.saha_heartbeat_claim_diagnostic()', 'EXECUTE') THEN
    RAISE EXCEPTION 'diagnostic RPC grants are incorrect';
  END IF;
END;
$$;

SET LOCAL ROLE authenticated;
DO $$
DECLARE d record;
BEGIN
  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
  PERFORM set_config('request.jwt.claim.sub', 'd1000000-0000-4000-8000-000000000001', true);
  PERFORM set_config('request.jwt.claims', '{"sub":"d1000000-0000-4000-8000-000000000001","session_id":"d2000000-0000-4000-8000-000000000001"}', true);
  SELECT * INTO d FROM public.saha_heartbeat_claim_diagnostic();
  IF NOT d.individual_subject_present OR NOT d.json_subject_present
     OR NOT d.subject_sources_match OR NOT d.session_id_present_and_valid
     OR NOT d.auth_session_matches OR NOT d.would_resolve_customer THEN
    RAISE EXCEPTION 'matching customer request context was not diagnosed';
  END IF;

  PERFORM set_config('request.jwt.claim.sub', 'd1000000-0000-4000-8000-000000000002', true);
  SELECT * INTO d FROM public.saha_heartbeat_claim_diagnostic();
  IF NOT d.individual_subject_present OR NOT d.json_subject_present
     OR d.subject_sources_match OR d.auth_session_matches OR d.would_resolve_customer THEN
    RAISE EXCEPTION 'mismatched subject sources were not rejected';
  END IF;

  PERFORM set_config('request.jwt.claim.sub', '', true);
  PERFORM set_config('request.jwt.claims', '{"sub":"d1000000-0000-4000-8000-000000000001","session_id":"not-a-uuid"}', true);
  SELECT * INTO d FROM public.saha_heartbeat_claim_diagnostic();
  IF d.individual_subject_present OR NOT d.json_subject_present
     OR d.subject_sources_match OR d.session_id_present_and_valid
     OR d.auth_session_matches OR d.would_resolve_customer THEN
    RAISE EXCEPTION 'missing subject or invalid session ID was not rejected';
  END IF;

  PERFORM set_config('request.jwt.claim.sub', 'd1000000-0000-4000-8000-000000000001', true);
  PERFORM set_config('request.jwt.claims', 'malformed-json', true);
  SELECT * INTO d FROM public.saha_heartbeat_claim_diagnostic();
  IF NOT d.individual_subject_present OR d.json_subject_present
     OR d.subject_sources_match OR d.session_id_present_and_valid
     OR d.auth_session_matches OR d.would_resolve_customer THEN
    RAISE EXCEPTION 'malformed JWT claims were not diagnosed as false';
  END IF;

  PERFORM set_config('request.jwt.claim.sub', 'd1000000-0000-4000-8000-000000000002', true);
  PERFORM set_config('request.jwt.claims', '{"sub":"d1000000-0000-4000-8000-000000000002","session_id":"d2000000-0000-4000-8000-000000000002"}', true);
  SELECT * INTO d FROM public.saha_heartbeat_claim_diagnostic();
  IF NOT d.auth_session_matches OR d.would_resolve_customer THEN
    RAISE EXCEPTION 'non-customer role was diagnosed as customer';
  END IF;

  PERFORM set_config('request.jwt.claim.role', 'anon', true);
  PERFORM set_config('request.jwt.claim.sub', 'd1000000-0000-4000-8000-000000000001', true);
  PERFORM set_config('request.jwt.claims', '{"sub":"d1000000-0000-4000-8000-000000000001","session_id":"d2000000-0000-4000-8000-000000000001"}', true);
  SELECT * INTO d FROM public.saha_heartbeat_claim_diagnostic();
  IF NOT d.subject_sources_match OR NOT d.session_id_present_and_valid
     OR d.auth_session_matches OR d.would_resolve_customer THEN
    RAISE EXCEPTION 'non-authenticated request context was treated as authenticated';
  END IF;
END;
$$;
RESET ROLE;

SET LOCAL ROLE anon;
DO $$
BEGIN
  BEGIN
    PERFORM public.saha_heartbeat_claim_diagnostic();
    RAISE EXCEPTION 'anonymous caller executed heartbeat diagnostic';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
END;
$$;
RESET ROLE;

DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM app_private.session_activity
    WHERE user_id IN (
      'd1000000-0000-4000-8000-000000000001',
      'd1000000-0000-4000-8000-000000000002'
    )
  ) THEN
    RAISE EXCEPTION 'read-only diagnostic created session activity';
  END IF;
END;
$$;

ROLLBACK;
