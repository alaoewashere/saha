-- SAHA venue and owner management extension.
-- Additive only: existing applications, venues, memberships and lifecycle guards remain.
-- Deploy only after explicit approval for the exact checksum.

ALTER TABLE public.venues
  ADD COLUMN area text,
  ADD COLUMN latitude numeric(9,6),
  ADD COLUMN longitude numeric(9,6),
  ADD COLUMN description text;

ALTER TABLE public.venue_applications
  ADD COLUMN area text,
  ADD COLUMN latitude numeric(9,6),
  ADD COLUMN longitude numeric(9,6),
  ADD COLUMN description text;

ALTER TABLE public.venues
  ADD CONSTRAINT venues_area_length CHECK (area IS NULL OR length(btrim(area)) BETWEEN 1 AND 160),
  ADD CONSTRAINT venues_description_length CHECK (description IS NULL OR length(description) <= 4000),
  ADD CONSTRAINT venues_latitude_range CHECK (latitude IS NULL OR latitude BETWEEN -90 AND 90),
  ADD CONSTRAINT venues_longitude_range CHECK (longitude IS NULL OR longitude BETWEEN -180 AND 180),
  ADD CONSTRAINT venues_coordinates_pair CHECK ((latitude IS NULL) = (longitude IS NULL));

ALTER TABLE public.venue_applications
  ADD CONSTRAINT applications_area_length CHECK (area IS NULL OR length(btrim(area)) BETWEEN 1 AND 160),
  ADD CONSTRAINT applications_description_length CHECK (description IS NULL OR length(description) <= 4000),
  ADD CONSTRAINT applications_latitude_range CHECK (latitude IS NULL OR latitude BETWEEN -90 AND 90),
  ADD CONSTRAINT applications_longitude_range CHECK (longitude IS NULL OR longitude BETWEEN -180 AND 180),
  ADD CONSTRAINT applications_coordinates_pair CHECK ((latitude IS NULL) = (longitude IS NULL));

CREATE TABLE public.venue_photos (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  venue_id uuid NOT NULL REFERENCES public.venues(id) ON DELETE RESTRICT,
  photo_url text NOT NULL CHECK (photo_url ~ '^https://[^[:space:]]+$' AND length(photo_url) <= 2048),
  caption text CHECK (caption IS NULL OR length(caption) <= 300),
  position smallint NOT NULL CHECK (position BETWEEN 0 AND 9),
  created_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  UNIQUE (venue_id, position),
  UNIQUE (venue_id, photo_url)
);
CREATE INDEX venue_photos_order ON public.venue_photos(venue_id, position);

CREATE TABLE public.venue_facilities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  venue_id uuid NOT NULL REFERENCES public.venues(id) ON DELETE RESTRICT,
  label text NOT NULL CHECK (length(btrim(label)) BETWEEN 1 AND 80),
  created_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  UNIQUE (venue_id, label)
);
CREATE INDEX venue_facilities_venue ON public.venue_facilities(venue_id);

CREATE TABLE public.venue_opening_hours (
  venue_id uuid NOT NULL REFERENCES public.venues(id) ON DELETE RESTRICT,
  weekday smallint NOT NULL CHECK (weekday BETWEEN 0 AND 6),
  opens_at time,
  closes_at time,
  is_closed boolean NOT NULL DEFAULT false,
  is_24_hours boolean NOT NULL DEFAULT false,
  updated_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  updated_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  PRIMARY KEY (venue_id, weekday),
  CHECK (
    (is_closed AND NOT is_24_hours AND opens_at IS NULL AND closes_at IS NULL)
    OR (is_24_hours AND NOT is_closed AND opens_at IS NULL AND closes_at IS NULL)
    OR (NOT is_closed AND NOT is_24_hours AND opens_at IS NOT NULL AND closes_at IS NOT NULL AND opens_at <> closes_at)
  )
);

