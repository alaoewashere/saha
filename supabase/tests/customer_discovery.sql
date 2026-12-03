BEGIN;
INSERT INTO public.cities(id,market_id,name) VALUES('c2000000-0000-4000-8000-000000000001','TR','Discovery test');
INSERT INTO public.venues(id,market_id,city_id,display_name,publication_status) VALUES
('c3000000-0000-4000-8000-000000000001','TR','c2000000-0000-4000-8000-000000000001','Published','published'),
('c3000000-0000-4000-8000-000000000002','TR','c2000000-0000-4000-8000-000000000001','Private draft','draft');
INSERT INTO public.venue_public_details(venue_id,description) SELECT id,'Test details' FROM public.venues WHERE id::text LIKE 'c3000000%';
INSERT INTO public.venue_subscriptions(venue_id,term_start_at,term_end_at,grace_ends_at) VALUES('c3000000-0000-4000-8000-000000000001',now()-interval '1 day',now()+interval '1 day',now()+interval '4 days');
DO $$ BEGIN
 BEGIN UPDATE public.venue_public_details SET cover_photo_url='https://example.invalid/unverified.jpg' WHERE venue_id='c3000000-0000-4000-8000-000000000001'; RAISE EXCEPTION 'unverified photo accepted'; EXCEPTION WHEN check_violation THEN NULL; END;
END $$;
SET LOCAL ROLE anon;
DO $$ DECLARE r record; BEGIN
 IF (SELECT count(*) FROM public.venue_public_details WHERE venue_id::text LIKE 'c3000000%')<>1 THEN RAISE EXCEPTION 'draft leaked'; END IF;
 SELECT * INTO r FROM public.customer_booking_readiness('c3000000-0000-4000-8000-000000000001');
 IF r.phone_verified OR NOT r.subscription_eligible OR r.checkout_enabled OR r.payment_destination_ready OR r.receipt_scanning_ready THEN RAISE EXCEPTION 'unsafe readiness'; END IF;
 BEGIN INSERT INTO public.venue_public_details(venue_id) VALUES('c3000000-0000-4000-8000-000000000003'); RAISE EXCEPTION 'anonymous metadata write'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 BEGIN PERFORM * FROM public.venue_subscriptions; RAISE EXCEPTION 'subscription details exposed'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $$;
RESET ROLE;
UPDATE public.cities SET is_enabled=false WHERE id='c2000000-0000-4000-8000-000000000001';
SET LOCAL ROLE anon;
DO $$ BEGIN IF EXISTS(SELECT 1 FROM public.venue_public_details WHERE venue_id::text LIKE 'c3000000%') THEN RAISE EXCEPTION 'disabled city leaked'; END IF; END $$;
RESET ROLE;
ROLLBACK;
