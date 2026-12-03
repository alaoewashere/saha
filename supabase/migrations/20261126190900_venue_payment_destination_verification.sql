-- Real, append-only owner payment destination verification records.
-- Also repair Super Admin venue saves so opening hours are replaced atomically.
-- Do not apply until this exact SQL and checksum are approved for Development.

CREATE OR REPLACE FUNCTION public.admin_save_venue_profile_with_media(
  p_venue uuid,
  p_name text,
  p_area text,
  p_address text,
  p_latitude numeric,
  p_longitude numeric,
  p_description text,
  p_phone text,
  p_hourly_price_minor bigint,
  p_facilities text[],
  p_photo_urls text[],
  p_photo_paths text[],
  p_hours jsonb
) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public, app_private, auth, storage
AS $$
DECLARE
  actor uuid := app_private.current_actor_id();
  before_row jsonb;
  item jsonb;
  day_number smallint;
  is_day_closed boolean;
  is_day_24_hours boolean;
  open_time time;
  close_time time;
  facility_key text;
  photo_url_value text;
  photo_path_value text;
  position_value integer := 0;
BEGIN
  IF NOT app_private.is_super_admin()
    OR p_venue IS NULL
    OR length(btrim(coalesce(p_name, ''))) NOT BETWEEN 2 AND 160
    OR length(btrim(coalesce(p_address, ''))) NOT BETWEEN 3 AND 500
    OR (p_area IS NOT NULL AND length(btrim(p_area)) NOT BETWEEN 1 AND 160)
    OR (p_description IS NOT NULL AND length(p_description) > 4000)
    OR (p_phone IS NOT NULL AND length(btrim(p_phone)) NOT BETWEEN 5 AND 32)
    OR p_hourly_price_minor IS NULL OR p_hourly_price_minor <= 0
    OR ((p_latitude IS NULL) <> (p_longitude IS NULL))
    OR (p_latitude IS NOT NULL AND p_latitude NOT BETWEEN -90 AND 90)
    OR (p_longitude IS NOT NULL AND p_longitude NOT BETWEEN -180 AND 180)
    OR coalesce(cardinality(p_facilities), 0) > 38
    OR coalesce(cardinality(p_photo_urls), 0) + coalesce(cardinality(p_photo_paths), 0) > 10
    OR p_hours IS NULL OR jsonb_typeof(p_hours) <> 'array'
    OR jsonb_array_length(p_hours) <> 7
    OR (SELECT count(DISTINCT (entry->>'weekday')::smallint)
        FROM jsonb_array_elements(p_hours) AS e(entry)) <> 7 THEN
    RAISE EXCEPTION 'not_authorized_or_invalid_venue_profile' USING ERRCODE = '42501';
  END IF;

  IF EXISTS (
    SELECT 1 FROM unnest(coalesce(p_facilities, '{}'::text[])) AS f(value)
    WHERE value <> ALL (ARRAY[
      'artificial_turf','natural_grass','indoor_field','outdoor_field','covered_roof','floodlights',
      '5v5','6v6','7v7','11v11','scoreboard','spectator_seating',
      'player_amenities','changing_rooms','showers','toilets','lockers','first_aid_kit','drinking_water','football_provided','training_bibs','equipment_rental',
      'free_parking','paid_parking','cafe','snacks_drinks','wifi','air_conditioning','heating','prayer_room','security_cameras','wheelchair_access',
      'referee_available','match_recording','live_streaming','photography','coaching','equipment_shop'
    ])
  ) OR cardinality(coalesce(p_facilities, '{}'::text[])) <> (
    SELECT count(DISTINCT value) FROM unnest(coalesce(p_facilities, '{}'::text[])) AS f(value)
  ) THEN
    RAISE EXCEPTION 'invalid_venue_facility' USING ERRCODE = '22023';
  END IF;

  IF EXISTS (
    SELECT 1 FROM unnest(coalesce(p_photo_urls, '{}'::text[])) AS u(value)
    WHERE value !~ '^https://[^[:space:]]+$' OR length(value) > 2048
  ) OR cardinality(coalesce(p_photo_urls, '{}'::text[])) <> (
    SELECT count(DISTINCT value) FROM unnest(coalesce(p_photo_urls, '{}'::text[])) AS u(value)
  ) THEN
    RAISE EXCEPTION 'invalid_venue_photo_url' USING ERRCODE = '22023';
  END IF;

  IF cardinality(coalesce(p_photo_paths, '{}'::text[])) <> (
    SELECT count(DISTINCT value) FROM unnest(coalesce(p_photo_paths, '{}'::text[])) AS p(value)
  ) OR EXISTS (
    SELECT 1
    FROM unnest(coalesce(p_photo_paths, '{}'::text[])) AS p(value)
    LEFT JOIN storage.objects o ON o.bucket_id = 'venue-onboarding' AND o.name = p.value
    WHERE length(p.value) > 1024 OR o.name IS NULL
      OR coalesce(
        CASE WHEN coalesce(o.metadata->>'size', '') ~ '^[0-9]+$' THEN (o.metadata->>'size')::bigint END,
        10485761
      ) NOT BETWEEN 12 AND 10485760
      OR coalesce(o.metadata->>'mimetype', '') NOT IN ('image/jpeg','image/png','image/webp')
      OR NOT (
        p.value LIKE actor::text || '/%'
        OR EXISTS (SELECT 1 FROM public.venue_photos old WHERE old.venue_id = p_venue AND old.storage_path = p.value)
      )
  ) THEN
    RAISE EXCEPTION 'invalid_private_venue_photo' USING ERRCODE = '22023';
  END IF;

  SELECT jsonb_build_object(
    'venue', to_jsonb(v),
    'facilities', coalesce((SELECT jsonb_agg(f.label ORDER BY f.label) FROM public.venue_facilities f WHERE f.venue_id = p_venue), '[]'::jsonb),
    'photos', coalesce((SELECT jsonb_agg(jsonb_build_object('url', p.photo_url, 'storage_path', p.storage_path, 'position', p.position) ORDER BY p.position) FROM public.venue_photos p WHERE p.venue_id = p_venue), '[]'::jsonb),
    'opening_hours', coalesce((SELECT jsonb_agg(to_jsonb(h) ORDER BY h.weekday) FROM public.venue_opening_hours h WHERE h.venue_id = p_venue), '[]'::jsonb)
  ) INTO before_row
  FROM public.venues v WHERE v.id = p_venue FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'venue_not_found' USING ERRCODE = 'P0002'; END IF;

  UPDATE public.venues
  SET display_name = btrim(p_name), area = nullif(btrim(p_area), ''), address = btrim(p_address),
      latitude = p_latitude, longitude = p_longitude, description = nullif(btrim(p_description), ''),
      contact_phone = nullif(btrim(p_phone), ''), hourly_price_minor = p_hourly_price_minor,
      updated_at = statement_timestamp()
  WHERE id = p_venue;

  DELETE FROM public.venue_facilities WHERE venue_id = p_venue;
  FOREACH facility_key IN ARRAY coalesce(p_facilities, '{}'::text[]) LOOP
    INSERT INTO public.venue_facilities(venue_id, label, created_by)
    VALUES (p_venue, facility_key, actor);
  END LOOP;

  DELETE FROM public.venue_photos WHERE venue_id = p_venue;
  FOREACH photo_url_value IN ARRAY coalesce(p_photo_urls, '{}'::text[]) LOOP
    INSERT INTO public.venue_photos(venue_id, photo_url, position, created_by)
    VALUES (p_venue, photo_url_value, position_value, actor);
    position_value := position_value + 1;
  END LOOP;
  FOREACH photo_path_value IN ARRAY coalesce(p_photo_paths, '{}'::text[]) LOOP
    INSERT INTO public.venue_photos(venue_id, storage_path, position, created_by)
    VALUES (p_venue, photo_path_value, position_value, actor);
    position_value := position_value + 1;
  END LOOP;

  DELETE FROM public.venue_opening_hours WHERE venue_id = p_venue;

  FOR item IN SELECT value FROM jsonb_array_elements(p_hours) LOOP
    day_number := (item->>'weekday')::smallint;
    is_day_closed := coalesce((item->>'is_closed')::boolean, false);
    is_day_24_hours := coalesce((item->>'is_24_hours')::boolean, false);
    open_time := nullif(item->>'opens_at', '')::time;
    close_time := nullif(item->>'closes_at', '')::time;
    IF day_number NOT BETWEEN 0 AND 6
      OR (is_day_closed AND is_day_24_hours)
      OR (NOT is_day_closed AND NOT is_day_24_hours
        AND (open_time IS NULL OR close_time IS NULL OR open_time = close_time)) THEN
      RAISE EXCEPTION 'invalid_venue_opening_hours' USING ERRCODE = '22023';
    END IF;
    INSERT INTO public.venue_opening_hours(venue_id, weekday, opens_at, closes_at, is_closed, is_24_hours, updated_by)
    VALUES (p_venue, day_number,
      CASE WHEN is_day_closed OR is_day_24_hours THEN NULL ELSE open_time END,
      CASE WHEN is_day_closed OR is_day_24_hours THEN NULL ELSE close_time END,
      is_day_closed, is_day_24_hours, actor);
  END LOOP;

  INSERT INTO public.audit_events(actor_user_id, actor_role, action, entity_type, entity_id, operation_id, reason, before_state, after_state)
  VALUES (actor, 'super_admin', 'venue.profile_updated', 'venue', p_venue::text, gen_random_uuid(),
    'Super Admin updated venue listing details, facilities, media references, and opening hours', before_row,
    jsonb_build_object(
      'venue', (SELECT to_jsonb(v) FROM public.venues v WHERE v.id = p_venue),
      'facilities', coalesce((SELECT jsonb_agg(f.label ORDER BY f.label) FROM public.venue_facilities f WHERE f.venue_id = p_venue), '[]'::jsonb),
      'photos', coalesce((SELECT jsonb_agg(jsonb_build_object('url', p.photo_url, 'storage_path', p.storage_path, 'position', p.position) ORDER BY p.position) FROM public.venue_photos p WHERE p.venue_id = p_venue), '[]'::jsonb),
      'opening_hours', coalesce((SELECT jsonb_agg(to_jsonb(h) ORDER BY h.weekday) FROM public.venue_opening_hours h WHERE h.venue_id = p_venue), '[]'::jsonb)
    ));
  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_save_venue_profile_with_media(uuid,text,text,text,numeric,numeric,text,text,bigint,text[],text[],text[],jsonb)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.admin_save_venue_profile_with_media(uuid,text,text,text,numeric,numeric,text,text,bigint,text[],text[],text[],jsonb)
  TO authenticated;


