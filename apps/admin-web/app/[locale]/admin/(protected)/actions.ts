'use server';

import { createHash, randomUUID } from 'node:crypto';
import { revalidatePath } from 'next/cache';
import { redirect } from 'next/navigation';
import { createSupabaseServerClient } from '../../../../lib/supabase/server';
import { createDevelopmentAuthAdminClient } from '../../../../lib/supabase/auth-admin';
import { createSupabaseStorageAdminClient } from '../../../../lib/supabase/storage-admin';
import {
  MalwareScannerUnavailableError,
  scanEvidenceReference,
  scanImageBytes,
  type MalwareScanResult,
} from '@saha/media-scanner';
import { venueFacilityGroups } from '@saha/localization';

const uuid =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const locales = new Set(['en', 'tr', 'ar']);

function localeFrom(form: FormData) {
  const value = String(form.get('locale') ?? 'en');
  return locales.has(value) ? value : 'en';
}

async function requireAdmin() {
  const client = await createSupabaseServerClient();
  const {
    data: { user },
    error,
  } = await client.auth.getUser();
  if (error || !user) return null;
  const { data: active } = await client.rpc('touch_current_session');
  return active === true ? client : null;
}

type AdminClient = NonNullable<Awaited<ReturnType<typeof requireAdmin>>>;
type VenueProfileSaveResult = 'saved' | 'save_error' | 'opening_hours_conflict' | 'invalid';

function publicationErrorResult(message: string) {
  const errorMap: [string, string][] = [
    ['venue_owner_unverified_or_unassigned', 'publish_owner'],
    ['venue_listing_incomplete', 'publish_details'],
    ['venue_opening_hours_incomplete', 'publish_hours'],
    ['venue_photos_missing_or_invalid', 'publish_photos'],
    ['venue_possible_duplicate', 'publish_duplicate'],
    ['venue_subscription_missing', 'publish_subscription'],
    ['venue_subscription_not_ready', 'publish_subscription'],
    ['venue_subscription_state_invalid', 'publish_subscription'],
    ['venue_subscription_not_active', 'publish_subscription'],
    ['venue_market_or_city_disabled', 'publish_market'],
    ['venue_photo_scan_required', 'publish_scanner_unavailable'],
    ['public_media_bucket_unavailable', 'publish_media_unavailable'],
    ['invalid_venue_media_release_item', 'publish_media_unavailable'],
    ['venue_media_set_changed', 'publish_media_unavailable'],
    ['venue_already_published', 'publish_already'],
    ['venue_archived', 'publish_archived'],
    ['venue_not_publishable', 'publish_blocked'],
    ['venue_not_found', 'publish_not_found'],
    ['venue_payment_verification_record_required', 'publish_payment_verification_missing'],
    ['venue_payment_verification_stale', 'publish_payment_verification_stale'],
    ['not_authorized_or_invalid_publication', 'publish_invalid'],
  ];
  const normalized = message.toLowerCase();
  return errorMap.find(([token]) => normalized.includes(token))?.[1] ??
    (normalized.includes('admin_publish_venue') ? 'publish_unavailable' : 'publish_error');
}

function venueStatusErrorResult(message: string, code?: string) {
  const normalized = message.toLowerCase();
  if (normalized.includes('venue_not_found') || code === 'P0002') return 'status_not_found';
  if (normalized.includes('venue_archived') || code === '55000') return 'status_archived';
  if (
    normalized.includes('not_authorized_or_invalid_publication') ||
    code === '42501' ||
    normalized.includes('permission denied')
  ) return 'status_denied';
  if (code === 'PGRST202' || code === '42883' || normalized.includes('admin_set_venue_publication')) {
    return 'status_unavailable';
  }
  return 'error';
}

type VenueHoursInput = {
  weekday: number;
  is_closed: boolean;
  is_24_hours: boolean;
  opens_at: string | null;
  closes_at: string | null;
};

type VenueEditorActionState = { result: string | null; venueId?: string };

function formHours(form: FormData): VenueHoursInput[] {
  return Array.from({ length: 7 }, (_, weekday) => {
    const is_closed = form.get(`closed_${weekday}`) === 'on';
    const is_24_hours = form.get(`allDay_${weekday}`) === 'on';
    return {
      weekday,
      is_closed,
      is_24_hours,
      opens_at: is_closed || is_24_hours ? null : String(form.get(`opens_${weekday}`) ?? ''),
      closes_at: is_closed || is_24_hours ? null : String(form.get(`closes_${weekday}`) ?? ''),
    };
  });
}

function validHours(hours: VenueHoursInput[]) {
  const validTime = (value: string | null) => {
    if (!value || !/^\d{2}:\d{2}$/.test(value)) return false;
    const [hour, minute] = value.split(':').map(Number);
    return hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59;
  };
  return hours.length === 7 && new Set(hours.map((day) => day.weekday)).size === 7 && hours.every((day) =>
    !(day.is_closed && day.is_24_hours) &&
    (day.is_closed || day.is_24_hours || (
      validTime(day.opens_at) && validTime(day.closes_at) &&
      day.opens_at !== day.closes_at
    )),
  );
}

function formFacilities(form: FormData) {
  const allowed = new Set(venueFacilityGroups.flatMap((group) => group.facilities.map((facility) => facility.key)));
  return [...new Set(form.getAll('facilities').map(String).map((value) => value.trim()).filter((value) => allowed.has(value as never)))];
}

