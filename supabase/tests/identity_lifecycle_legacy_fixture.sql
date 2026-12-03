-- Run after the Phase 1 baseline migrations but immediately before
-- 202611200001_audited_identity_lifecycle.sql in a disposable PG17 database.
-- These rows intentionally create their original audit evidence through the
-- existing production triggers; they are used to exercise migration backfill.
BEGIN;

INSERT INTO auth.users(id, aud, role, email, encrypted_password, email_confirmed_at)
VALUES
  ('d1000000-0000-4000-8000-000000000001', 'authenticated', 'authenticated', 'legacy-active-admin@saha.test', '', now()),
  ('d1000000-0000-4000-8000-000000000006', 'authenticated', 'authenticated', 'legacy-revoked-admin@saha.test', '', now());

INSERT INTO public.platform_roles(user_id, role, grant_reason)
VALUES ('d1000000-0000-4000-8000-000000000006', 'super_admin', 'legacy revoked admin grant');

UPDATE public.platform_roles
SET revoked_at = statement_timestamp(),
    revoked_by = 'd1000000-0000-4000-8000-000000000001',
    revoke_reason = 'legacy admin revocation'
WHERE user_id = 'd1000000-0000-4000-8000-000000000006'
  AND revoked_at IS NULL;

INSERT INTO public.platform_roles(user_id, role, grant_reason)
VALUES ('d1000000-0000-4000-8000-000000000001', 'super_admin', 'legacy active admin grant');

COMMIT;
