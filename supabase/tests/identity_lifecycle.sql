-- Run after migration 202611200001 on an isolated PostgreSQL 17 Auth fixture.
-- All fixture rows are rolled back. No hosted database may be used.
BEGIN;

INSERT INTO auth.users(id, aud, role, email, encrypted_password, email_confirmed_at)
VALUES
  ('d1000000-0000-4000-8000-000000000002', 'authenticated', 'authenticated', 'lifecycle-successor@saha.test', '', now()),
  ('d1000000-0000-4000-8000-000000000003', 'authenticated', 'authenticated', 'lifecycle-unapproved@saha.test', '', now()),
  ('d1000000-0000-4000-8000-000000000008', 'authenticated', 'authenticated', 'lifecycle-expired@saha.test', '', now()),
  ('d1000000-0000-4000-8000-000000000009', 'authenticated', 'authenticated', 'lifecycle-idle@saha.test', '', now()),
  ('d1000000-0000-4000-8000-000000000010', 'authenticated', 'authenticated', 'lifecycle-revoked@saha.test', '', now()),
  ('d1000000-0000-4000-8000-000000000011', 'authenticated', 'authenticated', 'lifecycle-no-activity@saha.test', '', now()),
  ('d1000000-0000-4000-8000-000000000012', 'authenticated', 'authenticated', 'lifecycle-no-auth-session@saha.test', '', now()),
  ('d1000000-0000-4000-8000-000000000013', 'authenticated', 'authenticated', 'lifecycle-future-session@saha.test', '', now()),
  ('d1000000-0000-4000-8000-000000000014', 'authenticated', 'authenticated', 'lifecycle-venue-owner@saha.test', '', now());

INSERT INTO auth.mfa_factors(id, user_id, factor_type, status)
VALUES
  ('d2000000-0000-4000-8000-000000000001', 'd1000000-0000-4000-8000-000000000002', 'totp', 'verified'),
  ('d2000000-0000-4000-8000-000000000002', 'd1000000-0000-4000-8000-000000000003', 'totp', 'verified'),
  ('d2000000-0000-4000-8000-000000000005', 'd1000000-0000-4000-8000-000000000008', 'totp', 'verified'),
  ('d2000000-0000-4000-8000-000000000006', 'd1000000-0000-4000-8000-000000000009', 'totp', 'verified'),
  ('d2000000-0000-4000-8000-000000000007', 'd1000000-0000-4000-8000-000000000010', 'totp', 'verified'),
  ('d2000000-0000-4000-8000-000000000008', 'd1000000-0000-4000-8000-000000000011', 'totp', 'verified'),
  ('d2000000-0000-4000-8000-000000000009', 'd1000000-0000-4000-8000-000000000012', 'totp', 'verified'),
  ('d2000000-0000-4000-8000-000000000010', 'd1000000-0000-4000-8000-000000000013', 'totp', 'verified');
INSERT INTO auth.sessions(id, user_id, factor_id, created_at)
VALUES
  ('d3000000-0000-4000-8000-000000000001', 'd1000000-0000-4000-8000-000000000002', 'd2000000-0000-4000-8000-000000000001', now()),
  ('d3000000-0000-4000-8000-000000000002', 'd1000000-0000-4000-8000-000000000003', 'd2000000-0000-4000-8000-000000000002', now()),
  ('d3000000-0000-4000-8000-000000000005', 'd1000000-0000-4000-8000-000000000008', 'd2000000-0000-4000-8000-000000000005', now() - interval '13 hours'),
  ('d3000000-0000-4000-8000-000000000006', 'd1000000-0000-4000-8000-000000000009', 'd2000000-0000-4000-8000-000000000006', now() - interval '1 hour'),
  ('d3000000-0000-4000-8000-000000000007', 'd1000000-0000-4000-8000-000000000010', 'd2000000-0000-4000-8000-000000000007', now()),
  ('d3000000-0000-4000-8000-000000000008', 'd1000000-0000-4000-8000-000000000011', 'd2000000-0000-4000-8000-000000000008', now()),
  ('d3000000-0000-4000-8000-000000000011', 'd1000000-0000-4000-8000-000000000013', 'd2000000-0000-4000-8000-000000000010', now() + interval '5 minutes');
