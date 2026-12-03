-- Temporary, field-scoped Super Admin exception for publication while owner
-- phone SMS/OTP verification is unavailable. This does not verify the owner
-- phone and does not weaken owner payment-detail edits or customer booking OTP.

ALTER TABLE public.venue_payment_destination_verifications
  ADD COLUMN IF NOT EXISTS owner_phone_verification_bypassed boolean NOT NULL DEFAULT false;

COMMENT ON COLUMN public.venue_payment_destination_verifications.owner_phone_verification_bypassed IS
  'True only when a Super Admin used the audited manual phone-verification exception for this field publication.';

CREATE OR REPLACE FUNCTION public.admin_record_venue_payment_verification(
  p_venue_id uuid,
  p_verification_method text,
  p_verification_reason text,
  p_confirm_verified boolean,
  p_reviewed_updated_at timestamptz,
  p_owner_phone_override boolean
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
  venue_row public.venues%ROWTYPE;
  application_row public.venue_applications%ROWTYPE;
  destination_row public.venue_payment_details%ROWTYPE;
  owner_user uuid;
  account_holder text;
  bank text;
  normalized_iban text;
  application_updated boolean := false;
  destination_was_active boolean := false;
  otp_required boolean := app_private.booking_owner_payment_details_otp_required();
BEGIN
  IF p_owner_phone_override IS DISTINCT FROM true THEN
    RETURN public.admin_record_venue_payment_verification(
      p_venue_id,
      p_verification_method,
      p_verification_reason,
      p_confirm_verified,
      p_reviewed_updated_at
    );
  END IF;

  IF actor IS NULL
     OR NOT app_private.is_super_admin()
     OR p_venue_id IS NULL
     OR pg_catalog.length(pg_catalog.btrim(coalesce(p_verification_method, ''))) NOT BETWEEN 3 AND 120
     OR pg_catalog.length(pg_catalog.btrim(coalesce(p_verification_reason, ''))) NOT BETWEEN 1 AND 500
     OR p_confirm_verified IS DISTINCT FROM true
     OR p_reviewed_updated_at IS NULL
     OR NOT otp_required THEN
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

  SELECT * INTO venue_row
  FROM public.venues
  WHERE id = p_venue_id
  FOR SHARE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'venue_not_found' USING ERRCODE = 'P0002';
  END IF;
  IF venue_row.archived_at IS NOT NULL
     OR venue_row.publication_status NOT IN ('draft', 'suspended') THEN
    RAISE EXCEPTION 'venue_not_publishable' USING ERRCODE = '55000';
  END IF;

  SELECT vm.user_id INTO owner_user
  FROM public.venue_memberships AS vm
  WHERE vm.venue_id = p_venue_id
    AND vm.revoked_at IS NULL
    AND vm.active_from <= now_at
    AND (vm.active_until IS NULL OR vm.active_until > now_at)
  FOR SHARE;
  IF owner_user IS NULL OR NOT EXISTS (
    SELECT 1
    FROM auth.users AS u
    WHERE u.id = owner_user
      AND NOT u.is_anonymous
      AND u.deleted_at IS NULL
      AND (u.email_confirmed_at IS NOT NULL OR u.phone_confirmed_at IS NOT NULL)
  ) THEN
    RAISE EXCEPTION 'venue_owner_unverified_or_unassigned' USING ERRCODE = '55000';
  END IF;

  SELECT * INTO application_row
  FROM public.venue_applications AS app
  WHERE app.venue_id = p_venue_id
    AND app.applicant_user_id = owner_user
    AND app.status = 'approved'
  FOR SHARE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'approved_owner_application_required' USING ERRCODE = '55000';
  END IF;

  SELECT * INTO destination_row
  FROM public.venue_payment_details AS d
  WHERE d.venue_id = p_venue_id AND d.is_active
  FOR UPDATE;
  destination_was_active := FOUND;

  IF destination_was_active THEN
    IF destination_row.updated_at IS DISTINCT FROM p_reviewed_updated_at THEN
      RAISE EXCEPTION 'payment_details_changed_during_review' USING ERRCODE = '55000';
    END IF;
    IF destination_row.verified_otp_at IS NOT NULL THEN
      RAISE EXCEPTION 'owner_phone_override_not_needed' USING ERRCODE = '55000';
    END IF;
    IF destination_row.updated_by IS DISTINCT FROM owner_user
       AND destination_row.updated_by IS DISTINCT FROM actor THEN
      RAISE EXCEPTION 'payment_destination_owner_mismatch' USING ERRCODE = '55000';
    END IF;
  ELSE
    application_updated := true;
    IF application_row.updated_at IS DISTINCT FROM p_reviewed_updated_at THEN
      RAISE EXCEPTION 'payment_details_changed_during_review' USING ERRCODE = '55000';
    END IF;
    IF application_row.market_id IS DISTINCT FROM venue_row.market_id THEN
      RAISE EXCEPTION 'payment_destination_market_mismatch' USING ERRCODE = '55000';
    END IF;
    account_holder := pg_catalog.btrim(coalesce(
      application_row.application_extra #>> '{payment_details,account_holder_name}', ''
    ));
    bank := pg_catalog.btrim(coalesce(
      application_row.application_extra #>> '{payment_details,bank_name}', ''
    ));
    normalized_iban := pg_catalog.upper(pg_catalog.regexp_replace(pg_catalog.btrim(coalesce(
      application_row.application_extra #>> '{payment_details,iban}', ''
    )), '[[:space:]]', '', 'g'));
    IF pg_catalog.length(account_holder) NOT BETWEEN 1 AND 120
       OR pg_catalog.length(bank) NOT BETWEEN 1 AND 120
       OR NOT app_private.booking_iban_is_valid(venue_row.market_id, normalized_iban) THEN
      RAISE EXCEPTION 'invalid_venue_payment_details' USING ERRCODE = '22023';
    END IF;

    INSERT INTO public.venue_payment_details (
      venue_id, market_id, currency_code, destination_type,
      account_holder_name, bank_name, iban, is_active,
      verified_otp_at, updated_by, updated_at
    ) VALUES (
      p_venue_id, venue_row.market_id, venue_row.currency_code, 'iban',
      account_holder, bank, normalized_iban, true, NULL, owner_user, now_at
    )
    ON CONFLICT (venue_id) DO UPDATE SET
      market_id = EXCLUDED.market_id,
      currency_code = EXCLUDED.currency_code,
      destination_type = EXCLUDED.destination_type,
      account_holder_name = EXCLUDED.account_holder_name,
      bank_name = EXCLUDED.bank_name,
      iban = EXCLUDED.iban,
      is_active = true,
      verified_otp_at = NULL,
      updated_by = owner_user,
      updated_at = now_at
    RETURNING * INTO destination_row;
  END IF;

  generated_reference := 'PDV-' || pg_catalog.to_char(now_at AT TIME ZONE 'UTC', 'YYYYMMDD') || '-'
    || pg_catalog.upper(pg_catalog.replace(generated_id::text, '-', ''));

  INSERT INTO public.venue_payment_destination_verifications (
    id, reference_code, venue_id, payment_details_updated_at,
    payment_details_updated_by, payment_details_verified_otp_at,
    payment_details_otp_required, owner_phone_verification_bypassed,
    verification_method, verification_reason, verified_by, verified_at
  ) VALUES (
    generated_id, generated_reference, p_venue_id, destination_row.updated_at,
    destination_row.updated_by, destination_row.verified_otp_at,
    otp_required, true,
    pg_catalog.btrim(p_verification_method), pg_catalog.btrim(p_verification_reason),
    actor, now_at
  );

  IF application_updated THEN
    INSERT INTO public.audit_events (
      actor_user_id, actor_role, action, entity_type, entity_id,
      operation_id, reason, after_state
    ) VALUES (
      actor, 'super_admin', 'venue.payment_details.imported_from_approved_onboarding',
      'venue_payment_details', p_venue_id::text, generated_id,
      pg_catalog.btrim(p_verification_reason),
      pg_catalog.jsonb_build_object(
        'source', 'approved_onboarding',
        'owner_user_id', owner_user,
        'owner_phone_verified', false,
        'owner_phone_verification_bypassed', true
      )
    );
  END IF;

  INSERT INTO public.audit_events (
    actor_user_id, actor_role, action, entity_type, entity_id,
    operation_id, reason, before_state, after_state
  ) VALUES (
    actor, 'super_admin', 'venue.payment_destination.verified_with_owner_phone_override',
    'venue_payment_destination_verification', generated_reference,
    generated_id, pg_catalog.btrim(p_verification_reason),
    pg_catalog.jsonb_build_object(
      'owner_phone_verification_bypassed', false,
      'owner_phone_verified', false,
      'payment_destination_active', destination_was_active
    ),
    pg_catalog.jsonb_build_object(
      'venue_id', p_venue_id,
      'reference_code', generated_reference,
      'verification_method', pg_catalog.btrim(p_verification_method),
      'payment_details_updated_at', destination_row.updated_at,
      'owner_phone_verification_bypassed', true,
      'owner_phone_verified', false,
      'source', CASE WHEN application_updated THEN 'approved_onboarding' ELSE 'current_destination' END
    )
  );

  RETURN generated_reference;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_record_venue_payment_verification(uuid,text,text,boolean,timestamptz,boolean)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.admin_record_venue_payment_verification(uuid,text,text,boolean,timestamptz,boolean)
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
     OR (
       (otp_required OR verification_row.payment_details_otp_required)
       AND destination_row.verified_otp_at IS NULL
       AND NOT verification_row.owner_phone_verification_bypassed
     )
     OR destination_row.updated_at IS DISTINCT FROM verification_row.payment_details_updated_at
     OR destination_row.updated_by IS DISTINCT FROM verification_row.payment_details_updated_by
     OR destination_row.verified_otp_at IS DISTINCT FROM verification_row.payment_details_verified_otp_at
     OR (
       NOT verification_row.owner_phone_verification_bypassed
       AND NOT EXISTS (
         SELECT 1 FROM public.venue_memberships AS vm
         WHERE vm.venue_id = p_venue
           AND vm.user_id = destination_row.updated_by
           AND vm.revoked_at IS NULL
           AND vm.active_from <= now_at
           AND (vm.active_until IS NULL OR vm.active_until > now_at)
       )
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
  ) VALUES (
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
      'payment_destination_reference', pg_catalog.btrim(p_payment_destination_reference),
      'owner_phone_verification_bypassed', verification_row.owner_phone_verification_bypassed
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
