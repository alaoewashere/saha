INSERT INTO auth.users(id) VALUES('f1000000-0000-4000-8000-000000000001');
INSERT INTO public.cities(id,market_id,name) VALUES('f2000000-0000-4000-8000-000000000001','IQ','Concurrency Test');
INSERT INTO public.venues(id,market_id,city_id,display_name,publication_status,hourly_price_minor) VALUES('f3000000-0000-4000-8000-000000000001','IQ','f2000000-0000-4000-8000-000000000001','Concurrency Test','published',30000);
INSERT INTO public.venue_memberships(user_id,venue_id,role,grant_reason) VALUES('f1000000-0000-4000-8000-000000000001','f3000000-0000-4000-8000-000000000001','venue_admin','isolated concurrency fixture');
INSERT INTO auth.sessions(id,user_id) VALUES('f5000000-0000-4000-8000-000000000001','f1000000-0000-4000-8000-000000000001');
INSERT INTO app_private.session_activity(session_id,user_id,role,issued_at,last_seen_at) VALUES('f5000000-0000-4000-8000-000000000001','f1000000-0000-4000-8000-000000000001','venue_admin',now(),now());
INSERT INTO public.venue_weekly_hours(venue_id,weekday,opens_at,closes_at) SELECT 'f3000000-0000-4000-8000-000000000001',d,'00:00','23:00' FROM generate_series(0,6) d;
