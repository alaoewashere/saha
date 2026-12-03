-- Forward-only owner dashboard and payment operations for Development.
-- No historical migration is changed and no account or payment destination is
-- seeded here. Saha subscription receiving details are read from Supabase Vault.

DO $preflight$
BEGIN
  IF to_regclass('public.booking_platform_settings') IS NULL
     OR to_regclass('public.venue_payment_details') IS NULL
     OR to_regclass('public.booking_destination_snapshots') IS NULL
     OR to_regclass('public.booking_receipts') IS NULL
     OR to_regclass('public.booking_payments') IS NULL
     OR to_regclass('public.booking_slot_claims') IS NULL
     OR to_regclass('public.venue_photos') IS NULL
     OR to_regclass('app_private.media_scan_evidence') IS NULL
     OR to_regclass('vault.decrypted_secrets') IS NULL
     OR NOT EXISTS (SELECT 1 FROM public.booking_platform_settings WHERE id=1)
     OR NOT EXISTS (SELECT 1 FROM storage.buckets WHERE id='booking-receipts') THEN
    RAISE EXCEPTION 'Required booking/media/Vault schema or baseline configuration is missing';
  END IF;
END;
$preflight$;

-- Correct the established market formats: Iraq is 23 characters and Türkiye
-- is 26. Keep mod-97 validation in the database; no wallet destination is
-- accepted by this launch schema.
CREATE OR REPLACE FUNCTION app_private.booking_iban_is_valid(p_market text,p_iban text)
RETURNS boolean LANGUAGE plpgsql IMMUTABLE SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE iban text:=upper(regexp_replace(coalesce(p_iban,''),'\s','','g'));
  rearranged text; remainder integer:=0; digit text; letter_value integer; i integer;
BEGIN
  IF p_market='IQ' THEN
    IF iban !~ '^IQ[0-9]{2}[A-Z]{4}[0-9]{15}$' THEN RETURN false; END IF;
  ELSIF p_market='TR' THEN
    IF iban !~ '^TR[0-9]{2}[0-9]{6}[A-Z0-9]{16}$' THEN RETURN false; END IF;
  ELSE RETURN false;
  END IF;
  rearranged:=substring(iban FROM 5)||substring(iban FROM 1 FOR 4);
  FOR i IN 1..length(rearranged) LOOP
    digit:=substring(rearranged FROM i FOR 1);
    IF digit ~ '^[0-9]$' THEN
      remainder:=(remainder*10+digit::integer)%97;
    ELSE
      letter_value:=ascii(digit)-ascii('A')+10;
      remainder:=(remainder*10+letter_value/10)%97;
      remainder:=(remainder*10+letter_value%10)%97;
    END IF;
  END LOOP;
  RETURN remainder=1;
END;
$function$;

-- One hold duration for every eligible booking. Keep the old column for
-- compatibility, but force it to equal the single runtime duration.
ALTER TABLE public.booking_platform_settings
  ADD COLUMN IF NOT EXISTS subscription_grace_days integer NOT NULL DEFAULT 3;
ALTER TABLE public.booking_platform_settings
  DROP CONSTRAINT IF EXISTS booking_platform_settings_check,
  DROP CONSTRAINT IF EXISTS booking_platform_settings_booking_hold_near_start_minutes_check;
UPDATE public.booking_platform_settings
SET booking_hold_minutes = 15,
    booking_hold_near_start_minutes = 15,
    receipt_retry_window_minutes = 30,
    subscription_grace_days = 3
WHERE id = 1;
ALTER TABLE public.booking_platform_settings
  ADD CONSTRAINT booking_platform_settings_near_start_matches_hold_ck
    CHECK (booking_hold_near_start_minutes = booking_hold_minutes),
  ADD CONSTRAINT booking_platform_settings_subscription_grace_days_ck
    CHECK (subscription_grace_days BETWEEN 1 AND 30);

-- Remove the near-start duration branch from the authoritative hold function.
-- It must have one duration and bind the customer to auth.uid() explicitly.
DO $single_hold_duration$
DECLARE definition text;
BEGIN
  SELECT pg_get_functiondef('public.create_booking_hold(uuid,timestamptz,text)'::regprocedure)
    INTO definition;
  IF definition IS NULL
     OR position('booking_hold_near_start_minutes' IN definition)=0
     OR position('booking_customer_phone_gate_passes(actor)' IN definition)=0 THEN
    RAISE EXCEPTION 'Expected create_booking_hold implementation was not found';
  END IF;
  definition:=replace(definition,
    $old$IF actor IS NULL OR NOT app_private.booking_customer_phone_gate_passes(actor) THEN$old$,
    $new$IF actor IS NULL OR auth.uid() IS DISTINCT FROM actor
     OR NOT app_private.booking_customer_phone_gate_passes(actor) THEN$new$);
  definition:=replace(definition,
    $old$hold_minutes := CASE WHEN p_slot_start > now_at + interval '60 minutes'
    THEN s.booking_hold_minutes ELSE s.booking_hold_near_start_minutes END;$old$,
    $new$hold_minutes := s.booking_hold_minutes;$new$);
  IF position('booking_hold_near_start_minutes' IN definition)>0
     OR position('auth.uid() IS DISTINCT FROM actor' IN definition)=0 THEN
    RAISE EXCEPTION 'create_booking_hold hardening replacement did not match';
  END IF;
  EXECUTE definition;
END;
$single_hold_duration$;

CREATE OR REPLACE FUNCTION public.create_customer_booking_hold(p_venue uuid,p_slot timestamptz,p_payment_choice text)
RETURNS TABLE(booking_id uuid,expires_at timestamptz)
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public AS $function$
DECLARE chosen_option text; created_hold record;
BEGIN
  IF auth.uid() IS NULL OR auth.uid() IS DISTINCT FROM app_private.current_actor_id() THEN
    RAISE EXCEPTION 'authenticated_customer_required' USING ERRCODE='42501';
  END IF;
  chosen_option:=CASE p_payment_choice WHEN 'deposit_50' THEN 'deposit_50'
    WHEN 'full_100' THEN 'full' WHEN 'full' THEN 'full' ELSE NULL END;
  IF chosen_option IS NULL THEN RAISE EXCEPTION 'invalid_payment_choice' USING ERRCODE='22023'; END IF;
  SELECT * INTO created_hold FROM public.create_booking_hold(p_venue,p_slot,chosen_option);
  booking_id:=created_hold.booking_id; expires_at:=created_hold.hold_expires_at; RETURN NEXT;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_payment_details(p_booking_id uuid)
RETURNS TABLE(account_holder_name text,bank_name text,iban text,market_id text,currency_code text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,public,app_private,auth AS $function$
  SELECT d.account_holder_name,d.bank_name,d.iban,d.market_id,d.currency_code
  FROM public.booking_destination_snapshots d JOIN public.bookings b ON b.id=d.booking_id
  WHERE auth.uid() IS NOT NULL AND auth.uid()=app_private.current_actor_id()
    AND b.id=p_booking_id AND b.customer_id=auth.uid()
    AND b.status NOT IN ('expired','cancelled')
    AND (b.status<>'confirmed' OR b.slot_end>statement_timestamp())
    AND (b.status NOT IN ('held','rejected') OR b.hold_expires_at>statement_timestamp())
$function$;

ALTER TABLE public.venue_payment_details
  ADD COLUMN IF NOT EXISTS destination_type text NOT NULL DEFAULT 'iban';
ALTER TABLE public.venue_payment_details
  ADD CONSTRAINT venue_payment_details_destination_type_ck
  CHECK (destination_type = 'iban');
ALTER TABLE public.booking_destination_snapshots
  ADD COLUMN IF NOT EXISTS destination_type text NOT NULL DEFAULT 'iban';
ALTER TABLE public.booking_destination_snapshots
  ADD CONSTRAINT booking_destination_snapshots_destination_type_ck
  CHECK (destination_type = 'iban');

-- Retain an explicit flag for an owner-observed transfer amount that differs
-- from the booking's payable amount. A mismatch never confirms a booking.
ALTER TABLE public.booking_payments
  ADD COLUMN IF NOT EXISTS amount_mismatch_flagged boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS mismatch_verified_amount_minor bigint,
  ADD COLUMN IF NOT EXISTS mismatch_flagged_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS mismatch_flagged_at timestamptz;
ALTER TABLE public.booking_payments
  ADD CONSTRAINT booking_payments_mismatch_snapshot_ck CHECK (
    (NOT amount_mismatch_flagged AND mismatch_verified_amount_minor IS NULL
      AND mismatch_flagged_by IS NULL AND mismatch_flagged_at IS NULL)
    OR (amount_mismatch_flagged AND mismatch_verified_amount_minor >= 0
      AND mismatch_flagged_by IS NOT NULL AND mismatch_flagged_at IS NOT NULL)
  );

-- Ensure private receipts accept only the requested file classes and 10 MiB.
UPDATE storage.buckets
SET public = false,
    file_size_limit = 10485760,
    allowed_mime_types = ARRAY['image/jpeg','image/png','application/pdf']::text[]
WHERE id = 'booking-receipts';
DROP POLICY IF EXISTS booking_receipts_storage_upload ON storage.objects;
CREATE POLICY booking_receipts_storage_upload ON storage.objects
  FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id = 'booking-receipts'
    AND name ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.(jpg|png|pdf)$'
    AND owner_id = app_private.current_actor_id()::text
    AND EXISTS (
      SELECT 1 FROM public.bookings b
      WHERE name LIKE b.id::text || '/%'
        AND b.customer_id = app_private.current_actor_id()
        AND b.status IN ('held','rejected')
        AND b.hold_expires_at > clock_timestamp()
    )
  );

-- Add private, scanned Saha subscription proofs. The actual receiving account
-- is intentionally absent from migrations and must be configured in Vault.
INSERT INTO storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
VALUES ('subscription-proofs','subscription-proofs',false,10485760,
  ARRAY['image/jpeg','image/png','application/pdf']::text[])
ON CONFLICT (id) DO UPDATE SET public=false,file_size_limit=10485760,
  allowed_mime_types=EXCLUDED.allowed_mime_types;

