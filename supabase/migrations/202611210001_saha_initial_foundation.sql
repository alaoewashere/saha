-- SAHA primary-project identity and venue-onboarding foundation.
-- Additive only. Does not alter Supabase-managed schemas or claim to be a
-- complete booking/subscription schema. Private access codes are not AAL2.

DO $$
BEGIN
  IF current_user<>'postgres' THEN
    RAISE EXCEPTION 'Run the SAHA foundation through the trusted postgres migration executor';
  END IF;
  IF current_setting('server_version_num')::integer < 150000 THEN
    RAISE EXCEPTION 'SAHA foundation requires PostgreSQL 15 or newer';
  END IF;
  IF to_regclass('auth.users') IS NULL OR to_regclass('auth.sessions') IS NULL
     OR to_regprocedure('extensions.crypt(text,text)') IS NULL
     OR to_regprocedure('extensions.gen_salt(text,integer)') IS NULL THEN
    RAISE EXCEPTION 'Required Supabase Auth objects or pgcrypto functions are unavailable';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns
      WHERE table_schema='auth' AND table_name='users' AND column_name='is_anonymous') THEN
    RAISE EXCEPTION 'Supabase Auth users.is_anonymous is required for account-type validation';
  END IF;
  IF NOT has_table_privilege(current_user,'auth.users','REFERENCES')
     OR NOT has_table_privilege(current_user,'auth.sessions','SELECT') THEN
    RAISE EXCEPTION 'Migration executor lacks the required Auth schema privileges';
  END IF;
  IF to_regclass('public.markets') IS NOT NULL
     OR to_regclass('public.cities') IS NOT NULL
     OR to_regclass('public.profiles') IS NOT NULL
     OR to_regclass('public.platform_roles') IS NOT NULL
     OR to_regclass('public.venue_memberships') IS NOT NULL
     OR to_regclass('public.venue_applications') IS NOT NULL
     OR to_regclass('public.venues') IS NOT NULL
     OR to_regclass('public.audit_events') IS NOT NULL
     OR to_regclass('app_private.session_activity') IS NOT NULL THEN
    RAISE EXCEPTION 'SAHA foundation objects already exist; inspect the target instead of replaying the baseline';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_namespace WHERE nspname='app_private') THEN
    RAISE EXCEPTION 'Schema app_private already exists; inspect ownership and contents before foundation deployment';
  END IF;
END $$;

CREATE SCHEMA app_private AUTHORIZATION postgres;
REVOKE ALL ON SCHEMA app_private FROM PUBLIC, anon, authenticated, service_role;
GRANT USAGE ON SCHEMA app_private TO authenticated;

CREATE TABLE public.markets (
  id text PRIMARY KEY CHECK (id IN ('IQ','TR')),
  name_en text NOT NULL,
  name_ar text NOT NULL,
  name_tr text NOT NULL,
  currency_code text NOT NULL CHECK ((id='IQ' AND currency_code='IQD') OR (id='TR' AND currency_code='TRY')),
  timezone_name text NOT NULL CHECK ((id='IQ' AND timezone_name='Asia/Baghdad') OR (id='TR' AND timezone_name='Europe/Istanbul')),
  is_enabled boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT statement_timestamp()
);

CREATE TABLE public.cities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  market_id text NOT NULL REFERENCES public.markets(id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  name_en text NOT NULL CHECK (length(btrim(name_en)) BETWEEN 1 AND 100),
  name_ar text NOT NULL CHECK (length(btrim(name_ar)) BETWEEN 1 AND 100),
  name_tr text NOT NULL CHECK (length(btrim(name_tr)) BETWEEN 1 AND 100),
  is_enabled boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  UNIQUE (market_id,name_en),
  UNIQUE (id,market_id)
);

CREATE TABLE public.profiles (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE RESTRICT,
  display_name text CHECK (display_name IS NULL OR length(btrim(display_name)) BETWEEN 1 AND 120),
  locale text NOT NULL DEFAULT 'en' CHECK (locale IN ('ar','tr','en')),
  created_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  updated_at timestamptz NOT NULL DEFAULT statement_timestamp()
);

CREATE TABLE public.platform_roles (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  role text NOT NULL CHECK (role='super_admin'),
  granted_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  granted_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  grant_reason text NOT NULL CHECK (length(btrim(grant_reason)) BETWEEN 1 AND 500),
  revoked_at timestamptz,
  revoked_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  revoke_reason text,
  CHECK ((revoked_at IS NULL AND revoked_by IS NULL AND revoke_reason IS NULL)
      OR (revoked_at IS NOT NULL AND length(btrim(revoke_reason)) BETWEEN 1 AND 500))
);
CREATE UNIQUE INDEX platform_roles_one_active_super_admin
  ON public.platform_roles(role) WHERE revoked_at IS NULL;
CREATE UNIQUE INDEX platform_roles_one_active_role_per_user
  ON public.platform_roles(user_id,role) WHERE revoked_at IS NULL;
CREATE INDEX platform_roles_user_history ON public.platform_roles(user_id,granted_at DESC);

-- This table name and role value match the existing owner dashboard contract.
CREATE TABLE public.venue_memberships (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  venue_id uuid NOT NULL,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  role text NOT NULL DEFAULT 'venue_admin' CHECK (role='venue_admin'),
  active_from timestamptz NOT NULL DEFAULT statement_timestamp(),
  active_until timestamptz,
  granted_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  grant_reason text NOT NULL CHECK (length(btrim(grant_reason)) BETWEEN 1 AND 500),
  revoked_at timestamptz,
  revoked_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  revoke_reason text,
  CHECK (active_until IS NULL OR active_until > active_from),
  CHECK ((revoked_at IS NULL AND revoked_by IS NULL AND revoke_reason IS NULL)
      OR (revoked_at IS NOT NULL AND revoked_by IS NOT NULL AND length(btrim(revoke_reason)) BETWEEN 1 AND 500))
);
CREATE UNIQUE INDEX venue_memberships_one_active_owner
  ON public.venue_memberships(venue_id) WHERE revoked_at IS NULL;
CREATE INDEX venue_memberships_active_by_user
  ON public.venue_memberships(user_id,venue_id) WHERE revoked_at IS NULL;