CREATE TABLE public.venue_change_requests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  venue_id uuid NOT NULL REFERENCES public.venues(id) ON DELETE RESTRICT,
  requested_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  requested_name text CHECK (requested_name IS NULL OR length(btrim(requested_name)) BETWEEN 2 AND 160),
  requested_address text CHECK (requested_address IS NULL OR length(btrim(requested_address)) BETWEEN 3 AND 500),
  requested_latitude numeric(9,6),
  requested_longitude numeric(9,6),
  reason text NOT NULL CHECK (length(btrim(reason)) BETWEEN 1 AND 500),
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','approved','rejected','withdrawn')),
  reviewed_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  reviewed_at timestamptz,
  review_reason text,
  created_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  CHECK ((requested_latitude IS NULL) = (requested_longitude IS NULL)),
  CHECK (requested_latitude IS NULL OR requested_latitude BETWEEN -90 AND 90),
  CHECK (requested_longitude IS NULL OR requested_longitude BETWEEN -180 AND 180),
  CHECK (requested_name IS NOT NULL OR requested_address IS NOT NULL OR requested_latitude IS NOT NULL),
  CHECK ((reviewed_by IS NULL) = (reviewed_at IS NULL))
);
CREATE INDEX venue_change_requests_pending ON public.venue_change_requests(created_at)
  WHERE status='pending';

ALTER TABLE public.venue_photos ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.venue_facilities ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.venue_opening_hours ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.venue_change_requests ENABLE ROW LEVEL SECURITY;

CREATE POLICY venue_photos_owner_admin_read ON public.venue_photos FOR SELECT TO authenticated
  USING (app_private.is_super_admin() OR (app_private.is_active_owner_session() AND app_private.owns_venue(venue_id)));
CREATE POLICY venue_facilities_owner_admin_read ON public.venue_facilities FOR SELECT TO authenticated
  USING (app_private.is_super_admin() OR (app_private.is_active_owner_session() AND app_private.owns_venue(venue_id)));
CREATE POLICY venue_opening_hours_owner_admin_read ON public.venue_opening_hours FOR SELECT TO authenticated
  USING (app_private.is_super_admin() OR (app_private.is_active_owner_session() AND app_private.owns_venue(venue_id)));
CREATE POLICY venue_change_requests_owner_admin_read ON public.venue_change_requests FOR SELECT TO authenticated
  USING (app_private.is_super_admin() OR (app_private.is_active_owner_session() AND app_private.owns_venue(venue_id)));

REVOKE ALL ON public.venue_photos, public.venue_facilities, public.venue_opening_hours, public.venue_change_requests FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT ON public.venue_photos, public.venue_facilities, public.venue_opening_hours, public.venue_change_requests TO authenticated;

CREATE FUNCTION public.admin_create_venue(
  p_market text, p_city uuid, p_name text, p_area text, p_address text,
  p_latitude numeric, p_longitude numeric, p_description text, p_phone text, p_hourly_price_minor bigint
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,app_private,auth AS $$
DECLARE actor uuid:=app_private.current_actor_id(); v_id uuid; v_currency text; v_timezone text;
BEGIN
  IF NOT app_private.is_super_admin() OR length(btrim(coalesce(p_name,''))) NOT BETWEEN 2 AND 160
    OR length(btrim(coalesce(p_address,''))) NOT BETWEEN 3 AND 500
    OR (p_area IS NOT NULL AND length(btrim(p_area)) NOT BETWEEN 1 AND 160)
    OR (p_description IS NOT NULL AND length(p_description)>4000)
    OR (p_phone IS NOT NULL AND length(p_phone) NOT BETWEEN 5 AND 32)
    OR p_hourly_price_minor IS NULL OR p_hourly_price_minor<=0
    OR ((p_latitude IS NULL) <> (p_longitude IS NULL))
    OR (p_latitude IS NOT NULL AND p_latitude NOT BETWEEN -90 AND 90)
    OR (p_longitude IS NOT NULL AND p_longitude NOT BETWEEN -180 AND 180) THEN
    RAISE EXCEPTION 'not_authorized_or_invalid_venue' USING ERRCODE='42501';
  END IF;
  SELECT m.currency_code,m.timezone_name INTO v_currency,v_timezone
  FROM public.markets m JOIN public.cities c ON c.market_id=m.id
  WHERE m.id=p_market AND m.is_enabled AND c.id=p_city AND c.is_enabled;
  IF NOT FOUND THEN RAISE EXCEPTION 'invalid_market_city' USING ERRCODE='22023'; END IF;
  INSERT INTO public.venues(market_id,city_id,display_name,address,contact_phone,currency_code,timezone_name,hourly_price_minor,area,latitude,longitude,description)
  VALUES(p_market,p_city,btrim(p_name),btrim(p_address),nullif(btrim(p_phone),''),v_currency,v_timezone,p_hourly_price_minor,nullif(btrim(p_area),''),p_latitude,p_longitude,nullif(btrim(p_description),''))
  RETURNING id INTO v_id;
  INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,after_state)
  VALUES(actor,'super_admin','venue.created','venue',v_id::text,gen_random_uuid(),'Admin created draft venue',jsonb_build_object('market_id',p_market,'city_id',p_city,'publication_status','draft'));
  RETURN v_id;