ALTER TABLE app_private.media_scan_evidence
  DROP CONSTRAINT IF EXISTS media_scan_evidence_bucket_id_check,
  DROP CONSTRAINT IF EXISTS media_scan_evidence_content_type_check,
  DROP CONSTRAINT IF EXISTS media_scan_evidence_check,
  ADD CONSTRAINT media_scan_evidence_bucket_id_check
    CHECK (bucket_id IN ('venue-onboarding','booking-receipts','subscription-proofs')),
  ADD CONSTRAINT media_scan_evidence_content_type_check
    CHECK (content_type IN ('image/jpeg','image/png','image/webp','image/heic','application/pdf')),
  ADD CONSTRAINT media_scan_evidence_bucket_type_ck CHECK (
    (bucket_id = 'venue-onboarding' AND content_type IN ('image/jpeg','image/png','image/webp'))
    OR (bucket_id = 'booking-receipts' AND content_type IN ('image/jpeg','image/png','application/pdf'))
    OR (bucket_id = 'subscription-proofs' AND content_type IN ('image/jpeg','image/png','application/pdf'))
  );

CREATE TABLE public.venue_subscription_payment_proofs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  venue_id uuid NOT NULL REFERENCES public.venues(id) ON DELETE RESTRICT,
  submitted_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  storage_path text NOT NULL UNIQUE,
  expected_amount_minor bigint NOT NULL CHECK (expected_amount_minor > 0),
  currency_code text NOT NULL CHECK (currency_code IN ('IQD','TRY')),
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending','accepted','rejected','amount_mismatch')),
  verified_amount_minor bigint CHECK (verified_amount_minor IS NULL OR verified_amount_minor >= 0),
  amount_mismatch_flagged boolean NOT NULL DEFAULT false,
  decision_reason text CHECK (decision_reason IS NULL OR length(btrim(decision_reason)) <= 500),
  reviewed_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  reviewed_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  CHECK ((status='pending' AND reviewed_by IS NULL AND reviewed_at IS NULL)
      OR (status<>'pending' AND reviewed_by IS NOT NULL AND reviewed_at IS NOT NULL)),
  CHECK ((status = 'amount_mismatch') = amount_mismatch_flagged)
);
CREATE INDEX venue_subscription_payment_proofs_owner_recent
  ON public.venue_subscription_payment_proofs(venue_id,created_at DESC);
ALTER TABLE public.venue_subscription_payment_proofs ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.venue_subscription_payment_proofs FROM PUBLIC,anon,authenticated,service_role;

CREATE TABLE public.venue_subscription_payments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  venue_id uuid NOT NULL REFERENCES public.venues(id) ON DELETE RESTRICT,
  proof_id uuid NOT NULL UNIQUE REFERENCES public.venue_subscription_payment_proofs(id) ON DELETE RESTRICT,
  amount_minor bigint NOT NULL CHECK (amount_minor > 0),
  currency_code text NOT NULL CHECK (currency_code IN ('IQD','TRY')),
  term_start_at timestamptz NOT NULL,
  term_end_at timestamptz NOT NULL,
  verified_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  verified_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  verification_reason text NOT NULL CHECK (length(btrim(verification_reason)) BETWEEN 1 AND 500),
  CHECK (term_end_at > term_start_at)
);
ALTER TABLE public.venue_subscription_payments ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.venue_subscription_payments FROM PUBLIC,anon,authenticated,service_role;

CREATE TABLE public.booking_change_requests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  booking_id uuid NOT NULL REFERENCES public.bookings(id) ON DELETE RESTRICT,
  requested_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  old_slot_start timestamptz NOT NULL,
  new_slot_start timestamptz NOT NULL,
  old_price_minor bigint NOT NULL CHECK (old_price_minor > 0),
  new_price_minor bigint NOT NULL CHECK (new_price_minor > 0),
  currency_code text NOT NULL CHECK (currency_code IN ('IQD','TRY')),
  price_difference_minor bigint NOT NULL,
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','approved','rejected')),
  requested_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  resolved_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  resolved_at timestamptz,
  resolution_reason text CHECK (resolution_reason IS NULL OR length(btrim(resolution_reason)) <= 500),
  CHECK (new_slot_start <> old_slot_start),
  CHECK (price_difference_minor = new_price_minor - old_price_minor),
  CHECK ((status = 'pending' AND resolved_by IS NULL AND resolved_at IS NULL)
      OR (status <> 'pending' AND resolved_by IS NOT NULL AND resolved_at IS NOT NULL))
);
CREATE UNIQUE INDEX booking_change_requests_one_pending
  ON public.booking_change_requests(booking_id) WHERE status='pending';
ALTER TABLE public.bookings ADD COLUMN IF NOT EXISTS successful_change_count smallint NOT NULL DEFAULT 0;
ALTER TABLE public.bookings ADD CONSTRAINT bookings_successful_change_count_ck
  CHECK (successful_change_count BETWEEN 0 AND 1);
ALTER TABLE public.booking_change_requests ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.booking_change_requests FROM PUBLIC,anon,authenticated,service_role;

ALTER TABLE public.notifications DROP CONSTRAINT IF EXISTS notifications_event_type_check;
ALTER TABLE public.notifications ADD CONSTRAINT notifications_event_type_check CHECK (
  event_type IN ('receipt_submitted','receipt_accepted','receipt_rejected','booking_expired',
    'booking_change_requested','booking_change_accepted','booking_change_rejected')
);

-- The media evidence writer is service-role-only. Add subscription proofs and
-- preserve bucket-specific MIME validation; actual byte signatures are checked
-- by the private scanner route before this RPC is called.
CREATE OR REPLACE FUNCTION public.record_media_scan_evidence(
  p_bucket_id text,p_object_path text,p_sha256 text,p_content_type text,
  p_byte_size bigint,p_scan_status text,p_scanner_engine text
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $function$
DECLARE object_row storage.objects%ROWTYPE; evidence_id uuid; actual_size bigint;
BEGIN
  IF (auth.jwt()->>'role') IS DISTINCT FROM 'service_role'
    OR p_bucket_id NOT IN ('venue-onboarding','booking-receipts','subscription-proofs')
    OR p_object_path IS NULL OR length(p_object_path) NOT BETWEEN 1 AND 1024
    OR p_sha256 !~ '^[0-9a-f]{64}$'
    OR p_content_type NOT IN ('image/jpeg','image/png','image/webp','image/heic','application/pdf')
    OR (p_bucket_id='venue-onboarding' AND p_content_type NOT IN ('image/jpeg','image/png','image/webp'))
    OR (p_bucket_id='booking-receipts' AND p_content_type NOT IN ('image/jpeg','image/png','application/pdf'))
    OR (p_bucket_id='subscription-proofs' AND p_content_type NOT IN ('image/jpeg','image/png','application/pdf'))
    OR p_byte_size NOT BETWEEN 12 AND 10485760
    OR p_scan_status NOT IN ('clean','infected')
    OR length(btrim(coalesce(p_scanner_engine,''))) NOT BETWEEN 1 AND 200 THEN
    RAISE EXCEPTION 'not_authorized_or_invalid_media_scan' USING ERRCODE='42501';
  END IF;
  SELECT * INTO object_row FROM storage.objects WHERE bucket_id=p_bucket_id AND name=p_object_path;
  IF NOT FOUND THEN RAISE EXCEPTION 'media_scan_object_missing' USING ERRCODE='55000'; END IF;
  actual_size := CASE WHEN coalesce(object_row.metadata->>'size','') ~ '^[0-9]+$'
    THEN (object_row.metadata->>'size')::bigint ELSE -1 END;
  IF coalesce(object_row.metadata->>'mimetype','') <> p_content_type OR actual_size <> p_byte_size THEN
    RAISE EXCEPTION 'media_scan_object_changed' USING ERRCODE='55000';
  END IF;
  INSERT INTO app_private.media_scan_evidence(bucket_id,object_path,storage_object_id,sha256,
    content_type,byte_size,scan_status,scanner_engine,scanned_at)
  VALUES(p_bucket_id,p_object_path,object_row.id,p_sha256,p_content_type,p_byte_size,
    p_scan_status,btrim(p_scanner_engine),clock_timestamp())
  ON CONFLICT(bucket_id,object_path,storage_object_id) DO UPDATE SET
    sha256=EXCLUDED.sha256,content_type=EXCLUDED.content_type,byte_size=EXCLUDED.byte_size,
    scan_status=EXCLUDED.scan_status,scanner_engine=EXCLUDED.scanner_engine,scanned_at=EXCLUDED.scanned_at
  RETURNING id INTO evidence_id;
  RETURN evidence_id;
END;
$function$;
REVOKE ALL ON FUNCTION public.record_media_scan_evidence(text,text,text,text,bigint,text,text)
  FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.record_media_scan_evidence(text,text,text,text,bigint,text,text)
  TO service_role;

-- Remove the configurable near-start hold argument. All new holds use the one
-- configured duration, currently fifteen minutes.
DROP FUNCTION IF EXISTS public.update_booking_runtime_settings(integer,integer,integer,text);
CREATE FUNCTION public.update_booking_runtime_settings(
  p_booking_hold_minutes integer,p_receipt_retry_window_minutes integer,p_reason text
) RETURNS void LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog,public,app_private AS $function$
DECLARE actor uuid:=auth.uid(); old_row public.booking_platform_settings%ROWTYPE;
BEGIN
  IF actor IS NULL OR actor IS DISTINCT FROM app_private.current_actor_id()
     OR NOT app_private.is_super_admin() THEN
    RAISE EXCEPTION 'super_admin_required' USING ERRCODE='42501';
  END IF;
  IF p_reason IS NULL OR length(btrim(p_reason)) NOT BETWEEN 1 AND 500
     OR p_booking_hold_minutes NOT BETWEEN 1 AND 60
     OR p_receipt_retry_window_minutes NOT BETWEEN 1 AND 120 THEN
    RAISE EXCEPTION 'invalid_booking_runtime_settings' USING ERRCODE='22023';
  END IF;
  SELECT * INTO old_row FROM public.booking_platform_settings WHERE id=1 FOR UPDATE;
  UPDATE public.booking_platform_settings SET
    booking_hold_minutes=p_booking_hold_minutes,
    booking_hold_near_start_minutes=p_booking_hold_minutes,
    receipt_retry_window_minutes=p_receipt_retry_window_minutes,
    updated_by=actor,updated_at=clock_timestamp() WHERE id=1;
  INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,
    operation_id,reason,before_state,after_state)
  VALUES(actor,'super_admin','booking.settings.updated','booking_platform_settings','1',gen_random_uuid(),
    btrim(p_reason),jsonb_build_object('booking_hold_minutes',old_row.booking_hold_minutes,
      'receipt_retry_window_minutes',old_row.receipt_retry_window_minutes),
    jsonb_build_object('booking_hold_minutes',p_booking_hold_minutes,
      'receipt_retry_window_minutes',p_receipt_retry_window_minutes));