async function saveVenueProfile(
  client: AdminClient,
  values: {
    venueId: string;
    name: string;
    area: string;
    address: string;
    latitude: number | null;
    longitude: number | null;
    description: string;
    phone: string;
    price: number;
    facilities: string[];
    hours: VenueHoursInput[];
    photoUrls: string[];
    retainedPhotoPaths: string[];
    uploadedPhotoPaths: string[];
  },
) : Promise<VenueProfileSaveResult> {
  if (!validHours(values.hours) || values.facilities.length > 38 || values.photoUrls.length + values.retainedPhotoPaths.length > 10) return 'invalid';
  const { data: existing } = await client.from('venue_photos').select('storage_path').eq('venue_id', values.venueId);
  const oldPaths = (existing ?? []).flatMap((photo) => photo.storage_path ? [photo.storage_path] : []);
  if (values.photoUrls.some((url) => !/^https:\/\/\S+$/.test(url) || url.length > 2048)) return 'invalid';
  if (new Set(values.photoUrls).size !== values.photoUrls.length || new Set(values.retainedPhotoPaths).size !== values.retainedPhotoPaths.length) return 'invalid';
  const photoPaths = values.retainedPhotoPaths;
  const { error } = await client.rpc('admin_save_venue_profile_with_media', {
    p_venue: values.venueId,
    p_name: values.name,
    p_area: values.area || null,
    p_address: values.address,
    p_latitude: values.latitude,
    p_longitude: values.longitude,
    p_description: values.description || null,
    p_phone: values.phone || null,
    p_hourly_price_minor: values.price,
    p_facilities: values.facilities,
    p_photo_urls: values.photoUrls,
    p_photo_paths: photoPaths,
    p_hours: values.hours,
  });
  if (error) {
    return error.message.toLowerCase().includes('venue_opening_hours_pkey')
      ? 'opening_hours_conflict'
      : 'save_error';
  }
  const { data: { user } } = await client.auth.getUser();
  const keep = new Set(photoPaths);
  // Only delete objects in the current admin's own folder; owner-uploaded objects
  // remain private in their original folder and are merely detached from the venue.
  const removed = user ? oldPaths.filter((path) => path.startsWith(`${user.id}/`) && !keep.has(path)) : [];
  if (removed.length) await client.storage.from('venue-onboarding').remove(removed);
  const stagedUploads = user
    ? values.uploadedPhotoPaths.filter((path) => path.startsWith(`${user.id}/admin-draft/`) && !keep.has(path))
    : [];
  if (stagedUploads.length) await client.storage.from('venue-onboarding').remove(stagedUploads);
  return 'saved';
}

function profileValues(form: FormData, venueId: string) {
  const market = String(form.get('market') ?? '');
  const name = String(form.get('name') ?? '').trim();
  const area = String(form.get('area') ?? '').trim();
  const address = String(form.get('address') ?? '').trim();
  const phone = String(form.get('phone') ?? '').trim();
  const description = String(form.get('description') ?? '').trim();
  const rawPrice = String(form.get('hourlyPrice') ?? '').trim();
  let price = Number.NaN;
  if (market === 'IQ' && /^\d{1,12}$/.test(rawPrice)) price = Number(rawPrice);
  if (market === 'TR' && /^\d{1,10}(?:\.\d{1,2})?$/.test(rawPrice)) {
    const [whole, fraction = ''] = rawPrice.split('.');
    price = Number(whole) * 100 + Number(fraction.padEnd(2, '0'));
  }
  const coordinate = (key: string) => {
    const raw = String(form.get(key) ?? '').trim();
    return raw ? Number(raw) : null;
  };
  return {
    venueId,
    market,
    name,
    area,
    address,
    latitude: coordinate('latitude'),
    longitude: coordinate('longitude'),
    description,
    phone,
    price,
    facilities: formFacilities(form),
    hours: formHours(form),
    photoUrls: [...new Set(form.getAll('photoUrl').map(String).map((value) => value.trim()).filter(Boolean))],
    retainedPhotoPaths: [...new Set(form.getAll('photoPath').map(String).map((value) => value.trim()).filter(Boolean))],
    uploadedPhotoPaths: [...new Set(form.getAll('uploadedPhotoPath').map(String).map((value) => value.trim()).filter(Boolean))],
  };
}

function validProfile(values: ReturnType<typeof profileValues>) {
  return uuid.test(values.venueId) && ['IQ', 'TR'].includes(values.market) &&
    values.name.length >= 2 && values.name.length <= 160 &&
    values.address.length >= 3 && values.address.length <= 500 &&
    values.area.length <= 160 && values.description.length <= 4000 &&
    (!values.phone || (values.phone.length >= 5 && values.phone.length <= 32)) &&
    Number.isSafeInteger(values.price) && values.price > 0 &&
    ((values.latitude === null && values.longitude === null) ||
      (values.latitude !== null && values.longitude !== null && Number.isFinite(values.latitude) && Number.isFinite(values.longitude) && values.latitude >= -90 && values.latitude <= 90 && values.longitude >= -180 && values.longitude <= 180)) &&
    validHours(values.hours) && values.facilities.length <= 38 &&
    values.photoUrls.length + values.retainedPhotoPaths.length <= 10 &&
    values.photoUrls.every((url) => /^https:\/\/\S+$/.test(url) && url.length <= 2048);
}

export async function reviewVenueApplication(form: FormData) {
  const locale = localeFrom(form);
  const application = String(form.get('applicationId') ?? '');
  const decision = String(form.get('decision') ?? '');
  const reason = String(form.get('reason') ?? '').trim();
  const stepKeys = form.getAll('stepKey').map(String);
  const allowedSteps = new Set([
    'name',
    'market',
    'phone',
    'city',
    'field-name',
    'location',
    'address',
    'price-hours',
    'photos-facilities',
    'review',
  ]);
  if (
    !uuid.test(application) ||
    !['approved', 'changes_requested', 'rejected'].includes(decision) ||
    reason.length < 1 ||
    reason.length > 500 ||
    stepKeys.some((step) => !allowedSteps.has(step)) ||
    new Set(stepKeys).size !== stepKeys.length ||
    (decision === 'changes_requested' && stepKeys.length === 0)
  )
    redirect(`/${locale}/admin/applications?result=invalid`);
  const client = await requireAdmin();
  if (!client) redirect(`/${locale}/admin/login?error=access_denied`);
  const { error } = await client.rpc(
    'admin_review_venue_application_with_steps',
    {
      p_application: application,
      p_decision: decision,
      p_reason: reason,
      p_step_keys: decision === 'changes_requested' ? stepKeys : [],
    },
  );
  revalidatePath(`/${locale}/admin`);
  revalidatePath(`/${locale}/admin/applications`);
  revalidatePath(`/${locale}/admin/venues`);
  redirect(`/${locale}/admin/applications?result=${error ? 'error' : 'saved'}`);
}

