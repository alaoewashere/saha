BEGIN;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"f1000000-0000-4000-8000-000000000001","role":"authenticated","session_id":"f5000000-0000-4000-8000-000000000001","aal":"aal1"}',true);
SELECT public.owner_create_manual_booking('f3000000-0000-4000-8000-000000000001',date_trunc('day',now()+interval '2 days')+interval '12 hours','Concurrent test',NULL,gen_random_uuid());
COMMIT;
