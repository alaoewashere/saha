-- Additive Super Admin workflows. Built on the Development-applied booking
-- migration 20261126135224 (original name 202611200002_booking_management).
-- No external payment movement is represented by this migration.

DO $$
BEGIN
  IF current_user <> 'postgres' OR current_setting('server_version_num')::integer < 150000 THEN
    RAISE EXCEPTION 'Super Admin operations require the trusted PostgreSQL 15+ migration executor';
  END IF;
  IF to_regclass('public.bookings') IS NULL
     OR to_regclass('public.booking_payments') IS NULL
     OR to_regclass('public.booking_payment_events') IS NULL
     OR to_regclass('public.booking_slot_claims') IS NULL
     OR to_regclass('public.notifications') IS NULL
     OR to_regclass('public.venue_subscriptions') IS NULL
     OR to_regclass('public.venue_subscription_payments') IS NULL
     OR to_regclass('public.venue_subscription_payment_proofs') IS NULL
     OR to_regclass('public.audit_events') IS NULL
     OR to_regclass('app_private.session_activity') IS NULL THEN
    RAISE EXCEPTION 'Required SAHA booking, subscription, identity, or audit objects are missing';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM supabase_migrations.schema_migrations
    WHERE version = '20261126135224' AND name = '202611200002_booking_management'
  ) THEN
    RAISE EXCEPTION 'The reconciled booking-management migration is not recorded as applied';
  END IF;
END;
$$;

CREATE FUNCTION app_private.safe_admin_text(p_text text)
RETURNS text
LANGUAGE sql
IMMUTABLE
SET search_path = ''
AS $$
  SELECT left(
    pg_catalog.btrim(
      pg_catalog.regexp_replace(
        pg_catalog.regexp_replace(
          pg_catalog.regexp_replace(
            COALESCE(p_text, ''),
            '(?i)(password|passcode|access[ _-]?code|token|secret|iban|account([ _-]?number)?|card([ _-]?number)?)([[:space:]]*[:=][[:space:]]*|[[:space:]]+)[^[:space:],;]+',
            '\1=[redacted]', 'g'
          ),
          '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}',
          '[email redacted]', 'g'
        ),
        '\m[A-Za-z0-9_-]{32,}\M', '[long code redacted]', 'g'
      )
    ), 500
  )
$$;
REVOKE ALL ON FUNCTION app_private.safe_admin_text(text) FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION app_private.is_active_customer_session()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT auth.uid() IS NOT NULL
    AND auth.uid() = app_private.current_actor_id()
    AND EXISTS (
      SELECT 1
      FROM app_private.session_activity a
      JOIN auth.sessions s ON s.id=a.auth_session_id AND s.user_id=a.user_id
      WHERE a.user_id=auth.uid() AND a.role='customer' AND a.revoked_at IS NULL
        AND a.auth_session_id=app_private.current_auth_session_id()
        AND a.issued_at=s.created_at
        AND a.issued_at>statement_timestamp()-interval '12 hours'
        AND a.last_seen_at>statement_timestamp()-interval '15 minutes'
        AND a.last_seen_at<=statement_timestamp()
    )
$$;
REVOKE ALL ON FUNCTION app_private.is_active_customer_session() FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION app_private.is_active_customer_session() TO authenticated;

CREATE TABLE public.customer_suspensions (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE RESTRICT,
  is_active boolean NOT NULL DEFAULT true,
  reason text NOT NULL CHECK (length(btrim(reason)) BETWEEN 1 AND 500),
  suspended_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  suspended_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  prior_banned_until timestamptz,
  unsuspended_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  unsuspended_at timestamptz,
  CHECK ((is_active AND unsuspended_by IS NULL AND unsuspended_at IS NULL)
      OR (NOT is_active AND unsuspended_by IS NOT NULL AND unsuspended_at IS NOT NULL))
);
CREATE INDEX customer_suspensions_active_idx ON public.customer_suspensions(user_id) WHERE is_active;
ALTER TABLE public.customer_suspensions ENABLE ROW LEVEL SECURITY;
CREATE POLICY customer_suspensions_admin_read ON public.customer_suspensions
  FOR SELECT TO authenticated USING (app_private.is_super_admin());
REVOKE ALL ON public.customer_suspensions FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT ON public.customer_suspensions TO authenticated;

CREATE TABLE public.refund_cases (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  booking_id uuid NOT NULL REFERENCES public.bookings(id) ON DELETE RESTRICT,
  venue_id uuid NOT NULL REFERENCES public.venues(id) ON DELETE RESTRICT,
  customer_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  owner_user_id uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  currency_code text NOT NULL CHECK (currency_code IN ('IQD','TRY')),
  actual_paid_minor bigint NOT NULL CHECK (actual_paid_minor > 0),
  claimed_amount_minor bigint NOT NULL CHECK (claimed_amount_minor > 0),
  approved_amount_minor bigint CHECK (approved_amount_minor IS NULL OR approved_amount_minor BETWEEN 0 AND claimed_amount_minor),
  status text NOT NULL DEFAULT 'open'
    CHECK (status IN ('open','refund_owed','refund_not_owed','refund_sent','customer_confirmed','disputed')),
  reason text NOT NULL CHECK (length(btrim(reason)) BETWEEN 1 AND 500),
  decision_reason text CHECK (decision_reason IS NULL OR length(btrim(decision_reason)) BETWEEN 1 AND 500),
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  decided_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  decided_at timestamptz,
  updated_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  FOREIGN KEY (booking_id, currency_code) REFERENCES public.bookings(id, currency_code) ON DELETE RESTRICT
);
CREATE INDEX refund_cases_created_idx ON public.refund_cases(created_at DESC);
CREATE INDEX refund_cases_booking_idx ON public.refund_cases(booking_id, created_at DESC);
CREATE UNIQUE INDEX refund_cases_one_active_per_booking_idx ON public.refund_cases(booking_id)
  WHERE status IN ('open','disputed');
ALTER TABLE public.refund_cases ENABLE ROW LEVEL SECURITY;
CREATE POLICY refund_cases_admin_read ON public.refund_cases
  FOR SELECT TO authenticated USING (app_private.is_super_admin());
CREATE POLICY refund_cases_participant_read ON public.refund_cases FOR SELECT TO authenticated
  USING ((customer_id=app_private.current_actor_id() AND app_private.is_active_customer_session())
    OR (app_private.is_active_owner_session() AND app_private.owns_venue(venue_id)));
REVOKE ALL ON public.refund_cases FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT ON public.refund_cases TO authenticated;

CREATE TABLE public.booking_disputes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  refund_case_id uuid NOT NULL REFERENCES public.refund_cases(id) ON DELETE RESTRICT,
  booking_id uuid NOT NULL REFERENCES public.bookings(id) ON DELETE RESTRICT,
  customer_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  venue_id uuid NOT NULL REFERENCES public.venues(id) ON DELETE RESTRICT,
  owner_user_id uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  status text NOT NULL DEFAULT 'open' CHECK (status IN ('open','resolved')),
  reason text NOT NULL CHECK (length(btrim(reason)) BETWEEN 1 AND 500),
  outcome text CHECK (outcome IS NULL OR outcome IN ('refund_owed','refund_not_owed')),
  decision_reason text CHECK (decision_reason IS NULL OR length(btrim(decision_reason)) BETWEEN 1 AND 500),
  opened_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  opened_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  resolved_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  resolved_at timestamptz,
  CHECK ((status='open' AND outcome IS NULL AND resolved_by IS NULL AND resolved_at IS NULL)
      OR (status='resolved' AND outcome IS NOT NULL AND resolved_by IS NOT NULL AND resolved_at IS NOT NULL))
);
CREATE INDEX booking_disputes_opened_idx ON public.booking_disputes(opened_at DESC);
CREATE UNIQUE INDEX booking_disputes_one_open_per_case_idx ON public.booking_disputes(refund_case_id) WHERE status='open';
ALTER TABLE public.booking_disputes ENABLE ROW LEVEL SECURITY;
CREATE POLICY booking_disputes_admin_read ON public.booking_disputes
  FOR SELECT TO authenticated USING (app_private.is_super_admin());
CREATE POLICY booking_disputes_participant_read ON public.booking_disputes FOR SELECT TO authenticated
  USING ((customer_id=app_private.current_actor_id() AND app_private.is_active_customer_session())
    OR (app_private.is_active_owner_session() AND app_private.owns_venue(venue_id)));
REVOKE ALL ON public.booking_disputes FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT ON public.booking_disputes TO authenticated;

