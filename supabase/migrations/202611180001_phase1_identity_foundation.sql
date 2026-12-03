-- SAHA Phase 1 identity/security baseline. Plain PostgreSQL DDL; no application data.

DO $$
BEGIN
  IF current_setting('server_version_num')::integer < 150000 THEN
    RAISE EXCEPTION 'SAHA Phase 1 migrations require PostgreSQL 15 or newer';
  END IF;
  IF to_regclass('auth.users') IS NULL OR to_regclass('auth.sessions') IS NULL
     OR NOT EXISTS (
       SELECT 1 FROM pg_attribute
       WHERE attrelid = 'auth.users'::regclass AND attname = 'id'
         AND atttypid = 'uuid'::regtype AND NOT attisdropped
     ) OR NOT EXISTS (
       SELECT 1 FROM pg_attribute
       WHERE attrelid = 'auth.sessions'::regclass AND attname = 'id'
         AND atttypid = 'uuid'::regtype AND NOT attisdropped
     ) OR NOT EXISTS (
       SELECT 1 FROM pg_attribute
       WHERE attrelid = 'auth.sessions'::regclass AND attname = 'user_id'
         AND atttypid = 'uuid'::regtype AND NOT attisdropped
     ) OR NOT EXISTS (
       SELECT 1 FROM pg_attribute
       WHERE attrelid = 'auth.sessions'::regclass AND attname = 'created_at'
         AND atttypid = 'timestamptz'::regtype AND NOT attisdropped
     ) THEN
    RAISE EXCEPTION 'Unsupported Supabase Auth user/session schema';
  END IF;
  IF NOT has_schema_privilege(current_user, 'auth', 'USAGE')
     OR NOT has_table_privilege(current_user, 'auth.users', 'REFERENCES')
     OR NOT has_table_privilege(current_user, 'auth.users', 'TRIGGER') THEN
    RAISE EXCEPTION 'Migration role requires USAGE on auth and REFERENCES/TRIGGER on auth.users';
  END IF;
END;
$$;

CREATE SCHEMA IF NOT EXISTS app_private;
REVOKE ALL ON SCHEMA app_private FROM PUBLIC;