CREATE TABLE public.venue_applications (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  applicant_user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  market_id text NOT NULL REFERENCES public.markets(id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  city_id uuid NOT NULL,
  display_name text NOT NULL CHECK (length(btrim(display_name)) BETWEEN 2 AND 160),
  address text NOT NULL CHECK (length(btrim(address)) BETWEEN 3 AND 500),
  contact_phone text CHECK (contact_phone IS NULL OR length(contact_phone) BETWEEN 5 AND 32),
  hourly_price_minor bigint NOT NULL CHECK (hourly_price_minor > 0),
  currency_code text NOT NULL CHECK (currency_code IN ('IQD','TRY')),
  status text NOT NULL DEFAULT 'submitted' CHECK (status IN ('submitted','changes_requested','approved','rejected')),
  review_reason text,
  reviewed_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  reviewed_at timestamptz,
  venue_id uuid UNIQUE,
  created_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  updated_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  FOREIGN KEY(city_id,market_id) REFERENCES public.cities(id,market_id) ON DELETE RESTRICT,
  CHECK ((market_id='IQ' AND currency_code='IQD') OR (market_id='TR' AND currency_code='TRY')),
  CHECK ((reviewed_at IS NULL AND reviewed_by IS NULL) OR (reviewed_at IS NOT NULL AND reviewed_by IS NOT NULL)),
  CHECK ((status='approved') = (venue_id IS NOT NULL))
);
CREATE INDEX venue_applications_owner_recent ON public.venue_applications(applicant_user_id,created_at DESC);
CREATE INDEX venue_applications_review_queue ON public.venue_applications(created_at)
  WHERE status IN ('submitted','changes_requested');

CREATE TABLE public.venues (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  market_id text NOT NULL REFERENCES public.markets(id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  city_id uuid NOT NULL,
  display_name text NOT NULL CHECK (length(btrim(display_name)) BETWEEN 2 AND 160),
  address text NOT NULL CHECK (length(btrim(address)) BETWEEN 3 AND 500),
  contact_phone text CHECK (contact_phone IS NULL OR length(contact_phone) BETWEEN 5 AND 32),
  currency_code text NOT NULL CHECK (currency_code IN ('IQD','TRY')),
  timezone_name text NOT NULL CHECK ((market_id='IQ' AND timezone_name='Asia/Baghdad') OR (market_id='TR' AND timezone_name='Europe/Istanbul')),
  hourly_price_minor bigint NOT NULL CHECK (hourly_price_minor > 0),
  publication_status text NOT NULL DEFAULT 'draft' CHECK (publication_status IN ('draft','pending_review','published','suspended')),
  created_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  updated_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  published_at timestamptz,
  FOREIGN KEY(city_id,market_id) REFERENCES public.cities(id,market_id) ON DELETE RESTRICT,
  CHECK ((market_id='IQ' AND currency_code='IQD') OR (market_id='TR' AND currency_code='TRY')),
  CHECK ((publication_status='published') = (published_at IS NOT NULL)),
  UNIQUE(id,market_id)
);
ALTER TABLE public.venue_memberships ADD CONSTRAINT venue_memberships_venue_fk
  FOREIGN KEY(venue_id) REFERENCES public.venues(id) ON DELETE RESTRICT;
ALTER TABLE public.venue_applications ADD CONSTRAINT venue_applications_venue_fk
  FOREIGN KEY(venue_id) REFERENCES public.venues(id) ON DELETE RESTRICT;
CREATE INDEX venues_discovery ON public.venues(market_id,city_id,display_name)
  WHERE publication_status='published';

CREATE TABLE public.audit_events (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  actor_user_id uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  actor_role text NOT NULL CHECK (actor_role IN ('anonymous','customer','venue_owner','super_admin','system')),
  action text NOT NULL CHECK (length(action) BETWEEN 1 AND 120),
  entity_type text NOT NULL CHECK (length(entity_type) BETWEEN 1 AND 80),
  entity_id text NOT NULL CHECK (length(entity_id) BETWEEN 1 AND 160),
  operation_id uuid NOT NULL,
  reason text NOT NULL CHECK (length(btrim(reason)) BETWEEN 1 AND 500),
  before_state jsonb,
  after_state jsonb,
  created_at timestamptz NOT NULL DEFAULT statement_timestamp()
);
CREATE INDEX audit_events_recent ON public.audit_events(created_at DESC,id DESC);
CREATE INDEX audit_events_entity ON public.audit_events(entity_type,entity_id,created_at DESC);

CREATE TABLE app_private.session_activity (
  auth_session_id uuid PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  role text NOT NULL CHECK (role IN ('venue_admin','super_admin')),
  issued_at timestamptz NOT NULL,
  last_seen_at timestamptz NOT NULL,
  revoked_at timestamptz
);
CREATE INDEX session_activity_user_active ON app_private.session_activity(user_id,last_seen_at DESC)
  WHERE revoked_at IS NULL;

CREATE TABLE app_private.super_admin_access_code_sets (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  verifier_one text NOT NULL CHECK (verifier_one LIKE '$2%'),
  verifier_two text NOT NULL CHECK (verifier_two LIKE '$2%'),
  verifier_three text NOT NULL CHECK (verifier_three LIKE '$2%'),
  generation integer NOT NULL CHECK (generation > 0),
  created_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  created_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  revoked_at timestamptz,
  UNIQUE(user_id,generation)
);
CREATE UNIQUE INDEX super_admin_access_code_one_active_set
  ON app_private.super_admin_access_code_sets(user_id) WHERE revoked_at IS NULL;
CREATE TABLE app_private.super_admin_access_code_sessions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  auth_session_id uuid NOT NULL,
  verified_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  expires_at timestamptz NOT NULL,
  revoked_at timestamptz,
  CHECK (expires_at > verified_at)
);
CREATE INDEX super_admin_code_session_lookup
  ON app_private.super_admin_access_code_sessions(user_id,auth_session_id,expires_at DESC)
  WHERE revoked_at IS NULL;
CREATE TABLE app_private.super_admin_access_code_attempts (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  window_started_at timestamptz NOT NULL,
  failed_attempts integer NOT NULL CHECK (failed_attempts BETWEEN 1 AND 5),
  locked_until timestamptz
);

CREATE FUNCTION app_private.protect_access_code_set_history()
RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog AS $$
BEGIN
  IF TG_OP='DELETE' THEN RAISE EXCEPTION 'access-code set history is immutable' USING ERRCODE='42501'; END IF;
  IF OLD.revoked_at IS NOT NULL OR NEW.id IS DISTINCT FROM OLD.id
     OR NEW.user_id IS DISTINCT FROM OLD.user_id OR NEW.verifier_one IS DISTINCT FROM OLD.verifier_one
     OR NEW.verifier_two IS DISTINCT FROM OLD.verifier_two OR NEW.verifier_three IS DISTINCT FROM OLD.verifier_three
     OR NEW.generation IS DISTINCT FROM OLD.generation OR NEW.created_at IS DISTINCT FROM OLD.created_at
     OR NEW.created_by IS DISTINCT FROM OLD.created_by OR NEW.revoked_at IS NULL THEN
    RAISE EXCEPTION 'access-code set may only be revoked once' USING ERRCODE='42501';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER access_code_sets_immutable_history BEFORE UPDATE OR DELETE
  ON app_private.super_admin_access_code_sets FOR EACH ROW EXECUTE FUNCTION app_private.protect_access_code_set_history();

ALTER TABLE public.markets ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.cities ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.platform_roles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.venue_memberships ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.venue_applications ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.venues ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.audit_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE app_private.session_activity ENABLE ROW LEVEL SECURITY;
ALTER TABLE app_private.super_admin_access_code_sets ENABLE ROW LEVEL SECURITY;
ALTER TABLE app_private.super_admin_access_code_sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE app_private.super_admin_access_code_attempts ENABLE ROW LEVEL SECURITY;

CREATE FUNCTION app_private.current_actor_id()
RETURNS uuid LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path=pg_catalog,auth AS $$
DECLARE claims jsonb; subject text; actor uuid;
BEGIN
  claims:=NULLIF(current_setting('request.jwt.claims',true),'')::jsonb;
  subject:=NULLIF(claims->>'sub','');
  IF claims->>'role' <> 'authenticated' OR COALESCE((claims->>'is_anonymous')::boolean,false) OR subject IS NULL
     OR subject !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' THEN RETURN NULL; END IF;
  actor:=auth.uid();
  IF actor IS NULL OR actor::text<>lower(subject) THEN RETURN NULL; END IF;
  RETURN actor;
EXCEPTION WHEN OTHERS THEN RETURN NULL;
END $$;

CREATE FUNCTION app_private.current_auth_session_id()
RETURNS uuid LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path=pg_catalog AS $$
DECLARE claims jsonb; sid text;
BEGIN
  claims:=NULLIF(current_setting('request.jwt.claims',true),'')::jsonb;
  sid:=NULLIF(claims->>'session_id','');
  IF claims->>'role'<>'authenticated' OR sid IS NULL
     OR sid !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' THEN RETURN NULL; END IF;
  RETURN sid::uuid;
EXCEPTION WHEN OTHERS THEN RETURN NULL;
END $$;

CREATE FUNCTION app_private.is_super_admin()
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER
SET search_path=pg_catalog,public,app_private,auth AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.platform_roles r
    JOIN app_private.session_activity a ON a.user_id=r.user_id AND a.role='super_admin' AND a.revoked_at IS NULL
    JOIN auth.sessions s ON s.id=a.auth_session_id AND s.user_id=a.user_id
    JOIN app_private.super_admin_access_code_sessions c ON c.user_id=r.user_id AND c.auth_session_id=s.id AND c.revoked_at IS NULL
    WHERE r.user_id=app_private.current_actor_id() AND r.role='super_admin' AND r.revoked_at IS NULL
      AND a.auth_session_id=app_private.current_auth_session_id()
      AND a.issued_at=s.created_at AND a.issued_at>statement_timestamp()-interval '12 hours'
      AND a.last_seen_at>statement_timestamp()-interval '15 minutes' AND a.last_seen_at<=statement_timestamp()
      AND c.verified_at<=statement_timestamp() AND c.expires_at>statement_timestamp()
  )