CREATE TABLE public.venue_reviews (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  booking_id uuid NOT NULL UNIQUE REFERENCES public.bookings(id) ON DELETE RESTRICT,
  venue_id uuid NOT NULL REFERENCES public.venues(id) ON DELETE RESTRICT,
  customer_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  rating smallint NOT NULL CHECK (rating BETWEEN 1 AND 5),
  review_text text NOT NULL CHECK (length(btrim(review_text)) BETWEEN 1 AND 2000),
  visibility_status text NOT NULL DEFAULT 'visible' CHECK (visibility_status IN ('visible','hidden')),
  moderation_reason text CHECK (moderation_reason IS NULL OR length(btrim(moderation_reason)) BETWEEN 1 AND 500),
  moderated_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  moderated_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  CHECK ((moderated_by IS NULL AND moderated_at IS NULL AND moderation_reason IS NULL)
      OR (moderated_by IS NOT NULL AND moderated_at IS NOT NULL AND moderation_reason IS NOT NULL))
);
CREATE INDEX venue_reviews_venue_created_idx ON public.venue_reviews(venue_id, created_at DESC);
ALTER TABLE public.venue_reviews ENABLE ROW LEVEL SECURITY;
CREATE POLICY venue_reviews_admin_read ON public.venue_reviews
  FOR SELECT TO authenticated USING (app_private.is_super_admin());
CREATE POLICY venue_reviews_customer_read ON public.venue_reviews
  FOR SELECT TO authenticated USING (customer_id=app_private.current_actor_id() AND app_private.is_active_customer_session());
REVOKE ALL ON public.venue_reviews FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT ON public.venue_reviews TO authenticated;

CREATE TABLE public.admin_notifications (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  category text NOT NULL CHECK (category IN ('applications','bookings','money','support','security')),
  event_type text NOT NULL CHECK (length(btrim(event_type)) BETWEEN 1 AND 80),
  entity_type text NOT NULL CHECK (length(btrim(entity_type)) BETWEEN 1 AND 80),
  entity_id text NOT NULL CHECK (length(btrim(entity_id)) BETWEEN 1 AND 100),
  title text NOT NULL CHECK (length(btrim(title)) BETWEEN 1 AND 160),
  detail text NOT NULL DEFAULT '' CHECK (length(detail)<=500),
  dedupe_key text NOT NULL UNIQUE CHECK (length(dedupe_key) BETWEEN 1 AND 200),
  created_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  read_at timestamptz
);
CREATE INDEX admin_notifications_unread_idx ON public.admin_notifications(created_at DESC) WHERE read_at IS NULL;
ALTER TABLE public.admin_notifications ENABLE ROW LEVEL SECURITY;
CREATE POLICY admin_notifications_admin_read ON public.admin_notifications
  FOR SELECT TO authenticated USING (app_private.is_super_admin());
REVOKE ALL ON public.admin_notifications FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT ON public.admin_notifications TO authenticated;

ALTER TABLE public.booking_payment_events DROP CONSTRAINT IF EXISTS booking_payment_events_event_type_check;
ALTER TABLE public.booking_payment_events ADD CONSTRAINT booking_payment_events_event_type_check
  CHECK (event_type IN ('hold_created','receipt_submitted','receipt_rejected','funds_verified','hold_expired',
    'manual_booking_created','amount_mismatch_flagged','admin_booking_confirmed','admin_booking_cancelled'));
ALTER TABLE public.notifications DROP CONSTRAINT IF EXISTS notifications_event_type_check;
ALTER TABLE public.notifications ADD CONSTRAINT notifications_event_type_check
  CHECK (event_type IN ('receipt_submitted','receipt_accepted','receipt_rejected','booking_expired',
    'booking_change_requested','booking_change_accepted','booking_change_rejected','booking_admin_confirmed',
    'booking_admin_cancelled','refund_case_opened','refund_case_decided','dispute_opened','dispute_resolved'));

DROP POLICY IF EXISTS bookings_super_admin_select ON public.bookings;
CREATE POLICY bookings_super_admin_select ON public.bookings FOR SELECT TO authenticated
  USING (app_private.is_super_admin());
DROP POLICY IF EXISTS booking_payments_super_admin_select ON public.booking_payments;
CREATE POLICY booking_payments_super_admin_select ON public.booking_payments FOR SELECT TO authenticated
  USING (app_private.is_super_admin());
DROP POLICY IF EXISTS booking_payment_events_super_admin_select ON public.booking_payment_events;
CREATE POLICY booking_payment_events_super_admin_select ON public.booking_payment_events FOR SELECT TO authenticated
  USING (app_private.is_super_admin());
DROP POLICY IF EXISTS venue_subscriptions_super_admin_select ON public.venue_subscriptions;
CREATE POLICY venue_subscriptions_super_admin_select ON public.venue_subscriptions FOR SELECT TO authenticated
  USING (app_private.is_super_admin());
DROP POLICY IF EXISTS venue_subscription_payments_super_admin_select ON public.venue_subscription_payments;
CREATE POLICY venue_subscription_payments_super_admin_select ON public.venue_subscription_payments FOR SELECT TO authenticated
  USING (app_private.is_super_admin());

CREATE FUNCTION app_private.queue_booking_admin_notification()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF NEW.status='receipt_submitted' AND (TG_OP='INSERT' OR OLD.status IS DISTINCT FROM NEW.status) THEN
    INSERT INTO public.admin_notifications(category,event_type,entity_type,entity_id,title,detail,dedupe_key)
    VALUES ('bookings','booking_receipt_submitted','booking',NEW.id::text,'Booking payment submitted',
      'A customer submitted payment evidence for review.','booking:receipt-submitted:'||NEW.id::text)
    ON CONFLICT (dedupe_key) DO NOTHING;
  END IF;
  RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION app_private.queue_booking_admin_notification() FROM PUBLIC, anon, authenticated, service_role;
CREATE TRIGGER bookings_queue_admin_notification AFTER INSERT OR UPDATE OF status ON public.bookings
  FOR EACH ROW EXECUTE FUNCTION app_private.queue_booking_admin_notification();

CREATE FUNCTION app_private.queue_application_admin_notification()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF NEW.status='submitted' AND (TG_OP='INSERT' OR OLD.status IS DISTINCT FROM NEW.status) THEN
    INSERT INTO public.admin_notifications(category,event_type,entity_type,entity_id,title,detail,dedupe_key)
    VALUES ('applications','venue_application_submitted','venue_application',NEW.id::text,
      'A field application is waiting',left(NEW.display_name,160),'application:submitted:'||NEW.id::text)
    ON CONFLICT (dedupe_key) DO NOTHING;
  END IF;
  RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION app_private.queue_application_admin_notification() FROM PUBLIC, anon, authenticated, service_role;
CREATE TRIGGER venue_applications_queue_admin_notification AFTER INSERT OR UPDATE OF status ON public.venue_applications
  FOR EACH ROW EXECUTE FUNCTION app_private.queue_application_admin_notification();

CREATE FUNCTION app_private.queue_subscription_proof_admin_notification()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE venue_name text;
BEGIN
  IF NEW.status='pending' AND (TG_OP='INSERT' OR OLD.status IS DISTINCT FROM NEW.status) THEN
    SELECT display_name INTO venue_name FROM public.venues WHERE id=NEW.venue_id;
    INSERT INTO public.admin_notifications(category,event_type,entity_type,entity_id,title,detail,dedupe_key)
    VALUES ('money','subscription_payment_submitted','subscription_payment_proof',NEW.id::text,
      'A subscription payment needs checking',left(coalesce(venue_name,'A field submitted payment evidence'),160),
      'subscription-proof:pending:'||NEW.id::text)
    ON CONFLICT (dedupe_key) DO NOTHING;
  END IF;
  RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION app_private.queue_subscription_proof_admin_notification() FROM PUBLIC, anon, authenticated, service_role;
CREATE TRIGGER subscription_proofs_queue_admin_notification
  AFTER INSERT OR UPDATE OF status ON public.venue_subscription_payment_proofs
  FOR EACH ROW EXECUTE FUNCTION app_private.queue_subscription_proof_admin_notification();

INSERT INTO public.admin_notifications(category,event_type,entity_type,entity_id,title,detail,dedupe_key)
SELECT 'applications','venue_application_submitted','venue_application',a.id::text,
  'A field application is waiting',left(a.display_name,160),'application:submitted:'||a.id::text
FROM public.venue_applications a WHERE a.status='submitted'
ON CONFLICT (dedupe_key) DO NOTHING;
INSERT INTO public.admin_notifications(category,event_type,entity_type,entity_id,title,detail,dedupe_key)
SELECT 'money','subscription_payment_submitted','subscription_payment_proof',p.id::text,
  'A subscription payment needs checking',left(v.display_name,160),'subscription-proof:pending:'||p.id::text
FROM public.venue_subscription_payment_proofs p JOIN public.venues v ON v.id=p.venue_id WHERE p.status='pending'
ON CONFLICT (dedupe_key) DO NOTHING;