-- Verification records keep only audit metadata and a snapshot of the bank
-- details row version; account names, IBANs, and bank identifiers are excluded.
CREATE TABLE public.venue_payment_destination_verifications (
  id uuid PRIMARY KEY DEFAULT pg_catalog.gen_random_uuid(),
  reference_code text NOT NULL UNIQUE,
  venue_id uuid NOT NULL REFERENCES public.venues(id) ON DELETE RESTRICT,
  payment_details_updated_at timestamptz NOT NULL,
  payment_details_updated_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  payment_details_verified_otp_at timestamptz NOT NULL,
  verification_method text NOT NULL CHECK (pg_catalog.length(pg_catalog.btrim(verification_method)) BETWEEN 3 AND 120),
  verification_reason text NOT NULL CHECK (pg_catalog.length(pg_catalog.btrim(verification_reason)) BETWEEN 1 AND 500),
  verified_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  verified_at timestamptz NOT NULL DEFAULT pg_catalog.statement_timestamp(),
  CONSTRAINT venue_payment_destination_verifications_ref_ck
    CHECK (reference_code ~ '^PDV-[0-9]{8}-[0-9A-F]{32}$')
);
CREATE INDEX venue_payment_destination_verifications_venue_recent
  ON public.venue_payment_destination_verifications(venue_id, verified_at DESC);

