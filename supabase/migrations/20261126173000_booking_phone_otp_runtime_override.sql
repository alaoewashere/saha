-- Temporary customer booking phone-OTP override.
-- Authentication remains mandatory. The default is secure (phone OTP required);
-- Development can disable only this extra booking gate through an audited RPC.

ALTER TABLE public.booking_platform_settings
  ADD COLUMN customer_phone_otp_required boolean NOT NULL DEFAULT true;

CREATE FUNCTION app_private.booking_customer_phone_gate_passes(p_actor uuid)
RETURNS boolean
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = pg_catalog, public, auth AS $$
DECLARE
  phone_required boolean;
BEGIN
  IF p_actor IS NULL THEN RETURN false; END IF;
  SELECT customer_phone_otp_required INTO phone_required
    FROM public.booking_platform_settings WHERE id = 1;
  IF NOT FOUND OR phone_required THEN
    RETURN EXISTS (SELECT 1 FROM auth.users u
      WHERE u.id = p_actor AND u.phone_confirmed_at IS NOT NULL);
  END IF;
  RETURN true;
END;
$$;
REVOKE ALL ON FUNCTION app_private.booking_customer_phone_gate_passes(uuid)
  FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.update_customer_booking_phone_otp_requirement(
  p_required boolean, p_reason text
)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public, app_private AS $$
DECLARE
  actor uuid := app_private.current_actor_id();
  previous boolean;
BEGIN
  IF NOT app_private.is_super_admin() THEN
    RAISE EXCEPTION 'super_admin_required' USING ERRCODE = '42501';
  END IF;
  IF p_required IS NULL OR p_reason IS NULL
     OR length(btrim(p_reason)) NOT BETWEEN 1 AND 500 THEN
    RAISE EXCEPTION 'invalid_booking_phone_requirement' USING ERRCODE = '22023';
  END IF;
  SELECT customer_phone_otp_required INTO previous
    FROM public.booking_platform_settings WHERE id = 1 FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'booking_settings_missing' USING ERRCODE = '55000'; END IF;
  UPDATE public.booking_platform_settings
    SET customer_phone_otp_required = p_required, updated_by = actor,
        updated_at = clock_timestamp()
    WHERE id = 1;
  INSERT INTO public.audit_events
    (actor_user_id, actor_role, action, entity_type, entity_id, operation_id,
     reason, before_state, after_state)
  VALUES (actor, 'super_admin', 'booking.customer_phone_otp_requirement.updated',
    'booking_platform_settings', '1', gen_random_uuid(), btrim(p_reason),
    jsonb_build_object('customer_phone_otp_required', previous),
    jsonb_build_object('customer_phone_otp_required', p_required));
END;
$$;

CREATE OR REPLACE FUNCTION public.create_booking_hold(
  p_venue_id uuid, p_slot_start timestamptz, p_payment_option text
)
RETURNS TABLE (
  booking_id uuid, slot_start timestamptz, slot_end timestamptz, venue_name text,
  market_id text, currency_code text, price_minor bigint, payment_option text,
  amount_to_send_minor bigint, remaining_amount_minor bigint, hold_expires_at timestamptz
)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public, app_private, auth AS $$
DECLARE
  actor uuid := app_private.current_actor_id();
  now_at timestamptz := clock_timestamp();
  v public.venues%ROWTYPE;
  m public.markets%ROWTYPE;
  s public.booking_platform_settings%ROWTYPE;
  destination public.venue_payment_details%ROWTYPE;
  local_slot timestamp;
  hold_minutes integer;
  amount bigint;
  expiry_count integer;