CREATE FUNCTION public.admin_list_bookings(p_status text DEFAULT NULL, p_limit integer DEFAULT 100)
RETURNS TABLE(booking_id uuid,venue_id uuid,venue_name text,market_id text,currency_code text,
  customer_id uuid,customer_name text,customer_email text,owner_user_id uuid,owner_name text,
  booking_status text,slot_start timestamptz,slot_end timestamptz,price_minor bigint,
  amount_due_minor bigint,verified_amount_minor bigint,amount_to_send_minor bigint,
  payment_option text,created_at timestamptz)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE actor uuid:=auth.uid();
BEGIN
  IF actor IS NULL OR actor IS DISTINCT FROM app_private.current_actor_id() OR NOT app_private.is_super_admin() THEN
    RAISE EXCEPTION 'super_admin_required' USING ERRCODE='42501';
  END IF;
  IF p_status IS NOT NULL AND p_status NOT IN ('held','receipt_submitted','confirmed','rejected','expired','cancelled') THEN
    RAISE EXCEPTION 'invalid_booking_filter' USING ERRCODE='22023';
  END IF;
  RETURN QUERY SELECT b.id,v.id,v.display_name,b.market_id,b.currency_code,b.customer_id,
    coalesce(nullif(pr.display_name,''),b.customer_label,'Customer'),u.email,m.user_id,mp.display_name,
    b.status,b.slot_start,b.slot_end,b.price_minor,b.amount_due_minor,p.verified_amount_minor,
    p.amount_to_send_minor,b.payment_option,b.created_at
  FROM public.bookings b
  JOIN public.venues v ON v.id=b.venue_id
  LEFT JOIN public.profiles pr ON pr.user_id=b.customer_id
  LEFT JOIN auth.users u ON u.id=b.customer_id
  LEFT JOIN public.booking_payments p ON p.booking_id=b.id
  LEFT JOIN LATERAL (SELECT vm.user_id FROM public.venue_memberships vm WHERE vm.venue_id=v.id
    AND vm.revoked_at IS NULL AND (vm.active_until IS NULL OR vm.active_until>statement_timestamp())
    ORDER BY vm.active_from DESC LIMIT 1) m ON true
  LEFT JOIN public.profiles mp ON mp.user_id=m.user_id
  WHERE p_status IS NULL OR b.status=p_status
  ORDER BY b.slot_start DESC LIMIT greatest(1,least(coalesce(p_limit,100),200));
END $$;

CREATE FUNCTION public.admin_decide_booking(p_booking_id uuid,p_decision text,p_reason text)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE actor uuid:=auth.uid(); b public.bookings%ROWTYPE; payment public.booking_payments%ROWTYPE;
  safe_reason text; owner_id uuid; refund_id uuid; paid bigint:=0; operation uuid:=gen_random_uuid();
BEGIN
  IF actor IS NULL OR actor IS DISTINCT FROM app_private.current_actor_id() OR NOT app_private.is_super_admin()
     OR p_booking_id IS NULL OR p_decision IS NULL OR p_decision NOT IN ('confirm','cancel') OR p_reason IS NULL
     OR length(btrim(p_reason)) NOT BETWEEN 1 AND 500 THEN
    RAISE EXCEPTION 'super_admin_required_or_invalid_decision' USING ERRCODE='42501';
  END IF;
  safe_reason:=app_private.safe_admin_text(p_reason);
  SELECT * INTO b FROM public.bookings WHERE id=p_booking_id FOR UPDATE;
  IF NOT FOUND OR b.booking_kind<>'customer' OR b.customer_id IS NULL THEN
    RAISE EXCEPTION 'customer_booking_not_found' USING ERRCODE='55000';
  END IF;
  SELECT * INTO payment FROM public.booking_payments WHERE booking_id=b.id FOR UPDATE;
  SELECT vm.user_id INTO owner_id FROM public.venue_memberships vm WHERE vm.venue_id=b.venue_id
    AND vm.revoked_at IS NULL AND (vm.active_until IS NULL OR vm.active_until>statement_timestamp())
    ORDER BY vm.active_from DESC LIMIT 1;
  IF p_decision='confirm' THEN
    IF b.status<>'receipt_submitted' OR payment.booking_id IS NULL
       OR payment.verified_amount_minor IS NULL OR payment.verified_amount_minor<payment.amount_to_send_minor THEN
      RAISE EXCEPTION 'booking_payment_not_verified_or_not_actionable' USING ERRCODE='55000';
    END IF;
    UPDATE public.bookings SET status='confirmed',confirmed_at=coalesce(confirmed_at,statement_timestamp()),
      hold_expires_at=NULL,updated_at=statement_timestamp() WHERE id=b.id;
    INSERT INTO public.booking_payment_events(booking_id,actor_user_id,event_type,amount_minor,reason)
      VALUES(b.id,actor,'admin_booking_confirmed',payment.verified_amount_minor,safe_reason);
    INSERT INTO public.notifications(recipient_user_id,recipient_role,booking_id,event_type,payload,dedupe_key)
      VALUES(b.customer_id,'customer',b.id,'booking_admin_confirmed',jsonb_build_object('reason',safe_reason),
        'admin-booking-confirmed:'||b.id::text)
      ON CONFLICT(recipient_user_id,dedupe_key) DO NOTHING;
    IF owner_id IS NOT NULL THEN
      INSERT INTO public.notifications(recipient_user_id,recipient_role,booking_id,event_type,payload,dedupe_key)
        VALUES(owner_id,'venue_admin',b.id,'booking_admin_confirmed',jsonb_build_object('reason',safe_reason),
          'admin-booking-confirmed-owner:'||b.id::text)
        ON CONFLICT(recipient_user_id,dedupe_key) DO NOTHING;
    END IF;
    INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,before_state,after_state)
      VALUES(actor,'super_admin','booking.admin.confirmed','booking',b.id::text,operation,safe_reason,
        jsonb_build_object('status',b.status),jsonb_build_object('status','confirmed','verified_amount_minor',payment.verified_amount_minor));
    RETURN 'confirmed';
  END IF;
  IF b.status NOT IN ('held','receipt_submitted','rejected','confirmed') THEN
    RAISE EXCEPTION 'booking_not_cancellable' USING ERRCODE='55000';
  END IF;
  paid:=coalesce(payment.verified_amount_minor,0);
  UPDATE public.bookings SET status='cancelled',hold_expires_at=NULL,updated_at=statement_timestamp() WHERE id=b.id;
  DELETE FROM public.booking_slot_claims WHERE booking_id=b.id;
  INSERT INTO public.booking_payment_events(booking_id,actor_user_id,event_type,amount_minor,reason)
    VALUES(b.id,actor,'admin_booking_cancelled',nullif(paid,0),safe_reason);
  IF paid>0 AND NOT EXISTS (SELECT 1 FROM public.refund_cases rc WHERE rc.booking_id=b.id AND rc.status IN ('open','disputed')) THEN
    INSERT INTO public.refund_cases(booking_id,venue_id,customer_id,owner_user_id,currency_code,
      actual_paid_minor,claimed_amount_minor,status,reason,created_by)
    VALUES(b.id,b.venue_id,b.customer_id,owner_id,b.currency_code,paid,paid,'open',safe_reason,actor)
    RETURNING id INTO refund_id;
  END IF;
  IF refund_id IS NOT NULL THEN
    INSERT INTO public.notifications(recipient_user_id,recipient_role,booking_id,event_type,payload,dedupe_key)
      VALUES(b.customer_id,'customer',b.id,'refund_case_opened',jsonb_build_object('refund_case_id',refund_id,'reason',safe_reason),
        'refund-case-opened:'||refund_id::text)
      ON CONFLICT(recipient_user_id,dedupe_key) DO NOTHING;
    IF owner_id IS NOT NULL THEN
      INSERT INTO public.notifications(recipient_user_id,recipient_role,booking_id,event_type,payload,dedupe_key)
        VALUES(owner_id,'venue_admin',b.id,'refund_case_opened',jsonb_build_object('refund_case_id',refund_id,'reason',safe_reason),
          'refund-case-opened-owner:'||refund_id::text)
        ON CONFLICT(recipient_user_id,dedupe_key) DO NOTHING;
    END IF;
  ELSE
    INSERT INTO public.notifications(recipient_user_id,recipient_role,booking_id,event_type,payload,dedupe_key)
      VALUES(b.customer_id,'customer',b.id,'booking_admin_cancelled',jsonb_build_object('reason',safe_reason),
        'admin-booking-cancelled:'||b.id::text)
      ON CONFLICT(recipient_user_id,dedupe_key) DO NOTHING;
    IF owner_id IS NOT NULL THEN
      INSERT INTO public.notifications(recipient_user_id,recipient_role,booking_id,event_type,payload,dedupe_key)
        VALUES(owner_id,'venue_admin',b.id,'booking_admin_cancelled',jsonb_build_object('reason',safe_reason),
          'admin-booking-cancelled-owner:'||b.id::text)
        ON CONFLICT(recipient_user_id,dedupe_key) DO NOTHING;
    END IF;
  END IF;
  INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,before_state,after_state)
    VALUES(actor,'super_admin','booking.admin.cancelled','booking',b.id::text,operation,safe_reason,
      jsonb_build_object('status',b.status,'verified_amount_minor',paid),
      jsonb_build_object('status','cancelled','refund_case_id',refund_id));
  RETURN 'cancelled';
