'use server';

import { redirect } from 'next/navigation';
import { createSupabaseServerClient } from '../../../../lib/supabase/server';
import { isValidMarketIban, parseMinorAmount } from '../../../../lib/venue-application.mjs';

const allowedSteps = new Set([
  'name', 'market', 'phone', 'city', 'field-name', 'location', 'address',
  'price-hours', 'photos-facilities', 'review',
]);

export async function saveOwnerOnboardingDraft(input: {
  draft: Record<string, unknown>;
  step: string;
}) {
  if (!allowedSteps.has(input.step)) return { ok: false, message: 'invalid_step' };
  const supabase = await createSupabaseServerClient();
  const { data: { user }, error: authError } = await supabase.auth.getUser();
  if (authError || !user || user.is_anonymous) return { ok: false, message: 'sign_in_required' };
  const { error } = await supabase.rpc('owner_save_onboarding_draft', {
    p_draft: input.draft,
    p_step: input.step,
  });
  return error ? { ok: false, message: 'draft_save_failed' } : { ok: true };
}

export async function submitOwnerOnboarding(input: {
  locale: string;
  submissionKey: string;
  draft: Record<string, unknown>;
  hourlyPrice: string;
  additionalVenue?: boolean;
}) {
  const locale = ['en', 'tr', 'ar'].includes(input.locale) ? input.locale : 'en';
  const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
  const d = input.draft;
  const amount = parseMinorAmount(input.hourlyPrice, String(d.market ?? ''));
  const accountHolder = String(d.paymentAccountHolder ?? '').trim();
  const bankName = String(d.paymentBankName ?? '').trim();
  const iban = String(d.paymentIban ?? '').replace(/\s/g, '').toUpperCase();
  if (accountHolder.length < 1 || accountHolder.length > 120
    || bankName.length < 1 || bankName.length > 120
    || !isValidMarketIban(iban, String(d.market ?? ''))) {
    return { ok: false, message: 'invalid_payment_details' };
  }
  const hasPoint = d.latitude !== null && d.latitude !== undefined
    && d.longitude !== null && d.longitude !== undefined;
  const lat = Number(d.latitude);
  const lng = Number(d.longitude);
  if (!uuid.test(input.submissionKey) || !amount || !hasPoint || !Number.isFinite(lat) || !Number.isFinite(lng)
    || lat < -90 || lat > 90 || lng < -180 || lng > 180
    || String(d.ownerName ?? '').trim().length < 2 || String(d.phone ?? '').trim().length < 7
    || String(d.city ?? '').length < 30 || String(d.fieldName ?? '').trim().length < 2
    || String(d.address ?? '').trim().length < 3) return { ok: false, message: 'invalid_application' };
  const supabase = await createSupabaseServerClient();
  const { data: { user }, error: authError } = await supabase.auth.getUser();
  if (authError || !user || user.is_anonymous) return { ok: false, message: 'sign_in_required' };
  const rpcName = input.additionalVenue
    ? 'owner_submit_additional_field_application'
    : 'owner_submit_venue_application_idempotent';
  const { error } = await supabase.rpc(rpcName, {
    p_submission_key: input.submissionKey,
    p_owner_name: String(d.ownerName).trim(),
    p_market: String(d.market),
    p_city: String(d.city),
    p_name: String(d.fieldName).trim(),
    p_area: String(d.area ?? '').trim() || null,
    p_address: String(d.address).trim(),
    p_latitude: lat,
    p_longitude: lng,
    p_description: String(d.description ?? '').trim() || null,
    p_phone: `${d.market === 'IQ' ? '+964' : '+90'}${String(d.phone).replace(/\D/g,'')}`,
    p_hourly_minor: amount,
    p_extra: {
      opening_hours: d.openingHours ?? {},
      facilities: Array.isArray(d.facilities) ? d.facilities : [],
      photo_paths: Array.isArray(d.photoPaths) ? d.photoPaths : [],
      payment_details: {
        account_holder_name: accountHolder,
        bank_name: bankName,
        iban,
      },
    },
  });
  const knownPhotoErrors = new Set([
    'invalid_application_photo_path',
    'too_many_application_photos',
    'invalid_additional_field_photos',
  ]);
  const errorCode = error?.message.split(':', 1)[0].trim();
  if (error && errorCode && knownPhotoErrors.has(errorCode)) {
    return { ok: false, message: 'invalid_application_photo_path' };
  }
  if (!error && input.additionalVenue) {
    await supabase.rpc('owner_clear_onboarding_draft');
  }
  return error
    ? { ok: false, message: 'submission_failed' }
    : {
        ok: true,
        redirect: input.additionalVenue
          ? `/${locale}/dashboard?result=application_submitted`
          : `/${locale}/onboarding/status`,
      };
}

export async function completeOwnerApprovalCelebration(formData: FormData) {
  const rawLocale=String(formData.get('locale')??'en');
  const locale=['en','tr','ar'].includes(rawLocale)?rawLocale:'en';
  const supabase=await createSupabaseServerClient();
  const {data:{user}}=await supabase.auth.getUser();
  if(!user)redirect(`/${locale}/login`);
  const {data:active}=await supabase.rpc('touch_current_session');
  if(active!==true)redirect(`/${locale}/login?error=session_expired`);
  await supabase.rpc('owner_mark_approval_celebration_seen');
  redirect(`/${locale}/dashboard`);
}
