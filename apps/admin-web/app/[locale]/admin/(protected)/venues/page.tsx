import { isLocale } from '@saha/localization';
import { notFound } from 'next/navigation';
import { createSupabaseServerClient } from '../../../../../lib/supabase/server';
import { loadOwnerIdentities } from '../../../../../lib/owner-identities';
import AdminVenuesWorkspace, {
  type AdminVenueRecord,
} from '../../../../../components/admin-venues-workspace';

type VenueRow = {
  id: string;
  market_id: string;
  city_id: string;
  display_name: string;
  address: string;
  area: string | null;
  currency_code: string;
  hourly_price_minor: number | string;
  publication_status: string;
  archived_at: string | null;
  created_at: string;
};

export default async function AdminVenuesPage({
  params,
  searchParams,
}: {
  params: Promise<{ locale: string }>;
  searchParams: Promise<{ result?: string }>;
}) {
  const { locale: rawLocale } = await params;
  if (!isLocale(rawLocale)) notFound();
  const locale = rawLocale as 'en' | 'tr' | 'ar';
  const { result = '' } = await searchParams;
  const supabase = await createSupabaseServerClient();

  const [
    totalResult,
    draftResult,
    pendingResult,
    publishedResult,
    suspendedResult,
    archivedResult,
  ] = await Promise.all([
    supabase.from('venues').select('id', { count: 'exact', head: true }).neq('publication_status', 'archived'),
    supabase
      .from('venues')
      .select('id', { count: 'exact', head: true })
      .eq('publication_status', 'draft'),
    supabase
      .from('venues')
      .select('id', { count: 'exact', head: true })
      .eq('publication_status', 'pending_review'),
    supabase
      .from('venues')
      .select('id', { count: 'exact', head: true })
      .eq('publication_status', 'published'),
    supabase
      .from('venues')
      .select('id', { count: 'exact', head: true })
      .eq('publication_status', 'suspended'),
    supabase.from('venues').select('id', { count: 'exact', head: true }).eq('publication_status', 'archived'),
  ]);
  const metricsFailed = [
    totalResult,
    draftResult,
    pendingResult,
    publishedResult,
    suspendedResult,
    archivedResult,
  ].some((item) => item.error);
  const total = totalResult.count ?? 0;
  const venueRows: VenueRow[] = [];
  let venuesFailed = false;
  for (let start = 0; ; start += 1000) {
    const { data, error } = await supabase
      .from('venues')
      .select(
        'id,market_id,city_id,display_name,address,area,currency_code,hourly_price_minor,publication_status,archived_at,created_at',
      )
      .order('created_at', { ascending: false })
      .range(start, start + 999);
    if (error) {
      venuesFailed = true;
      break;
    }
    venueRows.push(...((data ?? []) as VenueRow[]));
    if (!data || data.length < 1000) break;
  }

  const venueIds = venueRows.map((venue) => venue.id);
  const cityIds = [...new Set(venueRows.map((venue) => venue.city_id))];
  const [cities, photos, memberships, subscriptionResult] = await Promise.all([
    cityIds.length
      ? supabase
          .from('cities')
          .select('id,name_en,name_ar,name_tr')
          .in('id', cityIds)
      : Promise.resolve({ data: [], error: null }),
    venueIds.length
      ? supabase
          .from('venue_photos')
          .select('venue_id,photo_url,storage_path,caption,position')
          .in('venue_id', venueIds)
          .order('position')
      : Promise.resolve({ data: [], error: null }),
    venueIds.length
      ? supabase
          .from('venue_memberships')
          .select('user_id,venue_id,active_from,active_until,revoked_at')
          .in('venue_id', venueIds)
          .is('revoked_at', null)
          .is('active_until', null)
          .order('active_from', { ascending: false })
      : Promise.resolve({ data: [], error: null }),
    supabase.rpc('admin_list_field_subscriptions'),
  ]);
  const userIds = [
    ...new Set(
      (memberships.data ?? []).map((membership) => membership.user_id),
    ),
  ];
  const [profiles, identities] = await Promise.all([
    userIds.length
      ? supabase
          .from('profiles')
          .select('user_id,display_name')
          .in('user_id', userIds)
      : Promise.resolve({ data: [], error: null }),
    loadOwnerIdentities(userIds),
  ]);
  const privatePhotoPaths = (photos.data ?? []).flatMap((photo) => photo.storage_path ? [photo.storage_path] : []);
  const signedPhotos = privatePhotoPaths.length
    ? await supabase.storage.from('venue-onboarding').createSignedUrls(privatePhotoPaths, 900)
    : { data: [], error: null };
  const signedPhotoByPath = new Map((signedPhotos.data ?? []).map((photo) => [photo.path, photo.signedUrl]));
  const cityById = new Map((cities.data ?? []).map((city) => [city.id, city]));
  const profileById = new Map(
    (profiles.data ?? []).map((profile) => [
      profile.user_id,
      profile.display_name,
    ]),
  );
  const ownerByVenue = new Map<string, string>();
  const subscriptionByVenue = new Map<
    string,
    { monthly_price_minor: number | string; lifecycle_status: string }
  >(
    (subscriptionResult.data ?? []).map(
      (subscription: {
        venue_id: string;
        monthly_price_minor: number | string;
        lifecycle_status: string;
      }) => [subscription.venue_id, subscription],
    ),
  );
  const ownerAssignedVenues = new Set<string>();
  for (const membership of memberships.data ?? []) {
    ownerAssignedVenues.add(membership.venue_id);
    const name = profileById.get(membership.user_id)?.trim();
    const identity = identities.identities.get(membership.user_id);
    const label = name || identity?.email || '';
    if (label && !ownerByVenue.has(membership.venue_id))
      ownerByVenue.set(membership.venue_id, label);
  }
  const photosByVenue = new Map<
    string,
    { url: string; caption: string | null }[]
  >();
  for (const photo of photos.data ?? []) {
    const url = photo.storage_path ? signedPhotoByPath.get(photo.storage_path) : photo.photo_url;
    if (!url) continue;
    const list = photosByVenue.get(photo.venue_id) ?? [];
    list.push({ url, caption: photo.caption });
    photosByVenue.set(photo.venue_id, list);
  }
  const records: AdminVenueRecord[] = venueRows.map((venue) => {
    const city = cityById.get(venue.city_id);
    return {
      id: venue.id,
      name: venue.display_name,
      marketId: venue.market_id,
      cityId: venue.city_id,
      cityName: city
        ? locale === 'ar'
          ? city.name_ar
          : locale === 'tr'
            ? city.name_tr
            : city.name_en
        : '',
      address: venue.address,
      area: venue.area ?? '',
      hourlyPriceMinor: Number(venue.hourly_price_minor),
      currencyCode: venue.currency_code,
      publicationStatus: venue.publication_status,
      archivedAt: venue.archived_at,
      subscriptionMonthlyMinor: subscriptionByVenue.has(venue.id) ? Number(subscriptionByVenue.get(venue.id)?.monthly_price_minor) : null,
      subscriptionStatus: subscriptionByVenue.get(venue.id)?.lifecycle_status ?? 'pending_activation',
      createdAt: venue.created_at,
      ownerName: ownerByVenue.get(venue.id) ?? '',
      ownerAssigned: ownerAssignedVenues.has(venue.id),
      photos: photosByVenue.get(venue.id) ?? [],
    };
  });
  const failed =
    venuesFailed || Boolean(totalResult.error) || Boolean(cities.error) || Boolean(subscriptionResult.error);

  return (
    <AdminVenuesWorkspace
      locale={locale}
      venues={records}
      metrics={{
        total: metricsFailed ? 0 : total,
        draft: draftResult.count ?? 0,
        pending: pendingResult.count ?? 0,
        published: publishedResult.count ?? 0,
        suspended: suspendedResult.count ?? 0,
        archived: archivedResult.count ?? 0,
      }}
      failed={failed || metricsFailed}
      result={result}
    />
  );
}