END $$;

CREATE FUNCTION public.admin_list_customers(p_search text DEFAULT NULL,p_limit integer DEFAULT 100)
RETURNS TABLE(customer_id uuid,email text,display_name text,created_at timestamptz,booking_count bigint,
  is_suspended boolean,suspension_reason text)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE actor uuid:=auth.uid(); needle text:=nullif(btrim(p_search),'');
BEGIN
  IF actor IS NULL OR actor IS DISTINCT FROM app_private.current_actor_id() OR NOT app_private.is_super_admin() THEN
    RAISE EXCEPTION 'super_admin_required' USING ERRCODE='42501';
  END IF;
  RETURN QUERY SELECT u.id,u.email,coalesce(nullif(pr.display_name,''),'Customer'),u.created_at,
    count(b.id),coalesce(cs.is_active,false),CASE WHEN cs.is_active THEN cs.reason ELSE NULL END
  FROM auth.users u LEFT JOIN public.profiles pr ON pr.user_id=u.id
  LEFT JOIN public.bookings b ON b.customer_id=u.id AND b.booking_kind='customer'
  LEFT JOIN public.customer_suspensions cs ON cs.user_id=u.id
  WHERE NOT coalesce(u.is_anonymous,false)
    AND NOT EXISTS(SELECT 1 FROM public.platform_roles r WHERE r.user_id=u.id AND r.revoked_at IS NULL)
    AND NOT EXISTS(SELECT 1 FROM public.venue_memberships vm WHERE vm.user_id=u.id AND vm.revoked_at IS NULL
      AND (vm.active_until IS NULL OR vm.active_until>statement_timestamp()))
    AND (needle IS NULL OR u.email ILIKE '%'||needle||'%' OR pr.display_name ILIKE '%'||needle||'%')
  GROUP BY u.id,u.email,pr.display_name,u.created_at,cs.is_active,cs.reason
  ORDER BY u.created_at DESC LIMIT greatest(1,least(coalesce(p_limit,100),200));
END $$;

CREATE FUNCTION public.admin_set_customer_suspension(p_customer_id uuid,p_suspend boolean,p_reason text)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE actor uuid:=auth.uid(); account public.customer_suspensions%ROWTYPE;
  old_ban timestamptz; safe_reason text; operation uuid:=gen_random_uuid();
BEGIN
  IF actor IS NULL OR actor IS DISTINCT FROM app_private.current_actor_id() OR NOT app_private.is_super_admin()
     OR p_customer_id IS NULL OR p_suspend IS NULL OR p_reason IS NULL
     OR length(btrim(p_reason)) NOT BETWEEN 1 AND 500 THEN
    RAISE EXCEPTION 'super_admin_required_or_invalid_suspension' USING ERRCODE='42501';
  END IF;
  safe_reason:=app_private.safe_admin_text(p_reason);
  IF NOT EXISTS(SELECT 1 FROM auth.users u WHERE u.id=p_customer_id AND NOT coalesce(u.is_anonymous,false))
     OR EXISTS(SELECT 1 FROM public.platform_roles r WHERE r.user_id=p_customer_id AND r.revoked_at IS NULL)
     OR EXISTS(SELECT 1 FROM public.venue_memberships vm WHERE vm.user_id=p_customer_id AND vm.revoked_at IS NULL
       AND (vm.active_until IS NULL OR vm.active_until>statement_timestamp())) THEN
    RAISE EXCEPTION 'customer_account_not_eligible' USING ERRCODE='55000';
  END IF;
  SELECT * INTO account FROM public.customer_suspensions WHERE user_id=p_customer_id FOR UPDATE;
  SELECT banned_until INTO old_ban FROM auth.users WHERE id=p_customer_id FOR UPDATE;
  IF p_suspend THEN
    IF coalesce(account.is_active,false) THEN RETURN 'already_suspended'; END IF;
    IF old_ban>statement_timestamp() THEN RAISE EXCEPTION 'account_has_an_existing_auth_ban' USING ERRCODE='55000'; END IF;
    INSERT INTO public.customer_suspensions(user_id,is_active,reason,suspended_by,suspended_at,prior_banned_until,
      unsuspended_by,unsuspended_at)
    VALUES(p_customer_id,true,safe_reason,actor,statement_timestamp(),old_ban,NULL,NULL)
    ON CONFLICT(user_id) DO UPDATE SET is_active=true,reason=EXCLUDED.reason,suspended_by=EXCLUDED.suspended_by,
      suspended_at=EXCLUDED.suspended_at,prior_banned_until=EXCLUDED.prior_banned_until,
      unsuspended_by=NULL,unsuspended_at=NULL;
    UPDATE auth.users SET banned_until=statement_timestamp()+interval '100 years' WHERE id=p_customer_id;
    DELETE FROM auth.sessions WHERE user_id=p_customer_id;
    INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,after_state)
      VALUES(actor,'super_admin','customer.suspended','customer',p_customer_id::text,operation,safe_reason,
        jsonb_build_object('is_suspended',true));
    RETURN 'suspended';
  END IF;
  IF NOT coalesce(account.is_active,false) THEN RETURN 'already_active'; END IF;
  UPDATE auth.users SET banned_until=account.prior_banned_until WHERE id=p_customer_id;
  UPDATE public.customer_suspensions SET is_active=false,unsuspended_by=actor,unsuspended_at=statement_timestamp(),
    reason=safe_reason WHERE user_id=p_customer_id;
  INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,before_state,after_state)
    VALUES(actor,'super_admin','customer.unsuspended','customer',p_customer_id::text,operation,safe_reason,
      jsonb_build_object('is_suspended',true),jsonb_build_object('is_suspended',false));
  RETURN 'unsuspended';
END $$;

CREATE FUNCTION public.admin_list_subscriptions()
RETURNS TABLE(venue_id uuid,venue_name text,owner_user_id uuid,owner_name text,market_id text,
  monthly_price_minor bigint,currency_code text,lifecycle_status text,trial_started_at timestamptz,
  term_start_at timestamptz,term_end_at timestamptz,grace_ends_at timestamptz)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE actor uuid:=auth.uid();
BEGIN
  IF actor IS NULL OR actor IS DISTINCT FROM app_private.current_actor_id() OR NOT app_private.is_super_admin() THEN
    RAISE EXCEPTION 'super_admin_required' USING ERRCODE='42501';
  END IF;
  RETURN QUERY SELECT v.id,v.display_name,m.user_id,pr.display_name,v.market_id,s.monthly_price_minor,s.currency_code,
    CASE WHEN v.archived_at IS NOT NULL THEN 'archived'
      WHEN s.term_end_at IS NULL THEN 'pending_activation'
      WHEN s.term_start_at>statement_timestamp() THEN 'scheduled'
      WHEN s.trial_started_at IS NOT NULL AND s.term_end_at>statement_timestamp() THEN 'trial_active'
      WHEN s.term_end_at>statement_timestamp() THEN 'active_paid'
      WHEN s.grace_ends_at>statement_timestamp() THEN 'grace' ELSE 'expired_restricted' END,
    s.trial_started_at,s.term_start_at,s.term_end_at,s.grace_ends_at
  FROM public.venues v JOIN public.venue_subscriptions s ON s.venue_id=v.id
  LEFT JOIN LATERAL(SELECT vm.user_id FROM public.venue_memberships vm WHERE vm.venue_id=v.id AND vm.revoked_at IS NULL
    AND (vm.active_until IS NULL OR vm.active_until>statement_timestamp()) ORDER BY vm.active_from DESC LIMIT 1)m ON true
  LEFT JOIN public.profiles pr ON pr.user_id=m.user_id ORDER BY v.display_name;
END $$;

CREATE FUNCTION public.admin_extend_trial(p_venue_id uuid,p_reason text)
RETURNS timestamptz LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE actor uuid:=auth.uid(); s public.venue_subscriptions%ROWTYPE; v public.venues%ROWTYPE;
  safe_reason text; old_end timestamptz; new_end timestamptz; operation uuid:=gen_random_uuid();
