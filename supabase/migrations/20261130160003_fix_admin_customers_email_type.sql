-- Match the declared text result for auth.users.email (varchar).
CREATE OR REPLACE FUNCTION public.admin_list_customers(p_search text DEFAULT NULL,p_limit integer DEFAULT 100)
RETURNS TABLE(customer_id uuid,email text,display_name text,created_at timestamptz,booking_count bigint,
  is_suspended boolean,suspension_reason text)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE actor uuid:=auth.uid(); needle text:=nullif(btrim(p_search),'');
BEGIN
  IF actor IS NULL OR actor IS DISTINCT FROM app_private.current_actor_id() OR NOT app_private.is_super_admin() THEN
    RAISE EXCEPTION 'super_admin_required' USING ERRCODE='42501';
  END IF;
  RETURN QUERY SELECT u.id,u.email::text,coalesce(nullif(pr.display_name,''),'Customer'),u.created_at,
    count(b.id),coalesce(cs.is_active,false),CASE WHEN cs.is_active THEN cs.reason ELSE NULL END
  FROM auth.users u LEFT JOIN public.profiles pr ON pr.user_id=u.id
  LEFT JOIN public.bookings b ON b.customer_id=u.id AND b.booking_kind='customer'
  LEFT JOIN public.customer_suspensions cs ON cs.user_id=u.id
  WHERE NOT coalesce(u.is_anonymous,false)
    AND NOT EXISTS(SELECT 1 FROM public.platform_roles r WHERE r.user_id=u.id AND r.revoked_at IS NULL)
    AND NOT EXISTS(SELECT 1 FROM public.venue_memberships vm WHERE vm.user_id=u.id AND vm.revoked_at IS NULL
      AND (vm.active_until IS NULL OR vm.active_until>statement_timestamp()))
    AND (needle IS NULL OR u.email ILIKE '%'||needle||'%' OR pr.display_name ILIKE '%'||needle||'%')
  GROUP BY u.id,u.email,pr.display_name,u.created_at,cs.is_active,cs.reason
  ORDER BY u.created_at DESC LIMIT greatest(1,least(coalesce(p_limit,100),200));
END $$;

REVOKE ALL ON FUNCTION public.admin_list_customers(text,integer) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.admin_list_customers(text,integer) TO authenticated;