$$;

CREATE FUNCTION app_private.owns_venue(p_venue uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER
SET search_path=pg_catalog,public,app_private AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.venue_memberships m
    WHERE m.venue_id=p_venue AND m.user_id=app_private.current_actor_id()
      AND m.role='venue_admin' AND m.revoked_at IS NULL
      AND m.active_from<=statement_timestamp()
      AND (m.active_until IS NULL OR m.active_until>statement_timestamp())
  )
$$;

CREATE FUNCTION app_private.is_active_owner_session()
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER
SET search_path=pg_catalog,app_private,auth AS $$
  SELECT EXISTS (
    SELECT 1 FROM app_private.session_activity a
    JOIN auth.sessions s ON s.id=a.auth_session_id AND s.user_id=a.user_id
    WHERE a.user_id=app_private.current_actor_id()
      AND a.auth_session_id=app_private.current_auth_session_id()
      AND a.role='venue_admin' AND a.revoked_at IS NULL
      AND a.issued_at=s.created_at AND a.issued_at<=statement_timestamp()
      AND a.last_seen_at>statement_timestamp()-interval '24 hours'
      AND a.last_seen_at<=statement_timestamp()
  )
$$;

CREATE FUNCTION app_private.touch_current_session()
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,app_private,auth AS $$
DECLARE actor uuid:=app_private.current_actor_id(); sid uuid:=app_private.current_auth_session_id(); actor_role text;
BEGIN
  IF actor IS NULL OR sid IS NULL THEN RETURN false; END IF;
  IF NOT EXISTS(SELECT 1 FROM auth.sessions s WHERE s.id=sid AND s.user_id=actor AND s.created_at<=statement_timestamp()) THEN RETURN false; END IF;
  actor_role:=CASE
    WHEN EXISTS(SELECT 1 FROM public.platform_roles r WHERE r.user_id=actor AND r.role='super_admin' AND r.revoked_at IS NULL) THEN 'super_admin'
    WHEN EXISTS(SELECT 1 FROM public.venue_memberships m WHERE m.user_id=actor AND m.role='venue_admin' AND m.revoked_at IS NULL AND m.active_from<=statement_timestamp() AND (m.active_until IS NULL OR m.active_until>statement_timestamp())) THEN 'venue_admin'
    ELSE NULL END;
  IF actor_role IS NULL THEN RETURN false; END IF;
  INSERT INTO app_private.session_activity(auth_session_id,user_id,role,issued_at,last_seen_at)
    SELECT s.id,s.user_id,actor_role,s.created_at,statement_timestamp() FROM auth.sessions s WHERE s.id=sid AND s.user_id=actor
  ON CONFLICT(auth_session_id) DO UPDATE SET last_seen_at=statement_timestamp()
    WHERE app_private.session_activity.user_id=actor AND app_private.session_activity.role=actor_role
      AND app_private.session_activity.revoked_at IS NULL
      AND app_private.session_activity.issued_at=EXCLUDED.issued_at
      AND app_private.session_activity.last_seen_at>statement_timestamp()-CASE WHEN actor_role='super_admin' THEN interval '15 minutes' ELSE interval '24 hours' END
      AND (actor_role<>'super_admin' OR app_private.session_activity.issued_at>statement_timestamp()-interval '12 hours');
  RETURN FOUND;