BEGIN
  IF actor IS NULL OR actor IS DISTINCT FROM app_private.current_actor_id() OR NOT app_private.is_super_admin()
     OR p_venue_id IS NULL OR p_reason IS NULL OR length(btrim(p_reason)) NOT BETWEEN 1 AND 500 THEN
    RAISE EXCEPTION 'super_admin_required_or_invalid_extension' USING ERRCODE='42501';
  END IF;
  safe_reason:=app_private.safe_admin_text(p_reason);
  SELECT * INTO s FROM public.venue_subscriptions WHERE venue_id=p_venue_id FOR UPDATE;
  IF NOT FOUND OR s.trial_started_at IS NULL OR s.term_end_at IS NULL OR s.term_end_at<=statement_timestamp() THEN
    RAISE EXCEPTION 'active_trial_not_found' USING ERRCODE='55000';
  END IF;
  SELECT * INTO v FROM public.venues WHERE id=p_venue_id FOR SHARE;
  old_end:=s.term_end_at; new_end:=s.term_end_at+interval '7 days';
  UPDATE public.venue_subscriptions SET term_end_at=new_end,grace_ends_at=grace_ends_at+interval '7 days',
    state_version=state_version+1,updated_at=statement_timestamp() WHERE venue_id=p_venue_id;
  INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,before_state,after_state)
    VALUES(actor,'super_admin','subscription.trial.extended','venue_subscription',p_venue_id::text,operation,safe_reason,
      jsonb_build_object('term_end_at',old_end),jsonb_build_object('term_end_at',new_end,'extra_days',7));
  RETURN new_end;
END $$;

CREATE FUNCTION public.admin_create_refund_case(p_booking_id uuid,p_claimed_amount_minor bigint,p_reason text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE actor uuid:=auth.uid(); b public.bookings%ROWTYPE; payment public.booking_payments%ROWTYPE;
  owner_id uuid; amount_paid bigint; already_allocated bigint; safe_reason text; case_id uuid;
BEGIN
  IF actor IS NULL OR actor IS DISTINCT FROM app_private.current_actor_id() OR NOT app_private.is_super_admin()
     OR p_booking_id IS NULL OR p_claimed_amount_minor IS NULL OR p_claimed_amount_minor<=0
     OR p_reason IS NULL OR length(btrim(p_reason)) NOT BETWEEN 1 AND 500 THEN
    RAISE EXCEPTION 'super_admin_required_or_invalid_refund_case' USING ERRCODE='42501';
  END IF;
  safe_reason:=app_private.safe_admin_text(p_reason);
  SELECT * INTO b FROM public.bookings WHERE id=p_booking_id FOR UPDATE;
  IF NOT FOUND OR b.booking_kind<>'customer' OR b.customer_id IS NULL OR b.status NOT IN ('confirmed','cancelled') THEN
    RAISE EXCEPTION 'refund_booking_not_eligible' USING ERRCODE='55000';
  END IF;
  SELECT * INTO payment FROM public.booking_payments WHERE booking_id=b.id FOR SHARE;
  amount_paid:=coalesce(payment.verified_amount_minor,0);
  SELECT coalesce(sum(coalesce(approved_amount_minor,claimed_amount_minor)),0) INTO already_allocated
    FROM public.refund_cases WHERE booking_id=b.id AND status IN ('refund_owed','refund_sent','customer_confirmed','open','disputed');
  IF p_claimed_amount_minor>amount_paid-already_allocated THEN
    RAISE EXCEPTION 'refund_exceeds_unallocated_verified_payment' USING ERRCODE='22023';
  END IF;
  SELECT vm.user_id INTO owner_id FROM public.venue_memberships vm WHERE vm.venue_id=b.venue_id AND vm.revoked_at IS NULL
    AND (vm.active_until IS NULL OR vm.active_until>statement_timestamp()) ORDER BY vm.active_from DESC LIMIT 1;
  INSERT INTO public.refund_cases(booking_id,venue_id,customer_id,owner_user_id,currency_code,actual_paid_minor,
    claimed_amount_minor,status,reason,created_by)
  VALUES(b.id,b.venue_id,b.customer_id,owner_id,b.currency_code,amount_paid,p_claimed_amount_minor,'open',safe_reason,actor)
  RETURNING id INTO case_id;
  INSERT INTO public.notifications(recipient_user_id,recipient_role,booking_id,event_type,payload,dedupe_key)
    VALUES(b.customer_id,'customer',b.id,'refund_case_opened',jsonb_build_object('refund_case_id',case_id,'reason',safe_reason),
      'refund-case-opened:'||case_id::text)
    ON CONFLICT(recipient_user_id,dedupe_key) DO NOTHING;
  IF owner_id IS NOT NULL THEN
    INSERT INTO public.notifications(recipient_user_id,recipient_role,booking_id,event_type,payload,dedupe_key)
      VALUES(owner_id,'venue_admin',b.id,'refund_case_opened',jsonb_build_object('refund_case_id',case_id,'reason',safe_reason),
        'refund-case-opened-owner:'||case_id::text)
      ON CONFLICT(recipient_user_id,dedupe_key) DO NOTHING;
  END IF;
  INSERT INTO public.admin_notifications(category,event_type,entity_type,entity_id,title,detail,dedupe_key)
    VALUES('support','refund_case_opened','refund_case',case_id::text,'A refund case is waiting',safe_reason,'refund-case:'||case_id::text);
  INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,after_state)
    VALUES(actor,'super_admin','refund.case.opened','refund_case',case_id::text,gen_random_uuid(),safe_reason,
      jsonb_build_object('booking_id',b.id,'claimed_amount_minor',p_claimed_amount_minor,'currency_code',b.currency_code));
  RETURN case_id;
END $$;

CREATE FUNCTION public.admin_list_refund_cases()
RETURNS TABLE(case_id uuid,booking_id uuid,venue_id uuid,venue_name text,market_id text,currency_code text,
  customer_id uuid,customer_name text,owner_user_id uuid,owner_name text,actual_paid_minor bigint,
  claimed_amount_minor bigint,approved_amount_minor bigint,status text,reason text,decision_reason text,created_at timestamptz)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE actor uuid:=auth.uid();
BEGIN
  IF actor IS NULL OR actor IS DISTINCT FROM app_private.current_actor_id() OR NOT app_private.is_super_admin() THEN
    RAISE EXCEPTION 'super_admin_required' USING ERRCODE='42501';
  END IF;
  RETURN QUERY SELECT rc.id,rc.booking_id,rc.venue_id,v.display_name,b.market_id,rc.currency_code,rc.customer_id,
    coalesce(p.display_name,'Customer'),rc.owner_user_id,op.display_name,rc.actual_paid_minor,rc.claimed_amount_minor,
    rc.approved_amount_minor,rc.status,rc.reason,rc.decision_reason,rc.created_at
  FROM public.refund_cases rc JOIN public.bookings b ON b.id=rc.booking_id JOIN public.venues v ON v.id=rc.venue_id
  LEFT JOIN public.profiles p ON p.user_id=rc.customer_id LEFT JOIN public.profiles op ON op.user_id=rc.owner_user_id
  ORDER BY rc.created_at DESC LIMIT 200;
END $$;

CREATE FUNCTION public.admin_decide_refund_case(p_case_id uuid,p_decision text,p_approved_amount_minor bigint,p_reason text)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE actor uuid:=auth.uid(); rc public.refund_cases%ROWTYPE; safe_reason text; op uuid:=gen_random_uuid();
BEGIN
  IF actor IS NULL OR actor IS DISTINCT FROM app_private.current_actor_id() OR NOT app_private.is_super_admin()
     OR p_case_id IS NULL OR p_decision IS NULL OR p_decision NOT IN ('refund_owed','refund_not_owed') OR p_reason IS NULL
     OR length(btrim(p_reason)) NOT BETWEEN 1 AND 500 THEN
    RAISE EXCEPTION 'super_admin_required_or_invalid_refund_decision' USING ERRCODE='42501';
  END IF;
  safe_reason:=app_private.safe_admin_text(p_reason);
  SELECT * INTO rc FROM public.refund_cases WHERE id=p_case_id FOR UPDATE;
  IF NOT FOUND OR rc.status NOT IN ('open','disputed') THEN RAISE EXCEPTION 'refund_case_not_actionable' USING ERRCODE='55000'; END IF;
  IF p_decision='refund_owed' AND (p_approved_amount_minor IS NULL OR p_approved_amount_minor<=0
    OR p_approved_amount_minor>rc.claimed_amount_minor OR p_approved_amount_minor>rc.actual_paid_minor) THEN
    RAISE EXCEPTION 'approved_refund_amount_out_of_range' USING ERRCODE='22023';
  END IF;
  IF p_decision='refund_not_owed' AND p_approved_amount_minor IS NOT NULL AND p_approved_amount_minor<>0 THEN
    RAISE EXCEPTION 'non_refundable_case_amount_must_be_zero' USING ERRCODE='22023';
  END IF;
  UPDATE public.refund_cases SET status=p_decision,approved_amount_minor=coalesce(p_approved_amount_minor,0),
    decision_reason=safe_reason,decided_by=actor,decided_at=statement_timestamp(),updated_at=statement_timestamp()
    WHERE id=rc.id;
  INSERT INTO public.notifications(recipient_user_id,recipient_role,booking_id,event_type,payload,dedupe_key)
    VALUES(rc.customer_id,'customer',rc.booking_id,'refund_case_decided',jsonb_build_object('refund_case_id',rc.id,
      'status',p_decision,'amount_minor',coalesce(p_approved_amount_minor,0),'reason',safe_reason),
      'refund-case-decision:'||rc.id::text)
    ON CONFLICT(recipient_user_id,dedupe_key) DO UPDATE SET payload=EXCLUDED.payload,created_at=statement_timestamp(),read_at=NULL;
  IF rc.owner_user_id IS NOT NULL THEN
    INSERT INTO public.notifications(recipient_user_id,recipient_role,booking_id,event_type,payload,dedupe_key)
      VALUES(rc.owner_user_id,'venue_admin',rc.booking_id,'refund_case_decided',jsonb_build_object('refund_case_id',rc.id,
        'status',p_decision,'amount_minor',coalesce(p_approved_amount_minor,0),'reason',safe_reason),
        'refund-case-decision-owner:'||rc.id::text)
      ON CONFLICT(recipient_user_id,dedupe_key) DO UPDATE SET payload=EXCLUDED.payload,created_at=statement_timestamp(),read_at=NULL;
  END IF;
  INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,before_state,after_state)
    VALUES(actor,'super_admin','refund.case.decided','refund_case',rc.id::text,op,safe_reason,
      jsonb_build_object('status',rc.status),jsonb_build_object('status',p_decision,'approved_amount_minor',coalesce(p_approved_amount_minor,0)));
  RETURN p_decision;
