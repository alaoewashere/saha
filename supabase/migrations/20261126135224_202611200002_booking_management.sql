-- Booking/payment backend draft, rebuilt against the connected Development schema.
-- Additive: creates booking-owned objects and functions; does not alter app UI.
-- Do not apply until this reviewed SQL is explicitly approved.

DO $$
BEGIN
  IF to_regclass('public.venues') IS NULL
     OR to_regclass('public.markets') IS NULL
     OR to_regclass('public.cities') IS NULL
     OR to_regclass('public.venue_memberships') IS NULL
     OR to_regclass('public.venue_opening_hours') IS NULL
     OR to_regclass('public.venue_subscriptions') IS NULL
     OR to_regclass('public.audit_events') IS NULL
     OR to_regclass('app_private.session_activity') IS NULL
     OR to_regprocedure('app_private.current_actor_id()') IS NULL
     OR to_regprocedure('app_private.is_active_owner_session()') IS NULL
     OR to_regprocedure('app_private.owns_venue(uuid)') IS NULL
     OR to_regprocedure('app_private.is_super_admin()') IS NULL THEN
    RAISE EXCEPTION 'SAHA Development identity, venue, market, hours, subscription, and audit foundations are required';
  END IF;
END;
$$;

-- The owner-payment editor accepts only a recent Auth OTP claim. A caller
-- cannot supply or spoof the verified timestamp as a function argument.
CREATE OR REPLACE FUNCTION app_private.booking_has_recent_otp()
RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY DEFINER
SET search_path = pg_catalog AS $$
DECLARE
  claims jsonb;
  item jsonb;
  raw_time text;
  verified_at timestamptz;
BEGIN
  claims := NULLIF(current_setting('request.jwt.claims', true), '')::jsonb;
  IF claims IS NULL OR jsonb_typeof(claims->'amr') IS DISTINCT FROM 'array' THEN
    RETURN false;
  END IF;
  FOR item IN SELECT value FROM jsonb_array_elements(claims->'amr') LOOP
    IF item->>'method' NOT IN ('otp', 'phone_otp') THEN CONTINUE; END IF;
    raw_time := item->>'timestamp';
    BEGIN
      IF raw_time ~ '^[0-9]+(\.[0-9]+)?$' THEN
        verified_at := to_timestamp(raw_time::double precision);
      ELSE
        verified_at := raw_time::timestamptz;
      END IF;
    EXCEPTION WHEN OTHERS THEN
      CONTINUE;
    END;
    IF verified_at BETWEEN clock_timestamp() - interval '5 minutes'
                       AND clock_timestamp() + interval '30 seconds' THEN
      RETURN true;
    END IF;
  END LOOP;
  RETURN false;
EXCEPTION WHEN OTHERS THEN
  RETURN false;
END;
$$;

CREATE OR REPLACE FUNCTION app_private.booking_iban_is_valid(p_market text, p_iban text)
RETURNS boolean
LANGUAGE plpgsql IMMUTABLE SECURITY DEFINER
SET search_path = pg_catalog AS $$
DECLARE
  iban text := upper(regexp_replace(coalesce(p_iban, ''), '\s', '', 'g'));
  rearranged text;
  remainder integer := 0;
  digit text;
  letter_value integer;
  i integer;
BEGIN
  IF p_market = 'IQ' THEN
    IF iban !~ '^IQ[0-9]{21}$' THEN RETURN false; END IF;
  ELSIF p_market = 'TR' THEN
    IF iban !~ '^TR[0-9]{24}$' THEN RETURN false; END IF;
  ELSE
    RETURN false;
  END IF;
  rearranged := substring(iban FROM 5) || substring(iban FROM 1 FOR 4);
  FOR i IN 1..length(rearranged) LOOP
    digit := substring(rearranged FROM i FOR 1);
    IF digit ~ '^[0-9]$' THEN
      remainder := (remainder * 10 + digit::integer) % 97;
    ELSE
      letter_value := ascii(digit) - ascii('A') + 10;
      remainder := (remainder * 10 + letter_value / 10) % 97;
      remainder := (remainder * 10 + letter_value % 10) % 97;
    END IF;
  END LOOP;
  RETURN remainder = 1;
END;
$$;

REVOKE ALL ON FUNCTION app_private.booking_has_recent_otp() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION app_private.booking_iban_is_valid(text, text) FROM PUBLIC, anon, authenticated, service_role;

-- Runtime values are data, not literals embedded in booking transitions.
CREATE TABLE public.booking_platform_settings (
  id smallint PRIMARY KEY DEFAULT 1 CHECK (id = 1),
  booking_hold_minutes integer NOT NULL CHECK (booking_hold_minutes BETWEEN 1 AND 60),
  booking_hold_near_start_minutes integer NOT NULL CHECK (booking_hold_near_start_minutes BETWEEN 1 AND 60),
  receipt_retry_window_minutes integer NOT NULL CHECK (receipt_retry_window_minutes BETWEEN 1 AND 120),
  updated_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  updated_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  CHECK (booking_hold_near_start_minutes <= booking_hold_minutes)
);
INSERT INTO public.booking_platform_settings
  (id, booking_hold_minutes, booking_hold_near_start_minutes, receipt_retry_window_minutes)
VALUES (1, 15, 5, 30)
ON CONFLICT (id) DO NOTHING;

-- Confirmed market/currency pairs are snapshotted and constrained to the venue.
CREATE UNIQUE INDEX IF NOT EXISTS venues_id_market_currency_uq
  ON public.venues (id, market_id, currency_code);

CREATE TABLE public.venue_payment_details (
  venue_id uuid PRIMARY KEY REFERENCES public.venues(id) ON DELETE RESTRICT,
  market_id text NOT NULL REFERENCES public.markets(id) ON UPDATE RESTRICT,
  currency_code text NOT NULL CHECK (currency_code IN ('IQD', 'TRY')),
  account_holder_name text NOT NULL CHECK (length(btrim(account_holder_name)) BETWEEN 1 AND 120),
  bank_name text NOT NULL CHECK (length(btrim(bank_name)) BETWEEN 1 AND 120),
  iban text NOT NULL,
  is_active boolean NOT NULL DEFAULT true,
  verified_otp_at timestamptz,
  updated_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  updated_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  CONSTRAINT venue_payment_details_market_currency_ck CHECK
    ((market_id = 'IQ' AND currency_code = 'IQD') OR (market_id = 'TR' AND currency_code = 'TRY')),
  CONSTRAINT venue_payment_details_iban_ck CHECK (app_private.booking_iban_is_valid(market_id, iban)),
  CONSTRAINT venue_payment_details_venue_market_currency_fk
    FOREIGN KEY (venue_id, market_id, currency_code)
    REFERENCES public.venues(id, market_id, currency_code) ON UPDATE RESTRICT ON DELETE RESTRICT
);

CREATE TABLE public.venue_slot_blocks (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  venue_id uuid NOT NULL REFERENCES public.venues(id) ON DELETE CASCADE,
  slot_start timestamptz NOT NULL,
  reason text NOT NULL CHECK (length(btrim(reason)) BETWEEN 1 AND 300),
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  UNIQUE (venue_id, slot_start),
  CHECK (date_trunc('hour', slot_start) = slot_start)
);

