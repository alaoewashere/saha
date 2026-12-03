-- Restore the live-hold payment choice RPC and accept privately scanned PDF
-- booking receipts. This is forward-only; earlier migrations remain immutable.

DO $$
DECLARE
  bucket storage.buckets%ROWTYPE;
BEGIN
  IF to_regclass('public.bookings') IS NULL
     OR to_regclass('public.booking_payments') IS NULL
     OR to_regclass('public.booking_receipts') IS NULL
     OR to_regclass('app_private.media_scan_evidence') IS NULL
     OR to_regclass('storage.objects') IS NULL THEN
    RAISE EXCEPTION 'SAHA booking and receipt scanning foundations are required';
  END IF;

  SELECT * INTO bucket FROM storage.buckets
  WHERE id = 'booking-receipts' FOR UPDATE;
  IF NOT FOUND OR bucket.public OR bucket.file_size_limit IS DISTINCT FROM 10485760 THEN
    RAISE EXCEPTION 'booking-receipts must remain a private 10 MiB bucket';
  END IF;

  IF bucket.allowed_mime_types IS DISTINCT FROM
      ARRAY['image/jpeg', 'image/png', 'image/heic']::text[]
     AND bucket.allowed_mime_types IS DISTINCT FROM
      ARRAY['image/jpeg', 'image/png', 'image/heic', 'application/pdf']::text[] THEN
    RAISE EXCEPTION 'booking-receipts has unexpected allowed MIME types';
  END IF;

  UPDATE storage.buckets
  SET allowed_mime_types = ARRAY['image/jpeg', 'image/png', 'image/heic', 'application/pdf']::text[]
  WHERE id = 'booking-receipts'
    AND allowed_mime_types IS DISTINCT FROM
      ARRAY['image/jpeg', 'image/png', 'image/heic', 'application/pdf']::text[];
END;
$$;

ALTER TABLE app_private.media_scan_evidence
  DROP CONSTRAINT IF EXISTS media_scan_evidence_content_type_check,
  DROP CONSTRAINT IF EXISTS media_scan_evidence_check;
ALTER TABLE app_private.media_scan_evidence
  ADD CONSTRAINT media_scan_evidence_content_type_check
    CHECK (content_type IN ('image/jpeg', 'image/png', 'image/webp', 'image/heic', 'application/pdf')),
  ADD CONSTRAINT media_scan_evidence_check
    CHECK (
      (bucket_id = 'venue-onboarding' AND content_type IN ('image/jpeg', 'image/png', 'image/webp'))
      OR
      (bucket_id = 'booking-receipts' AND content_type IN ('image/jpeg', 'image/png', 'image/heic', 'application/pdf'))
    );

CREATE OR REPLACE FUNCTION public.record_media_scan_evidence(
  p_bucket_id text,
  p_object_path text,
  p_sha256 text,
  p_content_type text,
  p_byte_size bigint,
  p_scan_status text,
  p_scanner_engine text
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  object_row storage.objects%ROWTYPE;
  evidence_id uuid;
  actual_size bigint;
BEGIN
  IF (auth.jwt() ->> 'role') IS DISTINCT FROM 'service_role'
     OR p_bucket_id NOT IN ('venue-onboarding', 'booking-receipts')
     OR p_object_path IS NULL OR length(p_object_path) NOT BETWEEN 1 AND 1024
     OR p_sha256 !~ '^[0-9a-f]{64}$'
     OR p_content_type NOT IN ('image/jpeg', 'image/png', 'image/webp', 'image/heic', 'application/pdf')
     OR p_byte_size NOT BETWEEN 12 AND 10485760
     OR p_scan_status NOT IN ('clean', 'infected')
     OR length(btrim(coalesce(p_scanner_engine, ''))) NOT BETWEEN 1 AND 200 THEN
    RAISE EXCEPTION 'not_authorized_or_invalid_media_scan' USING ERRCODE = '42501';
  END IF;

  IF p_bucket_id = 'venue-onboarding' AND p_content_type NOT IN ('image/jpeg', 'image/png', 'image/webp') THEN
    RAISE EXCEPTION 'not_authorized_or_invalid_media_scan' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO object_row
  FROM storage.objects
  WHERE bucket_id = p_bucket_id AND name = p_object_path;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'media_scan_object_missing' USING ERRCODE = '55000';
  END IF;

  actual_size := CASE
    WHEN coalesce(object_row.metadata->>'size', '') ~ '^[0-9]+$'
      THEN (object_row.metadata->>'size')::bigint
    ELSE -1
  END;
  IF coalesce(object_row.metadata->>'mimetype', '') <> p_content_type
     OR actual_size <> p_byte_size THEN
    RAISE EXCEPTION 'media_scan_object_changed' USING ERRCODE = '55000';
  END IF;

  INSERT INTO app_private.media_scan_evidence (
    bucket_id, object_path, storage_object_id, sha256,
    content_type, byte_size, scan_status, scanner_engine, scanned_at
  ) VALUES (
    p_bucket_id, p_object_path, object_row.id, p_sha256,
    p_content_type, p_byte_size, p_scan_status, btrim(p_scanner_engine), clock_timestamp()
  )
  ON CONFLICT (bucket_id, object_path, storage_object_id) DO UPDATE
    SET sha256 = EXCLUDED.sha256,
        content_type = EXCLUDED.content_type,
        byte_size = EXCLUDED.byte_size,
        scan_status = EXCLUDED.scan_status,
        scanner_engine = EXCLUDED.scanner_engine,
        scanned_at = EXCLUDED.scanned_at
  RETURNING id INTO evidence_id;

  RETURN evidence_id;
END;
$$;
REVOKE ALL ON FUNCTION public.record_media_scan_evidence(text, text, text, text, bigint, text, text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.record_media_scan_evidence(text, text, text, text, bigint, text, text)
  TO service_role;

DROP POLICY IF EXISTS booking_receipts_storage_upload ON storage.objects;
CREATE POLICY booking_receipts_storage_upload ON storage.objects
  FOR INSERT TO authenticated WITH CHECK (
    bucket_id = 'booking-receipts'
    AND name ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.(jpg|png|heic|pdf)$'
    AND owner_id = app_private.current_actor_id()::text
    AND EXISTS (
      SELECT 1 FROM public.bookings b
      WHERE name LIKE b.id::text || '/%'
        AND b.customer_id = app_private.current_actor_id()
        AND b.status IN ('held', 'rejected')
        AND b.hold_expires_at > clock_timestamp()
    )
  );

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
      ('^' || p_booking_id::text || '/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.(jpg|png|heic|pdf)$') THEN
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
        AND (o.metadata->>'mimetype') IN ('image/jpeg', 'image/png', 'image/heic', 'application/pdf')
        AND coalesce((o.metadata->>'size')::bigint, 10485761) <= 10485760
        AND ((ext = 'jpg' AND (o.metadata->>'mimetype') = 'image/jpeg')
          OR (ext = 'png' AND (o.metadata->>'mimetype') = 'image/png')
          OR (ext = 'heic' AND (o.metadata->>'mimetype') = 'image/heic')
          OR (ext = 'pdf' AND (o.metadata->>'mimetype') = 'application/pdf'))) THEN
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

NOTIFY pgrst, 'reload schema';
