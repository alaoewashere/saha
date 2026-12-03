-- Private owner onboarding persistence. This migration does not change review decisions.
ALTER TABLE public.profiles
  ADD COLUMN onboarding_draft jsonb NOT NULL DEFAULT '{}'::jsonb,
  ADD COLUMN onboarding_step text NOT NULL DEFAULT 'name'
    CHECK (onboarding_step IN ('name','market','phone','city','field-name','location','address','price-hours','photos-facilities','review')),
  ADD COLUMN approval_celebration_seen_at timestamptz;

ALTER TABLE public.venue_applications
  ADD COLUMN submission_key uuid,
  ADD COLUMN application_extra jsonb NOT NULL DEFAULT '{}'::jsonb,
  ADD COLUMN reviewed_step_keys text[] NOT NULL DEFAULT '{}';

CREATE UNIQUE INDEX venue_applications_owner_submission_key
  ON public.venue_applications(applicant_user_id, submission_key)
  WHERE submission_key IS NOT NULL;

CREATE OR REPLACE FUNCTION public.owner_save_onboarding_draft(p_draft jsonb,p_step text)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,app_private,auth AS $$
DECLARE actor uuid:=app_private.current_actor_id();
BEGIN
  IF actor IS NULL OR NOT EXISTS(SELECT 1 FROM auth.users u WHERE u.id=actor AND NOT u.is_anonymous AND u.deleted_at IS NULL)
    OR p_step NOT IN ('name','market','phone','city','field-name','location','address','price-hours','photos-facilities','review')
    OR jsonb_typeof(p_draft) <> 'object' OR octet_length(p_draft::text)>65536 THEN
    RAISE EXCEPTION 'invalid_onboarding_draft' USING ERRCODE='22023';
  END IF;
  INSERT INTO public.profiles(user_id,onboarding_draft,onboarding_step)
  VALUES(actor,p_draft,p_step)
  ON CONFLICT(user_id) DO UPDATE SET onboarding_draft=EXCLUDED.onboarding_draft,
    onboarding_step=EXCLUDED.onboarding_step,updated_at=statement_timestamp();
  RETURN true;
END $$;

CREATE OR REPLACE FUNCTION public.owner_clear_onboarding_draft()
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,app_private AS $$
DECLARE actor uuid:=app_private.current_actor_id();
BEGIN
  IF actor IS NULL OR NOT EXISTS(SELECT 1 FROM auth.users u WHERE u.id=actor AND NOT u.is_anonymous AND u.deleted_at IS NULL) THEN
    RAISE EXCEPTION 'authenticated_owner_account_required' USING ERRCODE='42501';
  END IF;
  UPDATE public.profiles SET onboarding_draft='{}'::jsonb,onboarding_step='name',updated_at=statement_timestamp()
  WHERE user_id=actor;
  RETURN true;
END $$;

CREATE OR REPLACE FUNCTION public.owner_mark_approval_celebration_seen()
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,app_private AS $$
DECLARE actor uuid:=app_private.current_actor_id();
BEGIN
  IF actor IS NULL OR NOT app_private.is_active_owner_session()
    OR NOT EXISTS(SELECT 1 FROM public.venue_applications WHERE applicant_user_id=actor AND status='approved')
    OR NOT EXISTS(SELECT 1 FROM public.venue_memberships WHERE user_id=actor AND revoked_at IS NULL) THEN
    RAISE EXCEPTION 'approved_owner_membership_required' USING ERRCODE='42501';
  END IF;
  UPDATE public.profiles SET approval_celebration_seen_at=coalesce(approval_celebration_seen_at,statement_timestamp()),updated_at=statement_timestamp()
    WHERE user_id=actor;
  RETURN true;
END $$;

