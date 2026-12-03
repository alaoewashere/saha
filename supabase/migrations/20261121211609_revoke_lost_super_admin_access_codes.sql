-- One-time founder recovery after the sole Super Admin reported all codes lost.
-- Preserve immutable verifier history, revoke every prior code authorization,
-- and let the normal password-authenticated bootstrap issue a fresh set.
DO $$
DECLARE
  target_user uuid;
  active_set uuid;
  active_generation integer;
BEGIN
  IF (SELECT count(*) FROM public.platform_roles
      WHERE role='super_admin' AND revoked_at IS NULL) <> 1 THEN
    RAISE EXCEPTION 'expected exactly one active Super Admin';
  END IF;

  SELECT user_id INTO STRICT target_user
  FROM public.platform_roles
  WHERE role='super_admin' AND revoked_at IS NULL;

  SELECT id, generation INTO STRICT active_set, active_generation
  FROM app_private.super_admin_access_code_sets
  WHERE user_id=target_user AND revoked_at IS NULL
  FOR UPDATE;

  UPDATE app_private.super_admin_access_code_sets
  SET revoked_at=statement_timestamp()
  WHERE id=active_set AND revoked_at IS NULL;

  UPDATE app_private.super_admin_access_code_sessions
  SET revoked_at=statement_timestamp()
  WHERE user_id=target_user AND revoked_at IS NULL;

  INSERT INTO public.audit_events
    (actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,before_state,after_state)
  VALUES
    (NULL,'system','super_admin.access_codes_lost_and_revoked',
     'super_admin_access_code_set',target_user::text,gen_random_uuid(),
     'Founder reported all access codes lost; one-time project-owner recovery',
     jsonb_build_object('generation',active_generation,'active',true),
     jsonb_build_object('generation',active_generation,'active',false,'authorizations_revoked',true));
END $$;