END;
$function$;
REVOKE ALL ON FUNCTION public.update_booking_runtime_settings(integer,integer,text)
  FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.update_booking_runtime_settings(integer,integer,text)
  TO authenticated;

-- Keep the existing audited publication workflow, but use the runtime grace
-- period instead of embedding a number in its trial transition.
DO $replace_trial_grace$
DECLARE definition text; old_fragment text := 'INTERVAL ''3 days''';
BEGIN
  SELECT pg_get_functiondef('public.admin_publish_venue(uuid,text,text,text,boolean,boolean,boolean)'::regprocedure)
    INTO definition;
  IF definition IS NULL OR position(old_fragment IN definition)=0 THEN
    RAISE EXCEPTION 'Expected admin_publish_venue grace expression was not found';
  END IF;
  definition := replace(definition,old_fragment,
    '(SELECT pg_catalog.make_interval(days => s.subscription_grace_days) FROM public.booking_platform_settings s WHERE s.id=1)');
  EXECUTE definition;
END;
$replace_trial_grace$;

-- Receipt uploads must match both the private object metadata and a recent
-- server-side scan record. The scanner route checks PDF/JPEG/PNG signatures.
CREATE OR REPLACE FUNCTION public.submit_receipt(p_booking_id uuid,p_storage_path text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog,public,app_private,auth,storage AS $function$
DECLARE actor uuid:=app_private.current_actor_id(); b public.bookings%ROWTYPE;
  last_receipt public.booking_receipts%ROWTYPE; receipt_id uuid; attempt smallint; ext text;
BEGIN
  SELECT * INTO b FROM public.bookings WHERE id=p_booking_id FOR UPDATE;
  IF NOT FOUND OR b.customer_id IS DISTINCT FROM actor OR actor IS NULL
     OR auth.uid() IS DISTINCT FROM actor
     OR NOT app_private.booking_customer_phone_gate_passes(actor) THEN
    RAISE EXCEPTION 'booking_not_accessible' USING ERRCODE='42501';
  END IF;
  IF p_storage_path IS NULL OR p_storage_path !~
    ('^'||p_booking_id::text||'/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.(jpg|png|pdf)$') THEN
    RAISE EXCEPTION 'invalid_receipt_storage_path' USING ERRCODE='22023';
  END IF;
  SELECT * INTO last_receipt FROM public.booking_receipts WHERE booking_id=p_booking_id
    ORDER BY attempt_number DESC LIMIT 1;
  IF b.status='held' THEN
    IF b.hold_expires_at<=clock_timestamp() THEN RAISE EXCEPTION 'booking_deadline_elapsed' USING ERRCODE='22023'; END IF;
  ELSIF b.status='rejected' THEN
    IF last_receipt.retry_deadline IS NULL OR last_receipt.retry_deadline<=clock_timestamp()
       OR b.hold_expires_at<=clock_timestamp() THEN
      RAISE EXCEPTION 'receipt_retry_deadline_elapsed' USING ERRCODE='22023';
    END IF;
  ELSE
    RAISE EXCEPTION 'booking_not_accepting_receipts' USING ERRCODE='22023';
  END IF;
  IF EXISTS(SELECT 1 FROM public.booking_receipts r WHERE r.booking_id=p_booking_id AND r.storage_path=p_storage_path) THEN
    SELECT id INTO receipt_id FROM public.booking_receipts WHERE booking_id=p_booking_id AND storage_path=p_storage_path;
    RETURN receipt_id;
  END IF;
  attempt:=coalesce(last_receipt.attempt_number,0)+1;
  IF attempt>3 THEN RAISE EXCEPTION 'receipt_attempt_limit_reached' USING ERRCODE='55000'; END IF;
  ext:=lower(split_part(p_storage_path,'.',2));
  IF NOT EXISTS(SELECT 1 FROM storage.objects o
    WHERE o.bucket_id='booking-receipts' AND o.name=p_storage_path AND o.owner_id=actor::text
      AND (CASE WHEN coalesce(o.metadata->>'size','') ~ '^[0-9]+$'
        THEN (o.metadata->>'size')::bigint ELSE -1 END) BETWEEN 12 AND 10485760
      AND ((ext='jpg' AND o.metadata->>'mimetype'='image/jpeg')
        OR (ext='png' AND o.metadata->>'mimetype'='image/png')
        OR (ext='pdf' AND o.metadata->>'mimetype'='application/pdf'))
      AND EXISTS(SELECT 1 FROM app_private.media_scan_evidence e
        WHERE e.bucket_id='booking-receipts' AND e.object_path=o.name AND e.storage_object_id=o.id
          AND e.content_type=o.metadata->>'mimetype' AND e.byte_size=CASE WHEN coalesce(o.metadata->>'size','') ~ '^[0-9]+$'
            THEN (o.metadata->>'size')::bigint ELSE -1 END
          AND e.scan_status='clean' AND e.scanned_at>=clock_timestamp()-interval '1 hour')) THEN
    RAISE EXCEPTION 'receipt_file_missing_or_invalid' USING ERRCODE='22023';
  END IF;
  INSERT INTO public.booking_receipts(booking_id,attempt_number,storage_path,uploaded_by)
    VALUES(p_booking_id,attempt,p_storage_path,actor) RETURNING id INTO receipt_id;
  UPDATE public.bookings SET status='receipt_submitted',hold_expires_at=NULL,updated_at=clock_timestamp()
    WHERE id=p_booking_id;
  INSERT INTO public.booking_payment_events(booking_id,actor_user_id,event_type,amount_minor,reason)
    VALUES(p_booking_id,actor,'receipt_submitted',
      (SELECT amount_to_send_minor FROM public.booking_payments WHERE booking_id=p_booking_id),
      'Customer submitted a transfer receipt');
  INSERT INTO public.notifications(recipient_user_id,recipient_role,booking_id,event_type,payload,dedupe_key)
    SELECT vm.user_id,'venue_admin',p_booking_id,'receipt_submitted',jsonb_build_object('venue_id',b.venue_id),
      'receipt-submitted:'||p_booking_id::text||':'||attempt::text
    FROM public.venue_memberships vm WHERE vm.venue_id=b.venue_id AND vm.role='venue_admin'
      AND vm.revoked_at IS NULL AND vm.active_from<=clock_timestamp()
      AND (vm.active_until IS NULL OR vm.active_until>clock_timestamp())
    ON CONFLICT(recipient_user_id,dedupe_key) DO NOTHING;
  INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,
    reason,before_state,after_state)
  VALUES(actor,'customer','booking.receipt.submitted','booking',p_booking_id::text,gen_random_uuid(),
    'Customer submitted a transfer receipt',jsonb_build_object('status',b.status),
    jsonb_build_object('status','receipt_submitted','attempt',attempt));
  RETURN receipt_id;
