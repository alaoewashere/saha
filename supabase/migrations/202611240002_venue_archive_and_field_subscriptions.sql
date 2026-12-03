-- Local forward-migration proposal for independently subscribed fields and
-- audited venue archival. Do not apply to a hosted project without the
-- repository's migration review and exact-checksum approval.

ALTER TABLE public.venues
  ADD COLUMN archived_at timestamptz,
  ADD COLUMN archived_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  ADD COLUMN archive_reason text;

ALTER TABLE public.venues
  DROP CONSTRAINT IF EXISTS venues_publication_status_check,
  ADD CONSTRAINT venues_publication_status_check
    CHECK (publication_status IN ('draft', 'pending_review', 'published', 'suspended', 'archived')),
  ADD CONSTRAINT venues_archive_metadata_check
    CHECK (
      (archived_at IS NULL AND archived_by IS NULL AND archive_reason IS NULL)
      OR (
        archived_at IS NOT NULL
        AND archived_by IS NOT NULL
        AND length(btrim(archive_reason)) BETWEEN 1 AND 500
      )
    ),
  ADD CONSTRAINT venues_archived_status_check
    CHECK ((publication_status = 'archived') = (archived_at IS NOT NULL));

-- One subscription record per canonical field. Null term boundaries mean the
-- subscription is attached but activation is still pending; no trial starts
-- until the approved publication workflow is configured and actually runs.
CREATE TABLE public.venue_subscriptions (
  venue_id uuid PRIMARY KEY REFERENCES public.venues(id) ON DELETE RESTRICT,
  monthly_price_minor bigint NOT NULL CHECK (monthly_price_minor > 0),
  currency_code text NOT NULL CHECK (currency_code IN ('IQD', 'TRY')),
  trial_started_at timestamptz,
  term_start_at timestamptz,
  term_end_at timestamptz,
  grace_ends_at timestamptz,
  state_version bigint NOT NULL DEFAULT 1 CHECK (state_version > 0),
  created_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  updated_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  CHECK ((currency_code = 'IQD' AND monthly_price_minor = 30000)
      OR (currency_code = 'TRY' AND monthly_price_minor = 125000)),
  CHECK (pg_catalog.num_nonnulls(term_start_at, term_end_at, grace_ends_at) IN (0, 3)),
  CHECK (term_start_at IS NULL OR term_end_at > term_start_at),
  CHECK (term_end_at IS NULL OR grace_ends_at = term_end_at + interval '3 days')
);

ALTER TABLE public.venue_subscriptions ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.venue_subscriptions FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION app_private.ensure_field_subscription()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  INSERT INTO public.venue_subscriptions (
    venue_id, monthly_price_minor, currency_code
  )
  VALUES (
    NEW.id,
    CASE NEW.market_id WHEN 'IQ' THEN 30000 ELSE 125000 END,
    NEW.currency_code
  );
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION app_private.ensure_field_subscription() FROM PUBLIC, anon, authenticated, service_role;
CREATE TRIGGER venues_ensure_field_subscription
  AFTER INSERT ON public.venues
  FOR EACH ROW EXECUTE FUNCTION app_private.ensure_field_subscription();

INSERT INTO public.venue_subscriptions (venue_id, monthly_price_minor, currency_code)
SELECT v.id,
       CASE v.market_id WHEN 'IQ' THEN 30000 ELSE 125000 END,
       v.currency_code
FROM public.venues AS v
ON CONFLICT (venue_id) DO NOTHING;

CREATE FUNCTION app_private.protect_archived_venue_history()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'venue deletion is disabled; archive the venue instead' USING ERRCODE = '42501';
  END IF;
  IF OLD.archived_at IS NOT NULL THEN
    RAISE EXCEPTION 'archived venue records are immutable' USING ERRCODE = '55000';
  END IF;
  IF NEW.publication_status = 'archived' AND NOT app_private.is_super_admin() THEN
    RAISE EXCEPTION 'super_admin_required_to_archive_venue' USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION app_private.protect_archived_venue_history() FROM PUBLIC, anon, authenticated, service_role;
CREATE TRIGGER venues_archive_immutability
  BEFORE UPDATE OR DELETE ON public.venues
  FOR EACH ROW EXECUTE FUNCTION app_private.protect_archived_venue_history();

