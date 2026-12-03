-- Explicit synthetic discovery data. Never a real field or payment destination.
DO $$ BEGIN
 IF EXISTS(SELECT 1 FROM public.venues WHERE id IN ('d9300000-0000-4000-8000-000000000001','d9300000-0000-4000-8000-000000000002') AND display_name NOT LIKE '[DEV TEST] Customer discovery%') THEN RAISE EXCEPTION 'Synthetic identifier collision'; END IF;
 IF EXISTS(SELECT 1 FROM public.cities WHERE id IN ('d9200000-0000-4000-8000-000000000001','d9200000-0000-4000-8000-000000000002') AND name<>'[DEV TEST] Discovery city') THEN RAISE EXCEPTION 'Synthetic city identifier collision'; END IF;
END $$;
INSERT INTO public.cities(id,market_id,name) VALUES('d9200000-0000-4000-8000-000000000001','IQ','[DEV TEST] Discovery city'),('d9200000-0000-4000-8000-000000000002','TR','[DEV TEST] Discovery city') ON CONFLICT(id) DO NOTHING;
INSERT INTO public.venues(id,market_id,city_id,display_name,publication_status,hourly_price_minor) VALUES
('d9300000-0000-4000-8000-000000000001','IQ','d9200000-0000-4000-8000-000000000001','[DEV TEST] Customer discovery IQ','published',10000),
('d9300000-0000-4000-8000-000000000002','TR','d9200000-0000-4000-8000-000000000002','[DEV TEST] Customer discovery TR','published',150000) ON CONFLICT(id) DO NOTHING;
INSERT INTO public.venue_public_details(venue_id,description,public_address) SELECT id,'Synthetic Development fixture only. Not a real field. Checkout is disabled.','No real physical address; Development test only.' FROM public.venues WHERE id IN ('d9300000-0000-4000-8000-000000000001','d9300000-0000-4000-8000-000000000002') ON CONFLICT(venue_id) DO NOTHING;
INSERT INTO public.venue_weekly_hours(venue_id,weekday,opens_at,closes_at) SELECT v.id,day,'08:00','23:00' FROM public.venues v CROSS JOIN generate_series(0,6) day WHERE v.id IN ('d9300000-0000-4000-8000-000000000001','d9300000-0000-4000-8000-000000000002') ON CONFLICT(venue_id,weekday) DO NOTHING;