ALTER TABLE public.venue_payment_destination_verifications ENABLE ROW LEVEL SECURITY;
CREATE POLICY venue_payment_destination_verifications_admin_select
  ON public.venue_payment_destination_verifications
  FOR SELECT TO authenticated
  USING (app_private.is_super_admin());
REVOKE ALL ON public.venue_payment_destination_verifications
  FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT ON public.venue_payment_destination_verifications TO authenticated;

CREATE FUNCTION app_private.prevent_payment_destination_verification_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog
AS $$
BEGIN
  RAISE EXCEPTION 'venue_payment_verification_records_are_immutable'
    USING ERRCODE = '55000';
END;
$$;
REVOKE ALL ON FUNCTION app_private.prevent_payment_destination_verification_mutation()
  FROM PUBLIC, anon, authenticated, service_role;
CREATE TRIGGER venue_payment_destination_verifications_immutable
  BEFORE UPDATE OR DELETE ON public.venue_payment_destination_verifications
  FOR EACH ROW EXECUTE FUNCTION app_private.prevent_payment_destination_verification_mutation();

CREATE FUNCTION public.admin_record_venue_payment_verification(
  p_venue_id uuid,
  p_verification_method text,
  p_verification_reason text,
  p_confirm_verified boolean,
  p_reviewed_updated_at timestamptz
) RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  actor uuid := app_private.current_actor_id();
  now_at timestamptz := pg_catalog.clock_timestamp();
  generated_id uuid := pg_catalog.gen_random_uuid();
  generated_reference text;
  destination_row public.venue_payment_details%ROWTYPE;
