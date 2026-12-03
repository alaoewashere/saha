-- Publicly serve only venue photos that a Super Admin has verified externally.
-- The source onboarding objects remain in the private venue-onboarding bucket.
-- Intended target: isolated saha-publishing-dev only; Production is excluded.
-- Do not apply until the exact target and this file's SHA-256 are approved.

CREATE TABLE IF NOT EXISTS public.venue_public_details (
  venue_id uuid PRIMARY KEY REFERENCES public.venues(id) ON DELETE CASCADE,
  description text CHECK (description IS NULL OR length(description) <= 3000),
  public_address text CHECK (public_address IS NULL OR length(public_address) <= 500),
  features text[] NOT NULL DEFAULT '{}' CHECK (cardinality(features) <= 16),
  cover_photo_url text CHECK (cover_photo_url IS NULL OR cover_photo_url ~ '^https://'),
  media_verified_at timestamptz,
  media_evidence_ref text,
  CHECK (cover_photo_url IS NULL OR (media_verified_at IS NOT NULL AND media_evidence_ref IS NOT NULL AND length(btrim(media_evidence_ref)) > 0))
);

ALTER TABLE public.venue_public_details ENABLE ROW LEVEL SECURITY;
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
    OR (auth.role() = 'authenticated' AND app_private.is_super_admin())
  );
REVOKE ALL ON public.venue_public_details FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT (venue_id, description, public_address, features, cover_photo_url)
  ON public.venue_public_details TO anon, authenticated;

CREATE TABLE IF NOT EXISTS public.venue_public_media (
  -- Keep this reviewed snapshot when the editor replaces mutable photo rows.
  venue_photo_id uuid PRIMARY KEY,
  venue_id uuid NOT NULL REFERENCES public.venues(id) ON DELETE CASCADE,
  public_path text NOT NULL UNIQUE CHECK (
    public_path ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}-[0-9a-f]{64}-[0-9a-f-]{36}[.](jpg|png|webp)$'
  ),
  public_url text NOT NULL CHECK (public_url ~ '^https://[^[:space:]]+$' AND length(public_url) <= 2048),
  content_type text NOT NULL CHECK (content_type IN ('image/jpeg', 'image/png', 'image/webp')),
  byte_size bigint NOT NULL CHECK (byte_size BETWEEN 12 AND 10485760),
  sha256 text NOT NULL CHECK (sha256 ~ '^[0-9a-f]{64}$'),
  position smallint NOT NULL CHECK (position BETWEEN 0 AND 9),
  published_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  UNIQUE (venue_id, position),
  CHECK (
    (content_type = 'image/jpeg' AND public_path LIKE '%.jpg') OR
    (content_type = 'image/png' AND public_path LIKE '%.png') OR
    (content_type = 'image/webp' AND public_path LIKE '%.webp')
  )
);
CREATE INDEX IF NOT EXISTS venue_public_media_visible_order
  ON public.venue_public_media(venue_id, position);

ALTER TABLE public.venue_public_media ENABLE ROW LEVEL SECURITY;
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
    OR (auth.role() = 'authenticated' AND app_private.is_super_admin())
  );
