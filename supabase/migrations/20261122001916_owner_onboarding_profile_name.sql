-- Save the applicant's name atomically with the venue application.
-- The old signature remains callable without a profile name, so replace it.
DROP FUNCTION public.owner_submit_venue_application_details(
  text,uuid,text,text,text,numeric,numeric,text,text,bigint
);

CREATE FUNCTION public.owner_submit_venue_application_details(
  p_owner_name text,p_market text,p_city uuid,p_name text,p_area text,p_address text,
  p_latitude numeric,p_longitude numeric,p_description text,p_phone text,p_hourly_minor bigint
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,app_private,auth AS $$
DECLARE actor uuid:=app_private.current_actor_id(); app_id uuid; currency text;
BEGIN
  IF actor IS NULL OR length(btrim(coalesce(p_owner_name,''))) NOT BETWEEN 2 AND 120
    OR length(btrim(coalesce(p_name,''))) NOT BETWEEN 2 AND 160
    OR length(btrim(coalesce(p_address,''))) NOT BETWEEN 3 AND 500 OR p_hourly_minor IS NULL OR p_hourly_minor<=0
    OR (p_area IS NOT NULL AND length(btrim(p_area)) NOT BETWEEN 1 AND 160)
    OR (p_description IS NOT NULL AND length(btrim(p_description))>4000)
    OR (p_phone IS NOT NULL AND length(btrim(p_phone)) NOT BETWEEN 5 AND 32)
    OR ((p_latitude IS NULL) <> (p_longitude IS NULL))
    OR (p_latitude IS NOT NULL AND p_latitude NOT BETWEEN -90 AND 90)
    OR (p_longitude IS NOT NULL AND p_longitude NOT BETWEEN -180 AND 180) THEN
    RAISE EXCEPTION 'invalid_application' USING ERRCODE='22023';
  END IF;
  SELECT m.currency_code INTO currency FROM public.markets m JOIN public.cities c ON c.market_id=m.id
  WHERE m.id=p_market AND c.id=p_city AND m.is_enabled AND c.is_enabled;
  IF NOT FOUND THEN RAISE EXCEPTION 'invalid_market_city' USING ERRCODE='22023'; END IF;

  INSERT INTO public.profiles(user_id,display_name)
  VALUES(actor,btrim(p_owner_name))
  ON CONFLICT(user_id) DO UPDATE
    SET display_name=EXCLUDED.display_name,updated_at=statement_timestamp();

  INSERT INTO public.venue_applications(applicant_user_id,market_id,city_id,display_name,address,contact_phone,hourly_price_minor,currency_code,area,latitude,longitude,description)
  VALUES(actor,p_market,p_city,btrim(p_name),btrim(p_address),nullif(btrim(p_phone),''),p_hourly_minor,currency,nullif(btrim(p_area),''),p_latitude,p_longitude,nullif(btrim(p_description),''))
  RETURNING id INTO app_id;

  INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,after_state)
  VALUES(actor,'customer','venue.application_submitted','venue_application',app_id::text,gen_random_uuid(),
    'Authenticated user submitted venue for review',jsonb_build_object('status','submitted'));
  RETURN app_id;
END $$;

REVOKE ALL ON FUNCTION public.owner_submit_venue_application_details(
  text,text,uuid,text,text,text,numeric,numeric,text,text,bigint
) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.owner_submit_venue_application_details(
  text,text,uuid,text,text,text,numeric,numeric,text,text,bigint
) TO authenticated;
