# Backend security evidence — Development migration

## Scope and state

Target: Development project `saha-publishing-dev` (`aqoqjretewnlmigaeqnf`). Production was not queried or modified. Supabase recorded this migration at hosted version `20261130000139_owner_backend_security_operations`; the Development ledger now has 30 entries. Evidence below separates local replay results from post-apply hosted catalog read-back.

Migration: `supabase/migrations/20261129223644_owner_backend_security_operations.sql`
SHA-256: `e2a9bdaa4379f58ee2750959ad7ef783c546f30930471d2dbb03ef21e530771d`

The Development-only backup is `/Users/iconicali/.saha-backups/saha-publishing-dev-pre-migration-20261129T105720Z.dump`, mode 0600 in a mode-0700 directory, SHA-256 `f28ff60489565cebc5ad2ca14684ea6f1f55172410fe4674f31bd9b628878da4`. `pg_restore --list` succeeded (909 entries). It contains Storage metadata but not Storage object bytes and has not been test-restored.

## Pre-apply security checklist

| Requirement | Evidence | Result |
|---|---|---|
| Fixed `search_path` on every `SECURITY DEFINER` function | Local replay catalog audit: 90 functions, missing fixed path 0. Empty `search_path` functions are explicitly fixed to empty. | Pass |
| `EXECUTE` denied to `PUBLIC` and `anon` | Local replay ACL audit: public execute 0; anon execute 0. | Pass |
| Auth binding on authenticated public definer RPCs | Local source-level audit found some public wrappers do not call `auth.uid()` literally. Hosted dependency review verified each authenticated-executable public definer RPC binds through `current_actor_id()`, `is_super_admin()`, owner-session/ownership helpers, or an authorized wrapper; `app_private.current_actor_id()` verifies JWT subject equals `auth.uid()`. No authenticated-executable public definer routine was found without an effective identity, role, or ownership gate. Real cross-account sessions remain untested. | Schema pass; live test pending |
| Expiry and settings | Expiry routines are not executable by anon/authenticated. Runtime settings has authenticated EXECUTE because Super Admin shares the `authenticated` DB role; the function requires `auth.uid() = current_actor_id()` and `is_super_admin()` and rejects ordinary users with 42501 before mutation. | Pass (role gate; SQL EXECUTE ACL is shared) |
| Hold/retry/grace and no near-start branch | Local replay: hold 15 minutes, retry 30 minutes, grace 3 days; authoritative `create_booking_hold` does not reference the legacy near-start setting. | Pass |
| Receipt MIME, size, and privacy | Private bucket, max 10485760 bytes, MIME set image/jpeg, image/png, application/pdf. Upload policy is limited to the customer's own live held/rejected booking path. Scanner validates JPEG/PNG/PDF signatures, actual size (10 MiB), and malware before writing clean scan evidence. | Pass |
| Iraq/Türkiye IBAN | Synthetic in-memory mod-97 vectors: IQ length 23 and TR length 26 accepted; corresponding wrong check digits rejected (`t,f,t,f`). No IBAN values are stored in this evidence. | Pass |
| IBAN never in logs | Payment-read audit rows contain market/currency/type only; destination mutation audit omits IBAN. | Pass |
| Verified amount mismatch | Owner review flags and audits a nonmatching amount, returns `amount_mismatch_flagged`, and leaves booking unconfirmed. | Pass |
| Super Admin payment-detail reads audited | `admin_get_venue_payment_details` checks the Super Admin actor and inserts `venue.payment_details.read` before returning full account details. | Pass |
| Owner isolation / new tables | Direct SELECT is revoked for sensitive payment destinations/snapshots and new proof/change tables; owner RPCs scope by active membership and `owns_venue`. Subscription proof object reads are Super Admin only. Full two-owner/customer RLS scenarios require live authenticated credentials and remain unrun. | Schema pass; live test pending |
| Backup | Verified Development dump checksum and readable archive listing above. | Pass |

Dev Vault currently contains zero entries named `saha_subscription_destination_IQ` and `saha_subscription_destination_TR`. No receiving account was invented; subscription payment UI must remain in its unconfigured empty state until real Saha details are added securely.

### Development Vault readback — 2026-11-30

The user chose to configure IQD later. The invalid IQ destination secret was removed from Development (`aqoqjretewnlmigaeqnf`); metadata-only verification shows the TRY destination secret remains and the IQ destination is absent. Server-side validation of the TRY secret passed for JSON shape, currency, and IBAN. Secret values were not returned or recorded. This readback supersedes the preceding zero-entry statement. IQD subscription receiving details remain unconfigured until Saha has the real account and the user adds it to Vault.