export async function setVenuePublication(form: FormData) {
  const locale = localeFrom(form);
  const venue = String(form.get('venueId') ?? '');
  const status = String(form.get('status') ?? '');
  const reason = String(form.get('reason') ?? '').trim();
  if (
    !uuid.test(venue) ||
    !['draft', 'suspended'].includes(status) ||
    reason.length < 1 ||
    reason.length > 500
  )
    redirect(`/${locale}/admin/venues?result=invalid`);
  const client = await requireAdmin();
  if (!client) redirect(`/${locale}/admin/login?error=access_denied`);
  let result = 'saved';
  try {
    const { error } = await client.rpc('admin_set_venue_publication', {
      p_venue: venue,
      p_status: status,
      p_reason: reason,
    });
    if (error) result = venueStatusErrorResult(error.message, error.code);
  } catch {
    result = 'error';
  }
  revalidatePath(`/${locale}/admin`);
  revalidatePath(`/${locale}/admin/venues`);
  redirect(`/${locale}/admin/venues?result=${result}`);
}

export async function publishVenue(form: FormData) {
  const locale = localeFrom(form);
  const venue = String(form.get('venueId') ?? '');
  const reason = String(form.get('reason') ?? '').trim();
  const paymentDestinationReference = String(form.get('paymentDestinationReference') ?? '').trim();
  const confirmTrialStart = form.get('confirmTrialStart') === 'on';
  if (
    !uuid.test(venue) ||
    reason.length < 1 ||
    reason.length > 500 ||
    paymentDestinationReference.length < 3 ||
    paymentDestinationReference.length > 200 ||
    !confirmTrialStart
  )
    redirect('/' + locale + '/admin/venues?result=publish_invalid');
  const client = await requireAdmin();
  if (!client) redirect('/' + locale + '/admin/login?error=access_denied');

  const { data: photos, error: photosError } = await client
    .from('venue_photos')
    .select('id,storage_path,position')
    .eq('venue_id', venue)
    .order('position');
  if (photosError) redirect('/' + locale + '/admin/venues?result=publish_scanner_unavailable');
  if (!photos || photos.length === 0) redirect('/' + locale + '/admin/venues?result=publish_photos');
  if (photos.length > 10) redirect('/' + locale + '/admin/venues?result=publish_photo_invalid');

  let storageAdmin: ReturnType<typeof createSupabaseStorageAdminClient>;
  try {
    storageAdmin = createSupabaseStorageAdminClient();
  } catch {
    redirect('/' + locale + '/admin/venues?result=publish_scanner_unavailable');
  }

  const scanResults: {
    photoId: string;
    path: string;
    position: number;
    extension: string;
    contentType: string;
    byteSize: number;
    bytes: Buffer;
    result: MalwareScanResult;
  }[] = [];
  for (const photo of photos ?? []) {
    const sourcePath = photo.storage_path;
    if (
      typeof sourcePath !== 'string' || sourcePath.length > 1024 ||
      sourcePath.startsWith('/') || sourcePath.split('/').some((part) => !part || part === '.' || part === '..')
    ) redirect('/' + locale + '/admin/venues?result=publish_photo_invalid');
    const { data: blob, error: downloadError } = await storageAdmin
      .storage.from('venue-onboarding').download(sourcePath);
    if (downloadError || !blob) redirect('/' + locale + '/admin/venues?result=publish_scanner_unavailable');
    const bytes = Buffer.from(await blob.arrayBuffer());
    const detected = venueImageType(bytes);
    if (
      !detected || bytes.length < 12 || bytes.length > 10 * 1024 * 1024 ||
      (blob.type && blob.type.toLowerCase() !== detected.contentType)
    ) redirect('/' + locale + '/admin/venues?result=publish_photo_invalid');
    let result: MalwareScanResult;
    try {
      result = await scanImageBytes(bytes);
    } catch (error) {
      if (!(error instanceof MalwareScannerUnavailableError)) {
        console.error('Venue publication photo scan failed.', error);
      }
      redirect('/' + locale + '/admin/venues?result=publish_scanner_unavailable');
    }
    if (result.status === 'infected') redirect('/' + locale + '/admin/venues?result=publish_malware_detected');
    scanResults.push({
      photoId: photo.id,
      path: sourcePath,
      position: photo.position,
      extension: detected.extension,
      contentType: detected.contentType,
      byteSize: bytes.length,
      bytes,
      result,
    });
  }
  let mediaScanReference: string;
  try {
    mediaScanReference = scanEvidenceReference(scanResults.map((item) => item.result));
  } catch {
    redirect('/' + locale + '/admin/venues?result=publish_scanner_unavailable');
  }
  for (const item of scanResults) {
    const { error } = await storageAdmin.rpc('record_media_scan_evidence', {
      p_bucket_id: 'venue-onboarding',
      p_object_path: item.path,
      p_sha256: item.result.sha256,
      p_content_type: item.contentType,
      p_byte_size: item.byteSize,
      p_scan_status: 'clean',
      p_scanner_engine: item.result.engineVersion,
    });
    if (error) redirect('/' + locale + '/admin/venues?result=publish_scanner_unavailable');
  }

  const pendingMedia = scanResults.map((item) => {
    const releaseId = randomUUID();
    const publicPath = venue + '/' + item.photoId + '-' + item.result.sha256 + '-' + releaseId + '.' + item.extension;
    const publicUrl = storageAdmin.storage
      .from('venue-public-media')
      .getPublicUrl(publicPath).data.publicUrl;
    return {
      photo_id: item.photoId,
      source_storage_path: item.path,
      public_path: publicPath,
      public_url: publicUrl,
      content_type: item.contentType,
      byte_size: item.byteSize,
      sha256: item.result.sha256,
      release_id: releaseId,
      position: item.position,
      scanner_engine: item.result.engineVersion,
      bytes: item.bytes,
    };
  });
  const uploadedPaths: string[] = [];
  const cleanupUploaded = async () => {
    if (uploadedPaths.length === 0) return true;
    try {
      const { error } = await storageAdmin.storage.from('venue-public-media').remove(uploadedPaths);
      return !error;
    } catch {
      return false;
    }
  };
  for (const item of pendingMedia) {
    // The upload may reach Storage even if the request later times out, so include
    // this path in rollback cleanup before starting the network operation.
    uploadedPaths.push(item.public_path);
    let uploadError: { message: string } | null = null;
    try {
      const result = await storageAdmin.storage.from('venue-public-media').upload(
        item.public_path,
        item.bytes,
        { contentType: item.content_type, cacheControl: '3600', upsert: true },
      );
      uploadError = result.error;
    } catch {
      const cleaned = await cleanupUploaded();
      redirect('/' + locale + '/admin/venues?result=' + (cleaned ? 'publish_media_unavailable' : 'publish_media_cleanup_pending'));
    }
    if (uploadError) {
      const cleaned = await cleanupUploaded();
      redirect('/' + locale + '/admin/venues?result=' + (cleaned ? 'publish_media_unavailable' : 'publish_media_cleanup_pending'));
    }
  }
  const mediaItems = pendingMedia.map(({ bytes, ...item }) => item);

  let publicationError: { message: string } | null;
  let publicationData: unknown = null;
  try {
    const { data, error } = await client.rpc('admin_publish_venue_and_media', {
      p_venue: venue,
      p_reason: reason,
      p_scan_reference: mediaScanReference,
      p_payment_destination_reference: paymentDestinationReference,
      p_confirm_media_scan: true,
      p_confirm_payment_destination: true,
      p_confirm_trial_start: confirmTrialStart,
      p_media: mediaItems,
    });
    publicationError = error;
    publicationData = data;
  } catch (error) {
    const cleaned = await cleanupUploaded();
    console.error('Venue publication database request failed.', error);
    redirect('/' + locale + '/admin/venues?result=' + (cleaned ? 'publish_error' : 'publish_media_cleanup_pending'));
  }
  if (publicationError || !publicationData) {
    const cleaned = await cleanupUploaded();
    if (!cleaned) redirect('/' + locale + '/admin/venues?result=publish_media_cleanup_pending');
    const result = publicationError
      ? publicationErrorResult(publicationError.message)
      : 'publish_unavailable';
    redirect('/' + locale + '/admin/venues?result=' + result);
  }

  const release = typeof publicationData === 'object' && publicationData !== null
    ? publicationData as Record<string, unknown>
    : {};
  const removedPaths = Array.isArray(release.removed_paths)
    ? release.removed_paths.filter((path): path is string => typeof path === 'string')
    : [];
  const activePaths = new Set(mediaItems.map((item) => item.public_path));
  const stalePaths = removedPaths.filter((path) => !activePaths.has(path));
  let cleanupPending = false;
  if (stalePaths.length > 0) {
    try {
      const { error } = await storageAdmin.storage.from('venue-public-media').remove(stalePaths);
      cleanupPending = Boolean(error);
    } catch {
      cleanupPending = true;
    }
  }

  revalidatePath('/' + locale + '/admin');
  revalidatePath('/' + locale + '/admin/venues');
  revalidatePath('/' + locale + '/admin/venues/' + venue);
  const result = cleanupPending ? 'published_cleanup_pending' : 'published';
  redirect('/' + locale + '/admin/venues?result=' + result);
}