END $$;

CREATE FUNCTION public.admin_open_booking_dispute(p_case_id uuid,p_reason text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE actor uuid:=auth.uid(); rc public.refund_cases%ROWTYPE; safe_reason text; dispute_id uuid;
BEGIN
  IF actor IS NULL OR actor IS DISTINCT FROM app_private.current_actor_id() OR NOT app_private.is_super_admin()
     OR p_case_id IS NULL OR p_reason IS NULL OR length(btrim(p_reason)) NOT BETWEEN 1 AND 500 THEN
    RAISE EXCEPTION 'super_admin_required_or_invalid_dispute' USING ERRCODE='42501';
  END IF;
  safe_reason:=app_private.safe_admin_text(p_reason);
  SELECT * INTO rc FROM public.refund_cases WHERE id=p_case_id FOR UPDATE;
  IF NOT FOUND OR rc.status NOT IN ('open','refund_owed','refund_not_owed') THEN
    RAISE EXCEPTION 'refund_case_not_disputable' USING ERRCODE='55000';
  END IF;
  INSERT INTO public.booking_disputes(refund_case_id,booking_id,customer_id,venue_id,owner_user_id,reason,opened_by)
    VALUES(rc.id,rc.booking_id,rc.customer_id,rc.venue_id,rc.owner_user_id,safe_reason,actor) RETURNING id INTO dispute_id;
  UPDATE public.refund_cases SET status='disputed',updated_at=statement_timestamp() WHERE id=rc.id;
  INSERT INTO public.notifications(recipient_user_id,recipient_role,booking_id,event_type,payload,dedupe_key)
    VALUES(rc.customer_id,'customer',rc.booking_id,'dispute_opened',jsonb_build_object('dispute_id',dispute_id,'reason',safe_reason),
      'dispute-opened:'||dispute_id::text)
    ON CONFLICT(recipient_user_id,dedupe_key) DO NOTHING;
  IF rc.owner_user_id IS NOT NULL THEN
    INSERT INTO public.notifications(recipient_user_id,recipient_role,booking_id,event_type,payload,dedupe_key)
      VALUES(rc.owner_user_id,'venue_admin',rc.booking_id,'dispute_opened',jsonb_build_object('dispute_id',dispute_id,'reason',safe_reason),
        'dispute-opened-owner:'||dispute_id::text)
      ON CONFLICT(recipient_user_id,dedupe_key) DO NOTHING;
  END IF;
  INSERT INTO public.admin_notifications(category,event_type,entity_type,entity_id,title,detail,dedupe_key)
    VALUES('support','booking_dispute_opened','booking_dispute',dispute_id::text,'A booking dispute is waiting',safe_reason,
      'dispute:'||dispute_id::text);
  INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,after_state)
    VALUES(actor,'super_admin','booking.dispute.opened','booking_dispute',dispute_id::text,gen_random_uuid(),safe_reason,
      jsonb_build_object('refund_case_id',rc.id,'booking_id',rc.booking_id));
  RETURN dispute_id;
END $$;

CREATE FUNCTION public.admin_list_booking_disputes()
RETURNS TABLE(dispute_id uuid,refund_case_id uuid,booking_id uuid,venue_name text,customer_name text,
  owner_name text,currency_code text,claimed_amount_minor bigint,status text,reason text,outcome text,
  decision_reason text,opened_at timestamptz)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE actor uuid:=auth.uid();
BEGIN
  IF actor IS NULL OR actor IS DISTINCT FROM app_private.current_actor_id() OR NOT app_private.is_super_admin() THEN
    RAISE EXCEPTION 'super_admin_required' USING ERRCODE='42501';
  END IF;
  RETURN QUERY SELECT d.id,d.refund_case_id,d.booking_id,v.display_name,cp.display_name,op.display_name,
    rc.currency_code,rc.claimed_amount_minor,d.status,d.reason,d.outcome,d.decision_reason,d.opened_at
  FROM public.booking_disputes d JOIN public.venues v ON v.id=d.venue_id
  JOIN public.refund_cases rc ON rc.id=d.refund_case_id
  LEFT JOIN public.profiles cp ON cp.user_id=d.customer_id LEFT JOIN public.profiles op ON op.user_id=d.owner_user_id
  ORDER BY d.opened_at DESC LIMIT 200;
END $$;

CREATE FUNCTION public.admin_resolve_booking_dispute(p_dispute_id uuid,p_outcome text,p_approved_amount_minor bigint,p_reason text)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE actor uuid:=auth.uid(); d public.booking_disputes%ROWTYPE; rc public.refund_cases%ROWTYPE;
  safe_reason text; op uuid:=gen_random_uuid();
BEGIN
  IF actor IS NULL OR actor IS DISTINCT FROM app_private.current_actor_id() OR NOT app_private.is_super_admin()
     OR p_dispute_id IS NULL OR p_outcome IS NULL OR p_outcome NOT IN ('refund_owed','refund_not_owed') OR p_reason IS NULL
     OR length(btrim(p_reason)) NOT BETWEEN 1 AND 500 THEN
    RAISE EXCEPTION 'super_admin_required_or_invalid_dispute_outcome' USING ERRCODE='42501';
  END IF;
  safe_reason:=app_private.safe_admin_text(p_reason);
  SELECT * INTO d FROM public.booking_disputes WHERE id=p_dispute_id FOR UPDATE;
  IF NOT FOUND OR d.status<>'open' THEN RAISE EXCEPTION 'dispute_not_actionable' USING ERRCODE='55000'; END IF;
  SELECT * INTO rc FROM public.refund_cases WHERE id=d.refund_case_id FOR UPDATE;
  IF p_outcome='refund_owed' AND (p_approved_amount_minor IS NULL OR p_approved_amount_minor<=0
    OR p_approved_amount_minor>rc.claimed_amount_minor OR p_approved_amount_minor>rc.actual_paid_minor) THEN
    RAISE EXCEPTION 'approved_refund_amount_out_of_range' USING ERRCODE='22023';
  END IF;
  IF p_outcome='refund_not_owed' AND p_approved_amount_minor IS NOT NULL AND p_approved_amount_minor<>0 THEN
    RAISE EXCEPTION 'non_refundable_case_amount_must_be_zero' USING ERRCODE='22023';
  END IF;
  UPDATE public.booking_disputes SET status='resolved',outcome=p_outcome,decision_reason=safe_reason,
    resolved_by=actor,resolved_at=statement_timestamp() WHERE id=d.id;
  UPDATE public.refund_cases SET status=p_outcome,approved_amount_minor=coalesce(p_approved_amount_minor,0),
    decision_reason=safe_reason,decided_by=actor,decided_at=statement_timestamp(),updated_at=statement_timestamp() WHERE id=rc.id;
  INSERT INTO public.notifications(recipient_user_id,recipient_role,booking_id,event_type,payload,dedupe_key)
    VALUES(d.customer_id,'customer',d.booking_id,'dispute_resolved',jsonb_build_object('dispute_id',d.id,
      'outcome',p_outcome,'amount_minor',coalesce(p_approved_amount_minor,0),'reason',safe_reason),
      'dispute-resolved:'||d.id::text)
    ON CONFLICT(recipient_user_id,dedupe_key) DO NOTHING;
  IF d.owner_user_id IS NOT NULL THEN
    INSERT INTO public.notifications(recipient_user_id,recipient_role,booking_id,event_type,payload,dedupe_key)
      VALUES(d.owner_user_id,'venue_admin',d.booking_id,'dispute_resolved',jsonb_build_object('dispute_id',d.id,
        'outcome',p_outcome,'amount_minor',coalesce(p_approved_amount_minor,0),'reason',safe_reason),
        'dispute-resolved-owner:'||d.id::text)
      ON CONFLICT(recipient_user_id,dedupe_key) DO NOTHING;
  END IF;
  INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,before_state,after_state)
    VALUES(actor,'super_admin','booking.dispute.resolved','booking_dispute',d.id::text,op,safe_reason,
      jsonb_build_object('status',d.status),jsonb_build_object('status','resolved','outcome',p_outcome,
        'approved_amount_minor',coalesce(p_approved_amount_minor,0)));
  RETURN p_outcome;
