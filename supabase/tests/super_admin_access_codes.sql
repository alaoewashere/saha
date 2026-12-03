-- Run after the complete 202611 migration chain on isolated PostgreSQL 17.
-- All fixtures roll back; the test codes are disposable synthetic values.
BEGIN;

INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at)
VALUES
 ('e1000000-0000-4000-8000-000000000001','authenticated','authenticated','code-admin@saha.test','',now()),
 ('e1000000-0000-4000-8000-000000000002','authenticated','authenticated','code-successor@saha.test','',now()),
 ('e1000000-0000-4000-8000-000000000003','authenticated','authenticated','code-attacker@saha.test','',now());
INSERT INTO auth.sessions(id,user_id,created_at) VALUES
 ('e2000000-0000-4000-8000-000000000001','e1000000-0000-4000-8000-000000000001',now()),
 ('e2000000-0000-4000-8000-000000000011','e1000000-0000-4000-8000-000000000001',now()),
 ('e2000000-0000-4000-8000-000000000002','e1000000-0000-4000-8000-000000000002',now()),
 ('e2000000-0000-4000-8000-000000000012','e1000000-0000-4000-8000-000000000002',now()),
 ('e2000000-0000-4000-8000-000000000003','e1000000-0000-4000-8000-000000000003',now());
INSERT INTO public.platform_roles(user_id,role,grant_reason)
VALUES ('e1000000-0000-4000-8000-000000000001','super_admin','access-code test fixture');

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',true);
SELECT set_config('request.jwt.claims',jsonb_build_object(
 'sub','e1000000-0000-4000-8000-000000000001','role','authenticated','aal','aal1',
 'session_id','e2000000-0000-4000-8000-000000000001',
 'auth_time',extract(epoch FROM now())::bigint)::text,true);
DO $$
DECLARE visible_count bigint; bootstrapped boolean;
BEGIN
  IF public.touch_current_session() IS DISTINCT FROM true THEN RAISE EXCEPTION 'admin session heartbeat failed'; END IF;
  SELECT count(*) INTO visible_count FROM public.platform_roles;
  IF visible_count <> 0 THEN RAISE EXCEPTION 'password-only Super Admin access was granted'; END IF;
  bootstrapped := public.bootstrap_super_admin_access_codes(ARRAY[
    repeat('A',43), repeat('B',43), repeat('C',43)
  ]);
  IF bootstrapped IS DISTINCT FROM true THEN RAISE EXCEPTION 'single-use initial code bootstrap failed'; END IF;
  IF public.bootstrap_super_admin_access_codes(ARRAY[
    repeat('D',43), repeat('E',43), repeat('F',43)
  ]) IS DISTINCT FROM false THEN RAISE EXCEPTION 'bootstrap was reusable'; END IF;
  IF public.verify_super_admin_access_code(repeat('Z',43)) IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'incorrect code was accepted';
  END IF;
END $$;

-- Five invalid attempts lock the account even when a second Auth session is used.
DO $$ DECLARE i integer;
BEGIN
  FOR i IN 1..4 LOOP
    IF public.verify_super_admin_access_code(repeat('Z',43)) IS DISTINCT FROM false THEN
      RAISE EXCEPTION 'invalid code was accepted during throttling test';
    END IF;
  END LOOP;
END $$;
RESET ROLE;
DO $$ BEGIN
  IF (SELECT failed_attempts FROM app_private.super_admin_access_code_attempts
      WHERE user_id='e1000000-0000-4000-8000-000000000001') <> 5
     OR (SELECT locked_until FROM app_private.super_admin_access_code_attempts
         WHERE user_id='e1000000-0000-4000-8000-000000000001') <= now() THEN
    RAISE EXCEPTION 'code brute-force lockout was not recorded';
  END IF;
END $$;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',jsonb_build_object(
 'sub','e1000000-0000-4000-8000-000000000001','role','authenticated','aal','aal1',
 'session_id','e2000000-0000-4000-8000-000000000001',
 'auth_time',extract(epoch FROM now())::bigint)::text,true);
DO $$ BEGIN
  IF public.verify_super_admin_access_code(repeat('A',43)) IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'correct code bypassed an active brute-force lock';
  END IF;
END $$;
RESET ROLE;
DELETE FROM app_private.super_admin_access_code_attempts
WHERE user_id='e1000000-0000-4000-8000-000000000001';

SET LOCAL ROLE authenticated;
DO $$ DECLARE visible_count bigint;
BEGIN
  IF public.verify_super_admin_access_code(repeat('A',43)) IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'valid code was not accepted at AAL1';
  END IF;
  SELECT count(*) INTO visible_count FROM public.platform_roles;
  IF visible_count <> 1 THEN RAISE EXCEPTION 'valid code did not authorize the bound session'; END IF;

  PERFORM set_config('request.jwt.claims',jsonb_build_object(
   'sub','e1000000-0000-4000-8000-000000000001','role','authenticated','aal','aal1',
   'session_id','e2000000-0000-4000-8000-000000000011',
   'auth_time',extract(epoch FROM now())::bigint)::text,true);
  IF public.touch_current_session() IS DISTINCT FROM true THEN RAISE EXCEPTION 'second Auth session heartbeat failed'; END IF;
  SELECT count(*) INTO visible_count FROM public.platform_roles;
  IF visible_count <> 0 THEN RAISE EXCEPTION 'code authorization leaked to another Auth session'; END IF;