INSERT INTO app_private.super_admin_approved_factors(user_id, factor_id, approved_by, approval_reason)
VALUES
  ('d1000000-0000-4000-8000-000000000002', 'd2000000-0000-4000-8000-000000000001', 'local-fixture', 'approved lifecycle successor factor'),
  ('d1000000-0000-4000-8000-000000000008', 'd2000000-0000-4000-8000-000000000005', 'local-fixture', 'expired session factor'),
  ('d1000000-0000-4000-8000-000000000009', 'd2000000-0000-4000-8000-000000000006', 'local-fixture', 'idle session factor'),
  ('d1000000-0000-4000-8000-000000000010', 'd2000000-0000-4000-8000-000000000007', 'local-fixture', 'revoked session factor'),
  ('d1000000-0000-4000-8000-000000000011', 'd2000000-0000-4000-8000-000000000008', 'local-fixture', 'missing activity factor'),
  ('d1000000-0000-4000-8000-000000000012', 'd2000000-0000-4000-8000-000000000009', 'local-fixture', 'missing Auth session factor'),
  ('d1000000-0000-4000-8000-000000000013', 'd2000000-0000-4000-8000-000000000010', 'local-fixture', 'future Auth session factor');

INSERT INTO auth.mfa_factors(id, user_id, factor_type, status)
VALUES ('d2000000-0000-4000-8000-000000000003', 'd1000000-0000-4000-8000-000000000001', 'totp', 'verified');
INSERT INTO app_private.super_admin_approved_factors(user_id, factor_id, approved_by, approval_reason)
VALUES ('d1000000-0000-4000-8000-000000000001', 'd2000000-0000-4000-8000-000000000003', 'local-fixture', 'outgoing test factor');
INSERT INTO app_private.session_activity(session_id, user_id, role, issued_at, last_seen_at)
VALUES
  ('d3000000-0000-4000-8000-000000000001', 'd1000000-0000-4000-8000-000000000002', 'customer', now(), now()),
  ('d3000000-0000-4000-8000-000000000002', 'd1000000-0000-4000-8000-000000000003', 'customer', now(), now()),
  ('d3000000-0000-4000-8000-000000000005', 'd1000000-0000-4000-8000-000000000008', 'customer', now() - interval '13 hours', now() - interval '1 minute'),
  ('d3000000-0000-4000-8000-000000000006', 'd1000000-0000-4000-8000-000000000009', 'customer', now() - interval '1 hour', now() - interval '16 minutes');
INSERT INTO app_private.session_activity(session_id, user_id, role, issued_at, last_seen_at, revoked_at)
VALUES ('d3000000-0000-4000-8000-000000000007', 'd1000000-0000-4000-8000-000000000010', 'customer', now(), now(), now());
INSERT INTO app_private.session_activity(session_id, user_id, role, issued_at, last_seen_at)
VALUES ('d3000000-0000-4000-8000-000000000009', 'd1000000-0000-4000-8000-000000000012', 'customer', now(), now());
INSERT INTO app_private.session_activity(session_id, user_id, role, issued_at, last_seen_at)
VALUES ('d3000000-0000-4000-8000-000000000011', 'd1000000-0000-4000-8000-000000000013', 'customer', now() + interval '5 minutes', now());
INSERT INTO app_private.session_activity(session_id, user_id, role, issued_at, last_seen_at)
VALUES ('d3000000-0000-4000-8000-000000000003', 'd1000000-0000-4000-8000-000000000001', 'super_admin', now(), now());
INSERT INTO app_private.super_admin_recovery_codes(user_id, code_hash)
VALUES ('d1000000-0000-4000-8000-000000000001', repeat('a', 64));
INSERT INTO app_private.super_admin_recovery_attempts(user_id, succeeded)
VALUES ('d1000000-0000-4000-8000-000000000001', false), ('d1000000-0000-4000-8000-000000000001', true);
INSERT INTO public.cities(id, market_id, name)
VALUES ('d5000000-0000-4000-8000-000000000001', 'IQ', 'Lifecycle dependency test');
INSERT INTO public.venues(id, market_id, city_id, display_name, publication_status)
VALUES ('d6000000-0000-4000-8000-000000000001', 'IQ', 'd5000000-0000-4000-8000-000000000001', 'Lifecycle dependency field', 'draft');
CREATE TABLE app_private.lifecycle_restrict_dependency (
  user_id uuid REFERENCES auth.users(id) ON DELETE RESTRICT
) ;
ALTER TABLE app_private.lifecycle_restrict_dependency OWNER TO postgres;

