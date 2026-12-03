-- Forward-only cleanup script for the temporary Development diagnostic RPC.
-- Run only after the diagnostic window closes; no Production use.
REVOKE ALL ON FUNCTION public.saha_heartbeat_claim_diagnostic()
  FROM PUBLIC, anon, authenticated, service_role;
DROP FUNCTION public.saha_heartbeat_claim_diagnostic();
NOTIFY pgrst, 'reload schema';
