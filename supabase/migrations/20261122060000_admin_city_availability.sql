-- Add an audited Super Admin operation for staged city availability.
-- Market enablement remains unchanged: the pilot markets must run simultaneously.

INSERT INTO public.cities(market_id, name_en, name_ar, name_tr, is_enabled)
VALUES ('TR', 'Yalova', 'يالوفا', 'Yalova', true)
ON CONFLICT (market_id, name_en) DO NOTHING;

CREATE POLICY markets_super_admin_read
  ON public.markets FOR SELECT TO authenticated
  USING (app_private.is_super_admin());

CREATE POLICY cities_super_admin_read
  ON public.cities FOR SELECT TO authenticated
  USING (app_private.is_super_admin());

CREATE FUNCTION public.admin_set_city_enabled(
  p_city uuid,
  p_enabled boolean,
  p_reason text
) RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=pg_catalog,public,app_private
AS $$
DECLARE
  actor uuid := app_private.current_actor_id();
  city_row public.cities%ROWTYPE;
  enabled_count integer;
BEGIN
  IF NOT app_private.is_super_admin()
     OR p_city IS NULL
     OR p_enabled IS NULL
     OR length(btrim(coalesce(p_reason, ''))) NOT BETWEEN 1 AND 500 THEN
    RAISE EXCEPTION 'not_authorized_or_invalid_city_availability'
      USING ERRCODE='42501';
  END IF;

  SELECT * INTO city_row
  FROM public.cities
  WHERE id=p_city
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'city_not_found' USING ERRCODE='P0002';
  END IF;

  -- Serialize availability changes within a market so two concurrent
  -- deactivations cannot both pass the last-enabled-city check.
  PERFORM pg_advisory_xact_lock(hashtextext(city_row.market_id));

  IF city_row.is_enabled = p_enabled THEN
    RETURN false;
  END IF;

  IF NOT p_enabled THEN
    SELECT count(*) INTO enabled_count
    FROM public.cities
    WHERE market_id=city_row.market_id AND is_enabled;
    IF enabled_count <= 1 THEN
      RAISE EXCEPTION 'market_must_keep_an_enabled_city' USING ERRCODE='55000';
    END IF;

    IF EXISTS (
      SELECT 1 FROM public.venues
      WHERE city_id=p_city AND publication_status='published'
    ) THEN
      RAISE EXCEPTION 'city_has_published_venues' USING ERRCODE='55000';
    END IF;
  END IF;

  UPDATE public.cities
  SET is_enabled=p_enabled
  WHERE id=p_city;

  INSERT INTO public.audit_events(
    actor_user_id, actor_role, action, entity_type, entity_id,
    operation_id, reason, before_state, after_state
  ) VALUES (
    actor, 'super_admin', 'market.city_availability_changed', 'city', p_city::text,
    gen_random_uuid(), btrim(p_reason),
    jsonb_build_object('market_id', city_row.market_id, 'is_enabled', city_row.is_enabled),
    jsonb_build_object('market_id', city_row.market_id, 'is_enabled', p_enabled)
  );

  RETURN true;
END
$$;

REVOKE ALL ON FUNCTION public.admin_set_city_enabled(uuid, boolean, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_set_city_enabled(uuid, boolean, text) TO authenticated;