EXCEPTION WHEN OTHERS THEN RETURN false;
END $$;

CREATE FUNCTION public.touch_current_session()
RETURNS boolean LANGUAGE sql SECURITY DEFINER
SET search_path=pg_catalog,app_private AS $$ SELECT app_private.touch_current_session() $$;

CREATE FUNCTION public.bootstrap_super_admin_access_codes(p_codes text[])
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,app_private,auth,extensions AS $$
DECLARE actor uuid:=app_private.current_actor_id(); sid uuid:=app_private.current_auth_session_id(); claims jsonb; auth_time bigint; next_generation integer;
BEGIN
  IF actor IS NULL OR sid IS NULL OR p_codes IS NULL OR cardinality(p_codes)<>3 OR array_position(p_codes,NULL) IS NOT NULL
    OR p_codes[1]=p_codes[2] OR p_codes[1]=p_codes[3] OR p_codes[2]=p_codes[3]
    OR EXISTS(SELECT 1 FROM unnest(p_codes) c WHERE c !~ '^[A-Za-z0-9_-]{43}$') THEN RETURN false; END IF;
  claims:=NULLIF(current_setting('request.jwt.claims',true),'')::jsonb;
  auth_time:=NULLIF(claims->>'auth_time','')::bigint;
  IF auth_time IS NULL OR to_timestamp(auth_time)<statement_timestamp()-interval '5 minutes'
    OR NOT EXISTS(SELECT 1 FROM public.platform_roles r WHERE r.user_id=actor AND r.role='super_admin' AND r.revoked_at IS NULL)
    OR (SELECT count(*) FROM public.platform_roles WHERE role='super_admin' AND revoked_at IS NULL)<>1
    OR NOT EXISTS(SELECT 1 FROM auth.sessions s WHERE s.id=sid AND s.user_id=actor)
    OR NOT EXISTS(SELECT 1 FROM app_private.session_activity a WHERE a.auth_session_id=sid AND a.user_id=actor AND a.role='super_admin' AND a.revoked_at IS NULL)
    OR EXISTS(SELECT 1 FROM app_private.super_admin_access_code_sets c WHERE c.user_id=actor AND c.revoked_at IS NULL) THEN RETURN false; END IF;
  SELECT COALESCE(max(generation),0)+1 INTO next_generation FROM app_private.super_admin_access_code_sets WHERE user_id=actor;
  INSERT INTO app_private.super_admin_access_code_sets(user_id,verifier_one,verifier_two,verifier_three,generation,created_by)
  VALUES(actor,extensions.crypt(p_codes[1],extensions.gen_salt('bf',12)),extensions.crypt(p_codes[2],extensions.gen_salt('bf',12)),extensions.crypt(p_codes[3],extensions.gen_salt('bf',12)),next_generation,actor);
  INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,after_state)
  VALUES(actor,'super_admin','super_admin.access_codes_initialized','super_admin_access_code_set',actor::text,gen_random_uuid(),'Exactly three access codes initialized',jsonb_build_object('generation',next_generation));
  RETURN true;
EXCEPTION WHEN OTHERS THEN RETURN false;
END $$;

CREATE FUNCTION public.verify_super_admin_access_code(p_code text)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,app_private,auth,extensions AS $$
DECLARE actor uuid:=app_private.current_actor_id(); sid uuid:=app_private.current_auth_session_id(); setrow app_private.super_admin_access_code_sets%ROWTYPE; attempt app_private.super_admin_access_code_attempts%ROWTYPE; ok boolean;
BEGIN
  IF actor IS NULL OR sid IS NULL OR p_code IS NULL OR p_code !~ '^[A-Za-z0-9_-]{43}$'
    OR NOT EXISTS(SELECT 1 FROM auth.sessions s WHERE s.id=sid AND s.user_id=actor)
    OR NOT EXISTS(SELECT 1 FROM public.platform_roles r WHERE r.user_id=actor AND r.role='super_admin' AND r.revoked_at IS NULL)
    OR (SELECT count(*) FROM public.platform_roles WHERE role='super_admin' AND revoked_at IS NULL)<>1
    OR NOT EXISTS(SELECT 1 FROM app_private.session_activity a WHERE a.auth_session_id=sid AND a.user_id=actor AND a.role='super_admin' AND a.revoked_at IS NULL AND a.issued_at>statement_timestamp()-interval '12 hours' AND a.last_seen_at>statement_timestamp()-interval '15 minutes') THEN RETURN false; END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended('saha.admin-code:'||actor::text,0));
  SELECT * INTO attempt FROM app_private.super_admin_access_code_attempts WHERE user_id=actor FOR UPDATE;
  IF FOUND AND attempt.locked_until>statement_timestamp() THEN RETURN false; END IF;
  SELECT * INTO setrow FROM app_private.super_admin_access_code_sets WHERE user_id=actor AND revoked_at IS NULL FOR UPDATE;
  IF NOT FOUND THEN RETURN false; END IF;
  ok:=extensions.crypt(p_code,setrow.verifier_one)=setrow.verifier_one
    OR extensions.crypt(p_code,setrow.verifier_two)=setrow.verifier_two
    OR extensions.crypt(p_code,setrow.verifier_three)=setrow.verifier_three;
  IF NOT ok THEN
    INSERT INTO app_private.super_admin_access_code_attempts(user_id,window_started_at,failed_attempts,locked_until)
    VALUES(actor,statement_timestamp(),1,NULL) ON CONFLICT(user_id) DO UPDATE SET
      failed_attempts=CASE WHEN app_private.super_admin_access_code_attempts.window_started_at<=statement_timestamp()-interval '15 minutes' THEN 1 ELSE LEAST(5,app_private.super_admin_access_code_attempts.failed_attempts+1) END,
      window_started_at=CASE WHEN app_private.super_admin_access_code_attempts.window_started_at<=statement_timestamp()-interval '15 minutes' THEN statement_timestamp() ELSE app_private.super_admin_access_code_attempts.window_started_at END,
      locked_until=CASE WHEN app_private.super_admin_access_code_attempts.window_started_at<=statement_timestamp()-interval '15 minutes' THEN NULL WHEN app_private.super_admin_access_code_attempts.failed_attempts+1>=5 THEN statement_timestamp()+interval '15 minutes' ELSE app_private.super_admin_access_code_attempts.locked_until END;
    INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,after_state)
    VALUES(actor,'super_admin','super_admin.access_code_rejected','super_admin_access_session',sid::text,gen_random_uuid(),'Access-code check rejected; submitted value omitted',jsonb_build_object('authorized',false));
    RETURN false;
  END IF;
  DELETE FROM app_private.super_admin_access_code_attempts WHERE user_id=actor;
  UPDATE app_private.super_admin_access_code_sessions SET revoked_at=statement_timestamp() WHERE user_id=actor AND auth_session_id=sid AND revoked_at IS NULL;
  INSERT INTO app_private.super_admin_access_code_sessions(user_id,auth_session_id,expires_at)
    VALUES(actor,sid,statement_timestamp()+interval '12 hours');
  INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,after_state)
    VALUES(actor,'super_admin','super_admin.access_code_verified','super_admin_access_session',sid::text,gen_random_uuid(),'Access code accepted',jsonb_build_object('authorized',true));
  RETURN true;