BEGIN
  IF actor IS NULL
     OR NOT app_private.is_super_admin()
     OR p_venue_id IS NULL
     OR pg_catalog.length(pg_catalog.btrim(coalesce(p_verification_method, ''))) NOT BETWEEN 3 AND 120
     OR pg_catalog.length(pg_catalog.btrim(coalesce(p_verification_reason, ''))) NOT BETWEEN 1 AND 500
     OR p_confirm_verified IS DISTINCT FROM true
     OR p_reviewed_updated_at IS NULL THEN
    RAISE EXCEPTION 'not_authorized_or_invalid_payment_verification' USING ERRCODE = '42501';
  END IF;

  IF pg_catalog.regexp_replace(
       pg_catalog.upper(coalesce(p_verification_method, '') || ' ' || coalesce(p_verification_reason, '')),
       '[^0-9A-Z]', '', 'g'
     ) ~ '(IQ[0-9A-Z]{18,28}|TR[0-9A-Z]{22,26})'
     OR pg_catalog.regexp_replace(
       coalesce(p_verification_method, '') || ' ' || coalesce(p_verification_reason, ''),
       '[^0-9]', '', 'g'
     ) ~ '[0-9]{10,}' THEN
    RAISE EXCEPTION 'sensitive_payment_data_not_allowed' USING ERRCODE = '22023';
  END IF;

  PERFORM 1 FROM public.venues WHERE id = p_venue_id FOR SHARE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'venue_not_found' USING ERRCODE = 'P0002';
  END IF;

  SELECT * INTO destination_row
  FROM public.venue_payment_details
  WHERE venue_id = p_venue_id AND is_active
  FOR SHARE;
  IF FOUND AND destination_row.updated_at IS DISTINCT FROM p_reviewed_updated_at THEN
    RAISE EXCEPTION 'payment_details_changed_during_review' USING ERRCODE = '55000';
  END IF;
  IF NOT FOUND
     OR destination_row.verified_otp_at IS NULL
     OR NOT EXISTS (
       SELECT 1 FROM public.venue_memberships AS vm
       WHERE vm.venue_id = p_venue_id
         AND vm.user_id = destination_row.updated_by
         AND vm.revoked_at IS NULL
         AND vm.active_from <= now_at
         AND (vm.active_until IS NULL OR vm.active_until > now_at)
     ) THEN
    RAISE EXCEPTION 'venue_payment_details_not_owner_verified' USING ERRCODE = '55000';
  END IF;

  generated_reference := 'PDV-' || pg_catalog.to_char(now_at AT TIME ZONE 'UTC', 'YYYYMMDD') || '-'
    || pg_catalog.upper(pg_catalog.replace(generated_id::text, '-', ''));

  INSERT INTO public.venue_payment_destination_verifications (
    id, reference_code, venue_id, payment_details_updated_at,
    payment_details_updated_by, payment_details_verified_otp_at,
    verification_method, verification_reason, verified_by, verified_at
  ) VALUES (
    generated_id, generated_reference, p_venue_id, destination_row.updated_at,
    destination_row.updated_by, destination_row.verified_otp_at,
    pg_catalog.btrim(p_verification_method), pg_catalog.btrim(p_verification_reason),
    actor, now_at
  );

  INSERT INTO public.audit_events (
    actor_user_id, actor_role, action, entity_type, entity_id,
    operation_id, reason, after_state
  ) VALUES (
    actor, 'super_admin', 'venue.payment_destination.verified',
    'venue_payment_destination_verification', generated_reference,
    generated_id, pg_catalog.btrim(p_verification_reason),
    pg_catalog.jsonb_build_object(
      'venue_id', p_venue_id,
      'reference_code', generated_reference,
      'verification_method', pg_catalog.btrim(p_verification_method),
      'payment_details_updated_at', destination_row.updated_at
    )
  );

  RETURN generated_reference;