-- Retain existing ownership history, but never attach a new owner to an
-- archived field. Revocation of an old membership remains allowed.
CREATE FUNCTION app_private.reject_archived_venue_membership_assignment()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF TG_OP = 'UPDATE' THEN
    IF NEW.venue_id IS DISTINCT FROM OLD.venue_id THEN
      RAISE EXCEPTION 'venue_membership_venue_is_immutable' USING ERRCODE = '55000';
    END IF;
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.venues AS v
    WHERE v.id = NEW.venue_id AND v.archived_at IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'cannot_assign_owner_to_archived_venue' USING ERRCODE = '55000';
  END IF;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION app_private.reject_archived_venue_membership_assignment() FROM PUBLIC, anon, authenticated, service_role;
CREATE TRIGGER venue_memberships_reject_archived_assignment
  BEFORE INSERT OR UPDATE OF venue_id ON public.venue_memberships
  FOR EACH ROW EXECUTE FUNCTION app_private.reject_archived_venue_membership_assignment();

CREATE FUNCTION app_private.reject_archived_venue_profile_mutation()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  field_id uuid;
BEGIN
  field_id := CASE WHEN TG_OP = 'DELETE' THEN OLD.venue_id ELSE NEW.venue_id END;
  IF TG_OP = 'UPDATE' THEN
    PERFORM 1 FROM public.venues AS v
    WHERE v.id IN (OLD.venue_id, NEW.venue_id) FOR UPDATE;
    IF EXISTS (
      SELECT 1 FROM public.venues AS v
      WHERE v.id IN (OLD.venue_id, NEW.venue_id) AND v.archived_at IS NOT NULL
    ) THEN
      RAISE EXCEPTION 'archived venue details are read only' USING ERRCODE = '55000';
    END IF;
  ELSE
    PERFORM 1 FROM public.venues AS v WHERE v.id = field_id FOR UPDATE;
    IF EXISTS (
      SELECT 1 FROM public.venues AS v
      WHERE v.id = field_id AND v.archived_at IS NOT NULL
    ) THEN
      RAISE EXCEPTION 'archived venue details are read only' USING ERRCODE = '55000';
    END IF;
  END IF;
  IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION app_private.reject_archived_venue_profile_mutation() FROM PUBLIC, anon, authenticated, service_role;
CREATE TRIGGER venue_photos_archived_read_only
  BEFORE INSERT OR UPDATE OR DELETE ON public.venue_photos
  FOR EACH ROW EXECUTE FUNCTION app_private.reject_archived_venue_profile_mutation();
CREATE TRIGGER venue_facilities_archived_read_only
  BEFORE INSERT OR UPDATE OR DELETE ON public.venue_facilities
  FOR EACH ROW EXECUTE FUNCTION app_private.reject_archived_venue_profile_mutation();
CREATE TRIGGER venue_hours_archived_read_only
  BEFORE INSERT OR UPDATE OR DELETE ON public.venue_opening_hours
  FOR EACH ROW EXECUTE FUNCTION app_private.reject_archived_venue_profile_mutation();
CREATE TRIGGER venue_change_requests_archived_read_only
  BEFORE INSERT OR UPDATE OR DELETE ON public.venue_change_requests
  FOR EACH ROW EXECUTE FUNCTION app_private.reject_archived_venue_profile_mutation();

