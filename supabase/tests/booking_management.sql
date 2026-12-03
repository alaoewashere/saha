-- Isolated PostgreSQL fixture only. All synthetic rows roll back.
BEGIN;
INSERT INTO auth.users(id) VALUES('e1000000-0000-4000-8000-000000000001');
INSERT INTO public.cities(id,market_id,name) VALUES('e2000000-0000-4000-8000-000000000001','IQ','Booking Test');
INSERT INTO public.venues(id,market_id,city_id,display_name,publication_status,hourly_price_minor) VALUES('e3000000-0000-4000-8000-000000000001','IQ','e2000000-0000-4000-8000-000000000001','Booking Test','published',30000);
INSERT INTO public.bookings(id,venue_id,created_by,booking_kind,status,slot_start,slot_end,currency_code,amount_due_minor,payment_choice,customer_label)
VALUES('e4000000-0000-4000-8000-000000000001','e3000000-0000-4000-8000-000000000001','e1000000-0000-4000-8000-000000000001','manual','manual_confirmed','2026-12-01T12:00Z','2026-12-01T13:00Z','IQD',30000,'manual_offline','Test');
INSERT INTO public.booking_slot_claims VALUES('e3000000-0000-4000-8000-000000000001','2026-12-01T12:00Z','e4000000-0000-4000-8000-000000000001',now());
DO $$ BEGIN
 BEGIN
 INSERT INTO public.booking_slot_claims VALUES('e3000000-0000-4000-8000-000000000001','2026-12-01T12:00Z','e4000000-0000-4000-8000-000000000001',now());
 RAISE EXCEPTION 'duplicate slot accepted';
 EXCEPTION WHEN unique_violation THEN NULL; END;
 IF has_table_privilege('authenticated','public.bookings','INSERT') OR has_function_privilege('anon','public.owner_create_manual_booking(uuid,timestamptz,text,text,uuid)','EXECUTE') THEN RAISE EXCEPTION 'write exposure'; END IF;
END $$;
SET LOCAL ROLE authenticated;
DO $$ BEGIN
 IF EXISTS(SELECT 1 FROM public.bookings) THEN RAISE EXCEPTION 'unrelated user read booking'; END IF;
 BEGIN PERFORM public.owner_block_slot('e3000000-0000-4000-8000-000000000001','2026-12-01T13:00Z','test'); RAISE EXCEPTION 'unrelated user blocked slot'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $$;
RESET ROLE;
ROLLBACK;
