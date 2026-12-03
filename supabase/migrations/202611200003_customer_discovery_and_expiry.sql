-- Public descriptive data is separate from private owner/payment information.
-- No client can approve media, subscriptions or enable checkout.
CREATE TABLE public.venue_public_details (
  venue_id uuid PRIMARY KEY REFERENCES public.venues(id) ON DELETE CASCADE,
  description text CHECK(length(description)<=3000),
  public_address text CHECK(length(public_address)<=500),
  features text[] NOT NULL DEFAULT '{}' CHECK(cardinality(features)<=16),
  cover_photo_url text CHECK(cover_photo_url IS NULL OR cover_photo_url ~ '^https://'),
  media_verified_at timestamptz,
  media_evidence_ref text,
  CHECK(cover_photo_url IS NULL OR (media_verified_at IS NOT NULL AND media_evidence_ref IS NOT NULL AND length(btrim(media_evidence_ref))>0))
);
ALTER TABLE public.venue_public_details ENABLE ROW LEVEL SECURITY;
CREATE POLICY public_field_details ON public.venue_public_details FOR SELECT TO anon,authenticated USING (
 EXISTS(SELECT 1 FROM public.venues v JOIN public.markets m ON m.id=v.market_id JOIN public.cities c ON c.id=v.city_id AND c.market_id=v.market_id
 WHERE v.id=venue_id AND v.publication_status='published' AND m.is_enabled AND c.is_enabled)
);
REVOKE ALL ON public.venue_public_details FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.venue_public_details TO anon,authenticated;

-- Terms must be established by a trusted future subscription workflow. No
-- default trial or entitlement is invented for existing fields.
CREATE TABLE public.venue_subscriptions (
 venue_id uuid PRIMARY KEY REFERENCES public.venues(id) ON DELETE RESTRICT,
 trial_started_at timestamptz,
 term_start_at timestamptz NOT NULL,
 term_end_at timestamptz NOT NULL,
 grace_ends_at timestamptz NOT NULL,
 state_version bigint NOT NULL DEFAULT 1 CHECK(state_version>0),
 CHECK(term_end_at>term_start_at),
 CHECK(grace_ends_at=term_end_at+interval '3 days')
);
ALTER TABLE public.venue_subscriptions ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.venue_subscriptions FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.customer_booking_readiness(p_venue uuid)
RETURNS TABLE(phone_verified boolean,subscription_eligible boolean,payment_destination_ready boolean,receipt_scanning_ready boolean,checkout_enabled boolean)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $$
 SELECT EXISTS(SELECT 1 FROM auth.users u WHERE u.id=app_private.current_actor_id() AND u.phone_confirmed_at IS NOT NULL AND app_private.current_session_is_active('customer')),
 EXISTS(SELECT 1 FROM public.venue_subscriptions s JOIN public.venues v ON v.id=s.venue_id JOIN public.markets m ON m.id=v.market_id JOIN public.cities c ON c.id=v.city_id AND c.market_id=v.market_id
 WHERE s.venue_id=p_venue AND s.term_start_at<=statement_timestamp() AND s.grace_ends_at>statement_timestamp() AND v.publication_status='published' AND m.is_enabled AND c.is_enabled),
 false,false,false;
$$;
REVOKE ALL ON FUNCTION public.customer_booking_readiness(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.customer_booking_readiness(uuid) TO anon,authenticated;

CREATE OR REPLACE FUNCTION public.browse_venue_slots(p_venue uuid,p_day date)
RETURNS TABLE(slot_start timestamptz,available boolean) LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,public AS $$
 SELECT x.slot, NOT EXISTS(SELECT 1 FROM public.venue_slot_blocks bl WHERE bl.venue_id=v.id AND bl.slot_start=x.slot)
 AND NOT EXISTS(SELECT 1 FROM public.booking_slot_claims c JOIN public.bookings b ON b.id=c.booking_id WHERE c.venue_id=v.id AND c.slot_start=x.slot AND (b.status NOT IN ('hold','receipt_retry') OR b.hold_expires_at>statement_timestamp()))
 FROM public.venues v JOIN public.markets m ON m.id=v.market_id AND m.is_enabled
 JOIN public.cities city ON city.id=v.city_id AND city.market_id=v.market_id AND city.is_enabled
 JOIN public.venue_weekly_hours h ON h.venue_id=v.id AND h.weekday=extract(dow FROM p_day)::smallint
 CROSS JOIN LATERAL generate_series((p_day+h.opens_at) AT TIME ZONE m.timezone_name,
 (p_day+h.closes_at) AT TIME ZONE m.timezone_name - interval '1 hour',interval '1 hour') x(slot)
 WHERE v.id=p_venue AND v.publication_status='published' AND x.slot>=statement_timestamp()+interval '30 minutes'
 AND p_day<=(statement_timestamp() AT TIME ZONE m.timezone_name)::date+14;
$$;

-- Built-in pg_cron adds no service or credentials. Isolated PostgreSQL tests
-- without the extension skip this block; hosted job execution is verified separately.
DO $$ BEGIN
 IF EXISTS(SELECT 1 FROM pg_available_extensions WHERE name='pg_cron') THEN
   CREATE EXTENSION IF NOT EXISTS pg_cron WITH SCHEMA pg_catalog;
   IF EXISTS(SELECT 1 FROM cron.job WHERE jobname='saha-expire-booking-holds' AND command<>'SELECT public.expire_booking_holds();') THEN
     RAISE EXCEPTION 'Unexpected existing SAHA expiry job; refusing to replace it';
   END IF;
   PERFORM cron.schedule('saha-expire-booking-holds','* * * * *','SELECT public.expire_booking_holds();');
 ELSE
   RAISE NOTICE 'pg_cron unavailable locally; periodic worker requires hosted verification';
 END IF;
END $$;
NOTIFY pgrst,'reload schema';