The Development database password was rotated and saved locally as the user confirmed. On 2026-11-30, the user confirmed that the server-side Supabase secret was rotated and saved in both owner and admin app `.env.local` files. Both contain one matching key and target `saha-publishing-dev`; a server-side Auth Admin list-users request succeeded using only the owner app config. The key itself was not printed or recorded. Dedicated test-account creation, live scanner calls and authenticated Playwright captures remain pending. No credentials are included here.

## Exact SQL from the local post-migration replay

These definitions are the compiled migration state from a disposable local replay, applied to Development at hosted version `20261130000139`. They are extracted with `pg_get_functiondef`; the authoritative source remains the migration file. Hosted post-apply catalog and configuration checks are summarized below.

### `public.create_booking_hold`

```sql
CREATE OR REPLACE FUNCTION public.create_booking_hold(p_venue_id uuid, p_slot_start timestamp with time zone, p_payment_option text)
 RETURNS TABLE(booking_id uuid, slot_start timestamp with time zone, slot_end timestamp with time zone, venue_name text, market_id text, currency_code text, price_minor bigint, payment_option text, amount_to_send_minor bigint, remaining_amount_minor bigint, hold_expires_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'app_private', 'auth'
AS $function$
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
  IF actor IS NULL OR auth.uid() IS DISTINCT FROM actor
     OR NOT app_private.booking_customer_phone_gate_passes(actor) THEN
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
$function$
```
### `public.get_payment_details`

```sql
CREATE OR REPLACE FUNCTION public.get_payment_details(p_booking_id uuid)
 RETURNS TABLE(account_holder_name text, bank_name text, iban text, market_id text, currency_code text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'app_private', 'auth'
AS $function$
  SELECT d.account_holder_name,d.bank_name,d.iban,d.market_id,d.currency_code
  FROM public.booking_destination_snapshots d JOIN public.bookings b ON b.id=d.booking_id
  WHERE auth.uid() IS NOT NULL AND auth.uid()=app_private.current_actor_id()
    AND b.id=p_booking_id AND b.customer_id=auth.uid()
    AND b.status NOT IN ('expired','cancelled')
    AND (b.status<>'confirmed' OR b.slot_end>statement_timestamp())
    AND (b.status NOT IN ('held','rejected') OR b.hold_expires_at>statement_timestamp())
$function$
```
### `public.submit_receipt`

```sql
CREATE OR REPLACE FUNCTION public.submit_receipt(p_booking_id uuid, p_storage_path text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'app_private', 'auth', 'storage'
AS $function$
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
$function$
```
### `public.owner_review_receipt`

```sql
CREATE OR REPLACE FUNCTION public.owner_review_receipt(p_booking_id uuid, p_decision text, p_reason text DEFAULT NULL::text, p_verified_amount_minor bigint DEFAULT NULL::bigint)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'app_private'
AS $function$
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
$function$
```
### `public.owner_decide_booking_receipt`

```sql
CREATE OR REPLACE FUNCTION public.owner_decide_booking_receipt(p_receipt uuid, p_decision text, p_reason text, p_verified_amount_minor bigint DEFAULT NULL::bigint)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'app_private'
AS $function$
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
$function$
```

### Atomic slot constraint

```sql
ALTER TABLE public.booking_slot_claims ADD CONSTRAINT booking_slot_claims_pkey PRIMARY KEY (venue_id, slot_start);
```

### Storage policies

```sql
CREATE POLICY booking_receipts_storage_read ON storage.objects FOR SELECT TO authenticated USING (((bucket_id = 'booking-receipts'::text) AND (EXISTS ( SELECT 1
   FROM bookings b
  WHERE ((objects.name ~~ ((b.id)::text || '/%'::text)) AND ((b.customer_id = app_private.current_actor_id()) OR (app_private.is_active_owner_session() AND app_private.owns_venue(b.venue_id) AND (EXISTS ( SELECT 1
           FROM booking_receipts r
          WHERE ((r.booking_id = b.id) AND (r.storage_path = objects.name)))))))))));
CREATE POLICY booking_receipts_storage_upload ON storage.objects FOR INSERT TO authenticated WITH CHECK (((bucket_id = 'booking-receipts'::text) AND (name ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.(jpg|png|pdf)$'::text) AND (owner_id = (app_private.current_actor_id())::text) AND (EXISTS ( SELECT 1
   FROM bookings b
  WHERE ((objects.name ~~ ((b.id)::text || '/%'::text)) AND (b.customer_id = app_private.current_actor_id()) AND (b.status = ANY (ARRAY['held'::text, 'rejected'::text])) AND (b.hold_expires_at > clock_timestamp()))))));
CREATE POLICY subscription_proofs_admin_read ON storage.objects FOR SELECT TO authenticated USING (((bucket_id = 'subscription-proofs'::text) AND (auth.uid() IS NOT NULL) AND (auth.uid() = app_private.current_actor_id()) AND app_private.is_super_admin()));
CREATE POLICY subscription_proofs_owner_upload ON storage.objects FOR INSERT TO authenticated WITH CHECK (((bucket_id = 'subscription-proofs'::text) AND (name ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.(jpg|png|pdf)$'::text) AND (owner_id = (app_private.current_actor_id())::text) AND (EXISTS ( SELECT 1
   FROM venue_memberships vm
  WHERE ((vm.venue_id = ((storage.foldername(objects.name))[1])::uuid) AND (vm.user_id = app_private.current_actor_id()) AND (vm.role = 'venue_admin'::text) AND (vm.revoked_at IS NULL) AND (vm.active_from <= statement_timestamp()) AND ((vm.active_until IS NULL) OR (vm.active_until > statement_timestamp())))))));
```