export async function latestVenuePaymentVerification(venueId: string) {
  if (!uuid.test(venueId)) return { ok: false as const, reference: null, stale: false, paymentDetails: null, ownerPhoneVerificationBypassed: false };
  const client = await requireAdmin();
  if (!client) return { ok: false as const, reference: null, stale: false, paymentDetails: null, ownerPhoneVerificationBypassed: false };
  const adminClient = client;
  const { data, error } = await client
    .from('venue_payment_destination_verifications')
    .select('reference_code,payment_details_updated_at,payment_details_updated_by,payment_details_verified_otp_at,owner_phone_verification_bypassed')
    .eq('venue_id', venueId)
    .order('verified_at', { ascending: false })
    .limit(1)
    .maybeSingle();
  if (error) return { ok: false as const, reference: null, stale: false, paymentDetails: null, ownerPhoneVerificationBypassed: false };
  const { data: destinationRows, error: destinationError } = await client.rpc('admin_get_venue_payment_details', { p_venue: venueId });
  if (destinationError) return { ok: false as const, reference: null, stale: false, paymentDetails: null, ownerPhoneVerificationBypassed: false };
  const destination = destinationRows?.[0] ?? null;

  async function getOnboardingPaymentDetails() {
    const { data: application, error: applicationError } = await adminClient
      .from('venue_applications')
      .select('application_extra,updated_at')
      .eq('venue_id', venueId)
      .eq('status', 'approved')
      .order('updated_at', { ascending: false })
      .limit(1)
      .maybeSingle();
    if (applicationError) return null;
    const extra = application?.application_extra;
    const details = extra && typeof extra === 'object' && 'payment_details' in extra
      ? (extra as Record<string, unknown>).payment_details
      : null;
    if (!details || typeof details !== 'object') return null;
    const submitted = details as Record<string, unknown>;
    if (typeof submitted.account_holder_name !== 'string'
      || typeof submitted.bank_name !== 'string'
      || typeof submitted.iban !== 'string') return null;
    return {
      accountHolderName: submitted.account_holder_name,
      bankName: submitted.bank_name,
      iban: submitted.iban,
      updatedAt: application?.updated_at ?? '',
      ownerVerified: false,
    };
  }

  if (!data) {
    const paymentDetails = destination?.is_active
      ? {
          accountHolderName: destination.account_holder_name,
          bankName: destination.bank_name,
          iban: destination.iban,
          updatedAt: destination.updated_at,
          ownerVerified: Boolean(destination.verified_otp_at),
        }
      : await getOnboardingPaymentDetails();
    return {
      ok: true as const,
      reference: null,
      stale: false,
      paymentDetails,
      ownerPhoneVerificationBypassed: false,
    };
  }
  const otpVerifiedAtMatches = destination?.verified_otp_at === data.payment_details_verified_otp_at || Boolean(
    destination?.verified_otp_at && data.payment_details_verified_otp_at &&
    Date.parse(destination.verified_otp_at) === Date.parse(data.payment_details_verified_otp_at),
  );
  const current = Boolean(
    destination?.is_active &&
    (destination.verified_otp_at || data.owner_phone_verification_bypassed) &&
    Date.parse(destination.updated_at) === Date.parse(data.payment_details_updated_at) &&
    destination.updated_by === data.payment_details_updated_by &&
    otpVerifiedAtMatches,
  );
  const destinationIsAvailable = Boolean(destination?.is_active);
  const paymentDetails = destinationIsAvailable
    ? {
        accountHolderName: destination!.account_holder_name,
        bankName: destination!.bank_name,
        iban: destination!.iban,
        updatedAt: destination!.updated_at,
        ownerVerified: Boolean(destination!.verified_otp_at),
      }
    : await getOnboardingPaymentDetails();
  return {
    ok: true as const,
    reference: current && typeof data.reference_code === 'string' ? data.reference_code : null,
    stale: destinationIsAvailable && !current,
    paymentDetails,
    ownerPhoneVerificationBypassed: current && data.owner_phone_verification_bypassed === true,
  };
}