DO $$
DECLARE result text; heartbeat_result boolean; admin_session_result boolean; admin_authorization_result boolean;
BEGIN
  IF COALESCE((SELECT rolbypassrls FROM pg_roles WHERE rolname = current_user), true) THEN
    RAISE EXCEPTION 'lifecycle integration executor must not have BYPASSRLS';
  END IF;
  IF has_table_privilege(current_user, 'auth.users', 'TRIGGER') THEN
    RAISE EXCEPTION 'lifecycle migration fixture unexpectedly grants TRIGGER on managed auth.users';
  END IF;
  IF (SELECT count(*) FROM app_private.platform_role_history
      WHERE role_assignment_id = (SELECT id FROM public.platform_roles
                                  WHERE user_id = 'd1000000-0000-4000-8000-000000000001')
        AND source_audit_event_id IS NOT NULL AND event_type = 'grant') <> 1
     OR (SELECT count(*) FROM app_private.platform_role_history
         WHERE subject_user_id = 'd1000000-0000-4000-8000-000000000006'
           AND source_audit_event_id IS NOT NULL AND event_type IN ('grant', 'revoke')) <> 2 THEN
    RAISE EXCEPTION 'legacy role evidence was not reconciled to exact audit records';
  END IF;

  -- The final active admin cannot be retired without a successor.
  BEGIN
    PERFORM app_private.prepare_super_admin_identity_retirement(
      'd4000000-0000-4000-8000-000000000001',
      'd1000000-0000-4000-8000-000000000001', NULL,
      'missing successor must fail', 'local-change-record'
    );
    RAISE EXCEPTION 'last-admin retirement without successor was accepted';
  EXCEPTION WHEN not_null_violation OR invalid_parameter_value THEN NULL;
  END;

  -- A verified but unapproved factor is not eligible as the successor factor.
  BEGIN
    PERFORM app_private.prepare_super_admin_identity_retirement(
      'd4000000-0000-4000-8000-000000000002',
      'd1000000-0000-4000-8000-000000000001',
      'd1000000-0000-4000-8000-000000000003',
      'unapproved successor must fail', 'local-change-record'
    );
    RAISE EXCEPTION 'unapproved successor factor was accepted';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  -- An approved factor cannot compensate for an expired absolute session.
  BEGIN
    PERFORM app_private.prepare_super_admin_identity_retirement(
      'd4000000-0000-4000-8000-000000000007',
      'd1000000-0000-4000-8000-000000000001',
      'd1000000-0000-4000-8000-000000000008',
      'expired successor session must fail', 'local-change-record'
    );
    RAISE EXCEPTION 'expired successor session was accepted';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  -- The 15-minute Super Admin inactivity threshold is required at handover.
  BEGIN
    PERFORM app_private.prepare_super_admin_identity_retirement(
      'd4000000-0000-4000-8000-000000000008',
      'd1000000-0000-4000-8000-000000000001',
      'd1000000-0000-4000-8000-000000000009',
      'idle successor session must fail', 'local-change-record'
    );
    RAISE EXCEPTION 'idle successor session was accepted';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  -- Revoked or absent app/Auth session evidence cannot be replaced by factor_id.
  BEGIN
    PERFORM app_private.prepare_super_admin_identity_retirement(
      'd4000000-0000-4000-8000-000000000009',
      'd1000000-0000-4000-8000-000000000001',
      'd1000000-0000-4000-8000-000000000010',
      'revoked successor session must fail', 'local-change-record'
    );
    RAISE EXCEPTION 'revoked successor session was accepted';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    PERFORM app_private.prepare_super_admin_identity_retirement(
      'd4000000-0000-4000-8000-000000000010',
      'd1000000-0000-4000-8000-000000000001',
      'd1000000-0000-4000-8000-000000000011',
      'missing app activity must fail', 'local-change-record'
    );
    RAISE EXCEPTION 'missing app activity was accepted';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    PERFORM app_private.prepare_super_admin_identity_retirement(
      'd4000000-0000-4000-8000-000000000011',
      'd1000000-0000-4000-8000-000000000001',
      'd1000000-0000-4000-8000-000000000012',
      'missing Auth session must fail', 'local-change-record'
    );
    RAISE EXCEPTION 'missing Auth session was accepted';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    PERFORM app_private.prepare_super_admin_identity_retirement(
      'd4000000-0000-4000-8000-000000000012',
      'd1000000-0000-4000-8000-000000000001',
      'd1000000-0000-4000-8000-000000000013',
      'future-dated session must fail', 'local-change-record'
    );
    RAISE EXCEPTION 'future-dated Auth session was accepted';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  INSERT INTO app_private.lifecycle_restrict_dependency(user_id)
  VALUES ('d1000000-0000-4000-8000-000000000001');
  BEGIN
    PERFORM app_private.prepare_super_admin_identity_retirement(
      'd4000000-0000-4000-8000-000000000006',
      'd1000000-0000-4000-8000-000000000001',
      'd1000000-0000-4000-8000-000000000002',
      'unreviewed FK dependency must fail', 'local-change-record'
    );
    RAISE EXCEPTION 'unreviewed restrictive FK dependency was accepted';
  EXCEPTION WHEN object_not_in_prerequisite_state THEN NULL;
  END;
  DELETE FROM app_private.lifecycle_restrict_dependency
  WHERE user_id = 'd1000000-0000-4000-8000-000000000001';
  INSERT INTO public.venue_memberships(user_id, venue_id, role, grant_reason)
  VALUES ('d1000000-0000-4000-8000-000000000001', 'd6000000-0000-4000-8000-000000000001', 'venue_admin', 'must block identity retirement');
  BEGIN
    PERFORM app_private.prepare_super_admin_identity_retirement(
      'd4000000-0000-4000-8000-000000000005',
      'd1000000-0000-4000-8000-000000000001',
      'd1000000-0000-4000-8000-000000000002',
      'venue dependency must fail', 'local-change-record'
    );
    RAISE EXCEPTION 'identity with venue membership was accepted for retirement';
  EXCEPTION WHEN object_not_in_prerequisite_state THEN NULL;
  END;
  DELETE FROM public.venue_memberships
  WHERE user_id = 'd1000000-0000-4000-8000-000000000001'
    AND venue_id = 'd6000000-0000-4000-8000-000000000001';
  IF EXISTS (SELECT 1 FROM app_private.identity_lifecycle_operations
             WHERE operation_id = 'd4000000-0000-4000-8000-000000000005') THEN
    RAISE EXCEPTION 'blocked venue dependency persisted an operation';
  END IF;
  IF EXISTS (SELECT 1 FROM app_private.identity_lifecycle_operations
             WHERE operation_id = 'd4000000-0000-4000-8000-000000000002') THEN
    RAISE EXCEPTION 'failed successor validation persisted an operation';
  END IF;

  result := app_private.prepare_super_admin_identity_retirement(
    'd4000000-0000-4000-8000-000000000003',
    'd1000000-0000-4000-8000-000000000001',
    'd1000000-0000-4000-8000-000000000002',
    'approved local handover', 'local-change-record-003'
  );
  IF result <> 'auth_delete_pending' THEN RAISE EXCEPTION 'handover did not enter auth_delete_pending'; END IF;

  -- Operation IDs and transaction-local GUCs alone cannot delete another row.
  PERFORM set_config('saha.identity_lifecycle_operation_id', 'd4000000-0000-4000-8000-000000000003', true);
  BEGIN
    DELETE FROM public.platform_roles WHERE user_id = 'd1000000-0000-4000-8000-000000000006';
    RAISE EXCEPTION 'operation targeting another identity deleted a role';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  PERFORM set_config('saha.identity_lifecycle_operation_id', 'd4000000-0000-4000-8000-000000000099', true);
  BEGIN
    DELETE FROM public.platform_roles WHERE user_id = 'd1000000-0000-4000-8000-000000000006';
    RAISE EXCEPTION 'caller-supplied GUC without an operation deleted a role';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  PERFORM set_config('saha.identity_lifecycle_operation_id', '', true);

  BEGIN
    UPDATE public.platform_roles SET grant_reason = 'unauthorized change'
    WHERE user_id = 'd1000000-0000-4000-8000-000000000002' AND revoked_at IS NULL;
    RAISE EXCEPTION 'direct role grant metadata update was accepted';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    UPDATE public.platform_roles
    SET revoked_at = statement_timestamp(), revoke_reason = 'unauthorized revoke'
    WHERE user_id = 'd1000000-0000-4000-8000-000000000002' AND revoked_at IS NULL;
    RAISE EXCEPTION 'direct Super Admin role revocation was accepted';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  -- A handover does not elevate the successor's pre-existing customer session.
  PERFORM set_config('request.jwt.claim.sub', 'd1000000-0000-4000-8000-000000000002', true);
  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
  PERFORM set_config('request.jwt.claims',
    '{"sub":"d1000000-0000-4000-8000-000000000002","role":"authenticated","session_id":"d3000000-0000-4000-8000-000000000001","aal":"aal2"}', true);
  IF app_private.current_session_is_active('super_admin') OR app_private.is_super_admin() THEN
    RAISE EXCEPTION 'pre-handover customer session gained Super Admin access';
  END IF;
  -- A new post-handover Auth session may initialize a Super Admin activity row.
  INSERT INTO auth.sessions(id, user_id, factor_id, created_at)
  VALUES ('d3000000-0000-4000-8000-000000000010', 'd1000000-0000-4000-8000-000000000002', 'd2000000-0000-4000-8000-000000000001', statement_timestamp());
  PERFORM set_config('request.jwt.claims',
    '{"sub":"d1000000-0000-4000-8000-000000000002","role":"authenticated","session_id":"d3000000-0000-4000-8000-000000000010","aal":"aal2"}', true);
  heartbeat_result := app_private.touch_current_session();
  admin_session_result := app_private.current_session_is_active('super_admin');
  admin_authorization_result := app_private.is_super_admin();
  IF heartbeat_result IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'fresh verified successor heartbeat failed';
  END IF;
  IF admin_session_result IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'fresh verified successor session was not registered as Super Admin';
  END IF;
  IF admin_authorization_result IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'fresh verified successor session failed factor-aware Super Admin authorization';
  END IF;

  -- Venue-owner revocation uses its existing audited membership path and is
  -- unaffected by the platform Super Admin role guard.
  INSERT INTO public.venue_memberships(user_id, venue_id, role, grant_reason)
  VALUES ('d1000000-0000-4000-8000-000000000014', 'd6000000-0000-4000-8000-000000000001', 'venue_admin', 'venue revocation compatibility grant');
  UPDATE public.venue_memberships
  SET revoked_at = statement_timestamp(), revoked_by = 'd1000000-0000-4000-8000-000000000002', revoke_reason = 'venue revocation compatibility test'
  WHERE user_id = 'd1000000-0000-4000-8000-000000000014';
  IF NOT EXISTS (SELECT 1 FROM public.audit_events
                 WHERE action = 'venue_membership.revoked'
                   AND entity_id = (SELECT id::text FROM public.venue_memberships WHERE user_id = 'd1000000-0000-4000-8000-000000000014')) THEN
    RAISE EXCEPTION 'venue membership revocation was blocked or not audited';
  END IF;

  -- Same operation ID and exact parameters is safe and idempotent.
  IF app_private.prepare_super_admin_identity_retirement(
    'd4000000-0000-4000-8000-000000000003',
    'd1000000-0000-4000-8000-000000000001',
    'd1000000-0000-4000-8000-000000000002',
    'approved local handover', 'local-change-record-003'
  ) <> 'auth_delete_pending' THEN RAISE EXCEPTION 'idempotent retry changed lifecycle stage'; END IF;
  BEGIN
    PERFORM app_private.prepare_super_admin_identity_retirement(
      'd4000000-0000-4000-8000-000000000003',
      'd1000000-0000-4000-8000-000000000001',
      'd1000000-0000-4000-8000-000000000003',
      'changed successor', 'local-change-record-003'
    );
    RAISE EXCEPTION 'operation ID reuse with another identity was accepted';
  EXCEPTION WHEN invalid_parameter_value THEN NULL;
  END;
  BEGIN
    UPDATE app_private.platform_role_history
    SET reason = 'tampered'
    WHERE operation_id = 'd4000000-0000-4000-8000-000000000003';
    IF FOUND THEN RAISE EXCEPTION 'history mutation unexpectedly succeeded'; END IF;
  END;
  IF EXISTS (SELECT 1 FROM app_private.platform_role_history
             WHERE operation_id = 'd4000000-0000-4000-8000-000000000003'
               AND reason = 'tampered') THEN
    RAISE EXCEPTION 'forced RLS allowed history mutation';
  END IF;

  IF (SELECT count(*) FROM public.platform_roles WHERE role = 'super_admin' AND revoked_at IS NULL) <> 1
     OR NOT EXISTS (SELECT 1 FROM public.platform_roles WHERE user_id = 'd1000000-0000-4000-8000-000000000002' AND revoked_at IS NULL)
     OR EXISTS (SELECT 1 FROM public.platform_roles WHERE user_id = 'd1000000-0000-4000-8000-000000000001') THEN
    RAISE EXCEPTION 'handover did not preserve exactly one current Super Admin assignment';
  END IF;
  IF EXISTS (SELECT 1 FROM app_private.super_admin_approved_factors
             WHERE user_id = 'd1000000-0000-4000-8000-000000000001' AND revoked_at IS NULL)
     OR EXISTS (SELECT 1 FROM app_private.session_activity
                WHERE user_id = 'd1000000-0000-4000-8000-000000000001' AND revoked_at IS NULL) THEN
    RAISE EXCEPTION 'outgoing factor approval or app session remained active';
  END IF;
  IF (SELECT count(*) FROM app_private.super_admin_recovery_attempt_history
      WHERE operation_id = 'd4000000-0000-4000-8000-000000000003') <> 2 THEN
    RAISE EXCEPTION 'recovery-attempt evidence was not archived before Auth deletion';
  END IF;
  IF (SELECT count(*) FROM app_private.platform_role_history
      WHERE operation_id = 'd4000000-0000-4000-8000-000000000003'
        AND event_type IN ('grant', 'revoke', 'handover', 'retirement')) < 4 THEN
    RAISE EXCEPTION 'role history lacks grant/revoke/handover/retirement events';
  END IF;