END;
$function$;
REVOKE ALL ON FUNCTION public.submit_receipt(uuid,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.submit_receipt(uuid,text) TO authenticated;

-- A mismatch is auditable and leaves the receipt pending. It cannot turn into
-- a paid booking until the owner verifies the exact expected amount.
ALTER TABLE public.booking_payment_events DROP CONSTRAINT IF EXISTS booking_payment_events_event_type_check;
ALTER TABLE public.booking_payment_events ADD CONSTRAINT booking_payment_events_event_type_check
  CHECK(event_type IN ('hold_created','receipt_submitted','receipt_rejected','funds_verified',
    'hold_expired','manual_booking_created','amount_mismatch_flagged'));
DROP FUNCTION IF EXISTS public.owner_decide_booking_receipt(uuid,text,text,bigint);
DROP FUNCTION IF EXISTS public.owner_review_receipt(uuid,text,text,bigint);
CREATE FUNCTION public.owner_review_receipt(
  p_booking_id uuid,p_decision text,p_reason text DEFAULT NULL,p_verified_amount_minor bigint DEFAULT NULL
) RETURNS text LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog,public,app_private AS $function$
DECLARE actor uuid:=app_private.current_actor_id(); b public.bookings%ROWTYPE;
  r public.booking_receipts%ROWTYPE; payment public.booking_payments%ROWTYPE;
  settings_row public.booking_platform_settings%ROWTYPE; new_deadline timestamptz;
BEGIN
  SELECT * INTO b FROM public.bookings WHERE id=p_booking_id FOR UPDATE;
  IF NOT FOUND OR actor IS NULL OR auth.uid() IS DISTINCT FROM actor
     OR NOT app_private.is_active_owner_session()
     OR NOT app_private.owns_venue(b.venue_id) THEN
    RAISE EXCEPTION 'active_venue_owner_required' USING ERRCODE='42501';
  END IF;
  SELECT * INTO r FROM public.booking_receipts WHERE booking_id=p_booking_id
    ORDER BY attempt_number DESC LIMIT 1 FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'receipt_required_before_review' USING ERRCODE='22023'; END IF;
  IF b.status<>'receipt_submitted' OR r.review_status<>'pending'
     OR p_decision IS NULL OR p_decision NOT IN ('accept','reject')
     OR (p_reason IS NOT NULL AND length(btrim(p_reason))>300) THEN
    RAISE EXCEPTION 'receipt_not_actionable' USING ERRCODE='22023';
  END IF;
  SELECT * INTO payment FROM public.booking_payments WHERE booking_id=p_booking_id FOR UPDATE;
  IF p_decision='accept' THEN
    IF p_verified_amount_minor IS NULL OR p_verified_amount_minor<0 THEN
      RAISE EXCEPTION 'verified_amount_required' USING ERRCODE='22023';
    END IF;
    IF p_verified_amount_minor IS DISTINCT FROM payment.amount_to_send_minor THEN
      UPDATE public.booking_payments SET amount_mismatch_flagged=true,
        mismatch_verified_amount_minor=p_verified_amount_minor,mismatch_flagged_by=actor,
        mismatch_flagged_at=clock_timestamp(),updated_at=clock_timestamp()
      WHERE booking_id=p_booking_id;
      INSERT INTO public.booking_payment_events(booking_id,actor_user_id,event_type,amount_minor,reason)
        VALUES(p_booking_id,actor,'amount_mismatch_flagged',p_verified_amount_minor,
          'Owner-reported amount differs from the expected transfer amount');
      INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,
        reason,before_state,after_state)
      VALUES(actor,'venue_admin','booking.receipt.amount_mismatch','booking',p_booking_id::text,
        gen_random_uuid(),'Verified amount differed from expected amount',
        jsonb_build_object('booking_status',b.status,'expected_amount_minor',payment.amount_to_send_minor),
        jsonb_build_object('flagged_amount_minor',p_verified_amount_minor,'booking_confirmed',false));
      RETURN 'amount_mismatch_flagged';
    END IF;
    UPDATE public.booking_receipts SET review_status='accepted',reviewer_id=actor,
      reviewed_at=clock_timestamp(),reason=nullif(btrim(p_reason),''),retry_deadline=NULL WHERE id=r.id;
    UPDATE public.booking_payments SET verified_amount_minor=p_verified_amount_minor,verified_by=actor,
      verified_at=clock_timestamp(),remaining_amount_minor=price_minor-p_verified_amount_minor,
      amount_mismatch_flagged=false,mismatch_verified_amount_minor=NULL,mismatch_flagged_by=NULL,mismatch_flagged_at=NULL,
      updated_at=clock_timestamp() WHERE booking_id=p_booking_id;
    UPDATE public.bookings SET status='confirmed',confirmed_at=clock_timestamp(),hold_expires_at=NULL,
      updated_at=clock_timestamp() WHERE id=p_booking_id;
    INSERT INTO public.booking_payment_events(booking_id,actor_user_id,event_type,amount_minor,reason)
      VALUES(p_booking_id,actor,'funds_verified',p_verified_amount_minor,'Venue owner verified the exact expected amount');
    INSERT INTO public.notifications(recipient_user_id,recipient_role,booking_id,event_type,payload,dedupe_key)
      VALUES(b.customer_id,'customer',p_booking_id,'receipt_accepted','{}'::jsonb,
        'receipt-accepted:'||p_booking_id::text) ON CONFLICT(recipient_user_id,dedupe_key) DO NOTHING;
    INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,
      reason,before_state,after_state)
    VALUES(actor,'venue_admin','booking.receipt.accepted','booking',p_booking_id::text,gen_random_uuid(),
      coalesce(nullif(btrim(p_reason),''),'Owner verified receipt and received funds'),
      jsonb_build_object('booking_status',b.status,'receipt_status',r.review_status),
      jsonb_build_object('booking_status','confirmed','receipt_status','accepted',
        'verified_amount_minor',p_verified_amount_minor));
    RETURN 'confirmed';
  END IF;
  SELECT * INTO settings_row FROM public.booking_platform_settings WHERE id=1;
  new_deadline:=clock_timestamp()+make_interval(mins=>settings_row.receipt_retry_window_minutes);
  UPDATE public.booking_receipts SET review_status='rejected',reviewer_id=actor,reviewed_at=clock_timestamp(),
    reason=nullif(btrim(p_reason),''),retry_deadline=new_deadline WHERE id=r.id;
  UPDATE public.bookings SET status='rejected',hold_expires_at=new_deadline,updated_at=clock_timestamp()
    WHERE id=p_booking_id;
  INSERT INTO public.booking_payment_events(booking_id,actor_user_id,event_type,reason)
    VALUES(p_booking_id,actor,'receipt_rejected',coalesce(nullif(btrim(p_reason),''),'Owner could not verify the receipt'));
  INSERT INTO public.notifications(recipient_user_id,recipient_role,booking_id,event_type,payload,dedupe_key)
    VALUES(b.customer_id,'customer',p_booking_id,'receipt_rejected',
      jsonb_strip_nulls(jsonb_build_object('reason',nullif(btrim(p_reason),''))),
      'receipt-rejected:'||p_booking_id::text||':'||r.attempt_number::text)
    ON CONFLICT(recipient_user_id,dedupe_key) DO NOTHING;
  INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,
    reason,before_state,after_state)
  VALUES(actor,'venue_admin','booking.receipt.rejected','booking',p_booking_id::text,gen_random_uuid(),
    coalesce(nullif(btrim(p_reason),''),'Owner rejected receipt'),
    jsonb_build_object('booking_status',b.status,'receipt_status',r.review_status),
    jsonb_build_object('booking_status','rejected','receipt_status','rejected','retry_deadline',new_deadline));
  RETURN 'rejected';
END;
$function$;

CREATE FUNCTION public.owner_decide_booking_receipt(
  p_receipt uuid,p_decision text,p_reason text,p_verified_amount_minor bigint DEFAULT NULL
) RETURNS text LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog,public,app_private AS $function$
DECLARE booking uuid; venue uuid;
BEGIN
  IF auth.uid() IS NULL OR auth.uid() IS DISTINCT FROM app_private.current_actor_id()
     OR NOT app_private.is_active_owner_session() THEN RAISE EXCEPTION 'receipt_not_actionable' USING ERRCODE='42501'; END IF;
  SELECT r.booking_id,b.venue_id INTO booking,venue FROM public.booking_receipts r
    JOIN public.bookings b ON b.id=r.booking_id WHERE r.id=p_receipt;
  IF booking IS NULL OR NOT app_private.owns_venue(venue) THEN
    RAISE EXCEPTION 'receipt_not_actionable' USING ERRCODE='42501';
  END IF;
  IF p_decision IS NULL OR p_decision NOT IN ('verify','reject') THEN RAISE EXCEPTION 'invalid_receipt_decision' USING ERRCODE='22023'; END IF;
  RETURN public.owner_review_receipt(booking,CASE WHEN p_decision='verify' THEN 'accept' ELSE 'reject' END,
    p_reason,p_verified_amount_minor);
END;
$function$;
REVOKE ALL ON FUNCTION public.owner_review_receipt(uuid,text,text,bigint),
  public.owner_decide_booking_receipt(uuid,text,text,bigint) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.owner_review_receipt(uuid,text,text,bigint),
  public.owner_decide_booking_receipt(uuid,text,text,bigint) TO authenticated;

-- Public availability stays narrow and invoker-safe. The private view runs as
-- its owner and exposes only a venue's hour and its free/busy boolean.
CREATE OR REPLACE VIEW app_private.customer_booking_slots
WITH (security_barrier=true) AS
SELECT v.id AS venue_id, days.local_day::date AS local_day,
  generated.slot_start,
  NOT EXISTS(SELECT 1 FROM public.venue_slot_blocks bl
      WHERE bl.venue_id=v.id AND bl.slot_start=generated.slot_start)
    AND NOT EXISTS(SELECT 1 FROM public.booking_slot_claims c
      JOIN public.bookings b ON b.id=c.booking_id
      WHERE c.venue_id=v.id AND c.slot_start=generated.slot_start
        AND (b.status NOT IN ('held','rejected') OR b.hold_expires_at>statement_timestamp())) AS available
FROM public.venues v
JOIN public.markets m ON m.id=v.market_id AND m.is_enabled
JOIN public.cities city ON city.id=v.city_id AND city.market_id=v.market_id AND city.is_enabled
JOIN public.venue_subscriptions sub ON sub.venue_id=v.id
  AND sub.term_start_at<=statement_timestamp() AND sub.grace_ends_at>statement_timestamp()
CROSS JOIN LATERAL generate_series(
  (statement_timestamp() AT TIME ZONE m.timezone_name)::date::timestamp,
  ((statement_timestamp() AT TIME ZONE m.timezone_name)::date+14)::timestamp,
  interval '1 day') AS days(local_day)
JOIN public.venue_opening_hours h ON h.venue_id=v.id
  AND h.weekday=extract(dow FROM days.local_day)::smallint AND NOT h.is_closed
CROSS JOIN LATERAL generate_series(
  CASE WHEN h.is_24_hours THEN (days.local_day::date::timestamp AT TIME ZONE m.timezone_name)
       ELSE (((days.local_day::date)+h.opens_at) AT TIME ZONE m.timezone_name) END,
  CASE WHEN h.is_24_hours THEN ((((days.local_day::date+1)::timestamp AT TIME ZONE m.timezone_name)-interval '1 hour'))
       ELSE ((((days.local_day::date)+h.closes_at) AT TIME ZONE m.timezone_name)-interval '1 hour') END,
  interval '1 hour') AS generated(slot_start)
WHERE v.publication_status='published' AND generated.slot_start>=statement_timestamp()+interval '30 minutes';
GRANT USAGE ON SCHEMA app_private TO anon,authenticated;
GRANT SELECT ON app_private.customer_booking_slots TO anon,authenticated;
CREATE OR REPLACE FUNCTION public.browse_venue_slots(p_venue uuid,p_day date)
RETURNS TABLE(slot_start timestamptz,available boolean)
LANGUAGE sql STABLE SECURITY INVOKER SET search_path=pg_catalog,app_private AS $function$
  SELECT s.slot_start,s.available FROM app_private.customer_booking_slots s
  WHERE s.venue_id=p_venue AND s.local_day=p_day ORDER BY s.slot_start
