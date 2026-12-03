-- Forward-only owner booking backend additions. Applied migrations stay immutable.
-- This file is intentionally not an approval to deploy. Verify hosted schema and backup first.
-- BLOCKED: the admin web owner-payment OTP toggle still calls its settings RPC
-- from an authenticated browser session. Revoking that grant below would break
-- the toggle. Keep this fail-closed guard until a verified MFA-checked server
-- route replaces that call and the complete booking-change and subscription-
-- proof flows can be reviewed against their storage and payment prerequisites.
DO $$
BEGIN
  RAISE EXCEPTION 'owner_backend_forward_blocked_admin_otp_route_and_payment_flows_required';
END;
$$;

-- PDF/JPEG/PNG support is implemented by 20261127120001_customer_payment_choice_pdf_receipts.
-- Assert its private, 10 MiB storage boundary rather than weakening or recreating it.
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM storage.buckets b WHERE b.id = 'booking-receipts'
      AND b.public = false AND b.file_size_limit = 10485760
      AND b.allowed_mime_types @> ARRAY['image/jpeg','image/png','application/pdf']::text[]
  ) OR to_regclass('app_private.media_scan_evidence') IS NULL THEN
    RAISE EXCEPTION 'scanned_private_receipt_foundation_required';
  END IF;
END;
$$;

-- These settings RPCs must not be executable through an ordinary authenticated
-- Data API session. Their Super Admin body checks remain defense in depth.
-- The existing admin UI calls the owner-OTP toggle directly; it must move to
-- an authenticated, MFA-checked server route before this migration is applied.
REVOKE ALL ON FUNCTION public.update_booking_runtime_settings(integer, integer, integer, text)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.update_customer_booking_phone_otp_requirement(boolean, text)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.update_owner_payment_details_otp_requirement(boolean, text)
  FROM PUBLIC, anon, authenticated, service_role;
DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM (VALUES
      ('public.update_booking_runtime_settings(integer,integer,integer,text)'),
      ('public.update_customer_booking_phone_otp_requirement(boolean,text)'),
      ('public.update_owner_payment_details_otp_requirement(boolean,text)')
    ) AS f(signature)
    WHERE pg_catalog.has_function_privilege('authenticated', f.signature, 'EXECUTE')
       OR pg_catalog.has_function_privilege('anon', f.signature, 'EXECUTE')
  ) THEN
    RAISE EXCEPTION 'booking_runtime_settings_rpc_grant_preflight_failed';
  END IF;
END;
$$;

-- Do not change the service-only expiry entry points or their scheduled job.
-- Refuse to proceed if the hosted worker has drifted from the applied booking
-- migration; a missed expiry worker would leave claims behind.
DO $$
BEGIN
  IF pg_catalog.to_regclass('cron.job') IS NULL
     OR NOT EXISTS (
       SELECT 1 FROM cron.job j
       WHERE j.jobname = 'saha-expire-stale-booking-holds'
         AND j.schedule = '* * * * *'
         AND j.command = 'SELECT public.expire_stale_holds();'
     )
     OR pg_catalog.has_function_privilege('authenticated', 'public.expire_stale_holds()', 'EXECUTE')
     OR pg_catalog.has_function_privilege('anon', 'public.expire_stale_holds()', 'EXECUTE')
     OR pg_catalog.has_function_privilege('authenticated', 'public.expire_booking_holds()', 'EXECUTE')
     OR pg_catalog.has_function_privilege('anon', 'public.expire_booking_holds()', 'EXECUTE') THEN
    RAISE EXCEPTION 'booking_expiry_cron_or_grants_preflight_failed';
  END IF;
END;
$$;

-- Preserve the legacy column and RPC signature, but make the near-start value
-- equal to the main runtime hold. Both are 15 minutes by default.
UPDATE public.booking_platform_settings
SET booking_hold_minutes = 15,
    booking_hold_near_start_minutes = 15,
    receipt_retry_window_minutes = 30,
    updated_at = clock_timestamp()
WHERE id = 1;
ALTER TABLE public.booking_platform_settings
  ADD CONSTRAINT booking_hold_uniform_minutes_ck
  CHECK (booking_hold_near_start_minutes = booking_hold_minutes),
  ADD COLUMN subscription_grace_days integer NOT NULL DEFAULT 3
  CHECK (subscription_grace_days = 3);

