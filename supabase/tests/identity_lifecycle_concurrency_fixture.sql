-- Seed after identity_lifecycle.sql has rolled back, before the local
-- identity_lifecycle_concurrency.sh test. Run only in disposable PG17.
BEGIN;

INSERT INTO auth.users(id, aud, role, email, encrypted_password, email_confirmed_at)
VALUES
  ('c8100000-0000-4000-8000-000000000002', 'authenticated', 'authenticated', 'concurrency-successor-a@saha.test', '', now()),
  ('c8100000-0000-4000-8000-000000000003', 'authenticated', 'authenticated', 'concurrency-successor-b@saha.test', '', now());
INSERT INTO auth.mfa_factors(id, user_id, factor_type, status)
VALUES
  ('c8200000-0000-4000-8000-000000000002', 'c8100000-0000-4000-8000-000000000002', 'totp', 'verified'),
  ('c8200000-0000-4000-8000-000000000003', 'c8100000-0000-4000-8000-000000000003', 'totp', 'verified');
INSERT INTO auth.sessions(id, user_id, factor_id, created_at)
VALUES
  ('c8300000-0000-4000-8000-000000000002', 'c8100000-0000-4000-8000-000000000002', 'c8200000-0000-4000-8000-000000000002', now()),
  ('c8300000-0000-4000-8000-000000000003', 'c8100000-0000-4000-8000-000000000003', 'c8200000-0000-4000-8000-000000000003', now());
INSERT INTO app_private.super_admin_approved_factors(user_id, factor_id, approved_by, approval_reason)
VALUES
  ('c8100000-0000-4000-8000-000000000002', 'c8200000-0000-4000-8000-000000000002', 'local-fixture', 'approved concurrency TOTP'),
  ('c8100000-0000-4000-8000-000000000003', 'c8200000-0000-4000-8000-000000000003', 'local-fixture', 'approved concurrency TOTP');
INSERT INTO app_private.session_activity(session_id, user_id, role, issued_at, last_seen_at)
VALUES
  ('c8300000-0000-4000-8000-000000000002', 'c8100000-0000-4000-8000-000000000002', 'customer', now(), now()),
  ('c8300000-0000-4000-8000-000000000003', 'c8100000-0000-4000-8000-000000000003', 'customer', now(), now());

COMMIT;
