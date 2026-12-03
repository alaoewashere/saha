-- Expose only the zero-argument heartbeat entry point through PostgREST's
-- public schema. The implementation remains private and derives identity,
-- session, and role exclusively from trusted request JWT context.
CREATE OR REPLACE FUNCTION public.touch_current_session()
RETURNS boolean
LANGUAGE sql
SECURITY INVOKER
SET search_path = pg_catalog
AS $$
  SELECT app_private.touch_current_session()
$$;

REVOKE ALL ON FUNCTION public.touch_current_session()
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.touch_current_session() TO authenticated;

DO $$
BEGIN
  IF has_function_privilege('anon', 'public.touch_current_session()', 'EXECUTE')
     OR has_function_privilege('service_role', 'public.touch_current_session()', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.touch_current_session()', 'EXECUTE')
     OR EXISTS (
       SELECT 1
       FROM pg_proc p
       CROSS JOIN LATERAL aclexplode(COALESCE(p.proacl, acldefault('f', p.proowner))) acl
       WHERE p.oid = 'public.touch_current_session()'::regprocedure
         AND acl.grantee = 0
         AND acl.privilege_type = 'EXECUTE'
     ) THEN
    RAISE EXCEPTION 'Heartbeat RPC grants are not restricted to authenticated';
  END IF;

  IF to_regprocedure('public.touch_current_session(uuid)') IS NOT NULL
     OR to_regprocedure('public.touch_current_session(uuid,uuid,text)') IS NOT NULL THEN
    RAISE EXCEPTION 'Heartbeat RPC unexpectedly accepts caller-supplied identity parameters';
  END IF;
END;
$$;

-- Ask PostgREST to refresh its function cache after this migration commits.
NOTIFY pgrst, 'reload schema';
