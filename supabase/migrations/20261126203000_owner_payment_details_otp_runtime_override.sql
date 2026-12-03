-- Temporarily configurable owner phone OTP requirement for payment-detail changes.
-- Default remains secure (required); Development can disable it through an audited
-- Super Admin RPC. The owner contact phone captured during onboarding is unchanged.

ALTER TABLE public.booking_platform_settings
  ADD COLUMN owner_payment_details_otp_required boolean NOT NULL DEFAULT true;

ALTER TABLE public.venue_payment_destination_verifications
  ALTER COLUMN payment_details_verified_otp_at DROP NOT NULL;
ALTER TABLE public.venue_payment_destination_verifications
  ADD COLUMN payment_details_otp_required boolean NOT NULL DEFAULT true;

CREATE FUNCTION app_private.booking_owner_payment_details_otp_required()
RETURNS boolean
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = pg_catalog, public AS $$
DECLARE
  otp_required boolean;
BEGIN
  SELECT owner_payment_details_otp_required INTO otp_required
  FROM public.booking_platform_settings WHERE id = 1;
  RETURN coalesce(otp_required, true);
END;
$$;
REVOKE ALL ON FUNCTION app_private.booking_owner_payment_details_otp_required()
  FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.update_owner_payment_details_otp_requirement(
  p_required boolean, p_reason text
)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public, app_private AS $$
DECLARE
  actor uuid := app_private.current_actor_id();
  previous boolean;
BEGIN
  IF actor IS NULL OR NOT app_private.is_super_admin() THEN
    RAISE EXCEPTION 'super_admin_required' USING ERRCODE = '42501';
  END IF;
  IF p_required IS NULL OR p_reason IS NULL
     OR length(btrim(p_reason)) NOT BETWEEN 1 AND 500 THEN
    RAISE EXCEPTION 'invalid_owner_payment_otp_requirement' USING ERRCODE = '22023';
  END IF;
  SELECT owner_payment_details_otp_required INTO previous
    FROM public.booking_platform_settings WHERE id = 1 FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'booking_settings_missing' USING ERRCODE = '55000';
  END IF;
  UPDATE public.booking_platform_settings
    SET owner_payment_details_otp_required = p_required,
        updated_by = actor,
        updated_at = clock_timestamp()
    WHERE id = 1;
  INSERT INTO public.audit_events
    (actor_user_id, actor_role, action, entity_type, entity_id, operation_id,
     reason, before_state, after_state)
  VALUES
    (actor, 'super_admin', 'booking.owner_payment_details_otp_requirement.updated',
     'booking_platform_settings', '1', gen_random_uuid(), btrim(p_reason),
     jsonb_build_object('owner_payment_details_otp_required', previous),
     jsonb_build_object('owner_payment_details_otp_required', p_required));