$function$;
REVOKE ALL ON FUNCTION public.browse_venue_slots(uuid,date) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.browse_venue_slots(uuid,date) TO anon,authenticated;
CREATE OR REPLACE FUNCTION public.customer_booking_readiness(p_venue uuid)
RETURNS TABLE(phone_verified boolean,subscription_eligible boolean,
  payment_destination_ready boolean,receipt_scanning_ready boolean,checkout_enabled boolean)
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path=pg_catalog,public,app_private,auth AS $function$
  WITH identity AS (
    SELECT auth.uid() AS user_id,
      auth.uid() IS NOT NULL AND auth.uid()=app_private.current_actor_id() AS authenticated_actor
  ), readiness AS (
    SELECT EXISTS(SELECT 1 FROM auth.users u,identity i
        WHERE i.authenticated_actor AND u.id=i.user_id AND u.phone_confirmed_at IS NOT NULL) AS phone_ok,
      EXISTS(SELECT 1 FROM public.venue_subscriptions s JOIN public.venues v ON v.id=s.venue_id
        JOIN public.markets m ON m.id=v.market_id JOIN public.cities c ON c.id=v.city_id AND c.market_id=v.market_id
        WHERE s.venue_id=p_venue AND s.term_start_at<=statement_timestamp()
          AND s.grace_ends_at>statement_timestamp() AND v.publication_status='published'
          AND m.is_enabled AND c.is_enabled) AS subscription_ok,
      EXISTS(SELECT 1 FROM public.venue_payment_details d
        WHERE d.venue_id=p_venue AND d.is_active) AS destination_ok,
      (SELECT customer_phone_otp_required FROM public.booking_platform_settings WHERE id=1) AS phone_required
  )
  SELECT i.authenticated_actor AND r.phone_ok,
    i.authenticated_actor AND r.subscription_ok,
    i.authenticated_actor AND r.destination_ok,
    false,
    i.authenticated_actor AND (NOT coalesce(r.phone_required,true) OR r.phone_ok)
      AND r.subscription_ok AND r.destination_ok
  FROM readiness r CROSS JOIN identity i
$function$;
REVOKE ALL ON FUNCTION public.customer_booking_readiness(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.customer_booking_readiness(uuid) TO authenticated;

-- All payment-detail reads go through narrow, audited functions. Owners get a
-- masked current account; Super Admin receives full details with an audit row.
DROP POLICY IF EXISTS venue_payment_details_owner_admin_select ON public.venue_payment_details;
REVOKE SELECT ON public.venue_payment_details,public.booking_destination_snapshots
  FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION public.owner_get_venue_payment_details(p_venue uuid)
RETURNS TABLE(account_holder_name text,bank_name text,masked_iban text,market_id text,currency_code text)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog,public,app_private AS $function$
DECLARE actor uuid:=app_private.current_actor_id(); details public.venue_payment_details%ROWTYPE;
BEGIN
  IF actor IS NULL OR auth.uid() IS DISTINCT FROM actor OR NOT app_private.is_active_owner_session()
     OR NOT app_private.owns_venue(p_venue) THEN RAISE EXCEPTION 'active_venue_owner_required' USING ERRCODE='42501'; END IF;
  SELECT * INTO details FROM public.venue_payment_details d WHERE d.venue_id=p_venue AND d.is_active;
  IF NOT FOUND THEN RETURN; END IF;
  account_holder_name:=details.account_holder_name; bank_name:=details.bank_name;
  masked_iban:=left(details.iban,4)||' •••• •••• •••• '||right(details.iban,4);
  market_id:=details.market_id; currency_code:=details.currency_code; RETURN NEXT;
END;
$function$;
CREATE FUNCTION public.admin_get_venue_payment_details(p_venue uuid)
RETURNS TABLE(account_holder_name text,bank_name text,iban text,market_id text,currency_code text,
  destination_type text,updated_at timestamptz,updated_by uuid,verified_otp_at timestamptz,is_active boolean)
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,app_private AS $function$
DECLARE actor uuid:=app_private.current_actor_id(); details public.venue_payment_details%ROWTYPE;
BEGIN
  IF actor IS NULL OR auth.uid() IS DISTINCT FROM actor OR NOT app_private.is_super_admin()
     OR p_venue IS NULL THEN RAISE EXCEPTION 'super_admin_required' USING ERRCODE='42501'; END IF;
  SELECT * INTO details FROM public.venue_payment_details d WHERE d.venue_id=p_venue AND d.is_active;
  IF NOT FOUND THEN RETURN; END IF;
  INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,after_state)
    VALUES(actor,'super_admin','venue.payment_details.read','venue_payment_details',p_venue::text,gen_random_uuid(),
      'Super Admin viewed venue payment destination',jsonb_build_object('market_id',details.market_id,
        'currency_code',details.currency_code,'destination_type',details.destination_type));
  account_holder_name:=details.account_holder_name; bank_name:=details.bank_name; iban:=details.iban;
  market_id:=details.market_id; currency_code:=details.currency_code;
  destination_type:=details.destination_type; updated_at:=details.updated_at;
  updated_by:=details.updated_by; verified_otp_at:=details.verified_otp_at;
  is_active:=details.is_active; RETURN NEXT;
