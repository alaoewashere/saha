-- The recovery and factor-enrollment APIs remain unavailable until a
-- separately reviewed Auth-boundary solution and hosted bypass tests exist.
-- This revokes direct PostgREST RPC access as well as the web route gate.
REVOKE EXECUTE ON FUNCTION public.begin_super_admin_factor_enrollment(),
  public.release_super_admin_factor_enrollment(),
  public.record_super_admin_factor_enrollment(uuid),
  public.authorize_super_admin_factor_verification(uuid),
  public.complete_super_admin_factor_enrollment(uuid),
  public.replace_super_admin_recovery_codes(text[]),
  public.consume_super_admin_recovery_code(text)
  FROM PUBLIC, anon, authenticated, service_role;

DO $$
DECLARE function_name text;
BEGIN
  FOREACH function_name IN ARRAY ARRAY[
    'public.begin_super_admin_factor_enrollment()',
    'public.release_super_admin_factor_enrollment()',
    'public.record_super_admin_factor_enrollment(uuid)',
    'public.authorize_super_admin_factor_verification(uuid)',
    'public.complete_super_admin_factor_enrollment(uuid)',
    'public.replace_super_admin_recovery_codes(text[])',
    'public.consume_super_admin_recovery_code(text)'
  ] LOOP
    IF has_function_privilege('anon', function_name, 'EXECUTE')
       OR has_function_privilege('authenticated', function_name, 'EXECUTE')
       OR has_function_privilege('service_role', function_name, 'EXECUTE') THEN
      RAISE EXCEPTION 'MFA workflow RPC still executable: %', function_name;
    END IF;
  END LOOP;
END;
$$;