END;
$$;
REVOKE ALL ON FUNCTION public.update_owner_payment_details_otp_requirement(boolean, text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.update_owner_payment_details_otp_requirement(boolean, text)
  TO authenticated;

CREATE OR REPLACE FUNCTION public.owner_set_venue_payment_details(
  p_venue_id uuid, p_account_holder_name text, p_bank_name text,
  p_iban text, p_reason text DEFAULT NULL
)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public, app_private AS $$
DECLARE
  actor uuid := app_private.current_actor_id();
  venue_row public.venues%ROWTYPE;
  old_row public.venue_payment_details%ROWTYPE;
  admin_actor boolean := app_private.is_super_admin();
  otp_required boolean := app_private.booking_owner_payment_details_otp_required();
BEGIN
  IF actor IS NULL OR NOT (admin_actor OR
      (app_private.is_active_owner_session() AND app_private.owns_venue(p_venue_id))) THEN
    RAISE EXCEPTION 'venue_owner_or_super_admin_required' USING ERRCODE = '42501';
  END IF;
  IF NOT admin_actor AND otp_required AND NOT app_private.booking_has_recent_otp() THEN
    RAISE EXCEPTION 'fresh_otp_required' USING ERRCODE = '42501';
  END IF;
  IF p_reason IS NOT NULL AND length(btrim(p_reason)) > 500 THEN
    RAISE EXCEPTION 'reason_too_long' USING ERRCODE = '22023';
  END IF;
  SELECT * INTO venue_row FROM public.venues WHERE id = p_venue_id FOR SHARE;
  IF NOT FOUND OR venue_row.market_id NOT IN ('IQ', 'TR')
     OR p_account_holder_name IS NULL OR length(btrim(p_account_holder_name)) NOT BETWEEN 1 AND 120
     OR p_bank_name IS NULL OR length(btrim(p_bank_name)) NOT BETWEEN 1 AND 120
     OR NOT app_private.booking_iban_is_valid(venue_row.market_id, p_iban) THEN
    RAISE EXCEPTION 'invalid_venue_payment_details' USING ERRCODE = '22023';
  END IF;
  SELECT * INTO old_row FROM public.venue_payment_details WHERE venue_id = p_venue_id FOR UPDATE;
  INSERT INTO public.venue_payment_details
    (venue_id, market_id, currency_code, account_holder_name, bank_name, iban,
     is_active, verified_otp_at, updated_by, updated_at)
  VALUES
    (p_venue_id, venue_row.market_id, venue_row.currency_code,
     btrim(p_account_holder_name), btrim(p_bank_name),
     upper(regexp_replace(btrim(p_iban), '\s', '', 'g')), true,
     CASE WHEN admin_actor OR NOT otp_required THEN NULL ELSE clock_timestamp() END, actor, clock_timestamp())
  ON CONFLICT (venue_id) DO UPDATE SET
    market_id = EXCLUDED.market_id, currency_code = EXCLUDED.currency_code,
    account_holder_name = EXCLUDED.account_holder_name, bank_name = EXCLUDED.bank_name,
    iban = EXCLUDED.iban, is_active = true,
    verified_otp_at = EXCLUDED.verified_otp_at,
    updated_by = EXCLUDED.updated_by, updated_at = EXCLUDED.updated_at;
  INSERT INTO public.audit_events
    (actor_user_id, actor_role, action, entity_type, entity_id, operation_id,
     reason, before_state, after_state)
  VALUES
    (actor, CASE WHEN admin_actor THEN 'super_admin' ELSE 'venue_admin' END,
     'venue.payment_details.updated', 'venue_payment_details', p_venue_id::text,
     gen_random_uuid(), coalesce(nullif(btrim(p_reason), ''), 'Owner updated venue payment details'),
     CASE WHEN old_row.venue_id IS NULL THEN NULL ELSE
       jsonb_build_object('market_id', old_row.market_id, 'currency_code', old_row.currency_code,
         'account_holder_name', old_row.account_holder_name, 'bank_name', old_row.bank_name,
         'is_active', old_row.is_active) END,
     jsonb_build_object('market_id', venue_row.market_id, 'currency_code', venue_row.currency_code,
       'account_holder_name', btrim(p_account_holder_name), 'bank_name', btrim(p_bank_name),
       'is_active', true));
END;
$$;
REVOKE ALL ON FUNCTION public.owner_set_venue_payment_details(uuid, text, text, text, text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.owner_set_venue_payment_details(uuid, text, text, text, text)
  TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_record_venue_payment_verification(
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
  otp_required boolean := app_private.booking_owner_payment_details_otp_required();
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
     OR (otp_required AND destination_row.verified_otp_at IS NULL)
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
    payment_details_updated_by, payment_details_verified_otp_at, payment_details_otp_required,
    verification_method, verification_reason, verified_by, verified_at
  ) VALUES (
    generated_id, generated_reference, p_venue_id, destination_row.updated_at,
    destination_row.updated_by, destination_row.verified_otp_at, otp_required,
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
  FROM PUBLIC, anon, authenticated, service_role;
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
  otp_required boolean := app_private.booking_owner_payment_details_otp_required();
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
     OR ((otp_required OR verification_row.payment_details_otp_required)
         AND destination_row.verified_otp_at IS NULL)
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
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.admin_publish_venue(uuid, text, text, text, boolean, boolean, boolean)
  TO authenticated;

NOTIFY pgrst, 'reload schema';
