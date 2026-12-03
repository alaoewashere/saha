-- Depends on the approved venue foundation, owner/media schema, and the
-- 202611240001 venue-media plus 202611240002 archive/subscription migrations.
-- A Super Admin attests to photo scanning and payment-destination verification
-- completed outside SAHA. This migration does not integrate either provider.
-- Do not apply until the exact checksum and target project are separately approved.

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
