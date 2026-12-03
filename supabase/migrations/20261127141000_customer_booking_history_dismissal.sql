-- Let customers hide finished booking rows without deleting booking or payment history.

CREATE TABLE public.customer_booking_dismissals (
  booking_id uuid PRIMARY KEY REFERENCES public.bookings(id) ON DELETE RESTRICT,
  customer_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  dismissed_at timestamptz NOT NULL DEFAULT clock_timestamp()
);

ALTER TABLE public.customer_booking_dismissals ENABLE ROW LEVEL SECURITY;

CREATE POLICY customer_booking_dismissals_select_own
  ON public.customer_booking_dismissals
  FOR SELECT TO authenticated
  USING (customer_id = app_private.current_actor_id());

REVOKE ALL ON TABLE public.customer_booking_dismissals FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT ON TABLE public.customer_booking_dismissals TO authenticated;

CREATE FUNCTION public.customer_hide_booking(p_booking_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, app_private AS $$
DECLARE
  actor uuid := app_private.current_actor_id();
  booking_status text;
  booking_end timestamptz;
BEGIN
  IF actor IS NULL OR p_booking_id IS NULL THEN
    RAISE EXCEPTION 'booking_not_dismissible' USING ERRCODE = '42501';
  END IF;

  SELECT status, slot_end INTO booking_status, booking_end
    FROM public.bookings
    WHERE id = p_booking_id AND customer_id = actor
    FOR SHARE;

  IF NOT FOUND OR NOT (
    booking_status IN ('expired', 'cancelled') OR
    (booking_status = 'confirmed' AND booking_end <= clock_timestamp())
  ) THEN
    RAISE EXCEPTION 'booking_not_dismissible' USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.customer_booking_dismissals (booking_id, customer_id)
    VALUES (p_booking_id, actor)
    ON CONFLICT (booking_id) DO NOTHING;
END;
$$;

REVOKE ALL ON FUNCTION public.customer_hide_booking(uuid) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.customer_hide_booking(uuid) TO authenticated;