export async function recordVenuePaymentVerification(input: {
  venueId: string;
  method: string;
  reason: string;
  reviewedUpdatedAt: string;
  confirmVerified: boolean;
  allowUnverifiedOwner: boolean;
}) {
  const method = input.method.trim();
  const reason = input.reason.trim();
  if (
    !uuid.test(input.venueId) || method.length < 3 || method.length > 120 || !reason || reason.length > 500 ||
    !Number.isFinite(Date.parse(input.reviewedUpdatedAt)) || input.confirmVerified !== true ||
    typeof input.allowUnverifiedOwner !== 'boolean'
  ) {
    return { ok: false as const, message: 'verification_invalid' };
  }
  const client = await requireAdmin();
  if (!client) return { ok: false as const, message: 'verification_denied' };
  const rpcArguments = {
    p_venue_id: input.venueId,
    p_verification_method: method,
    p_verification_reason: reason,
    p_confirm_verified: input.confirmVerified,
    p_reviewed_updated_at: input.reviewedUpdatedAt,
  };
  const { data, error } = input.allowUnverifiedOwner
    ? await client.rpc('admin_record_venue_payment_verification', {
        ...rpcArguments,
        p_owner_phone_override: true,
      })
    : await client.rpc('admin_record_venue_payment_verification', rpcArguments);
  if (error) {
    const normalized = error.message.toLowerCase();
    if (normalized.includes('venue_payment_details_not_owner_verified') || normalized.includes('owner_phone_override_not_needed'))
      return { ok: false as const, message: 'payment_details_not_ready' };
    if (normalized.includes('venue_not_found'))
      return { ok: false as const, message: 'verification_not_found' };
    if (normalized.includes('not_authorized_or_invalid_payment_verification'))
      return { ok: false as const, message: 'verification_denied' };
    if (normalized.includes('sensitive_payment_data_not_allowed'))
      return { ok: false as const, message: 'verification_account_data' };
    if (normalized.includes('payment_details_changed_during_review'))
      return { ok: false as const, message: 'verification_details_changed' };
    return { ok: false as const, message: 'verification_unavailable' };
  }
  if (typeof data !== 'string' || !data.startsWith('PDV-'))
    return { ok: false as const, message: 'verification_unavailable' };
  revalidatePath('/en/admin/venues');
  revalidatePath('/tr/admin/venues');
  revalidatePath('/ar/admin/venues');
  return { ok: true as const, reference: data, ownerPhoneVerificationBypassed: input.allowUnverifiedOwner };
}

function venueImageType(bytes: Buffer) {
  if (bytes.length >= 3 && bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) {
    return { contentType: 'image/jpeg', extension: 'jpg' } as const;
  }
  if (bytes.length >= 12 && bytes.subarray(0, 8).equals(Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]))) {
    return { contentType: 'image/png', extension: 'png' } as const;
  }
  if (
    bytes.length >= 12 &&
    bytes.toString('ascii', 0, 4) === 'RIFF' &&
    bytes.toString('ascii', 8, 12) === 'WEBP'
  ) {
    return { contentType: 'image/webp', extension: 'webp' } as const;
  }
  return null;
}