CREATE FUNCTION public.owner_submit_venue_application_idempotent(
  p_submission_key uuid,p_owner_name text,p_market text,p_city uuid,p_name text,p_area text,p_address text,
  p_latitude numeric,p_longitude numeric,p_description text,p_phone text,p_hourly_minor bigint,p_extra jsonb
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,app_private,auth AS $$
DECLARE actor uuid:=app_private.current_actor_id(); app_id uuid; currency text; existing public.venue_applications%ROWTYPE;
BEGIN
  IF actor IS NULL OR NOT EXISTS(SELECT 1 FROM auth.users u WHERE u.id=actor AND NOT u.is_anonymous AND u.deleted_at IS NULL)
    OR p_submission_key IS NULL OR jsonb_typeof(coalesce(p_extra,'{}'::jsonb)) <> 'object'
    OR octet_length(coalesce(p_extra,'{}'::jsonb)::text)>65536 THEN
    RAISE EXCEPTION 'invalid_application_submission' USING ERRCODE='22023';
  END IF;
  IF jsonb_typeof(coalesce(p_extra,'{}'::jsonb)->'photo_paths')='array'
    AND jsonb_array_length(coalesce(p_extra,'{}'::jsonb)->'photo_paths')>6 THEN
    RAISE EXCEPTION 'too_many_application_photos' USING ERRCODE='22023';
  END IF;
  IF EXISTS(
    SELECT 1 FROM jsonb_array_elements_text(coalesce(p_extra,'{}'::jsonb)->'photo_paths') AS path(value)
    WHERE value NOT LIKE actor::text||'/%'
      OR NOT EXISTS(SELECT 1 FROM storage.objects o WHERE o.bucket_id='venue-onboarding' AND o.name=value)
  ) THEN RAISE EXCEPTION 'invalid_application_photo_path' USING ERRCODE='22023'; END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(actor::text||':'||p_submission_key::text,0));
  SELECT id INTO app_id FROM public.venue_applications
    WHERE applicant_user_id=actor AND submission_key=p_submission_key;
  IF app_id IS NOT NULL THEN RETURN app_id; END IF;
  SELECT * INTO existing FROM public.venue_applications
    WHERE applicant_user_id=actor AND status='changes_requested'
    ORDER BY created_at DESC LIMIT 1 FOR UPDATE;
  IF FOUND THEN
    IF length(btrim(coalesce(p_owner_name,''))) NOT BETWEEN 2 AND 120
      OR length(btrim(coalesce(p_name,''))) NOT BETWEEN 2 AND 160
      OR length(btrim(coalesce(p_address,''))) NOT BETWEEN 3 AND 500
      OR p_hourly_minor IS NULL OR p_hourly_minor<=0
      OR p_latitude IS NULL OR p_longitude IS NULL
      OR p_latitude NOT BETWEEN -90 AND 90 OR p_longitude NOT BETWEEN -180 AND 180
      OR (p_area IS NOT NULL AND length(btrim(p_area)) NOT BETWEEN 1 AND 160)
      OR (p_description IS NOT NULL AND length(btrim(p_description))>4000)
      OR (p_phone IS NOT NULL AND length(btrim(p_phone)) NOT BETWEEN 5 AND 32) THEN
      RAISE EXCEPTION 'invalid_application' USING ERRCODE='22023';
    END IF;
    SELECT m.currency_code INTO currency FROM public.markets m JOIN public.cities c ON c.market_id=m.id
      WHERE m.id=p_market AND c.id=p_city AND m.is_enabled AND c.is_enabled;
    IF NOT FOUND THEN RAISE EXCEPTION 'invalid_market_city' USING ERRCODE='22023'; END IF;
    UPDATE public.profiles SET display_name=btrim(p_owner_name),updated_at=statement_timestamp() WHERE user_id=actor;
    UPDATE public.venue_applications SET market_id=p_market,city_id=p_city,display_name=btrim(p_name),
      area=nullif(btrim(p_area),''),address=btrim(p_address),latitude=p_latitude,longitude=p_longitude,
      description=nullif(btrim(p_description),''),contact_phone=nullif(btrim(p_phone),''),
      hourly_price_minor=p_hourly_minor,currency_code=currency,status='submitted',review_reason=NULL,
      reviewed_by=NULL,reviewed_at=NULL,submission_key=p_submission_key,application_extra=coalesce(p_extra,'{}'::jsonb),
      updated_at=statement_timestamp() WHERE id=existing.id AND applicant_user_id=actor;
    INSERT INTO public.audit_events(actor_user_id,actor_role,action,entity_type,entity_id,operation_id,reason,after_state)
      VALUES(actor,'customer','venue.application_resubmitted','venue_application',existing.id::text,gen_random_uuid(),
        'Owner resubmitted requested onboarding changes',jsonb_build_object('status','submitted','submission_key',p_submission_key));
    UPDATE public.profiles SET onboarding_draft='{}'::jsonb,onboarding_step='name',updated_at=statement_timestamp()
      WHERE user_id=actor;
    RETURN existing.id;
  END IF;
  app_id:=public.owner_submit_venue_application_details(
    p_owner_name,p_market,p_city,p_name,p_area,p_address,p_latitude,p_longitude,p_description,p_phone,p_hourly_minor
  );
  UPDATE public.venue_applications SET submission_key=p_submission_key,application_extra=coalesce(p_extra,'{}'::jsonb)
    WHERE id=app_id AND applicant_user_id=actor;
  UPDATE public.profiles SET onboarding_draft='{}'::jsonb,onboarding_step='name',updated_at=statement_timestamp()
    WHERE user_id=actor;
  RETURN app_id;