EXCEPTION WHEN OTHERS THEN RETURN false;
END $$;

CREATE FUNCTION public.rotate_super_admin_access_codes(p_codes text[])
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,app_private,auth,extensions AS $$
DECLARE actor uuid:=app_private.current_actor_id(); sid uuid:=app_private.current_auth_session_id(); claims jsonb; auth_time bigint; old_set app_private.super_admin_access_code_sets%ROWTYPE; next_generation integer;
BEGIN
  IF actor IS NULL OR sid IS NULL OR p_codes IS NULL OR cardinality(p_codes)<>3 OR array_position(p_codes,NULL) IS NOT NULL
    OR p_codes[1]=p_codes[2] OR p_codes[1]=p_codes[3] OR p_codes[2]=p_codes[3]
    OR EXISTS(SELECT 1 FROM unnest(p_codes) c WHERE c !~ '^[A-Za-z0-9_-]{43}$') THEN RETURN false; END IF;
  claims:=NULLIF(current_setting('request.jwt.claims',true),'')::jsonb;
  auth_time:=NULLIF(claims->>'auth_time','')::bigint;
  IF auth_time IS NULL OR to_timestamp(auth_time)<statement_timestamp()-interval '5 minutes'
    OR NOT app_private.is_super_admin() THEN RETURN false; END IF;
  SELECT * INTO old_set FROM app_private.super_admin_access_code_sets WHERE user_id=actor AND revoked_at IS NULL FOR UPDATE;
  IF NOT FOUND THEN RETURN false; END IF;
  UPDATE app_private.super_admin_access_code_sets SET revoked_at=statement_timestamp() WHERE id=old_set.id;
  SELECT COALESCE(max(generation),0)+1 INTO next_generation FROM app_private.super_admin_access_code_sets WHERE user_id=actor;
  INSERT INTO app_private.super_admin_access_code_sets(user_id,verifier_one,verifier_two,verifier_three,generation,created_by)
  VALUES(actor,extensions.crypt(p_codes[1],extensions.gen_salt('bf',12)),extensions.crypt(p_codes[2],extensions.gen_salt('bf',12)),extensions.crypt(p_codes[3],extensions.gen_salt('bf',12)),next_generation,actor);
  UPDATE app_private.super_admin_access_code_sessions SET revoked_at=statement_timestamp() WHERE user_id=actor AND revoked_at IS NULL;
  INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,before_state,after_state)
  VALUES(actor,'super_admin','super_admin.access_codes_rotated','super_admin_access_code_set',actor::text,gen_random_uuid(),'Three access codes rotated; all prior authorizations revoked',jsonb_build_object('generation',old_set.generation),jsonb_build_object('generation',next_generation));
  RETURN true;
EXCEPTION WHEN OTHERS THEN RETURN false;
END $$;

CREATE FUNCTION public.prepare_super_admin_successor_access_codes(p_successor_user_id uuid,p_codes text[])
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,app_private,auth,extensions AS $$
DECLARE actor uuid:=app_private.current_actor_id(); next_generation integer;
BEGIN
  IF actor IS NULL OR p_successor_user_id IS NULL OR p_successor_user_id=actor
     OR p_codes IS NULL OR cardinality(p_codes)<>3 OR array_position(p_codes,NULL) IS NOT NULL
     OR p_codes[1]=p_codes[2] OR p_codes[1]=p_codes[3] OR p_codes[2]=p_codes[3]
     OR EXISTS(SELECT 1 FROM unnest(p_codes) c WHERE c !~ '^[A-Za-z0-9_-]{43}$')
     OR NOT app_private.is_super_admin()
     OR NOT EXISTS(SELECT 1 FROM auth.users u WHERE u.id=p_successor_user_id AND u.is_anonymous IS FALSE)
     OR EXISTS(SELECT 1 FROM app_private.super_admin_access_code_sets s WHERE s.user_id=p_successor_user_id AND s.revoked_at IS NULL) THEN
    RETURN false;
  END IF;
  SELECT COALESCE(max(generation),0)+1 INTO next_generation
    FROM app_private.super_admin_access_code_sets WHERE user_id=p_successor_user_id;
  INSERT INTO app_private.super_admin_access_code_sets(user_id,verifier_one,verifier_two,verifier_three,generation,created_by)
  VALUES(p_successor_user_id,extensions.crypt(p_codes[1],extensions.gen_salt('bf',12)),
    extensions.crypt(p_codes[2],extensions.gen_salt('bf',12)),extensions.crypt(p_codes[3],extensions.gen_salt('bf',12)),next_generation,actor);
  INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,after_state)
  VALUES(actor,'super_admin','super_admin.successor_access_codes_prepared','super_admin_access_code_set',
    p_successor_user_id::text,gen_random_uuid(),'Successor access-code verifiers prepared',jsonb_build_object('generation',next_generation));
  RETURN true;
EXCEPTION WHEN OTHERS THEN RETURN false;
END $$;

