-- Restrict the pre-existing SAHA ensure_rls event-trigger function without
-- altering or removing the event trigger. Apply only after a hosted review.
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_event_trigger e
    JOIN pg_proc p ON p.oid = e.evtfoid
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE e.evtname = 'ensure_rls'
      AND e.evtevent = 'ddl_command_end'
      AND e.evtenabled = 'O'
      AND n.nspname = 'public'
      AND p.proname = 'rls_auto_enable'
      AND p.pronargs = 0
      AND p.prosecdef
  ) THEN
    RAISE EXCEPTION 'Unexpected ensure_rls event-trigger configuration';
  END IF;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.rls_auto_enable()
  FROM PUBLIC, anon, authenticated, service_role;

DO $$
DECLARE role_name text;
BEGIN
  FOREACH role_name IN ARRAY ARRAY['anon', 'authenticated', 'service_role'] LOOP
    IF has_function_privilege(role_name, 'public.rls_auto_enable()', 'EXECUTE') THEN
      RAISE EXCEPTION 'Unexpected effective EXECUTE privilege for %', role_name;
    END IF;
  END LOOP;
END;
$$;