END;
$function$;
REVOKE ALL ON FUNCTION public.owner_get_venue_payment_details(uuid),
  public.admin_get_venue_payment_details(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.owner_get_venue_payment_details(uuid),
  public.admin_get_venue_payment_details(uuid) TO authenticated;

-- Owner-only customers, booking changes, and notification reads. Results omit
-- contact details and expose only names, counts, booking context, and statuses.
CREATE FUNCTION public.owner_list_customers()
RETURNS TABLE(customer_name text,game_count bigint)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,public,app_private,auth AS $function$
  SELECT coalesce(nullif(btrim(b.customer_label),''),
      nullif(btrim(u.raw_user_meta_data->>'full_name'),''),'Customer') AS customer_name,
    count(*)::bigint AS game_count
  FROM public.bookings b JOIN public.venues v ON v.id=b.venue_id
  LEFT JOIN auth.users u ON u.id=b.customer_id
  WHERE b.booking_kind='customer' AND b.customer_id IS NOT NULL AND b.status='confirmed'
    AND auth.uid() IS NOT NULL AND auth.uid()=app_private.current_actor_id()
    AND app_private.is_active_owner_session() AND app_private.owns_venue(v.id)
  GROUP BY 1 ORDER BY 1
$function$;
CREATE FUNCTION public.owner_list_notifications()
RETURNS TABLE(id uuid,event_type text,booking_id uuid,created_at timestamptz,read_at timestamptz)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,public,app_private AS $function$
  SELECT n.id,n.event_type,n.booking_id,n.created_at,n.read_at FROM public.notifications n
  WHERE n.recipient_user_id=app_private.current_actor_id() AND n.recipient_role='venue_admin'
    AND auth.uid() IS NOT NULL AND auth.uid()=app_private.current_actor_id()
    AND app_private.is_active_owner_session() ORDER BY n.created_at DESC LIMIT 100
$function$;
CREATE FUNCTION public.owner_list_payment_history(p_venue uuid DEFAULT NULL)
RETURNS TABLE(booking_id uuid,customer_name text,slot_start timestamptz,status text,
  currency_code text,expected_amount_minor bigint,verified_amount_minor bigint,
  amount_mismatch_flagged boolean,mismatch_verified_amount_minor bigint,
  latest_receipt_path text,destination_name text,destination_bank text,masked_iban text)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog,public,app_private,auth AS $function$
BEGIN
  IF app_private.current_actor_id() IS NULL OR auth.uid() IS DISTINCT FROM app_private.current_actor_id()
     OR NOT app_private.is_active_owner_session() THEN RAISE EXCEPTION 'active_venue_owner_required' USING ERRCODE='42501'; END IF;
  RETURN QUERY SELECT b.id,coalesce(nullif(btrim(b.customer_label),''),
      nullif(btrim(u.raw_user_meta_data->>'full_name'),''),'Customer'),b.slot_start,b.status,b.currency_code,
    p.amount_to_send_minor,p.verified_amount_minor,p.amount_mismatch_flagged,p.mismatch_verified_amount_minor,
    r.storage_path,d.account_holder_name,d.bank_name,
    CASE WHEN d.iban IS NULL THEN NULL ELSE left(d.iban,4)||' •••• •••• •••• '||right(d.iban,4) END
  FROM public.bookings b JOIN public.venues v ON v.id=b.venue_id
  LEFT JOIN auth.users u ON u.id=b.customer_id
  LEFT JOIN public.booking_payments p ON p.booking_id=b.id
  LEFT JOIN LATERAL (SELECT br.storage_path FROM public.booking_receipts br WHERE br.booking_id=b.id
    ORDER BY br.attempt_number DESC LIMIT 1) r ON true
  LEFT JOIN public.booking_destination_snapshots d ON d.booking_id=b.id
  WHERE (p_venue IS NULL OR v.id=p_venue) AND app_private.owns_venue(v.id)
  ORDER BY b.slot_start DESC;
END;
$function$;
REVOKE ALL ON FUNCTION public.owner_list_customers(),public.owner_list_notifications(),
  public.owner_list_payment_history(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.owner_list_customers(),public.owner_list_notifications(),
  public.owner_list_payment_history(uuid) TO authenticated;

CREATE FUNCTION public.owner_list_booking_change_requests()
RETURNS TABLE(request_id uuid,booking_id uuid,customer_name text,old_slot_start timestamptz,
  new_slot_start timestamptz,old_price_minor bigint,new_price_minor bigint,
  price_difference_minor bigint,currency_code text,status text,requested_at timestamptz)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,public,app_private,auth AS $function$
  SELECT r.id,b.id,coalesce(nullif(btrim(b.customer_label),''),
      nullif(btrim(u.raw_user_meta_data->>'full_name'),''),'Customer'),r.old_slot_start,r.new_slot_start,
    r.old_price_minor,r.new_price_minor,r.price_difference_minor,r.currency_code,r.status,r.requested_at
  FROM public.booking_change_requests r JOIN public.bookings b ON b.id=r.booking_id
  JOIN public.venues v ON v.id=b.venue_id LEFT JOIN auth.users u ON u.id=b.customer_id
  WHERE app_private.current_actor_id() IS NOT NULL AND auth.uid()=app_private.current_actor_id()
    AND app_private.is_active_owner_session() AND app_private.owns_venue(v.id) AND r.status='pending'
  ORDER BY r.requested_at
$function$;

CREATE FUNCTION public.customer_request_booking_change(p_booking_id uuid,p_new_slot_start timestamptz)
RETURNS TABLE(request_id uuid,old_price_minor bigint,new_price_minor bigint,
  price_difference_minor bigint,currency_code text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,app_private AS $function$
DECLARE actor uuid:=auth.uid(); b public.bookings%ROWTYPE; v public.venues%ROWTYPE;
  m public.markets%ROWTYPE; local_slot timestamp; new_price bigint; created_id uuid;
BEGIN
  IF actor IS NULL OR actor IS DISTINCT FROM app_private.current_actor_id() OR p_booking_id IS NULL
     OR p_new_slot_start IS NULL OR date_trunc('hour',p_new_slot_start)<>p_new_slot_start THEN
    RAISE EXCEPTION 'invalid_booking_change_request' USING ERRCODE='22023';
  END IF;
  SELECT * INTO b FROM public.bookings WHERE id=p_booking_id AND customer_id=actor FOR UPDATE;
  IF NOT FOUND OR b.status<>'confirmed' THEN RAISE EXCEPTION 'booking_not_changeable' USING ERRCODE='42501'; END IF;
  IF b.slot_start<clock_timestamp()+interval '3 hours' OR b.successful_change_count>=1 THEN
    RAISE EXCEPTION 'booking_change_window_closed' USING ERRCODE='55000';
  END IF;
  IF EXISTS(SELECT 1 FROM public.booking_change_requests r WHERE r.booking_id=b.id AND r.status='pending') THEN
    RAISE EXCEPTION 'booking_change_already_pending' USING ERRCODE='23505';
  END IF;
  SELECT * INTO v FROM public.venues WHERE id=b.venue_id;
  SELECT * INTO m FROM public.markets WHERE id=v.market_id AND is_enabled;
  IF p_new_slot_start<clock_timestamp()+interval '30 minutes'
     OR (p_new_slot_start AT TIME ZONE m.timezone_name)::date>(clock_timestamp() AT TIME ZONE m.timezone_name)::date+14 THEN
    RAISE EXCEPTION 'slot_outside_booking_window' USING ERRCODE='22023';
  END IF;
  local_slot:=p_new_slot_start AT TIME ZONE m.timezone_name;
  IF NOT EXISTS(SELECT 1 FROM public.venue_opening_hours h WHERE h.venue_id=v.id
      AND h.weekday=extract(dow FROM local_slot)::smallint AND NOT h.is_closed
      AND (h.is_24_hours OR (local_slot::time>=h.opens_at AND (local_slot+interval '1 hour')::time<=h.closes_at)))
     OR EXISTS(SELECT 1 FROM public.venue_slot_blocks bl WHERE bl.venue_id=v.id AND bl.slot_start=p_new_slot_start)
     OR EXISTS(SELECT 1 FROM public.booking_slot_claims c WHERE c.venue_id=v.id AND c.slot_start=p_new_slot_start) THEN
    RAISE EXCEPTION 'slot_unavailable' USING ERRCODE='23P01';
  END IF;
  new_price:=v.hourly_price_minor;
  INSERT INTO public.booking_change_requests(booking_id,requested_by,old_slot_start,new_slot_start,
    old_price_minor,new_price_minor,currency_code,price_difference_minor)
  VALUES(b.id,actor,b.slot_start,p_new_slot_start,b.price_minor,new_price,b.currency_code,new_price-b.price_minor)
  RETURNING id INTO created_id;
  INSERT INTO public.notifications(recipient_user_id,recipient_role,booking_id,event_type,payload,dedupe_key)
    SELECT vm.user_id,'venue_admin',b.id,'booking_change_requested',
      jsonb_build_object('request_id',created_id), 'booking-change-requested:'||created_id::text
    FROM public.venue_memberships vm WHERE vm.venue_id=b.venue_id AND vm.role='venue_admin'
      AND vm.revoked_at IS NULL AND vm.active_from<=clock_timestamp()
      AND (vm.active_until IS NULL OR vm.active_until>clock_timestamp())
    ON CONFLICT(recipient_user_id,dedupe_key) DO NOTHING;
  INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,after_state)
    VALUES(actor,'customer','booking.change.requested','booking_change_request',created_id::text,gen_random_uuid(),
      'Customer requested a booking time change',jsonb_build_object('booking_id',b.id,
        'old_slot_start',b.slot_start,'new_slot_start',p_new_slot_start,'price_difference_minor',new_price-b.price_minor));
  request_id:=created_id; old_price_minor:=b.price_minor; new_price_minor:=new_price;
  price_difference_minor:=new_price-b.price_minor; currency_code:=b.currency_code; RETURN NEXT;
END;
$function$;

CREATE FUNCTION public.owner_decide_booking_change(p_request_id uuid,p_approve boolean,p_reason text)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,app_private AS $function$
DECLARE actor uuid:=auth.uid(); r public.booking_change_requests%ROWTYPE; b public.bookings%ROWTYPE;
  v public.venues%ROWTYPE; m public.markets%ROWTYPE; local_slot timestamp;
BEGIN
  IF actor IS NULL OR actor IS DISTINCT FROM app_private.current_actor_id() OR NOT app_private.is_active_owner_session()
     OR p_request_id IS NULL OR p_approve IS NULL OR p_reason IS NULL OR length(btrim(p_reason)) NOT BETWEEN 1 AND 500 THEN
    RAISE EXCEPTION 'active_venue_owner_required' USING ERRCODE='42501';
  END IF;
  SELECT * INTO r FROM public.booking_change_requests WHERE id=p_request_id FOR UPDATE;
  SELECT * INTO b FROM public.bookings WHERE id=r.booking_id FOR UPDATE;
  IF NOT FOUND OR r.status<>'pending' OR NOT app_private.owns_venue(b.venue_id) THEN
    RAISE EXCEPTION 'booking_change_not_actionable' USING ERRCODE='42501';
  END IF;
  IF NOT p_approve THEN
    UPDATE public.booking_change_requests SET status='rejected',resolved_by=actor,resolved_at=clock_timestamp(),
      resolution_reason=btrim(p_reason) WHERE id=r.id;
    INSERT INTO public.notifications(recipient_user_id,recipient_role,booking_id,event_type,payload,dedupe_key)
      VALUES(b.customer_id,'customer',b.id,'booking_change_rejected',jsonb_build_object('request_id',r.id),
        'booking-change-rejected:'||r.id::text) ON CONFLICT(recipient_user_id,dedupe_key) DO NOTHING;
    INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,after_state)
      VALUES(actor,'venue_admin','booking.change.rejected','booking_change_request',r.id::text,gen_random_uuid(),
        btrim(p_reason),jsonb_build_object('booking_id',b.id));
    RETURN 'rejected';
  END IF;
  IF r.price_difference_minor<>0 THEN RAISE EXCEPTION 'change_price_policy_unresolved' USING ERRCODE='55000'; END IF;
  IF b.status<>'confirmed' OR b.slot_start<>r.old_slot_start OR b.successful_change_count<>0 THEN
    RAISE EXCEPTION 'booking_changed_since_request' USING ERRCODE='55000';
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(b.venue_id::text||':'||r.new_slot_start::text,0));
  SELECT * INTO v FROM public.venues WHERE id=b.venue_id;
  SELECT * INTO m FROM public.markets WHERE id=v.market_id AND is_enabled;
  local_slot:=r.new_slot_start AT TIME ZONE m.timezone_name;
  IF r.new_slot_start<clock_timestamp()+interval '30 minutes'
     OR local_slot::date>(clock_timestamp() AT TIME ZONE m.timezone_name)::date+14
     OR NOT EXISTS(SELECT 1 FROM public.venue_opening_hours h WHERE h.venue_id=b.venue_id
       AND h.weekday=extract(dow FROM local_slot)::smallint AND NOT h.is_closed
       AND (h.is_24_hours OR (local_slot::time>=h.opens_at
         AND (local_slot+interval '1 hour')::time<=h.closes_at))) THEN
    RAISE EXCEPTION 'slot_unavailable' USING ERRCODE='23P01';
  END IF;
  IF EXISTS(SELECT 1 FROM public.booking_slot_claims c WHERE c.venue_id=b.venue_id AND c.slot_start=r.new_slot_start)
     OR EXISTS(SELECT 1 FROM public.venue_slot_blocks bl WHERE bl.venue_id=b.venue_id AND bl.slot_start=r.new_slot_start) THEN
    RAISE EXCEPTION 'slot_unavailable' USING ERRCODE='23P01';
  END IF;
  UPDATE public.booking_slot_claims SET slot_start=r.new_slot_start WHERE booking_id=b.id AND venue_id=b.venue_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'booking_slot_claim_missing' USING ERRCODE='55000'; END IF;
  UPDATE public.bookings SET slot_start=r.new_slot_start,slot_end=r.new_slot_start+interval '1 hour',
    successful_change_count=1,updated_at=clock_timestamp() WHERE id=b.id;
  UPDATE public.booking_change_requests SET status='approved',resolved_by=actor,resolved_at=clock_timestamp(),
    resolution_reason=btrim(p_reason) WHERE id=r.id;
  INSERT INTO public.notifications(recipient_user_id,recipient_role,booking_id,event_type,payload,dedupe_key)
    VALUES(b.customer_id,'customer',b.id,'booking_change_accepted',jsonb_build_object('request_id',r.id),
      'booking-change-accepted:'||r.id::text) ON CONFLICT(recipient_user_id,dedupe_key) DO NOTHING;
  INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,before_state,after_state)
    VALUES(actor,'venue_admin','booking.change.approved','booking_change_request',r.id::text,gen_random_uuid(),
      btrim(p_reason),jsonb_build_object('slot_start',b.slot_start),jsonb_build_object('slot_start',r.new_slot_start));
  RETURN 'approved';