BEGIN
  SELECT * INTO s FROM public.booking_platform_settings WHERE id = 1;
  IF actor IS NULL OR NOT app_private.booking_customer_phone_gate_passes(actor) THEN
    RAISE EXCEPTION 'verified_customer_phone_required' USING ERRCODE = '42501';
  END IF;
  IF p_payment_option IS NULL OR p_payment_option NOT IN ('deposit_50', 'full') OR p_slot_start IS NULL
     OR date_trunc('hour', p_slot_start) <> p_slot_start THEN
    RAISE EXCEPTION 'invalid_booking_request' USING ERRCODE = '22023';
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(
    p_venue_id::text || ':' || to_char(p_slot_start AT TIME ZONE 'UTC', 'YYYY-MM-DD HH24:MI:SS'), 0));
  PERFORM public.expire_stale_holds();
  SELECT * INTO v FROM public.venues WHERE id = p_venue_id AND publication_status = 'published' FOR SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'venue_unavailable' USING ERRCODE = '22023'; END IF;
  SELECT * INTO m FROM public.markets WHERE id = v.market_id AND is_enabled;
  IF NOT FOUND OR v.market_id NOT IN ('IQ', 'TR') OR v.currency_code <> m.currency_code THEN
    RAISE EXCEPTION 'venue_market_unavailable' USING ERRCODE = '22023';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.cities c WHERE c.id = v.city_id
      AND c.market_id = v.market_id AND c.is_enabled) THEN
    RAISE EXCEPTION 'venue_city_unavailable' USING ERRCODE = '22023';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.venue_subscriptions sub WHERE sub.venue_id = v.id
      AND sub.term_start_at <= now_at AND sub.grace_ends_at > now_at) THEN
    RAISE EXCEPTION 'venue_subscription_not_eligible' USING ERRCODE = '55000';
  END IF;
  IF p_slot_start < now_at + interval '30 minutes'
     OR (p_slot_start AT TIME ZONE m.timezone_name)::date >
        (now_at AT TIME ZONE m.timezone_name)::date + 14 THEN
    RAISE EXCEPTION 'slot_outside_booking_window' USING ERRCODE = '22023';
  END IF;
  local_slot := p_slot_start AT TIME ZONE m.timezone_name;
  IF NOT EXISTS (SELECT 1 FROM public.venue_opening_hours h
      WHERE h.venue_id = v.id AND h.weekday = extract(dow FROM local_slot)::smallint
        AND NOT h.is_closed
        AND (h.is_24_hours OR (local_slot::time >= h.opens_at
          AND (local_slot + interval '1 hour')::time <= h.closes_at))) THEN
    RAISE EXCEPTION 'outside_operating_hours' USING ERRCODE = '22023';
  END IF;
  IF EXISTS (SELECT 1 FROM public.venue_slot_blocks bl
      WHERE bl.venue_id = v.id AND bl.slot_start = p_slot_start) THEN
    RAISE EXCEPTION 'slot_unavailable' USING ERRCODE = '23P01';
  END IF;
  IF EXISTS (SELECT 1 FROM public.bookings b WHERE b.customer_id = actor
      AND b.status IN ('held', 'receipt_submitted', 'rejected')) THEN
    RAISE EXCEPTION 'active_customer_booking_exists' USING ERRCODE = '23505';
  END IF;
  SELECT count(*) INTO expiry_count FROM public.booking_hold_expiry_events e
    WHERE e.customer_id = actor AND e.expired_at > now_at - interval '24 hours';
  IF expiry_count >= 3 AND NOT EXISTS (SELECT 1 FROM public.booking_hold_restriction_overrides o
      WHERE o.customer_id = actor AND o.valid_until > now_at) THEN
    RAISE EXCEPTION 'booking_hold_restriction_active' USING ERRCODE = '55000';
  END IF;
  IF v.hourly_price_minor IS NULL OR v.hourly_price_minor <= 0 THEN
    RAISE EXCEPTION 'venue_price_unavailable' USING ERRCODE = '55000';
  END IF;
  SELECT * INTO destination FROM public.venue_payment_details d
    WHERE d.venue_id = v.id AND d.is_active AND d.market_id = v.market_id
      AND d.currency_code = v.currency_code;
  IF NOT FOUND THEN RAISE EXCEPTION 'venue_payment_details_unavailable' USING ERRCODE = '55000'; END IF;
  hold_minutes := CASE WHEN p_slot_start > now_at + interval '60 minutes'
    THEN s.booking_hold_minutes ELSE s.booking_hold_near_start_minutes END;
  amount := CASE WHEN p_payment_option = 'deposit_50'
    THEN v.hourly_price_minor / 2 + v.hourly_price_minor % 2
    ELSE v.hourly_price_minor END;
  INSERT INTO public.bookings
    (venue_id, market_id, currency_code, customer_id, created_by, booking_kind, status,
     slot_start, slot_end, price_minor, payment_option, amount_due_minor, hold_expires_at)
  VALUES (v.id, v.market_id, v.currency_code, actor, actor, 'customer', 'held',
    p_slot_start, p_slot_start + interval '1 hour', v.hourly_price_minor,
    p_payment_option, amount, now_at + make_interval(mins => hold_minutes))
  RETURNING id INTO booking_id;
  INSERT INTO public.booking_slot_claims(venue_id, slot_start, booking_id)
    VALUES (v.id, p_slot_start, booking_id);
  INSERT INTO public.booking_payments
    (booking_id, currency_code, payment_option, price_minor, chosen_amount_minor,
     amount_to_send_minor, remaining_amount_minor)
  VALUES (booking_id, v.currency_code, p_payment_option, v.hourly_price_minor, amount,
    amount, v.hourly_price_minor - amount);
  INSERT INTO public.booking_destination_snapshots
    (booking_id, market_id, currency_code, account_holder_name, bank_name, iban)
  VALUES (booking_id, v.market_id, v.currency_code, destination.account_holder_name,
    destination.bank_name, destination.iban);
  INSERT INTO public.booking_payment_events(booking_id, actor_user_id, event_type, amount_minor, reason)
    VALUES (booking_id, actor, 'hold_created', amount, 'Customer created a booking hold');
  INSERT INTO public.audit_events
    (actor_user_id, actor_role, action, entity_type, entity_id, operation_id, reason, after_state)
  VALUES (actor, 'customer', 'booking.hold.created', 'booking', booking_id::text,
    gen_random_uuid(), 'Customer created a booking hold', jsonb_build_object(
      'venue_id', v.id, 'slot_start', p_slot_start, 'status', 'held',
      'currency_code', v.currency_code, 'price_minor', v.hourly_price_minor,
      'payment_option', p_payment_option));
  slot_start := p_slot_start;
  slot_end := p_slot_start + interval '1 hour';
  venue_name := v.display_name;
  market_id := v.market_id;
  currency_code := v.currency_code;
  price_minor := v.hourly_price_minor;
  payment_option := p_payment_option;
  amount_to_send_minor := amount;
  remaining_amount_minor := v.hourly_price_minor - amount;
  hold_expires_at := now_at + make_interval(mins => hold_minutes);
  RETURN NEXT;