CREATE TABLE public.bookings (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  venue_id uuid NOT NULL REFERENCES public.venues(id) ON DELETE RESTRICT,
  market_id text NOT NULL REFERENCES public.markets(id) ON UPDATE RESTRICT,
  currency_code text NOT NULL CHECK (currency_code IN ('IQD', 'TRY')),
  customer_id uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  booking_kind text NOT NULL DEFAULT 'customer' CHECK (booking_kind IN ('customer', 'manual')),
  status text NOT NULL CHECK (status IN ('held', 'receipt_submitted', 'confirmed', 'rejected', 'expired', 'cancelled')),
  slot_start timestamptz NOT NULL,
  slot_end timestamptz NOT NULL,
  price_minor bigint NOT NULL CHECK (price_minor > 0),
  payment_option text CHECK (payment_option IN ('deposit_50', 'full')),
  amount_due_minor bigint NOT NULL CHECK (amount_due_minor > 0),
  payment_choice text GENERATED ALWAYS AS
    (CASE WHEN booking_kind = 'manual' THEN 'manual_offline'
          WHEN payment_option = 'deposit_50' THEN 'deposit_50'
          WHEN payment_option = 'full' THEN 'full_100' END) STORED,
  hold_expires_at timestamptz,
  customer_label text CHECK (customer_label IS NULL OR length(customer_label) <= 120),
  owner_note text CHECK (owner_note IS NULL OR length(owner_note) <= 1000),
  request_id uuid,
  confirmed_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  updated_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  UNIQUE (id, currency_code),
  UNIQUE (id, market_id, currency_code),
  UNIQUE (created_by, request_id),
  FOREIGN KEY (venue_id, market_id, currency_code)
    REFERENCES public.venues(id, market_id, currency_code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  CHECK (date_trunc('hour', slot_start) = slot_start),
  CHECK (slot_end = slot_start + interval '1 hour'),
  CHECK (
    (booking_kind = 'customer' AND customer_id IS NOT NULL AND payment_option IS NOT NULL)
    OR (booking_kind = 'manual' AND customer_id IS NULL AND payment_option IS NULL)
  ),
  CHECK ((status IN ('held', 'rejected') AND hold_expires_at IS NOT NULL)
         OR status NOT IN ('held', 'rejected'))
);
CREATE INDEX bookings_venue_slot_idx ON public.bookings (venue_id, slot_start DESC);
CREATE INDEX bookings_customer_slot_idx ON public.bookings (customer_id, slot_start DESC)
  WHERE customer_id IS NOT NULL;
CREATE UNIQUE INDEX bookings_one_active_customer_booking_uq
  ON public.bookings (customer_id)
  WHERE customer_id IS NOT NULL AND status IN ('held', 'receipt_submitted', 'rejected');

-- This primary key is the final concurrency guard, independent of RPC locking.
CREATE TABLE public.booking_slot_claims (
  venue_id uuid NOT NULL REFERENCES public.venues(id) ON DELETE RESTRICT,
  slot_start timestamptz NOT NULL,
  booking_id uuid NOT NULL UNIQUE REFERENCES public.bookings(id) ON DELETE CASCADE,
  claimed_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  PRIMARY KEY (venue_id, slot_start),
  CHECK (date_trunc('hour', slot_start) = slot_start)
);

CREATE TABLE public.booking_payments (
  booking_id uuid PRIMARY KEY REFERENCES public.bookings(id) ON DELETE RESTRICT,
  currency_code text NOT NULL CHECK (currency_code IN ('IQD', 'TRY')),
  payment_option text NOT NULL CHECK (payment_option IN ('deposit_50', 'full')),
  price_minor bigint NOT NULL CHECK (price_minor > 0),
  chosen_amount_minor bigint NOT NULL CHECK (chosen_amount_minor > 0),
  amount_to_send_minor bigint NOT NULL CHECK (amount_to_send_minor > 0),
  remaining_amount_minor bigint NOT NULL CHECK (remaining_amount_minor >= 0),
  verified_amount_minor bigint CHECK (verified_amount_minor IS NULL OR verified_amount_minor > 0),
  verified_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  verified_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  updated_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  FOREIGN KEY (booking_id, currency_code)
    REFERENCES public.bookings(id, currency_code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  CHECK (chosen_amount_minor = amount_to_send_minor),
  CHECK (chosen_amount_minor <= price_minor AND amount_to_send_minor <= price_minor),
  CHECK (verified_amount_minor IS NULL OR verified_amount_minor <= price_minor),
  CHECK ((verified_amount_minor IS NULL AND verified_by IS NULL AND verified_at IS NULL)
      OR (verified_amount_minor IS NOT NULL AND verified_by IS NOT NULL AND verified_at IS NOT NULL))
);

CREATE FUNCTION app_private.validate_booking_payment_snapshot()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public AS $$
DECLARE
  b public.bookings%ROWTYPE;
  expected_amount bigint;
BEGIN
  SELECT * INTO b FROM public.bookings WHERE id = NEW.booking_id;
  IF NOT FOUND OR b.booking_kind <> 'customer' OR b.currency_code <> NEW.currency_code
     OR b.payment_option <> NEW.payment_option OR b.price_minor <> NEW.price_minor THEN
    RAISE EXCEPTION 'booking_payment_snapshot_mismatch' USING ERRCODE = '23514';
  END IF;
  expected_amount := CASE WHEN b.payment_option = 'deposit_50'
    THEN b.price_minor / 2 + b.price_minor % 2 ELSE b.price_minor END;
  IF NEW.chosen_amount_minor <> expected_amount OR NEW.amount_to_send_minor <> expected_amount THEN
    RAISE EXCEPTION 'booking_payment_amount_mismatch' USING ERRCODE = '23514';
  END IF;
  IF NEW.verified_amount_minor IS NULL THEN
    IF NEW.remaining_amount_minor <> b.price_minor - expected_amount THEN
      RAISE EXCEPTION 'booking_payment_balance_mismatch' USING ERRCODE = '23514';
    END IF;
  ELSIF NEW.remaining_amount_minor <> b.price_minor - NEW.verified_amount_minor THEN
    RAISE EXCEPTION 'booking_payment_verified_balance_mismatch' USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$$;
CREATE TRIGGER booking_payment_snapshot_guard
  BEFORE INSERT OR UPDATE ON public.booking_payments
  FOR EACH ROW EXECUTE FUNCTION app_private.validate_booking_payment_snapshot();
REVOKE ALL ON FUNCTION app_private.validate_booking_payment_snapshot() FROM PUBLIC, anon, authenticated, service_role;

CREATE TABLE public.booking_destination_snapshots (
  booking_id uuid PRIMARY KEY REFERENCES public.bookings(id) ON DELETE RESTRICT,
  market_id text NOT NULL REFERENCES public.markets(id) ON UPDATE RESTRICT,
  currency_code text NOT NULL CHECK (currency_code IN ('IQD', 'TRY')),
  account_holder_name text NOT NULL,
  bank_name text NOT NULL,
  iban text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  FOREIGN KEY (booking_id, currency_code)
    REFERENCES public.bookings(id, currency_code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  FOREIGN KEY (booking_id, market_id, currency_code)
    REFERENCES public.bookings(id, market_id, currency_code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  CHECK ((market_id = 'IQ' AND currency_code = 'IQD') OR (market_id = 'TR' AND currency_code = 'TRY')),
  CHECK (app_private.booking_iban_is_valid(market_id, iban))
);

CREATE TABLE public.booking_receipts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  booking_id uuid NOT NULL REFERENCES public.bookings(id) ON DELETE RESTRICT,
  attempt_number smallint NOT NULL CHECK (attempt_number BETWEEN 1 AND 3),
  storage_path text NOT NULL UNIQUE,
  uploaded_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  uploaded_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  submitted_at timestamptz GENERATED ALWAYS AS (uploaded_at) STORED,
  review_status text NOT NULL DEFAULT 'pending' CHECK (review_status IN ('pending', 'accepted', 'rejected')),
  decision text GENERATED ALWAYS AS
    (CASE review_status WHEN 'accepted' THEN 'approved' ELSE review_status END) STORED,
  reviewer_id uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  reviewed_at timestamptz,
  reason text CHECK (reason IS NULL OR length(btrim(reason)) <= 300),
  retry_deadline timestamptz,
  UNIQUE (booking_id, attempt_number),
  CHECK ((review_status = 'pending' AND reviewer_id IS NULL AND reviewed_at IS NULL AND retry_deadline IS NULL)
      OR (review_status = 'accepted' AND reviewer_id IS NOT NULL AND reviewed_at IS NOT NULL AND retry_deadline IS NULL)
      OR (review_status = 'rejected' AND reviewer_id IS NOT NULL AND reviewed_at IS NOT NULL AND retry_deadline IS NOT NULL))
);
CREATE UNIQUE INDEX booking_receipts_one_pending_uq
  ON public.booking_receipts (booking_id) WHERE review_status = 'pending';
CREATE UNIQUE INDEX booking_receipts_one_accepted_uq
  ON public.booking_receipts (booking_id) WHERE review_status = 'accepted';

CREATE TABLE public.booking_payment_events (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  booking_id uuid NOT NULL REFERENCES public.bookings(id) ON DELETE RESTRICT,
  actor_user_id uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  event_type text NOT NULL CHECK (event_type IN
    ('hold_created', 'receipt_submitted', 'receipt_rejected', 'funds_verified', 'hold_expired', 'manual_booking_created')),
  amount_minor bigint CHECK (amount_minor IS NULL OR amount_minor >= 0),
  reason text NOT NULL CHECK (length(btrim(reason)) BETWEEN 1 AND 500),
  created_at timestamptz NOT NULL DEFAULT statement_timestamp()
);
CREATE INDEX booking_payment_events_booking_idx
  ON public.booking_payment_events (booking_id, created_at DESC);

CREATE TABLE public.notifications (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  recipient_user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  recipient_role text NOT NULL CHECK (recipient_role IN ('customer', 'venue_admin')),
  booking_id uuid NOT NULL REFERENCES public.bookings(id) ON DELETE CASCADE,
  event_type text NOT NULL CHECK (event_type IN ('receipt_submitted', 'receipt_accepted', 'receipt_rejected', 'booking_expired')),
  payload jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (octet_length(payload::text) <= 2000),
  dedupe_key text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  read_at timestamptz,
  UNIQUE (recipient_user_id, dedupe_key)
);
CREATE INDEX notifications_recipient_recent_idx
  ON public.notifications (recipient_user_id, created_at DESC);

-- Approved owner protection: three initial-hold expiries in 24 hours create a
-- temporary block. Rejected-receipt expiries are deliberately excluded.
CREATE TABLE public.booking_hold_expiry_events (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  customer_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  booking_id uuid NOT NULL UNIQUE REFERENCES public.bookings(id) ON DELETE RESTRICT,
  expired_at timestamptz NOT NULL DEFAULT statement_timestamp()
);
CREATE INDEX booking_hold_expiry_customer_recent_idx
  ON public.booking_hold_expiry_events (customer_id, expired_at DESC);
CREATE TABLE public.booking_hold_restriction_overrides (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  customer_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  valid_until timestamptz NOT NULL,
  set_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  reason text NOT NULL CHECK (length(btrim(reason)) BETWEEN 1 AND 500),
  created_at timestamptz NOT NULL DEFAULT statement_timestamp()
);
CREATE INDEX booking_hold_override_active_idx
  ON public.booking_hold_restriction_overrides (customer_id, valid_until DESC);

-- Compatibility read model for the existing owner bookings page. The source
-- remains venue_opening_hours; the view has invoker rights and its RLS.
CREATE VIEW public.venue_weekly_hours WITH (security_invoker = true) AS
SELECT (
         substr(md5(h.venue_id::text || ':' || h.weekday::text), 1, 8) || '-' ||
         substr(md5(h.venue_id::text || ':' || h.weekday::text), 9, 4) || '-' ||
         substr(md5(h.venue_id::text || ':' || h.weekday::text), 13, 4) || '-' ||
         substr(md5(h.venue_id::text || ':' || h.weekday::text), 17, 4) || '-' ||
         substr(md5(h.venue_id::text || ':' || h.weekday::text), 21, 12)
       )::uuid AS id,
       h.venue_id, h.weekday, h.opens_at,
       CASE WHEN h.is_24_hours THEN time '23:59:59' ELSE h.closes_at END AS closes_at
FROM public.venue_opening_hours AS h
WHERE NOT h.is_closed;

ALTER TABLE public.booking_platform_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.venue_payment_details ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.venue_slot_blocks ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.bookings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.booking_slot_claims ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.booking_payments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.booking_destination_snapshots ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.booking_receipts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.booking_payment_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.booking_hold_expiry_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.booking_hold_restriction_overrides ENABLE ROW LEVEL SECURITY;

CREATE POLICY booking_settings_super_admin_select ON public.booking_platform_settings
  FOR SELECT TO authenticated USING (app_private.is_super_admin());
CREATE POLICY venue_payment_details_owner_admin_select ON public.venue_payment_details
  FOR SELECT TO authenticated USING
    (app_private.is_super_admin() OR
     (app_private.is_active_owner_session() AND app_private.owns_venue(venue_id)));
CREATE POLICY venue_slot_blocks_owner_select ON public.venue_slot_blocks
  FOR SELECT TO authenticated USING
    (app_private.is_active_owner_session() AND app_private.owns_venue(venue_id));
CREATE POLICY bookings_participant_select ON public.bookings
  FOR SELECT TO authenticated USING
    (customer_id = app_private.current_actor_id() OR
     (app_private.is_active_owner_session() AND app_private.owns_venue(venue_id)));
CREATE POLICY booking_payments_participant_select ON public.booking_payments
  FOR SELECT TO authenticated USING
    (EXISTS (SELECT 1 FROM public.bookings b WHERE b.id = booking_id AND
      (b.customer_id = app_private.current_actor_id() OR
       (app_private.is_active_owner_session() AND app_private.owns_venue(b.venue_id)))));
CREATE POLICY booking_receipts_participant_select ON public.booking_receipts
  FOR SELECT TO authenticated USING
    (EXISTS (SELECT 1 FROM public.bookings b WHERE b.id = booking_id AND
      (b.customer_id = app_private.current_actor_id() OR
       (app_private.is_active_owner_session() AND app_private.owns_venue(b.venue_id)))));
CREATE POLICY booking_events_participant_select ON public.booking_payment_events
  FOR SELECT TO authenticated USING
    (EXISTS (SELECT 1 FROM public.bookings b WHERE b.id = booking_id AND
      (b.customer_id = app_private.current_actor_id() OR
       (app_private.is_active_owner_session() AND app_private.owns_venue(b.venue_id)))));
CREATE POLICY notifications_recipient_select ON public.notifications
  FOR SELECT TO authenticated USING
    (recipient_user_id = app_private.current_actor_id() AND
      (recipient_role = 'customer' OR
       (recipient_role = 'venue_admin' AND app_private.is_active_owner_session())));

REVOKE ALL ON public.booking_platform_settings, public.venue_payment_details,
  public.venue_slot_blocks, public.bookings, public.booking_slot_claims,
  public.booking_payments, public.booking_destination_snapshots,
  public.booking_receipts, public.booking_payment_events, public.notifications,
  public.booking_hold_expiry_events, public.booking_hold_restriction_overrides
  FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT ON public.booking_platform_settings, public.venue_payment_details,
  public.venue_slot_blocks, public.bookings, public.booking_payments,
  public.booking_receipts, public.booking_payment_events, public.notifications
  TO authenticated;
GRANT SELECT ON public.venue_weekly_hours TO authenticated;
GRANT SELECT ON public.venue_opening_hours TO authenticated;

-- Only the audited Super Admin RPC can change runtime settings.
CREATE FUNCTION public.update_booking_runtime_settings(
  p_booking_hold_minutes integer,
  p_booking_hold_near_start_minutes integer,
  p_receipt_retry_window_minutes integer,
  p_reason text
)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public, app_private AS $$
DECLARE
  old_row public.booking_platform_settings%ROWTYPE;
  actor uuid := app_private.current_actor_id();
BEGIN
  IF NOT app_private.is_super_admin() THEN
    RAISE EXCEPTION 'super_admin_required' USING ERRCODE = '42501';
  END IF;
  IF p_reason IS NULL OR length(btrim(p_reason)) NOT BETWEEN 1 AND 500
     OR p_booking_hold_minutes NOT BETWEEN 1 AND 60
     OR p_booking_hold_near_start_minutes NOT BETWEEN 1 AND p_booking_hold_minutes
     OR p_receipt_retry_window_minutes NOT BETWEEN 1 AND 120 THEN
    RAISE EXCEPTION 'invalid_booking_runtime_settings' USING ERRCODE = '22023';
  END IF;
  SELECT * INTO old_row FROM public.booking_platform_settings WHERE id = 1 FOR UPDATE;
  UPDATE public.booking_platform_settings
  SET booking_hold_minutes = p_booking_hold_minutes,
      booking_hold_near_start_minutes = p_booking_hold_near_start_minutes,
      receipt_retry_window_minutes = p_receipt_retry_window_minutes,
      updated_by = actor,
      updated_at = clock_timestamp()
  WHERE id = 1;
  INSERT INTO public.audit_events
    (actor_user_id, actor_role, action, entity_type, entity_id, operation_id,
     reason, before_state, after_state)
  VALUES
    (actor, 'super_admin', 'booking.settings.updated', 'booking_platform_settings', '1', gen_random_uuid(),
     btrim(p_reason),
     jsonb_build_object('booking_hold_minutes', old_row.booking_hold_minutes,
       'booking_hold_near_start_minutes', old_row.booking_hold_near_start_minutes,
       'receipt_retry_window_minutes', old_row.receipt_retry_window_minutes),
     jsonb_build_object('booking_hold_minutes', p_booking_hold_minutes,
       'booking_hold_near_start_minutes', p_booking_hold_near_start_minutes,
       'receipt_retry_window_minutes', p_receipt_retry_window_minutes));
END;
$$;

-- Owner bank details are private. IBAN is omitted from audit state and logs.
CREATE FUNCTION public.owner_set_venue_payment_details(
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
BEGIN
  IF actor IS NULL OR NOT (admin_actor OR
      (app_private.is_active_owner_session() AND app_private.owns_venue(p_venue_id))) THEN
    RAISE EXCEPTION 'venue_owner_or_super_admin_required' USING ERRCODE = '42501';
  END IF;
  IF NOT admin_actor AND NOT app_private.booking_has_recent_otp() THEN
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
     CASE WHEN admin_actor THEN NULL ELSE clock_timestamp() END, actor, clock_timestamp())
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

CREATE FUNCTION public.admin_override_booking_hold_restriction(p_customer_id uuid, p_reason text)
RETURNS timestamptz LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public, app_private AS $$
DECLARE
  actor uuid := app_private.current_actor_id();
  until_at timestamptz := clock_timestamp() + interval '24 hours';
BEGIN
  IF NOT app_private.is_super_admin() THEN
    RAISE EXCEPTION 'super_admin_required' USING ERRCODE = '42501';
  END IF;
  IF p_customer_id IS NULL OR p_reason IS NULL OR length(btrim(p_reason)) NOT BETWEEN 1 AND 500 THEN
    RAISE EXCEPTION 'customer_and_reason_required' USING ERRCODE = '22023';
  END IF;
  INSERT INTO public.booking_hold_restriction_overrides(customer_id, valid_until, set_by, reason)
  VALUES (p_customer_id, until_at, actor, btrim(p_reason));
  INSERT INTO public.audit_events
    (actor_user_id, actor_role, action, entity_type, entity_id, operation_id, reason, after_state)
  VALUES (actor, 'super_admin', 'booking.hold_restriction.overridden', 'customer', p_customer_id::text,
    gen_random_uuid(), btrim(p_reason), jsonb_build_object('valid_until', until_at));
  RETURN until_at;
END;
$$;

CREATE FUNCTION public.expire_stale_holds()
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public, app_private AS $$
DECLARE
  b public.bookings%ROWTYPE;
  expired_count integer := 0;
  now_at timestamptz;
BEGIN
  FOR b IN
    SELECT * FROM public.bookings
    WHERE status IN ('held', 'rejected') AND hold_expires_at <= clock_timestamp()
    ORDER BY hold_expires_at
    FOR UPDATE SKIP LOCKED
  LOOP
    now_at := clock_timestamp();
    UPDATE public.bookings SET status = 'expired', hold_expires_at = NULL, updated_at = now_at
      WHERE id = b.id AND status = b.status;
    IF NOT FOUND THEN CONTINUE; END IF;
    DELETE FROM public.booking_slot_claims WHERE booking_id = b.id;
    IF b.status = 'held' AND b.booking_kind = 'customer' AND b.customer_id IS NOT NULL THEN
      INSERT INTO public.booking_hold_expiry_events(customer_id, booking_id, expired_at)
      VALUES (b.customer_id, b.id, now_at) ON CONFLICT (booking_id) DO NOTHING;
    END IF;
    INSERT INTO public.booking_payment_events(booking_id, actor_user_id, event_type, reason)
      VALUES (b.id, NULL, 'hold_expired', 'Server expired the booking deadline');
    IF b.customer_id IS NOT NULL THEN
      INSERT INTO public.notifications(recipient_user_id, recipient_role, booking_id, event_type, payload, dedupe_key)
      VALUES (b.customer_id, 'customer', b.id, 'booking_expired', '{}'::jsonb, 'expired:' || b.id::text)
      ON CONFLICT (recipient_user_id, dedupe_key) DO NOTHING;
    END IF;
    INSERT INTO public.audit_events
      (actor_user_id, actor_role, action, entity_type, entity_id, operation_id, reason, before_state, after_state)
    VALUES (NULL, 'system', 'booking.expired', 'booking', b.id::text, gen_random_uuid(),
      'Server deadline elapsed', jsonb_build_object('status', b.status, 'hold_expires_at', b.hold_expires_at),
      jsonb_build_object('status', 'expired'));
    expired_count := expired_count + 1;
  END LOOP;
  RETURN expired_count;
END;
$$;

CREATE FUNCTION public.create_booking_hold(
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
  IF actor IS NULL OR NOT EXISTS (
      SELECT 1 FROM auth.users u WHERE u.id = actor AND u.phone_confirmed_at IS NOT NULL) THEN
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
  SELECT * INTO s FROM public.booking_platform_settings WHERE id = 1;
  hold_minutes := CASE WHEN p_slot_start > now_at + interval '60 minutes'
    THEN s.booking_hold_minutes ELSE s.booking_hold_near_start_minutes END;
  amount := CASE WHEN p_payment_option = 'deposit_50'
    THEN v.hourly_price_minor / 2 + v.hourly_price_minor % 2
    ELSE v.hourly_price_minor END;
  INSERT INTO public.bookings
    (venue_id, market_id, currency_code, customer_id, created_by, booking_kind, status,
     slot_start, slot_end, price_minor, payment_option, amount_due_minor, hold_expires_at)
  VALUES
    (v.id, v.market_id, v.currency_code, actor, actor, 'customer', 'held',
     p_slot_start, p_slot_start + interval '1 hour', v.hourly_price_minor,
     p_payment_option, amount, now_at + make_interval(mins => hold_minutes))
  RETURNING id INTO booking_id;
  INSERT INTO public.booking_slot_claims(venue_id, slot_start, booking_id)
    VALUES (v.id, p_slot_start, booking_id);
  INSERT INTO public.booking_payments
    (booking_id, currency_code, payment_option, price_minor, chosen_amount_minor,
     amount_to_send_minor, remaining_amount_minor)
  VALUES
    (booking_id, v.currency_code, p_payment_option, v.hourly_price_minor, amount,
     amount, v.hourly_price_minor - amount);
  INSERT INTO public.booking_destination_snapshots
    (booking_id, market_id, currency_code, account_holder_name, bank_name, iban)
  VALUES (booking_id, v.market_id, v.currency_code, destination.account_holder_name,
    destination.bank_name, destination.iban);
  INSERT INTO public.booking_payment_events(booking_id, actor_user_id, event_type, amount_minor, reason)
    VALUES (booking_id, actor, 'hold_created', amount, 'Customer created a booking hold');
  INSERT INTO public.audit_events
    (actor_user_id, actor_role, action, entity_type, entity_id, operation_id, reason, after_state)
  VALUES (actor, 'customer', 'booking.hold.created', 'booking', booking_id::text, gen_random_uuid(),
    'Customer created a booking hold', jsonb_build_object('venue_id', v.id, 'slot_start', p_slot_start,
      'status', 'held', 'currency_code', v.currency_code, 'price_minor', v.hourly_price_minor,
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

CREATE FUNCTION public.create_customer_booking_hold(p_venue uuid, p_slot timestamptz, p_payment_choice text)
RETURNS TABLE (booking_id uuid, expires_at timestamptz)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public AS $$
DECLARE
  chosen_option text;
  created_hold record;
BEGIN
  chosen_option := CASE p_payment_choice
    WHEN 'deposit_50' THEN 'deposit_50'
    WHEN 'full_100' THEN 'full'
    WHEN 'full' THEN 'full'
    ELSE NULL END;
  IF chosen_option IS NULL THEN RAISE EXCEPTION 'invalid_payment_choice' USING ERRCODE = '22023'; END IF;
  SELECT * INTO created_hold FROM public.create_booking_hold(p_venue, p_slot, chosen_option);
  booking_id := created_hold.booking_id;
  expires_at := created_hold.hold_expires_at;
  RETURN NEXT;
END;
$$;

CREATE FUNCTION public.get_payment_details(p_booking_id uuid)
RETURNS TABLE (account_holder_name text, bank_name text, iban text, market_id text, currency_code text)
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = pg_catalog, public, app_private AS $$
  SELECT d.account_holder_name, d.bank_name, d.iban, d.market_id, d.currency_code
  FROM public.booking_destination_snapshots d
  JOIN public.bookings b ON b.id = d.booking_id
  WHERE b.id = p_booking_id AND b.customer_id = app_private.current_actor_id()
    AND b.status NOT IN ('expired', 'cancelled')
    AND (b.status <> 'confirmed' OR b.slot_end > statement_timestamp())
    AND (b.status NOT IN ('held', 'rejected') OR b.hold_expires_at > statement_timestamp())
$$;

CREATE FUNCTION public.get_booking_state(p_booking_id uuid)
RETURNS TABLE (
  booking_id uuid, status text, venue_id uuid, venue_name text, slot_start timestamptz,
  slot_end timestamptz, market_id text, currency_code text, price_minor bigint,
  payment_option text, amount_to_send_minor bigint, remaining_amount_minor bigint,
  hold_expires_at timestamptz, retry_deadline timestamptz, latest_receipt_status text,
  latest_receipt_reason text
)
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = pg_catalog, public, app_private AS $$
  SELECT b.id, b.status, b.venue_id, v.display_name, b.slot_start, b.slot_end,
         b.market_id, b.currency_code, b.price_minor, b.payment_option,
         p.amount_to_send_minor, p.remaining_amount_minor, b.hold_expires_at,
         CASE WHEN b.status = 'rejected' THEN r.retry_deadline ELSE NULL END,
         r.review_status, r.reason
  FROM public.bookings b
  JOIN public.venues v ON v.id = b.venue_id
  LEFT JOIN public.booking_payments p ON p.booking_id = b.id
  LEFT JOIN LATERAL (
    SELECT br.review_status, br.reason, br.retry_deadline
    FROM public.booking_receipts br WHERE br.booking_id = b.id
    ORDER BY br.attempt_number DESC LIMIT 1
  ) r ON true
  WHERE b.id = p_booking_id AND
    (b.customer_id = app_private.current_actor_id() OR
     (app_private.is_active_owner_session() AND app_private.owns_venue(b.venue_id)))
$$;

CREATE FUNCTION public.submit_receipt(p_booking_id uuid, p_storage_path text)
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
     OR NOT EXISTS (SELECT 1 FROM auth.users u WHERE u.id = actor AND u.phone_confirmed_at IS NOT NULL) THEN
    RAISE EXCEPTION 'booking_not_accessible' USING ERRCODE = '42501';
  END IF;
  IF p_storage_path IS NULL OR p_storage_path !~
      ('^' || p_booking_id::text || '/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.(jpg|png|heic)$') THEN
    RAISE EXCEPTION 'invalid_receipt_storage_path' USING ERRCODE = '22023';
  END IF;
  IF EXISTS (SELECT 1 FROM public.booking_receipts r WHERE r.booking_id = p_booking_id AND r.storage_path = p_storage_path) THEN
    SELECT id INTO receipt_id FROM public.booking_receipts WHERE booking_id = p_booking_id AND storage_path = p_storage_path;
    RETURN receipt_id;
  END IF;
  SELECT * INTO last_receipt FROM public.booking_receipts
    WHERE booking_id = p_booking_id ORDER BY attempt_number DESC LIMIT 1;
  IF b.status = 'held' THEN
    IF b.hold_expires_at <= clock_timestamp() THEN RAISE EXCEPTION 'booking_deadline_elapsed' USING ERRCODE = '22023'; END IF;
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
      jsonb_build_object('venue_id', b.venue_id), 'receipt-submitted:' || p_booking_id::text || ':' || attempt::text
    FROM public.venue_memberships vm
    WHERE vm.venue_id = b.venue_id AND vm.role = 'venue_admin' AND vm.revoked_at IS NULL
      AND vm.active_from <= clock_timestamp()
      AND (vm.active_until IS NULL OR vm.active_until > clock_timestamp())
    ON CONFLICT (recipient_user_id, dedupe_key) DO NOTHING;
  INSERT INTO public.audit_events
    (actor_user_id, actor_role, action, entity_type, entity_id, operation_id, reason, before_state, after_state)
  VALUES (actor, 'customer', 'booking.receipt.submitted', 'booking', p_booking_id::text,
    gen_random_uuid(), 'Customer submitted a transfer receipt',
    jsonb_build_object('status', b.status), jsonb_build_object('status', 'receipt_submitted', 'attempt', attempt));
  RETURN receipt_id;
END;
$$;

CREATE FUNCTION public.owner_review_receipt(
  p_booking_id uuid, p_decision text, p_reason text DEFAULT NULL,
  p_verified_amount_minor bigint DEFAULT NULL
)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public, app_private AS $$
DECLARE
  actor uuid := app_private.current_actor_id();
  b public.bookings%ROWTYPE;
  r public.booking_receipts%ROWTYPE;
  payment public.booking_payments%ROWTYPE;
  settings_row public.booking_platform_settings%ROWTYPE;
  new_deadline timestamptz;
BEGIN
  SELECT * INTO b FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
  IF NOT FOUND OR actor IS NULL OR NOT app_private.is_active_owner_session()
     OR NOT app_private.owns_venue(b.venue_id) THEN
    RAISE EXCEPTION 'active_venue_owner_required' USING ERRCODE = '42501';
  END IF;
  SELECT * INTO r FROM public.booking_receipts WHERE booking_id = p_booking_id
    ORDER BY attempt_number DESC LIMIT 1 FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'receipt_required_before_review' USING ERRCODE = '22023'; END IF;
  IF p_decision = 'accept' AND b.status = 'confirmed' AND r.review_status = 'accepted'
     AND (p_verified_amount_minor IS NULL OR EXISTS (SELECT 1 FROM public.booking_payments p
       WHERE p.booking_id = p_booking_id AND p.verified_amount_minor = p_verified_amount_minor)) THEN
    RETURN;
  END IF;
  IF p_decision = 'reject' AND b.status = 'rejected' AND r.review_status = 'rejected'
     AND r.reason IS NOT DISTINCT FROM nullif(btrim(p_reason), '') THEN
    RETURN;
  END IF;
  IF b.status <> 'receipt_submitted' OR r.review_status <> 'pending'
     OR p_decision IS NULL OR p_decision NOT IN ('accept', 'reject')
     OR (p_reason IS NOT NULL AND length(btrim(p_reason)) > 300) THEN
    RAISE EXCEPTION 'receipt_not_actionable' USING ERRCODE = '22023';
  END IF;
  SELECT * INTO payment FROM public.booking_payments WHERE booking_id = p_booking_id FOR UPDATE;
  IF p_decision = 'accept' THEN
    IF p_verified_amount_minor IS NULL OR p_verified_amount_minor < payment.amount_to_send_minor
       OR p_verified_amount_minor > payment.price_minor THEN
      RAISE EXCEPTION 'verified_amount_outside_payable_range' USING ERRCODE = '22023';
    END IF;
    UPDATE public.booking_receipts SET review_status = 'accepted', reviewer_id = actor,
      reviewed_at = clock_timestamp(), reason = nullif(btrim(p_reason), ''), retry_deadline = NULL
      WHERE id = r.id;
    UPDATE public.booking_payments SET verified_amount_minor = p_verified_amount_minor,
      verified_by = actor, verified_at = clock_timestamp(),
      remaining_amount_minor = price_minor - p_verified_amount_minor,
      updated_at = clock_timestamp() WHERE booking_id = p_booking_id;
    UPDATE public.bookings SET status = 'confirmed', confirmed_at = clock_timestamp(),
      hold_expires_at = NULL, updated_at = clock_timestamp() WHERE id = p_booking_id;
    INSERT INTO public.booking_payment_events(booking_id, actor_user_id, event_type, amount_minor, reason)
      VALUES (p_booking_id, actor, 'funds_verified', p_verified_amount_minor,
        'Venue owner verified receipt and funds');
    INSERT INTO public.notifications(recipient_user_id, recipient_role, booking_id, event_type, payload, dedupe_key)
      VALUES (b.customer_id, 'customer', p_booking_id, 'receipt_accepted', '{}'::jsonb,
        'receipt-accepted:' || p_booking_id::text) ON CONFLICT (recipient_user_id, dedupe_key) DO NOTHING;
    INSERT INTO public.audit_events
      (actor_user_id, actor_role, action, entity_type, entity_id, operation_id, reason, before_state, after_state)
    VALUES (actor, 'venue_admin', 'booking.receipt.accepted', 'booking', p_booking_id::text,
      gen_random_uuid(), coalesce(nullif(btrim(p_reason), ''), 'Owner verified receipt and received funds'),
      jsonb_build_object('booking_status', b.status, 'receipt_status', r.review_status),
      jsonb_build_object('booking_status', 'confirmed', 'receipt_status', 'accepted',
        'verified_amount_minor', p_verified_amount_minor));
  ELSE
    SELECT * INTO settings_row FROM public.booking_platform_settings WHERE id = 1;
    new_deadline := clock_timestamp() + make_interval(mins => settings_row.receipt_retry_window_minutes);
    UPDATE public.booking_receipts SET review_status = 'rejected', reviewer_id = actor,
      reviewed_at = clock_timestamp(), reason = nullif(btrim(p_reason), ''), retry_deadline = new_deadline
      WHERE id = r.id;
    UPDATE public.bookings SET status = 'rejected', hold_expires_at = new_deadline,
      updated_at = clock_timestamp() WHERE id = p_booking_id;
    INSERT INTO public.booking_payment_events(booking_id, actor_user_id, event_type, reason)
      VALUES (p_booking_id, actor, 'receipt_rejected',
        coalesce(nullif(btrim(p_reason), ''), 'Owner could not verify the receipt'));
    INSERT INTO public.notifications(recipient_user_id, recipient_role, booking_id, event_type, payload, dedupe_key)
      VALUES (b.customer_id, 'customer', p_booking_id, 'receipt_rejected',
        jsonb_strip_nulls(jsonb_build_object('reason', nullif(btrim(p_reason), ''))),
        'receipt-rejected:' || p_booking_id::text || ':' || r.attempt_number::text)
      ON CONFLICT (recipient_user_id, dedupe_key) DO NOTHING;
    INSERT INTO public.audit_events
      (actor_user_id, actor_role, action, entity_type, entity_id, operation_id, reason, before_state, after_state)
    VALUES (actor, 'venue_admin', 'booking.receipt.rejected', 'booking', p_booking_id::text,
      gen_random_uuid(), coalesce(nullif(btrim(p_reason), ''), 'Owner rejected receipt'),
      jsonb_build_object('booking_status', b.status, 'receipt_status', r.review_status),
      jsonb_build_object('booking_status', 'rejected', 'receipt_status', 'rejected',
        'retry_deadline', new_deadline));
  END IF;
END;
$$;

-- Compatibility RPCs retain the existing owner/customer callers without app UI edits.
CREATE FUNCTION public.customer_submit_booking_receipt(p_booking uuid, p_storage_path text)
RETURNS uuid LANGUAGE sql SECURITY DEFINER
SET search_path = pg_catalog, public AS $$
  SELECT public.submit_receipt(p_booking, p_storage_path)
$$;

CREATE FUNCTION public.owner_decide_booking_receipt(
  p_receipt uuid, p_decision text, p_reason text, p_verified_amount_minor bigint DEFAULT NULL
)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public, app_private AS $$
DECLARE
  booking uuid;
  venue uuid;
BEGIN
  IF NOT app_private.is_active_owner_session() THEN
    RAISE EXCEPTION 'receipt_not_actionable' USING ERRCODE = '42501';
  END IF;
  SELECT r.booking_id, b.venue_id INTO booking, venue
    FROM public.booking_receipts r JOIN public.bookings b ON b.id = r.booking_id
    WHERE r.id = p_receipt;
  IF booking IS NULL OR NOT app_private.owns_venue(venue) THEN
    RAISE EXCEPTION 'receipt_not_actionable' USING ERRCODE = '42501';
  END IF;
  IF p_decision IS NULL OR p_decision NOT IN ('verify', 'reject') THEN
    RAISE EXCEPTION 'invalid_receipt_decision' USING ERRCODE = '22023';
  END IF;
  PERFORM public.owner_review_receipt(booking,
    CASE WHEN p_decision = 'verify' THEN 'accept' ELSE 'reject' END,
    p_reason, p_verified_amount_minor);
END;
$$;

CREATE FUNCTION public.owner_set_weekly_hours(p_venue uuid, p_weekday smallint, p_opens time, p_closes time)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public, app_private AS $$
DECLARE
  old_row public.venue_opening_hours%ROWTYPE;
  result_id uuid;
  actor uuid := app_private.current_actor_id();
BEGIN
  IF NOT app_private.is_active_owner_session() OR NOT app_private.owns_venue(p_venue)
     OR p_weekday IS NULL OR p_weekday NOT BETWEEN 0 AND 6
     OR p_opens IS NULL OR p_closes IS NULL OR p_opens >= p_closes
     OR extract(minute FROM p_opens) <> 0 OR extract(second FROM p_opens) <> 0
     OR extract(minute FROM p_closes) <> 0 OR extract(second FROM p_closes) <> 0 THEN
    RAISE EXCEPTION 'not_authorized_or_invalid_hours' USING ERRCODE = '42501';
  END IF;
  SELECT * INTO old_row FROM public.venue_opening_hours
    WHERE venue_id = p_venue AND weekday = p_weekday FOR UPDATE;
  INSERT INTO public.venue_opening_hours
    (venue_id, weekday, opens_at, closes_at, is_closed, is_24_hours, updated_by, updated_at)
  VALUES (p_venue, p_weekday, p_opens, p_closes, false, false, actor, clock_timestamp())
  ON CONFLICT (venue_id, weekday) DO UPDATE SET
    opens_at = EXCLUDED.opens_at, closes_at = EXCLUDED.closes_at,
    is_closed = false, is_24_hours = false, updated_by = EXCLUDED.updated_by,
    updated_at = EXCLUDED.updated_at;
  result_id := (
    substr(md5(p_venue::text || ':' || p_weekday::text), 1, 8) || '-' ||
    substr(md5(p_venue::text || ':' || p_weekday::text), 9, 4) || '-' ||
    substr(md5(p_venue::text || ':' || p_weekday::text), 13, 4) || '-' ||
    substr(md5(p_venue::text || ':' || p_weekday::text), 17, 4) || '-' ||
    substr(md5(p_venue::text || ':' || p_weekday::text), 21, 12)
  )::uuid;
  INSERT INTO public.audit_events
    (actor_user_id, actor_role, action, entity_type, entity_id, operation_id, reason, before_state, after_state)
  VALUES (actor, 'venue_admin', 'availability.hours.updated', 'venue_opening_hours', result_id::text,
    gen_random_uuid(), 'Owner updated weekly opening hours',
    CASE WHEN old_row.venue_id IS NULL THEN NULL ELSE
      jsonb_build_object('opens_at', old_row.opens_at, 'closes_at', old_row.closes_at,
        'is_closed', old_row.is_closed, 'is_24_hours', old_row.is_24_hours) END,
    jsonb_build_object('opens_at', p_opens, 'closes_at', p_closes,
      'is_closed', false, 'is_24_hours', false));
  RETURN result_id;
END;
$$;

CREATE FUNCTION public.owner_set_hourly_price(p_venue uuid, p_amount_minor bigint)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public, app_private AS $$
DECLARE
  actor uuid := app_private.current_actor_id();
  old_amount bigint;
BEGIN
  IF NOT app_private.is_active_owner_session() OR NOT app_private.owns_venue(p_venue)
     OR p_amount_minor IS NULL OR p_amount_minor <= 0 THEN
    RAISE EXCEPTION 'not_authorized_or_invalid_price' USING ERRCODE = '42501';
  END IF;
  SELECT hourly_price_minor INTO old_amount FROM public.venues WHERE id = p_venue FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'venue_not_found' USING ERRCODE = '22023'; END IF;
  UPDATE public.venues SET hourly_price_minor = p_amount_minor, updated_at = clock_timestamp()
    WHERE id = p_venue;
  INSERT INTO public.audit_events
    (actor_user_id, actor_role, action, entity_type, entity_id, operation_id, reason, before_state, after_state)
  VALUES (actor, 'venue_admin', 'venue.hourly_price.updated', 'venue', p_venue::text,
    gen_random_uuid(), 'Owner updated hourly venue price',
    jsonb_build_object('hourly_price_minor', old_amount),
    jsonb_build_object('hourly_price_minor', p_amount_minor));
END;
$$;

CREATE FUNCTION public.owner_block_slot(p_venue uuid, p_slot timestamptz, p_reason text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public, app_private AS $$
DECLARE block_id uuid;
BEGIN
  IF NOT app_private.is_active_owner_session() OR NOT app_private.owns_venue(p_venue)
     OR p_slot IS NULL OR p_slot <= clock_timestamp()
     OR date_trunc('hour', p_slot) <> p_slot
     OR p_reason IS NULL OR length(btrim(p_reason)) NOT BETWEEN 1 AND 300 THEN
    RAISE EXCEPTION 'not_authorized_or_invalid_slot_block' USING ERRCODE = '42501';
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(
    p_venue::text || ':' || to_char(p_slot AT TIME ZONE 'UTC', 'YYYY-MM-DD HH24:MI:SS'), 0));
  PERFORM public.expire_stale_holds();
  IF EXISTS (SELECT 1 FROM public.booking_slot_claims c
      WHERE c.venue_id = p_venue AND c.slot_start = p_slot) THEN
    RAISE EXCEPTION 'slot_already_reserved' USING ERRCODE = '23P01';
  END IF;
  INSERT INTO public.venue_slot_blocks(venue_id, slot_start, reason, created_by)
    VALUES (p_venue, p_slot, btrim(p_reason), app_private.current_actor_id())
    ON CONFLICT (venue_id, slot_start) DO UPDATE SET reason = EXCLUDED.reason
    RETURNING id INTO block_id;
  INSERT INTO public.audit_events
    (actor_user_id, actor_role, action, entity_type, entity_id, operation_id, reason, after_state)
  VALUES (app_private.current_actor_id(), 'venue_admin', 'availability.slot_blocked', 'venue_slot_block',
    block_id::text, gen_random_uuid(), btrim(p_reason),
    jsonb_build_object('venue_id', p_venue, 'slot_start', p_slot));
  RETURN block_id;
END;
$$;

CREATE FUNCTION public.owner_remove_availability(p_id uuid, p_kind text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public, app_private AS $$
DECLARE
  venue uuid;
  weekday_no smallint;
BEGIN
  IF NOT app_private.is_active_owner_session() OR p_kind IS NULL OR p_kind NOT IN ('block', 'hours') THEN
    RAISE EXCEPTION 'not_authorized_or_invalid_kind' USING ERRCODE = '42501';
  END IF;
  IF p_kind = 'block' THEN
    SELECT venue_id INTO venue FROM public.venue_slot_blocks WHERE id = p_id;
    IF NOT app_private.owns_venue(venue) THEN RAISE EXCEPTION 'not_authorized' USING ERRCODE = '42501'; END IF;
    DELETE FROM public.venue_slot_blocks WHERE id = p_id;
  ELSE
    SELECT venue_id, weekday INTO venue, weekday_no FROM public.venue_weekly_hours WHERE id = p_id;
    IF NOT app_private.owns_venue(venue) THEN RAISE EXCEPTION 'not_authorized' USING ERRCODE = '42501'; END IF;
    UPDATE public.venue_opening_hours SET is_closed = true, updated_by = app_private.current_actor_id(),
      updated_at = clock_timestamp() WHERE venue_id = venue AND weekday = weekday_no;
  END IF;
  INSERT INTO public.audit_events
    (actor_user_id, actor_role, action, entity_type, entity_id, operation_id, reason, after_state)
  VALUES (app_private.current_actor_id(), 'venue_admin', 'availability.removed', p_kind,
    p_id::text, gen_random_uuid(), 'Owner removed availability configuration',
    jsonb_build_object('venue_id', venue));
END;
$$;

CREATE FUNCTION public.owner_create_manual_booking(
  p_venue uuid, p_slot timestamptz, p_label text,
  p_note text DEFAULT NULL, p_request_id uuid DEFAULT NULL
)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public, app_private AS $$
DECLARE
  actor uuid := app_private.current_actor_id();
  v public.venues%ROWTYPE;
  m public.markets%ROWTYPE;
  existing_booking public.bookings%ROWTYPE;
  booking uuid;
  local_slot timestamp;
BEGIN
  IF NOT app_private.is_active_owner_session() OR NOT app_private.owns_venue(p_venue)
     OR p_slot IS NULL OR p_slot <= clock_timestamp() OR date_trunc('hour', p_slot) <> p_slot
     OR p_label IS NULL OR length(btrim(p_label)) NOT BETWEEN 1 AND 120 THEN
    RAISE EXCEPTION 'not_authorized_or_invalid_booking' USING ERRCODE = '42501';
  END IF;
  IF p_request_id IS NOT NULL THEN
    SELECT * INTO existing_booking FROM public.bookings
      WHERE created_by = actor AND request_id = p_request_id;
    IF FOUND THEN
      IF existing_booking.venue_id <> p_venue OR existing_booking.slot_start <> p_slot
         OR existing_booking.customer_label IS DISTINCT FROM btrim(p_label)
         OR existing_booking.owner_note IS DISTINCT FROM nullif(btrim(p_note), '') THEN
        RAISE EXCEPTION 'idempotency_conflict' USING ERRCODE = '22023';
      END IF;
      RETURN existing_booking.id;
    END IF;
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(
    p_venue::text || ':' || to_char(p_slot AT TIME ZONE 'UTC', 'YYYY-MM-DD HH24:MI:SS'), 0));
  PERFORM public.expire_stale_holds();
  SELECT * INTO v FROM public.venues WHERE id = p_venue FOR SHARE;
  SELECT * INTO m FROM public.markets WHERE id = v.market_id AND is_enabled;
  IF NOT FOUND OR v.publication_status <> 'published' OR v.hourly_price_minor IS NULL THEN
    RAISE EXCEPTION 'venue_unavailable' USING ERRCODE = '22023';
  END IF;
  local_slot := p_slot AT TIME ZONE m.timezone_name;
  IF NOT EXISTS (SELECT 1 FROM public.venue_opening_hours h WHERE h.venue_id = p_venue
      AND h.weekday = extract(dow FROM local_slot)::smallint AND NOT h.is_closed
      AND (h.is_24_hours OR (local_slot::time >= h.opens_at
        AND (local_slot + interval '1 hour')::time <= h.closes_at)))
     OR EXISTS (SELECT 1 FROM public.venue_slot_blocks bl WHERE bl.venue_id = p_venue AND bl.slot_start = p_slot)
     OR EXISTS (SELECT 1 FROM public.booking_slot_claims c WHERE c.venue_id = p_venue AND c.slot_start = p_slot) THEN
    RAISE EXCEPTION 'slot_unavailable' USING ERRCODE = '23P01';
  END IF;
  INSERT INTO public.bookings
    (venue_id, market_id, currency_code, customer_id, created_by, booking_kind, status,
     slot_start, slot_end, price_minor, payment_option, amount_due_minor,
     customer_label, owner_note, request_id, confirmed_at)
  VALUES (p_venue, v.market_id, v.currency_code, NULL, actor, 'manual', 'confirmed',
    p_slot, p_slot + interval '1 hour', v.hourly_price_minor, NULL, v.hourly_price_minor,
    btrim(p_label), nullif(btrim(p_note), ''), p_request_id, clock_timestamp())
  RETURNING id INTO booking;
  INSERT INTO public.booking_slot_claims(venue_id, slot_start, booking_id)
    VALUES (p_venue, p_slot, booking);
  INSERT INTO public.booking_payment_events(booking_id, actor_user_id, event_type, reason)
    VALUES (booking, actor, 'manual_booking_created', 'Owner recorded an offline booking');
  INSERT INTO public.audit_events
    (actor_user_id, actor_role, action, entity_type, entity_id, operation_id, reason, after_state)
  VALUES (actor, 'venue_admin', 'booking.manual.created', 'booking', booking::text, gen_random_uuid(),
    'Owner recorded an offline booking', jsonb_build_object('venue_id', p_venue,
      'slot_start', p_slot, 'currency_code', v.currency_code, 'booking_kind', 'manual'));
  RETURN booking;
END;
$$;

CREATE OR REPLACE FUNCTION public.browse_venue_slots(p_venue uuid, p_day date)
RETURNS TABLE (slot_start timestamptz, available boolean)
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = pg_catalog, public AS $$
  SELECT generated.slot_start,
    NOT EXISTS (SELECT 1 FROM public.venue_slot_blocks bl
      WHERE bl.venue_id = v.id AND bl.slot_start = generated.slot_start)
    AND NOT EXISTS (SELECT 1 FROM public.booking_slot_claims c
      JOIN public.bookings b ON b.id = c.booking_id
      WHERE c.venue_id = v.id AND c.slot_start = generated.slot_start
        AND (b.status NOT IN ('held', 'rejected') OR b.hold_expires_at > statement_timestamp())) AS available
  FROM public.venues v
  JOIN public.markets m ON m.id = v.market_id AND m.is_enabled
  JOIN public.cities city ON city.id = v.city_id AND city.market_id = v.market_id AND city.is_enabled
  JOIN public.venue_subscriptions sub ON sub.venue_id = v.id
    AND sub.term_start_at <= statement_timestamp() AND sub.grace_ends_at > statement_timestamp()
  JOIN public.venue_opening_hours h ON h.venue_id = v.id
    AND h.weekday = extract(dow FROM p_day)::smallint AND NOT h.is_closed
  CROSS JOIN LATERAL generate_series(
    CASE WHEN h.is_24_hours THEN (p_day::timestamp AT TIME ZONE m.timezone_name)
         ELSE ((p_day + h.opens_at) AT TIME ZONE m.timezone_name) END,
    CASE WHEN h.is_24_hours THEN (((p_day + 1)::timestamp AT TIME ZONE m.timezone_name) - interval '1 hour')
         ELSE (((p_day + h.closes_at) AT TIME ZONE m.timezone_name) - interval '1 hour') END,
    interval '1 hour'
  ) AS generated(slot_start)
  WHERE v.id = p_venue AND v.publication_status = 'published'
    AND p_day >= (statement_timestamp() AT TIME ZONE m.timezone_name)::date
    AND p_day <= (statement_timestamp() AT TIME ZONE m.timezone_name)::date + 14
    AND generated.slot_start >= statement_timestamp() + interval '30 minutes'
$$;

CREATE OR REPLACE FUNCTION public.customer_booking_readiness(p_venue uuid)
RETURNS TABLE (phone_verified boolean, subscription_eligible boolean,
  payment_destination_ready boolean, receipt_scanning_ready boolean, checkout_enabled boolean)
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = pg_catalog, public, app_private, auth AS $$
  SELECT EXISTS (SELECT 1 FROM auth.users u WHERE u.id = app_private.current_actor_id()
      AND u.phone_confirmed_at IS NOT NULL),
    EXISTS (SELECT 1 FROM public.venue_subscriptions s JOIN public.venues v ON v.id = s.venue_id
      JOIN public.markets m ON m.id = v.market_id JOIN public.cities c ON c.id = v.city_id AND c.market_id = v.market_id
      WHERE s.venue_id = p_venue AND s.term_start_at <= statement_timestamp()
        AND s.grace_ends_at > statement_timestamp() AND v.publication_status = 'published'
        AND m.is_enabled AND c.is_enabled),
    EXISTS (SELECT 1 FROM public.venue_payment_details d WHERE d.venue_id = p_venue AND d.is_active),
    false,
    false;
$$;

CREATE OR REPLACE FUNCTION public.expire_booking_holds()
RETURNS integer LANGUAGE sql SECURITY DEFINER
SET search_path = pg_catalog, public AS $$
  SELECT public.expire_stale_holds()
$$;

REVOKE ALL ON FUNCTION public.update_booking_runtime_settings(integer, integer, integer, text) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.owner_set_venue_payment_details(uuid, text, text, text, text) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.admin_override_booking_hold_restriction(uuid, text) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.expire_stale_holds() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.create_booking_hold(uuid, timestamptz, text) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.create_customer_booking_hold(uuid, timestamptz, text) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.get_payment_details(uuid) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.get_booking_state(uuid) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.submit_receipt(uuid, text) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.owner_review_receipt(uuid, text, text, bigint) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.customer_submit_booking_receipt(uuid, text) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.owner_decide_booking_receipt(uuid, text, text, bigint) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.owner_block_slot(uuid, timestamptz, text) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.owner_set_weekly_hours(uuid, smallint, time, time) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.owner_set_hourly_price(uuid, bigint) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.owner_remove_availability(uuid, text) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.owner_create_manual_booking(uuid, timestamptz, text, text, uuid) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.browse_venue_slots(uuid, date) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.customer_booking_readiness(uuid) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.expire_booking_holds() FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE ON FUNCTION public.update_booking_runtime_settings(integer, integer, integer, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.owner_set_venue_payment_details(uuid, text, text, text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_override_booking_hold_restriction(uuid, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.expire_stale_holds() TO service_role;
GRANT EXECUTE ON FUNCTION public.create_booking_hold(uuid, timestamptz, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_customer_booking_hold(uuid, timestamptz, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_payment_details(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_booking_state(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.submit_receipt(uuid, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.owner_review_receipt(uuid, text, text, bigint) TO authenticated;
GRANT EXECUTE ON FUNCTION public.customer_submit_booking_receipt(uuid, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.owner_decide_booking_receipt(uuid, text, text, bigint) TO authenticated;
GRANT EXECUTE ON FUNCTION public.owner_block_slot(uuid, timestamptz, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.owner_set_weekly_hours(uuid, smallint, time, time) TO authenticated;
GRANT EXECUTE ON FUNCTION public.owner_set_hourly_price(uuid, bigint) TO authenticated;
GRANT EXECUTE ON FUNCTION public.owner_remove_availability(uuid, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.owner_create_manual_booking(uuid, timestamptz, text, text, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.browse_venue_slots(uuid, date) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.customer_booking_readiness(uuid) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.expire_booking_holds() TO service_role;

-- Private receipt bucket. Bucket settings enforce MIME types and the 10 MiB limit;
-- object policies enforce booking ownership, exact path shape, and private reads.
DO $$
DECLARE bucket storage.buckets%ROWTYPE;
BEGIN
  SELECT * INTO bucket FROM storage.buckets WHERE id = 'booking-receipts';
  IF FOUND THEN
    IF bucket.public OR bucket.file_size_limit IS DISTINCT FROM 10485760
       OR bucket.allowed_mime_types IS DISTINCT FROM ARRAY['image/jpeg', 'image/png', 'image/heic']::text[] THEN
      RAISE EXCEPTION 'Existing booking-receipts bucket has unexpected privacy or upload limits';
    END IF;
  ELSE
    INSERT INTO storage.buckets(id, name, public, file_size_limit, allowed_mime_types)
      VALUES ('booking-receipts', 'booking-receipts', false, 10485760,
        ARRAY['image/jpeg', 'image/png', 'image/heic']::text[]);
  END IF;
END;
$$;

CREATE POLICY booking_receipts_storage_upload ON storage.objects
  FOR INSERT TO authenticated WITH CHECK (
    bucket_id = 'booking-receipts'
    AND name ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.(jpg|png|heic)$'
    AND owner_id = app_private.current_actor_id()::text
    AND EXISTS (SELECT 1 FROM public.bookings b
      WHERE name LIKE b.id::text || '/%' AND b.customer_id = app_private.current_actor_id()
        AND b.status IN ('held', 'rejected') AND b.hold_expires_at > clock_timestamp())
  );
CREATE POLICY booking_receipts_storage_read ON storage.objects
  FOR SELECT TO authenticated USING (
    bucket_id = 'booking-receipts'
    AND EXISTS (SELECT 1 FROM public.bookings b
      WHERE name LIKE b.id::text || '/%' AND
        (b.customer_id = app_private.current_actor_id() OR
         (app_private.is_active_owner_session() AND app_private.owns_venue(b.venue_id)
          AND EXISTS (SELECT 1 FROM public.booking_receipts r
            WHERE r.booking_id = b.id AND r.storage_path = name))))
  );

-- Realtime authorization is the bookings SELECT policy above.
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables
      WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'bookings') THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.bookings;
  END IF;
END;
$$;

-- Hosted pg_cron is required: silently omitting the worker would leave stale
-- slots claimed indefinitely. Refuse to replace a differently configured job.
DO $$
DECLARE existing_job record;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_cron') THEN
    CREATE EXTENSION pg_cron WITH SCHEMA pg_catalog;
  END IF;
  IF to_regclass('cron.job') IS NULL THEN
    RAISE EXCEPTION 'pg_cron is installed but cron.job is unavailable';
  END IF;
  GRANT USAGE ON SCHEMA cron TO postgres;
  GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA cron TO postgres;
  SELECT jobid, schedule, command INTO existing_job FROM cron.job
    WHERE jobname = 'saha-expire-stale-booking-holds';
  IF FOUND THEN
    IF existing_job.schedule <> '* * * * *'
       OR existing_job.command <> 'SELECT public.expire_stale_holds();' THEN
      RAISE EXCEPTION 'Existing SAHA booking expiry job differs; manual review required';
    END IF;
  ELSE
    PERFORM cron.schedule('saha-expire-stale-booking-holds', '* * * * *',
      'SELECT public.expire_stale_holds();');
  END IF;
END;
$$;

NOTIFY pgrst, 'reload schema';