export async function publishVenuePhotos(form: FormData) {
  const locale = localeFrom(form);
  const venue = String(form.get('venueId') ?? '');
  const reason = String(form.get('reason') ?? '').trim();
  const fail = (result: string): never => {
    const destination = uuid.test(venue)
      ? `/${locale}/admin/venues/${venue}`
      : `/${locale}/admin/venues`;
    redirect(`${destination}?result=${result}`);
  };

  if (
    !uuid.test(venue) ||
    reason.length < 1 || reason.length > 500
  ) fail('media_invalid');

  const client = await requireAdmin();
  if (!client) redirect(`/${locale}/admin/login?error=access_denied`);

  const { data: canPublish, error: gateError } = await client.rpc(
    'admin_can_publish_venue_media',
    { p_venue: venue },
  );
  if (gateError || canPublish !== true) fail('media_unavailable');

  const { data: photos, error: photosError } = await client
    .from('venue_photos')
    .select('id,storage_path,position')
    .eq('venue_id', venue)
    .not('storage_path', 'is', null)
    .order('position');
  if (photosError || !photos || photos.length === 0 || photos.length > 10) return fail('media_missing');

  let storageAdmin: ReturnType<typeof createSupabaseStorageAdminClient>;
  try {
    storageAdmin = createSupabaseStorageAdminClient();
  } catch {
    return fail('media_unavailable');
  }

  const pending: {
    photo_id: string;
    source_storage_path: string;
    public_path: string;
    public_url: string;
    content_type: string;
    byte_size: number;
    sha256: string;
    release_id: string;
    position: number;
    scanner_engine: string;
    bytes: Buffer;
  }[] = [];
  const scanResults = [];

  for (const photo of photos) {
    const sourcePath = photo.storage_path;
    if (
      typeof sourcePath !== 'string' || sourcePath.length > 1024 ||
      sourcePath.startsWith('/') || sourcePath.split('/').some((part) => !part || part === '.' || part === '..')
    ) return fail('media_invalid');

    const { data: blob, error: downloadError } = await storageAdmin
      .storage.from('venue-onboarding').download(sourcePath);
    if (downloadError || !blob) return fail('media_unavailable');

    const bytes = Buffer.from(await blob.arrayBuffer());
    if (bytes.length < 12 || bytes.length > 10 * 1024 * 1024) return fail('media_invalid');
    const detected = venueImageType(bytes);
    if (!detected || (blob.type && blob.type.toLowerCase() !== detected.contentType)) {
      return fail('media_invalid');
    }

    let scanResult: MalwareScanResult;
    try {
      scanResult = await scanImageBytes(bytes);
      if (scanResult.status === 'infected') return fail('media_malware_detected');
      scanResults.push(scanResult);
    } catch (error) {
      if (error instanceof MalwareScannerUnavailableError) return fail('media_scanner_unavailable');
      throw error;
    }

    const sha256 = createHash('sha256').update(bytes).digest('hex');
    const releaseId = randomUUID();
    const publicPath = `${venue}/${photo.id}-${sha256}-${releaseId}.${detected.extension}`;
    const publicUrl = storageAdmin.storage
      .from('venue-public-media')
      .getPublicUrl(publicPath).data.publicUrl;
    pending.push({
      photo_id: photo.id,
      source_storage_path: sourcePath,
      public_path: publicPath,
      public_url: publicUrl,
      content_type: detected.contentType,
      byte_size: bytes.length,
      sha256,
      release_id: releaseId,
      position: photo.position,
      scanner_engine: scanResult.engineVersion,
      bytes,
    });
  }

  const items: Omit<(typeof pending)[number], 'bytes'>[] = [];
  let scanReference: string;
  try {
    scanReference = scanEvidenceReference(scanResults);
  } catch {
    return fail('media_scanner_unavailable');
  }
  const uploadedPaths: string[] = [];
  const cleanupUploaded = async () => {
    if (uploadedPaths.length === 0) return;
    try {
      await storageAdmin.storage.from('venue-public-media').remove(uploadedPaths);
    } catch {
      // Best-effort cleanup; preserve the original release error.
    }
  };
  for (const item of pending) {
    const { error } = await storageAdmin.rpc('record_media_scan_evidence', {
      p_bucket_id: 'venue-onboarding',
      p_object_path: item.source_storage_path,
      p_sha256: item.sha256,
      p_content_type: item.content_type,
      p_byte_size: item.byte_size,
      p_scan_status: 'clean',
      p_scanner_engine: item.scanner_engine,
    });
    if (error) return fail('media_scanner_unavailable');
  }
  for (const { bytes, ...item } of pending) {
    const { error: uploadError } = await storageAdmin.storage
      .from('venue-public-media')
      .upload(item.public_path, bytes, {
        contentType: item.content_type,
        cacheControl: '3600',
        upsert: true,
      });
    if (uploadError) {
      await cleanupUploaded();
      return fail('media_unavailable');
    }
    uploadedPaths.push(item.public_path);
    items.push(item);
  }

  const { data: release, error: releaseError } = await client.rpc(
    'admin_publish_venue_media',
    {
      p_venue: venue,
      p_media: items,
      p_scan_reference: scanReference,
      p_reason: reason,
    },
  );
  if (releaseError || !release) {
    await cleanupUploaded();
    return fail('media_unavailable');
  }

  const removedPaths = Array.isArray(release.removed_paths)
    ? release.removed_paths.filter((path: unknown): path is string => typeof path === 'string')
    : [];
  const newPaths = new Set(items.map((item) => item.public_path));
  const stalePaths = removedPaths.filter((path: string) => !newPaths.has(path));
  let cleanupPending = false;
  if (stalePaths.length) {
    const { error } = await storageAdmin.storage.from('venue-public-media').remove(stalePaths);
    cleanupPending = Boolean(error);
  }

  revalidatePath(`/${locale}/admin/venues/${venue}`);
  revalidatePath(`/${locale}/admin/venues`);
  fail(cleanupPending ? 'photos_published_cleanup_pending' : 'photos_published');
}

export async function archiveVenue(form: FormData) {
  const locale = localeFrom(form);
  const venue = String(form.get('venueId') ?? '');
  const reason = String(form.get('reason') ?? '').trim();
  if (!uuid.test(venue) || reason.length < 1 || reason.length > 500)
    redirect(`/${locale}/admin/venues?result=invalid`);
  const client = await requireAdmin();
  if (!client) redirect(`/${locale}/admin/login?error=access_denied`);
  const { error } = await client.rpc('admin_archive_venue', {
    p_venue: venue,
    p_reason: reason,
  });
  revalidatePath(`/${locale}/admin`);
  revalidatePath(`/${locale}/admin/venues`);
  revalidatePath(`/${locale}/admin/venues/${venue}`);
  revalidatePath(`/${locale}/dashboard`);
  redirect(`/${locale}/admin/venues?result=${error ? 'archive_error' : 'archived'}`);
}