END;
$$;
REVOKE ALL ON FUNCTION public.admin_record_venue_payment_verification(uuid,text,text,boolean,timestamptz)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.admin_record_venue_payment_verification(uuid,text,text,boolean,timestamptz)
  TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_publish_venue(
  p_venue uuid,
  p_reason text,
  p_media_scan_reference text,
  p_payment_destination_reference text,
  p_confirm_media_scan boolean,
  p_confirm_payment_destination boolean,
  p_confirm_trial_start boolean
) RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  actor uuid := app_private.current_actor_id();
  venue_row public.venues%ROWTYPE;
  subscription_row public.venue_subscriptions%ROWTYPE;
  now_at timestamptz;
  trial_end timestamptz;
  grace_end timestamptz;
  photo_count integer;
  hours_count integer;
  verification_row public.venue_payment_destination_verifications%ROWTYPE;
  destination_row public.venue_payment_details%ROWTYPE;
BEGIN
  IF NOT app_private.is_super_admin()
     OR p_venue IS NULL
     OR pg_catalog.length(pg_catalog.btrim(coalesce(p_reason, ''))) NOT BETWEEN 1 AND 500
     OR pg_catalog.length(pg_catalog.btrim(coalesce(p_media_scan_reference, ''))) NOT BETWEEN 3 AND 200
     OR pg_catalog.length(pg_catalog.btrim(coalesce(p_payment_destination_reference, ''))) NOT BETWEEN 3 AND 200
     OR p_confirm_media_scan IS DISTINCT FROM true
     OR p_confirm_payment_destination IS DISTINCT FROM true
     OR p_confirm_trial_start IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'not_authorized_or_invalid_publication' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO venue_row
  FROM public.venues
  WHERE id = p_venue
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'venue_not_found' USING ERRCODE = 'P0002';
  END IF;
  now_at := pg_catalog.clock_timestamp();

  SELECT * INTO verification_row
  FROM public.venue_payment_destination_verifications
  WHERE venue_id = p_venue
    AND reference_code = pg_catalog.btrim(p_payment_destination_reference)
  FOR SHARE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'venue_payment_verification_record_required' USING ERRCODE = '55000';
  END IF;

  SELECT * INTO destination_row
  FROM public.venue_payment_details
  WHERE venue_id = p_venue AND is_active
  FOR SHARE;
  IF NOT FOUND
     OR destination_row.verified_otp_at IS NULL
     OR destination_row.updated_at IS DISTINCT FROM verification_row.payment_details_updated_at
     OR destination_row.updated_by IS DISTINCT FROM verification_row.payment_details_updated_by
     OR destination_row.verified_otp_at IS DISTINCT FROM verification_row.payment_details_verified_otp_at
     OR NOT EXISTS (
       SELECT 1 FROM public.venue_memberships AS vm
       WHERE vm.venue_id = p_venue
         AND vm.user_id = destination_row.updated_by
         AND vm.revoked_at IS NULL
         AND vm.active_from <= now_at
         AND (vm.active_until IS NULL OR vm.active_until > now_at)
     ) THEN
    RAISE EXCEPTION 'venue_payment_verification_stale' USING ERRCODE = '55000';
  END IF;
  IF venue_row.archived_at IS NOT NULL OR venue_row.publication_status = 'archived' THEN
    RAISE EXCEPTION 'venue_archived' USING ERRCODE = '55000';
  END IF;
  IF venue_row.publication_status = 'published' THEN
    RAISE EXCEPTION 'venue_already_published' USING ERRCODE = '55000';
  END IF;
  IF venue_row.publication_status NOT IN ('draft', 'suspended') THEN
    RAISE EXCEPTION 'venue_not_publishable' USING ERRCODE = '55000';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.markets AS m
    JOIN public.cities AS c ON c.market_id = m.id
    WHERE m.id = venue_row.market_id
      AND m.is_enabled
      AND c.id = venue_row.city_id
      AND c.is_enabled
  ) THEN
    RAISE EXCEPTION 'venue_market_or_city_disabled' USING ERRCODE = '55000';
  END IF;

  IF pg_catalog.length(pg_catalog.btrim(venue_row.display_name)) NOT BETWEEN 2 AND 160
     OR pg_catalog.length(pg_catalog.btrim(venue_row.address)) NOT BETWEEN 3 AND 500
     OR venue_row.area IS NULL
     OR pg_catalog.length(pg_catalog.btrim(venue_row.area)) NOT BETWEEN 1 AND 160
     OR venue_row.latitude IS NULL OR venue_row.longitude IS NULL
     OR venue_row.contact_phone IS NULL
     OR venue_row.hourly_price_minor <= 0 THEN
    RAISE EXCEPTION 'venue_listing_incomplete' USING ERRCODE = '55000';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.venue_memberships AS vm
    JOIN auth.users AS u ON u.id = vm.user_id
    WHERE vm.venue_id = p_venue
      AND vm.revoked_at IS NULL
      AND vm.active_from <= now_at
      AND (vm.active_until IS NULL OR vm.active_until > now_at)
      AND (u.email_confirmed_at IS NOT NULL OR u.phone_confirmed_at IS NOT NULL)
  ) THEN
    RAISE EXCEPTION 'venue_owner_unverified_or_unassigned' USING ERRCODE = '55000';
  END IF;

  SELECT pg_catalog.count(*) INTO hours_count
  FROM public.venue_opening_hours AS h
  WHERE h.venue_id = p_venue;
  IF hours_count <> 7 THEN
    RAISE EXCEPTION 'venue_opening_hours_incomplete' USING ERRCODE = '55000';
  END IF;

  SELECT pg_catalog.count(*) INTO photo_count
  FROM public.venue_photos AS p
  WHERE p.venue_id = p_venue;
  IF photo_count < 1 OR photo_count > 10 THEN
    RAISE EXCEPTION 'venue_photos_missing_or_invalid' USING ERRCODE = '55000';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.venues AS other
    WHERE other.id <> p_venue
      AND other.archived_at IS NULL
      AND other.market_id = venue_row.market_id
      AND other.city_id = venue_row.city_id
      AND (pg_catalog.lower(pg_catalog.btrim(other.display_name)) = pg_catalog.lower(pg_catalog.btrim(venue_row.display_name))
        OR pg_catalog.lower(pg_catalog.btrim(other.address)) = pg_catalog.lower(pg_catalog.btrim(venue_row.address)))
  ) THEN
    RAISE EXCEPTION 'venue_possible_duplicate' USING ERRCODE = '55000';
  END IF;

  SELECT * INTO subscription_row
  FROM public.venue_subscriptions
  WHERE venue_id = p_venue
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'venue_subscription_missing' USING ERRCODE = '55000';
  END IF;
  IF subscription_row.currency_code <> venue_row.currency_code
     OR (venue_row.market_id = 'IQ' AND subscription_row.monthly_price_minor <> 30000)
     OR (venue_row.market_id = 'TR' AND subscription_row.monthly_price_minor <> 125000) THEN
    RAISE EXCEPTION 'venue_subscription_not_ready' USING ERRCODE = '55000';
  END IF;

  IF subscription_row.trial_started_at IS NULL THEN
    IF subscription_row.term_start_at IS NOT NULL
       OR subscription_row.term_end_at IS NOT NULL
       OR subscription_row.grace_ends_at IS NOT NULL THEN
      RAISE EXCEPTION 'venue_subscription_state_invalid' USING ERRCODE = '55000';
    END IF;
    trial_end := ((now_at AT TIME ZONE venue_row.timezone_name) + INTERVAL '1 month') AT TIME ZONE venue_row.timezone_name;
    grace_end := ((trial_end AT TIME ZONE venue_row.timezone_name) + INTERVAL '3 days') AT TIME ZONE venue_row.timezone_name;
    UPDATE public.venue_subscriptions
    SET trial_started_at = now_at,
        term_start_at = now_at,
        term_end_at = trial_end,
        grace_ends_at = grace_end,
        state_version = state_version + 1,
        updated_at = now_at
    WHERE venue_id = p_venue;
  ELSIF subscription_row.term_start_at IS NULL
     OR subscription_row.term_start_at > now_at
     OR subscription_row.grace_ends_at IS NULL
     OR subscription_row.grace_ends_at <= now_at THEN
    RAISE EXCEPTION 'venue_subscription_not_active' USING ERRCODE = '55000';
  END IF;

  UPDATE public.venues
  SET publication_status = 'published',
      published_at = now_at,
      updated_at = now_at
  WHERE id = p_venue;

  INSERT INTO public.audit_events (
    actor_user_id, actor_role, action, entity_type, entity_id,
    operation_id, reason, before_state, after_state
  )
  VALUES (
    actor, 'super_admin', 'venue.published', 'venue', p_venue::text,
    pg_catalog.gen_random_uuid(), pg_catalog.btrim(p_reason),
    pg_catalog.jsonb_build_object(
      'publication_status', venue_row.publication_status,
      'published_at', venue_row.published_at
    ),
    pg_catalog.jsonb_build_object(
      'publication_status', 'published',
      'published_at', now_at,
      'trial_started_at', (SELECT s.trial_started_at FROM public.venue_subscriptions AS s WHERE s.venue_id = p_venue),
      'term_start_at', (SELECT s.term_start_at FROM public.venue_subscriptions AS s WHERE s.venue_id = p_venue),
      'term_end_at', (SELECT s.term_end_at FROM public.venue_subscriptions AS s WHERE s.venue_id = p_venue),
      'grace_ends_at', (SELECT s.grace_ends_at FROM public.venue_subscriptions AS s WHERE s.venue_id = p_venue),
      'media_scan_reference', pg_catalog.btrim(p_media_scan_reference),
      'payment_destination_reference', pg_catalog.btrim(p_payment_destination_reference)
    )
  );
  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_publish_venue(uuid, text, text, text, boolean, boolean, boolean)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.admin_publish_venue(uuid, text, text, text, boolean, boolean, boolean)
  TO authenticated;

NOTIFY pgrst, 'reload schema';
