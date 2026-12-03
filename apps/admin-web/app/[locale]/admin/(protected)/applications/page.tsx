import { isLocale } from '@saha/localization';
import { notFound } from 'next/navigation';
import { createSupabaseServerClient } from '../../../../../lib/supabase/server';
import ApplicationsWorkspace, {
  type ApplicationRecord,
} from '../../../../../components/admin-applications-workspace';

type Locale = 'en' | 'tr' | 'ar';
type ApplicationRow = {
  id: string;
  applicant_user_id: string;
  market_id: string;
  city_id: string;
  display_name: string;
  contact_phone: string | null;
  area: string | null;
  address: string;
  latitude: number | string | null;
  longitude: number | string | null;
  description: string | null;
  hourly_price_minor: number | string;
  currency_code: string;
  status: 'submitted' | 'changes_requested' | 'approved' | 'rejected';
  review_reason: string | null;
  reviewed_step_keys: string[] | null;
  application_extra: Record<string, unknown> | null;
  created_at: string;
  reviewed_at: string | null;
  venue_id: string | null;
};
type ApplicationAuditEvent = {
  id: number;
  action: string;
  actor_role: string;
  reason: string;
  created_at: string;
  entity_id: string;
};

export default async function VenueApplicationsPage({
  params,
  searchParams,
}: {
  params: Promise<{ locale: string }>;
  searchParams: Promise<{ result?: string }>;
}) {
  const { locale: rawLocale } = await params;
  if (!isLocale(rawLocale)) notFound();
  const locale = rawLocale as Locale;
  const query = await searchParams;
  const supabase = await createSupabaseServerClient();

  const total = await supabase
    .from('venue_applications')
    .select('id', { count: 'exact', head: true });
  const count = total.count ?? 0;
  const rows: ApplicationRow[] = [];
  let listFailed = false;
  for (let start = 0; start < Math.max(count, 1); start += 1000) {
    const result = await supabase
      .from('venue_applications')
      .select(
        'id,applicant_user_id,market_id,city_id,display_name,contact_phone,area,address,latitude,longitude,description,hourly_price_minor,currency_code,status,review_reason,reviewed_step_keys,application_extra,created_at,reviewed_at,venue_id',
      )
      .order('created_at', { ascending: false })
      .range(start, start + 999);
    if (result.error) {
      listFailed = true;
      break;
    }
    rows.push(...(result.data ?? []));
    if (!result.data || result.data.length < 1000) break;
  }
  const applicantIds = [...new Set(rows.map((row) => row.applicant_user_id))];
  const cityIds = [...new Set(rows.map((row) => row.city_id))];
  const applicationIds = rows.map((row) => row.id);
  const [profiles, cities, auditEvents] = await Promise.all([
    applicantIds.length
      ? supabase
          .from('profiles')
          .select('user_id,display_name')
          .in('user_id', applicantIds)
      : Promise.resolve({ data: [], error: null }),
    cityIds.length
      ? supabase
          .from('cities')
          .select('id,name_en,name_ar,name_tr')
          .in('id', cityIds)
      : Promise.resolve({ data: [], error: null }),
    applicationIds.length
      ? supabase
          .from('audit_events')
          .select('id,entity_id,action,actor_role,reason,created_at')
          .eq('entity_type', 'venue_application')
          .in('entity_id', applicationIds)
          .order('created_at', { ascending: true })
          .limit(2000)
      : Promise.resolve({ data: [], error: null }),
  ]);
  const profilesById = new Map(
    (profiles.data ?? []).map((profile) => [profile.user_id, profile]),
  );
  const citiesById = new Map(
    (cities.data ?? []).map((city) => [city.id, city]),
  );
  const auditByApplication = new Map<string, ApplicationAuditEvent[]>();
  for (const event of (auditEvents.data ?? []) as ApplicationAuditEvent[]) {
    const history = auditByApplication.get(event.entity_id) ?? [];
    history.push(event);
    auditByApplication.set(event.entity_id, history);
  }

  const photosByApplication = new Map<string, ApplicationRecord['photos']>();
  await Promise.all(
    rows.map(async (item) => {
      const paths = item.application_extra?.photo_paths;
      if (!Array.isArray(paths)) return;
      const safePaths = paths.filter(
        (path: unknown): path is string => typeof path === 'string',
      );
      if (!safePaths.length) return;
      const { data } = await supabase.storage
        .from('venue-onboarding')
        .createSignedUrls(safePaths, 600);
      photosByApplication.set(
        item.id,
        (data ?? []).flatMap((photo) =>
          photo.signedUrl && photo.path
            ? [
                {
                  name: photo.path.split('/').at(-1) ?? 'Venue photo',
                  url: photo.signedUrl,
                },
              ]
            : [],
        ),
      );
    }),
  );

  const records: ApplicationRecord[] = rows.map((item) => {
    const profile = profilesById.get(item.applicant_user_id);
    const city = citiesById.get(item.city_id);
    return {
      id: item.id,
      applicantId: item.applicant_user_id,
      applicantName: profile?.display_name?.trim() || '',
      applicantPhone: item.contact_phone || '',
      marketId: item.market_id,
      cityId: item.city_id,
      cityName: city
        ? locale === 'ar'
          ? city.name_ar
          : locale === 'tr'
            ? city.name_tr
            : city.name_en
        : '',
      displayName: item.display_name,
      area: item.area ?? '',
      address: item.address,
      latitude: item.latitude === null ? null : Number(item.latitude),
      longitude: item.longitude === null ? null : Number(item.longitude),
      description: item.description ?? '',
      hourlyPriceMinor: Number(item.hourly_price_minor),
      currencyCode: item.currency_code,
      status: item.status,
      reviewReason: item.review_reason ?? '',
      reviewedStepKeys: item.reviewed_step_keys ?? [],
      createdAt: item.created_at,
      reviewedAt: item.reviewed_at ?? null,
      venueId: item.venue_id ?? null,
      facilities: Array.isArray(item.application_extra?.facilities)
        ? item.application_extra.facilities.filter(
            (value: unknown): value is string => typeof value === 'string',
          )
        : [],
      openingHours:
        item.application_extra?.opening_hours &&
        typeof item.application_extra.opening_hours === 'object'
          ? (item.application_extra.opening_hours as {
              opens?: string;
              closes?: string;
            })
          : null,
      paymentDetails:
        item.application_extra?.payment_details &&
        typeof item.application_extra.payment_details === 'object' &&
        typeof (item.application_extra.payment_details as Record<string, unknown>).account_holder_name === 'string' &&
        typeof (item.application_extra.payment_details as Record<string, unknown>).bank_name === 'string' &&
        typeof (item.application_extra.payment_details as Record<string, unknown>).iban === 'string'
          ? {
              accountHolderName: (item.application_extra.payment_details as Record<string, string>).account_holder_name,
              bankName: (item.application_extra.payment_details as Record<string, string>).bank_name,
              iban: (item.application_extra.payment_details as Record<string, string>).iban,
            }
          : null,
      auditEvents: (auditByApplication.get(item.id) ?? []).map((event) => ({
        id: event.id,
        action: event.action,
        actorRole: event.actor_role,
        reason: event.reason,
        createdAt: event.created_at,
      })),
      photos: photosByApplication.get(item.id) ?? [],
    };
  });

  return (
    <ApplicationsWorkspace
      locale={locale}
      applications={records}
      result={query.result ?? ''}
      failed={listFailed || Boolean(cities.error)}
      applicantProfilesUnavailable={Boolean(profiles.error)}
      auditEventsUnavailable={Boolean(auditEvents.error)}
      total={total.error ? null : count}
    />
  );
}
