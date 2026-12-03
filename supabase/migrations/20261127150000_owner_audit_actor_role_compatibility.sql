-- Owner RPCs in the booking foundation use the database membership label
-- `venue_admin`; newer owner-facing operations use the product label
-- `venue_owner`. Both identify the same authorized venue owner. Keep the
-- audit constraint compatible with both labels without changing any grants
-- or authorization checks.
ALTER TABLE public.audit_events
  DROP CONSTRAINT IF EXISTS audit_events_actor_role_check;

ALTER TABLE public.audit_events
  ADD CONSTRAINT audit_events_actor_role_check
  CHECK (actor_role IN (
    'anonymous',
    'customer',
    'venue_admin',
    'venue_owner',
    'super_admin',
    'system'
  ));