END $$;

CREATE OR REPLACE FUNCTION public.admin_review_venue_application(p_application uuid,p_decision text,p_reason text)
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
    INSERT INTO public.venues(market_id,city_id,display_name,address,contact_phone,currency_code,timezone_name,hourly_price_minor,area,latitude,longitude,description)
    VALUES(app.market_id,app.city_id,app.display_name,app.address,app.contact_phone,app.currency_code,
      CASE WHEN app.market_id='IQ' THEN 'Asia/Baghdad' ELSE 'Europe/Istanbul' END,app.hourly_price_minor,app.area,app.latitude,app.longitude,app.description)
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

CREATE OR REPLACE FUNCTION public.admin_set_venue_publication(p_venue uuid,p_status text,p_reason text)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,app_private AS $$
DECLARE actor uuid:=app_private.current_actor_id(); old_status text;
BEGIN
  IF NOT app_private.is_super_admin() OR p_status NOT IN ('draft','published','suspended')
     OR length(btrim(COALESCE(p_reason,''))) NOT BETWEEN 1 AND 500 THEN
    RAISE EXCEPTION 'not_authorized_or_invalid_publication' USING ERRCODE='42501';
  END IF;
  IF p_status='published' THEN
    RAISE EXCEPTION 'venue_activation_not_configured' USING ERRCODE='55000';
  END IF;
  SELECT publication_status INTO old_status FROM public.venues WHERE id=p_venue FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'venue_not_found' USING ERRCODE='P0002'; END IF;
  UPDATE public.venues SET publication_status=p_status,published_at=NULL,updated_at=statement_timestamp() WHERE id=p_venue;
  INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,before_state,after_state)
  VALUES(actor,'super_admin','venue.publication_changed','venue',p_venue::text,gen_random_uuid(),p_reason,
    jsonb_build_object('publication_status',old_status),jsonb_build_object('publication_status',p_status));
  RETURN true;
END $$;

CREATE FUNCTION public.owner_submit_venue_application_details(
  p_market text,p_city uuid,p_name text,p_area text,p_address text,p_latitude numeric,p_longitude numeric,
  p_description text,p_phone text,p_hourly_minor bigint
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,app_private,auth AS $$
DECLARE actor uuid:=app_private.current_actor_id(); app_id uuid; currency text;
BEGIN
  IF actor IS NULL OR length(btrim(coalesce(p_name,''))) NOT BETWEEN 2 AND 160
    OR length(btrim(coalesce(p_address,''))) NOT BETWEEN 3 AND 500 OR p_hourly_minor IS NULL OR p_hourly_minor<=0
    OR (p_area IS NOT NULL AND length(btrim(p_area)) NOT BETWEEN 1 AND 160)
    OR (p_description IS NOT NULL AND length(p_description)>4000)
    OR (p_phone IS NOT NULL AND length(p_phone) NOT BETWEEN 5 AND 32)
    OR ((p_latitude IS NULL) <> (p_longitude IS NULL))
    OR (p_latitude IS NOT NULL AND p_latitude NOT BETWEEN -90 AND 90)
    OR (p_longitude IS NOT NULL AND p_longitude NOT BETWEEN -180 AND 180) THEN
    RAISE EXCEPTION 'invalid_application' USING ERRCODE='22023';
  END IF;
  SELECT m.currency_code INTO currency FROM public.markets m JOIN public.cities c ON c.market_id=m.id
  WHERE m.id=p_market AND c.id=p_city AND m.is_enabled AND c.is_enabled;
  IF NOT FOUND THEN RAISE EXCEPTION 'invalid_market_city' USING ERRCODE='22023'; END IF;
  INSERT INTO public.profiles(user_id) VALUES(actor) ON CONFLICT(user_id) DO NOTHING;
  INSERT INTO public.venue_applications(applicant_user_id,market_id,city_id,display_name,address,contact_phone,hourly_price_minor,currency_code,area,latitude,longitude,description)
  VALUES(actor,p_market,p_city,btrim(p_name),btrim(p_address),nullif(btrim(p_phone),''),p_hourly_minor,currency,nullif(btrim(p_area),''),p_latitude,p_longitude,nullif(btrim(p_description),'')) RETURNING id INTO app_id;
  INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,after_state)
  VALUES(actor,'customer','venue.application_submitted','venue_application',app_id::text,gen_random_uuid(),'Authenticated user submitted venue for review',jsonb_build_object('status','submitted'));
  RETURN app_id;