END $$;

CREATE FUNCTION public.admin_review_venue_application_with_steps(
  p_application uuid,p_decision text,p_reason text,p_step_keys text[]
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,app_private AS $$
DECLARE result_id uuid; allowed text[]:=ARRAY['name','market','phone','city','field-name','location','address','price-hours','photos-facilities','review'];
BEGIN
  IF NOT app_private.is_super_admin() OR p_decision NOT IN ('approved','changes_requested','rejected')
    OR (p_decision='changes_requested' AND (coalesce(cardinality(p_step_keys),0)=0 OR NOT (p_step_keys <@ allowed)
      OR cardinality(p_step_keys)<>(SELECT count(DISTINCT step_key) FROM unnest(p_step_keys) AS s(step_key))))
    OR (p_decision<>'changes_requested' AND coalesce(cardinality(p_step_keys),0)>0) THEN
    RAISE EXCEPTION 'invalid_review_steps' USING ERRCODE='22023';
  END IF;
  result_id:=public.admin_review_venue_application(p_application,p_decision,p_reason);
  UPDATE public.venue_applications SET reviewed_step_keys=coalesce(p_step_keys,'{}'::text[])
    WHERE id=p_application;
  RETURN result_id;
END $$;

REVOKE ALL ON FUNCTION public.owner_save_onboarding_draft(jsonb,text),public.owner_clear_onboarding_draft(),
  public.owner_mark_approval_celebration_seen(),
  public.admin_review_venue_application_with_steps(uuid,text,text,text[]),
  public.owner_submit_venue_application_idempotent(uuid,text,text,uuid,text,text,text,numeric,numeric,text,text,bigint,jsonb)
  FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.owner_save_onboarding_draft(jsonb,text),public.owner_clear_onboarding_draft(),
  public.owner_mark_approval_celebration_seen(),
  public.admin_review_venue_application_with_steps(uuid,text,text,text[]),
  public.owner_submit_venue_application_idempotent(uuid,text,text,uuid,text,text,text,numeric,numeric,text,text,bigint,jsonb)
  TO authenticated;

INSERT INTO storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
VALUES('venue-onboarding','venue-onboarding',false,10485760,ARRAY['image/jpeg','image/png','image/webp'])
ON CONFLICT(id) DO UPDATE SET public=false,file_size_limit=10485760,
  allowed_mime_types=ARRAY['image/jpeg','image/png','image/webp'];

CREATE POLICY venue_onboarding_owner_insert ON storage.objects FOR INSERT TO authenticated
WITH CHECK (bucket_id='venue-onboarding' AND (storage.foldername(name))[1]=app_private.current_actor_id()::text
  AND auth.uid()=app_private.current_actor_id());
CREATE POLICY venue_onboarding_owner_read ON storage.objects FOR SELECT TO authenticated
USING (bucket_id='venue-onboarding' AND ((storage.foldername(name))[1]=app_private.current_actor_id()::text
  OR app_private.is_super_admin()));
CREATE POLICY venue_onboarding_owner_delete ON storage.objects FOR DELETE TO authenticated
USING (bucket_id='venue-onboarding' AND (storage.foldername(name))[1]=app_private.current_actor_id()::text
  AND auth.uid()=app_private.current_actor_id());