export async function createVenue(_previous: VenueEditorActionState, form: FormData): Promise<VenueEditorActionState> {
  const locale = localeFrom(form);
  const market = String(form.get('market') ?? '');
  const city = String(form.get('city') ?? '');
  const retryVenueId = String(form.get('venueId') ?? '');
  if (uuid.test(retryVenueId)) {
    const values = profileValues(form, retryVenueId);
    if (!validProfile(values)) return { result: 'invalid', venueId: retryVenueId };
    const client = await requireAdmin();
    if (!client) redirect(`/${locale}/admin/login?error=access_denied`);
    const { data: venueState, error: venueStateError } = await client.from('venues').select('archived_at').eq('id', retryVenueId).maybeSingle();
    if (venueStateError || venueState?.archived_at) return { result: venueState?.archived_at ? 'archived' : 'save_error', venueId: retryVenueId };
    const result = await saveVenueProfile(client, values);
    revalidatePath(`/${locale}/admin/venues`);
    revalidatePath(`/${locale}/admin/venues/${retryVenueId}`);
    return { result, venueId: retryVenueId };
  }
  const values = profileValues(form, 'pending');
  const name = values.name;
  const area = values.area;
  const address = values.address;
  const phone = values.phone;
  const description = values.description;
  const amount = values.price;
  const { latitude, longitude } = values;
  const validUuid =
    /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
  if (
    !['IQ', 'TR'].includes(market) ||
    !validUuid.test(city) ||
    name.length < 2 ||
    name.length > 160 ||
    area.length > 160 ||
    address.length < 3 ||
    address.length > 500 ||
    phone.length > 32 || (phone.length > 0 && phone.length < 5) ||
    description.length > 4000 ||
    !Number.isSafeInteger(amount) ||
    amount <= 0 ||
    (latitude === null) !== (longitude === null) ||
    (latitude !== null &&
      (!Number.isFinite(latitude) || latitude < -90 || latitude > 90)) ||
    (longitude !== null &&
      (!Number.isFinite(longitude) || longitude < -180 || longitude > 180)) ||
    !validHours(values.hours) || values.facilities.length > 38 ||
    values.photoUrls.length + values.retainedPhotoPaths.length > 10
  )
    return { result: 'invalid' };
  const client = await requireAdmin();
  if (!client) redirect(`/${locale}/admin/login?error=access_denied`);
  const { data: id, error } = await client.rpc('admin_create_venue', {
    p_market: market,
    p_city: city,
    p_name: name,
    p_area: area || null,
    p_address: address,
    p_latitude: latitude,
    p_longitude: longitude,
    p_description: description || null,
    p_phone: phone || null,
    p_hourly_price_minor: amount,
  });
  if (error || !id) return { result: 'save_error' };
  const saved = await saveVenueProfile(client, { ...values, venueId: id });
  revalidatePath(`/${locale}/admin/venues`);
  revalidatePath(`/${locale}/admin/venues/${id}`);
  return { result: saved, venueId: id };
}

export async function assignVenueOwner(form: FormData) {
  const locale = localeFrom(form);
  const venue = String(form.get('venueId') ?? '');
  const email = String(form.get('email') ?? '')
    .trim()
    .toLowerCase();
  const reason = String(form.get('reason') ?? '').trim();
  if (
    !uuid.test(venue) ||
    !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) ||
    reason.length < 1 ||
    reason.length > 500
  )
    redirect(`/${locale}/admin/venues/${venue}?result=invalid`);
  const client = await requireAdmin();
  if (!client) redirect(`/${locale}/admin/login?error=access_denied`);
  const { data: venueState, error: venueStateError } = await client
    .from('venues')
    .select('archived_at')
    .eq('id', venue)
    .maybeSingle();
  if (venueStateError || venueState?.archived_at)
    redirect(`/${locale}/admin/venues/${venue}?result=${venueState?.archived_at ? 'archived' : 'assignment_failed'}`);
  let admin;
  try {
    admin = createDevelopmentAuthAdminClient();
  } catch {
    redirect(`/${locale}/admin/venues/${venue}?result=invite_not_configured`);
  }
  const origin = process.env.OWNER_APP_URL ?? 'http://localhost:3000';
  if (
    !/^https?:\/\/(localhost(:\d+)?|127\.0\.0\.1(:\d+)?|[a-z0-9.-]+)$/i.test(
      origin,
    )
  )
    redirect(`/${locale}/admin/venues/${venue}?result=invite_not_configured`);
  let matchedUser: { id: string } | null = null;
  let existingUnverified = false;
  for (let page = 1; page <= 100; page += 1) {
    const { data, error } = await admin.auth.admin.listUsers({
      page,
      perPage: 1000,
    });
    if (error)
      redirect(`/${locale}/admin/venues/${venue}?result=invite_failed`);
    const existing = data.users.find(
      (candidate) =>
        candidate.email?.toLowerCase() === email &&
        !candidate.is_anonymous &&
        !candidate.deleted_at,
    );
    if (existing?.email_confirmed_at) matchedUser = { id: existing.id };
    else if (existing) existingUnverified = true;
    if (matchedUser || data.users.length < 1000) break;
  }
  if (existingUnverified)
    redirect(`/${locale}/admin/venues/${venue}?result=existing_unverified`);
  let shouldReportInvited = false;
  if (!matchedUser) {
    const callback = new URL('/auth/callback', origin);
    callback.searchParams.set('next', '/en/dashboard');
    const { data: invite, error: inviteError } =
      await admin.auth.admin.inviteUserByEmail(email, {
        redirectTo: callback.toString(),
      });
    if (inviteError || !invite.user)
      redirect(`/${locale}/admin/venues/${venue}?result=invite_failed`);
    matchedUser = { id: invite.user.id };
    shouldReportInvited = true;
  }
  const { error: assignmentError } = await client.rpc(
    'admin_assign_venue_owner',
    {
      p_venue: venue,
      p_user: matchedUser.id,
      p_reason: reason,
    },
  );
  revalidatePath(`/${locale}/admin/venues/${venue}`);
  revalidatePath(`/${locale}/admin/venues`);
  redirect(
    `/${locale}/admin/venues/${venue}?result=${assignmentError ? 'assignment_failed' : shouldReportInvited ? 'invited' : 'associated'}`,
  );
}

