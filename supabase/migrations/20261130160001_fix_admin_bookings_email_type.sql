-- Correct the declared text result for auth.users.email (varchar).
CREATE OR REPLACE FUNCTION public.admin_list_bookings(p_status text DEFAULT NULL, p_limit integer DEFAULT 100)
RETURNS TABLE(booking_id uuid,venue_id uuid,venue_name text,market_id text,currency_code text,
  customer_id uuid,customer_name text,customer_email text,owner_user_id uuid,owner_name text,
  booking_status text,slot_start timestamptz,slot_end timestamptz,price_minor bigint,
  amount_due_minor bigint,verified_amount_minor bigint,amount_to_send_minor bigint,
  payment_option text,created_at timestamptz)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE actor uuid:=auth.uid();
BEGIN
  IF actor IS NULL OR actor IS DISTINCT FROM app_private.current_actor_id() OR NOT app_private.is_super_admin() THEN
    RAISE EXCEPTION 'super_admin_required' USING ERRCODE='42501';
  END IF;
  IF p_status IS NOT NULL AND p_status NOT IN ('held','receipt_submitted','confirmed','rejected','expired','cancelled') THEN
    RAISE EXCEPTION 'invalid_booking_filter' USING ERRCODE='22023';
  END IF;
  RETURN QUERY SELECT b.id,v.id,v.display_name,b.market_id,b.currency_code,b.customer_id,
    coalesce(nullif(pr.display_name,''),b.customer_label,'Customer'),u.email::text,m.user_id,mp.display_name,
    b.status,b.slot_start,b.slot_end,b.price_minor,b.amount_due_minor,p.verified_amount_minor,
    p.amount_to_send_minor,b.payment_option,b.created_at
  FROM public.bookings b
  JOIN public.venues v ON v.id=b.venue_id
  LEFT JOIN public.profiles pr ON pr.user_id=b.customer_id
  LEFT JOIN auth.users u ON u.id=b.customer_id
  LEFT JOIN public.booking_payments p ON p.booking_id=b.id
  LEFT JOIN LATERAL (SELECT vm.user_id FROM public.venue_memberships vm WHERE vm.venue_id=v.id
    AND vm.revoked_at IS NULL AND (vm.active_until IS NULL OR vm.active_until>statement_timestamp())
    ORDER BY vm.active_from DESC LIMIT 1) m ON true
  LEFT JOIN public.profiles mp ON mp.user_id=m.user_id
  WHERE p_status IS NULL OR b.status=p_status
  ORDER BY b.slot_start DESC LIMIT greatest(1,least(coalesce(p_limit,100),200));
END $$;

REVOKE ALL ON FUNCTION public.admin_list_bookings(text,integer) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.admin_list_bookings(text,integer) TO authenticated;