END;
$$;

CREATE OR REPLACE FUNCTION public.submit_receipt(p_booking_id uuid, p_storage_path text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public, app_private, auth, storage AS $$
DECLARE
  actor uuid := app_private.current_actor_id();
  b public.bookings%ROWTYPE;
  last_receipt public.booking_receipts%ROWTYPE;
  receipt_id uuid;
  attempt smallint;
  ext text;
BEGIN
  SELECT * INTO b FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
  IF NOT FOUND OR b.customer_id IS DISTINCT FROM actor OR actor IS NULL
     OR NOT app_private.booking_customer_phone_gate_passes(actor) THEN
    RAISE EXCEPTION 'booking_not_accessible' USING ERRCODE = '42501';
  END IF;
  IF p_storage_path IS NULL OR p_storage_path !~
      ('^' || p_booking_id::text || '/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.(jpg|png|heic)$') THEN
    RAISE EXCEPTION 'invalid_receipt_storage_path' USING ERRCODE = '22023';
  END IF;
  IF EXISTS (SELECT 1 FROM public.booking_receipts r
      WHERE r.booking_id = p_booking_id AND r.storage_path = p_storage_path) THEN
    SELECT id INTO receipt_id FROM public.booking_receipts
      WHERE booking_id = p_booking_id AND storage_path = p_storage_path;
    RETURN receipt_id;
  END IF;
  SELECT * INTO last_receipt FROM public.booking_receipts
    WHERE booking_id = p_booking_id ORDER BY attempt_number DESC LIMIT 1;
  IF b.status = 'held' THEN
    IF b.hold_expires_at <= clock_timestamp() THEN
      RAISE EXCEPTION 'booking_deadline_elapsed' USING ERRCODE = '22023';
    END IF;
  ELSIF b.status = 'rejected' THEN
    IF last_receipt.retry_deadline IS NULL OR last_receipt.retry_deadline <= clock_timestamp()
       OR b.hold_expires_at <= clock_timestamp() THEN
      RAISE EXCEPTION 'receipt_retry_deadline_elapsed' USING ERRCODE = '22023';
    END IF;
  ELSE
    RAISE EXCEPTION 'booking_not_accepting_receipts' USING ERRCODE = '22023';
  END IF;
  attempt := coalesce(last_receipt.attempt_number, 0) + 1;
  IF attempt > 3 THEN RAISE EXCEPTION 'receipt_attempt_limit_reached' USING ERRCODE = '55000'; END IF;
  ext := lower(split_part(p_storage_path, '.', 2));
  IF NOT EXISTS (SELECT 1 FROM storage.objects o
      WHERE o.bucket_id = 'booking-receipts' AND o.name = p_storage_path
        AND o.owner_id = actor::text
        AND (o.metadata->>'mimetype') IN ('image/jpeg', 'image/png', 'image/heic')
        AND coalesce((o.metadata->>'size')::bigint, 10485761) <= 10485760
        AND ext IN ('jpg', 'png', 'heic')) THEN
    RAISE EXCEPTION 'receipt_file_missing_or_invalid' USING ERRCODE = '22023';
  END IF;
  INSERT INTO public.booking_receipts(booking_id, attempt_number, storage_path, uploaded_by)
    VALUES (p_booking_id, attempt, p_storage_path, actor) RETURNING id INTO receipt_id;
  UPDATE public.bookings SET status = 'receipt_submitted', hold_expires_at = NULL,
    updated_at = clock_timestamp() WHERE id = p_booking_id;
  INSERT INTO public.booking_payment_events(booking_id, actor_user_id, event_type, amount_minor, reason)
    VALUES (p_booking_id, actor, 'receipt_submitted',
      (SELECT amount_to_send_minor FROM public.booking_payments WHERE booking_id = p_booking_id),
      'Customer submitted a transfer receipt');
  INSERT INTO public.notifications(recipient_user_id, recipient_role, booking_id, event_type, payload, dedupe_key)
    SELECT vm.user_id, 'venue_admin', p_booking_id, 'receipt_submitted',
      jsonb_build_object('venue_id', b.venue_id),
      'receipt-submitted:' || p_booking_id::text || ':' || attempt::text
    FROM public.venue_memberships vm
    WHERE vm.venue_id = b.venue_id AND vm.role = 'venue_admin' AND vm.revoked_at IS NULL
      AND vm.active_from <= clock_timestamp()
      AND (vm.active_until IS NULL OR vm.active_until > clock_timestamp())
    ON CONFLICT (recipient_user_id, dedupe_key) DO NOTHING;
  INSERT INTO public.audit_events
    (actor_user_id, actor_role, action, entity_type, entity_id, operation_id,
     reason, before_state, after_state)
  VALUES (actor, 'customer', 'booking.receipt.submitted', 'booking', p_booking_id::text,
    gen_random_uuid(), 'Customer submitted a transfer receipt',
    jsonb_build_object('status', b.status),
    jsonb_build_object('status', 'receipt_submitted', 'attempt', attempt));
  RETURN receipt_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.customer_booking_readiness(p_venue uuid)
RETURNS TABLE (phone_verified boolean, subscription_eligible boolean,
  payment_destination_ready boolean, receipt_scanning_ready boolean, checkout_enabled boolean)
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = pg_catalog, public, app_private, auth, storage AS $$
  WITH readiness AS (
    SELECT
      EXISTS (SELECT 1 FROM auth.users u WHERE u.id = app_private.current_actor_id()
        AND u.phone_confirmed_at IS NOT NULL) AS phone_ok,
      EXISTS (SELECT 1 FROM public.venue_subscriptions s
        JOIN public.venues v ON v.id = s.venue_id
        JOIN public.markets m ON m.id = v.market_id
        JOIN public.cities c ON c.id = v.city_id AND c.market_id = v.market_id
        WHERE s.venue_id = p_venue AND s.term_start_at <= statement_timestamp()
          AND s.grace_ends_at > statement_timestamp() AND v.publication_status = 'published'
          AND m.is_enabled AND c.is_enabled) AS subscription_ok,
      EXISTS (SELECT 1 FROM public.venue_payment_details d
        WHERE d.venue_id = p_venue AND d.is_active) AS destination_ok,
      (SELECT customer_phone_otp_required FROM public.booking_platform_settings WHERE id = 1)
        AS phone_required
  )
  SELECT r.phone_ok, r.subscription_ok, r.destination_ok, false,
    (app_private.current_actor_id() IS NOT NULL
      AND (NOT coalesce(r.phone_required, true) OR r.phone_ok)
      AND r.subscription_ok AND r.destination_ok)
  FROM readiness r
$$;

GRANT EXECUTE ON FUNCTION public.update_customer_booking_phone_otp_requirement(boolean, text)
  TO authenticated;
REVOKE ALL ON FUNCTION public.update_customer_booking_phone_otp_requirement(boolean, text)
  FROM PUBLIC, anon, service_role;
REVOKE ALL ON FUNCTION app_private.booking_customer_phone_gate_passes(uuid)
  FROM PUBLIC, anon, authenticated, service_role;
NOTIFY pgrst, 'reload schema';