END $$;
RESET ROLE;
UPDATE app_private.super_admin_access_code_sessions
SET verified_at=now()-interval '13 hours', expires_at=now()-interval '1 second'
WHERE user_id='e1000000-0000-4000-8000-000000000001'
  AND auth_session_id='e2000000-0000-4000-8000-000000000001' AND revoked_at IS NULL;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',jsonb_build_object(
 'sub','e1000000-0000-4000-8000-000000000001','role','authenticated','aal','aal1',
 'session_id','e2000000-0000-4000-8000-000000000001',
 'auth_time',extract(epoch FROM now())::bigint)::text,true);
DO $$ DECLARE visible_count bigint;
BEGIN
  SELECT count(*) INTO visible_count FROM public.platform_roles;
  IF visible_count <> 0 THEN RAISE EXCEPTION 'expired code session remained authorized'; END IF;
  IF public.verify_super_admin_access_code(repeat('B',43)) IS DISTINCT FROM true THEN RAISE EXCEPTION 'valid code re-verification failed'; END IF;
  IF public.revoke_current_super_admin_access_code_session() IS DISTINCT FROM true THEN RAISE EXCEPTION 'logout revocation RPC failed'; END IF;
  SELECT count(*) INTO visible_count FROM public.platform_roles;
  IF visible_count <> 0 THEN RAISE EXCEPTION 'logout failed to revoke code authorization'; END IF;
  IF public.verify_super_admin_access_code(repeat('C',43)) IS DISTINCT FROM true THEN RAISE EXCEPTION 'third initial code was not accepted'; END IF;
END $$;
RESET ROLE;

SET LOCAL ROLE authenticated;
DO $$ DECLARE visible_count bigint;
BEGIN
  PERFORM set_config('request.jwt.claims',jsonb_build_object(
   'sub','e1000000-0000-4000-8000-000000000001','role','authenticated','aal','aal1',
   'session_id','e2000000-0000-4000-8000-000000000001',
   'auth_time',extract(epoch FROM now())::bigint)::text,true);
  IF public.verify_super_admin_access_code(repeat('A',43)) IS DISTINCT FROM true THEN RAISE EXCEPTION 'rotation setup code failed'; END IF;
  IF public.rotate_super_admin_access_codes(ARRAY[repeat('G',43),repeat('H',43),repeat('I',43)]) IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'authorized code rotation failed';
  END IF;
  SELECT count(*) INTO visible_count FROM public.platform_roles;
  IF visible_count <> 0 THEN RAISE EXCEPTION 'rotation left a prior authorization session active'; END IF;
  IF public.verify_super_admin_access_code(repeat('A',43)) IS DISTINCT FROM false THEN RAISE EXCEPTION 'old code survived rotation'; END IF;
  IF public.verify_super_admin_access_code(repeat('G',43)) IS DISTINCT FROM true THEN RAISE EXCEPTION 'new code failed after rotation'; END IF;
END $$;

-- An authorized admin prepares successor-owned codes; the successor proves
-- ownership from a normal customer session, but gets no admin RLS access yet.
DO $$ DECLARE visible_count bigint;
BEGIN
  IF public.prepare_super_admin_successor_access_codes(
    'e1000000-0000-4000-8000-000000000002',
    ARRAY[repeat('J',43),repeat('K',43),repeat('L',43)]
  ) IS DISTINCT FROM true THEN RAISE EXCEPTION 'successor code preparation failed'; END IF;
  IF public.prepare_super_admin_successor_access_codes(
    'e1000000-0000-4000-8000-000000000002',
    ARRAY[repeat('M',43),repeat('N',43),repeat('O',43)]
  ) IS DISTINCT FROM true THEN RAISE EXCEPTION 'successor code replacement after lost one-time response failed'; END IF;
END $$;
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',jsonb_build_object(
 'sub','e1000000-0000-4000-8000-000000000002','role','authenticated','aal','aal1',
 'session_id','e2000000-0000-4000-8000-000000000002',
 'auth_time',extract(epoch FROM now())::bigint)::text,true);
DO $$ DECLARE visible_count bigint;
BEGIN
  IF public.touch_current_session() IS DISTINCT FROM true THEN RAISE EXCEPTION 'successor session heartbeat failed'; END IF;
  IF public.verify_super_admin_access_code(repeat('J',43)) IS DISTINCT FROM false THEN RAISE EXCEPTION 'replaced successor code remained valid'; END IF;
  IF public.verify_super_admin_access_code(repeat('M',43)) IS DISTINCT FROM true THEN RAISE EXCEPTION 'replacement successor code proof failed'; END IF;
  SELECT count(*) INTO visible_count FROM public.platform_roles;
  IF visible_count <> 0 THEN RAISE EXCEPTION 'successor preparation granted admin access before handover'; END IF;
