-- The hosted audit_events.actor_role constraint uses the canonical role label
-- "venue_owner"; owner_set_venue_payment_details previously wrote "venue_admin".
-- Keep the membership/session role unchanged and align only the audit label.
CREATE OR REPLACE FUNCTION public.owner_set_venue_payment_details(
  p_venue_id uuid, p_account_holder_name text, p_bank_name text,
  p_iban text, p_reason text DEFAULT NULL
)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public, app_private AS $$
DECLARE
  actor uuid := app_private.current_actor_id();
  venue_row public.venues%ROWTYPE;
  old_row public.venue_payment_details%ROWTYPE;
  admin_actor boolean := app_private.is_super_admin();
  otp_required boolean := app_private.booking_owner_payment_details_otp_required();
BEGIN
  IF actor IS NULL OR NOT (admin_actor OR
      (app_private.is_active_owner_session() AND app_private.owns_venue(p_venue_id))) THEN
    RAISE EXCEPTION 'venue_owner_or_super_admin_required' USING ERRCODE = '42501';
  END IF;
  IF NOT admin_actor AND otp_required AND NOT app_private.booking_has_recent_otp() THEN
    RAISE EXCEPTION 'fresh_otp_required' USING ERRCODE = '42501';
  END IF;
  IF p_reason IS NOT NULL AND length(btrim(p_reason)) > 500 THEN
    RAISE EXCEPTION 'reason_too_long' USING ERRCODE = '22023';
  END IF;
  SELECT * INTO venue_row FROM public.venues WHERE id = p_venue_id FOR SHARE;
  IF NOT FOUND OR venue_row.market_id NOT IN ('IQ', 'TR')
     OR p_account_holder_name IS NULL OR length(btrim(p_account_holder_name)) NOT BETWEEN 1 AND 120
     OR p_bank_name IS NULL OR length(btrim(p_bank_name)) NOT BETWEEN 1 AND 120
     OR NOT app_private.booking_iban_is_valid(venue_row.market_id, p_iban) THEN
    RAISE EXCEPTION 'invalid_venue_payment_details' USING ERRCODE = '22023';
  END IF;
  SELECT * INTO old_row FROM public.venue_payment_details WHERE venue_id = p_venue_id FOR UPDATE;
  INSERT INTO public.venue_payment_details
    (venue_id, market_id, currency_code, account_holder_name, bank_name, iban,
     is_active, verified_otp_at, updated_by, updated_at)
  VALUES
    (p_venue_id, venue_row.market_id, venue_row.currency_code,
     btrim(p_account_holder_name), btrim(p_bank_name),
     upper(regexp_replace(btrim(p_iban), '\s', '', 'g')), true,
     CASE WHEN admin_actor OR NOT otp_required THEN NULL ELSE clock_timestamp() END,
     actor, clock_timestamp())
  ON CONFLICT (venue_id) DO UPDATE SET
    market_id = EXCLUDED.market_id, currency_code = EXCLUDED.currency_code,
    account_holder_name = EXCLUDED.account_holder_name, bank_name = EXCLUDED.bank_name,
    iban = EXCLUDED.iban, is_active = true,
    verified_otp_at = EXCLUDED.verified_otp_at,
    updated_by = EXCLUDED.updated_by, updated_at = EXCLUDED.updated_at;
  INSERT INTO public.audit_events
    (actor_user_id, actor_role, action, entity_type, entity_id, operation_id,
     reason, before_state, after_state)
  VALUES
    (actor, CASE WHEN admin_actor THEN 'super_admin' ELSE 'venue_owner' END,
     'venue.payment_details.updated', 'venue_payment_details', p_venue_id::text,
     gen_random_uuid(), coalesce(nullif(btrim(p_reason), ''), 'Owner updated venue payment details'),
     CASE WHEN old_row.venue_id IS NULL THEN NULL ELSE
       jsonb_build_object('market_id', old_row.market_id, 'currency_code', old_row.currency_code,
         'account_holder_name', old_row.account_holder_name, 'bank_name', old_row.bank_name,
         'is_active', old_row.is_active) END,
     jsonb_build_object('market_id', venue_row.market_id, 'currency_code', venue_row.currency_code,
       'account_holder_name', btrim(p_account_holder_name), 'bank_name', btrim(p_bank_name),
       'is_active', true));
END;
$$;
