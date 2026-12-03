-- Run only in a disposable PostgreSQL 17 database after applying the Phase 1 migration.
-- Every fixture is rolled back; run with ON_ERROR_STOP=1 as the test database owner.
BEGIN;

INSERT INTO auth.users (id, aud, role, email, encrypted_password, email_confirmed_at,
                        raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
VALUES
  ('10000000-0000-4000-8000-000000000001', 'authenticated', 'authenticated', 'phase1-owner-a@saha.test', '', now(), '{}', '{}', now(), now()),
  ('10000000-0000-4000-8000-000000000002', 'authenticated', 'authenticated', 'phase1-owner-b@saha.test', '', now(), '{}', '{}', now(), now()),
  ('10000000-0000-4000-8000-000000000003', 'authenticated', 'authenticated', 'phase1-admin@saha.test', '', now(), '{}', '{}', now(), now());

INSERT INTO auth.sessions(id, user_id, created_at) VALUES
  ('40000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000001', now()),
  ('40000000-0000-4000-8000-000000000002', '10000000-0000-4000-8000-000000000002', now() - interval '25 hours'),
  ('40000000-0000-4000-8000-000000000003', '10000000-0000-4000-8000-000000000003', now());

INSERT INTO public.cities(id, market_id, name)
VALUES ('20000000-0000-4000-8000-000000000001', 'IQ', 'Phase 1 Test City');
INSERT INTO public.venues(id, market_id, city_id, display_name, publication_status)
VALUES
  ('30000000-0000-4000-8000-000000000001', 'IQ', '20000000-0000-4000-8000-000000000001', 'Owner A private field', 'draft'),
  ('30000000-0000-4000-8000-000000000002', 'IQ', '20000000-0000-4000-8000-000000000001', 'Owner B private field', 'draft');
INSERT INTO public.venue_memberships(user_id, venue_id, role, grant_reason)
VALUES
  ('10000000-0000-4000-8000-000000000001', '30000000-0000-4000-8000-000000000001', 'venue_admin', 'integration fixture'),
  ('10000000-0000-4000-8000-000000000002', '30000000-0000-4000-8000-000000000002', 'venue_admin', 'integration fixture');
INSERT INTO public.platform_roles(user_id, role, grant_reason)
VALUES ('10000000-0000-4000-8000-000000000003', 'super_admin', 'integration fixture');
INSERT INTO app_private.super_admin_recovery_codes(user_id, code_hash)
VALUES ('10000000-0000-4000-8000-000000000003', repeat('a', 64));

DO $$
BEGIN
  IF (SELECT count(*) FROM public.profiles
      WHERE user_id IN ('10000000-0000-4000-8000-000000000001',
                        '10000000-0000-4000-8000-000000000002',
                        '10000000-0000-4000-8000-000000000003')) <> 3 THEN
    RAISE EXCEPTION 'Auth user profile synchronization trigger failed';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.audit_events
    WHERE action = 'venue_membership.granted' AND venue_id = '30000000-0000-4000-8000-000000000001'
      AND actor_role = 'system' AND operation_id IS NOT NULL) THEN
    RAISE EXCEPTION 'membership audit trigger metadata is incomplete';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_class c
    WHERE c.oid = 'public.platform_roles'::regclass AND c.relrowsecurity) THEN
    RAISE EXCEPTION 'platform_roles RLS is not enabled';
  END IF;
  IF has_table_privilege('anon', 'public.platform_roles', 'TRUNCATE')
     OR has_table_privilege('authenticated', 'public.platform_roles', 'TRUNCATE')
     OR has_table_privilege('service_role', 'public.platform_roles', 'TRUNCATE') THEN
    RAISE EXCEPTION 'unexpected TRUNCATE privilege on platform_roles';
  END IF;
  IF has_table_privilege('service_role', 'public.platform_roles', 'SELECT')
     OR has_table_privilege('service_role', 'public.venue_memberships', 'INSERT')
     OR has_table_privilege('authenticated', 'public.audit_events', 'INSERT')
     OR has_table_privilege('anon', 'public.profiles', 'SELECT') THEN
    RAISE EXCEPTION 'unexpected direct API-role table privilege';
  END IF;
  IF has_function_privilege('anon', 'public.consume_super_admin_recovery_code(text)', 'EXECUTE')
     OR has_function_privilege('service_role', 'public.consume_super_admin_recovery_code(text)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.consume_super_admin_recovery_code(text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'unexpected recovery RPC grants';
  END IF;
  IF has_column_privilege('authenticated', 'public.profiles', 'phone_e164', 'UPDATE')
     OR has_column_privilege('authenticated', 'public.profiles', 'phone_verified_at', 'UPDATE') THEN
    RAISE EXCEPTION 'client can edit auth-owned phone verification fields';
  END IF;
  IF EXISTS (
    SELECT 1 FROM pg_default_acl d
    CROSS JOIN LATERAL aclexplode(d.defaclacl) a
    LEFT JOIN pg_roles r ON r.oid = a.grantee
    WHERE d.defaclrole = 'postgres'::regrole
      AND d.defaclnamespace = 'public'::regnamespace
      AND (a.grantee = 0 OR r.rolname IN ('anon', 'authenticated', 'service_role'))
  ) THEN
    RAISE EXCEPTION 'API roles retain permissive postgres default ACLs for public objects';
  END IF;
  BEGIN
    INSERT INTO public.venues(market_id, city_id, display_name)
    VALUES ('TR', '20000000-0000-4000-8000-000000000001', 'invalid cross-market field');
    RAISE EXCEPTION 'cross-market city/field constraint was bypassed';
  EXCEPTION WHEN foreign_key_violation THEN NULL;
  END;
END;
$$;

SET LOCAL ROLE authenticated;
DO $$
DECLARE visible_count bigint;
BEGIN
  IF current_user <> 'authenticated' OR EXISTS (
    SELECT 1 FROM pg_roles WHERE rolname = current_user AND (rolsuper OR rolbypassrls)
  ) THEN RAISE EXCEPTION 'owner RLS test did not use a nonprivileged role'; END IF;
  PERFORM set_config('request.jwt.claim.sub', '10000000-0000-4000-8000-000000000001', true);
  PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', '10000000-0000-4000-8000-000000000001', 'role', 'authenticated', 'aal', 'aal1', 'session_id', '40000000-0000-4000-8000-000000000001', 'iat', extract(epoch FROM now())::bigint)::text, true);
  IF app_private.touch_current_session() IS DISTINCT FROM true THEN RAISE EXCEPTION 'owner session registration failed'; END IF;
  SELECT count(*) INTO visible_count FROM public.venue_memberships;
  IF visible_count <> 1 THEN RAISE EXCEPTION 'owner membership scope leaked or failed'; END IF;
  SELECT count(*) INTO visible_count FROM public.venues WHERE publication_status = 'draft';
  IF visible_count <> 1 THEN RAISE EXCEPTION 'owner can read another owner field or cannot read own field'; END IF;
  IF app_private.is_super_admin() THEN RAISE EXCEPTION 'AAL1 owner escalated to Super Admin'; END IF;
  IF has_table_privilege(current_user, 'public.venue_memberships', 'INSERT') THEN
    RAISE EXCEPTION 'authenticated client can grant venue membership';
  END IF;
  BEGIN
    INSERT INTO public.venue_memberships(user_id, venue_id, role, grant_reason)
    VALUES ('10000000-0000-4000-8000-000000000001',
      '30000000-0000-4000-8000-000000000002', 'venue_admin', 'unauthorized');
    RAISE EXCEPTION 'owner inserted a second field membership';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END;
$$;

RESET ROLE;
SET LOCAL ROLE authenticated;
DO $$
BEGIN
  PERFORM set_config('request.jwt.claim.sub', '10000000-0000-4000-8000-000000000002', true);
  PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', '10000000-0000-4000-8000-000000000002', 'role', 'authenticated', 'aal', 'aal1', 'session_id', '40000000-0000-4000-8000-000000000002', 'iat', extract(epoch FROM now())::bigint)::text, true);
  IF app_private.touch_current_session() IS NOT FALSE THEN
    RAISE EXCEPTION 'old Auth session received a new owner lifetime from refreshed JWT';
  END IF;
END;
$$;
RESET ROLE;
UPDATE app_private.session_activity SET last_seen_at = statement_timestamp() - interval '25 hours'
WHERE session_id = '40000000-0000-4000-8000-000000000001';
SET LOCAL ROLE authenticated;
DO $$
BEGIN
  PERFORM set_config('request.jwt.claim.sub', '10000000-0000-4000-8000-000000000001', true);
  PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', '10000000-0000-4000-8000-000000000001', 'role', 'authenticated', 'aal', 'aal1', 'session_id', '40000000-0000-4000-8000-000000000001', 'iat', extract(epoch FROM now())::bigint)::text, true);
  IF app_private.touch_current_session() IS NOT FALSE THEN
    RAISE EXCEPTION 'expired owner session was revived by activity touch';
  END IF;
  IF (SELECT count(*) FROM public.venues WHERE publication_status = 'draft') <> 0 THEN
    RAISE EXCEPTION 'expired session retained private field access';
  END IF;
END;
$$;

RESET ROLE;
SET LOCAL ROLE anon;
DO $$
DECLARE visible_count bigint;
BEGIN
  IF current_user <> 'anon' OR EXISTS (
    SELECT 1 FROM pg_roles WHERE rolname = current_user AND (rolsuper OR rolbypassrls)
  ) THEN RAISE EXCEPTION 'anon RLS test did not use a nonprivileged role'; END IF;
  PERFORM set_config('request.jwt.claim.sub', '', true);
  PERFORM set_config('request.jwt.claim.role', 'anon', true);
  PERFORM set_config('request.jwt.claims', '{"role":"anon"}', true);
  SELECT count(*) INTO visible_count FROM public.venues WHERE publication_status = 'draft';
  IF visible_count <> 0 THEN RAISE EXCEPTION 'anonymous user read a private draft field'; END IF;
END;
$$;

RESET ROLE;
SET LOCAL ROLE authenticated;
DO $$
DECLARE visible_count bigint;
BEGIN
  PERFORM set_config('request.jwt.claim.sub', '10000000-0000-4000-8000-000000000003', true);
  PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', '10000000-0000-4000-8000-000000000003', 'role', 'authenticated', 'aal', 'aal1', 'session_id', '40000000-0000-4000-8000-000000000003', 'iat', extract(epoch FROM now())::bigint)::text, true);
  IF app_private.touch_current_session() IS NOT TRUE THEN
    RAISE EXCEPTION 'AAL1 admin session was not tracked with admin limits';
  END IF;
  IF app_private.is_super_admin() THEN RAISE EXCEPTION 'AAL1 session gained admin access'; END IF;
  IF public.consume_super_admin_recovery_code(repeat('a', 64)) IS NOT TRUE THEN
    RAISE EXCEPTION 'valid recovery code was not consumed';
  END IF;
  IF public.consume_super_admin_recovery_code(repeat('a', 64)) IS NOT FALSE THEN
    RAISE EXCEPTION 'replayed recovery code was accepted';
  END IF;
  IF public.begin_super_admin_factor_enrollment() <> 'recovery' THEN
    RAISE EXCEPTION 'recovery did not create a one-time enrollment grant';
  END IF;
  IF public.record_super_admin_factor_enrollment('50000000-0000-4000-8000-000000000001') IS NOT TRUE
     OR public.authorize_super_admin_factor_verification('50000000-0000-4000-8000-000000000001') IS NOT TRUE THEN
    RAISE EXCEPTION 'factor grant was not bound to the enrolled factor';
  END IF;
  IF public.begin_super_admin_factor_enrollment() IS NOT NULL THEN
    RAISE EXCEPTION 'enrollment grant was reusable';
  END IF;
  IF app_private.is_super_admin() THEN RAISE EXCEPTION 'recovery code granted AAL2 access'; END IF;
  PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', '10000000-0000-4000-8000-000000000003', 'role', 'authenticated', 'aal', 'aal2', 'session_id', '40000000-0000-4000-8000-000000000003', 'iat', extract(epoch FROM now())::bigint)::text, true);
  IF app_private.touch_current_session() IS DISTINCT FROM true THEN RAISE EXCEPTION 'Super Admin session registration failed'; END IF;
  IF public.complete_super_admin_factor_enrollment('50000000-0000-4000-8000-000000000001') IS NOT TRUE
     OR public.authorize_super_admin_factor_verification('50000000-0000-4000-8000-000000000001') IS NOT FALSE THEN
    RAISE EXCEPTION 'verified factor completion or authorization invalidation failed';
  END IF;
  IF public.replace_super_admin_recovery_codes(ARRAY(
    SELECT lpad(to_hex(n), 64, '0') FROM generate_series(1, 10) n
  )) <> 10 THEN RAISE EXCEPTION 'ten recovery codes were not generated'; END IF;
  BEGIN
    PERFORM public.replace_super_admin_recovery_codes(ARRAY(SELECT repeat('a', 64) FROM generate_series(1, 10)));
    RAISE EXCEPTION 'duplicate recovery hashes were accepted';
  EXCEPTION WHEN invalid_parameter_value THEN NULL;
  END;
  PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', '10000000-0000-4000-8000-000000000003', 'role', 'authenticated', 'aal', 'aal1', 'session_id', '40000000-0000-4000-8000-000000000003', 'iat', extract(epoch FROM now())::bigint)::text, true);
  FOR visible_count IN 1..5 LOOP
    IF public.consume_super_admin_recovery_code(repeat('b', 64)) IS NOT FALSE THEN
      RAISE EXCEPTION 'invalid recovery code was accepted';
    END IF;
  END LOOP;
END;
$$;

RESET ROLE;
DO $$
BEGIN
  IF (SELECT count(*) FROM app_private.super_admin_recovery_codes
      WHERE user_id = '10000000-0000-4000-8000-000000000003' AND used_at IS NULL) <> 10 THEN
    RAISE EXCEPTION 'recovery code replacement did not preserve exactly ten unused codes';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.audit_events WHERE action = 'super_admin.recovery_code.rate_limited') THEN
    RAISE EXCEPTION 'recovery attempt rate limit was not audited';
  END IF;
END;
$$;
UPDATE app_private.session_activity SET last_seen_at = statement_timestamp() - interval '16 minutes'
WHERE session_id = '40000000-0000-4000-8000-000000000003';
SET LOCAL ROLE authenticated;
DO $$
BEGIN
  PERFORM set_config('request.jwt.claim.sub', '10000000-0000-4000-8000-000000000003', true);
  PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', '10000000-0000-4000-8000-000000000003', 'role', 'authenticated', 'aal', 'aal2', 'session_id', '40000000-0000-4000-8000-000000000003', 'iat', extract(epoch FROM now())::bigint)::text, true);
  IF app_private.touch_current_session() IS NOT FALSE OR app_private.is_super_admin() THEN
    RAISE EXCEPTION 'expired Super Admin session was revived';
  END IF;
END;
$$;
RESET ROLE;
DO $$
BEGIN
  IF (SELECT count(*) FROM app_private.super_admin_recovery_attempts
      WHERE user_id = '10000000-0000-4000-8000-000000000003') < 2 THEN
    RAISE EXCEPTION 'failed/replayed attempts were not recorded';
  END IF;
END;
$$;
ROLLBACK;