END;
$function$;
REVOKE ALL ON FUNCTION public.owner_list_booking_change_requests(),
  public.customer_request_booking_change(uuid,timestamptz),
  public.owner_decide_booking_change(uuid,boolean,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.owner_list_booking_change_requests(),
  public.customer_request_booking_change(uuid,timestamptz),
  public.owner_decide_booking_change(uuid,boolean,text) TO authenticated;

CREATE FUNCTION public.owner_link_venue_photo(p_venue uuid,p_storage_path text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,app_private,storage AS $function$
DECLARE actor uuid:=auth.uid(); object_row storage.objects%ROWTYPE; photo_id uuid; next_position integer;
BEGIN
  IF actor IS NULL OR actor IS DISTINCT FROM app_private.current_actor_id()
     OR NOT app_private.is_active_owner_session() OR NOT app_private.owns_venue(p_venue)
     OR p_storage_path IS NULL OR p_storage_path !~
       ('^'||actor::text||'/'||p_venue::text||'/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.(jpg|png|webp)$') THEN
    RAISE EXCEPTION 'not_authorized_or_invalid_venue_photo' USING ERRCODE='42501';
  END IF;
  SELECT * INTO object_row FROM storage.objects WHERE bucket_id='venue-onboarding' AND name=p_storage_path;
  IF NOT FOUND OR object_row.owner_id<>actor::text
     OR coalesce(object_row.metadata->>'mimetype','') NOT IN ('image/jpeg','image/png','image/webp')
     OR coalesce(object_row.metadata->>'size','') !~ '^[0-9]+$'
     OR (object_row.metadata->>'size')::bigint NOT BETWEEN 12 AND 10485760
     OR NOT EXISTS(SELECT 1 FROM app_private.media_scan_evidence e
       WHERE e.bucket_id='venue-onboarding' AND e.object_path=p_storage_path
         AND e.storage_object_id=object_row.id AND e.content_type=object_row.metadata->>'mimetype'
         AND e.byte_size=(object_row.metadata->>'size')::bigint AND e.scan_status='clean'
         AND e.scanned_at>=clock_timestamp()-interval '30 days') THEN
    RAISE EXCEPTION 'venue_photo_missing_or_unscanned' USING ERRCODE='55000';
  END IF;
  IF EXISTS(SELECT 1 FROM public.venue_photos WHERE venue_id=p_venue AND storage_path=p_storage_path) THEN
    SELECT id INTO photo_id FROM public.venue_photos WHERE venue_id=p_venue AND storage_path=p_storage_path;
    RETURN photo_id;
  END IF;
  SELECT coalesce(max(position)+1,0) INTO next_position FROM public.venue_photos WHERE venue_id=p_venue;
  IF next_position>=10 THEN RAISE EXCEPTION 'venue_photo_limit_reached' USING ERRCODE='22023'; END IF;
  INSERT INTO public.venue_photos(venue_id,storage_path,position,created_by)
    VALUES(p_venue,p_storage_path,next_position,actor) RETURNING id INTO photo_id;
  INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,after_state)
    VALUES(actor,'venue_admin','venue.photo.linked','venue_photo',photo_id::text,gen_random_uuid(),
      'Owner uploaded and linked a scanned field photo',jsonb_build_object('venue_id',p_venue,'position',next_position));
  RETURN photo_id;
END;
$function$;
REVOKE ALL ON FUNCTION public.owner_link_venue_photo(uuid,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.owner_link_venue_photo(uuid,text) TO authenticated;

-- Owner can obtain Saha's subscription destination only from a Vault secret
-- matching the field's market. Missing or invalid configuration returns no
-- account details and never fabricates a destination.
CREATE FUNCTION public.owner_get_saha_subscription_destination(p_venue uuid)
RETURNS TABLE(configured boolean,account_holder_name text,bank_name text,iban text,currency_code text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,app_private,vault AS $function$
DECLARE actor uuid:=auth.uid(); market text; destination jsonb; secret_name text;
BEGIN
  IF actor IS NULL OR actor IS DISTINCT FROM app_private.current_actor_id()
     OR NOT app_private.is_active_owner_session() OR NOT app_private.owns_venue(p_venue) THEN
    RAISE EXCEPTION 'active_venue_owner_required' USING ERRCODE='42501';
  END IF;
  SELECT v.market_id INTO market FROM public.venues v WHERE v.id=p_venue;
  IF market NOT IN ('IQ','TR') THEN RAISE EXCEPTION 'unsupported_market' USING ERRCODE='22023'; END IF;
  secret_name:='saha_subscription_destination_'||market;
  SELECT d.decrypted_secret::jsonb INTO destination FROM vault.decrypted_secrets d WHERE d.name=secret_name;
  configured:=false; account_holder_name:=NULL; bank_name:=NULL; iban:=NULL;
  currency_code:=CASE market WHEN 'IQ' THEN 'IQD' ELSE 'TRY' END;
  IF destination IS NOT NULL
     AND length(btrim(coalesce(destination->>'account_holder_name',''))) BETWEEN 1 AND 120
     AND length(btrim(coalesce(destination->>'bank_name',''))) BETWEEN 1 AND 120
     AND destination->>'currency_code'=currency_code
     AND app_private.booking_iban_is_valid(market,destination->>'iban') THEN
    configured:=true;
    account_holder_name:=btrim(destination->>'account_holder_name');
    bank_name:=btrim(destination->>'bank_name');
    iban:=upper(regexp_replace(btrim(destination->>'iban'),'\s','','g'));
    INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,after_state)
      VALUES(actor,'venue_admin','subscription.destination.read','subscription_destination',p_venue::text,
        gen_random_uuid(),'Owner viewed Saha subscription receiving details',
        jsonb_build_object('market_id',market,'currency_code',currency_code));
  END IF;
  RETURN NEXT;
END;
$function$;

CREATE FUNCTION public.owner_get_subscription_proof_state(p_venue uuid)
RETURNS TABLE(proof_id uuid,status text,expected_amount_minor bigint,currency_code text,
  decision_reason text,created_at timestamptz,amount_mismatch_flagged boolean)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog,public,app_private AS $function$
BEGIN
  IF auth.uid() IS NULL OR auth.uid() IS DISTINCT FROM app_private.current_actor_id()
     OR NOT app_private.is_active_owner_session() OR NOT app_private.owns_venue(p_venue) THEN
    RAISE EXCEPTION 'active_venue_owner_required' USING ERRCODE='42501';
  END IF;
  RETURN QUERY SELECT p.id,p.status,p.expected_amount_minor,p.currency_code,p.decision_reason,
    p.created_at,p.amount_mismatch_flagged FROM public.venue_subscription_payment_proofs p
    WHERE p.venue_id=p_venue ORDER BY p.created_at DESC LIMIT 20;
END;
$function$;

CREATE FUNCTION app_private.require_clean_subscription_proof_scan()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $function$
DECLARE object_row storage.objects%ROWTYPE;
BEGIN
  SELECT * INTO object_row FROM storage.objects WHERE bucket_id='subscription-proofs' AND name=NEW.storage_path;
  IF NOT FOUND OR NOT EXISTS(SELECT 1 FROM app_private.media_scan_evidence e
    WHERE e.bucket_id='subscription-proofs' AND e.object_path=NEW.storage_path
      AND e.storage_object_id=object_row.id AND e.content_type=object_row.metadata->>'mimetype'
      AND e.byte_size=CASE WHEN coalesce(object_row.metadata->>'size','') ~ '^[0-9]+$'
        THEN (object_row.metadata->>'size')::bigint ELSE -1 END AND e.scan_status='clean'
      AND e.scanned_at>=clock_timestamp()-interval '1 hour') THEN
    RAISE EXCEPTION 'subscription_proof_scan_required' USING ERRCODE='55000';
  END IF;
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION app_private.require_clean_subscription_proof_scan() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER venue_subscription_proof_scan_required BEFORE INSERT ON public.venue_subscription_payment_proofs
  FOR EACH ROW EXECUTE FUNCTION app_private.require_clean_subscription_proof_scan();

CREATE UNIQUE INDEX venue_subscription_payment_one_pending
  ON public.venue_subscription_payment_proofs(venue_id) WHERE status='pending';
CREATE POLICY subscription_proofs_owner_upload ON storage.objects FOR INSERT TO authenticated
  WITH CHECK(bucket_id='subscription-proofs'
    AND name ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.(jpg|png|pdf)$'
    AND owner_id=app_private.current_actor_id()::text
    AND EXISTS(SELECT 1 FROM public.venue_memberships vm
      WHERE vm.venue_id=(storage.foldername(name))[1]::uuid AND vm.user_id=app_private.current_actor_id()
        AND vm.role='venue_admin' AND vm.revoked_at IS NULL AND vm.active_from<=statement_timestamp()
        AND (vm.active_until IS NULL OR vm.active_until>statement_timestamp())));
DROP POLICY IF EXISTS subscription_proofs_owner_read ON storage.objects;
CREATE POLICY subscription_proofs_admin_read ON storage.objects FOR SELECT TO authenticated
  USING(bucket_id='subscription-proofs' AND auth.uid() IS NOT NULL
    AND auth.uid()=app_private.current_actor_id() AND app_private.is_super_admin());

CREATE FUNCTION public.owner_submit_subscription_payment_proof(
  p_venue uuid,p_storage_path text,p_amount_minor bigint
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,app_private,storage AS $function$
DECLARE actor uuid:=auth.uid(); v public.venues%ROWTYPE; s public.venue_subscriptions%ROWTYPE;
  object_row storage.objects%ROWTYPE; proof_id uuid; ext text;
BEGIN
  IF actor IS NULL OR actor IS DISTINCT FROM app_private.current_actor_id()
     OR NOT app_private.is_active_owner_session() OR NOT app_private.owns_venue(p_venue)
     OR p_amount_minor IS NULL OR p_amount_minor<=0 OR p_storage_path IS NULL THEN
    RAISE EXCEPTION 'not_authorized_or_invalid_subscription_proof' USING ERRCODE='42501';
  END IF;
  SELECT * INTO v FROM public.venues WHERE id=p_venue;
  SELECT * INTO s FROM public.venue_subscriptions WHERE venue_id=p_venue FOR SHARE;
  IF NOT FOUND OR s.trial_started_at IS NULL THEN RAISE EXCEPTION 'subscription_not_activated' USING ERRCODE='55000'; END IF;
  IF p_amount_minor<>s.monthly_price_minor THEN RAISE EXCEPTION 'subscription_amount_mismatch' USING ERRCODE='22023'; END IF;
  IF p_storage_path !~ ('^'||p_venue::text||'/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.(jpg|png|pdf)$') THEN
    RAISE EXCEPTION 'invalid_subscription_proof_path' USING ERRCODE='22023';
  END IF;
  ext:=lower(split_part(p_storage_path,'.',2));
  SELECT * INTO object_row FROM storage.objects WHERE bucket_id='subscription-proofs' AND name=p_storage_path;
  IF NOT FOUND OR object_row.owner_id<>actor::text
     OR (CASE WHEN coalesce(object_row.metadata->>'size','') ~ '^[0-9]+$'
       THEN (object_row.metadata->>'size')::bigint ELSE -1 END) NOT BETWEEN 12 AND 10485760
     OR NOT ((ext='jpg' AND object_row.metadata->>'mimetype'='image/jpeg')
       OR (ext='png' AND object_row.metadata->>'mimetype'='image/png')
       OR (ext='pdf' AND object_row.metadata->>'mimetype'='application/pdf'))
     OR NOT EXISTS(SELECT 1 FROM app_private.media_scan_evidence e WHERE e.bucket_id='subscription-proofs'
       AND e.object_path=p_storage_path AND e.storage_object_id=object_row.id
       AND e.content_type=object_row.metadata->>'mimetype' AND e.byte_size=CASE WHEN coalesce(object_row.metadata->>'size','') ~ '^[0-9]+$'
         THEN (object_row.metadata->>'size')::bigint ELSE -1 END
       AND e.scan_status='clean' AND e.scanned_at>=clock_timestamp()-interval '1 hour') THEN
    RAISE EXCEPTION 'subscription_proof_missing_or_unscanned' USING ERRCODE='55000';
  END IF;
  INSERT INTO public.venue_subscription_payment_proofs(venue_id,submitted_by,storage_path,expected_amount_minor,currency_code)
    VALUES(p_venue,actor,p_storage_path,s.monthly_price_minor,s.currency_code) RETURNING id INTO proof_id;
  INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,after_state)
    VALUES(actor,'venue_admin','subscription.payment_proof.submitted','subscription_payment_proof',proof_id::text,
      gen_random_uuid(),'Owner submitted subscription payment evidence',
      jsonb_build_object('venue_id',p_venue,'amount_minor',s.monthly_price_minor,'currency_code',s.currency_code));
  RETURN proof_id;
END;
$function$;

CREATE FUNCTION public.admin_list_subscription_payment_proofs()
RETURNS TABLE(proof_id uuid,venue_id uuid,venue_name text,submitted_by uuid,storage_path text,
  expected_amount_minor bigint,currency_code text,status text,created_at timestamptz)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog,public,app_private AS $function$
DECLARE actor uuid:=auth.uid();
BEGIN
  IF actor IS NULL OR actor IS DISTINCT FROM app_private.current_actor_id()
     OR NOT app_private.is_super_admin() THEN
    RAISE EXCEPTION 'super_admin_required' USING ERRCODE='42501';
  END IF;
  RETURN QUERY SELECT p.id,p.venue_id,v.display_name,p.submitted_by,p.storage_path,p.expected_amount_minor,
    p.currency_code,p.status,p.created_at FROM public.venue_subscription_payment_proofs p
    JOIN public.venues v ON v.id=p.venue_id ORDER BY p.created_at DESC;
END;
$function$;

CREATE FUNCTION public.admin_decide_subscription_payment(
  p_proof_id uuid,p_decision text,p_verified_amount_minor bigint,p_reason text
) RETURNS text LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,app_private AS $function$
DECLARE actor uuid:=auth.uid(); proof public.venue_subscription_payment_proofs%ROWTYPE;
  v public.venues%ROWTYPE; s public.venue_subscriptions%ROWTYPE;
  start_at timestamptz; end_at timestamptz; grace_at timestamptz; now_at timestamptz:=clock_timestamp();
  grace_days integer;
BEGIN
  IF actor IS NULL OR actor IS DISTINCT FROM app_private.current_actor_id() OR NOT app_private.is_super_admin()
     OR p_proof_id IS NULL OR p_decision IS NULL OR p_decision NOT IN ('approve','reject')
     OR p_reason IS NULL OR length(btrim(p_reason)) NOT BETWEEN 1 AND 500 THEN
    RAISE EXCEPTION 'super_admin_required_or_invalid_decision' USING ERRCODE='42501';
  END IF;
  SELECT * INTO proof FROM public.venue_subscription_payment_proofs WHERE id=p_proof_id FOR UPDATE;
  IF NOT FOUND OR proof.status<>'pending' THEN RAISE EXCEPTION 'subscription_proof_not_actionable' USING ERRCODE='55000'; END IF;
  SELECT * INTO v FROM public.venues WHERE id=proof.venue_id FOR SHARE;
  SELECT * INTO s FROM public.venue_subscriptions WHERE venue_id=proof.venue_id FOR UPDATE;
  IF NOT FOUND OR s.currency_code<>proof.currency_code THEN RAISE EXCEPTION 'subscription_state_invalid' USING ERRCODE='55000'; END IF;
  IF p_decision='reject' THEN
    UPDATE public.venue_subscription_payment_proofs SET status='rejected',decision_reason=btrim(p_reason),
      reviewed_by=actor,reviewed_at=now_at WHERE id=proof.id;
    INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,after_state)
      VALUES(actor,'super_admin','subscription.payment_proof.rejected','subscription_payment_proof',proof.id::text,
        gen_random_uuid(),btrim(p_reason),jsonb_build_object('venue_id',proof.venue_id));
    RETURN 'rejected';
  END IF;
  IF p_verified_amount_minor IS NULL OR p_verified_amount_minor<0 THEN
    RAISE EXCEPTION 'verified_amount_required' USING ERRCODE='22023';
  END IF;
  IF p_verified_amount_minor<>proof.expected_amount_minor THEN
    UPDATE public.venue_subscription_payment_proofs SET status='amount_mismatch',amount_mismatch_flagged=true,
      verified_amount_minor=p_verified_amount_minor,decision_reason=btrim(p_reason),reviewed_by=actor,reviewed_at=now_at
      WHERE id=proof.id;
    INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,before_state,after_state)
      VALUES(actor,'super_admin','subscription.payment.amount_mismatch','subscription_payment_proof',proof.id::text,
        gen_random_uuid(),btrim(p_reason),jsonb_build_object('expected_amount_minor',proof.expected_amount_minor),
        jsonb_build_object('verified_amount_minor',p_verified_amount_minor,'subscription_extended',false));
    RETURN 'amount_mismatch_flagged';
  END IF;
  IF s.trial_started_at IS NULL THEN RAISE EXCEPTION 'free_trial_not_started' USING ERRCODE='55000'; END IF;
  SELECT subscription_grace_days INTO grace_days FROM public.booking_platform_settings WHERE id=1;
  start_at:=CASE WHEN s.term_end_at IS NULL THEN now_at
    WHEN s.term_end_at>=now_at OR now_at<=s.term_end_at+interval '30 days' THEN s.term_end_at
    ELSE now_at END;
  end_at:=((start_at AT TIME ZONE v.timezone_name)+interval '1 month') AT TIME ZONE v.timezone_name;
  grace_at:=((end_at AT TIME ZONE v.timezone_name)+make_interval(days=>grace_days)) AT TIME ZONE v.timezone_name;
  UPDATE public.venue_subscriptions SET term_start_at=start_at,term_end_at=end_at,grace_ends_at=grace_at,
    state_version=state_version+1,updated_at=now_at WHERE venue_id=proof.venue_id;
  UPDATE public.venue_subscription_payment_proofs SET status='accepted',verified_amount_minor=p_verified_amount_minor,
    decision_reason=btrim(p_reason),reviewed_by=actor,reviewed_at=now_at WHERE id=proof.id;
  INSERT INTO public.venue_subscription_payments(venue_id,proof_id,amount_minor,currency_code,term_start_at,
    term_end_at,verified_by,verified_at,verification_reason)
    VALUES(proof.venue_id,proof.id,p_verified_amount_minor,proof.currency_code,start_at,end_at,actor,now_at,btrim(p_reason));
  INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,before_state,after_state)
    VALUES(actor,'super_admin','subscription.payment.verified','venue_subscription_payment',proof.id::text,
      gen_random_uuid(),btrim(p_reason),jsonb_build_object('term_end_at',s.term_end_at),
      jsonb_build_object('term_start_at',start_at,'term_end_at',end_at,'grace_ends_at',grace_at,
        'amount_minor',p_verified_amount_minor,'currency_code',proof.currency_code));
  RETURN 'accepted';