END $$;

CREATE FUNCTION public.admin_assign_venue_owner(p_venue uuid,p_user uuid,p_reason text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,app_private,auth AS $$
DECLARE actor uuid:=app_private.current_actor_id(); m_id uuid;
BEGIN
  IF NOT app_private.is_super_admin() OR p_venue IS NULL OR p_user IS NULL
    OR length(btrim(coalesce(p_reason,''))) NOT BETWEEN 1 AND 500 THEN
    RAISE EXCEPTION 'not_authorized_or_invalid_assignment' USING ERRCODE='42501';
  END IF;
  IF NOT EXISTS(SELECT 1 FROM auth.users u WHERE u.id=p_user AND NOT u.is_anonymous AND u.deleted_at IS NULL) THEN
    RAISE EXCEPTION 'owner_account_not_found' USING ERRCODE='22023';
  END IF;
  PERFORM 1 FROM public.venues WHERE id=p_venue FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'venue_not_found' USING ERRCODE='P0002'; END IF;
  IF EXISTS(SELECT 1 FROM public.venue_memberships WHERE venue_id=p_venue AND revoked_at IS NULL AND active_from<=statement_timestamp() AND (active_until IS NULL OR active_until>statement_timestamp())) THEN
    RAISE EXCEPTION 'venue_already_has_active_owner' USING ERRCODE='23505';
  END IF;
  INSERT INTO public.venue_memberships(venue_id,user_id,role,granted_by,grant_reason)
  VALUES(p_venue,p_user,'venue_admin',actor,btrim(p_reason)) RETURNING id INTO m_id;
  INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,after_state)
  VALUES(actor,'super_admin','venue.owner_assigned','venue',p_venue::text,gen_random_uuid(),btrim(p_reason),jsonb_build_object('user_id',p_user,'membership_id',m_id));
  RETURN m_id;
END $$;

CREATE FUNCTION public.owner_save_venue_profile(
  p_venue uuid,p_area text,p_description text,p_phone text,p_hourly_price_minor bigint,
  p_facilities text[],p_photo_urls text[],p_hours jsonb
) RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,app_private,auth AS $$
DECLARE actor uuid:=app_private.current_actor_id(); before_row jsonb; is_admin boolean:=app_private.is_super_admin();
  item jsonb; d smallint; closed boolean; allday boolean; o time; c time; label text; photo text; idx integer:=0;
