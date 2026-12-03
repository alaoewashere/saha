-- D37 removes the customer cooldown based on expired booking holds.
-- Keep expiry events and override rows as historical records; disable the obsolete override RPC.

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

DROP FUNCTION IF EXISTS public.admin_override_booking_hold_restriction(uuid, text);
