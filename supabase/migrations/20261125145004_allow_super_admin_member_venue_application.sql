-- Forward fix for a Super Admin who also owns an active venue: allow this
-- fully authorized session to submit an additional field only with active
-- venue membership. Preserve the real actor role in audit; do not approve or
-- publish the application. No archive or subscription changes are included.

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
  actor_is_super_admin boolean := app_private.is_super_admin();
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
    OR (NOT app_private.is_active_owner_session() AND NOT actor_is_super_admin)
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
    OR length(btrim(coalesce(p_owner_name, ''))) NOT BETWEEN 2 AND 120
    OR p_market IS NULL OR p_market NOT IN ('IQ', 'TR')
    OR p_city IS NULL
    OR length(btrim(coalesce(p_name, ''))) NOT BETWEEN 2 AND 160
    OR (p_area IS NOT NULL AND length(btrim(p_area)) NOT BETWEEN 1 AND 160)
    OR length(btrim(coalesce(p_address, ''))) NOT BETWEEN 3 AND 500
    OR p_latitude IS NULL OR p_longitude IS NULL
    OR p_latitude NOT BETWEEN -90 AND 90 OR p_longitude NOT BETWEEN -180 AND 180
    OR (p_description IS NOT NULL AND length(p_description) > 4000)
    OR p_phone IS NULL OR length(btrim(p_phone)) NOT BETWEEN 5 AND 32
    OR p_hourly_minor IS NULL OR p_hourly_minor <= 0
    OR p_extra IS NULL
    OR jsonb_typeof(p_extra) IS DISTINCT FROM 'object'
    OR octet_length(p_extra::text) > 65536 THEN
    RAISE EXCEPTION 'invalid_additional_field_application' USING ERRCODE = '22023';
  END IF;

  IF jsonb_typeof(p_extra->'opening_hours') IS DISTINCT FROM 'object'
    OR jsonb_typeof(p_extra->'facilities') IS DISTINCT FROM 'array'
    OR jsonb_typeof(p_extra->'photo_paths') IS DISTINCT FROM 'array' THEN
    RAISE EXCEPTION 'invalid_additional_field_details' USING ERRCODE = '22023';
  END IF;

  IF jsonb_array_length(p_extra->'facilities') > 38
    OR jsonb_array_length(p_extra->'photo_paths') > 6
    OR EXISTS (
      SELECT 1
      FROM jsonb_array_elements_text(p_extra->'facilities') AS f(value)
      WHERE f.value IS NULL OR NOT (f.value = ANY (allowed_facilities))
    )
    OR jsonb_array_length(p_extra->'facilities') <> (
      SELECT count(DISTINCT f.value)
      FROM jsonb_array_elements_text(p_extra->'facilities') AS f(value)
    ) THEN
    RAISE EXCEPTION 'invalid_additional_field_facilities' USING ERRCODE = '22023';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM jsonb_array_elements_text(p_extra->'photo_paths') AS p(value)
    LEFT JOIN storage.objects AS o
      ON o.bucket_id = 'venue-onboarding' AND o.name = p.value
    WHERE p.value IS NULL
      OR length(p.value) > 1024
      OR p.value NOT LIKE actor::text || '/%'
      OR o.name IS NULL
      OR coalesce(
        CASE
          WHEN coalesce(o.metadata->>'size', '') ~ '^[0-9]+$'
            THEN (o.metadata->>'size')::bigint
        END,
        10485761
      ) NOT BETWEEN 12 AND 10485760
      OR coalesce(o.metadata->>'mimetype', '') NOT IN ('image/jpeg','image/png','image/webp')
  )
    OR jsonb_array_length(p_extra->'photo_paths') <> (
      SELECT count(DISTINCT p.value)
      FROM jsonb_array_elements_text(p_extra->'photo_paths') AS p(value)
    ) THEN
    RAISE EXCEPTION 'invalid_additional_field_photos' USING ERRCODE = '22023';
  END IF;

  opening_time := p_extra->'opening_hours'->>'opens';
  closing_time := p_extra->'opening_hours'->>'closes';
  IF opening_time IS NULL OR closing_time IS NULL
    OR opening_time !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'
    OR closing_time !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'
    OR opening_time = closing_time THEN
    RAISE EXCEPTION 'invalid_additional_field_hours' USING ERRCODE = '22023';
  END IF;

  SELECT m.currency_code INTO currency
  FROM public.markets AS m
  JOIN public.cities AS c ON c.market_id = m.id
  WHERE m.id = p_market AND c.id = p_city AND m.is_enabled AND c.is_enabled;
  IF currency IS NULL THEN
    RAISE EXCEPTION 'invalid_market_city' USING ERRCODE = '22023';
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

  INSERT INTO public.profiles (user_id, display_name)
  VALUES (actor, btrim(p_owner_name))
  ON CONFLICT (user_id) DO UPDATE
    SET display_name = EXCLUDED.display_name,
        updated_at = pg_catalog.statement_timestamp();

  INSERT INTO public.venue_applications (
    applicant_user_id, market_id, city_id, display_name, address,
    contact_phone, hourly_price_minor, currency_code, area, latitude,
    longitude, description, submission_key, application_extra
  )
  VALUES (
    actor, p_market, p_city, btrim(p_name), btrim(p_address),
    nullif(btrim(p_phone), ''), p_hourly_minor, currency,
    nullif(btrim(p_area), ''), p_latitude, p_longitude,
    nullif(btrim(p_description), ''), p_submission_key, p_extra
  )
  RETURNING id INTO application_id;

  INSERT INTO public.audit_events (
    actor_user_id, actor_role, action, entity_type, entity_id,
    operation_id, reason, after_state
  )
  VALUES (
    actor, CASE WHEN actor_is_super_admin THEN 'super_admin' ELSE 'venue_owner' END,
    'venue.application_submitted', 'venue_application',
    application_id::text, pg_catalog.gen_random_uuid(),
    'Additional independent field submitted for review',
    jsonb_build_object('status', 'submitted', 'submission_key', p_submission_key)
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
