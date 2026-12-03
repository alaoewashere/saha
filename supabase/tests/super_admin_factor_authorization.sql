-- Run after all Phase 1 migrations on the isolated auth fixture only.
BEGIN;

-- The hosted ensure_rls event trigger must continue to work after migration 002
-- removes API-role EXECUTE grants from its SECURITY DEFINER function.
SET LOCAL ROLE postgres;
CREATE TABLE public.rls_event_trigger_probe (id integer);
RESET ROLE;
DO $$
BEGIN
  IF NOT (SELECT relrowsecurity FROM pg_class WHERE oid = 'public.rls_event_trigger_probe'::regclass) THEN
    RAISE EXCEPTION 'ensure_rls stopped enabling RLS for migration-created public tables';
  END IF;
  IF has_function_privilege('anon', 'public.rls_auto_enable()', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.rls_auto_enable()', 'EXECUTE')
     OR has_function_privilege('service_role', 'public.rls_auto_enable()', 'EXECUTE') THEN
    RAISE EXCEPTION 'event trigger function remains directly executable by an API role';
  END IF;
END;
$$;
DROP TABLE public.rls_event_trigger_probe;

DO $$
DECLARE auth_owner oid;
BEGIN
  SELECT oid INTO auth_owner FROM pg_roles WHERE rolname = 'supabase_auth_admin';
  IF pg_get_userbyid((SELECT relowner FROM pg_class WHERE oid = 'auth.sessions'::regclass)) <> 'supabase_auth_admin'
     OR NOT has_table_privilege('postgres', 'auth.sessions', 'SELECT')
     OR NOT has_table_privilege('postgres', 'auth.mfa_factors', 'SELECT')
     OR EXISTS (
       SELECT 1
       FROM pg_class c
       CROSS JOIN LATERAL aclexplode(c.relacl) acl
       WHERE c.oid IN ('auth.sessions'::regclass, 'auth.mfa_factors'::regclass)
         AND acl.grantee = (SELECT oid FROM pg_roles WHERE rolname = 'postgres')
         AND acl.privilege_type = 'SELECT'
         AND acl.is_grantable
     ) THEN
    RAISE EXCEPTION 'fixture does not model postgres SELECT without Auth table ownership or grant option';
  END IF;
  IF auth_owner IS NULL THEN RAISE EXCEPTION 'managed Auth owner role is absent'; END IF;
END;
$$;

INSERT INTO auth.users (id, aud, role, email, encrypted_password,
                        email_confirmed_at, raw_app_meta_data, raw_user_meta_data)
VALUES
  ('a1000000-0000-4000-8000-000000000001', 'authenticated', 'authenticated', 'factor-admin@saha.test', '', now(), '{}', '{}'),
  ('a1000000-0000-4000-8000-000000000002', 'authenticated', 'authenticated', 'factor-other@saha.test', '', now(), '{}', '{}');
INSERT INTO public.platform_roles(user_id, role, grant_reason)
VALUES ('a1000000-0000-4000-8000-000000000001', 'super_admin', 'isolated factor authorization test');
INSERT INTO auth.mfa_factors(id, user_id, factor_type, status) VALUES
  ('b1000000-0000-4000-8000-000000000001', 'a1000000-0000-4000-8000-000000000001', 'totp', 'verified'),
  ('b1000000-0000-4000-8000-000000000002', 'a1000000-0000-4000-8000-000000000001', 'totp', 'verified'),
  ('b1000000-0000-4000-8000-000000000003', 'a1000000-0000-4000-8000-000000000002', 'totp', 'verified'),
  ('b1000000-0000-4000-8000-000000000004', 'a1000000-0000-4000-8000-000000000001', 'totp', 'unverified');
INSERT INTO auth.sessions(id, user_id, factor_id, created_at) VALUES
  ('c1000000-0000-4000-8000-000000000001', 'a1000000-0000-4000-8000-000000000001', 'b1000000-0000-4000-8000-000000000001', now()),
  ('c1000000-0000-4000-8000-000000000002', 'a1000000-0000-4000-8000-000000000001', 'b1000000-0000-4000-8000-000000000002', now()),
  ('c1000000-0000-4000-8000-000000000003', 'a1000000-0000-4000-8000-000000000002', 'b1000000-0000-4000-8000-000000000003', now()),
  ('c1000000-0000-4000-8000-000000000004', 'a1000000-0000-4000-8000-000000000001', 'b1000000-0000-4000-8000-000000000001', now() - interval '13 hours'),
  ('c1000000-0000-4000-8000-000000000005', 'a1000000-0000-4000-8000-000000000001', NULL, now()),
  ('c1000000-0000-4000-8000-000000000006', 'a1000000-0000-4000-8000-000000000001', 'b1000000-0000-4000-8000-000000000004', now());
INSERT INTO app_private.super_admin_approved_factors
  (user_id, factor_id, approved_by, approval_reason)
VALUES ('a1000000-0000-4000-8000-000000000001', 'b1000000-0000-4000-8000-000000000001', 'isolated-test-operator', 'synthetic approved factor');
DO $$
BEGIN
  BEGIN
    INSERT INTO app_private.super_admin_approved_factors
      (user_id, factor_id, approved_by, approval_reason)
    VALUES ('a1000000-0000-4000-8000-000000000001', 'b1000000-0000-4000-8000-000000000002', 'test', 'must not create second active approval');
    RAISE EXCEPTION 'second active approved factor was accepted';
  EXCEPTION WHEN unique_violation THEN NULL;
  END;
END;
$$;

SET LOCAL ROLE authenticated;
DO $$
DECLARE claims jsonb;
BEGIN
  IF current_user <> 'authenticated' OR EXISTS (
    SELECT 1 FROM pg_roles WHERE rolname = current_user AND (rolsuper OR rolbypassrls)
  ) THEN RAISE EXCEPTION 'factor authorization test must use a nonprivileged API role'; END IF;
  claims := jsonb_build_object('sub', 'a1000000-0000-4000-8000-000000000001', 'role', 'authenticated', 'aal', 'aal2', 'session_id', 'c1000000-0000-4000-8000-000000000001', 'iat', extract(epoch FROM now())::bigint);
  PERFORM set_config('request.jwt.claim.sub', claims ->> 'sub', true);
  PERFORM set_config('request.jwt.claims', claims::text, true);
  IF public.touch_current_session() IS NOT TRUE THEN
    RAISE EXCEPTION 'approved-factor session registration failed';
  END IF;
  IF NOT app_private.is_super_admin() THEN
    RAISE EXCEPTION 'approved factor was not accepted';
  END IF;
  IF (SELECT count(*) FROM public.platform_roles WHERE role = 'super_admin') <> 1 THEN
    RAISE EXCEPTION 'approved admin could not read protected role through RLS';
  END IF;

  claims := jsonb_set(claims, '{session_id}', '"c1000000-0000-4000-8000-000000000004"');
  PERFORM set_config('request.jwt.claims', claims::text, true);
  IF public.touch_current_session() OR app_private.is_super_admin() THEN
    RAISE EXCEPTION 'first registration revived an over-age Super Admin Auth session';
  END IF;
  claims := jsonb_set(claims, '{session_id}', '"c1000000-0000-4000-8000-000000000001"');
  PERFORM set_config('request.jwt.claims', claims::text, true);

  claims := jsonb_set(claims, '{aal}', '"aal1"');
  PERFORM set_config('request.jwt.claims', claims::text, true);
  IF app_private.is_super_admin() THEN RAISE EXCEPTION 'AAL1 session was authorized'; END IF;

  claims := jsonb_set(claims, '{aal}', '"aal2"');
  claims := jsonb_set(claims, '{session_id}', '"c1000000-0000-4000-8000-000000000002"');
  PERFORM set_config('request.jwt.claims', claims::text, true);
  IF public.touch_current_session() IS NOT TRUE THEN RAISE EXCEPTION 'unapproved-factor session setup failed'; END IF;
  IF NOT app_private.current_session_is_active('super_admin') THEN
    RAISE EXCEPTION 'unapproved-factor session was not registered for heartbeat';
  END IF;
  IF app_private.is_super_admin() THEN RAISE EXCEPTION 'unapproved factor gained access despite AAL2'; END IF;
  IF (SELECT count(*) FROM public.platform_roles WHERE role = 'super_admin') <> 0 THEN
    RAISE EXCEPTION 'direct PostgREST-style RLS read exposed admin role for unapproved factor';
  END IF;

  claims := jsonb_set(claims, '{session_id}', '"c1000000-0000-4000-8000-000000000005"');
  PERFORM set_config('request.jwt.claims', claims::text, true);
  IF public.touch_current_session() IS NOT TRUE OR app_private.is_super_admin() THEN
    RAISE EXCEPTION 'AAL2 without any session factor gained Super Admin access';
  END IF;

  claims := jsonb_set(claims, '{session_id}', '"c1000000-0000-4000-8000-000000000006"');
  PERFORM set_config('request.jwt.claims', claims::text, true);
  IF public.touch_current_session() IS NOT TRUE OR app_private.is_super_admin() THEN
    RAISE EXCEPTION 'AAL2 with a matching unverified factor gained Super Admin access';
  END IF;

  claims := jsonb_set(claims, '{session_id}', '"c1000000-0000-4000-8000-000000000001"');
  PERFORM set_config('request.jwt.claims', claims::text, true);
  PERFORM set_config('request.jwt.claim.sub', 'a1000000-0000-4000-8000-000000000002', true);
  IF app_private.is_super_admin() OR (SELECT count(*) FROM public.platform_roles WHERE role = 'super_admin') <> 0 THEN
    RAISE EXCEPTION 'mismatched request subject retained Super Admin authorization';
  END IF;
  PERFORM set_config('request.jwt.claim.sub', claims ->> 'sub', true);

  PERFORM set_config('request.jwt.claims', '{"sub":"a1000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal2"}', true);
  IF app_private.is_super_admin() OR app_private.current_session_is_active('super_admin') THEN
    RAISE EXCEPTION 'missing session ID retained Super Admin authorization';
  END IF;
  PERFORM set_config('request.jwt.claims', '{"sub":"a1000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal2","session_id":"not-a-uuid"}', true);
  IF app_private.is_super_admin() OR app_private.current_session_is_active('super_admin') THEN
    RAISE EXCEPTION 'malformed session ID retained Super Admin authorization';
  END IF;
END;
$$;

RESET ROLE;
DELETE FROM app_private.super_admin_approved_factors;
SET LOCAL ROLE authenticated;
DO $$
BEGIN
  PERFORM set_config('request.jwt.claim.sub', 'a1000000-0000-4000-8000-000000000001', true);
  PERFORM set_config('request.jwt.claims', '{"sub":"a1000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal2","session_id":"c1000000-0000-4000-8000-000000000001"}', true);
  IF app_private.is_super_admin() OR (SELECT count(*) FROM public.platform_roles WHERE role = 'super_admin') <> 0 THEN
    RAISE EXCEPTION 'missing approved-factor record did not deny access';
  END IF;
END;
$$;

RESET ROLE;
INSERT INTO app_private.super_admin_approved_factors
  (user_id, factor_id, approved_by, approval_reason, revoked_at, revoked_by, revoke_reason)
VALUES
  ('a1000000-0000-4000-8000-000000000001', 'b1000000-0000-4000-8000-000000000001',
   'isolated-test-operator', 'revoked approval test', now(),
   'isolated-test-operator', 'approval intentionally revoked in isolated test');
SET LOCAL ROLE authenticated;
DO $$
BEGIN
  PERFORM set_config('request.jwt.claim.sub', 'a1000000-0000-4000-8000-000000000001', true);
  PERFORM set_config('request.jwt.claims', '{"sub":"a1000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal2","session_id":"c1000000-0000-4000-8000-000000000001"}', true);
  IF app_private.is_super_admin() OR (SELECT count(*) FROM public.platform_roles WHERE role = 'super_admin') <> 0 THEN
    RAISE EXCEPTION 'revoked approved-factor record retained Super Admin access';
  END IF;
END;
$$;

RESET ROLE;
DELETE FROM app_private.super_admin_approved_factors;
INSERT INTO app_private.super_admin_approved_factors(user_id, factor_id, approved_by, approval_reason)
VALUES ('a1000000-0000-4000-8000-000000000001', 'b1000000-0000-4000-8000-000000000001', 'isolated-test-operator', 'permission failure test');
REVOKE EXECUTE ON FUNCTION app_private.super_admin_factor_matches(uuid, uuid, uuid)
  FROM saha_factor_authorizer;
SET LOCAL ROLE authenticated;
DO $$
BEGIN
  PERFORM set_config('request.jwt.claim.sub', 'a1000000-0000-4000-8000-000000000001', true);
  PERFORM set_config('request.jwt.claims', '{"sub":"a1000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal2","session_id":"c1000000-0000-4000-8000-000000000001"}', true);
  IF app_private.is_super_admin() THEN RAISE EXCEPTION 'factor lookup permission failure did not fail closed'; END IF;
END;
$$;
RESET ROLE;
GRANT EXECUTE ON FUNCTION app_private.super_admin_factor_matches(uuid, uuid, uuid)
  TO saha_factor_authorizer;

DELETE FROM app_private.super_admin_approved_factors;
INSERT INTO app_private.super_admin_approved_factors(user_id, factor_id, approved_by, approval_reason)
VALUES ('a1000000-0000-4000-8000-000000000001', 'b1000000-0000-4000-8000-000000000003', 'isolated-test-operator', 'negative cross-user factor test');
UPDATE auth.sessions SET factor_id = 'b1000000-0000-4000-8000-000000000003'
WHERE id = 'c1000000-0000-4000-8000-000000000001';
SET LOCAL ROLE authenticated;
DO $$
BEGIN
  PERFORM set_config('request.jwt.claim.sub', 'a1000000-0000-4000-8000-000000000001', true);
  PERFORM set_config('request.jwt.claims', '{"sub":"a1000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal2","session_id":"c1000000-0000-4000-8000-000000000001"}', true);
  IF app_private.is_super_admin() THEN RAISE EXCEPTION 'cross-user factor ownership mismatch was accepted'; END IF;
END;
$$;

RESET ROLE;
DELETE FROM app_private.super_admin_approved_factors;
UPDATE auth.sessions SET factor_id = 'b1000000-0000-4000-8000-000000000001'
WHERE id = 'c1000000-0000-4000-8000-000000000001';
INSERT INTO app_private.super_admin_approved_factors(user_id, factor_id, approved_by, approval_reason)
VALUES ('a1000000-0000-4000-8000-000000000001', 'b1000000-0000-4000-8000-000000000001', 'isolated-test-operator', 'approved factor restored for unenrollment test');
DELETE FROM auth.mfa_factors WHERE id = 'b1000000-0000-4000-8000-000000000001';
SET LOCAL ROLE authenticated;
DO $$
BEGIN
  PERFORM set_config('request.jwt.claim.sub', 'a1000000-0000-4000-8000-000000000001', true);
  PERFORM set_config('request.jwt.claims', '{"sub":"a1000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal2","session_id":"c1000000-0000-4000-8000-000000000001"}', true);
  IF app_private.is_super_admin() THEN RAISE EXCEPTION 'unenrolled factor was accepted'; END IF;
END;
$$;

RESET ROLE;
INSERT INTO auth.mfa_factors(id, user_id, factor_type, status)
VALUES ('b1000000-0000-4000-8000-000000000001', 'a1000000-0000-4000-8000-000000000001', 'totp', 'verified');
UPDATE app_private.session_activity SET revoked_at = statement_timestamp()
WHERE session_id = 'c1000000-0000-4000-8000-000000000001';
SET LOCAL ROLE authenticated;
DO $$
BEGIN
  PERFORM set_config('request.jwt.claim.sub', 'a1000000-0000-4000-8000-000000000001', true);
  PERFORM set_config('request.jwt.claims', '{"sub":"a1000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal2","session_id":"c1000000-0000-4000-8000-000000000001"}', true);
  IF public.touch_current_session() OR app_private.is_super_admin() THEN
    RAISE EXCEPTION 'revoked session was refreshed or authorized';
  END IF;
END;
$$;

RESET ROLE;
DELETE FROM auth.sessions WHERE id = 'c1000000-0000-4000-8000-000000000001';
SET LOCAL ROLE authenticated;
DO $$
BEGIN
  -- Same previously issued JWT claims: sign-out/session deletion must fail closed.
  PERFORM set_config('request.jwt.claim.sub', 'a1000000-0000-4000-8000-000000000001', true);
  PERFORM set_config('request.jwt.claims', '{"sub":"a1000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal2","session_id":"c1000000-0000-4000-8000-000000000001"}', true);
  IF app_private.is_super_admin() OR (SELECT count(*) FROM public.platform_roles WHERE role = 'super_admin') <> 0 THEN
    RAISE EXCEPTION 'stale JWT after sign-out retained Super Admin access';
  END IF;
END;
$$;

RESET ROLE;
UPDATE public.platform_roles
SET revoked_at = statement_timestamp(),
    revoked_by = 'a1000000-0000-4000-8000-000000000002',
    revoke_reason = 'isolated role-transition test'
WHERE user_id = 'a1000000-0000-4000-8000-000000000001'
  AND role = 'super_admin' AND revoked_at IS NULL;
INSERT INTO public.platform_roles(user_id, role, grant_reason)
VALUES ('a1000000-0000-4000-8000-000000000002', 'super_admin', 'isolated promotion test');
SET LOCAL ROLE authenticated;
DO $$
BEGIN
  PERFORM set_config('request.jwt.claim.sub', 'a1000000-0000-4000-8000-000000000002', true);
  PERFORM set_config('request.jwt.claims', '{"sub":"a1000000-0000-4000-8000-000000000002","role":"authenticated","aal":"aal2","session_id":"c1000000-0000-4000-8000-000000000003"}', true);
  IF public.touch_current_session() IS NOT TRUE THEN
    RAISE EXCEPTION 'promoted identity session touch did not initialize';
  END IF;
  IF NOT app_private.current_session_is_active('super_admin') THEN
    RAISE EXCEPTION 'promoted identity session activity was not active';
  END IF;
  IF app_private.is_super_admin() THEN
    RAISE EXCEPTION 'role promotion plus AAL2 bypassed approved-factor authorization';
  END IF;

  PERFORM set_config('request.jwt.claim.sub', 'a1000000-0000-4000-8000-000000000001', true);
  PERFORM set_config('request.jwt.claims', '{"sub":"a1000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal2","session_id":"c1000000-0000-4000-8000-000000000002"}', true);
  IF public.touch_current_session() OR app_private.is_super_admin() THEN
    RAISE EXCEPTION 'role downgrade reused old Super Admin session activity';
  END IF;
END;
$$;

RESET ROLE;
UPDATE public.platform_roles
SET revoked_at = statement_timestamp(),
    revoked_by = 'a1000000-0000-4000-8000-000000000002',
    revoke_reason = 'cleanup restriction regression test'
WHERE user_id = 'a1000000-0000-4000-8000-000000000002'
  AND role = 'super_admin' AND revoked_at IS NULL;
DO $$
BEGIN
  BEGIN
    DELETE FROM auth.users
    WHERE id = 'a1000000-0000-4000-8000-000000000002';
    RAISE EXCEPTION 'Auth user deletion ignored the retained revoked platform role';
  EXCEPTION WHEN foreign_key_violation THEN NULL;
  END;
  IF NOT EXISTS (
    SELECT 1 FROM auth.users
    WHERE id = 'a1000000-0000-4000-8000-000000000002'
  ) OR NOT EXISTS (
    SELECT 1 FROM public.platform_roles
    WHERE user_id = 'a1000000-0000-4000-8000-000000000002'
      AND revoked_at IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'cleanup restriction fixture did not preserve its revoked role row';
  END IF;
END;
$$;

SET LOCAL ROLE anon;
DO $$
DECLARE statement text;
BEGIN
  FOREACH statement IN ARRAY ARRAY[
    'SELECT 1 FROM app_private.super_admin_approved_factors',
    'INSERT INTO app_private.super_admin_approved_factors(user_id, factor_id, approved_by, approval_reason) VALUES (''a1000000-0000-4000-8000-000000000001'', ''b1000000-0000-4000-8000-000000000001'', ''anon'', ''must fail'')',
    'UPDATE app_private.super_admin_approved_factors SET approval_reason = ''tampered''',
    'DELETE FROM app_private.super_admin_approved_factors',
    'TRUNCATE app_private.super_admin_approved_factors'
  ] LOOP
    BEGIN
      EXECUTE statement;
      RAISE EXCEPTION 'anon unexpectedly executed registry statement';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
  END LOOP;
END;
$$;
RESET ROLE;

SET LOCAL ROLE authenticated;
DO $$
DECLARE statement text;
BEGIN
  FOREACH statement IN ARRAY ARRAY[
    'SELECT 1 FROM app_private.super_admin_approved_factors',
    'INSERT INTO app_private.super_admin_approved_factors(user_id, factor_id, approved_by, approval_reason) VALUES (''a1000000-0000-4000-8000-000000000001'', ''b1000000-0000-4000-8000-000000000001'', ''authenticated'', ''must fail'')',
    'UPDATE app_private.super_admin_approved_factors SET approval_reason = ''tampered''',
    'DELETE FROM app_private.super_admin_approved_factors',
    'TRUNCATE app_private.super_admin_approved_factors'
  ] LOOP
    BEGIN
      EXECUTE statement;
      RAISE EXCEPTION 'authenticated unexpectedly executed registry statement';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
  END LOOP;
END;
$$;
RESET ROLE;

SET LOCAL ROLE service_role;
DO $$
DECLARE statement text;
BEGIN
  FOREACH statement IN ARRAY ARRAY[
    'SELECT 1 FROM app_private.super_admin_approved_factors',
    'INSERT INTO app_private.super_admin_approved_factors(user_id, factor_id, approved_by, approval_reason) VALUES (''a1000000-0000-4000-8000-000000000001'', ''b1000000-0000-4000-8000-000000000001'', ''service_role'', ''must fail'')',
    'UPDATE app_private.super_admin_approved_factors SET approval_reason = ''tampered''',
    'DELETE FROM app_private.super_admin_approved_factors',
    'TRUNCATE app_private.super_admin_approved_factors'
  ] LOOP
    BEGIN
      EXECUTE statement;
      RAISE EXCEPTION 'service_role unexpectedly executed registry statement';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
  END LOOP;
END;
$$;
RESET ROLE;

DO $$
DECLARE privilege_name text;
BEGIN
  FOREACH privilege_name IN ARRAY ARRAY['SELECT', 'INSERT', 'UPDATE', 'DELETE', 'TRUNCATE', 'REFERENCES', 'TRIGGER'] LOOP
    IF has_table_privilege('anon', 'app_private.super_admin_approved_factors', privilege_name)
       OR has_table_privilege('authenticated', 'app_private.super_admin_approved_factors', privilege_name)
       OR has_table_privilege('service_role', 'app_private.super_admin_approved_factors', privilege_name) THEN
      RAISE EXCEPTION 'client-facing role has % on approved-factor registry', privilege_name;
    END IF;
  END LOOP;
  IF has_table_privilege('saha_factor_authorizer', 'auth.sessions', 'SELECT')
     OR has_table_privilege('saha_factor_authorizer', 'auth.mfa_factors', 'SELECT')
     OR has_schema_privilege('saha_factor_authorizer', 'app_private', 'CREATE')
     OR pg_has_role('postgres', 'saha_factor_authorizer', 'SET')
     OR has_function_privilege('authenticated', 'app_private.super_admin_factor_matches(uuid,uuid,uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'app_private.super_admin_factor_matches(uuid,uuid,uuid)', 'EXECUTE')
     OR has_function_privilege('service_role', 'app_private.super_admin_factor_matches(uuid,uuid,uuid)', 'EXECUTE')
     OR NOT has_function_privilege('saha_factor_authorizer', 'app_private.super_admin_factor_matches(uuid,uuid,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'managed Auth lookup helper has unsafe direct privileges';
  END IF;
  IF has_function_privilege('anon', 'public.touch_current_session()', 'EXECUTE')
     OR has_function_privilege('service_role', 'public.touch_current_session()', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.touch_current_session()', 'EXECUTE')
     OR to_regprocedure('public.touch_current_session(uuid)') IS NOT NULL
     OR to_regprocedure('public.touch_current_session(uuid,uuid,text)') IS NOT NULL THEN
    RAISE EXCEPTION 'public heartbeat wrapper has unsafe grants or caller-controlled parameters';
  END IF;
END;
$$;

SET LOCAL ROLE anon;
DO $$
BEGIN
  BEGIN
    PERFORM public.touch_current_session();
    RAISE EXCEPTION 'anonymous caller executed heartbeat RPC';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END;
$$;
RESET ROLE;

SET LOCAL ROLE service_role;
DO $$
BEGIN
  BEGIN
    PERFORM public.touch_current_session();
    RAISE EXCEPTION 'service_role executed user heartbeat RPC';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END;
$$;
RESET ROLE;
ROLLBACK;