-- Only an IBAN destination exists at launch. Snapshots remain immutable.
ALTER TABLE public.venue_payment_details
  ADD COLUMN destination_type text NOT NULL DEFAULT 'iban'
  CHECK (destination_type = 'iban');
ALTER TABLE public.booking_destination_snapshots
  ADD COLUMN destination_type text NOT NULL DEFAULT 'iban'
  CHECK (destination_type = 'iban');

ALTER TABLE public.booking_payments
  ADD COLUMN verified_amount_mismatch boolean GENERATED ALWAYS AS
    (verified_amount_minor IS NOT NULL AND
     verified_amount_minor <> amount_to_send_minor) STORED;

-- The latest create_booking_hold body (from the D37 forward migration) is
-- reproduced below with only its hold-length selection changed.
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
  hold_minutes := s.booking_hold_minutes;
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
REVOKE ALL ON FUNCTION public.create_booking_hold(uuid, timestamptz, text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.create_booking_hold(uuid, timestamptz, text)
  TO authenticated;


-- Current destination edits previously overwrote the only venue row. Keep a
-- masked, append-only history from this migration forward; historical booking
-- snapshots are exposed separately in the owner read below.
CREATE TABLE public.venue_payment_destination_history (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  venue_id uuid NOT NULL REFERENCES public.venues(id) ON DELETE RESTRICT,
  changed_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  changed_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  account_holder_name text NOT NULL,
  bank_name text NOT NULL,
  iban_masked text NOT NULL,
  destination_type text NOT NULL DEFAULT 'iban' CHECK (destination_type = 'iban'),
  is_active boolean NOT NULL
);
CREATE INDEX venue_payment_destination_history_venue_time_idx
  ON public.venue_payment_destination_history (venue_id, changed_at DESC);
ALTER TABLE public.venue_payment_destination_history ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.venue_payment_destination_history FROM PUBLIC, anon, authenticated, service_role;

INSERT INTO public.venue_payment_destination_history
  (venue_id, changed_by, changed_at, account_holder_name, bank_name,
   iban_masked, destination_type, is_active)
SELECT venue_id, updated_by, updated_at, account_holder_name, bank_name,
       left(iban, 4) || '••••' || right(iban, 4), destination_type, is_active
FROM public.venue_payment_details;

CREATE FUNCTION app_private.capture_venue_payment_destination_history()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    INSERT INTO public.venue_payment_destination_history
      (venue_id, changed_by, account_holder_name, bank_name, iban_masked,
       destination_type, is_active)
    VALUES (NEW.venue_id, NEW.updated_by, NEW.account_holder_name, NEW.bank_name,
            pg_catalog.left(NEW.iban, 4) || '••••' || pg_catalog.right(NEW.iban, 4),
            NEW.destination_type, NEW.is_active);
  ELSIF ROW(OLD.account_holder_name, OLD.bank_name, OLD.iban, OLD.is_active, OLD.destination_type)
    IS DISTINCT FROM
    ROW(NEW.account_holder_name, NEW.bank_name, NEW.iban, NEW.is_active, NEW.destination_type) THEN
    INSERT INTO public.venue_payment_destination_history
      (venue_id, changed_by, account_holder_name, bank_name, iban_masked,
       destination_type, is_active)
    VALUES (NEW.venue_id, NEW.updated_by, NEW.account_holder_name, NEW.bank_name,
            pg_catalog.left(NEW.iban, 4) || '••••' || pg_catalog.right(NEW.iban, 4),
            NEW.destination_type, NEW.is_active);
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION app_private.capture_venue_payment_destination_history()
  FROM PUBLIC, anon, authenticated, service_role;
CREATE TRIGGER capture_venue_payment_destination_history
  AFTER INSERT OR UPDATE ON public.venue_payment_details
  FOR EACH ROW EXECUTE FUNCTION app_private.capture_venue_payment_destination_history();

CREATE FUNCTION public.owner_list_destination_history(p_venue uuid)
RETURNS TABLE (source text, booking_id uuid, changed_at timestamptz,
  account_holder_name text, bank_name text, iban_masked text, destination_type text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT 'destination_change'::text, NULL::uuid, h.changed_at,
         h.account_holder_name, h.bank_name, h.iban_masked, h.destination_type
  FROM public.venue_payment_destination_history h
  WHERE p_venue IS NOT NULL AND app_private.current_actor_id() IS NOT NULL
    AND app_private.is_active_owner_session() AND app_private.owns_venue(p_venue)
    AND h.venue_id = p_venue
  UNION ALL
  SELECT 'booking_snapshot'::text, d.booking_id, d.created_at,
         d.account_holder_name, d.bank_name,
         pg_catalog.left(d.iban, 4) || '••••' || pg_catalog.right(d.iban, 4),
         d.destination_type
  FROM public.booking_destination_snapshots d
  JOIN public.bookings b ON b.id = d.booking_id
  WHERE p_venue IS NOT NULL AND app_private.current_actor_id() IS NOT NULL
    AND app_private.is_active_owner_session() AND app_private.owns_venue(p_venue)
    AND b.venue_id = p_venue
  ORDER BY changed_at DESC;
$$;
REVOKE ALL ON FUNCTION public.owner_list_destination_history(uuid)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.owner_list_destination_history(uuid) TO authenticated;

CREATE FUNCTION public.owner_list_receipt_history(p_venue uuid)
RETURNS TABLE (receipt_id uuid, booking_id uuid, slot_start timestamptz,
  submitted_at timestamptz, attempt_number smallint, review_status text,
  storage_path text, currency_code text, expected_amount_minor bigint,
  verified_amount_minor bigint, reviewer_id uuid, reviewed_at timestamptz,
  reason text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT r.id, r.booking_id, b.slot_start, r.submitted_at, r.attempt_number,
         r.review_status, r.storage_path, b.currency_code,
         p.amount_to_send_minor, p.verified_amount_minor,
         r.reviewer_id, r.reviewed_at, r.reason
  FROM public.booking_receipts r
  JOIN public.bookings b ON b.id = r.booking_id
  JOIN public.booking_payments p ON p.booking_id = b.id
  WHERE p_venue IS NOT NULL AND app_private.current_actor_id() IS NOT NULL
    AND app_private.is_active_owner_session() AND app_private.owns_venue(p_venue)
    AND b.venue_id = p_venue
  ORDER BY r.submitted_at DESC;
$$;
REVOKE ALL ON FUNCTION public.owner_list_receipt_history(uuid)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.owner_list_receipt_history(uuid) TO authenticated;

-- App customer names come from profiles. Manual rows have no stable customer
-- identity and are not conflated into this list.
CREATE FUNCTION public.owner_list_customers(p_venue uuid)
RETURNS TABLE (customer_name text, game_count bigint)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT by_customer.customer_name, by_customer.game_count
  FROM (
    SELECT b.customer_id, p.display_name AS customer_name,
           pg_catalog.count(*)::bigint AS game_count
    FROM public.bookings b
    LEFT JOIN public.profiles p ON p.user_id = b.customer_id
    WHERE p_venue IS NOT NULL AND app_private.current_actor_id() IS NOT NULL
      AND app_private.is_active_owner_session() AND app_private.owns_venue(p_venue)
      AND b.venue_id = p_venue AND b.booking_kind = 'customer'
      AND b.status = 'confirmed'
    GROUP BY b.customer_id, p.display_name
  ) by_customer
  ORDER BY by_customer.game_count DESC, by_customer.customer_name;
$$;
REVOKE ALL ON FUNCTION public.owner_list_customers(uuid)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.owner_list_customers(uuid) TO authenticated;

CREATE FUNCTION public.owner_list_booking_details(p_venue uuid, p_day date)
RETURNS TABLE (booking_id uuid, slot_start timestamptz, slot_end timestamptz,
  status text, booking_kind text, customer_name text, currency_code text,
  amount_due_minor bigint)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT b.id, b.slot_start, b.slot_end, b.status, b.booking_kind,
         CASE WHEN b.booking_kind = 'manual' THEN b.customer_label
              ELSE p.display_name END,
         b.currency_code, b.amount_due_minor
  FROM public.bookings b
  JOIN public.venues v ON v.id = b.venue_id
  LEFT JOIN public.profiles p ON p.user_id = b.customer_id
  WHERE p_venue IS NOT NULL AND p_day IS NOT NULL
    AND app_private.current_actor_id() IS NOT NULL
    AND app_private.is_active_owner_session() AND app_private.owns_venue(p_venue)
    AND b.venue_id = p_venue
    AND (b.slot_start AT TIME ZONE v.timezone_name)::date = p_day
  ORDER BY b.slot_start, b.id;
$$;
REVOKE ALL ON FUNCTION public.owner_list_booking_details(uuid, date)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.owner_list_booking_details(uuid, date) TO authenticated;

CREATE FUNCTION public.owner_list_notifications(p_venue uuid)
RETURNS TABLE (notification_id uuid, booking_id uuid, event_type text,
  created_at timestamptz, read_at timestamptz)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT n.id, n.booking_id, n.event_type, n.created_at, n.read_at
  FROM public.notifications n
  JOIN public.bookings b ON b.id = n.booking_id
  WHERE p_venue IS NOT NULL AND app_private.current_actor_id() IS NOT NULL
    AND app_private.is_active_owner_session() AND app_private.owns_venue(p_venue)
    AND n.recipient_user_id = app_private.current_actor_id()
    AND n.recipient_role = 'venue_admin' AND b.venue_id = p_venue
  ORDER BY n.created_at DESC;
$$;
REVOKE ALL ON FUNCTION public.owner_list_notifications(uuid)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.owner_list_notifications(uuid) TO authenticated;

-- An owner can link only a private image they uploaded and that the trusted
-- scanner marked clean. Public release still follows the separate media flow.
CREATE FUNCTION public.owner_link_venue_photo(p_venue uuid, p_storage_path text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  actor uuid := app_private.current_actor_id();
  object_row storage.objects%ROWTYPE;
  venue_row public.venues%ROWTYPE;
  existing_id uuid;
  next_position smallint;
BEGIN
  IF actor IS NULL OR NOT app_private.is_active_owner_session()
     OR NOT app_private.owns_venue(p_venue) THEN
    RAISE EXCEPTION 'active_venue_owner_required' USING ERRCODE = '42501';
  END IF;
  IF p_storage_path IS NULL OR p_storage_path NOT LIKE actor::text || '/%'
     OR pg_catalog.length(p_storage_path) > 1024 THEN
    RAISE EXCEPTION 'invalid_owner_photo_path' USING ERRCODE = '22023';
  END IF;
  SELECT * INTO venue_row FROM public.venues WHERE id = p_venue FOR UPDATE;
  IF NOT FOUND OR venue_row.archived_at IS NOT NULL THEN
    RAISE EXCEPTION 'venue_unavailable' USING ERRCODE = '42501';
  END IF;
  SELECT id INTO existing_id FROM public.venue_photos
    WHERE venue_id = p_venue AND storage_path = p_storage_path;
  IF existing_id IS NOT NULL THEN RETURN existing_id; END IF;
  SELECT * INTO object_row FROM storage.objects
    WHERE bucket_id = 'venue-onboarding' AND name = p_storage_path
      AND owner_id = actor::text;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'clean_owner_photo_required' USING ERRCODE = '22023';
  END IF;
  IF coalesce(object_row.metadata->>'mimetype', '')
       NOT IN ('image/jpeg','image/png','image/webp')
     OR coalesce(object_row.metadata->>'size', '') !~ '^[0-9]+$'
     OR CASE WHEN coalesce(object_row.metadata->>'size', '') ~ '^[0-9]+$'
             THEN (object_row.metadata->>'size')::bigint NOT BETWEEN 12 AND 10485760
             ELSE true END
     OR NOT EXISTS (
       SELECT 1 FROM app_private.media_scan_evidence e
       WHERE e.bucket_id = 'venue-onboarding'
         AND e.object_path = p_storage_path AND e.storage_object_id = object_row.id
         AND e.content_type = object_row.metadata->>'mimetype'
         AND e.byte_size = (object_row.metadata->>'size')::bigint
         AND e.scan_status = 'clean'
         AND e.scanned_at >= clock_timestamp() - interval '30 days'
     ) THEN
    RAISE EXCEPTION 'clean_owner_photo_required' USING ERRCODE = '22023';
  END IF;
  IF EXISTS (SELECT 1 FROM public.venue_photos
    WHERE storage_path = p_storage_path AND venue_id <> p_venue) THEN
    RAISE EXCEPTION 'photo_already_linked' USING ERRCODE = '23505';
  END IF;
  SELECT s.position INTO next_position
  FROM pg_catalog.generate_series(0, 9) AS s(position)
  WHERE NOT EXISTS (SELECT 1 FROM public.venue_photos p
    WHERE p.venue_id = p_venue AND p.position = s.position)
  ORDER BY s.position LIMIT 1;
  IF next_position IS NULL THEN
    RAISE EXCEPTION 'venue_photo_limit_reached' USING ERRCODE = '22023';
  END IF;
  INSERT INTO public.venue_photos (venue_id, storage_path, position, created_by)
  VALUES (p_venue, p_storage_path, next_position, actor) RETURNING id INTO existing_id;
  RETURN existing_id;
END;
$$;
REVOKE ALL ON FUNCTION public.owner_link_venue_photo(uuid, text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.owner_link_venue_photo(uuid, text) TO authenticated;

-- Deliberate public projection: its owner can inspect private claims, while
-- anon can see only published field/day/hour availability. security_barrier
-- prevents caller-supplied predicates from running ahead of these filters.
-- Do not set security_invoker on this view: anon has no base-table privileges.
CREATE VIEW public.public_venue_slot_availability
  WITH (security_barrier = true, security_invoker = false) AS
SELECT v.id AS venue_id, d.venue_day AS day, generated.slot_start,
  NOT EXISTS (
    SELECT 1 FROM public.venue_slot_blocks bl
    WHERE bl.venue_id = v.id AND bl.slot_start = generated.slot_start
  ) AND NOT EXISTS (
    SELECT 1 FROM public.booking_slot_claims c
    JOIN public.bookings b ON b.id = c.booking_id
    WHERE c.venue_id = v.id AND c.slot_start = generated.slot_start
      AND (b.status NOT IN ('held', 'rejected')
        OR b.hold_expires_at > statement_timestamp())
  ) AS available
FROM public.venues v
JOIN public.markets m ON m.id = v.market_id AND m.is_enabled
JOIN public.cities city ON city.id = v.city_id
  AND city.market_id = v.market_id AND city.is_enabled
JOIN public.venue_subscriptions sub ON sub.venue_id = v.id
  AND sub.term_start_at <= statement_timestamp()
  AND sub.grace_ends_at > statement_timestamp()
CROSS JOIN LATERAL generate_series(0, 14) AS day_offset(n)
CROSS JOIN LATERAL (
  SELECT (statement_timestamp() AT TIME ZONE m.timezone_name)::date
    + day_offset.n AS venue_day
) d
JOIN public.venue_opening_hours h ON h.venue_id = v.id
  AND h.weekday = extract(dow FROM d.venue_day)::smallint
  AND NOT h.is_closed
CROSS JOIN LATERAL generate_series(
  CASE WHEN h.is_24_hours THEN (d.venue_day::timestamp AT TIME ZONE m.timezone_name)
       ELSE ((d.venue_day + h.opens_at) AT TIME ZONE m.timezone_name) END,
  CASE WHEN h.is_24_hours THEN
         (((d.venue_day + 1)::timestamp AT TIME ZONE m.timezone_name) - interval '1 hour')
       ELSE (((d.venue_day + h.closes_at) AT TIME ZONE m.timezone_name) - interval '1 hour') END,
  interval '1 hour'
) AS generated(slot_start)
WHERE v.publication_status = 'published' AND v.archived_at IS NULL
  AND generated.slot_start >= statement_timestamp() + interval '30 minutes';
REVOKE ALL ON public.public_venue_slot_availability
  FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT ON public.public_venue_slot_availability TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.browse_venue_slots(p_venue uuid, p_day date)
RETURNS TABLE (slot_start timestamptz, available boolean)
LANGUAGE sql STABLE SECURITY INVOKER SET search_path = '' AS $$
  SELECT s.slot_start, s.available
  FROM public.public_venue_slot_availability s
  WHERE s.venue_id = p_venue AND s.day = p_day
  ORDER BY s.slot_start;
$$;
REVOKE ALL ON FUNCTION public.browse_venue_slots(uuid, date)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.browse_venue_slots(uuid, date) TO anon, authenticated;

-- Readiness is called after customer sign-in; anonymous callers need no
-- access to its definer lookup of auth and payment-destination state.
REVOKE ALL ON FUNCTION public.customer_booking_readiness(uuid)
  FROM PUBLIC, anon;

NOTIFY pgrst, 'reload schema';
