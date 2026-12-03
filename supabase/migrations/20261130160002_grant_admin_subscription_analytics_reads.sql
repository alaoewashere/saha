-- The security-invoker analytics view needs underlying table privileges.
-- Existing authenticated SELECT policies on both tables require Super Admin.
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='venue_subscriptions'
      AND policyname='venue_subscriptions_super_admin_select'
      AND cmd='SELECT' AND qual='app_private.is_super_admin()'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='venue_subscription_payments'
      AND policyname='venue_subscription_payments_super_admin_select'
      AND cmd='SELECT' AND qual='app_private.is_super_admin()'
  ) THEN
    RAISE EXCEPTION 'admin_subscription_analytics_rls_precondition_failed';
  END IF;
END $$;

GRANT SELECT ON public.venue_subscriptions, public.venue_subscription_payments TO authenticated;
