-- Run on an isolated PostgreSQL 17 database after migrations 001-005.
-- Models hosted PostgREST's observed JSON-only subject claim. All data rolls back.
BEGIN;

INSERT INTO auth.users (id, aud, role, email, encrypted_password, email_confirmed_at)
VALUES
  ('e1000000-0000-4000-8000-000000000001', 'authenticated', 'authenticated', 'json-customer@saha.test', '', now()),
  ('e1000000-0000-4000-8000-000000000002', 'authenticated', 'authenticated', 'json-owner@saha.test', '', now()),
  ('e1000000-0000-4000-8000-000000000003', 'authenticated', 'authenticated', 'json-admin@saha.test', '', now());

INSERT INTO auth.mfa_factors (id, user_id, factor_type, status)
VALUES
  ('e2000000-0000-4000-8000-000000000001', 'e1000000-0000-4000-8000-000000000003', 'totp', 'verified'),
  ('e2000000-0000-4000-8000-000000000002', 'e1000000-0000-4000-8000-000000000003', 'totp', 'verified');

INSERT INTO auth.sessions (id, user_id, factor_id, created_at)
VALUES
  ('e3000000-0000-4000-8000-000000000001', 'e1000000-0000-4000-8000-000000000001', NULL, now()),
  ('e3000000-0000-4000-8000-000000000002', 'e1000000-0000-4000-8000-000000000002', NULL, now()),
  ('e3000000-0000-4000-8000-000000000003', 'e1000000-0000-4000-8000-000000000003', 'e2000000-0000-4000-8000-000000000001', now()),
  ('e3000000-0000-4000-8000-000000000004', 'e1000000-0000-4000-8000-000000000003', 'e2000000-0000-4000-8000-000000000002', now());

INSERT INTO public.platform_roles (user_id, role, grant_reason)
VALUES ('e1000000-0000-4000-8000-000000000003', 'super_admin', 'isolated JSON subject test');
INSERT INTO app_private.super_admin_approved_factors
  (user_id, factor_id, approved_by, approval_reason)
VALUES ('e1000000-0000-4000-8000-000000000003', 'e2000000-0000-4000-8000-000000000001', 'isolated-test', 'approved JSON subject factor');
INSERT INTO public.cities (id, market_id, name)
VALUES ('e4000000-0000-4000-8000-000000000001', 'IQ', 'JSON Subject Test City');
INSERT INTO public.venues (id, market_id, city_id, display_name, publication_status)
VALUES
  ('e5000000-0000-4000-8000-000000000001', 'IQ', 'e4000000-0000-4000-8000-000000000001', 'JSON owner field', 'draft'),
  ('e5000000-0000-4000-8000-000000000002', 'IQ', 'e4000000-0000-4000-8000-000000000001', 'Other field', 'draft');
INSERT INTO public.venue_memberships (user_id, venue_id, role, grant_reason)
VALUES ('e1000000-0000-4000-8000-000000000002', 'e5000000-0000-4000-8000-000000000001', 'venue_admin', 'JSON subject test');