CREATE FUNCTION public.owner_list_field_subscriptions()
RETURNS TABLE (
  venue_id uuid,
  monthly_price_minor bigint,
  currency_code text,
  lifecycle_status text,
  trial_started_at timestamptz,
  term_start_at timestamptz,
  term_end_at timestamptz,
  grace_ends_at timestamptz
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT v.id,
         s.monthly_price_minor,
         s.currency_code,
         CASE
           WHEN v.archived_at IS NOT NULL THEN 'archived'
           WHEN s.term_end_at IS NULL THEN 'pending_activation'
           WHEN s.term_start_at > pg_catalog.statement_timestamp() THEN 'scheduled'
           WHEN s.trial_started_at IS NOT NULL AND s.term_end_at > pg_catalog.statement_timestamp() THEN 'trial_active'
           WHEN s.term_end_at > pg_catalog.statement_timestamp() THEN 'active_paid'
           WHEN s.grace_ends_at > pg_catalog.statement_timestamp() THEN 'grace'
           ELSE 'expired_restricted'
         END,
         s.trial_started_at,
         s.term_start_at,
         s.term_end_at,
         s.grace_ends_at
  FROM public.venue_memberships AS m
  JOIN public.venues AS v ON v.id = m.venue_id
  JOIN public.venue_subscriptions AS s ON s.venue_id = v.id
  WHERE app_private.is_active_owner_session()
    AND m.user_id = app_private.current_actor_id()
    AND m.revoked_at IS NULL
    AND m.active_from <= pg_catalog.statement_timestamp()
    AND (m.active_until IS NULL OR m.active_until > pg_catalog.statement_timestamp())
$$;

REVOKE ALL ON FUNCTION public.owner_list_field_subscriptions() FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.owner_list_field_subscriptions() TO authenticated;

CREATE FUNCTION public.admin_list_field_subscriptions()
RETURNS TABLE (
  venue_id uuid,
  monthly_price_minor bigint,
  currency_code text,
  lifecycle_status text,
  trial_started_at timestamptz,
  term_start_at timestamptz,
  term_end_at timestamptz,
  grace_ends_at timestamptz
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT v.id,
         s.monthly_price_minor,
         s.currency_code,
         CASE
           WHEN v.archived_at IS NOT NULL THEN 'archived'
           WHEN s.term_end_at IS NULL THEN 'pending_activation'
           WHEN s.term_start_at > pg_catalog.statement_timestamp() THEN 'scheduled'
           WHEN s.trial_started_at IS NOT NULL AND s.term_end_at > pg_catalog.statement_timestamp() THEN 'trial_active'
           WHEN s.term_end_at > pg_catalog.statement_timestamp() THEN 'active_paid'
           WHEN s.grace_ends_at > pg_catalog.statement_timestamp() THEN 'grace'
           ELSE 'expired_restricted'
         END,
         s.trial_started_at,
         s.term_start_at,
         s.term_end_at,
         s.grace_ends_at
  FROM public.venues AS v
  JOIN public.venue_subscriptions AS s ON s.venue_id = v.id
  WHERE app_private.is_super_admin()
$$;

REVOKE ALL ON FUNCTION public.admin_list_field_subscriptions() FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.admin_list_field_subscriptions() TO authenticated;

CREATE OR REPLACE FUNCTION public.owner_submit_additional_field_application(
  p_submission_key uuid,
  p_owner_name text,
  p_market text,
  p_city uuid,
  p_name text,
  p_area text,
  p_address text,
  p_latitude numeric,
  p_longitude numeric,
  p_description text,
  p_phone text,
  p_hourly_minor bigint,
  p_extra jsonb
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  actor uuid := app_private.current_actor_id();
  application_id uuid;
  currency text;
  opening_time text;
  closing_time text;
  allowed_facilities text[] := ARRAY[
    'artificial_turf','natural_grass','indoor_field','outdoor_field','covered_roof','floodlights',
    '5v5','6v6','7v7','11v11','scoreboard','spectator_seating','player_amenities',
    'changing_rooms','showers','toilets','lockers','first_aid_kit','drinking_water',
    'football_provided','training_bibs','equipment_rental','free_parking','paid_parking',
    'cafe','snacks_drinks','wifi','air_conditioning','heating','prayer_room',
    'security_cameras','wheelchair_access','referee_available','match_recording',
    'live_streaming','photography','coaching','equipment_shop'
  ];
BEGIN
  IF actor IS NULL
    OR NOT app_private.is_active_owner_session()
    OR NOT EXISTS (
      SELECT 1 FROM auth.users AS u
      WHERE u.id = actor AND NOT u.is_anonymous AND u.deleted_at IS NULL
    )
    OR NOT EXISTS (
      SELECT 1 FROM public.venue_memberships AS m
      WHERE m.user_id = actor
        AND m.revoked_at IS NULL
        AND m.active_from <= pg_catalog.statement_timestamp()
        AND (m.active_until IS NULL OR m.active_until > pg_catalog.statement_timestamp())
    )
    OR p_submission_key IS NULL
    OR pg_catalog.length(pg_catalog.btrim(pg_catalog.coalesce(p_owner_name, ''))) NOT BETWEEN 2 AND 120
    OR p_market IS NULL OR p_market NOT IN ('IQ', 'TR')
    OR p_city IS NULL
    OR pg_catalog.length(pg_catalog.btrim(pg_catalog.coalesce(p_name, ''))) NOT BETWEEN 2 AND 160
    OR (p_area IS NOT NULL AND pg_catalog.length(pg_catalog.btrim(p_area)) NOT BETWEEN 1 AND 160)
    OR pg_catalog.length(pg_catalog.btrim(pg_catalog.coalesce(p_address, ''))) NOT BETWEEN 3 AND 500
    OR p_latitude IS NULL OR p_longitude IS NULL
    OR p_latitude NOT BETWEEN -90 AND 90 OR p_longitude NOT BETWEEN -180 AND 180
    OR (p_description IS NOT NULL AND pg_catalog.length(p_description) > 4000)
    OR (p_phone IS NOT NULL AND pg_catalog.length(p_phone) NOT BETWEEN 5 AND 32)
    OR p_hourly_minor IS NULL OR p_hourly_minor <= 0
    OR p_extra IS NULL
    OR pg_catalog.jsonb_typeof(p_extra) <> 'object'
    OR pg_catalog.octet_length(p_extra::text) > 65536 THEN
    RAISE EXCEPTION 'invalid_additional_field_application' USING ERRCODE = '22023';
  END IF;

  IF pg_catalog.jsonb_typeof(p_extra->'opening_hours') <> 'object'
    OR pg_catalog.jsonb_typeof(p_extra->'facilities') <> 'array'
    OR pg_catalog.jsonb_typeof(p_extra->'photo_paths') <> 'array' THEN
    RAISE EXCEPTION 'invalid_additional_field_details' USING ERRCODE = '22023';
  END IF;
  IF pg_catalog.jsonb_array_length(p_extra->'facilities') > 38
    OR pg_catalog.jsonb_array_length(p_extra->'photo_paths') > 6
    OR EXISTS (
      SELECT 1
      FROM pg_catalog.jsonb_array_elements_text(p_extra->'facilities') AS f(value)
      WHERE NOT (f.value = ANY (allowed_facilities))
    )
    OR EXISTS (
      SELECT 1
      FROM pg_catalog.jsonb_array_elements_text(p_extra->'photo_paths') AS p(value)
      WHERE p.value NOT LIKE actor::text || '/%'
         OR NOT EXISTS (
           SELECT 1 FROM storage.objects AS o
           WHERE o.bucket_id = 'venue-onboarding' AND o.name = p.value
         )
    ) THEN
    RAISE EXCEPTION 'invalid_additional_field_details' USING ERRCODE = '22023';
  END IF;

  opening_time := p_extra->'opening_hours'->>'opens';
  closing_time := p_extra->'opening_hours'->>'closes';
  IF opening_time IS NULL OR closing_time IS NULL
     OR opening_time !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'
     OR closing_time !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'
     OR opening_time = closing_time THEN
    RAISE EXCEPTION 'invalid_additional_field_hours' USING ERRCODE = '22023';
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(actor::text || ':' || p_submission_key::text, 0)
  );
  SELECT a.id INTO application_id
  FROM public.venue_applications AS a
  WHERE a.applicant_user_id = actor AND a.submission_key = p_submission_key;
  IF application_id IS NOT NULL THEN
    RETURN application_id;
  END IF;

  SELECT m.currency_code INTO currency
  FROM public.markets AS m
  JOIN public.cities AS c ON c.market_id = m.id
  WHERE m.id = p_market AND c.id = p_city AND m.is_enabled AND c.is_enabled;
  IF currency IS NULL THEN
    RAISE EXCEPTION 'invalid_market_city' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.profiles (user_id, display_name)
  VALUES (actor, pg_catalog.btrim(p_owner_name))
  ON CONFLICT (user_id) DO UPDATE
    SET display_name = EXCLUDED.display_name,
        updated_at = pg_catalog.statement_timestamp();

  INSERT INTO public.venue_applications (
    applicant_user_id, market_id, city_id, display_name, address,
    contact_phone, hourly_price_minor, currency_code, area, latitude,
    longitude, description, submission_key, application_extra
  )
  VALUES (
    actor, p_market, p_city, pg_catalog.btrim(p_name), pg_catalog.btrim(p_address),
    pg_catalog.nullif(pg_catalog.btrim(p_phone), ''), p_hourly_minor, currency,
    pg_catalog.nullif(pg_catalog.btrim(p_area), ''), p_latitude, p_longitude,
    pg_catalog.nullif(pg_catalog.btrim(p_description), ''), p_submission_key,
    pg_catalog.coalesce(p_extra, '{}'::jsonb)
  )
  RETURNING id INTO application_id;

  INSERT INTO public.audit_events (
    actor_user_id, actor_role, action, entity_type, entity_id,
    operation_id, reason, after_state
  )
  VALUES (
    actor, 'venue_owner', 'venue.application_submitted', 'venue_application',
    application_id::text, pg_catalog.gen_random_uuid(),
    'Venue owner submitted an additional independent field for review',
    pg_catalog.jsonb_build_object('status', 'submitted', 'submission_key', p_submission_key)
  );
  RETURN application_id;
END;
$$;

REVOKE ALL ON FUNCTION public.owner_submit_additional_field_application(
  uuid,text,text,uuid,text,text,text,numeric,numeric,text,text,bigint,jsonb
) FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.owner_submit_additional_field_application(
  uuid,text,text,uuid,text,text,text,numeric,numeric,text,text,bigint,jsonb
) TO authenticated;

CREATE FUNCTION public.admin_archive_venue(p_venue uuid, p_reason text)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  actor uuid := app_private.current_actor_id();
  old_row public.venues%ROWTYPE;
BEGIN
  IF NOT app_private.is_super_admin()
    OR p_venue IS NULL
    OR pg_catalog.length(pg_catalog.btrim(pg_catalog.coalesce(p_reason, ''))) NOT BETWEEN 1 AND 500 THEN
    RAISE EXCEPTION 'not_authorized_or_invalid_venue_archive' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO old_row
  FROM public.venues
  WHERE id = p_venue
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'venue_not_found' USING ERRCODE = 'P0002';
  END IF;
  IF old_row.archived_at IS NOT NULL THEN
    RAISE EXCEPTION 'venue_already_archived' USING ERRCODE = '55000';
  END IF;

  UPDATE public.venues
  SET publication_status = 'archived',
      published_at = NULL,
      archived_at = pg_catalog.statement_timestamp(),
      archived_by = actor,
      archive_reason = pg_catalog.btrim(p_reason),
      updated_at = pg_catalog.statement_timestamp()
  WHERE id = p_venue;

  INSERT INTO public.audit_events (
    actor_user_id, actor_role, action, entity_type, entity_id,
    operation_id, reason, before_state, after_state
  )
  VALUES (
    actor, 'super_admin', 'venue.archived', 'venue', p_venue::text,
    pg_catalog.gen_random_uuid(), pg_catalog.btrim(p_reason),
    pg_catalog.jsonb_build_object('publication_status', old_row.publication_status),
    pg_catalog.jsonb_build_object('publication_status', 'archived', 'archived_at', pg_catalog.statement_timestamp())
  );
  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_archive_venue(uuid, text) FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.admin_archive_venue(uuid, text) TO authenticated;

-- Keep the existing fail-closed publishing guard and prevent an archived field
-- from being moved back into an active publication state through this RPC.
CREATE OR REPLACE FUNCTION public.admin_set_venue_publication(
  p_venue uuid, p_status text, p_reason text
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  actor uuid := app_private.current_actor_id();
  old_row public.venues%ROWTYPE;
BEGIN
  IF NOT app_private.is_super_admin()
    OR p_status NOT IN ('draft', 'suspended')
    OR pg_catalog.length(pg_catalog.btrim(pg_catalog.coalesce(p_reason, ''))) NOT BETWEEN 1 AND 500 THEN
    RAISE EXCEPTION 'not_authorized_or_invalid_publication' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO old_row FROM public.venues WHERE id = p_venue FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'venue_not_found' USING ERRCODE = 'P0002';
  END IF;
  IF old_row.archived_at IS NOT NULL THEN
    RAISE EXCEPTION 'venue_archived' USING ERRCODE = '55000';
  END IF;

  UPDATE public.venues
  SET publication_status = p_status,
      published_at = NULL,
      updated_at = pg_catalog.statement_timestamp()
  WHERE id = p_venue;

  INSERT INTO public.audit_events (
    actor_user_id, actor_role, action, entity_type, entity_id,
    operation_id, reason, before_state, after_state
  )
  VALUES (
    actor, 'super_admin', 'venue.publication_changed', 'venue', p_venue::text,
    pg_catalog.gen_random_uuid(), pg_catalog.btrim(p_reason),
    pg_catalog.jsonb_build_object('publication_status', old_row.publication_status),
    pg_catalog.jsonb_build_object('publication_status', p_status)
  );
  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_set_venue_publication(uuid, text, text) FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.admin_set_venue_publication(uuid, text, text) TO authenticated;

NOTIFY pgrst, 'reload schema';
