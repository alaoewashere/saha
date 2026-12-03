-- Run only in a fresh isolated PostgreSQL fixture after migration 202611200001.
-- The outer rollback proves this test leaves no synthetic records behind.
BEGIN;
INSERT INTO auth.users (id, email, raw_app_meta_data)
VALUES (
  'e1000000-0000-4000-8000-000000000001',
  'saha-totp-poc-synthetic-super-admin-local@example.invalid',
  '{"saha_auth_poc":"saha-totp-poc-","saha_auth_poc_label":"synthetic-super-admin","saha_auth_poc_run_id":"e2000000-0000-4000-8000-000000000001","saha_auth_poc_user_id":"e1000000-0000-4000-8000-000000000001"}'
);
INSERT INTO public.platform_roles (user_id, role, grant_reason)
VALUES ('e1000000-0000-4000-8000-000000000001', 'super_admin', 'isolated cleanup transaction fixture');

-- A failed operation rolls its temporary trigger state and role update back.
DO $$
BEGIN
  BEGIN
    ALTER TABLE public.platform_roles DISABLE TRIGGER platform_roles_lifecycle_guard;
    UPDATE public.platform_roles SET revoked_at=now(), revoke_reason='forced rollback'
    WHERE user_id='e1000000-0000-4000-8000-000000000001' AND revoked_at IS NULL;
    RAISE EXCEPTION 'injected cleanup failure';
  EXCEPTION WHEN raise_exception THEN NULL;
  END;
  IF EXISTS (SELECT 1 FROM pg_trigger WHERE tgrelid='public.platform_roles'::regclass AND tgname='platform_roles_lifecycle_guard' AND tgenabled='D')
     OR NOT EXISTS (SELECT 1 FROM public.platform_roles WHERE user_id='e1000000-0000-4000-8000-000000000001' AND revoked_at IS NULL)
     OR EXISTS (SELECT 1 FROM public.audit_events WHERE entity_id='e1000000-0000-4000-8000-000000000001' AND action='platform_role.revoked')
     OR EXISTS (SELECT 1 FROM app_private.platform_role_history WHERE subject_user_id='e1000000-0000-4000-8000-000000000001' AND event_type='revoke') THEN
    RAISE EXCEPTION 'failed cleanup did not roll back role/audit/trigger state';
  END IF;
END;
$$;

-- The normal app role cannot disable the trigger or alter role assignments.
SET LOCAL ROLE authenticated;
DO $$
BEGIN
  BEGIN
    ALTER TABLE public.platform_roles DISABLE TRIGGER platform_roles_lifecycle_guard;
    RAISE EXCEPTION 'authenticated role unexpectedly disabled lifecycle guard';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  IF has_table_privilege(current_user, 'public.platform_roles', 'UPDATE') THEN
    RAISE EXCEPTION 'authenticated role unexpectedly has role UPDATE';
  END IF;
END;
$$;
RESET ROLE;

-- Trusted, one-row transaction: leave audit and immutable history triggers on.
DO $$
DECLARE affected integer;
BEGIN
  IF current_user <> 'postgres'
     OR NOT EXISTS (
       SELECT 1 FROM auth.users u
       WHERE u.id='e1000000-0000-4000-8000-000000000001'
         AND u.raw_app_meta_data ->> 'saha_auth_poc_label'='synthetic-super-admin'
         AND u.raw_app_meta_data ->> 'saha_auth_poc_run_id'='e2000000-0000-4000-8000-000000000001'
         AND u.raw_app_meta_data ->> 'saha_auth_poc_user_id'=u.id::text
     ) THEN RAISE EXCEPTION 'trusted marker precondition failed'; END IF;
  ALTER TABLE public.platform_roles DISABLE TRIGGER platform_roles_lifecycle_guard;
  UPDATE public.platform_roles
  SET revoked_at=statement_timestamp(), revoked_by=NULL,
      revoke_reason='authorized isolated synthetic TOTP cleanup'
  WHERE user_id='e1000000-0000-4000-8000-000000000001'
    AND role='super_admin' AND revoked_at IS NULL;
  GET DIAGNOSTICS affected = ROW_COUNT;
  IF affected <> 1 THEN RAISE EXCEPTION 'expected exactly one synthetic role'; END IF;
  ALTER TABLE public.platform_roles ENABLE TRIGGER platform_roles_lifecycle_guard;
  IF EXISTS (SELECT 1 FROM pg_trigger WHERE tgrelid='public.platform_roles'::regclass AND tgname='platform_roles_lifecycle_guard' AND tgenabled='D')
     OR NOT EXISTS (SELECT 1 FROM public.audit_events WHERE entity_id='e1000000-0000-4000-8000-000000000001' AND action='platform_role.revoked' AND reason='authorized isolated synthetic TOTP cleanup')
     OR NOT EXISTS (SELECT 1 FROM app_private.platform_role_history h JOIN public.platform_roles r ON r.id=h.role_assignment_id WHERE r.user_id='e1000000-0000-4000-8000-000000000001' AND h.event_type='revoke' AND h.reason='authorized isolated synthetic TOTP cleanup') THEN
    RAISE EXCEPTION 'cleanup failed audit/history/trigger verification';
  END IF;
  BEGIN
    UPDATE public.platform_roles SET revoked_at=NULL, revoked_by=NULL, revoke_reason=NULL
    WHERE user_id='e1000000-0000-4000-8000-000000000001';
    RAISE EXCEPTION 'normal lifecycle guard did not block role reactivation';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END;
$$;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM public.platform_roles WHERE revoked_at IS NULL)
     OR NOT EXISTS (SELECT 1 FROM public.audit_events WHERE entity_id='e1000000-0000-4000-8000-000000000001' AND action='platform_role.revoked')
     OR NOT EXISTS (SELECT 1 FROM app_private.platform_role_history WHERE subject_user_id='e1000000-0000-4000-8000-000000000001' AND event_type='revoke') THEN
    RAISE EXCEPTION 'cleanup fixture did not finish in the expected state';
  END IF;
END;
$$;
ROLLBACK;