CREATE TABLE IF NOT EXISTS public.markets (
  id text PRIMARY KEY CHECK (id IN ('IQ', 'TR')),
  name text NOT NULL,
  currency_code text NOT NULL CHECK ((id = 'IQ' AND currency_code = 'IQD') OR (id = 'TR' AND currency_code = 'TRY')),
  timezone_name text NOT NULL CHECK ((id = 'IQ' AND timezone_name = 'Asia/Baghdad') OR (id = 'TR' AND timezone_name = 'Europe/Istanbul')),
  is_enabled boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

INSERT INTO public.markets (id, name, currency_code, timezone_name)
VALUES ('IQ', 'Iraq', 'IQD', 'Asia/Baghdad'), ('TR', 'Türkiye', 'TRY', 'Europe/Istanbul')
ON CONFLICT (id) DO NOTHING;

CREATE TABLE IF NOT EXISTS public.cities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  market_id text NOT NULL REFERENCES public.markets(id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  name text NOT NULL,
  is_enabled boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (market_id, name),
  UNIQUE (id, market_id)
);

CREATE TABLE IF NOT EXISTS public.profiles (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  display_name text,
  phone_e164 text,
  phone_verified_at timestamptz,
  locale text NOT NULL DEFAULT 'en' CHECK (locale IN ('ar', 'tr', 'en')),
  deleted_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- `venues.id` is one physical field. Phase 1 creates no field onboarding workflow.
CREATE TABLE IF NOT EXISTS public.venues (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  market_id text NOT NULL REFERENCES public.markets(id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  city_id uuid NOT NULL,
  display_name text NOT NULL,
  publication_status text NOT NULL DEFAULT 'draft' CHECK (publication_status IN ('draft', 'pending_review', 'published', 'suspended')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (city_id, market_id) REFERENCES public.cities(id, market_id) ON UPDATE RESTRICT ON DELETE RESTRICT
);

CREATE TABLE IF NOT EXISTS public.platform_roles (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  role text NOT NULL CHECK (role = 'super_admin'),
  granted_at timestamptz NOT NULL DEFAULT now(),
  granted_by uuid,
  grant_reason text NOT NULL CHECK (length(btrim(grant_reason)) > 0),
  revoked_at timestamptz,
  revoked_by uuid,
  revoke_reason text,
  CHECK ((revoked_at IS NULL AND revoked_by IS NULL AND revoke_reason IS NULL) OR
         (revoked_at IS NOT NULL AND revoked_by IS NOT NULL AND length(btrim(revoke_reason)) > 0))
);
CREATE UNIQUE INDEX IF NOT EXISTS platform_roles_single_active_admin
  ON public.platform_roles (role) WHERE revoked_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS platform_roles_one_active_role_per_user
  ON public.platform_roles (user_id, role) WHERE revoked_at IS NULL;

CREATE TABLE IF NOT EXISTS public.venue_memberships (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  venue_id uuid NOT NULL REFERENCES public.venues(id) ON DELETE RESTRICT,
  role text NOT NULL CHECK (role = 'venue_admin'),
  granted_at timestamptz NOT NULL DEFAULT now(),
  granted_by uuid,
  grant_reason text NOT NULL CHECK (length(btrim(grant_reason)) > 0),
  revoked_at timestamptz,
  revoked_by uuid,
  revoke_reason text,
  CHECK ((revoked_at IS NULL AND revoked_by IS NULL AND revoke_reason IS NULL) OR
         (revoked_at IS NOT NULL AND revoked_by IS NOT NULL AND length(btrim(revoke_reason)) > 0))
);
CREATE UNIQUE INDEX IF NOT EXISTS venue_memberships_one_active_owner
  ON public.venue_memberships (venue_id) WHERE revoked_at IS NULL;
CREATE INDEX IF NOT EXISTS venue_memberships_active_by_user
  ON public.venue_memberships (user_id, venue_id) WHERE revoked_at IS NULL;

CREATE TABLE IF NOT EXISTS public.audit_events (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  actor_user_id uuid,
  actor_role text NOT NULL CHECK (actor_role IN ('anonymous', 'customer', 'venue_admin', 'super_admin', 'system')),
  action text NOT NULL,
  entity_type text NOT NULL,
  entity_id text NOT NULL,
  venue_id uuid REFERENCES public.venues(id) ON DELETE RESTRICT,
  evidence_refs jsonb NOT NULL DEFAULT '[]'::jsonb CHECK (jsonb_typeof(evidence_refs) = 'array'),
  request_id text,
  operation_id text NOT NULL,
  reason text NOT NULL,
  before_state jsonb,
  after_state jsonb,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS app_private.super_admin_recovery_codes (
  user_id uuid NOT NULL,
  code_hash char(64) NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  used_at timestamptz,
  PRIMARY KEY (user_id, code_hash)
);

-- Failed code attempts are auditable but never retain the presented code.
CREATE TABLE IF NOT EXISTS app_private.super_admin_recovery_attempts (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  attempted_at timestamptz NOT NULL DEFAULT now(),
  succeeded boolean NOT NULL
);
CREATE INDEX IF NOT EXISTS super_admin_recovery_attempts_user_time
  ON app_private.super_admin_recovery_attempts (user_id, attempted_at DESC);

CREATE TABLE IF NOT EXISTS app_private.super_admin_factor_enrollment_grants (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  purpose text NOT NULL CHECK (purpose IN ('initial_bootstrap', 'recovery')),
  factor_id uuid,
  created_at timestamptz NOT NULL DEFAULT now(),
  expires_at timestamptz NOT NULL,
  consumed_at timestamptz,
  completed_at timestamptz
);

-- Session activity is maintained by the trusted web proxy. RLS consults it for role-scoped reads.
CREATE TABLE IF NOT EXISTS app_private.session_activity (
  session_id uuid PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  role text NOT NULL CHECK (role IN ('customer', 'venue_admin', 'super_admin')),
  issued_at timestamptz NOT NULL,
  last_seen_at timestamptz NOT NULL,
  revoked_at timestamptz
);

CREATE TABLE IF NOT EXISTS app_private.sms_send_buckets (
  phone_hash bytea PRIMARY KEY CHECK (octet_length(phone_hash) = 32),
  window_started_at timestamptz NOT NULL,
  sent_count integer NOT NULL CHECK (sent_count BETWEEN 1 AND 5),
  last_sent_at timestamptz NOT NULL
);
CREATE INDEX IF NOT EXISTS sms_send_buckets_last_sent ON app_private.sms_send_buckets (last_sent_at);

CREATE OR REPLACE FUNCTION app_private.current_actor_id()
RETURNS uuid LANGUAGE plpgsql STABLE
SET search_path = pg_catalog
AS $$
DECLARE claim text;
BEGIN
  claim := current_setting('request.jwt.claim.sub', true);
  IF claim IS NULL OR claim = '' THEN RETURN NULL; END IF;
  RETURN claim::uuid;
EXCEPTION WHEN invalid_text_representation THEN RETURN NULL;
END;
$$;

CREATE OR REPLACE FUNCTION app_private.current_aal2()
RETURNS boolean LANGUAGE plpgsql STABLE
SET search_path = pg_catalog
AS $$
DECLARE claims text;
BEGIN
  claims := current_setting('request.jwt.claims', true);
  IF claims IS NULL OR claims = '' THEN RETURN false; END IF;
  RETURN COALESCE((claims::jsonb ->> 'aal') = 'aal2', false);
EXCEPTION WHEN others THEN RETURN false;
END;
$$;

CREATE OR REPLACE FUNCTION app_private.current_actor_role()
RETURNS text LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = pg_catalog, app_private
AS $$
DECLARE actor uuid := app_private.current_actor_id();
BEGIN
  IF actor IS NULL THEN
    IF current_setting('request.jwt.claim.role', true) = 'anon' THEN RETURN 'anonymous'; END IF;
    RETURN 'system';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.platform_roles r WHERE r.user_id = actor AND r.role = 'super_admin' AND r.revoked_at IS NULL
  ) THEN RETURN 'super_admin'; END IF;
  IF EXISTS (SELECT 1 FROM public.venue_memberships m WHERE m.user_id = actor AND m.role = 'venue_admin' AND m.revoked_at IS NULL)
    THEN RETURN 'venue_admin'; END IF;
  RETURN 'customer';
END;
$$;

CREATE OR REPLACE FUNCTION app_private.current_session_is_active(expected_role text)
RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = pg_catalog, app_private
AS $$
DECLARE claims jsonb; sid uuid;
BEGIN
  claims := NULLIF(current_setting('request.jwt.claims', true), '')::jsonb;
  sid := NULLIF(claims ->> 'session_id', '')::uuid;
  IF sid IS NULL THEN RETURN false; END IF;
  RETURN EXISTS (
    SELECT 1 FROM app_private.session_activity s
    WHERE s.session_id = sid AND s.user_id = app_private.current_actor_id()
      AND EXISTS (SELECT 1 FROM auth.sessions a WHERE a.id = sid AND a.user_id = s.user_id)
      AND s.role = expected_role AND s.revoked_at IS NULL
      AND s.issued_at > statement_timestamp() - CASE expected_role
        WHEN 'super_admin' THEN interval '12 hours'
        WHEN 'venue_admin' THEN interval '24 hours'
        ELSE interval '30 days' END
      AND s.last_seen_at > statement_timestamp() - CASE expected_role
        WHEN 'super_admin' THEN interval '15 minutes'
        WHEN 'venue_admin' THEN interval '24 hours'
        ELSE interval '30 days' END
  );
EXCEPTION WHEN others THEN RETURN false;
END;
$$;

CREATE OR REPLACE FUNCTION app_private.touch_current_session()
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, app_private
AS $$
DECLARE claims jsonb; actor uuid; sid uuid; issued timestamptz; role_name text;
BEGIN
  claims := NULLIF(current_setting('request.jwt.claims', true), '')::jsonb;
  actor := app_private.current_actor_id();
  sid := NULLIF(claims ->> 'session_id', '')::uuid;
  SELECT s.created_at INTO issued FROM auth.sessions s
    WHERE s.id = sid AND s.user_id = actor;
  IF actor IS NULL OR sid IS NULL OR issued IS NULL THEN RETURN false; END IF;
  IF EXISTS (
    SELECT 1 FROM public.platform_roles r WHERE r.user_id = actor AND r.role = 'super_admin' AND r.revoked_at IS NULL
  ) THEN role_name := 'super_admin';
  ELSIF EXISTS (SELECT 1 FROM public.venue_memberships m WHERE m.user_id = actor AND m.role = 'venue_admin' AND m.revoked_at IS NULL) THEN role_name := 'venue_admin';
  ELSE role_name := 'customer'; END IF;
  INSERT INTO app_private.session_activity(session_id, user_id, role, issued_at, last_seen_at)
  VALUES (sid, actor, role_name, issued, statement_timestamp())
  ON CONFLICT (session_id) DO UPDATE SET last_seen_at = statement_timestamp()
  WHERE app_private.session_activity.user_id = EXCLUDED.user_id
    AND app_private.session_activity.role = EXCLUDED.role
    AND app_private.session_activity.revoked_at IS NULL
    AND app_private.session_activity.issued_at > statement_timestamp() - CASE EXCLUDED.role
      WHEN 'super_admin' THEN interval '12 hours'
      WHEN 'venue_admin' THEN interval '24 hours'
      ELSE interval '30 days' END
    AND app_private.session_activity.last_seen_at > statement_timestamp() - CASE EXCLUDED.role
      WHEN 'super_admin' THEN interval '15 minutes'
      WHEN 'venue_admin' THEN interval '24 hours'
      ELSE interval '30 days' END;
  IF NOT FOUND THEN RETURN false; END IF;
  RETURN app_private.current_session_is_active(role_name);
EXCEPTION WHEN others THEN RETURN false;
END;
$$;

CREATE OR REPLACE FUNCTION public.authorize_saha_sms_send(p_phone_hash_hex text)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, app_private
AS $$
DECLARE phone_hash_value bytea; existing app_private.sms_send_buckets%ROWTYPE; now_at timestamptz := statement_timestamp();
BEGIN
  IF p_phone_hash_hex !~ '^[0-9a-f]{64}$' THEN RETURN false; END IF;
  phone_hash_value := decode(p_phone_hash_hex, 'hex');
  PERFORM pg_advisory_xact_lock(hashtextextended(p_phone_hash_hex, 0));
  DELETE FROM app_private.sms_send_buckets WHERE last_sent_at <= now_at - interval '1 hour';
  SELECT * INTO existing FROM app_private.sms_send_buckets b
    WHERE b.phone_hash = phone_hash_value FOR UPDATE;
  IF NOT FOUND THEN
    INSERT INTO app_private.sms_send_buckets(phone_hash, window_started_at, sent_count, last_sent_at)
    VALUES (phone_hash_value, now_at, 1, now_at);
    RETURN true;
  END IF;
  IF existing.last_sent_at > now_at - interval '60 seconds' THEN RETURN false; END IF;
  IF existing.window_started_at <= now_at - interval '1 hour' THEN
    UPDATE app_private.sms_send_buckets SET window_started_at = now_at, sent_count = 1, last_sent_at = now_at
      WHERE phone_hash = phone_hash_value;
    RETURN true;
  END IF;
  IF existing.sent_count >= 5 THEN RETURN false; END IF;
  UPDATE app_private.sms_send_buckets SET sent_count = sent_count + 1, last_sent_at = now_at
    WHERE phone_hash = phone_hash_value;
  RETURN true;
END;
$$;

CREATE OR REPLACE FUNCTION app_private.sync_auth_user_profile()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, app_private
AS $$
BEGIN
  IF TG_OP = 'UPDATE' AND (
    NEW.phone IS DISTINCT FROM OLD.phone OR
    NEW.encrypted_password IS DISTINCT FROM OLD.encrypted_password
  ) THEN
    UPDATE app_private.session_activity SET revoked_at = statement_timestamp()
      WHERE user_id = NEW.id AND revoked_at IS NULL;
    INSERT INTO public.audit_events(actor_user_id, actor_role, action, entity_type, entity_id,
      operation_id, reason, before_state, after_state)
    VALUES (NULL, 'system', 'identity.credentials_changed', 'auth_user', NEW.id::text,
      txid_current()::text, 'Credential or phone identity changed; application sessions revoked',
      jsonb_build_object('phone_changed', NEW.phone IS DISTINCT FROM OLD.phone,
                         'password_changed', NEW.encrypted_password IS DISTINCT FROM OLD.encrypted_password),
      jsonb_build_object('sessions_revoked', true));
  END IF;
  INSERT INTO public.profiles(user_id, phone_e164, phone_verified_at)
  VALUES (NEW.id, NULLIF(NEW.phone, ''), NEW.phone_confirmed_at)
  ON CONFLICT (user_id) DO UPDATE SET
    phone_e164 = EXCLUDED.phone_e164,
    phone_verified_at = EXCLUDED.phone_verified_at,
    updated_at = statement_timestamp();
  RETURN NEW;
END;
$$;
CREATE TRIGGER sync_auth_user_profile
AFTER INSERT OR UPDATE OF phone, phone_confirmed_at, encrypted_password ON auth.users
FOR EACH ROW EXECUTE FUNCTION app_private.sync_auth_user_profile();

CREATE OR REPLACE FUNCTION app_private.consume_factor_enrollment_grant()
RETURNS text LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, app_private
AS $$
DECLARE
  actor uuid := app_private.current_actor_id();
  grant_purpose text;
BEGIN
  IF actor IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.platform_roles r WHERE r.user_id = actor AND r.role = 'super_admin' AND r.revoked_at IS NULL
  ) OR app_private.current_aal2() OR NOT app_private.current_session_is_active('super_admin') THEN RETURN NULL; END IF;
  UPDATE app_private.super_admin_factor_enrollment_grants
    SET consumed_at = statement_timestamp()
  WHERE user_id = actor AND consumed_at IS NULL AND expires_at > statement_timestamp()
  RETURNING purpose INTO grant_purpose;
  RETURN grant_purpose;
END;
$$;

CREATE OR REPLACE FUNCTION app_private.record_factor_enrollment(p_factor_id uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, app_private
AS $$
DECLARE actor uuid := app_private.current_actor_id();
BEGIN
  IF actor IS NULL OR app_private.current_aal2() OR NOT app_private.current_session_is_active('super_admin') OR NOT EXISTS (
    SELECT 1 FROM public.platform_roles r WHERE r.user_id = actor AND r.role = 'super_admin' AND r.revoked_at IS NULL
  ) THEN RETURN false; END IF;
  UPDATE app_private.super_admin_factor_enrollment_grants
    SET factor_id = p_factor_id
  WHERE user_id = actor AND consumed_at > statement_timestamp() - interval '10 minutes'
    AND expires_at > statement_timestamp() AND factor_id IS NULL AND completed_at IS NULL;
  RETURN FOUND;
END;
$$;

CREATE OR REPLACE FUNCTION app_private.authorize_factor_verification(p_factor_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = pg_catalog, app_private
AS $$
  SELECT app_private.current_actor_id() IS NOT NULL AND EXISTS (
    SELECT 1 FROM app_private.super_admin_factor_enrollment_grants g
    WHERE g.user_id = app_private.current_actor_id() AND g.factor_id = p_factor_id
      AND g.consumed_at IS NOT NULL AND g.completed_at IS NULL
      AND g.expires_at > statement_timestamp()
  ) AND app_private.current_session_is_active('super_admin') AND EXISTS (SELECT 1 FROM public.platform_roles r
    WHERE r.user_id = app_private.current_actor_id() AND r.role = 'super_admin' AND r.revoked_at IS NULL)
$$;

CREATE OR REPLACE FUNCTION app_private.complete_factor_enrollment(p_factor_id uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, app_private
AS $$
DECLARE actor uuid := app_private.current_actor_id();
BEGIN
  IF actor IS NULL OR NOT app_private.current_aal2() OR NOT app_private.current_session_is_active('super_admin') OR NOT EXISTS (
    SELECT 1 FROM public.platform_roles r WHERE r.user_id = actor AND r.role = 'super_admin' AND r.revoked_at IS NULL
  ) THEN RETURN false; END IF;
  UPDATE app_private.super_admin_factor_enrollment_grants SET completed_at = statement_timestamp()
  WHERE user_id = actor AND factor_id = p_factor_id AND completed_at IS NULL
    AND expires_at > statement_timestamp();
  IF NOT FOUND THEN RETURN false; END IF;
  INSERT INTO public.audit_events(actor_user_id, actor_role, action, entity_type, entity_id,
    request_id, operation_id, reason, after_state)
  VALUES (actor, 'super_admin', 'super_admin.mfa_factor.replaced', 'super_admin', actor::text,
    NULLIF(current_setting('request.headers', true), '')::jsonb ->> 'x-request-id', txid_current()::text,
    'Authorized TOTP enrollment verified; prior factors removed', jsonb_build_object('verified', true));
  RETURN true;
END;
$$;

CREATE OR REPLACE FUNCTION app_private.release_recent_factor_enrollment_grant()
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, app_private
AS $$
DECLARE actor uuid := app_private.current_actor_id();
BEGIN
  IF actor IS NULL OR app_private.current_aal2() OR NOT app_private.current_session_is_active('super_admin') OR NOT EXISTS (
    SELECT 1 FROM public.platform_roles r WHERE r.user_id = actor AND r.role = 'super_admin' AND r.revoked_at IS NULL
  ) THEN RETURN false; END IF;
  UPDATE app_private.super_admin_factor_enrollment_grants
    SET consumed_at = NULL, factor_id = NULL
  WHERE user_id = actor AND consumed_at > statement_timestamp() - interval '1 minute'
    AND expires_at > statement_timestamp();
  RETURN FOUND;
END;
$$;

CREATE OR REPLACE FUNCTION app_private.touch_profile_updated_at()
RETURNS trigger LANGUAGE plpgsql
SET search_path = pg_catalog
AS $$
BEGIN
  NEW.updated_at := statement_timestamp();
  RETURN NEW;
END;
$$;
CREATE TRIGGER profiles_touch_updated_at BEFORE UPDATE ON public.profiles
FOR EACH ROW EXECUTE FUNCTION app_private.touch_profile_updated_at();

CREATE OR REPLACE FUNCTION app_private.is_super_admin()
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = pg_catalog, app_private
AS $$
  SELECT app_private.current_actor_id() IS NOT NULL
     AND EXISTS (
       SELECT 1 FROM public.platform_roles r
       WHERE r.user_id = app_private.current_actor_id()
         AND r.role = 'super_admin' AND r.revoked_at IS NULL
     )
     AND app_private.current_aal2()
     AND app_private.current_session_is_active('super_admin')
$$;

CREATE OR REPLACE FUNCTION app_private.owns_venue(target_venue_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = pg_catalog, app_private
AS $$
  SELECT app_private.current_actor_id() IS NOT NULL AND EXISTS (
    SELECT 1 FROM public.venue_memberships m
    WHERE m.user_id = app_private.current_actor_id()
      AND m.venue_id = target_venue_id AND m.role = 'venue_admin'
      AND m.revoked_at IS NULL
      AND app_private.current_session_is_active('venue_admin')
  )
$$;

CREATE OR REPLACE FUNCTION app_private.audit_identity_change()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, app_private
AS $$
DECLARE old_state jsonb; new_state jsonb; entity text; entity_key text; reason text; action_name text; scoped_venue uuid;
BEGIN
  IF TG_TABLE_NAME = 'platform_roles' THEN
    entity := 'platform_role'; entity_key := COALESCE(NEW.user_id, OLD.user_id)::text;
    IF TG_OP = 'INSERT' THEN action_name := 'platform_role.granted'; new_state := jsonb_build_object('role', NEW.role, 'grant_reason', NEW.grant_reason);
    ELSIF TG_OP = 'UPDATE' AND OLD.revoked_at IS NULL AND NEW.revoked_at IS NOT NULL
      AND (NEW.user_id, NEW.role, NEW.granted_at, NEW.granted_by, NEW.grant_reason)
          IS NOT DISTINCT FROM (OLD.user_id, OLD.role, OLD.granted_at, OLD.granted_by, OLD.grant_reason) THEN
      action_name := 'platform_role.revoked'; old_state := jsonb_build_object('role', OLD.role); new_state := jsonb_build_object('revoked_at', NEW.revoked_at, 'revoke_reason', NEW.revoke_reason); reason := NEW.revoke_reason;
    ELSE RAISE EXCEPTION 'platform_role_grants_are_append_only'; END IF;
    IF reason IS NULL THEN reason := NEW.grant_reason; END IF;
  ELSE
    entity := 'venue_membership'; entity_key := COALESCE(NEW.id, OLD.id)::text;
    IF TG_OP = 'INSERT' THEN scoped_venue := NEW.venue_id; action_name := 'venue_membership.granted'; new_state := jsonb_build_object('user_id', NEW.user_id, 'venue_id', NEW.venue_id, 'role', NEW.role); reason := NEW.grant_reason;
    ELSIF TG_OP = 'UPDATE' AND OLD.revoked_at IS NULL AND NEW.revoked_at IS NOT NULL
      AND (NEW.id, NEW.user_id, NEW.venue_id, NEW.role, NEW.granted_at, NEW.granted_by, NEW.grant_reason)
          IS NOT DISTINCT FROM (OLD.id, OLD.user_id, OLD.venue_id, OLD.role, OLD.granted_at, OLD.granted_by, OLD.grant_reason) THEN
      scoped_venue := OLD.venue_id; action_name := 'venue_membership.revoked'; old_state := jsonb_build_object('user_id', OLD.user_id, 'venue_id', OLD.venue_id, 'role', OLD.role); new_state := jsonb_build_object('revoked_at', NEW.revoked_at); reason := NEW.revoke_reason;
    ELSE RAISE EXCEPTION 'venue_membership_grants_are_append_only'; END IF;
  END IF;
  INSERT INTO public.audit_events(actor_user_id, actor_role, action, entity_type, entity_id, venue_id,
                                  request_id, operation_id, reason, before_state, after_state)
  VALUES (app_private.current_actor_id(), app_private.current_actor_role(), action_name, entity, entity_key,
          scoped_venue,
          NULLIF(current_setting('request.headers', true), '')::jsonb ->> 'x-request-id',
          txid_current()::text, COALESCE(reason, 'system operation'), old_state, new_state);
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS audit_platform_role_change ON public.platform_roles;
CREATE TRIGGER audit_platform_role_change AFTER INSERT OR UPDATE ON public.platform_roles
FOR EACH ROW EXECUTE FUNCTION app_private.audit_identity_change();
DROP TRIGGER IF EXISTS audit_venue_membership_change ON public.venue_memberships;
CREATE TRIGGER audit_venue_membership_change AFTER INSERT OR UPDATE ON public.venue_memberships
FOR EACH ROW EXECUTE FUNCTION app_private.audit_identity_change();

-- Replace exactly ten hashed recovery codes only from an MFA-verified admin session.
CREATE OR REPLACE FUNCTION app_private.replace_super_admin_recovery_codes(code_hashes text[])
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, app_private
AS $$
DECLARE actor uuid := app_private.current_actor_id();
BEGIN
  IF NOT app_private.is_super_admin() OR NOT app_private.current_aal2() THEN
    RAISE EXCEPTION 'admin_mfa_required' USING ERRCODE = '42501';
  END IF;
  IF COALESCE(array_length(code_hashes, 1), 0) <> 10 OR EXISTS (
    SELECT 1 FROM unnest(code_hashes) h WHERE h !~ '^[0-9a-f]{64}$'
  ) OR (SELECT count(DISTINCT h) FROM unnest(code_hashes) h) <> 10 THEN
    RAISE EXCEPTION 'ten_unique_sha256_hashes_required' USING ERRCODE = '22023';
  END IF;
  DELETE FROM app_private.super_admin_recovery_codes WHERE user_id = actor;
  INSERT INTO app_private.super_admin_recovery_codes(user_id, code_hash)
  SELECT actor, h FROM unnest(code_hashes) h;
  INSERT INTO public.audit_events(actor_user_id, actor_role, action, entity_type, entity_id, request_id, operation_id, reason, after_state)
  VALUES (actor, 'super_admin', 'super_admin.recovery_codes.regenerated', 'super_admin', actor::text,
          NULLIF(current_setting('request.headers', true), '')::jsonb ->> 'x-request-id', txid_current()::text,
          'MFA-verified code regeneration', jsonb_build_object('code_count', 10));
  RETURN 10;
END;
$$;

-- A code permits TOTP re-enrollment only. It never satisfies the AAL2 authorization helper.
CREATE OR REPLACE FUNCTION app_private.consume_super_admin_recovery_code(p_code_hash text)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, app_private
AS $$
DECLARE
  actor uuid := app_private.current_actor_id();
  recent_failures integer;
BEGIN
  IF actor IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.platform_roles r WHERE r.user_id = actor AND r.role = 'super_admin' AND r.revoked_at IS NULL
  ) OR app_private.current_aal2() OR NOT app_private.current_session_is_active('super_admin') THEN
    RAISE EXCEPTION 'recovery_not_available' USING ERRCODE = '42501';
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(actor::text, 0));
  SELECT count(*) INTO recent_failures FROM app_private.super_admin_recovery_attempts a
    WHERE a.user_id = actor AND NOT a.succeeded
      AND a.attempted_at > statement_timestamp() - interval '15 minutes';
  IF recent_failures >= 5 THEN
    INSERT INTO app_private.super_admin_recovery_attempts(user_id, succeeded) VALUES (actor, false);
    INSERT INTO public.audit_events(actor_user_id, actor_role, action, entity_type, entity_id,
      request_id, operation_id, reason, after_state)
    VALUES (actor, 'super_admin', 'super_admin.recovery_code.rate_limited', 'super_admin', actor::text,
      NULLIF(current_setting('request.headers', true), '')::jsonb ->> 'x-request-id', txid_current()::text,
      'Recovery attempt rate limit reached', jsonb_build_object('window_minutes', 15));
    RETURN false;
  END IF;
  UPDATE app_private.super_admin_recovery_codes c SET used_at = statement_timestamp()
  WHERE c.user_id = actor AND c.code_hash = p_code_hash AND c.used_at IS NULL;
  IF NOT FOUND THEN
    INSERT INTO app_private.super_admin_recovery_attempts(user_id, succeeded)
    VALUES (actor, false);
    INSERT INTO public.audit_events(actor_user_id, actor_role, action, entity_type, entity_id,
      request_id, operation_id, reason, after_state)
    VALUES (actor, 'super_admin', 'super_admin.recovery_code.failed', 'super_admin', actor::text,
      NULLIF(current_setting('request.headers', true), '')::jsonb ->> 'x-request-id', txid_current()::text,
      'Invalid or previously used recovery code', jsonb_build_object('code_value_logged', false));
    RETURN false;
  END IF;
  INSERT INTO app_private.super_admin_recovery_attempts(user_id, succeeded) VALUES (actor, true);
  INSERT INTO app_private.super_admin_factor_enrollment_grants(user_id, purpose, expires_at)
  VALUES (actor, 'recovery', statement_timestamp() + interval '10 minutes')
  ON CONFLICT (user_id) DO UPDATE SET purpose = 'recovery', created_at = statement_timestamp(),
    factor_id = NULL, expires_at = EXCLUDED.expires_at, consumed_at = NULL, completed_at = NULL;
  INSERT INTO public.audit_events(actor_user_id, actor_role, action, entity_type, entity_id, request_id, operation_id, reason, after_state)
  VALUES (actor, 'super_admin', 'super_admin.recovery_code.used', 'super_admin', actor::text,
          NULLIF(current_setting('request.headers', true), '')::jsonb ->> 'x-request-id', txid_current()::text,
          'Single-use recovery code accepted; TOTP re-enrollment required', jsonb_build_object('single_use', true));
  RETURN true;
END;
$$;

-- This is intentionally callable only by the database owner during first-admin bootstrap.
CREATE OR REPLACE FUNCTION app_private.authorize_initial_super_admin_factor_enrollment(target_user_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, app_private
AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.platform_roles r WHERE r.user_id = target_user_id
                 AND r.role = 'super_admin' AND r.revoked_at IS NULL)
     OR (SELECT count(*) FROM public.platform_roles r WHERE r.role = 'super_admin' AND r.revoked_at IS NULL) <> 1 THEN
    RAISE EXCEPTION 'single_active_super_admin_required' USING ERRCODE = '42501';
  END IF;
  INSERT INTO app_private.super_admin_factor_enrollment_grants(user_id, purpose, expires_at)
  VALUES (target_user_id, 'initial_bootstrap', statement_timestamp() + interval '15 minutes')
  ON CONFLICT (user_id) DO UPDATE SET purpose = 'initial_bootstrap', created_at = statement_timestamp(),
    factor_id = NULL, expires_at = EXCLUDED.expires_at, consumed_at = NULL, completed_at = NULL;
  INSERT INTO public.audit_events(actor_role, action, entity_type, entity_id,
    operation_id, reason, after_state)
  VALUES ('system', 'super_admin.mfa_initial_setup.authorized', 'super_admin', target_user_id::text,
    txid_current()::text, 'Database-owner bootstrap authorization',
    jsonb_build_object('expires_at', statement_timestamp() + interval '15 minutes'));
END;
$$;

CREATE OR REPLACE FUNCTION public.begin_super_admin_factor_enrollment()
RETURNS text LANGUAGE sql SECURITY DEFINER
SET search_path = pg_catalog, app_private
AS $$ SELECT app_private.consume_factor_enrollment_grant() $$;

CREATE OR REPLACE FUNCTION public.release_super_admin_factor_enrollment()
RETURNS boolean LANGUAGE sql SECURITY DEFINER
SET search_path = pg_catalog, app_private
AS $$ SELECT app_private.release_recent_factor_enrollment_grant() $$;

CREATE OR REPLACE FUNCTION public.record_super_admin_factor_enrollment(p_factor_id uuid)
RETURNS boolean LANGUAGE sql SECURITY DEFINER
SET search_path = pg_catalog, app_private
AS $$ SELECT app_private.record_factor_enrollment(p_factor_id) $$;

CREATE OR REPLACE FUNCTION public.authorize_super_admin_factor_verification(p_factor_id uuid)
RETURNS boolean LANGUAGE sql SECURITY DEFINER
SET search_path = pg_catalog, app_private
AS $$ SELECT app_private.authorize_factor_verification(p_factor_id) $$;

CREATE OR REPLACE FUNCTION public.complete_super_admin_factor_enrollment(p_factor_id uuid)
RETURNS boolean LANGUAGE sql SECURITY DEFINER
SET search_path = pg_catalog, app_private
AS $$ SELECT app_private.complete_factor_enrollment(p_factor_id) $$;

CREATE OR REPLACE FUNCTION app_private.revoke_other_app_sessions()
RETURNS void LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, app_private
AS $$
DECLARE actor uuid := app_private.current_actor_id(); sid uuid;
BEGIN
  sid := NULLIF(NULLIF(current_setting('request.jwt.claims', true), '')::jsonb ->> 'session_id', '')::uuid;
  IF actor IS NULL OR sid IS NULL THEN RAISE EXCEPTION 'authenticated_session_required' USING ERRCODE = '42501'; END IF;
  UPDATE app_private.session_activity SET revoked_at = statement_timestamp()
  WHERE user_id = actor AND session_id <> sid AND revoked_at IS NULL;
END;
$$;

CREATE OR REPLACE FUNCTION public.replace_super_admin_recovery_codes(code_hashes text[])
RETURNS integer LANGUAGE sql SECURITY DEFINER
SET search_path = pg_catalog, app_private
AS $$ SELECT app_private.replace_super_admin_recovery_codes(code_hashes) $$;
CREATE OR REPLACE FUNCTION public.consume_super_admin_recovery_code(p_code_hash text)
RETURNS boolean LANGUAGE sql SECURITY DEFINER
SET search_path = pg_catalog, app_private
AS $$ SELECT app_private.consume_super_admin_recovery_code(p_code_hash) $$;
REVOKE ALL ON FUNCTION public.replace_super_admin_recovery_codes(text[]), public.consume_super_admin_recovery_code(text) FROM PUBLIC;

ALTER TABLE public.markets ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.cities ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.venues ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.platform_roles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.venue_memberships ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.audit_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE app_private.super_admin_recovery_codes ENABLE ROW LEVEL SECURITY;
ALTER TABLE app_private.super_admin_recovery_attempts ENABLE ROW LEVEL SECURITY;
ALTER TABLE app_private.super_admin_factor_enrollment_grants ENABLE ROW LEVEL SECURITY;
ALTER TABLE app_private.session_activity ENABLE ROW LEVEL SECURITY;
ALTER TABLE app_private.sms_send_buckets ENABLE ROW LEVEL SECURITY;

CREATE POLICY markets_enabled_read ON public.markets FOR SELECT USING (is_enabled);
CREATE POLICY cities_enabled_read ON public.cities FOR SELECT USING (
  cities.is_enabled AND EXISTS (SELECT 1 FROM public.markets m WHERE m.id = cities.market_id AND m.is_enabled)
);
CREATE POLICY venues_public_read ON public.venues FOR SELECT USING (
  venues.publication_status = 'published'
  AND EXISTS (SELECT 1 FROM public.markets m WHERE m.id = venues.market_id AND m.is_enabled)
  AND EXISTS (SELECT 1 FROM public.cities c WHERE c.id = venues.city_id AND c.market_id = venues.market_id AND c.is_enabled)
);
CREATE POLICY venues_assigned_owner_read ON public.venues FOR SELECT USING (app_private.owns_venue(id));
CREATE POLICY profiles_self_read ON public.profiles FOR SELECT USING (user_id = app_private.current_actor_id() AND app_private.current_session_is_active('customer'));
CREATE POLICY profiles_self_insert ON public.profiles FOR INSERT WITH CHECK (user_id = app_private.current_actor_id() AND app_private.current_session_is_active('customer'));
CREATE POLICY profiles_self_update ON public.profiles FOR UPDATE USING (user_id = app_private.current_actor_id() AND app_private.current_session_is_active('customer')) WITH CHECK (user_id = app_private.current_actor_id() AND app_private.current_session_is_active('customer'));
CREATE POLICY memberships_self_or_admin_read ON public.venue_memberships FOR SELECT USING ((user_id = app_private.current_actor_id() AND app_private.current_session_is_active('venue_admin')) OR app_private.is_super_admin());
CREATE POLICY roles_admin_read ON public.platform_roles FOR SELECT USING (app_private.is_super_admin());
CREATE POLICY audit_admin_read ON public.audit_events FOR SELECT USING (app_private.is_super_admin());

REVOKE ALL ON public.markets, public.cities, public.profiles, public.venues,
  public.platform_roles, public.venue_memberships, public.audit_events
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON app_private.super_admin_recovery_codes, app_private.super_admin_recovery_attempts,
  app_private.super_admin_factor_enrollment_grants, app_private.session_activity,
  app_private.sms_send_buckets
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON SEQUENCE public.audit_events_id_seq FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON SEQUENCE app_private.super_admin_recovery_attempts_id_seq FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA app_private FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.replace_super_admin_recovery_codes(text[]),
  public.consume_super_admin_recovery_code(text) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.begin_super_admin_factor_enrollment() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.release_super_admin_factor_enrollment() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.record_super_admin_factor_enrollment(uuid),
  public.authorize_super_admin_factor_verification(uuid),
  public.complete_super_admin_factor_enrollment(uuid) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.authorize_saha_sms_send(text) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION app_private.authorize_initial_super_admin_factor_enrollment(uuid)
  FROM PUBLIC, anon, authenticated, service_role;

-- Supabase Cloud currently has permissive postgres default ACLs; clear them for future objects too.
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE ALL PRIVILEGES ON TABLES FROM PUBLIC, anon, authenticated, service_role;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE ALL PRIVILEGES ON SEQUENCES FROM PUBLIC, anon, authenticated, service_role;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC, anon, authenticated, service_role;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA app_private
  REVOKE ALL PRIVILEGES ON TABLES FROM PUBLIC, anon, authenticated, service_role;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA app_private
  REVOKE ALL PRIVILEGES ON SEQUENCES FROM PUBLIC, anon, authenticated, service_role;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA app_private
  REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC, anon, authenticated, service_role;

DO $$
DECLARE role_name text;
BEGIN
  FOREACH role_name IN ARRAY ARRAY['anon', 'authenticated'] LOOP
    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = role_name) THEN
      EXECUTE format('GRANT USAGE ON SCHEMA public TO %I', role_name);
      EXECUTE format('GRANT USAGE ON SCHEMA app_private TO %I', role_name);
      EXECUTE format('GRANT SELECT ON public.markets, public.cities TO %I', role_name);
      EXECUTE format('GRANT SELECT (id, market_id, city_id, display_name, publication_status) ON public.venues TO %I', role_name);
      EXECUTE format('GRANT EXECUTE ON FUNCTION app_private.current_actor_id(), app_private.current_aal2(), app_private.current_actor_role(), app_private.is_super_admin(), app_private.owns_venue(uuid), app_private.current_session_is_active(text) TO %I', role_name);
    END IF;
  END LOOP;
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    GRANT USAGE ON SCHEMA app_private TO authenticated;
    GRANT SELECT ON public.profiles TO authenticated;
    GRANT INSERT (user_id, display_name, locale), UPDATE (display_name, locale) ON public.profiles TO authenticated;
    GRANT SELECT ON public.platform_roles, public.venue_memberships, public.audit_events TO authenticated;
    -- Recovery operations are reachable only through the checked public wrappers;
    -- never expose the SECURITY DEFINER implementation functions directly.
    GRANT EXECUTE ON FUNCTION app_private.touch_current_session() TO authenticated;
    GRANT EXECUTE ON FUNCTION app_private.revoke_other_app_sessions() TO authenticated;
    GRANT EXECUTE ON FUNCTION public.replace_super_admin_recovery_codes(text[]), public.consume_super_admin_recovery_code(text) TO authenticated;
    GRANT EXECUTE ON FUNCTION public.begin_super_admin_factor_enrollment() TO authenticated;
    GRANT EXECUTE ON FUNCTION public.release_super_admin_factor_enrollment() TO authenticated;
    GRANT EXECUTE ON FUNCTION public.record_super_admin_factor_enrollment(uuid),
      public.authorize_super_admin_factor_verification(uuid),
      public.complete_super_admin_factor_enrollment(uuid) TO authenticated;
  END IF;
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'service_role') THEN
    GRANT EXECUTE ON FUNCTION public.authorize_saha_sms_send(text) TO service_role;
  END IF;
END;
$$;
