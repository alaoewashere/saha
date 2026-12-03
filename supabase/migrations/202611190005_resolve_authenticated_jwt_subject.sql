-- Resolve Supabase Auth identity from the verified request JWT claims.
-- Hosted PostgREST testing showed request.jwt.claim.sub can be unset while
-- request.jwt.claims contains the verified subject and session claims.
-- Never accept an individual-subject mismatch or non-authenticated JWT role.
CREATE OR REPLACE FUNCTION app_private.current_actor_id()
RETURNS uuid
LANGUAGE plpgsql
STABLE
SET search_path = pg_catalog
AS $$
DECLARE
  individual_sub text := NULLIF(current_setting('request.jwt.claim.sub', true), '');
  request_role text := NULLIF(current_setting('request.jwt.claim.role', true), '');
  claims_text text := NULLIF(current_setting('request.jwt.claims', true), '');
  claims jsonb;
  json_sub text;
BEGIN
  IF claims_text IS NULL THEN
    RETURN NULL;
  END IF;

  claims := claims_text::jsonb;
  IF jsonb_typeof(claims) IS DISTINCT FROM 'object'
     OR claims ->> 'role' IS DISTINCT FROM 'authenticated'
     OR (request_role IS NOT NULL AND request_role <> 'authenticated') THEN
    RETURN NULL;
  END IF;

  json_sub := claims ->> 'sub';
  IF json_sub IS NULL
     OR json_sub !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
     OR (individual_sub IS NOT NULL AND individual_sub <> json_sub) THEN
    RETURN NULL;
  END IF;

  RETURN json_sub::uuid;
EXCEPTION WHEN OTHERS THEN
  -- Malformed claims, invalid UUIDs, and unexpected context all deny identity.
  RETURN NULL;
END;
$$;

-- The temporary public diagnostic has served its purpose. Remove it in the
-- same forward-only deployment so the public Data API no longer exposes it.
DO $$
BEGIN
  IF to_regprocedure('public.saha_heartbeat_claim_diagnostic()') IS NOT NULL THEN
    EXECUTE 'REVOKE ALL ON FUNCTION public.saha_heartbeat_claim_diagnostic() FROM PUBLIC, anon, authenticated, service_role';
    EXECUTE 'DROP FUNCTION public.saha_heartbeat_claim_diagnostic()';
  END IF;
END;
$$;

NOTIFY pgrst, 'reload schema';