BEGIN
  IF actor IS NULL OR NOT is_admin AND NOT (app_private.is_active_owner_session() AND app_private.owns_venue(p_venue))
    OR (p_area IS NOT NULL AND length(btrim(p_area)) NOT BETWEEN 1 AND 160)
    OR (p_description IS NOT NULL AND length(p_description)>4000)
    OR (p_phone IS NOT NULL AND length(p_phone) NOT BETWEEN 5 AND 32)
    OR p_hourly_price_minor IS NULL OR p_hourly_price_minor<=0
    OR coalesce(cardinality(p_facilities),0)>30 OR coalesce(cardinality(p_photo_urls),0)>10
    OR p_hours IS NULL OR jsonb_typeof(p_hours)<>'array' OR jsonb_array_length(p_hours)<>7 THEN
    RAISE EXCEPTION 'not_authorized_or_invalid_profile' USING ERRCODE='42501';
  END IF;
  SELECT jsonb_build_object(
    'venue',to_jsonb(v),
    'facilities',coalesce((SELECT jsonb_agg(f.label ORDER BY f.label) FROM public.venue_facilities f WHERE f.venue_id=p_venue),'[]'::jsonb),
    'photos',coalesce((SELECT jsonb_agg(jsonb_build_object('url',p.photo_url,'caption',p.caption,'position',p.position) ORDER BY p.position) FROM public.venue_photos p WHERE p.venue_id=p_venue),'[]'::jsonb),
    'opening_hours',coalesce((SELECT jsonb_agg(to_jsonb(h) ORDER BY h.weekday) FROM public.venue_opening_hours h WHERE h.venue_id=p_venue),'[]'::jsonb)
  ) INTO before_row FROM public.venues v WHERE v.id=p_venue FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'venue_not_found' USING ERRCODE='P0002'; END IF;
  UPDATE public.venues SET area=nullif(btrim(p_area),''),description=nullif(btrim(p_description),''),contact_phone=nullif(btrim(p_phone),''),hourly_price_minor=p_hourly_price_minor,updated_at=statement_timestamp()
  WHERE id=p_venue;
  DELETE FROM public.venue_facilities WHERE venue_id=p_venue;
  FOREACH label IN ARRAY coalesce(p_facilities,'{}'::text[]) LOOP
    IF length(btrim(label)) NOT BETWEEN 1 AND 80 THEN RAISE EXCEPTION 'invalid_facility' USING ERRCODE='22023'; END IF;
    INSERT INTO public.venue_facilities(venue_id,label,created_by) VALUES(p_venue,btrim(label),actor);
  END LOOP;
  DELETE FROM public.venue_photos WHERE venue_id=p_venue;
  FOREACH photo IN ARRAY coalesce(p_photo_urls,'{}'::text[]) LOOP
    idx:=idx+1;
    IF photo !~ '^https://[^[:space:]]+$' OR length(photo)>2048 THEN RAISE EXCEPTION 'invalid_photo_url' USING ERRCODE='22023'; END IF;
    INSERT INTO public.venue_photos(venue_id,photo_url,position,created_by) VALUES(p_venue,photo,idx-1,actor);
  END LOOP;
  DELETE FROM public.venue_opening_hours WHERE venue_id=p_venue;
  FOR item IN SELECT value FROM jsonb_array_elements(p_hours) LOOP
    d:=(item->>'weekday')::smallint; closed:=coalesce((item->>'is_closed')::boolean,false); allday:=coalesce((item->>'is_24_hours')::boolean,false);
    o:=nullif(item->>'opens_at','')::time; c:=nullif(item->>'closes_at','')::time;
    IF d NOT BETWEEN 0 AND 6 THEN RAISE EXCEPTION 'invalid_weekday' USING ERRCODE='22023'; END IF;
    INSERT INTO public.venue_opening_hours(venue_id,weekday,opens_at,closes_at,is_closed,is_24_hours,updated_by)
      VALUES(p_venue,d,o,c,closed,allday,actor);
  END LOOP;
  INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,before_state,after_state)
  VALUES(actor,CASE WHEN is_admin THEN 'super_admin' ELSE 'venue_owner' END,'venue.profile_updated','venue',p_venue::text,gen_random_uuid(),'Venue profile and operating details updated',before_row,
    jsonb_build_object(
      'venue',(SELECT to_jsonb(v) FROM public.venues v WHERE v.id=p_venue),
      'facilities',coalesce((SELECT jsonb_agg(f.label ORDER BY f.label) FROM public.venue_facilities f WHERE f.venue_id=p_venue),'[]'::jsonb),
      'photos',coalesce((SELECT jsonb_agg(jsonb_build_object('url',p.photo_url,'caption',p.caption,'position',p.position) ORDER BY p.position) FROM public.venue_photos p WHERE p.venue_id=p_venue),'[]'::jsonb),
      'opening_hours',coalesce((SELECT jsonb_agg(to_jsonb(h) ORDER BY h.weekday) FROM public.venue_opening_hours h WHERE h.venue_id=p_venue),'[]'::jsonb)
    ));
  RETURN true;
END $$;