SET LOCAL ROLE authenticated;
DO $$
DECLARE actor uuid; visible_profiles bigint;
BEGIN
  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
  PERFORM set_config('request.jwt.claim.sub', '', true);
  PERFORM set_config('request.jwt.claims', '{"sub":"e1000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal1","session_id":"e3000000-0000-4000-8000-000000000001"}', true);

  actor := app_private.current_actor_id();
  IF actor IS DISTINCT FROM 'e1000000-0000-4000-8000-000000000001'::uuid THEN
    RAISE EXCEPTION 'JSON-only authenticated subject did not resolve';
  END IF;
  IF app_private.current_actor_role() <> 'customer' THEN
    RAISE EXCEPTION 'JSON-only customer role did not resolve';
  END IF;
  IF public.touch_current_session() IS NOT TRUE THEN
    RAISE EXCEPTION 'JSON-only customer session heartbeat returned false';
  END IF;
  IF NOT app_private.current_session_is_active('customer') THEN
    RAISE EXCEPTION 'JSON-only customer session was not active';
  END IF;
  SELECT count(*) INTO visible_profiles FROM public.profiles;
  IF visible_profiles <> 1 THEN
    RAISE EXCEPTION 'JSON-only customer RLS did not remain self-scoped';
  END IF;

  -- A stale/contradictory legacy GUC is never allowed to override JSON claims.
  PERFORM set_config('request.jwt.claim.sub', 'e1000000-0000-4000-8000-000000000002', true);
  IF app_private.current_actor_id() IS NOT NULL
     OR public.touch_current_session() IS NOT FALSE
     OR app_private.current_session_is_active('customer') THEN
    RAISE EXCEPTION 'mismatched individual and JSON subjects did not fail closed';
  END IF;

  PERFORM set_config('request.jwt.claim.sub', '', true);
  PERFORM set_config('request.jwt.claims', '{"role":"authenticated","aal":"aal1","session_id":"e3000000-0000-4000-8000-000000000001"}', true);
  IF app_private.current_actor_id() IS NOT NULL THEN
    RAISE EXCEPTION 'missing JSON subject resolved an actor';
  END IF;

  PERFORM set_config('request.jwt.claims', 'not-json', true);
  IF app_private.current_actor_id() IS NOT NULL
     OR public.touch_current_session() IS NOT FALSE THEN
    RAISE EXCEPTION 'malformed JSON claims did not fail closed';
  END IF;

  PERFORM set_config('request.jwt.claims', '{"sub":"not-a-uuid","role":"authenticated"}', true);
  IF app_private.current_actor_id() IS NOT NULL THEN
    RAISE EXCEPTION 'malformed subject UUID resolved an actor';
  END IF;

  PERFORM set_config('request.jwt.claims', '{"sub":"e1000000-0000-4000-8000-000000000001","role":"anon"}', true);
  IF app_private.current_actor_id() IS NOT NULL THEN
    RAISE EXCEPTION 'non-authenticated JWT role resolved an actor';
  END IF;

  PERFORM set_config('request.jwt.claims', '{"sub":"e1000000-0000-4000-8000-000000000001","role":"authenticated","session_id":"e3000000-0000-4000-8000-000000000001"}', true);
  PERFORM set_config('request.jwt.claim.role', 'anon', true);
  IF app_private.current_actor_id() IS NOT NULL THEN
    RAISE EXCEPTION 'request-role conflict did not fail closed';
  END IF;

  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
  PERFORM set_config('request.jwt.claim.sub', 'e1000000-0000-4000-8000-000000000002', true);
  IF app_private.current_actor_id() IS NOT NULL THEN
    RAISE EXCEPTION 'mismatched subject remained accepted after malformed-claim probes';
  END IF;

  PERFORM set_config('request.jwt.claim.sub', '', true);
  PERFORM set_config('request.jwt.claims', '{"sub":"e1000000-0000-4000-8000-000000000002","role":"authenticated","aal":"aal1","session_id":"e3000000-0000-4000-8000-000000000002"}', true);
  IF app_private.current_actor_role() <> 'venue_admin' THEN
    RAISE EXCEPTION 'JSON-only Venue Owner role did not resolve';
  END IF;
  IF public.touch_current_session() IS NOT TRUE THEN
    RAISE EXCEPTION 'JSON-only Venue Owner session heartbeat returned false';
  END IF;
  IF NOT app_private.owns_venue('e5000000-0000-4000-8000-000000000001'::uuid) THEN
    RAISE EXCEPTION 'JSON-only Venue Owner cannot access assigned field';
  END IF;
  IF app_private.owns_venue('e5000000-0000-4000-8000-000000000002'::uuid) THEN
    RAISE EXCEPTION 'JSON-only Venue Owner can access another field';
  END IF;

  PERFORM set_config('request.jwt.claims', '{"sub":"e1000000-0000-4000-8000-000000000003","role":"authenticated","aal":"aal1","session_id":"e3000000-0000-4000-8000-000000000003"}', true);
  IF public.touch_current_session() IS NOT TRUE OR app_private.is_super_admin() THEN
    RAISE EXCEPTION 'AAL1 Super Admin was accepted or could not register its session';
  END IF;

  PERFORM set_config('request.jwt.claims', '{"sub":"e1000000-0000-4000-8000-000000000003","role":"authenticated","aal":"aal2","session_id":"e3000000-0000-4000-8000-000000000003"}', true);
  IF public.touch_current_session() IS NOT TRUE OR NOT app_private.is_super_admin() THEN
    RAISE EXCEPTION 'JSON-only Super Admin with approved verified TOTP was denied';
  END IF;

  PERFORM set_config('request.jwt.claims', '{"sub":"e1000000-0000-4000-8000-000000000003","role":"authenticated","aal":"aal2","session_id":"e3000000-0000-4000-8000-000000000004"}', true);
  IF public.touch_current_session() IS NOT TRUE OR app_private.is_super_admin() THEN
    RAISE EXCEPTION 'AAL2 session with unapproved TOTP factor was accepted';
  END IF;
END;
$$;
RESET ROLE;

DO $$
BEGIN
  IF to_regprocedure('public.saha_heartbeat_claim_diagnostic()') IS NOT NULL THEN
    RAISE EXCEPTION 'temporary public claim diagnostic was not removed by forward migration';
  END IF;
END;
$$;

ROLLBACK;
