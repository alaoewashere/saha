import { isLocale } from '@saha/localization';
import { notFound } from 'next/navigation';
import Link from 'next/link';
import { createSupabaseServerClient } from '../../../../../lib/supabase/server';
import { loadOwnerIdentities } from '../../../../../lib/owner-identities';
import AdminOwnersWorkspace, {
  type AdminOwnerRecord,
} from '../../../../../components/admin-owners-workspace';

type MembershipRow = {
  id: string;
  user_id: string;
  venue_id: string;
  active_from: string;
  active_until: string | null;
  revoked_at: string | null;
  revoke_reason: string | null;
  venues:
    | {
        id: string;
        display_name: string;
        market_id: string;
        city_id: string;
        publication_status: string;
      }
    | {
        id: string;
        display_name: string;
        market_id: string;
        city_id: string;
        publication_status: string;
      }[]
    | null;
};

export default async function VenueOwnersPage({
  params,
}: {
  params: Promise<{ locale: string }>;
}) {
  const { locale: rawLocale } = await params;
  if (!isLocale(rawLocale)) notFound();
  const locale = rawLocale as 'en' | 'tr' | 'ar';
  const supabase = await createSupabaseServerClient();

  const memberships: MembershipRow[] = [];
  let membershipsFailed = false;
  let start = 0;
  const pageSize = 1000;
  while (true) {
    const { data, error } = await supabase
      .from('venue_memberships')
      .select(
        'id,user_id,venue_id,active_from,active_until,revoked_at,revoke_reason,venues!inner(id,display_name,market_id,city_id,publication_status)',
        { count: 'exact' },
      )
      .order('active_from', { ascending: false })
      .range(start, start + pageSize - 1);
    if (error) {
      membershipsFailed = true;
      break;
    }
    const rows = (data ?? []) as unknown as MembershipRow[];
    memberships.push(...rows);
    if (rows.length < pageSize) break;
    start += pageSize;
  }

  const userIds = [
    ...new Set(memberships.map((membership) => membership.user_id)),
  ];
  const venueCities = [
    ...new Set(
      memberships
        .map((membership) => {
          const venue = Array.isArray(membership.venues)
            ? membership.venues[0]
            : membership.venues;
          return venue?.city_id;
        })
        .filter((id): id is string => Boolean(id)),
    ),
  ];
  const [profiles, cities, identities] = await Promise.all([
    userIds.length
      ? supabase
          .from('profiles')
          .select('user_id,display_name')
          .in('user_id', userIds)
      : Promise.resolve({ data: [], error: null }),
    venueCities.length
      ? supabase
          .from('cities')
          .select('id,name_en,name_ar,name_tr')
          .in('id', venueCities)
      : Promise.resolve({ data: [], error: null }),
    loadOwnerIdentities(userIds),
  ]);
  const profileById = new Map(
    (profiles.data ?? []).map((profile) => [
      profile.user_id,
      profile.display_name?.trim() ?? '',
    ]),
  );
  const cityById = new Map((cities.data ?? []).map((city) => [city.id, city]));
  const ownersById = new Map<string, AdminOwnerRecord>();
  for (const membership of memberships) {
    const venue = Array.isArray(membership.venues)
      ? membership.venues[0]
      : membership.venues;
    if (!venue) continue;
    let owner = ownersById.get(membership.user_id);
    if (!owner) {
      const identity = identities.identities.get(membership.user_id);
      owner = {
        key: membership.user_id,
        name: profileById.get(membership.user_id) ?? '',
        email: identity?.email ?? '',
        verifiedPhone: identity?.verifiedPhone ?? '',
        emailConfirmed: identity?.emailConfirmed ?? false,
        restricted: identity?.restricted ?? false,
        identityAvailable: Boolean(identity),
        accountCreatedAt: identity?.createdAt ?? null,
        memberships: [],
      };
      ownersById.set(membership.user_id, owner);
    }
    const city = cityById.get(venue.city_id);
    owner.memberships.push({
      id: membership.id,
      venueId: venue.id,
      cityId: venue.city_id,
      venueName: venue.display_name,
      marketId: venue.market_id,
      cityName: city
        ? locale === 'ar'
          ? city.name_ar
          : locale === 'tr'
            ? city.name_tr
            : city.name_en
        : '',
      publicationStatus: venue.publication_status,
      activeFrom: membership.active_from,
      activeUntil: membership.active_until,
      revokedAt: membership.revoked_at,
      revokeReason: membership.revoke_reason,
    });
  }

  return (
    <>
      <nav className="admin-workspace-tabs" role="tablist" aria-label={locale === 'ar' ? 'الأشخاص' : locale === 'tr' ? 'Kişiler' : 'People'}>
        <Link href={`/${locale}/admin/owners`} className="is-active" role="tab" aria-selected="true">{locale === 'ar' ? 'أصحاب الملاعب' : locale === 'tr' ? 'Saha sahipleri' : 'Owners'}</Link>
        <Link href={`/${locale}/admin/people?tab=customers`} role="tab" aria-selected="false">{locale === 'ar' ? 'العملاء' : locale === 'tr' ? 'Müşteriler' : 'Customers'}</Link>
      </nav>
    <AdminOwnersWorkspace
      locale={locale}
      owners={[...ownersById.values()]}
      failed={membershipsFailed || Boolean(cities.error)}
      identityUnavailable={Boolean(profiles.error) || identities.unavailable}
    />
    </>
  );
}