REVOKE ALL ON public.venue_public_media FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT (venue_id, public_url, position)
  ON public.venue_public_media TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.admin_can_publish_venue_media(p_venue uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT auth.role() = 'authenticated'
    AND app_private.is_super_admin()
    AND EXISTS (
      SELECT 1 FROM public.venues AS v
      WHERE v.id = p_venue
        AND v.publication_status = 'published'
        AND v.archived_at IS NULL
    )
    AND EXISTS (
      SELECT 1 FROM storage.buckets AS b
      WHERE b.id = 'venue-public-media'
        AND b.public
        AND b.file_size_limit <= 10485760
        AND b.allowed_mime_types @> ARRAY['image/jpeg','image/png','image/webp']::text[]
    );
$$;
REVOKE ALL ON FUNCTION public.admin_can_publish_venue_media(uuid)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.admin_can_publish_venue_media(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_publish_venue_media(
  p_venue uuid,
  p_media jsonb,
  p_scan_reference text,
  p_reason text
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  actor uuid := app_private.current_actor_id();
  venue_row public.venues%ROWTYPE;
  media_count integer;
  distinct_count integer;
  source_count integer;
  removed_paths jsonb;
  media_state jsonb;
  first_cover_url text;
  now_at timestamptz := pg_catalog.clock_timestamp();
BEGIN
  IF auth.role() <> 'authenticated'
     OR NOT app_private.is_super_admin()
     OR p_venue IS NULL
     OR pg_catalog.length(pg_catalog.btrim(coalesce(p_scan_reference, ''))) NOT BETWEEN 3 AND 200
     OR pg_catalog.length(pg_catalog.btrim(coalesce(p_reason, ''))) NOT BETWEEN 1 AND 500
     OR p_media IS NULL
     OR pg_catalog.jsonb_typeof(p_media) <> 'array'
     OR pg_catalog.jsonb_array_length(p_media) NOT BETWEEN 1 AND 10 THEN
    RAISE EXCEPTION 'not_authorized_or_invalid_media_release' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO venue_row
  FROM public.venues AS v
  WHERE v.id = p_venue
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'venue_not_found' USING ERRCODE = 'P0002';
  END IF;
  IF venue_row.publication_status <> 'published' OR venue_row.archived_at IS NOT NULL THEN
    RAISE EXCEPTION 'venue_not_public' USING ERRCODE = '55000';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM storage.buckets AS b
    WHERE b.id = 'venue-public-media'
      AND b.public
      AND b.file_size_limit <= 10485760
      AND b.allowed_mime_types @> ARRAY['image/jpeg','image/png','image/webp']::text[]
  ) THEN
    RAISE EXCEPTION 'public_media_bucket_unavailable' USING ERRCODE = '55000';
  END IF;

  SELECT pg_catalog.count(*), pg_catalog.count(DISTINCT item->>'photo_id')
  INTO media_count, distinct_count
  FROM pg_catalog.jsonb_array_elements(p_media) AS entry(item);
  SELECT pg_catalog.count(*) INTO source_count
  FROM public.venue_photos AS p
  WHERE p.venue_id = p_venue AND p.storage_path IS NOT NULL;
  IF media_count <> distinct_count OR media_count <> source_count THEN
    RAISE EXCEPTION 'venue_media_set_changed' USING ERRCODE = '55000';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_catalog.jsonb_array_elements(p_media) AS entry(item)
    LEFT JOIN public.venue_photos AS p
      ON p.id = (item->>'photo_id')::uuid
     AND p.venue_id = p_venue
     AND p.storage_path = item->>'source_storage_path'
    LEFT JOIN storage.objects AS o
      ON o.bucket_id = 'venue-onboarding'
     AND o.name = item->>'source_storage_path'
    WHERE p.id IS NULL
       OR o.name IS NULL
       OR (item->>'position') !~ '^(0|[1-9])$'
       OR (item->>'position')::smallint <> p.position
       OR (item->>'sha256') !~ '^[0-9a-f]{64}$'
       OR (item->>'release_id') !~ '^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
       OR (item->>'byte_size') !~ '^[0-9]+$'
       OR (item->>'byte_size')::bigint NOT BETWEEN 12 AND 10485760
       OR item->>'content_type' NOT IN ('image/jpeg','image/png','image/webp')
       OR item->>'public_path' <> p_venue::text || '/' || p.id::text || '-' || (item->>'sha256') || '-' || (item->>'release_id') ||
          CASE item->>'content_type' WHEN 'image/jpeg' THEN '.jpg' WHEN 'image/png' THEN '.png' WHEN 'image/webp' THEN '.webp' END
       OR item->>'public_url' NOT LIKE 'https://%/storage/v1/object/public/venue-public-media/' || (item->>'public_path')
       OR coalesce(o.metadata->>'mimetype', '') <> item->>'content_type'
       OR CASE WHEN coalesce(o.metadata->>'size', '') ~ '^[0-9]+$'
               THEN (o.metadata->>'size')::bigint ELSE -1 END <> (item->>'byte_size')::bigint
  ) THEN
    RAISE EXCEPTION 'invalid_venue_media_release_item' USING ERRCODE = '22023';
  END IF;

  SELECT coalesce(pg_catalog.jsonb_agg(m.public_path), '[]'::jsonb)
  INTO removed_paths
  FROM public.venue_public_media AS m
  WHERE m.venue_id = p_venue
    AND NOT EXISTS (
      SELECT 1 FROM pg_catalog.jsonb_array_elements(p_media) AS entry(item)
      WHERE item->>'photo_id' = m.venue_photo_id::text
        AND item->>'public_path' = m.public_path
    );

  DELETE FROM public.venue_public_media WHERE venue_id = p_venue;

  INSERT INTO public.venue_public_media (
    venue_photo_id, venue_id, public_path, public_url,
    content_type, byte_size, sha256, position, published_at
  )
  SELECT (item->>'photo_id')::uuid, p_venue, item->>'public_path', item->>'public_url',
         item->>'content_type', (item->>'byte_size')::bigint,
         item->>'sha256', (item->>'position')::smallint, now_at
  FROM pg_catalog.jsonb_array_elements(p_media) AS entry(item);

  SELECT m.public_url INTO first_cover_url
  FROM public.venue_public_media AS m
  WHERE m.venue_id = p_venue
  ORDER BY m.position
  LIMIT 1;

  INSERT INTO public.venue_public_details (
    venue_id, description, public_address, features,
    cover_photo_url, media_verified_at, media_evidence_ref
  )
  VALUES (
    p_venue,
    pg_catalog.left(venue_row.description, 3000),
    pg_catalog.left(venue_row.address, 500),
    ARRAY(
      SELECT f.label FROM public.venue_facilities AS f
      WHERE f.venue_id = p_venue ORDER BY f.label LIMIT 16
    ),
    first_cover_url, now_at, pg_catalog.btrim(p_scan_reference)
  )
  ON CONFLICT (venue_id) DO UPDATE
    SET description = EXCLUDED.description,
        public_address = EXCLUDED.public_address,
        features = EXCLUDED.features,
        cover_photo_url = EXCLUDED.cover_photo_url,
        media_verified_at = EXCLUDED.media_verified_at,
        media_evidence_ref = EXCLUDED.media_evidence_ref;

  SELECT coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'photo_id', m.venue_photo_id,
    'public_path', m.public_path,
    'content_type', m.content_type,
    'byte_size', m.byte_size,
    'sha256', m.sha256,
    'position', m.position
  ) ORDER BY m.position), '[]'::jsonb)
  INTO media_state
  FROM public.venue_public_media AS m
  WHERE m.venue_id = p_venue;

  INSERT INTO public.audit_events (
    actor_user_id, actor_role, action, entity_type, entity_id,
    operation_id, reason, before_state, after_state
  )
  VALUES (
    actor, 'super_admin', 'venue.photos_published', 'venue', p_venue::text,
    pg_catalog.gen_random_uuid(), pg_catalog.btrim(p_reason),
    pg_catalog.jsonb_build_object('public_media_count', source_count),
    pg_catalog.jsonb_build_object(
      'public_media_count', media_count,
      'scan_evidence_reference', pg_catalog.btrim(p_scan_reference),
      'media', media_state
    )
  );

  RETURN pg_catalog.jsonb_build_object('removed_paths', removed_paths, 'published_count', media_count);
END;
$$;

REVOKE ALL ON FUNCTION public.admin_publish_venue_media(uuid, jsonb, text, text)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.admin_publish_venue_media(uuid, jsonb, text, text)
  TO authenticated;

NOTIFY pgrst, 'reload schema';