END $$;

CREATE FUNCTION public.admin_list_reviews()
RETURNS TABLE(review_id uuid,booking_id uuid,venue_id uuid,venue_name text,customer_name text,rating smallint,
  review_text text,visibility_status text,moderation_reason text,created_at timestamptz)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE actor uuid:=auth.uid();
BEGIN
  IF actor IS NULL OR actor IS DISTINCT FROM app_private.current_actor_id() OR NOT app_private.is_super_admin() THEN
    RAISE EXCEPTION 'super_admin_required' USING ERRCODE='42501';
  END IF;
  RETURN QUERY SELECT r.id,r.booking_id,r.venue_id,v.display_name,coalesce(p.display_name,'Customer'),r.rating,
    r.review_text,r.visibility_status,r.moderation_reason,r.created_at
  FROM public.venue_reviews r JOIN public.venues v ON v.id=r.venue_id
  LEFT JOIN public.profiles p ON p.user_id=r.customer_id ORDER BY r.created_at DESC LIMIT 200;
END $$;

CREATE FUNCTION public.admin_set_review_visibility(p_review_id uuid,p_visible boolean,p_reason text)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE actor uuid:=auth.uid(); r public.venue_reviews%ROWTYPE; safe_reason text; next_status text; op uuid:=gen_random_uuid();
BEGIN
  IF actor IS NULL OR actor IS DISTINCT FROM app_private.current_actor_id() OR NOT app_private.is_super_admin()
     OR p_review_id IS NULL OR p_visible IS NULL OR p_reason IS NULL OR length(btrim(p_reason)) NOT BETWEEN 1 AND 500 THEN
    RAISE EXCEPTION 'super_admin_required_or_invalid_review_decision' USING ERRCODE='42501';
  END IF;
  safe_reason:=app_private.safe_admin_text(p_reason); next_status:=CASE WHEN p_visible THEN 'visible' ELSE 'hidden' END;
  SELECT * INTO r FROM public.venue_reviews WHERE id=p_review_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'review_not_found' USING ERRCODE='55000'; END IF;
  UPDATE public.venue_reviews SET visibility_status=next_status,moderation_reason=safe_reason,
    moderated_by=actor,moderated_at=statement_timestamp() WHERE id=r.id;
  INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,before_state,after_state)
    VALUES(actor,'super_admin',CASE WHEN p_visible THEN 'review.shown' ELSE 'review.hidden' END,
      'venue_review',r.id::text,op,safe_reason,jsonb_build_object('visibility_status',r.visibility_status),
      jsonb_build_object('visibility_status',next_status));
  RETURN next_status;
END $$;