END;
$function$;

REVOKE ALL ON FUNCTION public.owner_get_venue_payment_details(uuid),
  public.admin_get_venue_payment_details(uuid),public.owner_get_saha_subscription_destination(uuid),
  public.owner_get_subscription_proof_state(uuid),public.owner_submit_subscription_payment_proof(uuid,text,bigint),
  public.admin_list_subscription_payment_proofs(),public.admin_decide_subscription_payment(uuid,text,bigint,text),
  public.owner_link_venue_photo(uuid,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.owner_get_venue_payment_details(uuid),
  public.owner_get_saha_subscription_destination(uuid),public.owner_get_subscription_proof_state(uuid),
  public.owner_submit_subscription_payment_proof(uuid,text,bigint),public.owner_link_venue_photo(uuid,text)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_get_venue_payment_details(uuid),
  public.admin_list_subscription_payment_proofs(),public.admin_decide_subscription_payment(uuid,text,bigint,text)
  TO authenticated;

-- Definer routines are never anonymous. Authenticated RPCs remain only where
-- their function bodies enforce auth.uid(), role, active session, and ownership.
DO $revoke_anonymous_definers$
DECLARE fn record;
BEGIN
  FOR fn IN SELECT p.oid::regprocedure AS signature FROM pg_proc p
    WHERE p.prosecdef AND has_function_privilege('anon',p.oid,'EXECUTE')
  LOOP EXECUTE format('REVOKE EXECUTE ON FUNCTION %s FROM PUBLIC,anon',fn.signature); END LOOP;
END;
$revoke_anonymous_definers$;

NOTIFY pgrst,'reload schema';