## Post-apply Development read-back

- Supabase migration ledger: 30 entries; hosted version `20261130000139_owner_backend_security_operations` is present.
- Catalog audit: 90 `SECURITY DEFINER` functions in `public` and `app_private`; 0 missing a fixed `search_path`; 0 executable by `PUBLIC`; 0 executable by `anon`.
- A direct-literal scan counted 42 authenticated-executable public definer routines without a literal `auth.uid()` call. Dependency review confirmed these use an authorization helper or guarded wrapper. `app_private.current_actor_id()` checks the authenticated JWT subject against `auth.uid()`. No routine was identified without an effective actor, role, or ownership check. This is catalog/code evidence; separate-account RLS tests have not run.
- Hosted settings: `booking_hold_minutes=15`, legacy `near_start_hold_minutes=15` (not referenced by `create_booking_hold`), `receipt_retry_window_minutes=30`, and `subscription_grace_days=3`.
- Hosted receipt bucket is private, capped at 10,485,760 bytes, and allows `image/jpeg`, `image/png`, and `application/pdf`. The upload policy restricts object path, owner, booking status, and unexpired hold; server validation checks signatures, size, and malware scan status.
- New sensitive tables have RLS enabled. Direct authenticated SELECT is false for booking change requests, destination snapshots, venue payment details, and subscription payment/proof tables. Direct access to bookings, receipts, and payments remains governed by existing owner/customer-scoped RLS. The Super Admin proof-object read policy is present.
- Advisor findings after apply: 64 authenticated `SECURITY DEFINER` RPCs are warned because authenticated can execute guarded RPCs; 14 RLS-enabled private tables have no direct client policies because direct SELECT is revoked and access goes through scoped routines; leaked-password protection is disabled in Development. These are recorded findings, not evidence that cross-account sessions passed.
- The verified pre-migration Development dump is listed above. A second dump attempt stalled and did not replace it. The existing dump has not been test-restored and does not include Storage object bytes.

## Live verification still pending

No dedicated test owner/customer were created, no live scanner requests were run, and no authenticated Playwright screenshots were captured in the prior run. Update on 2026-11-30: the user confirmed rotation and replacement of the server-side Supabase secret in both Dev app configs; its Auth Admin access was verified without exposing the value. The current Development Vault has a validated TRY destination and no IQ destination; see the readback above. The actual receiving details are never recorded in this evidence.

### Live-test continuation — 2026-11-30

- The owner and admin app configs each contain one matching `SUPABASE_SECRET_KEY` and target `saha-publishing-dev`. A read-only Auth Admin request succeeded with the owner app config; the secret was not printed. The root `.env.local` contains a Production URL and was excluded from all requests and builds. No Production API request was made.
- The Development inventory has one published field with an active owner payout destination and four existing bookings; that field belongs to an existing non-test owner. The other published field has no active payout destination, and the remaining field is a draft with no payout destination. There is no isolated published test field. Customer booking readiness requires a verified customer phone; the dedicated test Auth identities exist, but the owner has no active venue membership and the customer has no verified test phone. These conditions still block authenticated live booking tests.
- The server expiry worker is configured: `saha-expire-stale-booking-holds` is active every minute and calls `public.expire_stale_holds()`. Local ClamAV is installed (1.5.5) with signatures dated 2026-11-25, within the seven-day freshness window on this check date. The customer app scanner endpoint build define and owner-web customer CORS origin are not configured in the local env files, so those must be supplied for a Flutter web scan test; native Flutter does not require CORS.
- No test accounts, bookings, receipts, or uploads were created, and no existing data was deleted. The names `3hjchja` and `dasds` were not searched outside the venue-name query; cleanup remains pending after tests.
- The authenticated live matrix and `docs/screenshots/live/` captures remain blocked until a dedicated test field with an authorized Development payout destination and a verified test customer are available. Subscription payment-proof testing additionally requires real Saha destination details in Development Vault.
- Repository checks on this continuation: `pnpm typecheck` passed; `pnpm lint` passed with four warnings; `pnpm build` passed with the media-scanner dynamic-filesystem tracing warning; `pnpm test` passed 59/59.