CREATE FUNCTION public.revoke_current_super_admin_access_code_session()
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,app_private,auth AS $$
DECLARE actor uuid:=app_private.current_actor_id(); sid uuid:=app_private.current_auth_session_id(); changed integer;
BEGIN
  IF actor IS NULL OR sid IS NULL THEN RETURN false; END IF;
  UPDATE app_private.super_admin_access_code_sessions SET revoked_at=statement_timestamp()
    WHERE user_id=actor AND auth_session_id=sid AND revoked_at IS NULL;
  GET DIAGNOSTICS changed=ROW_COUNT;
  IF changed>0 THEN
    INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,after_state)
      VALUES(actor,'super_admin','super_admin.access_code_session_revoked','super_admin_access_session',sid::text,gen_random_uuid(),'Current access-code authorization revoked',jsonb_build_object('authorized',false));
  END IF;
  RETURN true;
EXCEPTION WHEN OTHERS THEN RETURN false;
END $$;

CREATE FUNCTION public.owner_submit_venue_application(p_market text,p_city uuid,p_name text,p_address text,p_phone text,p_hourly_minor bigint)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,app_private,auth AS $$
DECLARE actor uuid:=app_private.current_actor_id(); app_id uuid;
BEGIN
  IF actor IS NULL OR p_name IS NULL OR p_address IS NULL OR p_hourly_minor IS NULL OR p_hourly_minor<=0 THEN
    RAISE EXCEPTION 'invalid_application' USING ERRCODE='22023';
  END IF;
  IF p_market NOT IN ('IQ','TR') OR NOT EXISTS(SELECT 1 FROM public.cities c WHERE c.id=p_city AND c.market_id=p_market AND c.is_enabled) THEN
    RAISE EXCEPTION 'invalid_market_city' USING ERRCODE='22023';
  END IF;
  INSERT INTO public.profiles(user_id) VALUES(actor) ON CONFLICT(user_id) DO NOTHING;
  INSERT INTO public.venue_applications(applicant_user_id,market_id,city_id,display_name,address,contact_phone,hourly_price_minor,currency_code)
  VALUES(actor,p_market,p_city,p_name,p_address,p_phone,p_hourly_minor,CASE WHEN p_market='IQ' THEN 'IQD' ELSE 'TRY' END) RETURNING id INTO app_id;
  INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,after_state)
  VALUES(actor,'customer','venue.application_submitted','venue_application',app_id::text,gen_random_uuid(),'Authenticated user submitted venue for review',jsonb_build_object('status','submitted'));
  RETURN app_id;
END $$;

CREATE FUNCTION public.admin_review_venue_application(p_application uuid,p_decision text,p_reason text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,app_private,auth AS $$
DECLARE actor uuid:=app_private.current_actor_id(); app public.venue_applications%ROWTYPE; new_venue uuid;
BEGIN
  IF NOT app_private.is_super_admin() OR p_decision NOT IN ('approved','changes_requested','rejected')
    OR length(btrim(COALESCE(p_reason,''))) NOT BETWEEN 1 AND 500 THEN
    RAISE EXCEPTION 'not_authorized_or_invalid_review' USING ERRCODE='42501';
  END IF;
  SELECT * INTO app FROM public.venue_applications WHERE id=p_application FOR UPDATE;
  IF NOT FOUND OR app.status IN ('approved','rejected') THEN RAISE EXCEPTION 'application_not_reviewable' USING ERRCODE='55000'; END IF;
  IF p_decision='approved' THEN
    INSERT INTO public.venues(market_id,city_id,display_name,address,contact_phone,currency_code,timezone_name,hourly_price_minor)
    VALUES(app.market_id,app.city_id,app.display_name,app.address,app.contact_phone,app.currency_code,
      CASE WHEN app.market_id='IQ' THEN 'Asia/Baghdad' ELSE 'Europe/Istanbul' END,app.hourly_price_minor)
    RETURNING id INTO new_venue;
    INSERT INTO public.venue_memberships(venue_id,user_id,role,granted_by,grant_reason)
      VALUES(new_venue,app.applicant_user_id,'venue_admin',actor,'Venue application approved');
    UPDATE public.venue_applications SET status='approved',venue_id=new_venue,review_reason=p_reason,
      reviewed_by=actor,reviewed_at=statement_timestamp(),updated_at=statement_timestamp() WHERE id=p_application;
  ELSE
    UPDATE public.venue_applications SET status=p_decision,review_reason=p_reason,
      reviewed_by=actor,reviewed_at=statement_timestamp(),updated_at=statement_timestamp() WHERE id=p_application;
  END IF;
  INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,after_state)
  VALUES(actor,'super_admin','venue.application_'||p_decision,'venue_application',p_application::text,gen_random_uuid(),p_reason,
    jsonb_build_object('decision',p_decision,'venue_id',new_venue));
  RETURN new_venue;
END $$;

CREATE FUNCTION public.admin_set_venue_publication(p_venue uuid,p_status text,p_reason text)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,app_private AS $$
DECLARE actor uuid:=app_private.current_actor_id(); old_status text;
BEGIN
  IF NOT app_private.is_super_admin() OR p_status NOT IN ('draft','published','suspended')
     OR length(btrim(COALESCE(p_reason,''))) NOT BETWEEN 1 AND 500 THEN
    RAISE EXCEPTION 'not_authorized_or_invalid_publication' USING ERRCODE='42501';
  END IF;
  SELECT publication_status INTO old_status FROM public.venues WHERE id=p_venue FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'venue_not_found' USING ERRCODE='P0002'; END IF;
  UPDATE public.venues SET publication_status=p_status,
    published_at=CASE WHEN p_status='published' THEN COALESCE(published_at,statement_timestamp()) ELSE NULL END,
    updated_at=statement_timestamp() WHERE id=p_venue;
  INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,before_state,after_state)
  VALUES(actor,'super_admin','venue.publication_changed','venue',p_venue::text,gen_random_uuid(),p_reason,
    jsonb_build_object('publication_status',old_status),jsonb_build_object('publication_status',p_status));
  RETURN true;
END $$;

CREATE FUNCTION app_private.reject_history_delete()
RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog AS $$
BEGIN RAISE EXCEPTION 'SAHA history is immutable' USING ERRCODE='42501'; END $$;
CREATE TRIGGER platform_roles_no_delete BEFORE DELETE ON public.platform_roles
  FOR EACH ROW EXECUTE FUNCTION app_private.reject_history_delete();
CREATE TRIGGER audit_events_no_mutation BEFORE UPDATE OR DELETE ON public.audit_events
  FOR EACH ROW EXECUTE FUNCTION app_private.reject_history_delete();

