-- Allow a customer to change the amount choice on their live server hold.
-- The venue, slot, price, currency, and hold deadline remain immutable here.
CREATE OR REPLACE FUNCTION public.customer_set_booking_payment_option(
  p_booking_id uuid,
  p_payment_option text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, app_private AS $$
DECLARE
  actor uuid := app_private.current_actor_id();
  now_at timestamptz := clock_timestamp();
  booking public.bookings%ROWTYPE;
  chosen_amount bigint;
  updated_payment_rows integer;
BEGIN
  IF actor IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '42501';
  END IF;

  IF p_payment_option IS NULL OR p_payment_option NOT IN ('deposit_50', 'full') THEN
    RAISE EXCEPTION 'invalid_payment_option' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO booking
  FROM public.bookings
  WHERE id = p_booking_id
  FOR UPDATE;

  IF NOT FOUND OR booking.customer_id IS DISTINCT FROM actor
     OR booking.booking_kind <> 'customer' THEN
    RAISE EXCEPTION 'booking_not_found' USING ERRCODE = '42501';
  END IF;

  IF booking.status <> 'held' THEN
    RAISE EXCEPTION 'booking_payment_option_locked' USING ERRCODE = '55000';
  END IF;

  IF booking.hold_expires_at IS NULL OR booking.hold_expires_at <= now_at THEN
    RAISE EXCEPTION 'booking_deadline_elapsed' USING ERRCODE = '22023';
  END IF;

  IF booking.payment_option = p_payment_option THEN
    RETURN;
  END IF;

  chosen_amount := CASE WHEN p_payment_option = 'deposit_50'
    THEN booking.price_minor / 2 + booking.price_minor % 2
    ELSE booking.price_minor END;

  UPDATE public.bookings
  SET payment_option = p_payment_option,
      amount_due_minor = chosen_amount,
      updated_at = now_at
  WHERE id = booking.id;

  UPDATE public.booking_payments
  SET payment_option = p_payment_option,
      chosen_amount_minor = chosen_amount,
      amount_to_send_minor = chosen_amount,
      remaining_amount_minor = booking.price_minor - chosen_amount,
      updated_at = now_at
  WHERE booking_id = booking.id;

  GET DIAGNOSTICS updated_payment_rows = ROW_COUNT;
  IF updated_payment_rows <> 1 THEN
    RAISE EXCEPTION 'booking_payment_record_missing' USING ERRCODE = '55000';
  END IF;

  INSERT INTO public.audit_events
    (actor_user_id, actor_role, action, entity_type, entity_id,
     operation_id, reason, before_state, after_state)
  VALUES
    (actor, 'customer', 'booking.payment_option.changed', 'booking', booking.id::text,
     gen_random_uuid(), 'Customer changed payment choice before sending receipt',
     jsonb_build_object('payment_option', booking.payment_option,
       'amount_due_minor', booking.amount_due_minor),
     jsonb_build_object('payment_option', p_payment_option,
       'amount_due_minor', chosen_amount));
END;
$$;

REVOKE ALL ON FUNCTION public.customer_set_booking_payment_option(uuid, text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.customer_set_booking_payment_option(uuid, text)
  TO authenticated;
