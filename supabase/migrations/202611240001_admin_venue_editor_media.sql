-- Local proposal for the Super Admin venue editor.
-- Do not deploy or apply this migration until the exact target and checksum are approved.
-- Private venue uploads remain private; this does not enable venue publication.

ALTER TABLE public.venue_photos
  ADD COLUMN storage_path text,
  ALTER COLUMN photo_url DROP NOT NULL;

ALTER TABLE public.venue_photos
  ADD CONSTRAINT venue_photos_one_private_or_public_source
    CHECK (num_nonnulls(photo_url, storage_path) = 1),
  ADD CONSTRAINT venue_photos_storage_path_length
    CHECK (storage_path IS NULL OR length(storage_path) BETWEEN 1 AND 1024);

CREATE UNIQUE INDEX venue_photos_venue_storage_path
  ON public.venue_photos(venue_id, storage_path)
  WHERE storage_path IS NOT NULL;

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

CREATE OR REPLACE FUNCTION public.admin_review_venue_application(p_application uuid,p_decision text,p_reason text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,app_private,auth,storage AS $$
DECLARE
  actor uuid := app_private.current_actor_id();
  app public.venue_applications%ROWTYPE;
  new_venue uuid;
  entry jsonb;
  facility_key text;
  photo_path text;
  open_time time;
  close_time time;
  index_value integer := 0;
  allowed_facilities text[] := ARRAY[
    'artificial_turf','natural_grass','indoor_field','outdoor_field','covered_roof','floodlights',
    '5v5','6v6','7v7','11v11','scoreboard','spectator_seating',
    'player_amenities','changing_rooms','showers','toilets','lockers','first_aid_kit','drinking_water','football_provided','training_bibs','equipment_rental',
    'free_parking','paid_parking','cafe','snacks_drinks','wifi','air_conditioning','heating','prayer_room','security_cameras','wheelchair_access',
    'referee_available','match_recording','live_streaming','photography','coaching','equipment_shop'
  ];
BEGIN
  IF NOT app_private.is_super_admin() OR p_decision NOT IN ('approved','changes_requested','rejected')
    OR length(btrim(coalesce(p_reason,''))) NOT BETWEEN 1 AND 500 THEN
    RAISE EXCEPTION 'not_authorized_or_invalid_review' USING ERRCODE='42501';
  END IF;
  SELECT * INTO app FROM public.venue_applications WHERE id = p_application FOR UPDATE;
  IF NOT FOUND OR app.status IN ('approved','rejected') THEN
    RAISE EXCEPTION 'application_not_reviewable' USING ERRCODE='55000';
  END IF;

  IF p_decision = 'approved' THEN
    INSERT INTO public.venues(market_id,city_id,display_name,address,contact_phone,currency_code,timezone_name,hourly_price_minor,area,latitude,longitude,description)
    VALUES(app.market_id,app.city_id,app.display_name,app.address,app.contact_phone,app.currency_code,
      CASE WHEN app.market_id='IQ' THEN 'Asia/Baghdad' ELSE 'Europe/Istanbul' END,
      app.hourly_price_minor,app.area,app.latitude,app.longitude,app.description)
    RETURNING id INTO new_venue;

    INSERT INTO public.venue_memberships(venue_id,user_id,role,granted_by,grant_reason)
      VALUES(new_venue,app.applicant_user_id,'venue_admin',actor,'Venue application approved');

    IF jsonb_typeof(app.application_extra->'facilities') = 'array' THEN
      FOR entry IN SELECT value FROM jsonb_array_elements(app.application_extra->'facilities') LOOP
        facility_key := entry #>> '{}';
        facility_key := CASE facility_key WHEN 'parking' THEN 'free_parking' WHEN 'changing' THEN 'changing_rooms' WHEN 'seating' THEN 'spectator_seating' ELSE facility_key END;
        IF facility_key = ANY(allowed_facilities) THEN
          INSERT INTO public.venue_facilities(venue_id,label,created_by)
          VALUES(new_venue,facility_key,actor) ON CONFLICT(venue_id,label) DO NOTHING;
        END IF;
      END LOOP;
    END IF;

    IF jsonb_typeof(app.application_extra->'photo_paths') = 'array' THEN
      FOR entry IN SELECT value FROM jsonb_array_elements(app.application_extra->'photo_paths') LOOP
        photo_path := entry #>> '{}';
        IF index_value < 10 AND photo_path LIKE app.applicant_user_id::text || '/%'
          AND EXISTS(SELECT 1 FROM storage.objects o WHERE o.bucket_id='venue-onboarding' AND o.name=photo_path) THEN
          INSERT INTO public.venue_photos(venue_id,storage_path,position,created_by)
          VALUES(new_venue,photo_path,index_value,actor);
          index_value := index_value + 1;
        END IF;
      END LOOP;
    END IF;

    IF jsonb_typeof(app.application_extra->'opening_hours') = 'object' THEN
      BEGIN
        open_time := nullif(app.application_extra->'opening_hours'->>'opens','')::time;
        close_time := nullif(app.application_extra->'opening_hours'->>'closes','')::time;
      EXCEPTION WHEN invalid_datetime_format THEN
        open_time := NULL;
        close_time := NULL;
      END;
      IF open_time IS NOT NULL AND close_time IS NOT NULL AND open_time <> close_time THEN
        FOR index_value IN 0..6 LOOP
          INSERT INTO public.venue_opening_hours(venue_id,weekday,opens_at,closes_at,is_closed,is_24_hours,updated_by)
          VALUES(new_venue,index_value,open_time,close_time,false,false,actor);
        END LOOP;
      END IF;
    END IF;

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
END;
$$;

REVOKE ALL ON FUNCTION public.admin_review_venue_application(uuid,text,text) FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.admin_review_venue_application(uuid,text,text) TO authenticated;

-- Preserve admin/owner uploaded private media when owners save the editable profile.
-- Existing owner image paths cannot be uploaded or reassigned through this RPC.
CREATE OR REPLACE FUNCTION public.owner_save_venue_profile(
  p_venue uuid,p_area text,p_description text,p_phone text,p_hourly_price_minor bigint,
  p_facilities text[],p_photo_urls text[],p_hours jsonb
) RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,app_private,auth,storage AS $$
DECLARE
  actor uuid:=app_private.current_actor_id();
  before_row jsonb;
  is_admin boolean:=app_private.is_super_admin();
  item jsonb;
  d smallint;
  closed boolean;
  allday boolean;
  o time;
  c time;
  label text;
  photo text;
  private_paths text[];
  idx integer:=0;
  allowed_facilities text[]:=ARRAY[
    'artificial_turf','natural_grass','indoor_field','outdoor_field','covered_roof','floodlights',
    '5v5','6v6','7v7','11v11','scoreboard','spectator_seating',
    'player_amenities','changing_rooms','showers','toilets','lockers','first_aid_kit','drinking_water','football_provided','training_bibs','equipment_rental',
    'free_parking','paid_parking','cafe','snacks_drinks','wifi','air_conditioning','heating','prayer_room','security_cameras','wheelchair_access',
    'referee_available','match_recording','live_streaming','photography','coaching','equipment_shop'
  ];
BEGIN
  IF actor IS NULL OR NOT is_admin AND NOT (app_private.is_active_owner_session() AND app_private.owns_venue(p_venue))
    OR (p_area IS NOT NULL AND length(btrim(p_area)) NOT BETWEEN 1 AND 160)
    OR (p_description IS NOT NULL AND length(p_description)>4000)
    OR (p_phone IS NOT NULL AND length(btrim(p_phone)) NOT BETWEEN 5 AND 32)
    OR p_hourly_price_minor IS NULL OR p_hourly_price_minor<=0
    OR coalesce(cardinality(p_facilities),0)>38 OR coalesce(cardinality(p_photo_urls),0)>10
    OR p_hours IS NULL OR jsonb_typeof(p_hours)<>'array' OR jsonb_array_length(p_hours)<>7
    OR (SELECT count(DISTINCT (entry->>'weekday')::smallint)
        FROM jsonb_array_elements(p_hours) AS e(entry))<>7 THEN
    RAISE EXCEPTION 'not_authorized_or_invalid_profile' USING ERRCODE='42501';
  END IF;

  IF EXISTS (
    SELECT 1 FROM unnest(coalesce(p_facilities,'{}'::text[])) AS f(value)
    WHERE value IS NULL OR NOT value=ANY(allowed_facilities)
  ) OR cardinality(coalesce(p_facilities,'{}'::text[]))<>(
    SELECT count(DISTINCT value) FROM unnest(coalesce(p_facilities,'{}'::text[])) AS f(value)
  ) THEN
    RAISE EXCEPTION 'invalid_facility' USING ERRCODE='22023';
  END IF;

  IF EXISTS (
    SELECT 1 FROM unnest(coalesce(p_photo_urls,'{}'::text[])) AS u(value)
    WHERE value IS NULL OR value !~ '^https://[^[:space:]]+$' OR length(value)>2048
  ) OR cardinality(coalesce(p_photo_urls,'{}'::text[]))<>(
    SELECT count(DISTINCT value) FROM unnest(coalesce(p_photo_urls,'{}'::text[])) AS u(value)
  ) THEN
    RAISE EXCEPTION 'invalid_photo_url' USING ERRCODE='22023';
  END IF;

  SELECT coalesce(array_agg(p.storage_path ORDER BY p.position),'{}'::text[])
  INTO private_paths FROM public.venue_photos p
  WHERE p.venue_id=p_venue AND p.storage_path IS NOT NULL;
  IF coalesce(cardinality(p_photo_urls),0)+coalesce(cardinality(private_paths),0)>10 THEN
    RAISE EXCEPTION 'too_many_venue_photos' USING ERRCODE='22023';
  END IF;

  SELECT jsonb_build_object(
    'venue',to_jsonb(v),
    'facilities',coalesce((SELECT jsonb_agg(f.label ORDER BY f.label) FROM public.venue_facilities f WHERE f.venue_id=p_venue),'[]'::jsonb),
    'photos',coalesce((SELECT jsonb_agg(jsonb_build_object('url',p.photo_url,'storage_path',p.storage_path,'caption',p.caption,'position',p.position) ORDER BY p.position) FROM public.venue_photos p WHERE p.venue_id=p_venue),'[]'::jsonb),
    'opening_hours',coalesce((SELECT jsonb_agg(to_jsonb(h) ORDER BY h.weekday) FROM public.venue_opening_hours h WHERE h.venue_id=p_venue),'[]'::jsonb)
  ) INTO before_row FROM public.venues v WHERE v.id=p_venue FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'venue_not_found' USING ERRCODE='P0002'; END IF;

  UPDATE public.venues
  SET area=nullif(btrim(p_area),''),description=nullif(btrim(p_description),''),contact_phone=nullif(btrim(p_phone),''),hourly_price_minor=p_hourly_price_minor,updated_at=statement_timestamp()
  WHERE id=p_venue;

  DELETE FROM public.venue_facilities WHERE venue_id=p_venue;
  FOREACH label IN ARRAY coalesce(p_facilities,'{}'::text[]) LOOP
    INSERT INTO public.venue_facilities(venue_id,label,created_by) VALUES(p_venue,label,actor);
  END LOOP;

  DELETE FROM public.venue_photos WHERE venue_id=p_venue;
  FOREACH photo IN ARRAY coalesce(p_photo_urls,'{}'::text[]) LOOP
    INSERT INTO public.venue_photos(venue_id,photo_url,position,created_by) VALUES(p_venue,photo,idx,actor);
    idx:=idx+1;
  END LOOP;
  FOREACH photo IN ARRAY private_paths LOOP
    INSERT INTO public.venue_photos(venue_id,storage_path,position,created_by)
    VALUES(p_venue,photo,idx,actor);
    idx:=idx+1;
  END LOOP;

  DELETE FROM public.venue_opening_hours WHERE venue_id=p_venue;
  FOR item IN SELECT value FROM jsonb_array_elements(p_hours) LOOP
    d:=(item->>'weekday')::smallint;
    closed:=coalesce((item->>'is_closed')::boolean,false);
    allday:=coalesce((item->>'is_24_hours')::boolean,false);
    o:=nullif(item->>'opens_at','')::time;
    c:=nullif(item->>'closes_at','')::time;
    IF d NOT BETWEEN 0 AND 6 OR (closed AND allday)
      OR (NOT closed AND NOT allday AND (o IS NULL OR c IS NULL OR o=c)) THEN
      RAISE EXCEPTION 'invalid_venue_opening_hours' USING ERRCODE='22023';
    END IF;
    INSERT INTO public.venue_opening_hours(venue_id,weekday,opens_at,closes_at,is_closed,is_24_hours,updated_by)
    VALUES(p_venue,d,CASE WHEN closed OR allday THEN NULL ELSE o END,
      CASE WHEN closed OR allday THEN NULL ELSE c END,closed,allday,actor);
  END LOOP;

  INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,before_state,after_state)
  VALUES(actor,CASE WHEN is_admin THEN 'super_admin' ELSE 'venue_owner' END,'venue.profile_updated','venue',p_venue::text,gen_random_uuid(),'Venue profile, facilities, and opening hours updated',before_row,
    jsonb_build_object(
      'venue',(SELECT to_jsonb(v) FROM public.venues v WHERE v.id=p_venue),
      'facilities',coalesce((SELECT jsonb_agg(f.label ORDER BY f.label) FROM public.venue_facilities f WHERE f.venue_id=p_venue),'[]'::jsonb),
      'photos',coalesce((SELECT jsonb_agg(jsonb_build_object('url',p.photo_url,'storage_path',p.storage_path,'caption',p.caption,'position',p.position) ORDER BY p.position) FROM public.venue_photos p WHERE p.venue_id=p_venue),'[]'::jsonb),
      'opening_hours',coalesce((SELECT jsonb_agg(to_jsonb(h) ORDER BY h.weekday) FROM public.venue_opening_hours h WHERE h.venue_id=p_venue),'[]'::jsonb)
    ));
  RETURN true;
END $$;
