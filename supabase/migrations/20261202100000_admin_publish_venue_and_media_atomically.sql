-- Publish a field and release its validated photos in the same database transaction.
-- Storage copies are uploaded by the trusted server action first; this RPC atomically
-- commits the listing/trial and public photo metadata, or rolls both back on failure.

CREATE OR REPLACE FUNCTION public.admin_publish_venue_and_media(
  p_venue uuid,
  p_reason text,
  p_scan_reference text,
  p_payment_destination_reference text,
  p_confirm_media_scan boolean,
  p_confirm_payment_destination boolean,
  p_confirm_trial_start boolean,
  p_media jsonb
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  media_result jsonb;
BEGIN
  IF auth.role() <> 'authenticated'
     OR NOT app_private.is_super_admin() THEN
    RAISE EXCEPTION 'not_authorized_or_invalid_publication'
      USING ERRCODE = '42501';
  END IF;

  -- These calls share this transaction. Any publication or media validation error
  -- rolls back both the venue/trial change and the public media metadata.
  PERFORM public.admin_publish_venue(
    p_venue,
    p_reason,
    p_scan_reference,
    p_payment_destination_reference,
    p_confirm_media_scan,
    p_confirm_payment_destination,
    p_confirm_trial_start
  );

  media_result := public.admin_publish_venue_media(
    p_venue,
    p_media,
    p_scan_reference,
    p_reason
  );

  RETURN pg_catalog.jsonb_build_object(
    'published', true,
    'published_count', media_result->'published_count',
    'removed_paths', coalesce(media_result->'removed_paths', '[]'::jsonb)
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_publish_venue_and_media(
  uuid, text, text, text, boolean, boolean, boolean, jsonb
) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.admin_publish_venue_and_media(
  uuid, text, text, text, boolean, boolean, boolean, jsonb
) TO authenticated;

NOTIFY pgrst, 'reload schema';