CREATE FUNCTION app_private.protect_platform_role_history()
RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog AS $$
BEGIN
  IF NEW.id IS DISTINCT FROM OLD.id OR NEW.user_id IS DISTINCT FROM OLD.user_id
     OR NEW.role IS DISTINCT FROM OLD.role OR NEW.granted_at IS DISTINCT FROM OLD.granted_at
     OR NEW.granted_by IS DISTINCT FROM OLD.granted_by OR NEW.grant_reason IS DISTINCT FROM OLD.grant_reason THEN
    RAISE EXCEPTION 'platform role grant history is immutable' USING ERRCODE='42501';
  END IF;
  IF OLD.revoked_at IS NOT NULL OR NEW.revoked_at IS NULL
     OR length(btrim(COALESCE(NEW.revoke_reason,''))) NOT BETWEEN 1 AND 500 THEN
    RAISE EXCEPTION 'platform role may only be revoked once with a reason' USING ERRCODE='42501';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER platform_roles_immutable_history BEFORE UPDATE ON public.platform_roles
  FOR EACH ROW EXECUTE FUNCTION app_private.protect_platform_role_history();

CREATE FUNCTION app_private.audit_platform_role_change()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public AS $$
BEGIN
  IF TG_OP='INSERT' THEN
    INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,after_state)
    VALUES(NEW.granted_by,CASE WHEN NEW.granted_by IS NULL THEN 'system' ELSE 'super_admin' END,
      'platform.super_admin_role_granted','platform_role',NEW.user_id::text,gen_random_uuid(),NEW.grant_reason,
      jsonb_build_object('role',NEW.role,'granted_at',NEW.granted_at));
    RETURN NEW;
  END IF;
  IF OLD.revoked_at IS NULL AND NEW.revoked_at IS NOT NULL THEN
    INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,before_state,after_state)
    VALUES(NEW.revoked_by,CASE WHEN NEW.revoked_by IS NULL THEN 'system' ELSE 'super_admin' END,
      'platform.super_admin_role_revoked','platform_role',NEW.user_id::text,gen_random_uuid(),NEW.revoke_reason,
      jsonb_build_object('role',OLD.role,'active',true),jsonb_build_object('role',NEW.role,'active',false,'revoked_at',NEW.revoked_at));
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER platform_roles_audit AFTER INSERT OR UPDATE ON public.platform_roles
  FOR EACH ROW EXECUTE FUNCTION app_private.audit_platform_role_change();

-- These two operator functions are in an unexposed schema and are not granted
-- to anon, authenticated, or service_role. Use a trusted DB-owner connection.
CREATE FUNCTION app_private.assign_initial_super_admin(p_user uuid,p_reason text)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,auth AS $$
BEGIN
  PERFORM pg_advisory_xact_lock(hashtextextended('saha.super-admin-role-lifecycle',0));
  IF p_user IS NULL OR length(btrim(COALESCE(p_reason,''))) NOT BETWEEN 1 AND 500
     OR NOT EXISTS(SELECT 1 FROM auth.users u WHERE u.id=p_user AND u.is_anonymous IS FALSE)
     OR EXISTS(SELECT 1 FROM public.platform_roles WHERE role='super_admin' AND revoked_at IS NULL) THEN
    RAISE EXCEPTION 'initial_super_admin_precondition_failed' USING ERRCODE='42501';
  END IF;
  INSERT INTO public.platform_roles(user_id,role,grant_reason)
    VALUES(p_user,'super_admin',p_reason);
  INSERT INTO public.profiles(user_id) VALUES(p_user) ON CONFLICT(user_id) DO NOTHING;
  RETURN true;
END $$;

CREATE FUNCTION app_private.handover_super_admin(p_successor uuid,p_reason text)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,auth AS $$
DECLARE incumbent public.platform_roles%ROWTYPE; successor_code_set uuid;
BEGIN
  PERFORM pg_advisory_xact_lock(hashtextextended('saha.super-admin-role-lifecycle',0));
  IF p_successor IS NULL OR length(btrim(COALESCE(p_reason,''))) NOT BETWEEN 1 AND 500
     OR NOT EXISTS(SELECT 1 FROM auth.users u WHERE u.id=p_successor AND u.is_anonymous IS FALSE) THEN
    RAISE EXCEPTION 'super_admin_handover_precondition_failed' USING ERRCODE='42501';
  END IF;
  SELECT * INTO incumbent FROM public.platform_roles
    WHERE role='super_admin' AND revoked_at IS NULL FOR UPDATE;
  IF NOT FOUND OR incumbent.user_id=p_successor
     OR EXISTS(SELECT 1 FROM public.platform_roles WHERE user_id=p_successor AND role='super_admin' AND revoked_at IS NULL) THEN
    RAISE EXCEPTION 'super_admin_handover_precondition_failed' USING ERRCODE='42501';
  END IF;
  SELECT id INTO successor_code_set FROM app_private.super_admin_access_code_sets
    WHERE user_id=p_successor AND revoked_at IS NULL FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'successor_access_codes_not_prepared' USING ERRCODE='42501'; END IF;
  UPDATE app_private.super_admin_access_code_sets SET revoked_at=statement_timestamp()
    WHERE user_id=incumbent.user_id AND revoked_at IS NULL;
  INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,after_state)
    VALUES(NULL,'system','super_admin.handover_access_codes_revoked','super_admin_access_code_set',incumbent.user_id::text,
      gen_random_uuid(),p_reason,jsonb_build_object('active',false));
  UPDATE app_private.super_admin_access_code_sessions SET revoked_at=statement_timestamp()
    WHERE user_id=incumbent.user_id AND revoked_at IS NULL;
  UPDATE app_private.session_activity SET revoked_at=statement_timestamp()
    WHERE user_id=incumbent.user_id AND role='super_admin' AND revoked_at IS NULL;
  UPDATE public.platform_roles SET revoked_at=statement_timestamp(),revoke_reason=p_reason
    WHERE id=incumbent.id;
  INSERT INTO public.platform_roles(user_id,role,grant_reason)
    VALUES(p_successor,'super_admin',p_reason);
  RETURN true;
END $$;

CREATE POLICY markets_public_read ON public.markets FOR SELECT TO anon,authenticated USING(is_enabled);
CREATE POLICY cities_public_read ON public.cities FOR SELECT TO anon,authenticated
  USING(is_enabled AND EXISTS(SELECT 1 FROM public.markets m WHERE m.id=market_id AND m.is_enabled));