CREATE FUNCTION public.owner_request_venue_change(
  p_venue uuid,p_name text,p_address text,p_latitude numeric,p_longitude numeric,p_reason text
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,app_private AS $$
DECLARE actor uuid:=app_private.current_actor_id(); request_id uuid;
BEGIN
  IF actor IS NULL OR NOT (app_private.is_active_owner_session() AND app_private.owns_venue(p_venue))
    OR (p_name IS NULL AND p_address IS NULL AND p_latitude IS NULL)
    OR (p_name IS NOT NULL AND length(btrim(p_name)) NOT BETWEEN 2 AND 160)
    OR (p_address IS NOT NULL AND length(btrim(p_address)) NOT BETWEEN 3 AND 500)
    OR ((p_latitude IS NULL) <> (p_longitude IS NULL))
    OR length(btrim(coalesce(p_reason,''))) NOT BETWEEN 1 AND 500 THEN
    RAISE EXCEPTION 'not_authorized_or_invalid_change_request' USING ERRCODE='42501';
  END IF;
  INSERT INTO public.venue_change_requests(venue_id,requested_by,requested_name,requested_address,requested_latitude,requested_longitude,reason)
  VALUES(p_venue,actor,nullif(btrim(p_name),''),nullif(btrim(p_address),''),p_latitude,p_longitude,btrim(p_reason)) RETURNING id INTO request_id;
  INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,after_state)
  VALUES(actor,'venue_owner','venue.change_requested','venue_change_request',request_id::text,gen_random_uuid(),btrim(p_reason),jsonb_build_object('venue_id',p_venue));
  RETURN request_id;
END $$;

CREATE FUNCTION public.admin_review_venue_change(p_request uuid,p_decision text,p_reason text)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,app_private AS $$
DECLARE actor uuid:=app_private.current_actor_id(); req public.venue_change_requests%ROWTYPE; old jsonb;
BEGIN
  IF NOT app_private.is_super_admin() OR p_decision NOT IN ('approved','rejected') OR length(btrim(coalesce(p_reason,''))) NOT BETWEEN 1 AND 500 THEN
    RAISE EXCEPTION 'not_authorized_or_invalid_change_review' USING ERRCODE='42501';
  END IF;
  SELECT * INTO req FROM public.venue_change_requests WHERE id=p_request FOR UPDATE;
  IF NOT FOUND OR req.status<>'pending' THEN RAISE EXCEPTION 'change_request_not_pending' USING ERRCODE='55000'; END IF;
  SELECT to_jsonb(v) INTO old FROM public.venues v WHERE id=req.venue_id FOR UPDATE;
  IF p_decision='approved' THEN
    UPDATE public.venues SET display_name=coalesce(req.requested_name,display_name),address=coalesce(req.requested_address,address),latitude=coalesce(req.requested_latitude,latitude),longitude=coalesce(req.requested_longitude,longitude),updated_at=statement_timestamp() WHERE id=req.venue_id;
  END IF;
  UPDATE public.venue_change_requests SET status=p_decision,reviewed_by=actor,reviewed_at=statement_timestamp(),review_reason=btrim(p_reason) WHERE id=p_request;
  INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,before_state,after_state)
  VALUES(actor,'super_admin','venue.change_'||p_decision,'venue',req.venue_id::text,gen_random_uuid(),btrim(p_reason),old,(SELECT to_jsonb(v) FROM public.venues v WHERE id=req.venue_id));
  RETURN true;
END $$;

REVOKE ALL ON FUNCTION public.admin_create_venue(text,uuid,text,text,text,numeric,numeric,text,text,bigint),
  public.admin_assign_venue_owner(uuid,uuid,text),public.owner_save_venue_profile(uuid,text,text,text,bigint,text[],text[],jsonb),
  public.owner_request_venue_change(uuid,text,text,numeric,numeric,text),public.admin_review_venue_change(uuid,text,text),
  public.owner_submit_venue_application_details(text,uuid,text,text,text,numeric,numeric,text,text,bigint)
FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.admin_create_venue(text,uuid,text,text,text,numeric,numeric,text,text,bigint),
  public.admin_assign_venue_owner(uuid,uuid,text),public.owner_save_venue_profile(uuid,text,text,text,bigint,text[],text[],jsonb),
  public.owner_request_venue_change(uuid,text,text,numeric,numeric,text),public.admin_review_venue_change(uuid,text,text),
  public.owner_submit_venue_application_details(text,uuid,text,text,text,numeric,numeric,text,text,bigint)
TO authenticated;