CREATE FUNCTION public.customer_submit_venue_review(p_booking_id uuid,p_rating smallint,p_review_text text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE actor uuid:=auth.uid(); b public.bookings%ROWTYPE; review_id uuid;
BEGIN
  IF actor IS NULL OR actor IS DISTINCT FROM app_private.current_actor_id() OR NOT app_private.is_active_customer_session()
     OR p_booking_id IS NULL OR p_rating IS NULL OR p_rating NOT BETWEEN 1 AND 5 OR p_review_text IS NULL
     OR length(btrim(p_review_text)) NOT BETWEEN 1 AND 2000 THEN
    RAISE EXCEPTION 'active_customer_required_or_invalid_review' USING ERRCODE='42501';
  END IF;
  SELECT * INTO b FROM public.bookings WHERE id=p_booking_id AND customer_id=actor AND booking_kind='customer'
    AND status='confirmed' AND slot_end<=statement_timestamp() FOR SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'completed_customer_booking_required' USING ERRCODE='55000'; END IF;
  INSERT INTO public.venue_reviews(booking_id,venue_id,customer_id,rating,review_text)
    VALUES(b.id,b.venue_id,actor,p_rating,btrim(p_review_text)) RETURNING id INTO review_id;
  RETURN review_id;
END $$;

CREATE FUNCTION public.admin_list_notifications(p_limit integer DEFAULT 100)
RETURNS TABLE(notification_id uuid,category text,event_type text,entity_type text,entity_id text,
  title text,detail text,created_at timestamptz,read_at timestamptz)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE actor uuid:=auth.uid();
BEGIN
  IF actor IS NULL OR actor IS DISTINCT FROM app_private.current_actor_id() OR NOT app_private.is_super_admin() THEN
    RAISE EXCEPTION 'super_admin_required' USING ERRCODE='42501';
  END IF;
  RETURN QUERY SELECT n.id,n.category,n.event_type,n.entity_type,n.entity_id,n.title,n.detail,n.created_at,n.read_at
    FROM public.admin_notifications n ORDER BY n.created_at DESC LIMIT greatest(1,least(coalesce(p_limit,100),200));
END $$;

CREATE FUNCTION public.admin_mark_notification_read(p_notification_id uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE actor uuid:=auth.uid();
BEGIN
  IF actor IS NULL OR actor IS DISTINCT FROM app_private.current_actor_id() OR NOT app_private.is_super_admin()
     OR p_notification_id IS NULL THEN RAISE EXCEPTION 'super_admin_required' USING ERRCODE='42501'; END IF;
  UPDATE public.admin_notifications SET read_at=coalesce(read_at,statement_timestamp()) WHERE id=p_notification_id;
  RETURN FOUND;
END $$;

CREATE FUNCTION public.admin_list_audit_events(p_limit integer DEFAULT 100)
RETURNS TABLE(event_id bigint,action text,entity_type text,reason text,created_at timestamptz,category text)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE actor uuid:=auth.uid();
BEGIN
  IF actor IS NULL OR actor IS DISTINCT FROM app_private.current_actor_id() OR NOT app_private.is_super_admin() THEN
    RAISE EXCEPTION 'super_admin_required' USING ERRCODE='42501';
  END IF;
  RETURN QUERY SELECT a.id,a.action,a.entity_type,app_private.safe_admin_text(a.reason),a.created_at,
    CASE WHEN a.action ~* '(subscription|payment|refund|booking)' THEN 'money'
      WHEN a.action ~* '(review|dispute|support)' THEN 'support'
      WHEN a.action ~* '(application)' THEN 'applications'
      WHEN a.action ~* '(venue|field)' THEN 'fields' ELSE 'security' END
  FROM public.audit_events a ORDER BY a.created_at DESC,a.id DESC
  LIMIT greatest(1,least(coalesce(p_limit,100),200));
END $$;

CREATE VIEW public.admin_market_booking_analytics WITH (security_invoker=true) AS
SELECT b.market_id,b.currency_code,count(*)::bigint AS booking_count,
  count(*) FILTER (WHERE b.status='confirmed')::bigint AS confirmed_count,
  count(*) FILTER (WHERE b.status='cancelled')::bigint AS cancelled_count,
  coalesce(sum(b.price_minor) FILTER (WHERE b.status='confirmed'),0)::bigint AS confirmed_booking_value_minor,
  coalesce(sum(p.verified_amount_minor) FILTER (WHERE p.verified_amount_minor IS NOT NULL),0)::bigint AS verified_incoming_minor
FROM public.bookings b LEFT JOIN public.booking_payments p ON p.booking_id=b.id
GROUP BY b.market_id,b.currency_code;

CREATE VIEW public.admin_market_subscription_analytics WITH (security_invoker=true) AS
WITH subscription_totals AS (
  SELECT v.market_id,s.currency_code,count(*)::bigint AS subscription_count,
    count(*) FILTER (WHERE s.trial_started_at IS NOT NULL AND s.term_end_at>statement_timestamp())::bigint AS active_trial_count,
    count(*) FILTER (WHERE s.term_end_at>statement_timestamp() AND s.trial_started_at IS NULL)::bigint AS paid_subscription_count,
    coalesce(sum(s.monthly_price_minor) FILTER (WHERE s.term_end_at>statement_timestamp() AND s.trial_started_at IS NULL),0)::bigint AS active_monthly_value_minor
  FROM public.venues v JOIN public.venue_subscriptions s ON s.venue_id=v.id GROUP BY v.market_id,s.currency_code
), payment_totals AS (
  SELECT v.market_id,p.currency_code,coalesce(sum(p.amount_minor),0)::bigint AS received_this_month_minor
  FROM public.venue_subscription_payments p JOIN public.venues v ON v.id=p.venue_id
  WHERE p.verified_at>=date_trunc('month',statement_timestamp()) GROUP BY v.market_id,p.currency_code
)
SELECT s.market_id,s.currency_code,s.subscription_count,s.active_trial_count,s.paid_subscription_count,
  s.active_monthly_value_minor,coalesce(p.received_this_month_minor,0)::bigint AS received_this_month_minor
FROM subscription_totals s LEFT JOIN payment_totals p USING(market_id,currency_code);

GRANT SELECT ON public.admin_market_booking_analytics,public.admin_market_subscription_analytics TO authenticated;

REVOKE ALL ON FUNCTION public.admin_list_bookings(text,integer) FROM PUBLIC,anon,service_role;
REVOKE ALL ON FUNCTION public.admin_decide_booking(uuid,text,text) FROM PUBLIC,anon,service_role;
REVOKE ALL ON FUNCTION public.admin_list_customers(text,integer) FROM PUBLIC,anon,service_role;
REVOKE ALL ON FUNCTION public.admin_set_customer_suspension(uuid,boolean,text) FROM PUBLIC,anon,service_role;
REVOKE ALL ON FUNCTION public.admin_list_subscriptions() FROM PUBLIC,anon,service_role;
REVOKE ALL ON FUNCTION public.admin_extend_trial(uuid,text) FROM PUBLIC,anon,service_role;
REVOKE ALL ON FUNCTION public.admin_create_refund_case(uuid,bigint,text) FROM PUBLIC,anon,service_role;
REVOKE ALL ON FUNCTION public.admin_list_refund_cases() FROM PUBLIC,anon,service_role;
REVOKE ALL ON FUNCTION public.admin_decide_refund_case(uuid,text,bigint,text) FROM PUBLIC,anon,service_role;
REVOKE ALL ON FUNCTION public.admin_open_booking_dispute(uuid,text) FROM PUBLIC,anon,service_role;
REVOKE ALL ON FUNCTION public.admin_list_booking_disputes() FROM PUBLIC,anon,service_role;
REVOKE ALL ON FUNCTION public.admin_resolve_booking_dispute(uuid,text,bigint,text) FROM PUBLIC,anon,service_role;
REVOKE ALL ON FUNCTION public.admin_list_reviews() FROM PUBLIC,anon,service_role;
REVOKE ALL ON FUNCTION public.admin_set_review_visibility(uuid,boolean,text) FROM PUBLIC,anon,service_role;
REVOKE ALL ON FUNCTION public.customer_submit_venue_review(uuid,smallint,text) FROM PUBLIC,anon,service_role;
REVOKE ALL ON FUNCTION public.admin_list_notifications(integer) FROM PUBLIC,anon,service_role;
REVOKE ALL ON FUNCTION public.admin_mark_notification_read(uuid) FROM PUBLIC,anon,service_role;
REVOKE ALL ON FUNCTION public.admin_list_audit_events(integer) FROM PUBLIC,anon,service_role;

GRANT EXECUTE ON FUNCTION public.admin_list_bookings(text,integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_decide_booking(uuid,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_list_customers(text,integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_set_customer_suspension(uuid,boolean,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_list_subscriptions() TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_extend_trial(uuid,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_create_refund_case(uuid,bigint,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_list_refund_cases() TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_decide_refund_case(uuid,text,bigint,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_open_booking_dispute(uuid,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_list_booking_disputes() TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_resolve_booking_dispute(uuid,text,bigint,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_list_reviews() TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_set_review_visibility(uuid,boolean,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.customer_submit_venue_review(uuid,smallint,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_list_notifications(integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_mark_notification_read(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_list_audit_events(integer) TO authenticated;

NOTIFY pgrst,'reload schema';

DO $$
DECLARE required_admin_functions regprocedure[] := ARRAY[
  'public.admin_list_bookings(text,integer)'::regprocedure,
  'public.admin_decide_booking(uuid,text,text)'::regprocedure,
  'public.admin_list_customers(text,integer)'::regprocedure,
  'public.admin_set_customer_suspension(uuid,boolean,text)'::regprocedure,
  'public.admin_list_subscriptions()'::regprocedure,
  'public.admin_extend_trial(uuid,text)'::regprocedure,
  'public.admin_create_refund_case(uuid,bigint,text)'::regprocedure,
  'public.admin_list_refund_cases()'::regprocedure,
  'public.admin_decide_refund_case(uuid,text,bigint,text)'::regprocedure,
  'public.admin_open_booking_dispute(uuid,text)'::regprocedure,
  'public.admin_list_booking_disputes()'::regprocedure,
  'public.admin_resolve_booking_dispute(uuid,text,bigint,text)'::regprocedure,
  'public.admin_list_reviews()'::regprocedure,
  'public.admin_set_review_visibility(uuid,boolean,text)'::regprocedure,
  'public.admin_list_notifications(integer)'::regprocedure,
  'public.admin_mark_notification_read(uuid)'::regprocedure,
  'public.admin_list_audit_events(integer)'::regprocedure
];
admin_mutation_functions regprocedure[] := ARRAY[
  'public.admin_decide_booking(uuid,text,text)'::regprocedure,
  'public.admin_set_customer_suspension(uuid,boolean,text)'::regprocedure,
  'public.admin_extend_trial(uuid,text)'::regprocedure,
  'public.admin_create_refund_case(uuid,bigint,text)'::regprocedure,
  'public.admin_decide_refund_case(uuid,text,bigint,text)'::regprocedure,
  'public.admin_open_booking_dispute(uuid,text)'::regprocedure,
  'public.admin_resolve_booking_dispute(uuid,text,bigint,text)'::regprocedure,
  'public.admin_set_review_visibility(uuid,boolean,text)'::regprocedure
];
all_new_functions regprocedure[] := required_admin_functions || admin_mutation_functions || ARRAY[
  'public.customer_submit_venue_review(uuid,smallint,text)'::regprocedure,
  'app_private.safe_admin_text(text)'::regprocedure,
  'app_private.queue_booking_admin_notification()'::regprocedure,
  'app_private.queue_application_admin_notification()'::regprocedure,
  'app_private.queue_subscription_proof_admin_notification()'::regprocedure
];
BEGIN
  IF EXISTS (
    SELECT 1 FROM unnest(all_new_functions) f(oid)
    JOIN pg_proc p ON p.oid=f.oid
    WHERE p.proconfig IS NULL OR array_to_string(p.proconfig,',') NOT LIKE '%search_path%'
       OR has_function_privilege('anon',p.oid,'EXECUTE')
       OR EXISTS (SELECT 1 FROM aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a
         WHERE a.grantee=0 AND a.privilege_type='EXECUTE')
  ) THEN
    RAISE EXCEPTION 'A new function has no fixed search_path or remains executable by anon/PUBLIC';
  END IF;
  IF EXISTS (
    SELECT 1 FROM unnest(required_admin_functions) f(oid) JOIN pg_proc p ON p.oid=f.oid
    WHERE position('auth.uid()' IN pg_get_functiondef(p.oid))=0
       OR position('is_super_admin()' IN pg_get_functiondef(p.oid))=0
  ) THEN
    RAISE EXCEPTION 'A Super Admin RPC is missing auth.uid() or the Super Admin authorization check';
  END IF;
  IF EXISTS (
    SELECT 1 FROM unnest(admin_mutation_functions) f(oid) JOIN pg_proc p ON p.oid=f.oid
    WHERE position('audit_events' IN pg_get_functiondef(p.oid))=0
  ) THEN
    RAISE EXCEPTION 'A Super Admin mutation is missing its in-transaction audit write';
  END IF;
  IF EXISTS (
    SELECT 1 FROM unnest(ARRAY['public.customer_suspensions'::regclass,'public.refund_cases'::regclass,
      'public.booking_disputes'::regclass,'public.venue_reviews'::regclass,'public.admin_notifications'::regclass]) r(oid)
    JOIN pg_class c ON c.oid=r.oid WHERE NOT c.relrowsecurity
  ) THEN
    RAISE EXCEPTION 'A new exposed table is missing row-level security';
  END IF;
  IF app_private.safe_admin_text('password hunter2 token=abc123 user@example.com') ~* '(hunter2|abc123|user@example\.com)' THEN
    RAISE EXCEPTION 'Audit text redaction self-check failed';
  END IF;
END;
$$;