END $$;
RESET ROLE;

-- A different authenticated account cannot spend the administrator's code.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',jsonb_build_object(
 'sub','e1000000-0000-4000-8000-000000000003','role','authenticated','aal','aal1',
 'session_id','e2000000-0000-4000-8000-000000000003',
 'auth_time',extract(epoch FROM now())::bigint)::text,true);
DO $$ DECLARE visible_count bigint;
BEGIN
  IF public.touch_current_session() IS DISTINCT FROM true THEN RAISE EXCEPTION 'attacker session heartbeat failed'; END IF;
  IF public.verify_super_admin_access_code(repeat('A',43)) IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'another user used the Super Admin access code';
  END IF;
  SELECT count(*) INTO visible_count FROM public.platform_roles;
  IF visible_count <> 0 THEN RAISE EXCEPTION 'access-code authorization crossed user boundary'; END IF;
END $$;
RESET ROLE;
DELETE FROM app_private.super_admin_access_code_attempts
WHERE user_id='e1000000-0000-4000-8000-000000000003';

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',jsonb_build_object(
 'sub','e1000000-0000-4000-8000-000000000001','role','authenticated','aal','aal1',
 'session_id','e2000000-0000-4000-8000-000000000001',
 'auth_time',extract(epoch FROM now())::bigint)::text,true);
SELECT set_config('request.jwt.claim.role','authenticated',true);
RESET ROLE;
SELECT app_private.prepare_super_admin_identity_retirement(
 'e3000000-0000-4000-8000-000000000001',
 'e1000000-0000-4000-8000-000000000001',
 'e1000000-0000-4000-8000-000000000002',
 'approved access-code handover test','local-test-evidence'
);

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',jsonb_build_object(
 'sub','e1000000-0000-4000-8000-000000000001','role','authenticated','aal','aal1',
 'session_id','e2000000-0000-4000-8000-000000000001',
 'auth_time',extract(epoch FROM now())::bigint)::text,true);
DO $$ DECLARE visible_count bigint;
BEGIN
  SELECT count(*) INTO visible_count FROM public.platform_roles;
  IF visible_count <> 0 THEN RAISE EXCEPTION 'revoked Super Admin role retained authorization'; END IF;
END $$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',jsonb_build_object(
 'sub','e1000000-0000-4000-8000-000000000002','role','authenticated','aal','aal1',
 'session_id','e2000000-0000-4000-8000-000000000002',
 'auth_time',extract(epoch FROM now())::bigint)::text,true);
DO $$ DECLARE visible_count bigint;
BEGIN
  IF public.touch_current_session() IS DISTINCT FROM false THEN RAISE EXCEPTION 'old pre-handover Auth session remained active'; END IF;
  PERFORM set_config('request.jwt.claims',jsonb_build_object(
   'sub','e1000000-0000-4000-8000-000000000002','role','authenticated','aal','aal1',
   'session_id','e2000000-0000-4000-8000-000000000012',
   'auth_time',extract(epoch FROM now())::bigint)::text,true);
  IF public.touch_current_session() IS DISTINCT FROM true THEN RAISE EXCEPTION 'fresh successor session heartbeat failed'; END IF;
  IF public.verify_super_admin_access_code(repeat('M',43)) IS DISTINCT FROM true THEN RAISE EXCEPTION 'successor re-verification failed'; END IF;
  SELECT count(*) INTO visible_count FROM public.platform_roles;
  IF visible_count <> 1 THEN RAISE EXCEPTION 'handover failed to authorize the verified successor'; END IF;
  IF has_table_privilege(current_user,'app_private.super_admin_access_code_sets','SELECT')
     OR has_table_privilege(current_user,'app_private.super_admin_access_code_sessions','SELECT') THEN
    RAISE EXCEPTION 'authenticated role can read code verifiers or sessions';
  END IF;
END $$;
RESET ROLE;
DO $$ BEGIN
  IF (SELECT count(*) FROM public.platform_roles WHERE role='super_admin' AND revoked_at IS NULL) <> 1
     OR NOT EXISTS (SELECT 1 FROM app_private.super_admin_access_code_sessions
       WHERE user_id='e1000000-0000-4000-8000-000000000002'
         AND auth_session_id='e2000000-0000-4000-8000-000000000012'
         AND purpose='admin' AND revoked_at IS NULL)
     OR EXISTS (SELECT 1 FROM app_private.super_admin_access_code_sessions
       WHERE user_id='e1000000-0000-4000-8000-000000000001' AND revoked_at IS NULL) THEN
    RAISE EXCEPTION 'handover did not preserve sole-role and session invariants';
  END IF;
END $$;
ROLLBACK;