CREATE POLICY profiles_self_or_admin_read ON public.profiles FOR SELECT TO authenticated
  USING(user_id=app_private.current_actor_id() OR app_private.is_super_admin());
CREATE POLICY profiles_self_update ON public.profiles FOR UPDATE TO authenticated
  USING(user_id=app_private.current_actor_id()) WITH CHECK(user_id=app_private.current_actor_id());
CREATE POLICY roles_admin_read ON public.platform_roles FOR SELECT TO authenticated USING(app_private.is_super_admin());
CREATE POLICY applications_owner_or_admin_read ON public.venue_applications FOR SELECT TO authenticated
  USING(applicant_user_id=app_private.current_actor_id() OR app_private.is_super_admin());
CREATE POLICY venues_public_read ON public.venues FOR SELECT TO anon USING(publication_status='published');
CREATE POLICY venues_authenticated_read ON public.venues FOR SELECT TO authenticated
  USING(publication_status='published' OR (app_private.is_active_owner_session() AND app_private.owns_venue(id)) OR app_private.is_super_admin());
CREATE POLICY memberships_self_or_admin_read ON public.venue_memberships FOR SELECT TO authenticated
  USING((user_id=app_private.current_actor_id() AND app_private.is_active_owner_session()) OR app_private.is_super_admin());
CREATE POLICY audit_admin_read ON public.audit_events FOR SELECT TO authenticated USING(app_private.is_super_admin());

REVOKE ALL ON public.markets,public.cities,public.profiles,public.platform_roles,public.venue_memberships,
  public.venue_applications,public.venues,public.audit_events FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.markets,public.cities,public.venues TO anon,authenticated;
GRANT SELECT ON public.profiles,public.platform_roles,public.venue_memberships,public.venue_applications,public.audit_events TO authenticated;
GRANT UPDATE(display_name,locale) ON public.profiles TO authenticated;
REVOKE ALL ON ALL TABLES IN SCHEMA app_private FROM PUBLIC,anon,authenticated,service_role;

REVOKE ALL ON FUNCTION app_private.current_actor_id(),app_private.current_auth_session_id(),
  app_private.is_super_admin(),app_private.owns_venue(uuid),app_private.is_active_owner_session(),
  app_private.touch_current_session(),app_private.reject_history_delete(),app_private.protect_platform_role_history(),app_private.protect_access_code_set_history(),
  app_private.audit_platform_role_change(),app_private.assign_initial_super_admin(uuid,text),
  app_private.handover_super_admin(uuid,text)
  FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION app_private.current_actor_id(),app_private.current_auth_session_id(),
  app_private.is_super_admin(),app_private.owns_venue(uuid),app_private.is_active_owner_session()
  TO authenticated;
REVOKE ALL ON FUNCTION public.touch_current_session(),public.bootstrap_super_admin_access_codes(text[]),
  public.verify_super_admin_access_code(text),public.rotate_super_admin_access_codes(text[]),
  public.prepare_super_admin_successor_access_codes(uuid,text[]),
  public.revoke_current_super_admin_access_code_session(),
  public.owner_submit_venue_application(text,uuid,text,text,text,bigint),
  public.admin_review_venue_application(uuid,text,text),public.admin_set_venue_publication(uuid,text,text)
  FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.touch_current_session(),public.bootstrap_super_admin_access_codes(text[]),
  public.verify_super_admin_access_code(text),public.rotate_super_admin_access_codes(text[]),
  public.prepare_super_admin_successor_access_codes(uuid,text[]),
  public.revoke_current_super_admin_access_code_session(),
  public.owner_submit_venue_application(text,uuid,text,text,text,bigint),
  public.admin_review_venue_application(uuid,text,text),public.admin_set_venue_publication(uuid,text,text)
  TO authenticated;

INSERT INTO public.markets(id,name_en,name_ar,name_tr,currency_code,timezone_name) VALUES
  ('IQ','Iraq','العراق','Irak','IQD','Asia/Baghdad'),
  ('TR','Türkiye','تركيا','Türkiye','TRY','Europe/Istanbul');
INSERT INTO public.cities(market_id,name_en,name_ar,name_tr) VALUES
  ('IQ','Baghdad','بغداد','Bağdat'),
  ('TR','Istanbul','إسطنبول','İstanbul');

DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM unnest(ARRAY['anon','authenticated','service_role']) AS r(role_name)
    WHERE has_table_privilege(r.role_name,'app_private.super_admin_access_code_sets','SELECT,INSERT,UPDATE,DELETE')
       OR has_table_privilege(r.role_name,'app_private.super_admin_access_code_sessions','SELECT,INSERT,UPDATE,DELETE')
       OR has_table_privilege(r.role_name,'app_private.super_admin_access_code_attempts','SELECT,INSERT,UPDATE,DELETE')
  ) THEN RAISE EXCEPTION 'API role has direct access to private Super Admin authorization data'; END IF;
  IF has_function_privilege('anon','public.verify_super_admin_access_code(text)','EXECUTE')
     OR has_function_privilege('service_role','public.verify_super_admin_access_code(text)','EXECUTE')
     OR NOT has_function_privilege('authenticated','public.verify_super_admin_access_code(text)','EXECUTE')
     OR has_function_privilege('anon','public.bootstrap_super_admin_access_codes(text[])','EXECUTE')
     OR has_function_privilege('service_role','public.bootstrap_super_admin_access_codes(text[])','EXECUTE')
     OR has_function_privilege('anon','public.admin_review_venue_application(uuid,text,text)','EXECUTE')
     OR has_function_privilege('service_role','public.admin_review_venue_application(uuid,text,text)','EXECUTE')
     OR has_function_privilege('anon','app_private.assign_initial_super_admin(uuid,text)','EXECUTE')
     OR has_function_privilege('authenticated','app_private.assign_initial_super_admin(uuid,text)','EXECUTE')
     OR has_function_privilege('service_role','app_private.assign_initial_super_admin(uuid,text)','EXECUTE')
     OR has_function_privilege('anon','app_private.handover_super_admin(uuid,text)','EXECUTE')
     OR has_function_privilege('authenticated','app_private.handover_super_admin(uuid,text)','EXECUTE')
     OR has_function_privilege('service_role','app_private.handover_super_admin(uuid,text)','EXECUTE') THEN
    RAISE EXCEPTION 'SAHA privileged RPC grants are unsafe';
  END IF;
END $$;