END;
$$;

DO $$
DECLARE stage text;
BEGIN
  stage := app_private.record_identity_retirement_failure(
    'd4000000-0000-4000-8000-000000000003', 'auth_delete_rejected'
  );
  IF stage <> 'auth_delete_failed' THEN RAISE EXCEPTION 'failure stage was not recorded'; END IF;
  stage := app_private.prepare_super_admin_identity_retirement(
    'd4000000-0000-4000-8000-000000000003',
    'd1000000-0000-4000-8000-000000000001',
    'd1000000-0000-4000-8000-000000000002',
    'approved local handover', 'local-change-record-003'
  );
  IF stage <> 'auth_delete_pending' THEN RAISE EXCEPTION 'failed operation did not resume safely'; END IF;
  IF (SELECT count(*) FROM app_private.platform_role_history
      WHERE operation_id = 'd4000000-0000-4000-8000-000000000003') <> 4 THEN
    RAISE EXCEPTION 'retry duplicated committed role history';
  END IF;
END;
$$;

-- API roles cannot call lifecycle operations or read/alter durable history.
SET LOCAL ROLE authenticated;
DO $$
BEGIN
  IF has_function_privilege(current_user,
       'app_private.prepare_super_admin_identity_retirement(uuid,uuid,uuid,text,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated can execute Super Admin lifecycle operation';
  END IF;
  BEGIN
    DELETE FROM public.platform_roles WHERE user_id = 'd1000000-0000-4000-8000-000000000002';
    RAISE EXCEPTION 'authenticated direct role deletion unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    SELECT count(*) FROM app_private.platform_role_history;
    RAISE EXCEPTION 'authenticated can read private role history';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END;
$$;
RESET ROLE;

-- The Auth Admin API is an external operation. Simulate its exact-user deletion
-- locally; FK cascades remove disposable hashes/attempts, while archive/history persist.
DELETE FROM auth.users WHERE id = 'd1000000-0000-4000-8000-000000000001';
DO $$
BEGIN
  IF app_private.mark_identity_auth_deleted('d4000000-0000-4000-8000-000000000003') <> 'auth_deleted' THEN
    RAISE EXCEPTION 'Auth deletion was not recorded after absence verification';
  END IF;
  IF app_private.complete_identity_retirement('d4000000-0000-4000-8000-000000000003') <> 'completed' THEN
    RAISE EXCEPTION 'identity retirement did not complete';
  END IF;
  PERFORM set_config('saha.identity_lifecycle_operation_id', 'd4000000-0000-4000-8000-000000000003', true);
  BEGIN
    DELETE FROM public.platform_roles WHERE user_id = 'd1000000-0000-4000-8000-000000000006';
    RAISE EXCEPTION 'reused completed operation ID deleted an unrelated role';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  PERFORM set_config('saha.identity_lifecycle_operation_id', '', true);
  IF EXISTS (SELECT 1 FROM app_private.super_admin_recovery_codes WHERE user_id = 'd1000000-0000-4000-8000-000000000001')
     OR EXISTS (SELECT 1 FROM app_private.super_admin_recovery_attempts WHERE user_id = 'd1000000-0000-4000-8000-000000000001')
     OR EXISTS (SELECT 1 FROM app_private.session_activity WHERE user_id = 'd1000000-0000-4000-8000-000000000001') THEN
    RAISE EXCEPTION 'Auth deletion left disposable recovery/session data';
  END IF;
  IF (SELECT count(*) FROM app_private.super_admin_recovery_attempt_history
      WHERE operation_id = 'd4000000-0000-4000-8000-000000000003') <> 2
     OR NOT EXISTS (SELECT 1 FROM app_private.platform_role_history
                    WHERE operation_id = 'd4000000-0000-4000-8000-000000000003'
                      AND event_type = 'retirement'
                      AND subject_user_id = 'd1000000-0000-4000-8000-000000000001') THEN
    RAISE EXCEPTION 'durable history did not survive Auth deletion';
  END IF;
END;
$$;

-- Failure after the SQL role changes rolls the whole SQL operation back.
INSERT INTO auth.users(id, aud, role, email, encrypted_password, email_confirmed_at)
VALUES
  ('d1000000-0000-4000-8000-000000000005', 'authenticated', 'authenticated', 'lifecycle-rollback-successor@saha.test', '', now());
INSERT INTO auth.mfa_factors(id, user_id, factor_type, status)
VALUES ('d2000000-0000-4000-8000-000000000004', 'd1000000-0000-4000-8000-000000000005', 'totp', 'verified');
INSERT INTO auth.sessions(id, user_id, factor_id, created_at)
VALUES ('d3000000-0000-4000-8000-000000000004', 'd1000000-0000-4000-8000-000000000005', 'd2000000-0000-4000-8000-000000000004', now());
INSERT INTO app_private.session_activity(session_id, user_id, role, issued_at, last_seen_at)
VALUES ('d3000000-0000-4000-8000-000000000004', 'd1000000-0000-4000-8000-000000000005', 'customer', now(), now());
INSERT INTO app_private.super_admin_approved_factors(user_id, factor_id, approved_by, approval_reason)
VALUES ('d1000000-0000-4000-8000-000000000005', 'd2000000-0000-4000-8000-000000000004', 'local-fixture', 'approved rollback successor factor');
CREATE FUNCTION pg_temp.fail_on_handover_history()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.event_type = 'handover' THEN RAISE EXCEPTION 'injected lifecycle test failure'; END IF;
  RETURN NEW;
END;
$$;
CREATE TRIGGER identity_lifecycle_injected_failure
BEFORE INSERT ON app_private.platform_role_history
FOR EACH ROW EXECUTE FUNCTION pg_temp.fail_on_handover_history();
DO $$
BEGIN
  BEGIN
    PERFORM app_private.prepare_super_admin_identity_retirement(
      'd4000000-0000-4000-8000-000000000004',
      'd1000000-0000-4000-8000-000000000002',
      'd1000000-0000-4000-8000-000000000005',
      'injected rollback', 'local-change-record-rollback'
    );
    RAISE EXCEPTION 'injected SQL failure did not abort handover';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM = 'injected SQL failure did not abort handover' THEN RAISE; END IF;
  END;
  IF NOT EXISTS (SELECT 1 FROM public.platform_roles
                 WHERE user_id = 'd1000000-0000-4000-8000-000000000002' AND revoked_at IS NULL)
     OR EXISTS (SELECT 1 FROM public.platform_roles
                WHERE user_id = 'd1000000-0000-4000-8000-000000000005' AND revoked_at IS NULL)
     OR EXISTS (SELECT 1 FROM app_private.identity_lifecycle_operations
                WHERE operation_id = 'd4000000-0000-4000-8000-000000000004') THEN
    RAISE EXCEPTION 'failed lifecycle SQL transaction left partial state';
  END IF;
END;
$$;
DROP TRIGGER identity_lifecycle_injected_failure ON app_private.platform_role_history;

ROLLBACK;