export async function reviewVenueChange(form: FormData) {
  const locale = localeFrom(form);
  const requestId = String(form.get('requestId') ?? '');
  const decision = String(form.get('decision') ?? '');
  const reason = String(form.get('reason') ?? '').trim();
  if (
    !uuid.test(requestId) ||
    !['approved', 'rejected'].includes(decision) ||
    reason.length < 1 ||
    reason.length > 500
  )
    redirect(`/${locale}/admin/venues?result=invalid`);
  const client = await requireAdmin();
  if (!client) redirect(`/${locale}/admin/login?error=access_denied`);
  const { error } = await client.rpc('admin_review_venue_change', {
    p_request: requestId,
    p_decision: decision,
    p_reason: reason,
  });
  revalidatePath(`/${locale}/admin/venues`);
  redirect(
    `/${locale}/admin/venues?result=${error ? 'change_error' : 'change_saved'}`,
  );
}

export async function adminSaveVenueProfile(_previous: VenueEditorActionState, form: FormData): Promise<VenueEditorActionState> {
  const locale = localeFrom(form);
  const venueId = String(form.get('venueId') ?? '');
  const values = profileValues(form, venueId);
  if (!validProfile(values))
    return { result: 'invalid', venueId };
  const client = await requireAdmin();
  if (!client) redirect(`/${locale}/admin/login?error=access_denied`);
  const { data: venueState, error: venueStateError } = await client
    .from('venues')
    .select('archived_at')
    .eq('id', venueId)
    .maybeSingle();
  if (venueStateError || venueState?.archived_at)
    return { result: venueState?.archived_at ? 'archived' : 'save_error', venueId };
  const saved = await saveVenueProfile(client, values);
  revalidatePath(`/${locale}/admin/venues/${venueId}`);
  revalidatePath(`/${locale}/admin/venues`);
  return { result: saved, venueId };
}

export async function setCityAvailability(form: FormData) {
  const locale = localeFrom(form);
  const city = String(form.get('cityId') ?? '');
  const enabledValue = String(form.get('enabled') ?? '');
  const reason = String(form.get('reason') ?? '').trim();
  if (
    !uuid.test(city) ||
    !['true', 'false'].includes(enabledValue) ||
    reason.length < 1 ||
    reason.length > 500
  )
    redirect(`/${locale}/admin/markets-cities?result=invalid`);
  const client = await requireAdmin();
  if (!client) redirect(`/${locale}/admin/login?error=access_denied`);
  const { error } = await client.rpc('admin_set_city_enabled', {
    p_city: city,
    p_enabled: enabledValue === 'true',
    p_reason: reason,
  });
  revalidatePath(`/${locale}/admin`);
  revalidatePath(`/${locale}/admin/markets-cities`);
  revalidatePath(`/${locale}/admin/venues`);
  revalidatePath(`/${locale}/admin/applications`);
  redirect(
    `/${locale}/admin/markets-cities?result=${error ? 'save_error' : 'saved'}`,
  );
}

export async function reviewSubscriptionPayment(form: FormData) {
  const locale = localeFrom(form);
  const proofId = String(form.get('proofId') ?? '');
  const currency = String(form.get('currency') ?? '');
  const decision = String(form.get('decision') ?? '');
  const reason = String(form.get('reason') ?? '').trim();
  const confirmedFunds = form.get('confirmedFunds') === 'on';
  const rawAmount = String(form.get('receivedAmount') ?? '').trim();
  let receivedAmountMinor: number | null = null;

  if (decision === 'approve' && currency === 'IQD' && /^\d{1,12}$/.test(rawAmount)) {
    receivedAmountMinor = Number(rawAmount);
  } else if (decision === 'approve' && currency === 'TRY' && /^\d{1,10}(?:\.\d{1,2})?$/.test(rawAmount)) {
    const [whole, fraction = ''] = rawAmount.split('.');
    receivedAmountMinor = Number(whole) * 100 + Number(fraction.padEnd(2, '0'));
  }

  if (
    !uuid.test(proofId) ||
    !['approve', 'reject'].includes(decision) ||
    !reason || reason.length > 500 ||
    (decision === 'approve' && (!confirmedFunds || !Number.isSafeInteger(receivedAmountMinor) || receivedAmountMinor! < 0))
  ) redirect(`/${locale}/admin/money?tab=payments&result=invalid`);

  const client = await requireAdmin();
  if (!client) redirect(`/${locale}/admin/login?error=access_denied`);
  const { data, error } = await client.rpc('admin_decide_subscription_payment', {
    p_proof_id: proofId,
    p_decision: decision,
    p_verified_amount_minor: decision === 'approve' ? receivedAmountMinor : null,
    p_reason: reason,
  });
  revalidatePath(`/${locale}/admin/money`);
  revalidatePath(`/${locale}/admin`);
  const result = error
    ? error.message.toLowerCase().includes('amount')
      ? 'amount_mismatch'
      : 'decision_error'
    : data === 'amount_mismatch_flagged'
      ? 'amount_mismatch'
      : data === 'accepted'
        ? 'accepted'
        : 'rejected';
  redirect(`/${locale}/admin/money?tab=payments&result=${result}`);
}
