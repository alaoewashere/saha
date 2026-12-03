-- Public catalog rows are already restricted to published, active venues.
-- Do not invoke the private Super Admin predicate from an anon-readable policy:
-- PostgreSQL may evaluate the OR branch even when auth.role() is not
-- 'authenticated', and anon has no EXECUTE grant on that private function.
-- Super Admin management reads the underlying authorized venue/photo records.

DROP POLICY IF EXISTS public_field_details ON public.venue_public_details;
CREATE POLICY public_field_details ON public.venue_public_details
  FOR SELECT TO anon, authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.venues AS v
      JOIN public.markets AS m ON m.id = v.market_id AND m.is_enabled
      JOIN public.cities AS c ON c.id = v.city_id AND c.market_id = v.market_id AND c.is_enabled
      WHERE v.id = venue_id
        AND v.publication_status = 'published'
        AND v.archived_at IS NULL
    )
  );

DROP POLICY IF EXISTS published_venue_media_read ON public.venue_public_media;
CREATE POLICY published_venue_media_read ON public.venue_public_media
  FOR SELECT TO anon, authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.venues AS v
      JOIN public.markets AS m ON m.id = v.market_id AND m.is_enabled
      JOIN public.cities AS c ON c.id = v.city_id AND c.market_id = v.market_id AND c.is_enabled
      WHERE v.id = venue_id
        AND v.publication_status = 'published'
        AND v.archived_at IS NULL
    )
  );
